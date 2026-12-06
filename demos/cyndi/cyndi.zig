// cyndi: a workbench for exploring data in Python. One plain .py file, split
// into cells by its "# %%" lines, beside a transcript that only grows: what
// each run printed and returned, tables and figures. The kernel
// (/usr/lib/cyndi/kernel.py, its protocol at its head) runs the cells in one
// namespace; the pip line installs into the one site-packages.
//
// Ctrl+Enter runs the cell under the cursor, Shift+Enter runs it and goes to
// the next, Ctrl+Shift+Enter runs them all, Ctrl+. interrupts (twice, a
// second apart: SIGINT), Ctrl+L clears the transcript, Ctrl+S saves. The file
// is saved a second after an edit and before each run.
const std = @import("std");
const c = @import("c");

// Dolly's palette (page/browser.mjs): one accent on a dark ground.
const background = colour(0x262626);
const panel = colour(0x30302e);
const raised = colour(0x45453f);
const text_colour = colour(0xe8e3d7);
const muted = colour(0x77736c);
const accent = colour(0xf2d45c);
const font_path = "/usr/share/fonts/IosevkaTerm-SemiBold.ttf";
const kernel_path = "/usr/lib/cyndi/kernel.py";

fn colour(rgb: u32) c.ImVec4_c {
    return .{
        .x = @as(f32, @floatFromInt(rgb >> 16 & 255)) / 255.0,
        .y = @as(f32, @floatFromInt(rgb >> 8 & 255)) / 255.0,
        .z = @as(f32, @floatFromInt(rgb & 255)) / 255.0,
        .w = 1,
    };
}

const allocator = std.heap.c_allocator;
var renderer: *c.SDL_Renderer = undefined;

fn now() u64 {
    return c.SDL_GetTicks64();
}

// The status line's message, which goes after a while.
var status_line: [512:0]u8 = @splat(0);
var status_at: u64 = 0;
const status_milliseconds = 8000;

fn setStatus(line: []const u8) void {
    const length = @min(line.len, status_line.len);
    @memcpy(status_line[0..length], line[0..length]);
    status_line[length] = 0;
    status_at = now();
}

// The file.

var file_path: [:0]const u8 = undefined;
// Its folder, the kernel's working directory and where uploads land.
var folder: [:0]const u8 = undefined;
var unsaved = false;
var edited_at: u64 = 0;

fn editorText() []const u8 {
    return c.cyndi_editor_text()[0..c.cyndi_editor_length()];
}

fn load() void {
    const file = c.fopen(file_path.ptr, "rb") orelse {
        _ = c.cyndi_editor_load("# %%\n", 5);
        unsaved = true;
        return;
    };
    defer _ = c.fclose(file);
    var contents: std.ArrayList(u8) = .empty;
    defer contents.deinit(allocator);
    var bytes: [65536]u8 = undefined;
    while (true) {
        const count = c.fread(&bytes, 1, bytes.len, file);
        if (count == 0) break;
        contents.appendSlice(allocator, bytes[0..count]) catch return;
    }
    _ = c.cyndi_editor_load(contents.items.ptr, contents.items.len);
}

fn save() void {
    if (!unsaved) return;
    const file = c.fopen(file_path.ptr, "wb") orelse return setStatus("cannot write the file");
    const text = editorText();
    const written = c.fwrite(text.ptr, 1, text.len, file);
    if (c.fclose(file) != 0 or written != text.len) return setStatus("cannot write the file");
    unsaved = false;
}

// vim's :w: the file saved, which the status line says as vim does.
fn wrote() void {
    save();
    if (unsaved) return;
    var line: [300]u8 = undefined;
    setStatus(printZ(&line, "\"{s}\" written", .{std.fs.path.basename(file_path)}));
}

// Cells: a "# %%" line starts one, which runs to the next.

const Cell = struct { start: usize, end: usize, line: i64 };

fn cells(text: []const u8, list: *std.ArrayList(Cell)) void {
    list.clearRetainingCapacity();
    var start: usize = 0;
    var start_line: i64 = 1;
    var at: usize = 0;
    var line: i64 = 1;
    while (at < text.len) : (line += 1) {
        if (at > 0 and std.mem.startsWith(u8, text[at..], "# %%")) {
            list.append(allocator, .{ .start = start, .end = at, .line = start_line }) catch return;
            start = at;
            start_line = line;
        }
        at = if (std.mem.indexOfScalarPos(u8, text, at, '\n')) |newline| newline + 1 else text.len;
    }
    list.append(allocator, .{ .start = start, .end = text.len, .line = start_line }) catch return;
}

var cell_list: std.ArrayList(Cell) = .empty;

fn cellAt(offset: usize) usize {
    cells(editorText(), &cell_list);
    for (cell_list.items, 0..) |cell, index| {
        if (offset < cell.end) return index;
    }
    return cell_list.items.len - 1;
}

// The line a run is known by in the transcript: what follows "# %%" on the
// cell's first line, else its first line of code.
fn title(source: []const u8) []const u8 {
    var lines = std.mem.tokenizeScalar(u8, source, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (std.mem.startsWith(u8, trimmed, "# %%")) {
            const rest = std.mem.trim(u8, trimmed[4..], " ");
            if (rest.len > 0) return rest[0..@min(rest.len, 80)];
        } else if (trimmed.len > 0 and trimmed[0] != '#') return trimmed[0..@min(trimmed.len, 80)];
    }
    return "";
}

// The kernel: its pid, the pipe to it, the pipe from it and what came that
// is not yet a whole frame.

var kernel: c.pid_t = 0;
var to_kernel: c_int = -1;
var from_kernel: c_int = -1;
var incoming: std.ArrayList(u8) = .empty;

fn startKernel() void {
    var input: [2]c_int = undefined;
    var output: [2]c_int = undefined;
    if (c.pipe(&input) != 0) return;
    if (c.pipe(&output) != 0) {
        _ = c.close(input[0]);
        _ = c.close(input[1]);
        return;
    }
    var arguments = [_:null]?[*:0]const u8{ "python3", kernel_path, file_path.ptr };
    var actions: c.posix_spawn_file_actions_t = undefined;
    _ = c.posix_spawn_file_actions_init(&actions);
    _ = c.posix_spawn_file_actions_adddup2(&actions, input[0], 0);
    _ = c.posix_spawn_file_actions_adddup2(&actions, output[1], 1);
    for ([_]c_int{ input[0], input[1], output[0], output[1] }) |fd| _ = c.posix_spawn_file_actions_addclose(&actions, fd);
    var pid: c.pid_t = 0;
    const failed = c.posix_spawnp(&pid, "python3", &actions, null, @ptrCast(&arguments), c.environ);
    _ = c.posix_spawn_file_actions_destroy(&actions);
    _ = c.close(input[0]);
    _ = c.close(output[1]);
    if (failed != 0) {
        _ = c.close(input[1]);
        _ = c.close(output[0]);
        return note("cannot start python3");
    }
    // The programs cyndi starts later (download, upload) do not hold the kernel's pipes.
    _ = c.fcntl(input[1], c.F_SETFD, c.FD_CLOEXEC);
    _ = c.fcntl(output[0], c.F_SETFD, c.FD_CLOEXEC);
    _ = c.fcntl(output[0], c.F_SETFL, c.O_NONBLOCK);
    kernel = pid;
    to_kernel = input[1];
    from_kernel = output[0];
    incoming.clearRetainingCapacity();
}

fn writeAll(bytes: []const u8) bool {
    var rest = bytes;
    while (rest.len > 0) {
        const count = c.write(to_kernel, rest.ptr, rest.len);
        if (count <= 0) return false;
        rest = rest[@intCast(count)..];
    }
    return true;
}

// A request: "KIND NUMBER SIZE [ARGUMENT...]", then the payload.
fn request(kind: []const u8, number: u64, payload: []const u8, arguments: []const i64) void {
    if (kernel == 0) startKernel();
    if (kernel == 0) return;
    var header: [256]u8 = undefined;
    var length = (std.fmt.bufPrint(&header, "{s} {d} {d}", .{ kind, number, payload.len }) catch return).len;
    for (arguments) |argument| length += (std.fmt.bufPrint(header[length..], " {d}", .{argument}) catch return).len;
    header[length] = '\n';
    if (!writeAll(header[0 .. length + 1]) or !writeAll(payload)) kernelEnded();
}

// Ends the kernel's process and what it was doing.
fn kernelEnded() void {
    if (kernel == 0) return;
    _ = c.kill(kernel, c.SIGKILL);
    var status: c_int = 0;
    _ = c.waitpid(kernel, &status, 0);
    _ = c.close(to_kernel);
    _ = c.close(from_kernel);
    kernel = 0;
    to_kernel = -1;
    from_kernel = -1;
    for (blocks.items) |*block| {
        if (block.kind == .run and block.status == null) block.status = -1;
        if (block.table) |table| table.gone = true;
    }
    dropQueue();
    installing = false;
    missing.clearRetainingCapacity();
}

