// System Monitor: where Dolly's memory goes, as the kernel tells it in /proc/memory and
// /proc/processes. The programs' memory is a map, each running program a block whose area is its
// memory, laid out in the budget (the memory programs may commit before a spawn waits); beside it
// the kernel's memory, the part its files take marked off, out of the most it may have. Below,
// the totals over the last two minutes and the programs in a table, the largest first. A block
// or a row shows the program's command line; one picked in either is marked in both.
// It reads the two files once a second and keeps nothing else.
const std = @import("std");
const c = @import("c");

// Dolly's palette (page/browser.mjs): one accent on a dark ground.
const background = colour(0x262626);
const panel = colour(0x30302e);
const raised = colour(0x45453f);
const text = colour(0xe8e3d7);
const muted = colour(0x77736c);
const accent = colour(0xf2d45c);
const font_path = "/usr/share/fonts/IosevkaTerm-SemiBold.ttf";
// The blocks' fills: grounds of the palette, the accent kept for the one picked.
const fills = [_]u32{ 0x45453f, 0x6b6550, 0x3a3936, 0x5e5a4c, 0x504e45, 0x7a7358, 0x48463e, 0x625c47 };

fn colour(rgb: u32) c.ImVec4_c {
    return .{
        .x = @as(f32, @floatFromInt(rgb >> 16 & 255)) / 255.0,
        .y = @as(f32, @floatFromInt(rgb >> 8 & 255)) / 255.0,
        .z = @as(f32, @floatFromInt(rgb & 255)) / 255.0,
        .w = 1,
    };
}

// ImGui's packed colour of 0xRRGGBB, opaque.
fn colourU32(rgb: u32) u32 {
    return 0xff000000 | (rgb & 0xff) << 16 | (rgb & 0xff00) | (rgb >> 16 & 0xff);
}

const Process = struct {
    pid: c_int,
    bytes: u64,
    // The program's name, the command line's, and the fill of its blocks.
    name: [:0]const u8,
    command: [:0]const u8,
    fill: u32,
};

const allocator = std.heap.c_allocator;
// What the last reading found; the arena holds its strings.
var arena = std.heap.ArenaAllocator.init(allocator);
var processes: []Process = &.{};
var programs_bytes: u64 = 0;
var budget: u64 = 0;
var kernel_bytes: u64 = 0;
var kernel_most: u64 = 0;
var file_bytes: u64 = 0;
var readable = false;
// The picked program, by pid.
var picked: c_int = 0;
// The totals of the last two minutes, a second apart, in MiB, oldest first.
const history_length = 120;
var programs_history: [history_length]f32 = @splat(0);
var kernel_history: [history_length]f32 = @splat(0);
var started = false;

fn readFile(path: [*:0]const u8) ?[]const u8 {
    const file = c.fopen(path, "rb") orelse return null;
    defer _ = c.fclose(file);
    var contents: std.ArrayList(u8) = .empty;
    var bytes: [4096]u8 = undefined;
    while (true) {
        const count = c.fread(&bytes, 1, bytes.len, file);
        if (count == 0) break;
        contents.appendSlice(arena.allocator(), bytes[0..count]) catch return null;
    }
    return contents.items;
}

fn number(field: ?[]const u8) u64 {
    return std.fmt.parseInt(u64, field orelse return 0, 10) catch 0;
}

// The name a command line's program goes by: its first word's last part, past foreground and its
// options, which start another; for a shell, the script it runs.
fn programName(command: []const u8) []const u8 {
    var words = std.mem.tokenizeScalar(u8, command, ' ');
    var starting = true;
    while (words.next()) |word| {
        const base = lastPart(word);
        if (starting and (std.mem.eql(u8, base, "foreground") or word[0] == '-')) continue;
        starting = false;
        if (!std.mem.eql(u8, base, "slop")) return base;
        const script = words.next() orelse return base;
        return if (script[0] == '-') base else lastPart(script);
    }
    return "?";
}

fn lastPart(path: []const u8) []const u8 {
    return if (std.mem.lastIndexOfScalar(u8, path, '/')) |slash| path[slash + 1 ..] else path;
}

// The same name, the same fill.
fn fillOf(name: []const u8) u32 {
    return fills[std.hash.Wyhash.hash(0, name) % fills.len];
}

fn byMemory(_: void, a: Process, b: Process) bool {
    return a.bytes > b.bytes or (a.bytes == b.bytes and a.pid < b.pid);
}

