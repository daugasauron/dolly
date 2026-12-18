// amy-gui: a window over the amy command, in Dear ImGui. It lists the site's
// packages by running `amy list`, installs and removes one with `amy install
// NAME` and `amy remove NAME`, and starts the applications an installed
// package brought: the desktop entries among the files `/etc/dolly/files/NAME`
// records. It keeps no state of its own; what it shows is what amy prints.
// One scrolled list, a row a package: its icon (small), its name and what it is, and
// what can be done with it. Above it the search and a strip: every package, the
// installed, the ones that open windows, then each category of the amy-categories
// package (the desktop's applications with their icons), where it is installed.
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

fn colour(rgb: u32) c.ImVec4_c {
    return .{
        .x = @as(f32, @floatFromInt(rgb >> 16 & 255)) / 255.0,
        .y = @as(f32, @floatFromInt(rgb >> 8 & 255)) / 255.0,
        .z = @as(f32, @floatFromInt(rgb & 255)) / 255.0,
        .w = 1,
    };
}

const Application = struct { label: [:0]const u8, exec: [:0]const u8 };
const Package = struct {
    name: [:0]const u8,
    description: [:0]const u8,
    installed: bool,
    // Whether it brings a program with a window: `amy applications` names it.
    windowed: bool,
    applications: []const Application,
};

const allocator = std.heap.c_allocator;
// What the last `amy list` said; the arena holds its strings.
var arena = std.heap.ArenaAllocator.init(allocator);
var packages: []Package = &.{};
var installed_count: usize = 0;

// The one amy that runs at a time: its pid, the pipe both its streams write
// to, what it has written, and what to do with that once it ends.
var running: c.pid_t = 0;
var output_fd: c_int = -1;
var output: std.ArrayList(u8) = .empty;
var then_list = false;
// Which of amy's answers the running one is.
var asked: enum { list, applications, change } = .list;
var status_line: [512:0]u8 = @splat(0);

// The categories file: a category's name on a line, then its packages,
// "PACKAGE | Name" or "PACKAGE | Name | COMMAND", a line each. A package with
// a command opens in a Ghostty running it, or, as "!COMMAND", by itself; one
// without opens its first desktop entry. Its icon is icons/PACKAGE.
const categories_path = "/usr/share/amy-categories/categories";
const icons_path = "/usr/share/amy-categories/icons";
const Entry = struct { package: [:0]const u8, name: [:0]const u8, command: ?[:0]const u8, icon: ?*c.SDL_Texture };
const Category = struct { name: [:0]const u8, entries: []Entry };
var categories: []Category = &.{};
// The list's choice: every package (-1), or a category, by its place.
var choice: isize = -1;
// A package installed from the list, opened once amy lists it installed (a category's).
var open_after: ?[]const u8 = null;
// The package a row's install or remove is working on.
var busy: ?[]const u8 = null;
// q pressed outside the search field.
var quit = false;

fn setStatus(line: []const u8) void {
    const length = @min(line.len, status_line.len);
    @memcpy(status_line[0..length], line[0..length]);
    status_line[length] = 0;
}

// Runs `amy FIRST [SECOND]`; its output is read as frames go by. An install
// says how much of each package has come as it comes, as on a terminal.
fn amy(first: [*:0]const u8, second: ?[*:0]const u8) void {
    if (running != 0) return;
    var fds: [2]c_int = undefined;
    if (c.pipe(&fds) != 0) return;
    var arguments = [_:null]?[*:0]const u8{ "amy", first, second, null };
    if (std.mem.orderZ(u8, first, "install") == .eq) arguments = .{ "amy", first, "--progress", second };
    var actions: c.posix_spawn_file_actions_t = undefined;
    _ = c.posix_spawn_file_actions_init(&actions);
    _ = c.posix_spawn_file_actions_adddup2(&actions, fds[1], 1);
    _ = c.posix_spawn_file_actions_adddup2(&actions, fds[1], 2);
    _ = c.posix_spawn_file_actions_addclose(&actions, fds[0]);
    _ = c.posix_spawn_file_actions_addclose(&actions, fds[1]);
    var pid: c.pid_t = 0;
    const failed = c.posix_spawnp(&pid, "amy", &actions, null, @ptrCast(&arguments), c.environ);
    _ = c.posix_spawn_file_actions_destroy(&actions);
    _ = c.close(fds[1]);
    if (failed != 0) {
        _ = c.close(fds[0]);
        setStatus("cannot start amy");
        return;
    }
    _ = c.fcntl(fds[0], c.F_SETFL, c.O_NONBLOCK);
    running = pid;
    output_fd = fds[0];
    output.clearRetainingCapacity();
    asked = if (std.mem.orderZ(u8, first, "list") == .eq) .list else if (std.mem.orderZ(u8, first, "applications") == .eq) .applications else .change;
    then_list = asked == .change;
    var line: [256]u8 = undefined;
    setStatus(std.fmt.bufPrint(&line, "amy {s} {s}", .{ first, second orelse "" }) catch "amy");
}