// Reads what the kernel wrote since the last frame and takes each whole frame.
fn readKernel() void {
    if (from_kernel < 0) return;
    var bytes: [65536]u8 = undefined;
    var ended = false;
    while (true) {
        const count = c.read(from_kernel, &bytes, bytes.len);
        if (count > 0) {
            incoming.appendSlice(allocator, bytes[0..@intCast(count)]) catch break;
            continue;
        }
        ended = count == 0;
        break;
    }
    var at: usize = 0;
    while (std.mem.indexOfScalarPos(u8, incoming.items, at, '\n')) |newline| {
        var words = std.mem.tokenizeScalar(u8, incoming.items[at..newline], ' ');
        const kind = words.next() orelse break;
        const number = std.fmt.parseInt(u64, words.next() orelse "", 10) catch break;
        const size = std.fmt.parseInt(usize, words.next() orelse "", 10) catch break;
        var arguments: [3]i64 = @splat(0);
        for (&arguments) |*argument| argument.* = std.fmt.parseInt(i64, words.next() orelse "0", 10) catch 0;
        if (incoming.items.len < newline + 1 + size) break;
        message(kind, number, arguments, incoming.items[newline + 1 ..][0..size]);
        at = newline + 1 + size;
    }
    const rest = incoming.items.len - at;
    std.mem.copyForwards(u8, incoming.items[0..rest], incoming.items[at..]);
    incoming.shrinkRetainingCapacity(rest);
    if (ended) {
        note("the kernel ended; the next run starts another");
        kernelEnded();
    }
}

// The transcript.

const Kind = enum { run, pip, note, out, err, value, failure, figure, table };
const Figure = struct { texture: *c.SDL_Texture, width: c_int, height: c_int, path: [:0]u8 };
const Block = struct {
    kind: Kind,
    // The run's number: what the kernel calls the cell.
    cell: u64 = 0,
    title: []u8 = &.{},
    text: std.ArrayList(u8) = .empty,
    started: u64 = 0,
    status: ?i64 = null,
    milliseconds: i64 = 0,
    figure: ?Figure = null,
    table: ?*Table = null,
};
var blocks: std.ArrayList(Block) = .empty;
// Whether the transcript changed since the last frame.
var grew = false;

fn addBlock(block: Block) ?*Block {
    blocks.append(allocator, block) catch return null;
    grew = true;
    return &blocks.items[blocks.items.len - 1];
}

fn note(line: []const u8) void {
    const block = addBlock(.{ .kind = .note }) orelse return;
    block.text.appendSlice(allocator, line) catch {};
}

const output_limit = 1 << 20;

// Output as a terminal shows it: a carriage return starts its line again.
fn appendOutput(list: *std.ArrayList(u8), bytes: []const u8) void {
    if (list.items.len > output_limit) return;
    var pieces = std.mem.splitScalar(u8, bytes, '\r');
    var first = true;
    while (pieces.next()) |piece| {
        if (!first and !std.mem.startsWith(u8, piece, "\n")) {
            const start = if (std.mem.lastIndexOfScalar(u8, list.items, '\n')) |newline| newline + 1 else 0;
            list.shrinkRetainingCapacity(start);
        }
        first = false;
        list.appendSlice(allocator, piece) catch return;
    }
    if (list.items.len > output_limit) list.appendSlice(allocator, "\n[the rest is not shown]\n") catch {};
    grew = true;
}

fn appendTo(kind: Kind, cell: u64, bytes: []const u8) void {
    const last = if (blocks.items.len > 0) &blocks.items[blocks.items.len - 1] else null;
    const block = if (last != null and last.?.kind == kind and last.?.cell == cell) last.? else addBlock(.{ .kind = kind, .cell = cell }) orelse return;
    appendOutput(&block.text, bytes);
}

fn findRun(kind: Kind, cell: u64) ?*Block {
    var index = blocks.items.len;
    while (index > 0) {
        index -= 1;
        const block = &blocks.items[index];
        if (block.kind == kind and block.cell == cell) return block;
    }
    return null;
}

fn clear() void {
    for (blocks.items) |*block| freeBlock(block);
    blocks.clearRetainingCapacity();
    request("forget", 0, "", &.{});
}

fn freeBlock(block: *Block) void {
    block.text.deinit(allocator);
    allocator.free(block.title);
    if (block.figure) |figure| {
        c.SDL_DestroyTexture(figure.texture);
        _ = c.unlink(figure.path.ptr);
        allocator.free(figure.path);
    }
    if (block.table) |table| {
        for (table.names.items) |name| allocator.free(name);
        table.names.deinit(allocator);
        table.numeric.deinit(allocator);
        table.page.deinit(allocator);
        table.cells.deinit(allocator);
        table.widths.deinit(allocator);
        allocator.destroy(table);
    }
}

// Tables: the kernel holds the frame; cyndi asks for the rows it shows.

const Table = struct {
    id: u64,
    rows: u64,
    names: std.ArrayList([:0]u8) = .empty,
    numeric: std.ArrayList(bool) = .empty,
    // The order shown, as the kernel's rows request takes it, and the one of the rows held.
    sort: i64 = 0,
    asked_sort: i64 = 0,
    offset: u64 = 0,
    count: u64 = 0,
    page: std.ArrayList(u8) = .empty,
    cells: std.ArrayList([]const u8) = .empty,
    waiting: bool = false,
    gone: bool = false,
    // Whether rows came, and the columns' widths, which the first page gives.
    loaded: bool = false,
    widths: std.ArrayList(f32) = .empty,
};

fn addTable(cell: u64, id: i64, rows: i64, columns: []const u8) void {
    const table = allocator.create(Table) catch return;
    table.* = .{ .id = @intCast(id), .rows = @intCast(rows) };
    var lines = std.mem.splitScalar(u8, columns, '\n');
    while (lines.next()) |line| {
        const space = std.mem.lastIndexOfScalar(u8, line, ' ') orelse continue;
        if (space + 1 == line.len) continue;
        table.names.append(allocator, allocator.dupeSentinel(u8, line[0..space], 0) catch continue) catch continue;
        table.numeric.append(allocator, std.mem.indexOfScalar(u8, "iuf", line[space + 1]) != null) catch {};
    }
    _ = addBlock(.{ .kind = .table, .cell = cell, .table = table });
}

fn findTable(id: u64) ?*Table {
    for (blocks.items) |block| {
        if (block.table) |table| if (table.id == id) return table;
    }
    return null;
}

fn takeRows(id: u64, offset: i64, count: i64, payload: []const u8) void {
    const table = findTable(id) orelse return;
    table.waiting = false;
    if (count == 0 and payload.len > 0) return setStatus(std.mem.trimEnd(u8, payload, "\n"));
    // Rows of an order since changed are asked for again.
    if (table.asked_sort != table.sort) return askRows(table, 0);
    table.page.clearRetainingCapacity();
    table.cells.clearRetainingCapacity();
    table.page.appendSlice(allocator, payload) catch return;
    var lines = std.mem.splitScalar(u8, table.page.items, '\n');
    var taken: u64 = 0;
    while (lines.next()) |line| {
        if (taken == count) break;
        var fields = std.mem.splitScalar(u8, line, '\t');
        for (0..table.names.items.len) |_| table.cells.append(allocator, fields.next() orelse "") catch return;
        taken += 1;
    }
    table.offset = @intCast(offset);
    table.count = taken;
    table.loaded = true;
}

// Figures: the kernel's RGBA file, a texture as long as its block.

fn addFigure(cell: u64, path: []const u8, width: i64, height: i64) void {
    const name = allocator.dupeSentinel(u8, path, 0) catch return;
    const size: usize = @intCast(width * height * 4);
    const pixels = allocator.alloc(u8, size) catch return allocator.free(name);
    defer allocator.free(pixels);
    const file = c.fopen(name.ptr, "rb") orelse return allocator.free(name);
    const read = c.fread(pixels.ptr, 1, size, file);
    _ = c.fclose(file);
    const texture = c.SDL_CreateTexture(renderer, c.SDL_PIXELFORMAT_ABGR8888, c.SDL_TEXTUREACCESS_STATIC, @intCast(width), @intCast(height));
    if (read != size or texture == null) return allocator.free(name);
    _ = c.SDL_UpdateTexture(texture, null, pixels.ptr, @intCast(width * 4));
    _ = c.SDL_SetTextureScaleMode(texture, c.SDL_ScaleModeLinear);
    _ = addBlock(.{ .kind = .figure, .cell = cell, .figure = .{ .texture = texture.?, .width = @intCast(width), .height = @intCast(height), .path = name } });
}

// What the kernel says.

var missing: std.ArrayList(u8) = .empty;
// What the packages list shows: the kernel's "NAME VERSION" lines, and the filter typed.
var distributions: std.ArrayList(u8) = .empty;
var distribution_filter: [64:0]u8 = @splat(0);
// What the download list shows: the kernel's paths, a line each, and the filter typed.
var files: std.ArrayList(u8) = .empty;
var file_filter: [64:0]u8 = @splat(0);
var installing = false;
// Run all's cells still to run: each cell's source as it was, and its first line.
const Pending = struct { source: []u8, line: i64 };
var queued: std.ArrayList(Pending) = .empty;

fn dropQueue() void {
    for (queued.items) |pending| allocator.free(pending.source);
    queued.clearRetainingCapacity();
}