// Reads /proc/memory and /proc/processes again, and moves the history a second on.
fn refresh() void {
    _ = arena.reset(.retain_capacity);
    const shared = arena.allocator();
    const memory = readFile("/proc/memory") orelse {
        readable = false;
        return;
    };
    readable = true;
    var sizes = std.AutoHashMap(c_int, u64).init(shared);
    var lines = std.mem.tokenizeScalar(u8, memory, '\n');
    while (lines.next()) |line| {
        var fields = std.mem.tokenizeScalar(u8, line, ' ');
        const first = fields.next() orelse continue;
        if (std.mem.eql(u8, first, "budget")) {
            budget = number(fields.next());
        } else if (std.mem.eql(u8, first, "kernel")) {
            kernel_bytes = number(fields.next());
            kernel_most = number(fields.next());
        } else if (std.mem.eql(u8, first, "files")) {
            file_bytes = number(fields.next());
        } else {
            const pid = std.fmt.parseInt(c_int, first, 10) catch continue;
            sizes.put(pid, number(fields.next())) catch {};
        }
    }
    // "PID PARENT STATE COMMAND LINE", a process a line.
    var found: std.ArrayList(Process) = .empty;
    programs_bytes = 0;
    var listed = std.mem.tokenizeScalar(u8, readFile("/proc/processes") orelse "", '\n');
    while (listed.next()) |line| {
        var fields = std.mem.splitScalar(u8, line, ' ');
        const pid = std.fmt.parseInt(c_int, fields.next() orelse continue, 10) catch continue;
        _ = fields.next();
        _ = fields.next();
        const command = fields.rest();
        const name = programName(command);
        const bytes = sizes.get(pid) orelse 0;
        programs_bytes += bytes;
        found.append(shared, .{
            .pid = pid,
            .bytes = bytes,
            .name = shared.dupeSentinel(u8, name, 0) catch continue,
            .command = shared.dupeSentinel(u8, command, 0) catch continue,
            .fill = fillOf(name),
        }) catch {};
    }
    std.mem.sort(Process, found.items, {}, byMemory);
    processes = found.items;
    std.mem.copyForwards(f32, programs_history[0 .. history_length - 1], programs_history[1..]);
    std.mem.copyForwards(f32, kernel_history[0 .. history_length - 1], kernel_history[1..]);
    programs_history[history_length - 1] = mebibytes(programs_bytes);
    kernel_history[history_length - 1] = mebibytes(kernel_bytes);
    if (!started) {
        started = true;
        @memset(&programs_history, mebibytes(programs_bytes));
        @memset(&kernel_history, mebibytes(kernel_bytes));
    }
}

fn mebibytes(bytes: u64) f32 {
    return @floatCast(@as(f64, @floatFromInt(bytes)) / (1024 * 1024));
}

// A size as people read it: "812 KiB", "37.5 MiB", "4.00 GiB".
fn size(buffer: []u8, bytes: u64) [:0]const u8 {
    const value: f64 = @floatFromInt(bytes);
    if (bytes >= 1 << 30) return print(buffer, "{d:.2} GiB", .{value / (1 << 30)});
    if (bytes >= 1 << 20) return print(buffer, "{d:.1} MiB", .{value / (1 << 20)});
    return print(buffer, "{d} KiB", .{bytes >> 10});
}

// Formatted into `buffer`, ended by a zero for C.
fn print(buffer: []u8, comptime format: []const u8, arguments: anytype) [:0]const u8 {
    return std.fmt.bufPrintSentinel(buffer, format, arguments, 0) catch "";
}

const Rect = struct { x: f32, y: f32, w: f32, h: f32 };

// The worst aspect ratio of a row of areas laid along a side of length `side`.
fn worst(areas: []const f64, side: f64) f64 {
    var sum: f64 = 0;
    var most: f64 = 0;
    var least: f64 = std.math.inf(f64);
    for (areas) |area| {
        sum += area;
        most = @max(most, area);
        least = @min(least, area);
    }
    return @max(side * side * most / (sum * sum), sum * sum / (side * side * least));
}