// Reads what the running amy wrote since the last frame; at its end, lists
// again after a change, or takes the list it printed.
fn poll() void {
    if (running == 0) return;
    var bytes: [4096]u8 = undefined;
    while (true) {
        const count = c.read(output_fd, &bytes, bytes.len);
        if (count > 0) {
            output.appendSlice(allocator, bytes[0..@intCast(count)]) catch return;
            const written = std.mem.trimEnd(u8, output.items, "\n");
            // A line amy writes over with a carriage return shows as it is now.
            const last = if (std.mem.lastIndexOfAny(u8, written, "\r\n")) |end| end + 1 else 0;
            if (then_list) setStatus(written[last..]);
            continue;
        }
        if (count < 0) return; // Nothing yet.
        break;
    }
    _ = c.close(output_fd);
    var status: c_int = 0;
    _ = c.waitpid(running, &status, 0);
    running = 0;
    if (then_list) {
        // What a package installs or takes away may be a desktop entry: the
        // cache from which GIO learns the programs of a file type is written
        // again, where the session has the tool. amy's last line stays in the
        // status line until the list is read.
        if (status == 0) {
            var update = [_:null]?[*:0]const u8{"update-desktop-database"};
            var pid: c.pid_t = 0;
            if (c.posix_spawnp(&pid, update[0], null, null, @ptrCast(&update), c.environ) == 0) _ = c.waitpid(pid, null, 0);
            amy("list", null);
        }
    } else if (status == 0 and asked == .list) {
        listed();
        openInstalled();
        done();
        amy("applications", null);
    } else if (status == 0) {
        windowed();
    } else {
        setStatus(std.mem.trimEnd(u8, output.items, "\n"));
        done();
    }
}

fn done() void {
    if (busy) |name| std.heap.c_allocator.free(name);
    busy = null;
}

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

// The value of a desktop entry's first KEY= line.
fn entryValue(entry: []const u8, key: []const u8) ?[]const u8 {
    var lines = std.mem.tokenizeScalar(u8, entry, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, key) and line.len > key.len and line[key.len] == '=') return line[key.len + 1 ..];
    }
    return null;
}

// The applications among an installed package's files, "SIZE PATH" lines.
fn applications(name: []const u8) []const Application {
    const scratch = arena.allocator();
    const record = std.fmt.allocPrintSentinel(scratch, "/etc/dolly/files/{s}", .{name}, 0) catch return &.{};
    const files = readFile(record) orelse return &.{};
    var found: std.ArrayList(Application) = .empty;
    var lines = std.mem.tokenizeScalar(u8, files, '\n');
    while (lines.next()) |line| {
        const space = std.mem.indexOfScalar(u8, line, ' ') orelse continue;
        const path = line[space + 1 ..];
        if (!std.mem.startsWith(u8, path, "/usr/share/applications/") or !std.mem.endsWith(u8, path, ".desktop")) continue;
        const entry = readFile(scratch.dupeSentinel(u8, path, 0) catch continue) orelse continue;
        const label = entryValue(entry, "Name") orelse continue;
        const exec = entryValue(entry, "Exec") orelse continue;
        found.append(scratch, .{
            .label = std.fmt.allocPrintSentinel(scratch, "open {s}", .{label}, 0) catch continue,
            .exec = scratch.dupeSentinel(u8, exec, 0) catch continue,
        }) catch continue;
    }
    return found.items;
}