fn runNext() void {
    if (queued.items.len == 0) return;
    const pending = queued.orderedRemove(0);
    defer allocator.free(pending.source);
    run(pending.source, pending.line);
}

// The kernel's messages (kernel.py's head).
const Message = enum { out, err, value, @"error", figure, table, rows, done, missing, pip, require, pipdone, saved, list, files };

fn message(kind: []const u8, number: u64, arguments: [3]i64, payload: []const u8) void {
    grew = true;
    switch (std.meta.stringToEnum(Message, kind) orelse return) {
        .out => appendTo(.out, number, payload),
        .err => appendTo(.err, number, payload),
        .value => appendTo(.value, number, payload),
        .@"error" => appendTo(.failure, number, payload),
        .figure => addFigure(number, payload, arguments[0], arguments[1]),
        .table => addTable(number, arguments[0], arguments[1], payload),
        .rows => takeRows(number, arguments[0], arguments[1], payload),
        .done => finished(number, arguments[0], arguments[1]),
        .missing => {
            missing.clearRetainingCapacity();
            missing.appendSlice(allocator, payload) catch {};
        },
        .pip => if (findRun(.pip, 0)) |block| appendOutput(&block.text, payload),
        .require => addRequirements(payload),
        .pipdone => {
            installing = false;
            // The installed list, open or not, as the install left it.
            request("list", 0, "", &.{});
            const block = findRun(.pip, 0) orelse return;
            block.status = arguments[0];
            block.milliseconds = @intCast(now() - block.started);
            if (payload.len > 0) appendOutput(&block.text, payload);
        },
        .list => {
            distributions.clearRetainingCapacity();
            distributions.appendSlice(allocator, payload) catch {};
        },
        .files => {
            files.clearRetainingCapacity();
            files.appendSlice(allocator, payload) catch {};
        },
        .saved => {
            if (arguments[0] != 0) return setStatus(payload);
            const path = allocator.dupeSentinel(u8, payload, 0) catch return;
            defer allocator.free(path);
            helper("download", path.ptr);
        },
    }
}

fn finished(cell: u64, status: i64, milliseconds: i64) void {
    const block = findRun(.run, cell) orelse return;
    block.status = status;
    block.milliseconds = milliseconds;
    interrupted_at = 0;
    if (status != 0) dropQueue();
    runNext();
}

// Whether a run has not ended.
fn cellRunning() bool {
    for (blocks.items) |block| {
        if (block.kind == .run and block.status == null) return true;
    }
    return false;
}

fn running() bool {
    return cellRunning() or queued.items.len > 0;
}

// Runs and interrupts.

var runs: u64 = 0;
// The transcript's width: a figure is drawn this wide when it is wider, so that
// it shows as Agg drew it, not scaled.
var figure_width: f32 = 0;
var interrupted_at: u64 = 0;

fn run(source: []const u8, line: i64) void {
    save();
    runs += 1;
    const block = addBlock(.{ .kind = .run, .cell = runs, .started = now() }) orelse return;
    block.title = allocator.dupe(u8, title(source)) catch &.{};
    request("run", runs, source, &.{ line, @intFromFloat(figure_width) });
}

// A cell that only has comments and blank lines.
fn blank(source: []const u8) bool {
    var lines = std.mem.tokenizeScalar(u8, source, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (trimmed.len > 0 and trimmed[0] != '#') return false;
    }
    return true;
}

fn runCurrent(advance: bool) void {
    const index = cellAt(c.cyndi_editor_cursor());
    const cell = cell_list.items[index];
    run(editorText()[cell.start..cell.end], cell.line);
    if (!advance) return;
    if (index + 1 < cell_list.items.len) {
        // To the line after the next cell's marker.
        const next = cell_list.items[index + 1];
        const text = editorText();
        c.cyndi_editor_move(if (std.mem.indexOfScalarPos(u8, text, next.start, '\n')) |newline| newline + 1 else text.len);
    } else {
        const text = editorText();
        const ending: [:0]const u8 = if (text.len > 0 and text[text.len - 1] != '\n') "\n\n# %%\n" else "\n# %%\n";
        // The cursor at the end, which the insertion moves past what it adds.
        c.cyndi_editor_move(text.len);
        c.cyndi_editor_insert(text.len, ending.ptr);
        edited();
    }
}

fn runAll() void {
    const text = editorText();
    cells(text, &cell_list);
    dropQueue();
    for (cell_list.items) |cell| {
        const source = text[cell.start..cell.end];
        if (blank(source)) continue;
        queued.append(allocator, .{ .source = allocator.dupe(u8, source) catch return, .line = cell.line }) catch return;
    }
    if (!cellRunning()) runNext();
}

// The first interrupt raises KeyboardInterrupt in the kernel's main thread
// (Python code at once, native code when its call returns); one a second
// later sends SIGINT, which takes back a cell waiting in a system call and
// ends a kernel computing in native code (the 500 ms rule).
fn interrupt() void {
    dropQueue();
    if (!cellRunning() or kernel == 0) return;
    if (interrupted_at != 0 and now() - interrupted_at >= 1000) {
        _ = c.kill(kernel, c.SIGINT);
        note("SIGINT sent: a cell waiting in a system call stops, a kernel computing in native code ends");
    } else if (interrupted_at == 0) {
        request("interrupt", 0, "", &.{});
        interrupted_at = now();
    }
}

fn restart() void {
    kernelEnded();
    note("restarted: the variables are gone");
    startKernel();
}

fn edited() void {
    unsaved = true;
    edited_at = now();
}

// pip, and the file's PEP 723 block.

var pip_line: [512:0]u8 = @splat(0);

fn pip(arguments: []const u8) void {
    if (installing or std.mem.trim(u8, arguments, " ").len == 0) return;
    const block = addBlock(.{ .kind = .pip, .started = now() }) orelse return;
    // Under the block's label, "pip": the header reads "pip install ARGUMENTS".
    block.title = std.fmt.allocPrint(allocator, "install {s}", .{arguments}) catch &.{};
    installing = true;
    request("pip", 0, arguments, &.{});
}

// The missing requirements, quoted for the pip line.
fn installMissing() void {
    var arguments: std.ArrayList(u8) = .empty;
    defer arguments.deinit(allocator);
    var lines = std.mem.tokenizeScalar(u8, missing.items, '\n');
    while (lines.next()) |line| {
        arguments.append(allocator, '\'') catch return;
        for (line) |byte| arguments.appendSlice(allocator, if (byte == '\'') "'\\''" else &[_]u8{byte}) catch return;
        arguments.appendSlice(allocator, "' ") catch return;
    }
    missing.clearRetainingCapacity();
    pip(arguments.items);
}

const block_start = "# /// script";
const block_end = "# ///";

// Adds the requirements an install brought (TOML strings, a line each) to
// the dependencies of the file's script block, which gains the list, as the
// file gains the block, where there is none.
fn addRequirements(requirements: []const u8) void {
    const text = editorText();
    var entries: std.ArrayList(u8) = .empty;
    defer entries.deinit(allocator);
    var inline_entries: std.ArrayList(u8) = .empty;
    defer inline_entries.deinit(allocator);
    var lines = std.mem.tokenizeScalar(u8, requirements, '\n');
    while (lines.next()) |requirement| {
        entries.print(allocator, "#   {s},\n", .{requirement}) catch return;
        inline_entries.print(allocator, "{s}, ", .{requirement}) catch return;
    }
    var in_block = false;
    var listed = false;
    var file_lines = std.mem.splitScalar(u8, text, '\n');
    while (file_lines.next()) |raw| {
        const at = @intFromPtr(raw.ptr) - @intFromPtr(text.ptr);
        const line = std.mem.trimEnd(u8, raw, " \r");
        if (!in_block) {
            in_block = std.mem.eql(u8, line, block_start);
        } else if (std.mem.eql(u8, line, block_end)) {
            if (listed) return; // A list that never closes: the block is the user's to mend.
            const list = std.fmt.allocPrint(allocator, "# dependencies = [\n{s}# ]\n", .{entries.items}) catch return;
            defer allocator.free(list);
            return insertAt(at, list);
        } else if (std.mem.startsWith(u8, line, "# dependencies = [")) {
            // On one line, the new ones go first in it.
            if (std.mem.endsWith(u8, line, "]")) return insertAt(at + "# dependencies = [".len, inline_entries.items);
            listed = true;
        } else if (listed and std.mem.eql(u8, std.mem.trim(u8, line, " "), "# ]")) {
            return insertAt(at, entries.items);
        }
    }
    // No block: one at the file's head, after a #! line.
    const head = if (std.mem.startsWith(u8, text, "#!")) (if (std.mem.indexOfScalar(u8, text, '\n')) |newline| newline + 1 else text.len) else 0;
    const block = std.fmt.allocPrint(allocator, "{s}\n# dependencies = [\n{s}# ]\n{s}\n", .{ block_start, entries.items, block_end }) catch return;
    defer allocator.free(block);
    insertAt(head, block);
}

fn insertAt(offset: usize, inserted: []const u8) void {
    const text = allocator.dupeSentinel(u8, inserted, 0) catch return;
    defer allocator.free(text);
    c.cyndi_editor_insert(offset, text.ptr);
    edited();
}