// The squarified treemap (Bruls, Huizing and van Wijk): areas, largest first, summing to the
// rectangle's, laid out in rows along its shorter side, each row grown while that makes its
// blocks squarer. `out` gets each area's rectangle, in the areas' order.
fn squarify(areas: []const f64, whole: Rect, out: []Rect) void {
    var rest = whole;
    var start: usize = 0;
    while (start < areas.len) {
        const side: f64 = @min(rest.w, rest.h);
        var end = start + 1;
        var ratio = worst(areas[start..end], side);
        while (end < areas.len) {
            const next = worst(areas[start .. end + 1], side);
            if (next > ratio) break;
            ratio = next;
            end += 1;
        }
        var sum: f64 = 0;
        for (areas[start..end]) |area| sum += area;
        if (rest.w >= rest.h) {
            const width: f32 = @floatCast(sum / rest.h);
            var y = rest.y;
            for (areas[start..end], out[start..end]) |area, *cell| {
                const height: f32 = @floatCast(area / width);
                cell.* = .{ .x = rest.x, .y = y, .w = width, .h = height };
                y += height;
            }
            rest.x += width;
            rest.w -= width;
        } else {
            const height: f32 = @floatCast(sum / rest.w);
            var x = rest.x;
            for (areas[start..end], out[start..end]) |area, *cell| {
                const width: f32 = @floatCast(area / height);
                cell.* = .{ .x = x, .y = rest.y, .w = width, .h = height };
                x += width;
            }
            rest.y += height;
            rest.h -= height;
        }
        start = end;
    }
}

// The screen's scale, which every length here is at.
var scale: f32 = 1;

fn px(length: f32) f32 {
    return length * scale;
}

// The scale as SDL tells it, once the window has it: the style, set once, and its letters follow.
fn rescale() void {
    var dpi: f32 = 96;
    if (c.SDL_GetDisplayDPI(0, &dpi, null, null) != 0 or dpi / 96 == scale) return;
    const s: *c.ImGuiStyle = c.igGetStyle();
    c.ImGuiStyle_ScaleAllSizes(s, dpi / 96 / scale);
    scale = dpi / 96;
    s.FontScaleDpi = scale;
}

fn vec(x: f32, y: f32) c.ImVec2_c {
    return .{ .x = x, .y = y };
}

// A block with the first of its labels that fits, and its size under it where that fits too;
// hovered, its tip; clicked, picked.
fn block(list: *c.ImDrawList, area: Rect, fill: u32, labels: []const [:0]const u8, detail: [:0]const u8, tip: [:0]const u8, pid: c_int) void {
    const min = vec(area.x + 1, area.y + 1);
    const max = vec(area.x + area.w - 1, area.y + area.h - 1);
    if (max.x <= min.x or max.y <= min.y) return;
    const hovered = c.igIsMouseHoveringRect(min, max, true);
    const chosen = pid != 0 and pid == picked;
    c.ImDrawList_AddRectFilled(list, min, max, colourU32(if (chosen) 0xf2d45c else fill), 0, 0);
    if (hovered) c.ImDrawList_AddRect(list, min, max, colourU32(0xf2d45c), 0, 1, 0);
    for (labels) |label| {
        const label_size = c.igCalcTextSize(label, null, false, -1);
        if (label_size.x + px(8) > max.x - min.x or label_size.y + px(6) > max.y - min.y) continue;
        c.ImDrawList_PushClipRect(list, min, max, true);
        c.ImDrawList_AddText_Vec2(list, vec(min.x + px(4), min.y + px(3)), colourU32(if (chosen) 0x262626 else 0xe8e3d7), label, null);
        if (label_size.y * 2 + px(8) <= max.y - min.y)
            c.ImDrawList_AddText_Vec2(list, vec(min.x + px(4), min.y + px(4) + label_size.y), colourU32(if (chosen) 0x262626 else 0xb5ae9c), detail, null);
        c.ImDrawList_PopClipRect(list);
        break;
    }
    if (hovered) {
        c.igSetTooltip("%s", tip.ptr);
        if (pid != 0 and c.igIsMouseClicked_Bool(c.ImGuiMouseButton_Left, false)) picked = if (picked == pid) 0 else pid;
    }
}