// `amy list` prints NAME, installed or -, and the description, a line each.
fn listed() void {
    _ = arena.reset(.retain_capacity);
    const scratch = arena.allocator();
    var list: std.ArrayList(Package) = .empty;
    installed_count = 0;
    var lines = std.mem.tokenizeScalar(u8, output.items, '\n');
    while (lines.next()) |line| {
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        const name = words.next() orelse continue;
        const state = words.next() orelse continue;
        const installed = std.mem.eql(u8, state, "installed");
        installed_count += @intFromBool(installed);
        list.append(scratch, .{
            .name = scratch.dupeSentinel(u8, name, 0) catch return,
            .description = scratch.dupeSentinel(u8, std.mem.trim(u8, words.rest(), " "), 0) catch return,
            .installed = installed,
            .windowed = false,
            .applications = if (installed) applications(name) else &.{},
        }) catch return;
    }
    packages = list.items;
    var line: [128]u8 = undefined;
    setStatus(std.fmt.bufPrint(&line, "{d} packages, {d} installed", .{ packages.len, installed_count }) catch "");
}

// `amy applications` prints NAME and its desktop entries, a line a package
// that brings a program with a window of its own.
fn windowed() void {
    var lines = std.mem.tokenizeScalar(u8, output.items, '\n');
    while (lines.next()) |line| {
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        const name = words.next() orelse continue;
        for (packages) |*package| {
            if (std.mem.eql(u8, package.name, name)) package.windowed = true;
        }
    }
    var line: [128]u8 = undefined;
    setStatus(std.fmt.bufPrint(&line, "{d} packages, {d} installed", .{ packages.len, installed_count }) catch "");
}

// Reads the categories and their icons, if the package is there; they last
// as long as the program (readFile's arena does not).
fn loadCategories(renderer: *c.SDL_Renderer) void {
    const keep = std.heap.c_allocator;
    const contents = readFile(categories_path) orelse return;
    var list: std.ArrayList(Category) = .empty;
    var entries: std.ArrayList(Entry) = .empty;
    var lines = std.mem.tokenizeScalar(u8, contents, '\n');
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, " | ") == null) {
            if (list.items.len > 0) list.items[list.items.len - 1].entries = entries.toOwnedSlice(keep) catch return;
            list.append(keep, .{ .name = keep.dupeSentinel(u8, line, 0) catch return, .entries = &.{} }) catch return;
            continue;
        }
        if (list.items.len == 0) continue;
        var fields = std.mem.splitSequence(u8, line, " | ");
        const package = keep.dupeSentinel(u8, fields.next().?, 0) catch return;
        const name = keep.dupeSentinel(u8, fields.next() orelse package, 0) catch return;
        const command = if (fields.next()) |field| keep.dupeSentinel(u8, field, 0) catch return else null;
        const base = std.fmt.allocPrintSentinel(keep, "{s}/{s}", .{ icons_path, package }, 0) catch return;
        defer keep.free(base);
        entries.append(keep, .{ .package = package, .name = name, .command = command, .icon = c.amy_gui_icon(renderer, base.ptr) }) catch return;
    }
    if (list.items.len > 0) list.items[list.items.len - 1].entries = entries.toOwnedSlice(keep) catch return;
    categories = list.items;
}

fn find(name: []const u8) ?Package {
    for (packages) |package| {
        if (std.mem.eql(u8, package.name, name)) return package;
    }
    return null;
}

// Opens a category's entry: in Ghostty, or by its desktop entry.
fn open(entry: Entry) void {
    if (entry.command != null and std.mem.startsWith(u8, entry.command.?, "!")) {
        start(entry.command.?[1..]);
    } else if (entry.command) |command| {
        var arguments = [_:null]?[*:0]const u8{ "ghostty", if (command.len > 0) "-e" else null, if (command.len > 0) command.ptr else null };
        var pid: c.pid_t = 0;
        if (c.posix_spawnp(&pid, "ghostty", null, null, @ptrCast(&arguments), c.environ) != 0) setStatus("cannot start ghostty");
    } else if (find(entry.package)) |package| {
        if (package.applications.len > 0) start(package.applications[0].exec) else setStatus("it brings no application");
    }
}