// Programs cyndi runs beside the kernel: download and upload, one at a time.

var helper_pid: c.pid_t = 0;
var helper_fd: c_int = -1;
var helper_output: std.ArrayList(u8) = .empty;

fn helper(program: [*:0]const u8, argument: [*:0]const u8) void {
    if (helper_pid != 0) return setStatus("wait for the download or upload to end");
    var fds: [2]c_int = undefined;
    if (c.pipe(&fds) != 0) return;
    var arguments = [_:null]?[*:0]const u8{ program, argument };
    var actions: c.posix_spawn_file_actions_t = undefined;
    _ = c.posix_spawn_file_actions_init(&actions);
    _ = c.posix_spawn_file_actions_adddup2(&actions, fds[1], 1);
    _ = c.posix_spawn_file_actions_adddup2(&actions, fds[1], 2);
    _ = c.posix_spawn_file_actions_addclose(&actions, fds[0]);
    _ = c.posix_spawn_file_actions_addclose(&actions, fds[1]);
    const failed = c.posix_spawnp(&helper_pid, program, &actions, null, @ptrCast(&arguments), c.environ);
    _ = c.posix_spawn_file_actions_destroy(&actions);
    _ = c.close(fds[1]);
    if (failed != 0) {
        helper_pid = 0;
        _ = c.close(fds[0]);
        return setStatus("cannot start download or upload: the transfer package has them");
    }
    _ = c.fcntl(fds[0], c.F_SETFL, c.O_NONBLOCK);
    helper_fd = fds[0];
    helper_output.clearRetainingCapacity();
}

fn pollHelper() void {
    if (helper_pid == 0) return;
    var bytes: [4096]u8 = undefined;
    while (true) {
        const count = c.read(helper_fd, &bytes, bytes.len);
        if (count > 0) {
            helper_output.appendSlice(allocator, bytes[0..@intCast(count)]) catch {};
            setStatus(lastLine(helper_output.items));
            continue;
        }
        if (count < 0) return;
        break;
    }
    _ = c.close(helper_fd);
    _ = c.waitpid(helper_pid, null, 0);
    helper_pid = 0;
    note(lastLine(helper_output.items));
}

fn lastLine(bytes: []const u8) []const u8 {
    const trimmed = std.mem.trimEnd(u8, bytes, "\n");
    return if (std.mem.lastIndexOfScalar(u8, trimmed, '\n')) |newline| trimmed[newline + 1 ..] else trimmed;
}

// The console, a shell under the transcript, and the cyndi command's interface to this window
// (README.md): a local socket, whose path the console's shell has in CYNDI_SOCKET. A request
// is a line, "VERB [ARGUMENT]", then the text of a cell for write and add; the answer is text,
// and an error's first line starts "cyndi: ".

var console_open = false;
var listener: c_int = -1;
var control_path: [:0]u8 = undefined;
const Client = struct {
    fd: c_int,
    request: std.ArrayList(u8) = .empty,
    // Read until its end, then answered, or waiting for a run (run), for run all (all).
    state: enum { reading, run, all } = .reading,
    run: u64 = 0,
};
var clients: std.ArrayList(Client) = .empty;
const verbs = [_][]const u8{ "cells", "read", "write", "add", "run", "output" };

fn toggleConsole() void {
    console_open = !console_open;
    if (!console_open or c.cyndi_console_running()) return;
    if (!listen() or !c.cyndi_console_start(control_path.ptr)) setStatus("the console cannot start");
}

fn listen() bool {
    if (listener >= 0) return true;
    const path = std.fmt.allocPrintSentinel(allocator, "/tmp/cyndi-{d}.socket", .{c.getpid()}, 0) catch return false;
    var address = std.mem.zeroes(c.struct_sockaddr_un);
    if (path.len >= address.sun_path.len) return false;
    address.sun_family = c.AF_UNIX;
    @memcpy(address.sun_path[0..path.len], path);
    _ = c.unlink(path.ptr);
    const fd = c.socket(c.AF_UNIX, c.SOCK_STREAM | c.SOCK_CLOEXEC, 0);
    if (fd < 0) return false;
    if (c.bind(fd, @ptrCast(&address), @sizeOf(c.struct_sockaddr_un)) != 0 or c.listen(fd, 8) != 0) {
        _ = c.close(fd);
        return false;
    }
    _ = c.fcntl(fd, c.F_SETFL, c.O_NONBLOCK);
    listener = fd;
    control_path = path;
    return true;
}

// New requests, read ones answered, runs waited for; whether any was answered.
fn serveControl() bool {
    if (listener < 0) return false;
    while (true) {
        const fd = c.accept4(listener, null, null, c.SOCK_CLOEXEC);
        if (fd < 0) break;
        _ = c.fcntl(fd, c.F_SETFL, c.O_NONBLOCK);
        clients.append(allocator, .{ .fd = fd }) catch {
            _ = c.close(fd);
        };
    }
    var answered = false;
    var index: usize = 0;
    while (index < clients.items.len) {
        const client = &clients.items[index];
        if (if (client.state == .reading) readRequest(client) else ranFor(client)) {
            _ = c.close(client.fd);
            client.request.deinit(allocator);
            _ = clients.swapRemove(index);
            answered = true;
        } else index += 1;
    }
    return answered;
}

fn readRequest(client: *Client) bool {
    var bytes: [4096]u8 = undefined;
    while (true) {
        const count = c.read(client.fd, &bytes, bytes.len);
        if (count > 0) {
            client.request.appendSlice(allocator, bytes[0..@intCast(count)]) catch return true;
            continue;
        }
        return count == 0 and handle(client);
    }
}

// Whether the run the client waits for ended, its tables' first rows come: then its answer.
fn ranFor(client: *Client) bool {
    if (client.state == .all and running()) return false;
    var first: u64 = client.run;
    while (first <= runs) : (first += 1) {
        const block = findRun(.run, first) orelse continue;
        if (block.status == null) return false;
        for (blocks.items) |*other| {
            const table = other.table orelse continue;
            if (other.cell != first or table.loaded or table.gone) continue;
            askRows(table, 0);
            return false;
        }
        if (client.state == .run) break;
    }
    var reply: std.ArrayList(u8) = .empty;
    defer reply.deinit(allocator);
    var run_number = client.run;
    while (run_number <= runs) : (run_number += 1) {
        runOutput(&reply, run_number);
        if (client.state == .run) break;
    }
    answer(client.fd, reply.items);
    return true;
}

fn answer(fd: c_int, text: []const u8) void {
    _ = c.fcntl(fd, c.F_SETFL, @as(c_int, 0));
    var at: usize = 0;
    while (at < text.len) {
        const written = c.write(fd, text[at..].ptr, text.len - at);
        if (written <= 0) return;
        at += @intCast(written);
    }
}

// A request, whole: answered (true), or a run it waits for.
fn handle(client: *Client) bool {
    const asked = client.request.items;
    const end = std.mem.indexOfScalar(u8, asked, '\n') orelse asked.len;
    var words = std.mem.tokenizeScalar(u8, asked[0..end], ' ');
    const verb = words.next() orelse "";
    const argument = words.next() orelse "";
    const body = if (end < asked.len) asked[end + 1 ..] else "";
    var reply: std.ArrayList(u8) = .empty;
    defer reply.deinit(allocator);
    const text = editorText();
    cells(text, &cell_list);
    const number = std.fmt.parseInt(usize, argument, 10) catch 0;
    const known = number >= 1 and number <= cell_list.items.len;
    if (std.mem.eql(u8, verb, "cells")) {
        const said = std.mem.sliceTo(&status_line, 0);
        reply.print(allocator, "{s}, {d} cells, {s}; kernel {s}{s}{s}\n", .{ std.fs.path.basename(file_path), cell_list.items.len,
            if (unsaved) "edited" else "saved", if (kernel == 0) "ended" else if (running()) "running" else "ready",
            if (said.len > 0) "; " else "", said }) catch {};
        for (cell_list.items, 1..) |cell, index| {
            const source = text[cell.start..cell.end];
            reply.print(allocator, "{d}: {s} (lines {d}-{d})\n", .{ index, if (blank(source)) "(comments)" else title(source),
                cell.line, cell.line + @as(i64, @intCast(std.mem.count(u8, std.mem.trimEnd(u8, source, "\n"), "\n"))) }) catch {};
        }
    } else if (std.mem.eql(u8, verb, "read") and known) {
        const cell = cell_list.items[number - 1];
        reply.appendSlice(allocator, text[cell.start..cell.end]) catch {};
    } else if ((std.mem.eql(u8, verb, "write") and known) or std.mem.eql(u8, verb, "add")) {
        // A cell after the first starts with its "# %%" line, which cyndi adds if the text has none.
        const adding = std.mem.eql(u8, verb, "add");
        const index = if (adding) cell_list.items.len else number - 1;
        const start = if (adding) text.len else cell_list.items[index].start;
        const stop = if (adding) text.len else cell_list.items[index].end;
        var changed: std.ArrayList(u8) = .empty;
        defer changed.deinit(allocator);
        changed.appendSlice(allocator, text[0..start]) catch {};
        if (changed.items.len > 0 and changed.items[changed.items.len - 1] != '\n') changed.append(allocator, '\n') catch {};
        if (index > 0 and !std.mem.startsWith(u8, body, "# %%")) changed.appendSlice(allocator, "# %%\n") catch {};
        changed.appendSlice(allocator, body) catch {};
        if (body.len > 0 and body[body.len - 1] != '\n') changed.append(allocator, '\n') catch {};
        changed.appendSlice(allocator, text[stop..]) catch {};
        if (!c.cyndi_editor_replace(changed.items.ptr, changed.items.len)) {
            reply.appendSlice(allocator, "cyndi: out of memory\n") catch {};
        } else {
            edited();
            reply.print(allocator, "{d}\n", .{index + 1}) catch {};
        }
    } else if (std.mem.eql(u8, verb, "run") and (known or std.mem.eql(u8, argument, "all"))) {
        client.run = runs + 1;
        if (known) {
            const cell = cell_list.items[number - 1];
            run(text[cell.start..cell.end], cell.line);
            client.state = .run;
        } else {
            runAll();
            client.state = .all;
        }
        return false;
    } else if (std.mem.eql(u8, verb, "output")) {
        // A run's, by its number in the transcript, else the last run's or install's.
        var index = blocks.items.len;
        while (number == 0 and index > 0) {
            index -= 1;
            if (blocks.items[index].kind == .pip) {
                const block = &blocks.items[index];
                reply.print(allocator, "pip {s}: {s}\n{s}", .{ block.title, outcome(block), block.text.items }) catch {};
                break;
            }
            if (blocks.items[index].kind == .run) break;
        }
        if (reply.items.len == 0) runOutput(&reply, if (number > 0) number else runs);
    } else if (for (verbs) |known_verb| {
        if (std.mem.eql(u8, verb, known_verb)) break true;
    } else false) {
        reply.print(allocator, "cyndi: no cell {s} (cyndi cells lists them)\n", .{argument}) catch {};
    } else {
        reply.print(allocator, "cyndi: no such request: {s}\nusage: cyndi cells | read N | write N | add | run N | run all | output [RUN]\n", .{verb}) catch {};
    }
    answer(client.fd, reply.items);
    return true;
}