// The programs' map, in the budget, and the kernel's bar beside it.
fn map(width: f32, height: f32) void {
    const list = c.igGetWindowDrawList().?;
    const origin = c.igGetCursorScreenPos();
    const kernel_width: f32 = @max(px(90), width * 0.16);
    const programs_area = Rect{ .x = origin.x, .y = origin.y, .w = width - kernel_width - px(8), .h = height };
    c.ImDrawList_AddRectFilled(list, vec(programs_area.x, programs_area.y),
        vec(programs_area.x + programs_area.w, programs_area.y + programs_area.h), colourU32(0x30302e), 0, 0);

    // The programs fill the budget's part they take, on the left, a block each in proportion to
    // its memory; the rest of the budget, free, is hatched on the right.
    const whole: f64 = @floatFromInt(@max(budget, programs_bytes, 1));
    const used: f32 = @floatCast(@as(f64, @floatFromInt(programs_bytes)) / whole);
    const used_area = Rect{ .x = programs_area.x, .y = programs_area.y, .w = programs_area.w * used, .h = programs_area.h };
    const per_byte = @as(f64, used_area.w) * used_area.h / @as(f64, @floatFromInt(@max(programs_bytes, 1)));
    var areas: std.ArrayList(f64) = .empty;
    var shown: std.ArrayList(usize) = .empty;
    const shared = arena.allocator();
    for (processes, 0..) |process, index| {
        if (process.bytes == 0) continue;
        areas.append(shared, @as(f64, @floatFromInt(process.bytes)) * per_byte) catch return;
        shown.append(shared, index) catch return;
    }
    const rects = shared.alloc(Rect, areas.items.len) catch return;
    squarify(areas.items, used_area, rects);
    var label: [96]u8 = undefined;
    var amount: [32]u8 = undefined;
    var tip: [1200]u8 = undefined;
    for (shown.items, rects) |index, area| {
        const process = processes[index];
        const name = print(&label, "{s} {d}", .{ process.name, process.pid });
        const bytes = size(&amount, process.bytes);
        const about = print(&tip, "{s}, {s}\n{s}", .{ name, bytes, process.command });
        block(list, area, process.fill, &.{ name, process.name }, bytes, about, process.pid);
    }
    if (budget > programs_bytes) {
        const free = Rect{ .x = used_area.x + used_area.w, .y = programs_area.y, .w = programs_area.w - used_area.w, .h = programs_area.h };
        c.ImDrawList_PushClipRect(list, vec(free.x, free.y), vec(free.x + free.w, free.y + free.h), true);
        var line: f32 = -free.h;
        while (line < free.w) : (line += px(14))
            c.ImDrawList_AddLine(list, vec(free.x + line, free.y + free.h), vec(free.x + line + free.h, free.y), colourU32(0x383836), 1);
        c.ImDrawList_PopClipRect(list);
        const left = print(&label, "free of the budget: {s}", .{size(&amount, budget - programs_bytes)});
        c.ImDrawList_AddText_Vec2(list, vec(free.x + px(8), free.y + free.h - px(24)), colourU32(0x9a958a), left, null);
    }

    // The kernel's memory, at the column's height: its files' part, and the rest, its own.
    const column = Rect{ .x = origin.x + width - kernel_width, .y = origin.y, .w = kernel_width, .h = height };
    const files: u64 = @min(file_bytes, kernel_bytes);
    const files_height = if (kernel_bytes == 0) 0 else column.h * @as(f32, @floatFromInt(files)) / @as(f32, @floatFromInt(kernel_bytes));
    var own: [32]u8 = undefined;
    var own_tip: [200]u8 = undefined;
    block(list, .{ .x = column.x, .y = column.y, .w = column.w, .h = column.h - files_height }, 0x55534a, &.{"kernel"},
        size(&own, kernel_bytes - files), print(&own_tip, "the kernel's own memory in use, {s}: its processes' records, pipes, sockets and the rest", .{size(&amount, kernel_bytes - files)}), 0);
    var files_amount: [32]u8 = undefined;
    var files_tip: [160]u8 = undefined;
    block(list, .{ .x = column.x, .y = column.y + column.h - files_height, .w = column.w, .h = files_height }, 0x7a7358, &.{"files"},
        size(&files_amount, files), print(&files_tip, "the files' contents, {s} of the kernel's memory", .{size(&amount, files)}), 0);
    c.igDummy(vec(width, height));
}

fn meter(label: [*:0]const u8, used: u64, of: u64, note: [*:0]const u8) void {
    var amount: [32]u8 = undefined;
    var whole: [32]u8 = undefined;
    var overlay: [96]u8 = undefined;
    const fraction: f32 = if (of == 0) 0 else @floatCast(@as(f64, @floatFromInt(used)) / @as(f64, @floatFromInt(of)));
    const shown = print(&overlay, "{s} of {s}", .{ size(&amount, used), size(&whole, of) });
    c.igTextColored(accent, "%s", label);
    c.igSameLine(0, -1);
    c.igTextColored(muted, "%s", note);
    c.igProgressBar(@min(fraction, 1), vec(-1, 0), shown.ptr);
}