// After a list: the package installed from the list, if it is now and a category has it.
fn openInstalled() void {
    const name = open_after orelse return;
    const package = find(name) orelse return;
    if (!package.installed) return;
    open_after = null;
    defer std.heap.c_allocator.free(name);
    for (categories) |category| {
        for (category.entries) |entry| {
            if (std.mem.eql(u8, entry.package, name)) return open(entry);
        }
    }
}

// Starts a desktop entry's Exec line, without its field codes (%f, %U and the rest).
fn start(exec: []const u8) void {
    var arguments: [32:null]?[*:0]const u8 = @splat(null);
    var count: usize = 0;
    var words = std.mem.tokenizeScalar(u8, exec, ' ');
    while (words.next()) |word| {
        if (word[0] == '%' or count == arguments.len) continue;
        arguments[count] = allocator.dupeSentinel(u8, word, 0) catch return;
        count += 1;
    }
    var pid: c.pid_t = 0;
    if (count == 0 or c.posix_spawnp(&pid, arguments[0], null, null, @ptrCast(&arguments), c.environ) != 0) setStatus("cannot start it");
    for (arguments[0..count]) |argument| allocator.free(std.mem.span(argument.?));
}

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
    s.WindowPadding = .{ .x = 12, .y = 10 };
    s.FramePadding = .{ .x = 8, .y = 3 };
    s.CellPadding = .{ .x = 8, .y = 4 };
    s.ItemSpacing = .{ .x = 8, .y = 6 };
    s.ScrollbarSize = 10;
    const colours = [_]struct { c_int, c.ImVec4_c }{
        .{ c.ImGuiCol_Text, text },                 .{ c.ImGuiCol_TextDisabled, muted },
        .{ c.ImGuiCol_WindowBg, background },       .{ c.ImGuiCol_ChildBg, background },
        .{ c.ImGuiCol_PopupBg, panel },             .{ c.ImGuiCol_Border, muted },
        .{ c.ImGuiCol_FrameBg, panel },             .{ c.ImGuiCol_FrameBgHovered, raised },
        .{ c.ImGuiCol_FrameBgActive, raised },      .{ c.ImGuiCol_Button, panel },
        .{ c.ImGuiCol_ButtonHovered, muted },       .{ c.ImGuiCol_ButtonActive, accent },
        .{ c.ImGuiCol_CheckMark, accent },          .{ c.ImGuiCol_Separator, muted },
        .{ c.ImGuiCol_ScrollbarBg, background },    .{ c.ImGuiCol_ScrollbarGrab, muted },
        .{ c.ImGuiCol_ScrollbarGrabHovered, text }, .{ c.ImGuiCol_ScrollbarGrabActive, accent },
        .{ c.ImGuiCol_TextSelectedBg, muted },      .{ c.ImGuiCol_NavCursor, accent },
        .{ c.ImGuiCol_TableBorderLight, panel },    .{ c.ImGuiCol_TableBorderStrong, muted },
        .{ c.ImGuiCol_InputTextCursor, accent },
    };
    for (colours) |entry| s.Colors[@intCast(entry[0])] = entry[1];
}

var search: [128:0]u8 = @splat(0);
// Enter in the search: the package named so, else the first shown, is installed, or opened once
// installed.
var entered = false;
var installed_only = false;
var windowed_only = false;

fn shown(package: Package) bool {
    if (installed_only and !package.installed) return false;
    if (windowed_only and !package.windowed) return false;
    const wanted = std.mem.sliceTo(&search, 0);
    return std.ascii.findIgnoreCase(package.name, wanted) != null or std.ascii.findIgnoreCase(package.description, wanted) != null;
}

// A view's switch: the chosen one in the accent.
fn tab(label: [*:0]const u8, chosen: bool) bool {
    c.igPushStyleColor_Vec4(c.ImGuiCol_Button, if (chosen) accent else panel);
    c.igPushStyleColor_Vec4(c.ImGuiCol_Text, if (chosen) background else text);
    defer c.igPopStyleColor(2);
    return c.igButton(label, .{ .x = 0, .y = 0 });
}

// A package's icon: its category entry's, where it has one.
fn iconOf(name: []const u8) ?*c.SDL_Texture {
    for (categories) |category| {
        for (category.entries) |entry| {
            if (std.mem.eql(u8, entry.package, name)) return entry.icon;
        }
    }
    return null;
}