// A run as the transcript shows it, in text: its header, what it printed, its value or error,
// a table's first rows, that it drew a figure.
fn runOutput(reply: *std.ArrayList(u8), number: u64) void {
    const header = findRun(.run, number) orelse {
        if (number == 0) reply.appendSlice(allocator, "cyndi: nothing has run yet\n") catch {} else reply.print(allocator, "cyndi: no run {d}\n", .{number}) catch {};
        return;
    };
    reply.print(allocator, "[{d}] {s}: {s}\n", .{ number, header.title, outcome(header) }) catch {};
    for (blocks.items) |*block| {
        if (block.cell != number) continue;
        switch (block.kind) {
            .out, .err, .value, .failure => reply.appendSlice(allocator, block.text.items) catch {},
            .figure => reply.print(allocator, "a figure, {d} by {d}\n", .{ block.figure.?.width, block.figure.?.height }) catch {},
            .table => {
                const table = block.table.?;
                reply.print(allocator, "a table of {d} rows, {d} columns; the first {d}:\n", .{ table.rows, table.names.items.len, table.count }) catch {};
                for (table.names.items, 0..) |name, column| reply.print(allocator, "{s}{s}", .{ if (column > 0) "\t" else "", name }) catch {};
                reply.append(allocator, '\n') catch {};
                for (table.cells.items, 0..) |field, at| {
                    const column = at % table.names.items.len;
                    reply.print(allocator, "{s}{s}{s}", .{ if (column > 0) "\t" else "", field, if (column + 1 == table.names.items.len) "\n" else "" }) catch {};
                }
            },
            else => {},
        }
        if (reply.items.len > 0 and reply.items[reply.items.len - 1] != '\n') reply.append(allocator, '\n') catch {};
    }
}

fn outcome(block: *const Block) []const u8 {
    const status = block.status orelse return "running";
    return switch (status) {
        0 => "done",
        1 => "failed",
        2 => "interrupted",
        -1 => "ended with the kernel",
        else => "failed",
    };
}

// The cyndi command, in the console: a request to the window CYNDI_SOCKET names, the text of
// a cell for write and add on standard input; the answer on standard output. 1 for an error.
fn ask(socket: [*:0]const u8, verb: []const u8, argument: []const u8) u8 {
    var address = std.mem.zeroes(c.struct_sockaddr_un);
    const path = std.mem.span(socket);
    if (path.len >= address.sun_path.len) return 1;
    address.sun_family = c.AF_UNIX;
    @memcpy(address.sun_path[0..path.len], path);
    const fd = c.socket(c.AF_UNIX, c.SOCK_STREAM, 0);
    if (fd < 0 or c.connect(fd, @ptrCast(&address), @sizeOf(c.struct_sockaddr_un)) != 0) {
        _ = c.fprintf(c.stderr, "cyndi: no cyndi window at %s\n", socket);
        return 1;
    }
    var asked: std.ArrayList(u8) = .empty;
    asked.print(allocator, "{s} {s}\n", .{ verb, argument }) catch return 1;
    if (std.mem.eql(u8, verb, "write") or std.mem.eql(u8, verb, "add")) {
        var bytes: [4096]u8 = undefined;
        while (true) {
            const count = c.read(0, &bytes, bytes.len);
            if (count <= 0) break;
            asked.appendSlice(allocator, bytes[0..@intCast(count)]) catch return 1;
        }
    }
    answer(fd, asked.items);
    _ = c.shutdown(fd, c.SHUT_WR);
    var failed = false;
    var first = true;
    var bytes: [4096]u8 = undefined;
    while (true) {
        const count = c.read(fd, &bytes, bytes.len);
        if (count <= 0) break;
        const chunk = bytes[0..@intCast(count)];
        if (first) failed = std.mem.startsWith(u8, chunk, "cyndi: ");
        first = false;
        _ = c.write(if (failed) 2 else 1, chunk.ptr, chunk.len);
    }
    return if (failed) 1 else 0;
}

// Drawing.

// A terminal's look: square corners, one-pixel borders, the palette.
fn style() void {
    const s: *c.ImGuiStyle = c.igGetStyle();
    s.WindowRounding = 0;
    s.ChildRounding = 0;
    s.FrameRounding = 0;
    s.PopupRounding = 0;
    s.ScrollbarRounding = 0;
    s.GrabRounding = 0;
    s.TabRounding = 0;
    s.WindowBorderSize = 0;
    s.FrameBorderSize = 1;
    s.WindowPadding = .{ .x = 10, .y = 8 };
    s.FramePadding = .{ .x = 8, .y = 3 };
    s.CellPadding = .{ .x = 8, .y = 2 };
    s.ItemSpacing = .{ .x = 8, .y = 6 };
    s.ScrollbarSize = 10;
    const colours = [_]struct { c_int, c.ImVec4_c }{
        .{ c.ImGuiCol_Text, text_colour },          .{ c.ImGuiCol_TextDisabled, muted },
        .{ c.ImGuiCol_WindowBg, background },       .{ c.ImGuiCol_ChildBg, background },
        .{ c.ImGuiCol_PopupBg, panel },             .{ c.ImGuiCol_Border, muted },
        .{ c.ImGuiCol_FrameBg, panel },             .{ c.ImGuiCol_FrameBgHovered, raised },
        .{ c.ImGuiCol_FrameBgActive, raised },      .{ c.ImGuiCol_Button, panel },
        .{ c.ImGuiCol_ButtonHovered, muted },       .{ c.ImGuiCol_ButtonActive, accent },
        .{ c.ImGuiCol_Header, panel },              .{ c.ImGuiCol_HeaderHovered, raised },
        .{ c.ImGuiCol_HeaderActive, raised },       .{ c.ImGuiCol_TableHeaderBg, panel },
        .{ c.ImGuiCol_TableRowBgAlt, panel },       .{ c.ImGuiCol_Separator, muted },
        .{ c.ImGuiCol_ScrollbarBg, background },    .{ c.ImGuiCol_ScrollbarGrab, muted },
        .{ c.ImGuiCol_ScrollbarGrabHovered, text_colour }, .{ c.ImGuiCol_ScrollbarGrabActive, accent },
        .{ c.ImGuiCol_TextSelectedBg, muted },      .{ c.ImGuiCol_NavCursor, accent },
        .{ c.ImGuiCol_TableBorderLight, panel },    .{ c.ImGuiCol_TableBorderStrong, muted },
        .{ c.ImGuiCol_InputTextCursor, accent },
    };
    for (colours) |entry| s.Colors[@intCast(entry[0])] = entry[1];
}

