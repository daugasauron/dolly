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
const text_bright = colour(0xfaf6ec);
const quiet = colour(0xa8a397);
const muted = colour(0x807c73);
const faint = colour(0x55534d);
const well = colour(0x1f1f1f);
const selection = colour(0x55512f);
const accent = colour(0xf2d45c);
const accent_over = colour(0xffe58a);
const alert = colour(0xe98773);
const clear_colour: c.ImVec4_c = .{ .x = 0, .y = 0, .z = 0, .w = 0 };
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
    const contents = readFile(file_path) orelse {
        _ = c.cyndi_editor_load("# %%\n", 5);
        unsaved = true;
        return;
    };
    defer allocator.free(contents);
    _ = c.cyndi_editor_load(contents.ptr, contents.len);
    // The cursor at the first cell's title, past what only says what the file needs.
    if (std.mem.startsWith(u8, contents, block_start)) if (std.mem.indexOf(u8, contents, "\n# %%")) |at| c.cyndi_editor_move(at + 1);
}

fn readFile(name: [:0]const u8) ?[]u8 {
    const file = c.fopen(name.ptr, "rb") orelse return null;
    defer _ = c.fclose(file);
    var contents: std.ArrayList(u8) = .empty;
    var bytes: [65536]u8 = undefined;
    while (true) {
        const count = c.fread(&bytes, 1, bytes.len, file);
        if (count == 0) break;
        contents.appendSlice(allocator, bytes[0..count]) catch break;
    }
    return contents.toOwnedSlice(allocator) catch null;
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
// Whether it was told to load what the file imports, and the package it loads.
var warmed = false;
var loading: [64:0]u8 = @splat(0);
// Whether Python is up, which its first loading message says: a signal before that would end it.
var up = false;

fn loadingName() []const u8 {
    return std.mem.sliceTo(&loading, 0);
}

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
    warmed = false;
    up = false;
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
    loading[0] = 0;
    interrupted_at = 0;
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
    const at = takeFrames(incoming.items);
    const rest = incoming.items.len - at;
    std.mem.copyForwards(u8, incoming.items[0..rest], incoming.items[at..]);
    incoming.shrinkRetainingCapacity(rest);
    if (ended) {
        note("the kernel ended; the next run starts another");
        kernelEnded();
    }
}

// Takes each whole frame, and says how many bytes they were.
fn takeFrames(bytes: []const u8) usize {
    var at: usize = 0;
    while (std.mem.indexOfScalarPos(u8, bytes, at, '\n')) |newline| {
        var words = std.mem.tokenizeScalar(u8, bytes[at..newline], ' ');
        const kind = words.next() orelse break;
        const number = std.fmt.parseInt(u64, words.next() orelse "", 10) catch break;
        const size = std.fmt.parseInt(usize, words.next() orelse "", 10) catch break;
        var arguments: [3]i64 = @splat(0);
        for (&arguments) |*argument| argument.* = std.fmt.parseInt(i64, words.next() orelse "0", 10) catch 0;
        if (bytes.len < newline + 1 + size) break;
        message(kind, number, arguments, bytes[newline + 1 ..][0..size]);
        at = newline + 1 + size;
    }
    return at;
}

// The last run (record.py): shown until something runs here, so that a file opens with what it
// gives. Drawn once for a narrow window and once for a wide one.

const Kept = enum { none, wide, narrow };
var kept: Kept = .none;
var kept_tried = false;

fn showKept() void {
    const fits: Kept = if (narrow) .narrow else .wide;
    if (kept_tried and (kept == .none or kept == fits)) return;
    kept_tried = true;
    dropKept();
    if (blocks.items.len > 0) return;
    const name = keptName(fits) orelse return;
    defer allocator.free(name);
    const frames = readFile(name) orelse return;
    defer allocator.free(frames);
    kept = fits;
    settled_in = .{ .x = 0, .y = 0 };
    if (narrow) view = .results;
    _ = takeFrames(frames);
}

fn keptName(of: Kept) ?[:0]u8 {
    return std.fmt.allocPrintSentinel(allocator, "{s}/.{s}.run/{s}", .{ folder, std.fs.path.basename(file_path), @tagName(of) }, 0) catch null;
}

// A run here makes it no longer the last, in a saved session too.
fn forgetKept() void {
    dropKept();
    for ([_]Kept{ .narrow, .wide }) |each| {
        const name = keptName(each) orelse continue;
        defer allocator.free(name);
        _ = c.unlink(name.ptr);
        var figure: [4096:0]u8 = undefined;
        var number: usize = 1;
        while (c.unlink(printZ(&figure, "{s}-{d}.rgba", .{ name, number }).ptr) == 0) number += 1;
    }
}

// What the recipe that kept the run gave record.py for each.
fn figureDensity() f32 {
    return switch (kept) {
        .none => c.cyndi_density(),
        .wide => 1,
        .narrow => 3,
    };
}

fn dropKept() void {
    if (kept == .none) return;
    for (blocks.items) |*block| freeBlock(block);
    blocks.clearRetainingCapacity();
    kept = .none;
}

// The transcript.