// The icon in a square of SIDE pixels, its shape kept: drawn into the square's item, so the cursor
// moves once (ImGui refuses a cursor moved back without an item after it).
fn icon(texture: ?*c.SDL_Texture, side: f32) void {
    c.igDummy(.{ .x = side, .y = side });
    var width: c_int = 0;
    var height: c_int = 0;
    if (texture == null or c.SDL_QueryTexture(texture, null, null, &width, &height) != 0 or width == 0 or height == 0) return;
    const scale = side / @as(f32, @floatFromInt(@max(width, height)));
    const w = @as(f32, @floatFromInt(width)) * scale;
    const h = @as(f32, @floatFromInt(height)) * scale;
    const square = c.igGetItemRectMin();
    const corner: c.ImVec2_c = .{ .x = square.x + (side - w) / 2, .y = square.y + (side - h) / 2 };
    c.ImDrawList_AddImage(c.igGetWindowDrawList(), .{ ._TexData = null, ._TexID = @intFromPtr(texture) }, corner, .{ .x = corner.x + w, .y = corner.y + h }, .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 1 }, 0xffffffff);
}

// A package's row: its icon, its name (in the accent once installed) and what it is, then what can
// be done: open what it brought, install or remove; while amy works on it, what amy is doing.
fn row(package: Package, entry: ?Entry, index: usize, act: bool) void {
    c.igTableNextRow(0, 0);
    _ = c.igTableNextColumn();
    icon(if (entry) |e| e.icon else iconOf(package.name), 22);
    _ = c.igTableNextColumn();
    c.igAlignTextToFramePadding();
    c.igTextColored(if (package.installed) accent else text, "%s", if (entry) |e| e.name.ptr else package.name.ptr);
    _ = c.igTableNextColumn();
    c.igAlignTextToFramePadding();
    c.igTextColored(muted, "%s", package.description.ptr);
    _ = c.igTableNextColumn();
    c.igPushID_Int(@intCast(index));
    defer c.igPopID();
    if (busy != null and std.mem.eql(u8, busy.?, package.name)) {
        _ = c.igButton(fetched() orelse if (package.installed) "removing" else "installing", .{ .x = 140, .y = 0 });
        return;
    }
    const openable = package.installed and (entry != null or package.applications.len > 0);
    if (act and busy == null) {
        if (openable) {
            if (entry) |e| open(e) else start(package.applications[0].exec);
        } else if (!package.installed) {
            open_after = std.heap.c_allocator.dupe(u8, package.name) catch null;
            change("install", package.name);
            return;
        }
    }
    if (openable) {
        if (c.igButton("open", .{ .x = 56, .y = 0 })) {
            if (entry) |e| open(e) else start(package.applications[0].exec);
        }
        c.igSameLine(0, 4);
    }
    if (c.igButton(if (package.installed) "remove" else "install", .{ .x = 80, .y = 0 })) {
        if (!package.installed) open_after = std.heap.c_allocator.dupe(u8, package.name) catch null;
        change(if (package.installed) "remove" else "install", package.name);
    }
}

// The list: the chosen category's packages in its order, or every package, as the search and the
// strip's switches narrow them.
fn listView() void {
    c.igBeginDisabled(running != 0);
    defer c.igEndDisabled();
    if (!c.igBeginTable("rows", 4, c.ImGuiTableFlags_BordersInnerH, .{ .x = 0, .y = 0 }, 0)) return;
    c.igTableSetupColumn("icon", c.ImGuiTableColumnFlags_WidthFixed, 22, 0);
    c.igTableSetupColumn("name", c.ImGuiTableColumnFlags_WidthFixed, 170, 0);
    c.igTableSetupColumn("description", c.ImGuiTableColumnFlags_WidthStretch, 1, 0);
    c.igTableSetupColumn("actions", c.ImGuiTableColumnFlags_WidthFixed, 144, 0);
    const target = if (entered) enteredName() else null;
    entered = false;
    // The package the search names exactly comes first, then the others in their order.
    const wanted = std.mem.sliceTo(&search, 0);
    for ([_]bool{ true, false }) |exact| {
        if (choice >= 0) {
            for (categories[@intCast(choice)].entries, 0..) |entry, index| {
                const package = find(entry.package) orelse continue;
                if (shown(package) and std.mem.eql(u8, package.name, wanted) == exact)
                    row(package, entry, index, target != null and std.mem.eql(u8, package.name, target.?));
            }
        } else {
            for (packages, 0..) |package, index| {
                if (shown(package) and std.mem.eql(u8, package.name, wanted) == exact)
                    row(package, null, index, target != null and std.mem.eql(u8, package.name, target.?));
            }
        }
    }
    c.igEndTable();
}