fn textBlock(bytes: []const u8, ink: c.ImVec4_c) void {
    const start = c.igGetCursorPos();
    const width = c.igGetContentRegionAvail().x;
    c.igPushStyleColor_Vec4(c.ImGuiCol_Text, ink);
    c.igTextUnformatted(bytes.ptr, bytes.ptr + bytes.len);
    c.igPopStyleColor(1);
    const after = c.igGetCursorPos();
    // Its copy button, at the right of its first line.
    c.igSetCursorPos(.{ .x = start.x + width - 44, .y = start.y });
    if (c.igSmallButton("copy")) {
        const copied = allocator.dupeSentinel(u8, bytes, 0) catch return;
        defer allocator.free(copied);
        c.igSetClipboardText(copied.ptr);
    }
    // Back under the text, which an item has to take for ImGui to count it in.
    c.igSetCursorPos(after);
    c.igDummy(.{ .x = 0, .y = 0 });
}

fn runHeader(block: *const Block) void {
    var line: [128]u8 = undefined;
    c.igTextColored(accent, "%s", if (block.kind == .run) (printZ(&line, "[{d}]", .{block.cell})).ptr else "pip");
    c.igSameLine(0, -1);
    c.igTextUnformatted(block.title.ptr, block.title.ptr + block.title.len);
    c.igSameLine(0, -1);
    const elapsed: i64 = if (block.status == null) @intCast(now() - block.started) else block.milliseconds;
    const seconds = @as(f64, @floatFromInt(elapsed)) / 1000;
    const state = if (block.status) |status| switch (status) {
        0 => printZ(&line, "{d:.1} s", .{seconds}),
        1 => printZ(&line, "failed, {d:.1} s", .{seconds}),
        2 => printZ(&line, "interrupted, {d:.1} s", .{seconds}),
        -1 => printZ(&line, "ended with the kernel", .{}),
        else => printZ(&line, "status {d}, {d:.1} s", .{ status, seconds }),
    } else printZ(&line, "running {d:.0} s", .{seconds});
    c.igTextColored(if (block.status == null) accent else muted, "%s", state.ptr);
}

fn printZ(buffer: []u8, comptime format: []const u8, arguments: anytype) [:0]const u8 {
    const written = std.fmt.bufPrint(buffer[0 .. buffer.len - 1], format, arguments) catch buffer[0..0];
    buffer[written.len] = 0;
    return buffer[0..written.len :0];
}

fn figureBlock(block: *const Block, index: usize) void {
    const figure = block.figure.?;
    const width: f32 = @floatFromInt(figure.width);
    const height: f32 = @floatFromInt(figure.height);
    const scale = @min(1, c.igGetContentRegionAvail().x / width);
    c.igImage(.{ ._TexData = null, ._TexID = @intFromPtr(figure.texture) }, .{ .x = width * scale, .y = height * scale }, .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 1 });
    if (c.igSmallButton("save png")) {
        var name: [256]u8 = undefined;
        const destination = printZ(&name, "figure-{d}-{d}.png", .{ block.cell, index });
        var payload: [4096]u8 = undefined;
        request("png", 0, printZ(&payload, "{s}\n{s}", .{ figure.path, destination }), &.{ figure.width, figure.height });
    }
}

// A table shows a page of its rows at a time, which the kernel sends, and
// turns its pages with its arrows: it has no scrolling of its own, which
// would take the transcript's wheel.
const page_rows = 12;

fn tableBlock(table: *Table) void {
    var line: [128]u8 = undefined;
    const columns = @min(table.names.items.len, 512);
    c.igTextColored(muted, "%s", printZ(&line, "{d} rows, {d} columns{s}", .{ table.rows, columns, if (table.gone) " (gone: the kernel let go of it)" else "" }).ptr);
    if (!table.gone) {
        c.igSameLine(0, -1);
        if (c.igSmallButton("save csv")) request("csv", table.id, printZ(&line, "table-{d}.csv", .{table.id}), &.{});
    }
    if (columns == 0) return;
    if (!table.loaded) return askRows(table, 0);
    if (table.rows > page_rows) pager(table);
    // Each column as wide as its first page's widest cell, or its name and the sort's arrow.
    const padding = 2 * c.igGetStyle().*.CellPadding.x;
    if (table.widths.items.len == 0) {
        for (table.names.items[0..columns], 0..) |name, column| {
            var width = c.igCalcTextSize(name.ptr, null, false, -1).x + c.igGetFontSize();
            for (0..table.count) |row| {
                const cell = table.cells.items[row * table.names.items.len + column];
                width = @max(width, c.igCalcTextSize(cell.ptr, cell.ptr + cell.len, false, -1).x);
            }
            table.widths.append(allocator, width + padding) catch return;
        }
    }
    const shown: f32 = @floatFromInt(@min(table.rows, page_rows) + 1);
    const height = shown * (c.igGetTextLineHeight() + 2 * c.igGetStyle().*.CellPadding.y) + c.igGetStyle().*.ScrollbarSize + 4;
    const flags = c.ImGuiTableFlags_ScrollX | c.ImGuiTableFlags_BordersInnerV | c.ImGuiTableFlags_RowBg |
        c.ImGuiTableFlags_Resizable | c.ImGuiTableFlags_Sortable | c.ImGuiTableFlags_SortTristate | c.ImGuiTableFlags_SizingFixedFit;
    if (!c.igBeginTable("frame", @intCast(columns), flags, .{ .x = 0, .y = height }, 0)) return;
    defer c.igEndTable();
    for (table.names.items[0..columns], table.widths.items) |name, width| c.igTableSetupColumn(name.ptr, c.ImGuiTableColumnFlags_WidthFixed, width, 0);
    c.igTableHeadersRow();
    const specs = c.igTableGetSortSpecs();
    if (specs != null and specs.*.SpecsDirty) {
        table.sort = 0;
        if (specs.*.SpecsCount > 0) {
            const spec = specs.*.Specs[0];
            const column: i64 = spec.ColumnIndex + 1;
            table.sort = if (spec.SortDirection == c.ImGuiSortDirection_Descending) -column else column;
        }
        specs.*.SpecsDirty = false;
        askRows(table, 0);
    }
    // The page held until the next comes: no row is ever blank while it does.
    for (0..table.count) |row| {
        c.igTableNextRow(0, 0);
        for (0..columns) |column| {
            _ = c.igTableNextColumn();
            const cell = table.cells.items[row * table.names.items.len + column];
            if (table.numeric.items[column]) {
                const width = c.igCalcTextSize(cell.ptr, cell.ptr + cell.len, false, -1).x;
                const room = c.igGetContentRegionAvail().x;
                if (room > width) c.igSetCursorPosX(c.igGetCursorPosX() + room - width);
            }
            c.igTextUnformatted(cell.ptr, cell.ptr + cell.len);
        }
    }
}

// Rows FIRST-LAST of ROWS, and the arrows to the first, previous, next and last pages.
fn pager(table: *Table) void {
    var line: [128]u8 = undefined;
    const last_page = (table.rows - 1) / page_rows * page_rows;
    c.igBeginDisabled(table.waiting or table.gone);
    defer c.igEndDisabled();
    for ([_]struct { [*:0]const u8, u64 }{
        .{ "<<", 0 }, .{ "<", table.offset -| page_rows }, .{ ">", @min(table.offset + page_rows, last_page) }, .{ ">>", last_page },
    }, 0..) |arrow, index| {
        if (index == 2) {
            c.igSameLine(0, -1);
            c.igTextColored(muted, "%s", printZ(&line, "rows {d}-{d} of {d}", .{ table.offset + 1, table.offset + table.count, table.rows }).ptr);
        }
        if (index > 0) c.igSameLine(0, -1);
        if (c.igSmallButton(arrow[0]) and arrow[1] != table.offset) askRows(table, arrow[1]);
    }
}

// A page of rows from offset, in the order the table shows, unless one is on its way.
fn askRows(table: *Table, offset: u64) void {
    if (table.waiting or table.gone or kernel == 0) return;
    table.waiting = true;
    table.asked_sort = table.sort;
    request("rows", table.id, "", &.{ @intCast(offset), page_rows, table.sort });
}

// The quit button's, which on the page leads back to the shell.
var quitting = false;