fn frame() void {
    c.igSetNextWindowPos(vec(0, 0), c.ImGuiCond_Always, vec(0, 0));
    c.igSetNextWindowSize(c.igGetMainViewport().*.Size, c.ImGuiCond_Always);
    _ = c.igBegin("System Monitor", null, c.ImGuiWindowFlags_NoDecoration | c.ImGuiWindowFlags_NoMove |
        c.ImGuiWindowFlags_NoSavedSettings | c.ImGuiWindowFlags_NoBringToFrontOnFocus);
    defer c.igEnd();
    if (!readable) {
        c.igTextColored(accent, "System Monitor");
        c.igTextWrapped("This kernel has no /proc/memory: it is older than the System Monitor.");
        return;
    }
    const available = c.igGetContentRegionAvail();
    var note: [96]u8 = undefined;
    var amount: [32]u8 = undefined;
    // On a phone the meters and the lines are one under the other.
    const narrow = available.x < px(600);
    if (c.igBeginTable("meters", if (narrow) 1 else 2, c.ImGuiTableFlags_SizingStretchSame, vec(0, 0), 0)) {
        _ = c.igTableNextColumn();
        meter("Programs", programs_bytes, budget, print(&note, "{d} running, in the budget", .{processes.len}).ptr);
        _ = c.igTableNextColumn();
        meter("Kernel", kernel_bytes, kernel_most, print(&note, "files {s}", .{size(&amount, file_bytes)}).ptr);
        c.igEndTable();
    }
    const map_height = @max(px(160), available.y * @as(f32, if (narrow) 0.3 else 0.48));
    map(available.x, map_height);
    var history: [64]u8 = undefined;
    const line_width = if (narrow) available.x else (available.x - px(8)) / 2;
    const programs_label = print(&history, "programs, 2 min: {s}", .{size(&amount, programs_bytes)});
    c.igPlotLines_FloatPtr("##programs", &programs_history, history_length, 0, programs_label.ptr, 0, std.math.floatMax(f32), vec(line_width, px(56)), @sizeOf(f32));
    if (!narrow) c.igSameLine(0, px(8));
    var kernel_amount: [32]u8 = undefined;
    var kernel_line: [64]u8 = undefined;
    const kernel_label = print(&kernel_line, "kernel, 2 min: {s}", .{size(&kernel_amount, kernel_bytes)});
    c.igPlotLines_FloatPtr("##kernel", &kernel_history, history_length, 0, kernel_label.ptr, 0, std.math.floatMax(f32), vec(line_width, px(56)), @sizeOf(f32));

    const flags = c.ImGuiTableFlags_RowBg | c.ImGuiTableFlags_ScrollY | c.ImGuiTableFlags_BordersInnerH |
        c.ImGuiTableFlags_SizingFixedFit;
    if (c.igBeginTable("programs", 4, flags, vec(0, 0), 0)) {
        c.igTableSetupScrollFreeze(0, 1);
        c.igTableSetupColumn("PID", 0, 0, 0);
        c.igTableSetupColumn("Program", 0, 0, 0);
        c.igTableSetupColumn("Memory", 0, 0, 0);
        c.igTableSetupColumn("Command line", c.ImGuiTableColumnFlags_WidthStretch, 0, 0);
        c.igTableHeadersRow();
        for (processes) |process| {
            c.igTableNextRow(0, 0);
            _ = c.igTableNextColumn();
            var pid: [16]u8 = undefined;
            const pid_text = print(&pid, "{d}", .{process.pid});
            if (c.igSelectable_Bool(pid_text.ptr, process.pid == picked, c.ImGuiSelectableFlags_SpanAllColumns, vec(0, 0)))
                picked = if (picked == process.pid) 0 else process.pid;
            _ = c.igTableNextColumn();
            c.igTextUnformatted(process.name.ptr, null);
            _ = c.igTableNextColumn();
            var row_amount: [32]u8 = undefined;
            c.igTextUnformatted(size(&row_amount, process.bytes).ptr, null);
            _ = c.igTableNextColumn();
            c.igTextColored(muted, "%s", process.command.ptr);
        }
        c.igEndTable();
    }
}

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
    s.WindowPadding = .{ .x = 12, .y = 10 };
    s.FramePadding = .{ .x = 8, .y = 3 };
    s.CellPadding = .{ .x = 8, .y = 3 };
    s.ItemSpacing = .{ .x = 8, .y = 6 };
    s.ScrollbarSize = 10;
    const colours = [_]struct { c_int, c.ImVec4_c }{
        .{ c.ImGuiCol_Text, text },                 .{ c.ImGuiCol_TextDisabled, muted },
        .{ c.ImGuiCol_WindowBg, background },       .{ c.ImGuiCol_ChildBg, background },
        .{ c.ImGuiCol_PopupBg, panel },             .{ c.ImGuiCol_Border, muted },
        .{ c.ImGuiCol_FrameBg, panel },             .{ c.ImGuiCol_FrameBgHovered, raised },
        .{ c.ImGuiCol_FrameBgActive, raised },      .{ c.ImGuiCol_PlotHistogram, accent },
        .{ c.ImGuiCol_PlotLines, accent },          .{ c.ImGuiCol_Header, raised },
        .{ c.ImGuiCol_HeaderHovered, raised },      .{ c.ImGuiCol_HeaderActive, muted },
        .{ c.ImGuiCol_TableHeaderBg, panel },       .{ c.ImGuiCol_TableRowBgAlt, colour(0x2b2b2a) },
        .{ c.ImGuiCol_Separator, muted },           .{ c.ImGuiCol_ScrollbarBg, background },
        .{ c.ImGuiCol_ScrollbarGrab, muted },       .{ c.ImGuiCol_ScrollbarGrabHovered, text },
        .{ c.ImGuiCol_ScrollbarGrabActive, accent }, .{ c.ImGuiCol_TableBorderLight, panel },
        .{ c.ImGuiCol_TableBorderStrong, muted },
    };
    for (colours) |entry| s.Colors[@intCast(entry[0])] = entry[1];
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