// Enter's package: the one shown whose name is the search, else the first shown.
fn enteredName() ?[]const u8 {
    const wanted = std.mem.sliceTo(&search, 0);
    var first: ?[]const u8 = null;
    if (choice >= 0) {
        for (categories[@intCast(choice)].entries) |entry| {
            const package = find(entry.package) orelse continue;
            if (!shown(package)) continue;
            if (std.mem.eql(u8, package.name, wanted)) return package.name;
            if (first == null) first = package.name;
        }
    } else {
        for (packages) |package| {
            if (!shown(package)) continue;
            if (std.mem.eql(u8, package.name, wanted)) return package.name;
            if (first == null) first = package.name;
        }
    }
    return first;
}

// The strip's switches, on as many lines as they take: a switch beside the last where it fits.
var strip_right: f32 = 0;
fn chip(label: [*:0]const u8, on: bool, first: bool) bool {
    const style_now: *c.ImGuiStyle = c.igGetStyle();
    const width = c.igCalcTextSize(label, null, false, -1).x + style_now.FramePadding.x * 2;
    const right = c.igGetWindowPos().x + c.igGetWindowWidth() - style_now.WindowPadding.x;
    if (!first and strip_right + style_now.ItemSpacing.x + width <= right) c.igSameLine(0, -1);
    const clicked = tab(label, on);
    strip_right = c.igGetItemRectMax().x;
    return clicked;
}

// While amy fetches a package, how many of its megabytes have come: the end of
// its line in the status line, "12.0/512.0 MB".
fn fetched() ?[*:0]const u8 {
    const line = std.mem.sliceTo(&status_line, 0);
    if (!std.mem.endsWith(u8, line, " MB")) return null;
    const count = (std.mem.lastIndexOf(u8, line, ": ") orelse return null) + 2;
    return @ptrCast(&status_line[count]);
}

// A row's install or remove: amy runs it, and the row says so until amy
// lists the packages again.
fn change(what: [*:0]const u8, name: [:0]const u8) void {
    busy = std.heap.c_allocator.dupe(u8, name) catch null;
    amy(what, name.ptr);
}