fn toolbar() void {
    c.igAlignTextToFramePadding();
    c.igTextColored(accent, "cyndi");
    c.igSameLine(0, -1);
    c.igTextColored(if (unsaved) accent else muted, "%s%s", std.fs.path.basename(file_path).ptr, if (unsaved) "*".ptr else "".ptr);
    c.igSameLine(0, 16);
    if (c.igButton("run", .{ .x = 0, .y = 0 })) runCurrent(false);
    c.igSameLine(0, -1);
    if (c.igButton("run all", .{ .x = 0, .y = 0 })) runAll();
    c.igSameLine(0, -1);
    if (c.igButton("interrupt", .{ .x = 0, .y = 0 })) interrupt();
    c.igSameLine(0, -1);
    if (c.igButton("restart", .{ .x = 0, .y = 0 })) restart();
    c.igSameLine(0, -1);
    if (c.igButton("clear", .{ .x = 0, .y = 0 })) clear();
    c.igSameLine(0, -1);
    if (c.igButton("quit", .{ .x = 0, .y = 0 })) quitting = true;
    c.igSameLine(0, -1);
    // The picker at once; the file keeps its name, beside the file, and upload says where.
    if (c.igButton("upload", .{ .x = 0, .y = 0 })) helper("upload", folder.ptr);
    c.igSameLine(0, -1);
    if (c.igButton("download", .{ .x = 0, .y = 0 })) {
        request("files", 0, "", &.{});
        _ = c.igOpenPopup_Str("download", 0);
    }
    downloadList();
    c.igSameLine(0, -1);
    // On, in the accent; the mode is in the status line.
    const vim = c.cyndi_vim_mode()[0] != 0;
    if (vim) c.igPushStyleColor_Vec4(c.ImGuiCol_Text, accent);
    if (c.igButton("vim", .{ .x = 0, .y = 0 })) c.cyndi_vim_toggle();
    if (vim) c.igPopStyleColor(1);
    c.igSameLine(0, -1);
    const open = console_open;
    if (open) c.igPushStyleColor_Vec4(c.ImGuiCol_Text, accent);
    if (c.igButton("console", .{ .x = 0, .y = 0 })) toggleConsole();
    if (open) c.igPopStyleColor(1);
    c.igSameLine(0, 16);
    c.igTextUnformatted("pip install", null);
    c.igSameLine(0, -1);
    c.igBeginDisabled(installing);
    c.igSetNextItemWidth(@max(80, c.igGetContentRegionAvail().x - 170));
    const entered = c.igInputTextWithHint("##pip", "package ...", &pip_line, pip_line.len + 1, c.ImGuiInputTextFlags_EnterReturnsTrue, null, null);
    c.igSameLine(0, -1);
    if (c.igButton("install", .{ .x = 0, .y = 0 }) or entered) {
        pip(std.mem.sliceTo(&pip_line, 0));
        pip_line[0] = 0;
    }
    c.igEndDisabled();
    c.igSameLine(0, -1);
    if (c.igButton("installed", .{ .x = 0, .y = 0 })) {
        request("list", 0, "", &.{});
        _ = c.igOpenPopup_Str("installed", 0);
    }
    installedList();
    if (missing.items.len > 0) {
        c.igAlignTextToFramePadding();
        c.igTextColored(accent, "missing:");
        var lines = std.mem.tokenizeScalar(u8, missing.items, '\n');
        while (lines.next()) |requirement| {
            c.igSameLine(0, -1);
            c.igTextUnformatted(requirement.ptr, requirement.ptr + requirement.len);
        }
        c.igSameLine(0, -1);
        c.igBeginDisabled(installing);
        if (c.igButton("install them", .{ .x = 0, .y = 0 })) installMissing();
        c.igEndDisabled();
    }
}

// The transcript's furthest scroll a frame ago.
var transcript_end: f32 = 0;

// The files under HOME (and the file's own folder), those the filter names: a click offers one
// to the browser, which saves it on the computer.
fn downloadList() void {
    if (!c.igBeginPopup("download", 0)) return;
    defer c.igEndPopup();
    c.igTextColored(muted, "a file to save on your computer");
    if (c.igIsWindowAppearing()) c.igSetKeyboardFocusHere(0);
    c.igSetNextItemWidth(480);
    _ = c.igInputTextWithHint("##filter", "filter", &file_filter, file_filter.len + 1, 0, null, null);
    const wanted = std.mem.sliceTo(&file_filter, 0);
    if (!c.igBeginChild_Str("files", .{ .x = 480, .y = 400 }, 0, 0)) return c.igEndChild();
    defer c.igEndChild();
    var lines = std.mem.tokenizeScalar(u8, files.items, '\n');
    while (lines.next()) |path| {
        if (std.ascii.findIgnoreCase(path, wanted) == null) continue;
        var name: [4096]u8 = undefined;
        if (c.igSelectable_Bool(printZ(&name, "{s}", .{path}).ptr, false, 0, .{ .x = 0, .y = 0 })) {
            helper("download", printZ(&name, "{s}", .{path}).ptr);
            c.igCloseCurrentPopup();
        }
    }
}

// The installed distributions and their versions, those the filter names.
fn installedList() void {
    if (!c.igBeginPopup("installed", 0)) return;
    defer c.igEndPopup();
    if (c.igIsWindowAppearing()) c.igSetKeyboardFocusHere(0);
    c.igSetNextItemWidth(360);
    _ = c.igInputTextWithHint("##filter", "filter", &distribution_filter, distribution_filter.len + 1, 0, null, null);
    const wanted = std.mem.sliceTo(&distribution_filter, 0);
    if (!c.igBeginTable("distributions", 2, c.ImGuiTableFlags_ScrollY | c.ImGuiTableFlags_RowBg, .{ .x = 360, .y = 400 }, 0)) return;
    defer c.igEndTable();
    var lines = std.mem.tokenizeScalar(u8, distributions.items, '\n');
    while (lines.next()) |line| {
        const space = std.mem.lastIndexOfScalar(u8, line, ' ') orelse continue;
        if (std.ascii.findIgnoreCase(line[0..space], wanted) == null) continue;
        c.igTableNextRow(0, 0);
        _ = c.igTableNextColumn();
        c.igTextUnformatted(line.ptr, line.ptr + space);
        _ = c.igTableNextColumn();
        c.igPushStyleColor_Vec4(c.ImGuiCol_Text, muted);
        c.igTextUnformatted(line.ptr + space + 1, line.ptr + line.len);
        c.igPopStyleColor(1);
    }
}

// What an empty transcript says: the keys, how files come in and go out, the console.
const hint =
    \\Ctrl+Enter runs the cell under the cursor, Shift+Enter runs it and goes on,
    \\Ctrl+Shift+Enter runs them all, Ctrl+. interrupts.
    \\
    \\Files: upload brings one from your computer beside this file; download saves
    \\one from here on your computer, as each table's save csv and figure's save png do.
    \\
    \\The console opens a shell under this transcript, where the cyndi command (and Pi,
    \\amy install pi-dolly) lists, changes, adds and runs this file's cells.
;

fn transcript() void {
    if (blocks.items.len == 0) c.igTextColored(muted, "%s", @as([*:0]const u8, hint));
    // At its end, it stays there as it grows (a table's rows come frames
    // after it); scrolled up, it stays put.
    const following = c.igGetScrollY() >= transcript_end - 4;
    for (blocks.items, 0..) |*block, index| {
        c.igPushID_Int(@intCast(index));
        defer c.igPopID();
        switch (block.kind) {
            .run, .pip => {
                if (index > 0) c.igSpacing();
                runHeader(block);
                if (block.kind == .pip and block.text.items.len > 0) textBlock(block.text.items, muted);
            },
            .note => c.igTextColored(muted, "%.*s", @as(c_int, @intCast(block.text.items.len)), block.text.items.ptr),
            .out, .value => textBlock(block.text.items, text_colour),
            .err => textBlock(block.text.items, muted),
            .failure => textBlock(block.text.items, accent),
            .figure => figureBlock(block, index),
            .table => tableBlock(block.table.?),
        }
    }
    if (following and c.igGetScrollMaxY() > c.igGetScrollY()) c.igSetScrollHereY(1);
    transcript_end = c.igGetScrollMaxY();
    grew = false;
}

fn frame() void {
    c.igSetNextWindowPos(.{ .x = 0, .y = 0 }, c.ImGuiCond_Always, .{ .x = 0, .y = 0 });
    c.igSetNextWindowSize(c.igGetMainViewport().*.Size, c.ImGuiCond_Always);
    _ = c.igBegin("cyndi", null, c.ImGuiWindowFlags_NoDecoration | c.ImGuiWindowFlags_NoMove | c.ImGuiWindowFlags_NoSavedSettings |
        c.ImGuiWindowFlags_NoBringToFrontOnFocus | c.ImGuiWindowFlags_NoScrollWithMouse);
    toolbar();
    c.igSeparator();
    // Below the panes: a spacing, the separator's pixel, a spacing and the status line, which the
    // window holds exactly (a few pixels more let the wheel move the whole window).
    const footer = c.igGetFrameHeightWithSpacing() + c.igGetStyle().*.ItemSpacing.y + 1;
    const area = c.igGetContentRegionAvail();
    const half = (area.x - c.igGetStyle().*.ItemSpacing.x) / 2;
    if (c.cyndi_editor(half, area.y - footer)) edited();
    c.igSameLine(0, -1);
    // The right pane: the transcript, and under it the console while it is open.
    const pane = area.y - footer;
    const above = if (console_open) @round(pane * 0.55) else pane;
    c.igBeginGroup();
    if (c.igBeginChild_Str("transcript", .{ .x = half, .y = above }, c.ImGuiChildFlags_Borders, c.ImGuiWindowFlags_HorizontalScrollbar)) {
        figure_width = c.igGetContentRegionAvail().x - c.igGetStyle().*.ScrollbarSize;
        transcript();
    }
    c.igEndChild();
    if (console_open) {
        const flags = c.ImGuiWindowFlags_NoScrollbar | c.ImGuiWindowFlags_NoScrollWithMouse;
        if (c.igBeginChild_Str("console", .{ .x = half, .y = pane - above - c.igGetStyle().*.ItemSpacing.y }, c.ImGuiChildFlags_Borders, flags)) {
            const space = c.igGetContentRegionAvail();
            c.cyndi_console_draw(space.x, space.y);
        }
        c.igEndChild();
    }
    c.igEndGroup();
    c.igSeparator();
    c.igAlignTextToFramePadding();
    const mode = c.cyndi_vim_mode();
    if (mode[0] != 0) {
        c.igTextColored(accent, "%s", mode);
        c.igSameLine(0, 24);
    }
    var line: [64]u8 = undefined;
    const state = if (kernel == 0) "no kernel" else if (running()) "running" else if (installing) "installing" else "ready";
    c.igTextColored(if (kernel != 0 and (running() or installing)) accent else muted, "%s", printZ(&line, "kernel {s}", .{state}).ptr);
    c.igSameLine(0, 24);
    c.igTextColored(muted, "%s", @as([*:0]const u8, &status_line));
    c.igEnd();
}