const Kind = enum { run, pip, note, out, err, value, failure, figure, table };
// Its density is how many of its pixels are one of the window's.
const Figure = struct { texture: *c.SDL_Texture, width: c_int, height: c_int, density: f32, path: [:0]u8, kept: bool };
const Block = struct {
    kind: Kind,
    // The run's number: what the kernel calls the cell.
    cell: u64 = 0,
    title: []u8 = &.{},
    // The text it ran, as a number (fingerprint), for its cell's place in the editor.
    source: u64 = 0,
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

// A run at the end; what it gives after what it gave, before the runs that wait behind it.
fn addBlock(block: Block) ?*Block {
    const before = if (block.kind == .run or block.cell == 0) null else lastOf(block.cell);
    const at = if (before) |index| index + 1 else blocks.items.len;
    blocks.insert(allocator, at, block) catch return null;
    grew = true;
    return &blocks.items[at];
}

fn lastOf(cell: u64) ?usize {
    var index = blocks.items.len;
    while (index > 0) {
        index -= 1;
        if (blocks.items[index].cell == cell) return index;
    }
    return null;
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
    const last = if (lastOf(cell)) |index| &blocks.items[index] else null;
    const block = if (last != null and last.?.kind == kind) last.? else addBlock(.{ .kind = kind, .cell = cell }) orelse return;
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
    kept = .none;
    for (blocks.items) |*block| freeBlock(block);
    blocks.clearRetainingCapacity();
    request("forget", 0, "", &.{});
}

fn freeBlock(block: *Block) void {
    block.text.deinit(allocator);
    allocator.free(block.title);
    if (block.figure) |figure| {
        c.SDL_DestroyTexture(figure.texture);
        if (!figure.kept) _ = c.unlink(figure.path.ptr);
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
    table.* = .{ .id = @intCast(id), .rows = @intCast(rows), .gone = kept != .none };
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
    _ = addBlock(.{ .kind = .figure, .cell = cell, .figure = .{ .texture = texture.?, .width = @intCast(width), .height = @intCast(height), .density = figureDensity(), .path = name, .kept = kept != .none } });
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
const Message = enum { out, err, value, @"error", figure, table, rows, done, missing, pip, require, pipdone, saved, list, files, loading, ran };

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
        .ran => {
            const block = addBlock(.{ .kind = .run, .cell = number }) orelse return;
            block.title = allocator.dupe(u8, title(payload)) catch &.{};
            block.source = fingerprint(payload);
        },
        .loading => {
            up = true;
            _ = printZ(&loading, "{s}", .{payload[0..@min(payload.len, 60)]});
        },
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
    if (runs == 0) forgetKept();
    if (narrow) view = .results;
    runs += 1;
    const block = addBlock(.{ .kind = .run, .cell = runs, .started = now() }) orelse return;
    block.title = allocator.dupe(u8, title(source)) catch &.{};
    block.source = fingerprint(source);
    request("run", runs, source, &.{ line, @intFromFloat(figure_width), @intFromFloat(c.cyndi_density() * 1000) });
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
        if (!up or loading[0] != 0) return request("interrupt", 0, "", &.{}); // The cells stop once Python is up and the package in, and Python lives.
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
    dropKept();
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
    const header = (if (kept == .none) findRun(.run, number) else null) orelse {
        if (number == 0) reply.appendSlice(allocator, "cyndi: nothing has run yet\n") catch {} else reply.print(allocator, "cyndi: no run {d}\n", .{number}) catch {};
        return;
    };
    reply.print(allocator, "[{d}] {s}: {s}\n", .{ number, header.title, outcome(header) }) catch {};
    for (blocks.items) |*block| {
        if (block.cell != number) continue;
        switch (block.kind) {
            .out, .err, .value, .failure => reply.appendSlice(allocator, block.text.items) catch {},
            .figure => {
                // In the window's pixels, whatever the page's density.
                const figure = block.figure.?;
                const width = @as(f32, @floatFromInt(figure.width)) / figure.density;
                const height = @as(f32, @floatFromInt(figure.height)) / figure.density;
                reply.print(allocator, "a figure, {d:.0} by {d:.0}\n", .{ width, height }) catch {};
            },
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

// A row of text, with the air round its glyphs (cyndi-io.c's font), at the text size chosen.
var row: f32 = 22;

// Flat and square: fills and single lines, no boxes round boxes.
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
    s.ChildBorderSize = 0;
    s.FrameBorderSize = 0;
    s.PopupBorderSize = 1;
    s.WindowPadding = .{ .x = 0, .y = 0 };
    s.FramePadding = .{ .x = 10, .y = 5 };
    s.CellPadding = .{ .x = 10, .y = 2 };
    s.ItemSpacing = .{ .x = 8, .y = 6 };
    s.ScrollbarSize = 10;
    s.ScrollbarPadding = 2;
    const colours = [_]struct { c_int, c.ImVec4_c }{
        .{ c.ImGuiCol_Text, text_colour },          .{ c.ImGuiCol_TextDisabled, quiet },
        .{ c.ImGuiCol_WindowBg, background },       .{ c.ImGuiCol_ChildBg, background },
        .{ c.ImGuiCol_PopupBg, panel },             .{ c.ImGuiCol_Border, raised },
        .{ c.ImGuiCol_FrameBg, well },              .{ c.ImGuiCol_FrameBgHovered, well },
        .{ c.ImGuiCol_FrameBgActive, well },        .{ c.ImGuiCol_Button, panel },
        .{ c.ImGuiCol_ButtonHovered, raised },      .{ c.ImGuiCol_ButtonActive, accent },
        .{ c.ImGuiCol_Header, raised },             .{ c.ImGuiCol_HeaderHovered, raised },
        .{ c.ImGuiCol_HeaderActive, raised },       .{ c.ImGuiCol_TableHeaderBg, background },
        .{ c.ImGuiCol_TableRowBg, clear_colour },  .{ c.ImGuiCol_TableRowBgAlt, clear_colour },  .{ c.ImGuiCol_Separator, raised },
        .{ c.ImGuiCol_SeparatorHovered, accent },   .{ c.ImGuiCol_SeparatorActive, accent },
        .{ c.ImGuiCol_ScrollbarBg, clear_colour },  .{ c.ImGuiCol_ScrollbarGrab, raised },
        .{ c.ImGuiCol_ScrollbarGrabHovered, muted }, .{ c.ImGuiCol_ScrollbarGrabActive, accent },
        .{ c.ImGuiCol_TextSelectedBg, selection },  .{ c.ImGuiCol_NavCursor, clear_colour },
        .{ c.ImGuiCol_TableBorderLight, clear_colour }, .{ c.ImGuiCol_TableBorderStrong, clear_colour },
        .{ c.ImGuiCol_InputTextCursor, accent },
    };
    for (colours) |entry| s.Colors[@intCast(entry[0])] = entry[1];
}

fn ink(value: c.ImVec4_c) u32 {
    return c.igGetColorU32_Vec4(value);
}

fn xy(x: f32, y: f32) c.ImVec2_c {
    return .{ .x = x, .y = y };
}

fn fill(x: f32, y: f32, width: f32, height: f32, value: c.ImVec4_c) void {
    c.ImDrawList_AddRectFilled(c.igGetWindowDrawList(), xy(x, y), xy(x + width, y + height), ink(value), 0, 0);
}

fn write(x: f32, y: f32, value: c.ImVec4_c, words: []const u8) void {
    c.ImDrawList_AddText_Vec2(c.igGetWindowDrawList(), xy(x, y), ink(value), words.ptr, words.ptr + words.len);
}

fn widthOf(words: []const u8) f32 {
    return c.igCalcTextSize(words.ptr, words.ptr + words.len, false, -1).x;
}

// The signs on the buttons, drawn on a grid of sixteen, so that they need no font.
const Sign = enum { run, all, stop, box, file, shell, more, copy, save, code, results, left, right, up, down, check, cross, close };

fn sign(which: Sign, x: f32, y: f32, value: c.ImVec4_c) void {
    const list = c.igGetWindowDrawList();
    const tone = ink(value);
    const Line = struct {
        fn draw(to: *c.ImDrawList, colour_: u32, ox: f32, oy: f32, points: []const [2]f32) void {
            c.ImDrawList_PathClear(to);
            for (points) |point| c.ImDrawList_PathLineTo(to, xy(ox + point[0], oy + point[1]));
            c.ImDrawList_PathStroke(to, colour_, 1.6, 0);
        }
    };
    const line = Line.draw;
    switch (which) {
        .run => c.ImDrawList_AddTriangleFilled(list, xy(x + 4, y + 2), xy(x + 4, y + 14), xy(x + 14, y + 8), tone),
        .all => {
            c.ImDrawList_AddTriangleFilled(list, xy(x + 1, y + 3), xy(x + 1, y + 13), xy(x + 8, y + 8), tone);
            c.ImDrawList_AddTriangleFilled(list, xy(x + 8, y + 3), xy(x + 8, y + 13), xy(x + 15, y + 8), tone);
        },
        .stop => c.ImDrawList_AddRectFilled(list, xy(x + 3, y + 3), xy(x + 13, y + 13), tone, 0, 0),
        .box => {
            line(list, tone, x, y, &.{ .{ 2, 5 }, .{ 8, 2 }, .{ 14, 5 }, .{ 14, 11.5 }, .{ 8, 14.5 }, .{ 2, 11.5 }, .{ 2, 5 }, .{ 8, 8 }, .{ 14, 5 } });
            line(list, tone, x, y, &.{ .{ 8, 8 }, .{ 8, 14.5 } });
        },
        .file => {
            line(list, tone, x, y, &.{ .{ 3, 14 }, .{ 3, 2 }, .{ 9, 2 }, .{ 13, 6 }, .{ 13, 14 }, .{ 3, 14 } });
            line(list, tone, x, y, &.{ .{ 9, 2 }, .{ 9, 6 }, .{ 13, 6 } });
        },
        .shell => {
            line(list, tone, x, y, &.{ .{ 2, 4 }, .{ 6, 8 }, .{ 2, 12 } });
            line(list, tone, x, y, &.{ .{ 8, 12.5 }, .{ 14, 12.5 } });
        },
        .more => for ([_]f32{ 3, 8, 13 }) |height| {
            c.ImDrawList_AddRectFilled(list, xy(x + 2, y + height - 0.8), xy(x + 14, y + height + 0.8), tone, 0, 0);
        },
        .copy => {
            c.ImDrawList_AddRect(list, xy(x + 5, y + 5), xy(x + 14, y + 14), tone, 0, 1.4, 0);
            line(list, tone, x, y, &.{ .{ 3, 11 }, .{ 2, 11 }, .{ 2, 2 }, .{ 11, 2 }, .{ 11, 3 } });
        },
        .save => {
            line(list, tone, x, y, &.{ .{ 8, 1.5 }, .{ 8, 10 } });
            line(list, tone, x, y, &.{ .{ 4, 6.5 }, .{ 8, 10.5 }, .{ 12, 6.5 } });
            line(list, tone, x, y, &.{ .{ 2, 11 }, .{ 2, 14 }, .{ 14, 14 }, .{ 14, 11 } });
        },
        .code => {
            line(list, tone, x, y, &.{ .{ 6, 3 }, .{ 1.5, 8 }, .{ 6, 13 } });
            line(list, tone, x, y, &.{ .{ 10, 3 }, .{ 14.5, 8 }, .{ 10, 13 } });
        },
        .results => {
            line(list, tone, x, y, &.{ .{ 2, 2 }, .{ 2, 14 }, .{ 14, 14 } });
            line(list, tone, x, y, &.{ .{ 5, 11 }, .{ 8, 6.5 }, .{ 10.5, 9 }, .{ 14, 3 } });
        },
        .left => line(list, tone, x, y, &.{ .{ 10, 3 }, .{ 5, 8 }, .{ 10, 13 } }),
        .right => line(list, tone, x, y, &.{ .{ 6, 3 }, .{ 11, 8 }, .{ 6, 13 } }),
        .up => c.ImDrawList_AddTriangleFilled(list, xy(x + 4, y + 10.5), xy(x + 8, y + 5.5), xy(x + 12, y + 10.5), tone),
        .down => c.ImDrawList_AddTriangleFilled(list, xy(x + 4, y + 5.5), xy(x + 8, y + 10.5), xy(x + 12, y + 5.5), tone),
        .check => line(list, tone, x, y, &.{ .{ 3, 8.5 }, .{ 6.5, 12 }, .{ 13, 4.5 } }),
        .cross, .close => {
            line(list, tone, x, y, &.{ .{ 4, 4 }, .{ 12, 12 } });
            line(list, tone, x, y, &.{ .{ 12, 4 }, .{ 4, 12 } });
        },
    }
}

const Look = enum { plain, main, small };

// A button: its sign, its word (none on a narrow window) and, while the pointer rests on it, what
// it does and its keys. The main one is the accent's; the others are quiet until the pointer comes.
fn button(id: [*:0]const u8, which: Sign, word: []const u8, look: Look, on: bool, tip: [*:0]const u8) bool {
    const height: f32 = if (look == .small) row + 2 else button_height;
    const side = buttonSide(look);
    const width = buttonWidth(word, look);
    const corner = c.igGetCursorScreenPos();
    const pressed = c.igInvisibleButton(id, xy(width, height), 0);
    const enabled = (c.igGetItemFlags() & c.ImGuiItemFlags_Disabled) == 0;
    const over = c.igIsItemHovered(0);
    const held = c.igIsItemActive();
    var front = if (!enabled) faint else if (on) accent else if (look == .small) quiet else text_colour;
    if (look == .main) {
        fill(corner.x, corner.y, width, height, if (over) accent_over else accent);
        front = background;
    } else if (over) {
        fill(corner.x, corner.y, width, height, if (held) muted else raised);
        if (!on) front = text_colour;
    }
    sign(which, corner.x + side, corner.y + (height - 16) / 2, front);
    if (word.len > 0) write(corner.x + side + 24, corner.y + (height - row) / 2, front, word);
    if (tip[0] != 0) tooltip(tip);
    return pressed;
}

fn buttonSide(look: Look) f32 {
    return if (look == .small) 6 else if (narrow) 13 else 11;
}

fn buttonWidth(word: []const u8, look: Look) f32 {
    return 2 * buttonSide(look) + 16 + (if (word.len > 0) 8 + widthOf(word) else 0);
}

fn tooltip(tip: [*:0]const u8) void {
    c.igPushStyleVar_Vec2(c.ImGuiStyleVar_WindowPadding, xy(10, 6));
    c.igSetItemTooltip("%s", tip);
    c.igPopStyleVar(1);
}

// What every button_height stands in: the window's width decides, a frame at a time.
var narrow = false;
var button_height: f32 = 32;

// One leader key, as cher's: `, then a letter. Its panel says what may follow, each line a button too.
const Act = enum { cell, onward, all, stop, next, previous, view, packages, upload, download, console, keep, clear, restart, vim, larger, smaller, quit };
const Command = struct { key: u8, act: Act, words: [:0]const u8, chord: [:0]const u8 = "" };
const commands = [_]Command{
    .{ .key = 'r', .act = .cell, .words = "run this cell", .chord = "Ctrl+Enter" },
    .{ .key = 'n', .act = .onward, .words = "run it, go to the next", .chord = "Shift+Enter" },
    .{ .key = 'a', .act = .all, .words = "run all cells", .chord = "Ctrl+Shift+Enter" },
    .{ .key = 's', .act = .stop, .words = "stop what runs", .chord = "Ctrl+." },
    .{ .key = 'j', .act = .next, .words = "next cell" },
    .{ .key = 'k', .act = .previous, .words = "previous cell" },
    .{ .key = 'z', .act = .view, .words = "code, results or both" },
    .{ .key = 'p', .act = .packages, .words = "packages" },
    .{ .key = 'u', .act = .upload, .words = "upload a file" },
    .{ .key = 'd', .act = .download, .words = "download a file" },
    .{ .key = 'c', .act = .console, .words = "console" },
    .{ .key = 'w', .act = .keep, .words = "write the file", .chord = "Ctrl+S" },
    .{ .key = 'l', .act = .clear, .words = "clear the results", .chord = "Ctrl+L" },
    .{ .key = 'x', .act = .restart, .words = "restart Python" },
    .{ .key = 'v', .act = .vim, .words = "vim keys" },
    .{ .key = '+', .act = .larger, .words = "larger text" },
    .{ .key = '-', .act = .smaller, .words = "smaller text" },
    .{ .key = 'q', .act = .quit, .words = "quit" },
};
var leading = false;
// The panel a command opens, in the frame after it.
var opening: ?[*:0]const u8 = null;
const View = enum { both, code, results };
var view: View = .both;

fn act(what: Act) void {
    switch (what) {
        .cell => runCurrent(false),
        .onward => runCurrent(true),
        .all => runAll(),
        .stop => interrupt(),
        .next, .previous => step(what == .next),
        .view => view = if (narrow) (if (view == .results) .code else .results) else switch (view) {
            .both => .code,
            .code => .results,
            .results => .both,
        },
        .packages => {
            request("list", 0, "", &.{});
            opening = "packages";
        },
        // The picker at once; the file keeps its name, beside the file, and upload says where.
        .upload => helper("upload", folder.ptr),
        .download => {
            request("files", 0, "", &.{});
            opening = "files";
        },
        .console => {
            toggleConsole();
            if (narrow and console_open) view = .results;
        },
        .keep => wrote(),
        .clear => clear(),
        .restart => restart(),
        .vim => c.cyndi_vim_toggle(),
        .larger => c.cyndi_text_size(1),
        .smaller => c.cyndi_text_size(-1),
        .quit => quitting = true,
    }
}

// The cursor to the line under the next cell's title, or the one's before this.
fn step(onward: bool) void {
    const index = cellAt(c.cyndi_editor_cursor());
    if (if (onward) index + 1 == cell_list.items.len else index == 0) return;
    const text = editorText();
    const start = cell_list.items[if (onward) index + 1 else index - 1].start;
    c.cyndi_editor_move(if (std.mem.startsWith(u8, text[start..], "# %%"))
        (if (std.mem.indexOfScalarPos(u8, text, start, '\n')) |newline| newline + 1 else text.len)
    else
        start);
}

fn leaderPanel() void {
    if (!leading) return;
    const screen = c.igGetMainViewport().*.Size;
    const column: f32 = 312;
    const columns = std.math.clamp(@floor((screen.x - 24) / column), 1, 4);
    const lines = @ceil(@as(f32, commands.len) / columns);
    const height = lines * (row + 4) + 28;
    c.igSetNextWindowPos(xy(0, screen.y - footer - height), c.ImGuiCond_Always, xy(0, 0));
    c.igSetNextWindowSize(xy(screen.x, height), c.ImGuiCond_Always);
    c.igPushStyleColor_Vec4(c.ImGuiCol_WindowBg, panel);
    defer c.igPopStyleColor(1);
    _ = c.igBegin("leader", null, c.ImGuiWindowFlags_NoDecoration | c.ImGuiWindowFlags_NoMove | c.ImGuiWindowFlags_NoSavedSettings | c.ImGuiWindowFlags_NoFocusOnAppearing);
    defer c.igEnd();
    fill(0, screen.y - footer - height, screen.x, 2, accent);
    for (commands, 0..) |command, index| {
        const place: f32 = @floatFromInt(index);
        const x = 16 + column * @floor(place / lines);
        const y = screen.y - footer - height + 16 + (row + 4) * @mod(place, lines);
        c.igSetCursorScreenPos(xy(x - 6, y - 2));
        c.igPushID_Int(@intCast(index));
        defer c.igPopID();
        const pressed = c.igInvisibleButton("command", xy(column - 14, row + 4), 0);
        if (c.igIsItemHovered(0)) fill(x - 6, y - 2, column - 14, row + 4, raised);
        write(x, y, accent, &.{command.key});
        write(x + 24, y, text_colour, command.words);
        if (command.chord.len > 0) write(x + column - 30 - widthOf(command.chord), y, muted, command.chord);
        if (pressed) {
            leading = false;
            act(command.act);
        }
    }
}

// The bar: the file, what runs it, and at the right what stands beside it.
fn toolbar() void {
    const screen = c.igGetMainViewport().*.Size;
    const top = (bar - button_height) / 2;
    fill(0, 0, screen.x, bar, panel);
    // Its mark is the window's, the file's name with a square while it is not saved.
    const name = std.fs.path.basename(file_path);
    write(16, (bar - row) / 2, accent, "cyndi");
    const after = 16 + widthOf("cyndi") + 14;
    var x = after;
    if (!narrow) {
        write(x, (bar - row) / 2, text_colour, name);
        x += widthOf(name) + 8;
        if (unsaved) fill(x, bar / 2 - 3, 6, 6, accent);
        x += 22;
    }
    c.igSetCursorPos(xy(x, top));
    if (button("run", .run, if (narrow) "" else "Run", .main, false, "Run the cell under the cursor   Ctrl+Enter")) {
        runCurrent(false);
    }
    c.igSameLine(0, 4);
    if (button("all", .all, if (narrow) "" else "Run all", .plain, false, "Run every cell from the top   Ctrl+Shift+Enter")) {
        runAll();
    }
    c.igSameLine(0, 4);
    c.igBeginDisabled(!running());
    if (button("stop", .stop, if (narrow) "" else "Stop", .plain, running(), "Stop what runs   Ctrl+.")) interrupt();
    c.igEndDisabled();

    const wide = screen.x >= 900;
    const words = [_][]const u8{ if (wide) "Packages" else "", if (wide) "Files" else "", if (wide) "Console" else "", "" };
    var right = screen.x - (if (narrow) @as(f32, 8) else 12);
    for (words) |word| right -= buttonWidth(word, .plain) + 4;
    c.igSetCursorPos(xy(right, top));
    if (button("packages-button", .box, words[0], .plain, installing, "Install Python packages; see what is there")) act(.packages);
    c.igSameLine(0, 4);
    if (button("files-button", .file, words[1], .plain, false, "Bring a file in, or save one on your computer")) act(.download);
    c.igSameLine(0, 4);
    if (button("console-button", .shell, words[2], .plain, console_open, "A shell under the results")) act(.console);
    c.igSameLine(0, 4);
    if (button("more-button", .more, "", .plain, leading, "Everything else, and its keys   `")) leading = !leading;

    if (opening) |which| {
        _ = c.igOpenPopup_Str(which, 0);
        opening = null;
    }
    // The panels hang from the bar's right end.
    for ([_]*const fn () void{ packagesPanel, filesPanel }) |draw| {
        c.igSetNextWindowPos(xy(@max(0, screen.x - 12), bar + 4), c.ImGuiCond_Always, xy(1, 0));
        draw();
    }
    if (narrow) tabs(screen.x);
    if (missing.items.len > 0) missingLine(screen.x);
}

// On a narrow window one pane shows at a time: which.
fn tabs(width: f32) void {
    const y = c.igGetWindowPos().y + bar;
    for ([_]View{ .code, .results }, [_][]const u8{ "Code", "Results" }, [_]Sign{ .code, .results }, 0..) |which, word, mark, index| {
        const x = width / 2 * @as(f32, @floatFromInt(index));
        c.igSetCursorPos(xy(x, bar));
        c.igPushID_Int(@intCast(index));
        if (c.igInvisibleButton("tab", xy(width / 2, tab), 0)) view = which;
        c.igPopID();
        const chosen = (view == .results) == (which == .results);
        fill(x, y, width / 2, tab, if (chosen) background else panel);
        if (chosen) fill(x, y, width / 2, 2, accent);
        const front = if (chosen) text_colour else quiet;
        const start = x + (width / 2 - widthOf(word) - 24) / 2;
        sign(mark, start, y + (tab - 16) / 2, if (chosen) accent else quiet);
        write(start + 24, y + (tab - row) / 2, front, word);
    }
}

// What the file needs and Python has not, with the one button that brings it.
fn missingLine(width: f32) void {
    const y = bar + (if (narrow) tab else 0);
    fill(0, y, width, notice, well);
    fill(0, y, 3, notice, accent);
    var line: [300]u8 = undefined;
    var names: std.ArrayList(u8) = .empty;
    defer names.deinit(allocator);
    var each = std.mem.tokenizeScalar(u8, missing.items, '\n');
    while (each.next()) |requirement| names.print(allocator, "{s}{s}", .{ if (names.items.len > 0) ", " else "", requirement }) catch return;
    const words = printZ(&line, "This file needs {s}", .{names.items[0..@min(names.items.len, 200)]});
    const start = width - 16 - buttonWidth("Install", .main);
    c.igSetCursorPos(xy(start, y + (notice - button_height) / 2));
    c.igBeginDisabled(installing);
    if (button("missing", .save, "Install", .main, false, "")) installMissing();
    c.igEndDisabled();
    c.igPushClipRect(xy(0, y), xy(start - 16, y + notice), true);
    write(16, y + (notice - row) / 2, text_colour, words);
    c.igPopClipRect();
}

fn beginPanel(id: [*:0]const u8, title_: []const u8, width: f32) bool {
    c.igPushStyleVar_Vec2(c.ImGuiStyleVar_WindowPadding, xy(16, 14));
    const open = c.igBeginPopup(id, 0);
    c.igPopStyleVar(1);
    if (!open) return false;
    // At once, though its field has the keys: a panel left open takes the next click to close.
    if (c.igIsKeyPressed_Bool(c.ImGuiKey_Escape, false)) c.igCloseCurrentPopup();
    c.igTextColored(accent, "%.*s", @as(c_int, @intCast(title_.len)), title_.ptr);
    c.igDummy(xy(@min(width, c.igGetMainViewport().*.Size.x - 56), 2));
    return true;
}

// Whether a list's line holds what its filter has.
fn wants(line: []const u8, filter: *const [64:0]u8) bool {
    return std.ascii.findIgnoreCase(line, std.mem.sliceTo(filter, 0)) != null;
}

// Files in and out: the picker, and those under HOME and beside the file, a press on one
// saving it on the computer.
fn filesPanel() void {
    if (!beginPanel("files", "Files", 460)) return;
    defer c.igEndPopup();
    const width = c.igGetContentRegionAvail().x;
    if (button("upload", .file, "Upload a file ...", .main, false, "")) {
        act(.upload);
        c.igCloseCurrentPopup();
    }
    c.igDummy(xy(0, 4));
    c.igTextColored(quiet, "Save one on your computer:");
    if (c.igIsWindowAppearing()) c.igSetKeyboardFocusHere(0);
    c.igSetNextItemWidth(width);
    _ = c.igInputTextWithHint("##filter", "filter", &file_filter, file_filter.len + 1, 0, null, null);
    defer c.igEndChild();
    c.igPushStyleVar_Vec2(c.ImGuiStyleVar_WindowPadding, xy(10, 4));
    c.igPushStyleColor_Vec4(c.ImGuiCol_ChildBg, panel);
    const shown = c.igBeginChild_Str("list", xy(width, 320), c.ImGuiChildFlags_AlwaysUseWindowPadding, 0);
    c.igPopStyleColor(1);
    c.igPopStyleVar(1);
    if (!shown) return;
    if (files.items.len == 0) return waitsForPython();
    var lines = std.mem.tokenizeScalar(u8, files.items, '\n');
    while (lines.next()) |path| {
        if (!wants(path, &file_filter)) continue;
        var name: [4096]u8 = undefined;
        if (c.igSelectable_Bool(printZ(&name, "{s}", .{path}).ptr, false, 0, xy(0, 0))) {
            helper("download", printZ(&name, "{s}", .{path}).ptr);
            c.igCloseCurrentPopup();
        }
    }
}

// In a list that Python has not answered for yet: what it does first.
fn waitsForPython() void {
    var line: [128]u8 = undefined;
    say(quiet, if (kernel == 0) "Python has ended; a run starts it again." else if (loading[0] != 0)
        printZ(&line, "Waits for Python, which loads {s}.", .{loadingName()})
    else if (cellRunning())
        "Waits for Python, which runs a cell."
    else
        "Asks Python ...");
}

// Packages: the pip line, and the installed distributions with their versions.
fn packagesPanel() void {
    if (!beginPanel("packages", "Packages", 420)) return;
    defer c.igEndPopup();
    const width = c.igGetContentRegionAvail().x;
    c.igBeginDisabled(installing);
    if (c.igIsWindowAppearing()) c.igSetKeyboardFocusHere(0);
    c.igSetNextItemWidth(width - 8 - buttonWidth("Install", .main));
    const entered = c.igInputTextWithHint("##pip", "what pip install takes: scipy ...", &pip_line, pip_line.len + 1, c.ImGuiInputTextFlags_EnterReturnsTrue, null, null);
    c.igSameLine(0, 8);
    if (button("install", .save, "Install", .main, false, "") or entered) {
        pip(std.mem.sliceTo(&pip_line, 0));
        pip_line[0] = 0;
        if (narrow) view = .results;
        c.igCloseCurrentPopup();
    }
    c.igEndDisabled();
    c.igDummy(xy(0, 4));
    c.igTextColored(quiet, "Installed:");
    c.igSetNextItemWidth(width);
    _ = c.igInputTextWithHint("##filter", "filter", &distribution_filter, distribution_filter.len + 1, 0, null, null);
    if (!c.igBeginTable("distributions", 2, c.ImGuiTableFlags_ScrollY | c.ImGuiTableFlags_PadOuterX, xy(width, 320), 0)) return;
    defer c.igEndTable();
    if (distributions.items.len == 0) {
        c.igTableNextRow(0, 0);
        _ = c.igTableNextColumn();
        return waitsForPython();
    }
    var lines = std.mem.tokenizeScalar(u8, distributions.items, '\n');
    while (lines.next()) |line| {
        const space = std.mem.lastIndexOfScalar(u8, line, ' ') orelse continue;
        if (!wants(line[0..space], &distribution_filter)) continue;
        c.igTableNextRow(0, 0);
        _ = c.igTableNextColumn();
        c.igTextUnformatted(line.ptr, line.ptr + space);
        _ = c.igTableNextColumn();
        say(quiet, line[space + 1 ..]);
    }
}

fn say(value: c.ImVec4_c, bytes: []const u8) void {
    c.igPushStyleColor_Vec4(c.ImGuiCol_Text, value);
    c.igTextUnformatted(bytes.ptr, bytes.ptr + bytes.len);
    c.igPopStyleColor(1);
}

fn printZ(buffer: []u8, comptime format: []const u8, arguments: anytype) [:0]const u8 {
    const written = std.fmt.bufPrint(buffer[0 .. buffer.len - 1], format, arguments) catch buffer[0..0];
    buffer[written.len] = 0;
    return buffer[0..written.len :0];
}

// The results: a page of runs, each under its title, what it gave indented beneath.

const margin = 20;
// What a run gave stands under its title, past its number.
const indent = 28;

// Text a cell printed, a value or an error, and its copy sign while the pointer is over it.
fn textBlock(bytes: []const u8, value: c.ImVec4_c) void {
    const trimmed = std.mem.trimEnd(u8, bytes, "\n");
    const corner = c.igGetCursorScreenPos();
    const width = c.igGetContentRegionAvail().x;
    say(value, trimmed);
    const height = c.igGetItemRectSize().y;
    copySign(corner, width, height, trimmed);
}

fn copySign(corner: c.ImVec2_c, width: f32, height: f32, bytes: []const u8) void {
    const visible = c.igIsWindowHovered(0) and c.igIsMouseHoveringRect(xy(corner.x - margin, corner.y - 4), xy(corner.x + width, corner.y + height + 4), true);
    if (!visible) return;
    const after = c.igGetCursorPos();
    c.igSetCursorScreenPos(xy(c.igGetWindowPos().x + c.igGetWindowSize().x - 54, corner.y - 1));
    c.igPushID_Int(@intCast(bytes.len));
    if (button("copy", .copy, "", .small, true, "Copy this text")) {
        const copied = allocator.dupeSentinel(u8, bytes, 0) catch return;
        defer allocator.free(copied);
        c.igSetClipboardText(copied.ptr);
        setStatus("copied");
    }
    c.igPopID();
    // Back under the text, which an item has to take for ImGui to count it in.
    c.igSetCursorPos(after);
    c.igDummy(xy(0, 0));
}

// An error: what went wrong first, in the alert's colour, then where, quiet.
fn failureBlock(bytes: []const u8) void {
    const trimmed = std.mem.trimEnd(u8, bytes, "\n");
    const what = lastLine(trimmed);
    const corner = c.igGetCursorScreenPos();
    c.igPushTextWrapPos(0);
    say(alert, what);
    c.igPopTextWrapPos();
    const where = std.mem.trimEnd(u8, trimmed[0 .. trimmed.len - what.len], "\n");
    if (where.len > 0) say(quiet, where);
    copySign(corner, c.igGetContentRegionAvail().x, c.igGetCursorScreenPos().y - corner.y, trimmed);
}

fn runHeader(block: *const Block, first: bool) void {
    var line: [128]u8 = undefined;
    const window = c.igGetWindowPos();
    const width = c.igGetWindowSize().x;
    c.igDummy(xy(0, if (first) 6 else 18));
    const corner = c.igGetCursorScreenPos();
    if (!first) fill(window.x + margin, corner.y - 12, width - 2 * margin, 1, raised);
    const failed = block.status != null and block.status.? != 0;
    const tone = if (block.status == null) accent else if (failed) alert else quiet;
    const elapsed: i64 = if (block.status == null) @intCast(now() - block.started) else block.milliseconds;
    const seconds = @as(f64, @floatFromInt(elapsed)) / 1000;
    const state = if (kept != .none) (if (narrow) "last run" else "from the last run") else if (block.status) |status| switch (status) {
        0 => printZ(&line, "{d:.1} s", .{seconds}),
        1 => printZ(&line, "failed   {d:.1} s", .{seconds}),
        2 => printZ(&line, "stopped   {d:.1} s", .{seconds}),
        -1 => printZ(&line, "ended with Python", .{}),
        else => printZ(&line, "status {d}   {d:.1} s", .{ status, seconds }),
    } else if (loading[0] != 0 and block.kind == .run)
        printZ(&line, "{s} {s} {s}   {d:.0} s", if (interrupted_at != 0) .{ "stops after", loadingName(), "loads", seconds } else .{ "waits for", loadingName(), "to load", seconds })
    else
        printZ(&line, "running {d:.0} s", .{seconds});
    const end = window.x + width - margin - widthOf(state) - 4;
    write(end, corner.y, tone, state);
    var label: [32]u8 = undefined;
    const number = if (block.kind == .run) printZ(&label, "{d}", .{block.cell}) else printZ(&label, "pip", .{});
    const start = corner.x + @max(indent, widthOf(number) + 14);
    write(corner.x, corner.y, if (block.status == null) accent else muted, number);
    c.igPushClipRect(xy(start, corner.y), xy(end - 12, corner.y + row + 2), true);
    write(start, corner.y, text_bright, block.title);
    c.igPopClipRect();
    c.igDummy(xy(1, row));
}

fn figureBlock(block: *const Block, index: usize) void {
    const figure = block.figure.?;
    const width: f32 = @floatFromInt(figure.width);
    const height: f32 = @floatFromInt(figure.height);
    const scale = @min(1 / figure.density, c.igGetContentRegionAvail().x / width);
    c.igImage(.{ ._TexData = null, ._TexID = @intFromPtr(figure.texture) }, xy(width * scale, height * scale), xy(0, 0), xy(1, 1));
    outdent();
    if (button("save", .save, "PNG", .small, false, "Save this figure on your computer")) {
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
    const columns = @min(table.names.items.len, 512);
    if (columns == 0) return tableFoot(table, columns);
    if (!table.loaded) return askRows(table, 0);
    // Each column as wide as its first page's widest cell, or its name and the sort's arrow.
    const padding = 2 * c.igGetStyle().*.CellPadding.x;
    if (table.widths.items.len == 0) {
        for (table.names.items[0..columns], 0..) |name, column| {
            var width = widthOf(name) + 18;
            for (0..table.count) |line| {
                width = @max(width, widthOf(table.cells.items[line * table.names.items.len + column]));
            }
            table.widths.append(allocator, @min(width + padding, 420)) catch return;
        }
    }
    const shown: f32 = @floatFromInt(@min(table.rows, page_rows) + 1);
    var total: f32 = 0;
    for (table.widths.items) |width| total += width;
    const space = c.igGetContentRegionAvail().x;
    const scrolls = total > space;
    const height = shown * (row + 2 * c.igGetStyle().*.CellPadding.y) + 6 + (if (scrolls) c.igGetStyle().*.ScrollbarSize else 0);
    const flags = c.ImGuiTableFlags_ScrollX | c.ImGuiTableFlags_BordersInnerV | c.ImGuiTableFlags_Resizable | c.ImGuiTableFlags_SizingFixedFit;
    if (!c.igBeginTable("frame", @intCast(columns), flags, xy(if (scrolls) 0 else total + 2, height), 0)) return tableFoot(table, columns);
    for (table.names.items[0..columns], table.widths.items) |name, width| c.igTableSetupColumn(name.ptr, c.ImGuiTableColumnFlags_WidthFixed, width - padding, 0);
    // The names over their columns, numbers' at the right as they are: a press sorts, down, up, as it was.
    c.igTableNextRow(0, 0);
    for (0..columns) |column| {
        _ = c.igTableNextColumn();
        c.igPushID_Int(@intCast(column));
        defer c.igPopID();
        const name = table.names.items[column];
        const corner = c.igGetCursorScreenPos();
        const room = @max(1, c.igGetContentRegionAvail().x);
        const number: i64 = @intCast(column + 1);
        if (c.igInvisibleButton("sort", xy(room, row), 0) and !table.gone) {
            table.sort = if (table.sort == -number) number else if (table.sort == number) 0 else -number;
            askRows(table, 0);
        }
        const sorted = table.sort == number or table.sort == -number;
        const front = if (sorted) accent else if (c.igIsItemHovered(0)) text_colour else quiet;
        const x = if (table.numeric.items[column]) corner.x + @max(0, room - widthOf(name)) else corner.x;
        write(x, corner.y, front, name);
        if (sorted) sign(if (table.sort > 0) .up else .down, if (table.numeric.items[column]) x - 18 else x + widthOf(name) + 2, corner.y + 3, accent);
        fill(corner.x - 10, corner.y + row + 1, room + 21, 1, raised);
    }
    // The page held until the next comes: no row is ever blank while it does.
    const over = c.igTableGetHoveredRow();
    for (0..table.count) |line| {
        c.igTableNextRow(0, 0);
        if (over == @as(c_int, @intCast(line + 1))) c.igTableSetBgColor(c.ImGuiTableBgTarget_RowBg0, ink(panel), -1);
        for (0..columns) |column| {
            _ = c.igTableNextColumn();
            const cell = table.cells.items[line * table.names.items.len + column];
            if (table.numeric.items[column]) {
                const room = c.igGetContentRegionAvail().x;
                if (room > widthOf(cell)) c.igSetCursorPosX(c.igGetCursorPosX() + room - widthOf(cell));
            }
            // The index, which names the rows, is quieter than what they hold.
            say(if (column == 0) quiet else text_colour, cell);
        }
    }
    c.igEndTable();
    tableFoot(table, columns);
}

// A small button's sign under the edge of what stands above it.
fn outdent() void {
    c.igSetCursorPosX(c.igGetCursorPosX() - 6);
}

// A table's foot: its pages, its size, and the button that saves it.
fn tableFoot(table: *Table, columns: usize) void {
    var line: [128]u8 = undefined;
    if (!table.gone) outdent();
    if (table.rows > page_rows and columns > 0) {
        const last_page = (table.rows - 1) / page_rows * page_rows;
        c.igBeginDisabled(table.waiting or table.gone);
        const back = button("back", .left, "", .small, false, "The rows before");
        c.igSameLine(0, 0);
        const onward = button("onward", .right, "", .small, false, "The next rows");
        c.igEndDisabled();
        if (back and table.offset > 0) askRows(table, table.offset - page_rows);
        if (onward and table.offset < last_page) askRows(table, table.offset + page_rows);
        c.igSameLine(0, 10);
    }
    if (!table.gone) {
        if (button("save", .save, "CSV", .small, false, "Save the whole table on your computer")) request("csv", table.id, printZ(&line, "table-{d}.csv", .{table.id}), &.{});
        c.igSameLine(0, 10);
    }
    const from = if (table.count == 0) 0 else table.offset + 1;
    const size = if (table.gone and kept == .none) printZ(&line, "{d} rows (Python let go of them)", .{table.rows}) else if (table.rows > page_rows)
        printZ(&line, "{d} to {d} of {d} rows", .{ from, table.offset + table.count, table.rows })
    else
        printZ(&line, "{d} rows", .{table.rows});
    c.igSetCursorPosY(c.igGetCursorPosY() + 1);
    say(muted, size);
}

// A page of rows from offset, in the order the table shows, unless one is on its way.
fn askRows(table: *Table, offset: u64) void {
    if (table.waiting or table.gone or kernel == 0) return;
    table.waiting = true;
    table.asked_sort = table.sort;
    request("rows", table.id, "", &.{ @intCast(offset), page_rows, table.sort });
}

// The quit command's, which on the page leads back to the shell.
var quitting = false;

// What the results say before anything ran: the one thing to press, and three ways on.
fn welcome() void {
    const width = c.igGetWindowSize().x;
    const inner = @min(440, width - 2 * margin);
    const left = (width - inner) / 2;
    c.igSetCursorPos(xy(left, @max(24, c.igGetWindowSize().y * 0.24)));
    c.igBeginGroup();
    c.igPushFont(null, 32);
    c.igTextColored(text_bright, "Nothing has run yet.");
    c.igPopFont();
    c.igDummy(xy(0, 4));
    c.igPushTextWrapPos(left + inner);
    say(quiet, "Tables, figures and what your code prints come here, the newest at the bottom.");
    c.igPopTextWrapPos();
    c.igDummy(xy(0, 12));
    if (button("welcome", .all, "Run all cells", .main, false, "")) runAll();
    // A phone has none of these keys.
    if (!narrow) c.igDummy(xy(0, 16));
    if (!narrow) for ([_][2][]const u8{
        .{ "Ctrl+Enter", "runs the cell under the cursor" },
        .{ "Shift+Enter", "runs it and goes to the next" },
        .{ "`", "shows every command and its key" },
    }) |line| {
        say(accent, line[0]);
        c.igSameLine(128, 0);
        say(quiet, line[1]);
    };
    c.igEndGroup();
}

// The kept run opens at a heading: the first after which all of it is in view, or its figure's.
// For how many frames more its place is set, as its tables take their sizes, in a view of which size.
var settling: u32 = 0;
var settled_in: c.ImVec2_c = .{ .x = 0, .y = 0 };
var headings: std.ArrayList(f32) = .empty;

// The first heading from which all that follows fits the view.
fn wholeFrom(end: f32) ?f32 {
    for (headings.items) |heading| if (end - heading + 24 <= c.igGetWindowHeight()) return heading;
    return null;
}

// Lets a view too tall for what is left of the transcript begin at its heading all the same.
fn roomUnder(height: f32) void {
    c.igDummy(xy(0, @max(0, c.igGetWindowHeight() - 24 - height)));
}

// Where the transcript was put as it grew: at a heading, or at its end when the last run is taller than the view.
var rests: f32 = 0;
fn follow(end: f32, following: bool) void {
    const max = c.igGetScrollMaxY();
    if (wholeFrom(end)) |heading| if (heading > headings.items[0]) {
        roomUnder(end - heading);
        if (following) c.igSetScrollY_Float(heading);
        rests = @min(heading, max);
        return;
    };
    if (following and max > c.igGetScrollY()) c.igSetScrollHereY(1);
    rests = max;
}

fn opensAt(end: f32, figure: f32) void {
    const size = c.igGetWindowSize();
    if (size.x != settled_in.x or size.y != settled_in.y) settling = 6;
    settled_in = size;
    const at = @min(figure, wholeFrom(end) orelse figure);
    roomUnder(end - at);
    if (settling == 0) return;
    settling -= 1;
    c.igSetScrollY_Float(at);
}

fn transcript() void {
    if (blocks.items.len == 0) return welcome();
    // Where it was put, it follows as it grows (a table's rows come frames
    // after it); scrolled up, it stays put.
    const following = c.igGetScrollY() >= rests - 4;
    headings.clearRetainingCapacity();
    var figure: f32 = std.math.floatMax(f32);
    for (blocks.items, 0..) |*block, index| {
        c.igPushID_Int(@intCast(index));
        defer c.igPopID();
        const inset: f32 = if (narrow or block.kind == .run or block.kind == .pip) 0 else indent;
        if (inset > 0) c.igIndent(inset);
        defer if (inset > 0) c.igUnindent(inset);
        switch (block.kind) {
            .run, .pip => {
                headings.append(allocator, c.igGetCursorPosY()) catch {};
                runHeader(block, index == 0);
                if (block.kind == .pip and block.text.items.len > 0) textBlock(block.text.items, quiet);
            },
            .note => say(quiet, block.text.items),
            .out, .value => textBlock(block.text.items, text_colour),
            .err => textBlock(block.text.items, quiet),
            .failure => failureBlock(block.text.items),
            .figure => {
                if (headings.getLastOrNull()) |heading| figure = @min(figure, heading);
                figureBlock(block, index);
            },
            .table => tableBlock(block.table.?),
        }
    }
    c.igDummy(xy(0, 10));
    const end = c.igGetCursorPosY();
    if (kept != .none) opensAt(end, figure) else follow(end, following);
    grew = false;
}

// Each cell's state for its place in the editor: whether what the results hold came from the text
// it has now, from an older one, failed, or runs.
var marks: std.ArrayList(u8) = .empty;
fn markCells() void {
    const text = editorText();
    cells(text, &cell_list);
    marks.clearRetainingCapacity();
    for (cell_list.items) |cell| {
        const source = text[cell.start..cell.end];
        const known = fingerprint(source);
        var mark: u8 = if (blank(source)) '-' else ' ';
        for (blocks.items) |*block| {
            if (block.kind != .run) continue;
            const same = block.source == known;
            if (!same and (block.title.len == 0 or !std.mem.eql(u8, block.title, title(source)))) continue;
            mark = if (block.status) |status| (if (status != 0) 'f' else if (same and kept == .none) 'd' else 'o') else 'r';
        }
        for (queued.items) |pending| if (fingerprint(pending.source) == known) {
            mark = 'q';
        };
        marks.append(allocator, mark) catch return;
    }
}

fn fingerprint(source: []const u8) u64 {
    return std.hash.Wyhash.hash(0, std.mem.trimEnd(u8, source, " \n"));
}

// The bar's height, the tabs' under it on a narrow window, the notice's and the foot's.
var bar: f32 = 48;
var tab: f32 = 42;
var notice: f32 = 44;
var footer: f32 = 28;
// The editor's share of the width, which the line between the panes sets.
var share: f32 = 0.48;

fn frame() void {
    const screen = c.igGetMainViewport().*.Size;
    narrow = screen.x < 720;
    showKept();
    row = c.igGetFontSize();
    button_height = row + (if (narrow) @as(f32, 18) else 10);
    bar = button_height + 16;
    tab = row + 20;
    notice = button_height + 12;
    footer = row + 6;
    c.igSetNextWindowPos(xy(0, 0), c.ImGuiCond_Always, xy(0, 0));
    c.igSetNextWindowSize(screen, c.ImGuiCond_Always);
    _ = c.igBegin("cyndi", null, c.ImGuiWindowFlags_NoDecoration | c.ImGuiWindowFlags_NoMove | c.ImGuiWindowFlags_NoSavedSettings |
        c.ImGuiWindowFlags_NoBringToFrontOnFocus | c.ImGuiWindowFlags_NoScrollWithMouse);
    toolbar();
    const top = bar + (if (narrow) tab else 0) + (if (missing.items.len > 0) notice else 0);
    const height = screen.y - top - footer;
    const code = view != .results;
    const results = if (narrow) view == .results else view != .code;
    const split = if (code and results) @round(screen.x * share) else if (code) screen.x else 0;
    if (code) {
        c.igSetCursorPos(xy(0, top));
        markCells();
        if (c.cyndi_editor(split, height, marks.items.ptr, @intCast(marks.items.len))) edited();
        const pressed = c.cyndi_editor_pressed();
        if (pressed >= 0 and pressed < cell_list.items.len) {
            const cell = cell_list.items[@intCast(pressed)];
            run(editorText()[cell.start..cell.end], cell.line);
        }
    }
    if (results) resultsPane(split, top, screen.x - split, height);
    if (code and results) {
        // The line between them, which the pointer takes hold of.
        c.igSetCursorPos(xy(split - 4, top));
        _ = c.igInvisibleButton("between", xy(8, height), 0);
        if (c.igIsItemActive()) share = std.math.clamp(c.igGetMousePos().x / screen.x, 0.2, 0.8);
        const held = c.igIsItemActive() or c.igIsItemHovered(0);
        if (held) c.igSetMouseCursor(c.ImGuiMouseCursor_ResizeEW);
        fill(split - (if (held) @as(f32, 1) else 0), top, if (held) 2 else 1, height, if (held) accent else raised);
    }
    foot(screen);
    c.igEnd();
    leaderPanel();
}

fn resultsPane(x: f32, top: f32, width: f32, height: f32) void {
    const above = if (console_open) @round(height * 0.55) else height;
    c.igSetCursorPos(xy(x, top));
    c.igPushStyleVar_Vec2(c.ImGuiStyleVar_WindowPadding, xy(margin, 12));
    c.igPushStyleColor_Vec4(c.ImGuiCol_ChildBg, background);
    if (c.igBeginChild_Str("transcript", xy(width, above), c.ImGuiChildFlags_AlwaysUseWindowPadding, c.ImGuiWindowFlags_HorizontalScrollbar)) {
        figure_width = width - 2 * margin - c.igGetStyle().*.ScrollbarSize - (if (narrow) @as(f32, 0) else indent);
        transcript();
    }
    c.igEndChild();
    if (console_open) {
        c.igSetCursorPos(xy(x, top + above));
        c.igPushStyleColor_Vec4(c.ImGuiCol_ChildBg, well);
        const flags = c.ImGuiWindowFlags_NoScrollbar | c.ImGuiWindowFlags_NoScrollWithMouse;
        if (c.igBeginChild_Str("console", xy(width, height - above), c.ImGuiChildFlags_AlwaysUseWindowPadding, flags)) {
            fill(x, c.igGetWindowPos().y, width, 1, if (c.cyndi_console_focused()) accent else raised);
            const space = c.igGetContentRegionAvail();
            c.cyndi_console_text(true);
            c.cyndi_console_draw(space.x, space.y);
            c.cyndi_console_text(false);
        }
        c.igEndChild();
        c.igPopStyleColor(1);
    }
    c.igPopStyleColor(1);
    c.igPopStyleVar(1);
}

// The foot: what Python does, what was said last, and where the cursor is.
fn foot(screen: c.ImVec2_c) void {
    var line: [160]u8 = undefined;
    var loading_line: [80]u8 = undefined;
    const y = screen.y - footer;
    const middle = y + (footer - row) / 2;
    fill(0, y, screen.x, footer, panel);
    const busy = kernel != 0 and (running() or installing);
    const state = if (kernel == 0) "Python has ended" else if (running()) (if (interrupted_at != 0) "stopping" else "running") else if (installing) "installing" else if (loading[0] != 0) printZ(&loading_line, "loading {s}", .{loadingName()}) else "ready";
    fill(16, y + footer / 2 - 4, 8, 8, if (kernel == 0) alert else if (busy) accent else muted);
    write(34, middle, if (busy) text_colour else quiet, state);
    var x = 34 + widthOf(state) + 24;
    const mode = std.mem.span(c.cyndi_vim_mode());
    if (mode.len > 0) {
        write(x, middle, accent, mode);
        x += widthOf(mode) + 24;
    }
    const cursor = c.cyndi_editor_cursor();
    const text = editorText();
    const before = text[0..@min(cursor, text.len)];
    const column = before.len - (if (std.mem.lastIndexOfScalar(u8, before, '\n')) |newline| newline + 1 else 0);
    const place = if (narrow) "" else printZ(&line, "cell {d} of {d}     {d}:{d}     {s}", .{ cellAt(cursor) + 1, cell_list.items.len,
        std.mem.count(u8, before, "\n") + 1, column + 1, if (unsaved) "not saved" else "saved" });
    const end = screen.x - 16 - widthOf(place);
    write(end, middle, muted, place);
    c.igPushClipRect(xy(x, y), xy(end - 16, screen.y), true);
    write(x, middle, text_colour, std.mem.sliceTo(&status_line, 0));
    c.igPopClipRect();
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

// The leader and the key after it: whether the event was one of them. The leader twice types itself.
fn led(event: *const c.SDL_Event) bool {
    if (event.type == c.SDL_TEXTINPUT) {
        const typed = std.mem.sliceTo(&event.text.text, 0);
        const lead = std.mem.eql(u8, typed, "`");
        if (!leading) {
            // The console's keys are its programs'.
            if (c.cyndi_console_focused()) return false;
            leading = lead;
            return lead;
        }
        leading = false;
        if (lead) return false;
        for (commands) |command| if (typed.len == 1 and typed[0] == command.key) act(command.act);
        return true;
    }
    if (!leading) return false;
    if (event.type == c.SDL_KEYDOWN and event.key.keysym.sym == c.SDLK_ESCAPE) leading = false;
    // A key's press comes before its letter; its release goes on, for a key ImGui holds down.
    return event.type == c.SDL_KEYDOWN and (event.key.keysym.sym < c.SDLK_LCTRL or event.key.keysym.sym > c.SDLK_RGUI);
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
    return click_held or event.type == c.SDL_MOUSEBUTTONDOWN or event.type == c.SDL_MOUSEBUTTONUP or chordOf(event) != null or (leading and event.type == c.SDL_TEXTINPUT);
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
    c.cyndi_io(font_path);
    style();
    _ = c.ImGui_ImplSDL2_InitForSDLRenderer(window, renderer);
    _ = c.ImGui_ImplSDLRenderer2_Init(renderer);
    if (c.getenv("DISPLAY") == null) c.cyndi_page();
    // Not in a window of cher, whose size the terminal under cyndi does not know.
    const on_page = c.getenv("DISPLAY") == null and c.getenv("DOLLY_WINDOWS") == null;
    startKernel();

    // A frame is drawn for an event, and twenty a second while the kernel or
    // a program works; a few more follow each, since ImGui takes queued input
    // and settles a layout over frames.
    const frames = 6;
    var settle: u32 = frames;
    var showing: u64 = 0;
    while (true) {
        const busy = kernel != 0 and (running() or installing or loading[0] != 0 or incoming.items.len > 0) or helper_pid != 0 or waitingTables() or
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
            if (on_page and event.type == c.SDL_WINDOWEVENT and event.window.event == c.SDL_WINDOWEVENT_RESIZED) c.cyndi_resized(window);
            if (!c.cyndi_finger(&event) and !led(&event) and !c.cyndi_console_key(&event) and !shortcut(&event) and !c.cyndi_vim_key(&event))
                c.cyndi_event(event);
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
        c.cyndi_new_frame(renderer);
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
        // The window stands: what the file imports is loaded while it is read.
        if (!warmed and kernel != 0) {
            warmed = true;
            request("warm", 0, "", &.{});
        }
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