fn frame() void {
    c.igSetNextWindowPos(.{ .x = 0, .y = 0 }, c.ImGuiCond_Always, .{ .x = 0, .y = 0 });
    c.igSetNextWindowSize(c.igGetMainViewport().*.Size, c.ImGuiCond_Always);
    _ = c.igBegin("amy", null, c.ImGuiWindowFlags_NoDecoration | c.ImGuiWindowFlags_NoMove | c.ImGuiWindowFlags_NoSavedSettings |
        c.ImGuiWindowFlags_NoBringToFrontOnFocus);
    // Every command has a key, outside the search field: arrows move between the buttons, Enter
    // presses one; c and a the two views, / the search, i installed only, w those with windows, q
    // quits. In the search,
    // Enter installs the package named so (else the first shown), or opens it once installed.
    const typing = c.amy_gui_typing();
    const pressed = struct {
        fn key(k: c.ImGuiKey) bool {
            return c.igIsKeyPressed_Bool(k, false);
        }
    }.key;
    if (!typing) {
        if (categories.len > 0 and pressed(c.ImGuiKey_C)) choice = if (choice + 1 < @as(isize, @intCast(categories.len))) choice + 1 else -1;
        if (pressed(c.ImGuiKey_A)) choice = -1;
        if (pressed(c.ImGuiKey_I)) installed_only = !installed_only;
        if (pressed(c.ImGuiKey_W)) windowed_only = !windowed_only;
        if (pressed(c.ImGuiKey_Q)) quit = true;
    }
    c.igAlignTextToFramePadding();
    c.igTextColored(accent, "amy");
    c.igSameLine(0, -1);
    c.igSetNextItemWidth(c.igGetContentRegionAvail().x);
    if (!typing and pressed(c.ImGuiKey_Slash)) c.igSetKeyboardFocusHere(0);
    if (c.igInputTextWithHint("##search", "search", &search, search.len + 1, c.ImGuiInputTextFlags_EnterReturnsTrue | c.ImGuiInputTextFlags_AutoSelectAll, null, null)) entered = true;
    if (chip("all", choice < 0, true)) choice = -1;
    if (chip("installed", installed_only, false)) installed_only = !installed_only;
    if (chip("apps", windowed_only, false)) windowed_only = !windowed_only;
    for (categories, 0..) |category, index| {
        if (chip(category.name.ptr, choice == @as(isize, @intCast(index)), false)) choice = @intCast(index);
    }
    c.igSeparator();

    // The keys beside the status where both fit, on a line of their own where not.
    const keys = "/ search, enter its first  c category  a all  i installed  w apps  arrows enter  q quit";
    const status: [*:0]const u8 = &status_line;
    const keys_width = c.igCalcTextSize(keys, null, false, -1).x;
    const beside = c.igCalcTextSize(status, null, false, -1).x + keys_width + 24 < c.igGetContentRegionAvail().x;
    const footer = c.igGetFrameHeightWithSpacing() * @as(f32, if (beside) 1 else 2);
    if (c.igBeginChild_Str("list", .{ .x = 0, .y = -footer }, 0, 0)) listView();
    c.igEndChild();
    c.igSeparator();
    c.igAlignTextToFramePadding();
    c.igTextColored(if (running != 0) accent else muted, "%s", status);
    if (beside) c.igSameLine(c.igGetWindowWidth() - keys_width - c.igGetStyle().*.WindowPadding.x, -1);
    c.igTextColored(muted, keys);
    c.igEnd();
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
    // The window's class, by which a window manager knows it; SDL reads it at its start, and the
    // programs amy-gui opens have their own (with it, IceWM put them where amy-gui goes).
    _ = c.setenv("SDL_VIDEO_X11_WMCLASS", "amy-gui", 1);
    if (c.SDL_Init(c.SDL_INIT_VIDEO) != 0) {
        _ = c.fprintf(c.stderr, "amy-gui: %s\n", c.SDL_GetError());
        return 1;
    }
    _ = c.unsetenv("SDL_VIDEO_X11_WMCLASS");
    const window = c.SDL_CreateWindow("Packages", c.SDL_WINDOWPOS_UNDEFINED, c.SDL_WINDOWPOS_UNDEFINED, 820, 640, c.SDL_WINDOW_RESIZABLE);
    const renderer = c.SDL_CreateRenderer(window, -1, c.SDL_RENDERER_SOFTWARE);
    if (window == null or renderer == null) {
        _ = c.fprintf(c.stderr, "amy-gui: %s\n", c.SDL_GetError());
        return 1;
    }
    _ = c.igCreateContext(null);
    c.amy_gui_io(font_path, 16);
    loadCategories(renderer.?);
    style();
    _ = c.ImGui_ImplSDL2_InitForSDLRenderer(window, renderer);
    _ = c.ImGui_ImplSDLRenderer2_Init(renderer);

    amy("list", null);
    // A frame is drawn for an event, and ten a second while amy runs; a few
    // more follow each, since ImGui takes queued input and settles a layout
    // over frames.
    const frames = 6;
    var settle: u32 = frames;
    var showing: u64 = 0;
    while (true) {
        var event: c.SDL_Event = undefined;
        if (settle == 0 and c.SDL_WaitEventTimeout(null, if (running != 0) 100 else 1000) != 0) {
            settle = frames;
        }
        while (c.SDL_PollEvent(&event) != 0) {
            _ = c.ImGui_ImplSDL2_ProcessEvent(&event);
            if (event.type == c.SDL_QUIT) return 0;
            if (event.type == c.SDL_WINDOWEVENT) showing = 0;
            settle = frames;
        }
        const before = running;
        poll();
        if (running != 0 or before != 0) settle = @max(settle, 1);
        if (settle == 0) continue;
        settle -= 1;
        c.ImGui_ImplSDLRenderer2_NewFrame();
        c.ImGui_ImplSDL2_NewFrame();
        c.igNewFrame();
        frame();
        if (quit) return 0;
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