// The keys cyndi takes before ImGui sees them.
const Chord = enum { run_all, run, run_on, interrupt, clear, save };

fn chordOf(event: *const c.SDL_Event) ?Chord {
    if (event.type != c.SDL_KEYDOWN) return null;
    const modifiers: c_int = event.key.keysym.mod;
    const control = (modifiers & c.KMOD_CTRL) != 0;
    const shift = (modifiers & c.KMOD_SHIFT) != 0;
    return switch (event.key.keysym.sym) {
        c.SDLK_RETURN, c.SDLK_KP_ENTER => if (control and shift) .run_all else if (control) .run else if (shift) .run_on else null,
        c.SDLK_PERIOD => if (control) .interrupt else null,
        c.SDLK_l => if (control and !shift) .clear else null,
        c.SDLK_s => if (control and !shift) .save else null,
        else => null,
    };
}

fn shortcut(event: *const c.SDL_Event) bool {
    switch (chordOf(event) orelse return false) {
        .run_all => runAll(),
        .run => runCurrent(false),
        .run_on => runCurrent(true),
        .interrupt => interrupt(),
        .clear => clear(),
        .save => save(),
    }
    return true;
}

// Whether an event waits for ImGui to take the events it holds: after a click, every event (it
// moves the keys to the editor, the console or a field, and turns vim on), and a click or a
// shortcut behind typed keys (a run takes the editor's text with them).
var click_held = false;

fn waits(event: *const c.SDL_Event) bool {
    if (!c.cyndi_input_queued()) {
        click_held = false;
        return false;
    }
    return click_held or event.type == c.SDL_MOUSEBUTTONDOWN or event.type == c.SDL_MOUSEBUTTONUP or chordOf(event) != null;
}

/// What a frame draws, as a number.
fn drawing(data: *c.ImDrawData) u64 {
    var hash = std.hash.Wyhash.init(1);
    for (data.CmdLists.Data[0..@intCast(data.CmdLists.Size)]) |list| {
        hash.update(std.mem.sliceAsBytes(list.*.VtxBuffer.Data[0..@intCast(list.*.VtxBuffer.Size)]));
        hash.update(std.mem.sliceAsBytes(list.*.IdxBuffer.Data[0..@intCast(list.*.IdxBuffer.Size)]));
    }
    return hash.final();
}

pub fn main(init: std.process.Init.Minimal) u8 {
    // The file: the one named, else explore.py in HOME; the kernel runs in its directory.
    const arguments = init.args.vector;
    const argument = if (arguments.len > 1) std.mem.span(arguments[1]) else "";
    if (c.getenv("CYNDI_SOCKET")) |socket| for (verbs) |verb| {
        if (std.mem.eql(u8, argument, verb)) return ask(socket, verb, if (arguments.len > 2) std.mem.span(arguments[2]) else "");
    };
    const home_variable = c.getenv("HOME");
    const home: []const u8 = if (home_variable != null) std.mem.span(home_variable) else "/";
    const named = if (argument.len > 0) argument else std.fmt.allocPrint(allocator, "{s}/explore.py", .{home}) catch return 1;
    var resolved: [4096]u8 = undefined;
    file_path = if (named[0] == '/') allocator.dupeSentinel(u8, named, 0) catch return 1 else blk: {
        if (c.getcwd(&resolved, resolved.len) == null) return 1;
        break :blk std.fmt.allocPrintSentinel(allocator, "{s}/{s}", .{ std.mem.sliceTo(&resolved, 0), named }, 0) catch return 1;
    };
    folder = allocator.dupeSentinel(u8, std.fs.path.dirname(file_path) orelse "/", 0) catch return 1;
    _ = c.chdir(folder.ptr);
    load();

    _ = c.setenv("SDL_VIDEO_X11_WMCLASS", "cyndi", 1);
    if (c.SDL_Init(c.SDL_INIT_VIDEO) != 0) {
        _ = c.fprintf(c.stderr, "cyndi: %s\n", c.SDL_GetError());
        return 1;
    }
    _ = c.unsetenv("SDL_VIDEO_X11_WMCLASS");
    const window = c.SDL_CreateWindow("Cyndi", c.SDL_WINDOWPOS_UNDEFINED, c.SDL_WINDOWPOS_UNDEFINED, 1280, 800, c.SDL_WINDOW_RESIZABLE);
    renderer = c.SDL_CreateRenderer(window, -1, c.SDL_RENDERER_SOFTWARE) orelse {
        _ = c.fprintf(c.stderr, "cyndi: %s\n", c.SDL_GetError());
        return 1;
    };
    _ = c.igCreateContext(null);
    c.cyndi_io(font_path, 16);
    style();
    _ = c.ImGui_ImplSDL2_InitForSDLRenderer(window, renderer);
    _ = c.ImGui_ImplSDLRenderer2_Init(renderer);
    if (c.getenv("DISPLAY") == null) c.cyndi_page();
    startKernel();

    // A frame is drawn for an event, and twenty a second while the kernel or
    // a program works; a few more follow each, since ImGui takes queued input
    // and settles a layout over frames.
    const frames = 6;
    var settle: u32 = frames;
    var showing: u64 = 0;
    while (true) {
        const busy = kernel != 0 and (running() or installing or incoming.items.len > 0) or helper_pid != 0 or waitingTables() or
            c.cyndi_console_running() or clients.items.len > 0;
        var event: c.SDL_Event = undefined;
        if (settle == 0 and c.SDL_WaitEventTimeout(null, if (busy) 50 else 500) != 0) {
            settle = frames;
        }
        // A key vim takes is acted on in the next frame, before the events after it are taken,
        // and a click or a shortcut waits for ImGui (waits); meanwhile they wait in SDL's queue,
        // not in the page's input ring, which drops them when full (256 records: a burst of keys).
        c.SDL_PumpEvents();
        while (!c.cyndi_vim_busy() and c.SDL_PeepEvents(&event, 1, c.SDL_PEEKEVENT, c.SDL_FIRSTEVENT, c.SDL_LASTEVENT) == 1 and !waits(&event)) {
            _ = c.SDL_PeepEvents(&event, 1, c.SDL_GETEVENT, c.SDL_FIRSTEVENT, c.SDL_LASTEVENT);
            if (event.type == c.SDL_QUIT) return quit();
            if (event.type == c.SDL_WINDOWEVENT) showing = 0;
            if (!c.cyndi_console_key(&event) and !shortcut(&event) and !c.cyndi_vim_key(&event)) _ = c.ImGui_ImplSDL2_ProcessEvent(&event);
            if (event.type == c.SDL_MOUSEBUTTONDOWN or event.type == c.SDL_MOUSEBUTTONUP) click_held = true;
            settle = frames;
        }
        if (quitting) return quit();
        readKernel();
        pollHelper();
        if (c.cyndi_console_poll() or serveControl()) settle = @max(settle, 1);
        if (unsaved and now() - edited_at >= 1000) save();
        if (c.cyndi_vim_saving()) wrote();
        if (status_line[0] != 0 and now() - status_at >= status_milliseconds) {
            status_line[0] = 0;
            settle = @max(settle, 1);
        }
        if (busy or c.cyndi_input_queued() or c.cyndi_vim_busy()) settle = @max(settle, 1);
        // What changed takes a frame to lay out and one to scroll to.
        if (grew) settle = @max(settle, 3);
        if (settle == 0) continue;
        settle -= 1;
        c.ImGui_ImplSDLRenderer2_NewFrame();
        c.ImGui_ImplSDL2_NewFrame();
        c.igNewFrame();
        frame();
        c.igRender();
        // A frame like the one the window shows is not sent to the server again.
        const drawn = drawing(c.igGetDrawData());
        if (drawn == showing) continue;
        showing = drawn;
        _ = c.SDL_SetRenderDrawColor(renderer, 0x26, 0x26, 0x26, 255);
        _ = c.SDL_RenderClear(renderer);
        c.ImGui_ImplSDLRenderer2_RenderDrawData(c.igGetDrawData(), renderer);
        c.SDL_RenderPresent(renderer);
    }
}

fn waitingTables() bool {
    for (blocks.items) |block| {
        if (block.table) |table| if (table.waiting) return true;
    }
    return false;
}

fn quit() u8 {
    save();
    c.cyndi_console_stop();
    if (listener >= 0) _ = c.unlink(control_path.ptr);
    kernelEnded();
    for (blocks.items) |*block| freeBlock(block);
    return 0;
}