pub fn main() u8 {
    _ = c.setenv("SDL_VIDEO_X11_WMCLASS", "system-monitor", 1);
    if (c.SDL_Init(c.SDL_INIT_VIDEO) != 0) {
        _ = c.fprintf(c.stderr, "system-monitor: %s\n", c.SDL_GetError());
        return 1;
    }
    _ = c.unsetenv("SDL_VIDEO_X11_WMCLASS");
    const window = c.SDL_CreateWindow("System Monitor", c.SDL_WINDOWPOS_UNDEFINED, c.SDL_WINDOWPOS_UNDEFINED, 900, 640, c.SDL_WINDOW_RESIZABLE);
    const renderer = c.SDL_CreateRenderer(window, -1, c.SDL_RENDERER_SOFTWARE);
    if (window == null or renderer == null) {
        _ = c.fprintf(c.stderr, "system-monitor: %s\n", c.SDL_GetError());
        return 1;
    }
    _ = c.igCreateContext(null);
    c.system_monitor_io(font_path, 16);
    style();
    _ = c.ImGui_ImplSDL2_InitForSDLRenderer(window, renderer);
    _ = c.ImGui_ImplSDLRenderer2_Init(renderer);

    refresh();
    var read_at = c.SDL_GetTicks();
    // A frame is drawn for an event and for each reading, a second apart; a few more follow
    // each, since ImGui takes queued input and settles a layout over frames.
    const frames = 4;
    var settle: u32 = frames;
    var showing: u64 = 0;
    while (true) {
        var event: c.SDL_Event = undefined;
        const due: i64 = @as(i64, read_at) + 1000 - @as(i64, c.SDL_GetTicks());
        if (settle == 0 and due > 0 and c.SDL_WaitEventTimeout(null, @intCast(due)) != 0) {
            settle = frames;
        }
        while (c.SDL_PollEvent(&event) != 0) {
            _ = c.ImGui_ImplSDL2_ProcessEvent(&event);
            if (event.type == c.SDL_QUIT) return 0;
            if (event.type == c.SDL_WINDOWEVENT) showing = 0;
            settle = frames;
        }
        if (c.SDL_GetTicks() -% read_at >= 1000) {
            read_at = c.SDL_GetTicks();
            refresh();
            settle = @max(settle, 1);
        }
        if (settle == 0) continue;
        settle -= 1;
        c.ImGui_ImplSDLRenderer2_NewFrame();
        c.ImGui_ImplSDL2_NewFrame();
        rescale();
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
