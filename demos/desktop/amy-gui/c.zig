// What amy-gui.zig uses of amy-gui.h, by Zig 0.17.0's translate-c, which the zig package lacks:
//   zig translate-c -target wasm64-emscripten -mcpu=generic+atomics -lc -I /usr/include/cimgui \
//     -I /usr/include/sdl2-x11/SDL2 -isystem /usr/include amy-gui.h
// then only the declarations the program names and those they need, without the aliases in structs.
pub const __helpers = @import("std").zig.c_translation.helpers;
pub const struct__IO_FILE = opaque {
};
pub const FILE = struct__IO_FILE;
pub extern const stderr: ?*FILE;
pub extern fn fopen(noalias [*c]const u8, noalias [*c]const u8) ?*FILE;
pub extern fn fclose(?*FILE) c_int;
pub extern fn fread(noalias ?*anyopaque, usize, usize, noalias ?*FILE) usize;
pub extern fn fprintf(noalias ?*FILE, noalias [*c]const u8, ...) c_int;
pub const struct_ImVec4_c = extern struct {
    x: f32 = 0,
    y: f32 = 0,
    z: f32 = 0,
    w: f32 = 0,
};
pub const ImVec4_c = struct_ImVec4_c;
pub const struct_ImVec2_c = extern struct {
    x: f32 = 0,
    y: f32 = 0,
};
pub const ImVec2_c = struct_ImVec2_c;
pub const ImU64 = c_ulonglong;
pub const ImTextureID = ImU64;
pub const struct_ImTextureRect = extern struct {
    x: c_ushort = 0,
    y: c_ushort = 0,
    w: c_ushort = 0,
    h: c_ushort = 0,
};
pub const ImTextureRect = struct_ImTextureRect;
pub const struct_ImVector_ImTextureRect = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImTextureRect = null,
};
pub const ImVector_ImTextureRect = struct_ImVector_ImTextureRect;
pub const struct_ImTextureData = extern struct {
    UniqueID: c_int = 0,
    Status: ImTextureStatus = @import("std").mem.zeroes(ImTextureStatus),
    BackendUserData: ?*anyopaque = null,
    QueueUserData: ?*anyopaque = null,
    TexID: ImTextureID = 0,
    Format: ImTextureFormat = @import("std").mem.zeroes(ImTextureFormat),
    Width: c_int = 0,
    Height: c_int = 0,
    BytesPerPixel: c_int = 0,
    Pixels: [*c]u8 = null,
    UsedRect: ImTextureRect = @import("std").mem.zeroes(ImTextureRect),
    UpdateRect: ImTextureRect = @import("std").mem.zeroes(ImTextureRect),
    Updates: ImVector_ImTextureRect = @import("std").mem.zeroes(ImVector_ImTextureRect),
    UnusedFrames: c_int = 0,
    RefCount: c_ushort = 0,
    UseColors: bool = false,
    WantDestroyNextFrame: bool = false,
};
pub const ImTextureData = struct_ImTextureData;
pub const struct_ImTextureRef_c = extern struct {
    _TexData: [*c]ImTextureData = null,
    _TexID: ImTextureID = 0,
};
pub const struct_ImVec2i_c = extern struct {
    x: c_int = 0,
    y: c_int = 0,
};
pub const ImTextureRef_c = struct_ImTextureRef_c;
pub const ImDrawIdx = c_ushort;
pub const struct_ImVector_ImDrawIdx = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImDrawIdx = null,
};
pub const ImVector_ImDrawIdx = struct_ImVector_ImDrawIdx;
pub const ImU32 = c_uint;
pub const struct_ImDrawVert = extern struct {
    pos: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    uv: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    col: ImU32 = 0,
};
pub const ImDrawVert = struct_ImDrawVert;
pub const struct_ImVector_ImDrawVert = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImDrawVert = null,
};
pub const ImVector_ImDrawVert = struct_ImVector_ImDrawVert;
pub const ImDrawListFlags = c_int;
pub const ImFontAtlasFlags = c_int;
pub const struct_ImVector_ImTextureDataPtr = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c][*c]ImTextureData = null,
};
pub const ImVector_ImTextureDataPtr = struct_ImVector_ImTextureDataPtr;
pub const struct_ImFontGlyph = opaque {
};
pub const ImFontGlyph = struct_ImFontGlyph;
pub const struct_ImFontBaked = opaque {
};
pub const ImFontBaked = struct_ImFontBaked;
pub const ImFontFlags = c_int;
pub const ImGuiID = c_uint;
pub const ImS8 = i8;
pub const ImWchar16 = c_ushort;
pub const ImWchar = ImWchar16;
pub const struct_ImFontLoader = extern struct {
    Name: [*c]const u8 = null,
    LoaderInit: ?*const fn (atlas: [*c]ImFontAtlas) callconv(.c) bool = null,
    LoaderShutdown: ?*const fn (atlas: [*c]ImFontAtlas) callconv(.c) void = null,
    FontSrcInit: ?*const fn (atlas: [*c]ImFontAtlas, src: [*c]ImFontConfig) callconv(.c) bool = null,
    FontSrcDestroy: ?*const fn (atlas: [*c]ImFontAtlas, src: [*c]ImFontConfig) callconv(.c) void = null,
    FontSrcContainsGlyph: ?*const fn (atlas: [*c]ImFontAtlas, src: [*c]ImFontConfig, codepoint: ImWchar) callconv(.c) bool = null,
    FontBakedInit: ?*const fn (atlas: [*c]ImFontAtlas, src: [*c]ImFontConfig, baked: ?*ImFontBaked, loader_data_for_baked_src: ?*anyopaque) callconv(.c) bool = null,
    FontBakedDestroy: ?*const fn (atlas: [*c]ImFontAtlas, src: [*c]ImFontConfig, baked: ?*ImFontBaked, loader_data_for_baked_src: ?*anyopaque) callconv(.c) void = null,
    FontBakedLoadGlyph: ?*const fn (atlas: [*c]ImFontAtlas, src: [*c]ImFontConfig, baked: ?*ImFontBaked, loader_data_for_baked_src: ?*anyopaque, codepoint: ImWchar, out_glyph: ?*ImFontGlyph, out_advance_x: [*c]f32) callconv(.c) bool = null,
    FontBakedSrcLoaderDataSize: usize = 0,
};
pub const ImFontLoader = struct_ImFontLoader;
pub const struct_ImFontConfig = extern struct {
    Name: [40]u8 = @import("std").mem.zeroes([40]u8),
    FontData: ?*anyopaque = null,
    FontDataSize: c_int = 0,
    FontDataOwnedByAtlas: bool = false,
    MergeMode: bool = false,
    PixelSnapH: bool = false,
    OversampleH: ImS8 = 0,
    OversampleV: ImS8 = 0,
    EllipsisChar: ImWchar = 0,
    SizePixels: f32 = 0,
    GlyphRanges: [*c]const ImWchar = null,
    GlyphExcludeRanges: [*c]const ImWchar = null,
    GlyphOffset: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    GlyphMinAdvanceX: f32 = 0,
    GlyphMaxAdvanceX: f32 = 0,
    GlyphExtraAdvanceX: f32 = 0,
    FontNo: ImU32 = 0,
    FontLoaderFlags: c_uint = 0,
    RasterizerMultiply: f32 = 0,
    RasterizerDensity: f32 = 0,
    ExtraSizeScale: f32 = 0,
    Flags: ImFontFlags = 0,
    DstFont: [*c]ImFont = null,
    FontLoader: [*c]const ImFontLoader = null,
    FontLoaderData: ?*anyopaque = null,
};
pub const ImFontConfig = struct_ImFontConfig;
pub const struct_ImVector_ImFontConfigPtr = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c][*c]ImFontConfig = null,
};
pub const ImVector_ImFontConfigPtr = struct_ImVector_ImFontConfigPtr;
pub const ImU8 = u8;
const union_unnamed_1 = extern union {
    val_i: c_int,
    val_f: f32,
    val_p: ?*anyopaque,
};
pub const struct_ImGuiStoragePair = extern struct {
    key: ImGuiID = 0,
    unnamed_0: union_unnamed_1 = @import("std").mem.zeroes(union_unnamed_1),
};
pub const ImGuiStoragePair = struct_ImGuiStoragePair;
pub const struct_ImVector_ImGuiStoragePair = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImGuiStoragePair = null,
};
pub const ImVector_ImGuiStoragePair = struct_ImVector_ImGuiStoragePair;
pub const struct_ImGuiStorage = extern struct {
    Data: ImVector_ImGuiStoragePair = @import("std").mem.zeroes(ImVector_ImGuiStoragePair),
};
pub const ImGuiStorage = struct_ImGuiStorage;
pub const struct_ImFont = extern struct {
    LastBaked: ?*ImFontBaked = null,
    OwnerAtlas: [*c]ImFontAtlas = null,
    Flags: ImFontFlags = 0,
    CurrentRasterizerDensity: f32 = 0,
    FontId: ImGuiID = 0,
    LegacySize: f32 = 0,
    Sources: ImVector_ImFontConfigPtr = @import("std").mem.zeroes(ImVector_ImFontConfigPtr),
    EllipsisChar: ImWchar = 0,
    FallbackChar: ImWchar = 0,
    Used8kPagesMap: [1]ImU8 = @import("std").mem.zeroes([1]ImU8),
    EllipsisAutoBake: bool = false,
    RemapPairs: ImGuiStorage = @import("std").mem.zeroes(ImGuiStorage),
};
pub const ImFont = struct_ImFont;
pub const struct_ImVector_ImFontPtr = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c][*c]ImFont = null,
};
pub const ImVector_ImFontPtr = struct_ImVector_ImFontPtr;
pub const struct_ImVector_ImFontConfig = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImFontConfig = null,
};
pub const ImVector_ImFontConfig = struct_ImVector_ImFontConfig;
pub const struct_ImVector_ImDrawListSharedDataPtr = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c][*c]ImDrawListSharedData = null,
};
pub const ImVector_ImDrawListSharedDataPtr = struct_ImVector_ImDrawListSharedDataPtr;
pub const struct_stbrp_context_opaque = extern struct {
    data: [80]u8 = @import("std").mem.zeroes([80]u8),
};
pub const stbrp_context_opaque = struct_stbrp_context_opaque;
pub const struct_stbrp_node = opaque {};
pub const stbrp_node = struct_stbrp_node;
pub const stbrp_node_im = stbrp_node;
pub const struct_ImVector_stbrp_node_im = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: ?*stbrp_node_im = null,
};
pub const ImVector_stbrp_node_im = struct_ImVector_stbrp_node_im;
// root/usr/include/cimgui/cimgui.h:3573:9: warning: struct demoted to opaque type - has bitfield
pub const struct_ImFontAtlasRectEntry = opaque {};
pub const ImFontAtlasRectEntry = struct_ImFontAtlasRectEntry;
pub const struct_ImVector_ImFontAtlasRectEntry = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: ?*ImFontAtlasRectEntry = null,
};
pub const ImVector_ImFontAtlasRectEntry = struct_ImVector_ImFontAtlasRectEntry;
pub const struct_ImVector_unsigned_char = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]u8 = null,
};
pub const ImVector_unsigned_char = struct_ImVector_unsigned_char;
pub const ImVec2i_c = struct_ImVec2i_c;
pub const struct_ImVector_ImFontBakedPtr = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]?*ImFontBaked = null,
};
pub const ImVector_ImFontBakedPtr = struct_ImVector_ImFontBakedPtr;
pub const struct_ImStableVector_ImFontBaked__32 = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Blocks: ImVector_ImFontBakedPtr = @import("std").mem.zeroes(ImVector_ImFontBakedPtr),
};
pub const ImStableVector_ImFontBaked__32 = struct_ImStableVector_ImFontBaked__32;
pub const ImFontAtlasRectId = c_int;
pub const struct_ImFontAtlasBuilder = extern struct {
    PackContext: stbrp_context_opaque = @import("std").mem.zeroes(stbrp_context_opaque),
    PackNodes: ImVector_stbrp_node_im = @import("std").mem.zeroes(ImVector_stbrp_node_im),
    Rects: ImVector_ImTextureRect = @import("std").mem.zeroes(ImVector_ImTextureRect),
    RectsIndex: ImVector_ImFontAtlasRectEntry = @import("std").mem.zeroes(ImVector_ImFontAtlasRectEntry),
    TempBuffer: ImVector_unsigned_char = @import("std").mem.zeroes(ImVector_unsigned_char),
    RectsIndexFreeListStart: c_int = 0,
    RectsPackedCount: c_int = 0,
    RectsPackedSurface: c_int = 0,
    RectsDiscardedCount: c_int = 0,
    RectsDiscardedSurface: c_int = 0,
    FrameCount: c_int = 0,
    MaxRectSize: ImVec2i_c = @import("std").mem.zeroes(ImVec2i_c),
    MaxRectBounds: ImVec2i_c = @import("std").mem.zeroes(ImVec2i_c),
    LockDisableResize: bool = false,
    PreloadedAllGlyphsRanges: bool = false,
    BakedPool: ImStableVector_ImFontBaked__32 = @import("std").mem.zeroes(ImStableVector_ImFontBaked__32),
    BakedMap: ImGuiStorage = @import("std").mem.zeroes(ImGuiStorage),
    BakedDiscardedCount: c_int = 0,
    PackIdMouseCursors: ImFontAtlasRectId = 0,
    PackIdLinesTexData: ImFontAtlasRectId = 0,
};
pub const ImFontAtlasBuilder = struct_ImFontAtlasBuilder;
pub const ImGuiViewportFlags = c_int;
pub const struct_ImGuiViewport = extern struct {
    ID: ImGuiID = 0,
    Flags: ImGuiViewportFlags = 0,
    Pos: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    Size: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    FramebufferScale: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    WorkPos: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    WorkSize: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    PlatformHandle: ?*anyopaque = null,
    PlatformHandleRaw: ?*anyopaque = null,
};
pub const ImGuiViewport = struct_ImGuiViewport;
pub const ImGuiTreeNodeFlags = c_int;
pub const ImGuiHoveredFlags = c_int;
pub const struct_ImGuiStyle = extern struct {
    FontSizeBase: f32 = 0,
    FontScaleMain: f32 = 0,
    FontScaleDpi: f32 = 0,
    Alpha: f32 = 0,
    DisabledAlpha: f32 = 0,
    WindowPadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    WindowRounding: f32 = 0,
    WindowBorderSize: f32 = 0,
    WindowBorderHoverPadding: f32 = 0,
    WindowMinSize: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    WindowTitleAlign: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    WindowMenuButtonPosition: ImGuiDir = @import("std").mem.zeroes(ImGuiDir),
    ChildRounding: f32 = 0,
    ChildBorderSize: f32 = 0,
    PopupRounding: f32 = 0,
    PopupBorderSize: f32 = 0,
    FramePadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    FrameRounding: f32 = 0,
    FrameBorderSize: f32 = 0,
    ItemSpacing: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    ItemInnerSpacing: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    CellPadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    TouchExtraPadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    IndentSpacing: f32 = 0,
    ColumnsMinSpacing: f32 = 0,
    ScrollbarSize: f32 = 0,
    ScrollbarRounding: f32 = 0,
    ScrollbarPadding: f32 = 0,
    GrabMinSize: f32 = 0,
    GrabRounding: f32 = 0,
    LogSliderDeadzone: f32 = 0,
    ImageRounding: f32 = 0,
    ImageBorderSize: f32 = 0,
    TabRounding: f32 = 0,
    TabBorderSize: f32 = 0,
    TabMinWidthBase: f32 = 0,
    TabMinWidthShrink: f32 = 0,
    TabCloseButtonMinWidthSelected: f32 = 0,
    TabCloseButtonMinWidthUnselected: f32 = 0,
    TabBarBorderSize: f32 = 0,
    TabBarOverlineSize: f32 = 0,
    TableAngledHeadersAngle: f32 = 0,
    TableAngledHeadersTextAlign: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    TreeLinesFlags: ImGuiTreeNodeFlags = 0,
    TreeLinesSize: f32 = 0,
    TreeLinesRounding: f32 = 0,
    MenuItemRounding: f32 = 0,
    SelectableRounding: f32 = 0,
    DragDropTargetRounding: f32 = 0,
    DragDropTargetBorderSize: f32 = 0,
    DragDropTargetPadding: f32 = 0,
    ColorMarkerSize: f32 = 0,
    ColorButtonPosition: ImGuiDir = @import("std").mem.zeroes(ImGuiDir),
    ButtonTextAlign: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    SelectableTextAlign: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    InputTextCursorSize: f32 = 0,
    SeparatorSize: f32 = 0,
    SeparatorTextBorderSize: f32 = 0,
    SeparatorTextAlign: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    SeparatorTextPadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    DisplayWindowPadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    DisplaySafeAreaPadding: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    MouseCursorScale: f32 = 0,
    AntiAliasedLines: bool = false,
    AntiAliasedLinesUseTex: bool = false,
    AntiAliasedFill: bool = false,
    CurveTessellationTol: f32 = 0,
    CircleTessellationMaxError: f32 = 0,
    Colors: [61]ImVec4_c = @import("std").mem.zeroes([61]ImVec4_c),
    HoverStationaryDelay: f32 = 0,
    HoverDelayShort: f32 = 0,
    HoverDelayNormal: f32 = 0,
    HoverFlagsForTooltipMouse: ImGuiHoveredFlags = 0,
    HoverFlagsForTooltipNav: ImGuiHoveredFlags = 0,
    _MainScale: f32 = 0,
    _NextFrameFontSizeBase: f32 = 0,
};
pub const ImGuiStyle = struct_ImGuiStyle;
pub const ImGuiWindowFlags = c_int;
pub const ImGuiChildFlags = c_int;
pub const struct_ImVector_ImDrawListPtr = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c][*c]ImDrawList = null,
};
pub const ImVector_ImDrawListPtr = struct_ImVector_ImDrawListPtr;
pub const struct_ImDrawData = extern struct {
    Valid: bool = false,
    FrameCount: c_int = 0,
    TotalIdxCount: c_int = 0,
    TotalVtxCount: c_int = 0,
    CmdLists: ImVector_ImDrawListPtr = @import("std").mem.zeroes(ImVector_ImDrawListPtr),
    DisplayPos: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    DisplaySize: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    FramebufferScale: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    OwnerViewport: [*c]ImGuiViewport = null,
    Textures: [*c]ImVector_ImTextureDataPtr = null,
};
pub const ImDrawData = struct_ImDrawData;
pub const ImGuiCond = c_int;
pub const ImGuiCol = c_int;
pub const ImGuiTableFlags = c_int;
pub const ImGuiTableColumnFlags = c_int;
pub const ImDrawChannel = struct_ImDrawChannel;
pub const struct_ImVector_ImDrawChannel = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImDrawChannel = null,
};
pub const ImVector_ImDrawChannel = struct_ImVector_ImDrawChannel;
pub const struct_ImDrawListSplitter = extern struct {
    _Current: c_int = 0,
    _Count: c_int = 0,
    _Channels: ImVector_ImDrawChannel = @import("std").mem.zeroes(ImVector_ImDrawChannel),
};
pub const ImDrawListSplitter = struct_ImDrawListSplitter;
pub const struct_ImGuiContext = opaque {
};
pub const ImGuiContext = struct_ImGuiContext;
pub const struct_ImFontAtlas = extern struct {
    Flags: ImFontAtlasFlags = 0,
    TexDesiredFormat: ImTextureFormat = @import("std").mem.zeroes(ImTextureFormat),
    TexGlyphPadding: c_int = 0,
    TexMinWidth: c_int = 0,
    TexMinHeight: c_int = 0,
    TexMaxWidth: c_int = 0,
    TexMaxHeight: c_int = 0,
    UserData: ?*anyopaque = null,
    TexRef: ImTextureRef_c = @import("std").mem.zeroes(ImTextureRef_c),
    TexData: [*c]ImTextureData = null,
    TexList: ImVector_ImTextureDataPtr = @import("std").mem.zeroes(ImVector_ImTextureDataPtr),
    Locked: bool = false,
    RendererHasTextures: bool = false,
    TexIsBuilt: bool = false,
    TexPixelsUseColors: bool = false,
    TexUvScale: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    TexUvWhitePixel: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    Fonts: ImVector_ImFontPtr = @import("std").mem.zeroes(ImVector_ImFontPtr),
    Sources: ImVector_ImFontConfig = @import("std").mem.zeroes(ImVector_ImFontConfig),
    TexUvLines: [33]ImVec4_c = @import("std").mem.zeroes([33]ImVec4_c),
    TexNextUniqueID: c_int = 0,
    FontNextUniqueID: c_int = 0,
    DrawListSharedDatas: ImVector_ImDrawListSharedDataPtr = @import("std").mem.zeroes(ImVector_ImDrawListSharedDataPtr),
    Builder: [*c]ImFontAtlasBuilder = null,
    FontLoader: [*c]const ImFontLoader = null,
    FontLoaderName: [*c]const u8 = null,
    FontLoaderData: ?*anyopaque = null,
    FontLoaderFlags: c_uint = 0,
    RefCount: c_int = 0,
    OwnerContext: ?*ImGuiContext = null,
};
pub const ImFontAtlas = struct_ImFontAtlas;
pub const struct_ImVector_ImVec2 = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImVec2_c = null,
};
pub const ImVector_ImVec2 = struct_ImVector_ImVec2;
pub const struct_ImDrawListSharedData = extern struct {
    TexUvWhitePixel: ImVec2_c = @import("std").mem.zeroes(ImVec2_c),
    TexUvLines: [*c]const ImVec4_c = null,
    FontAtlas: [*c]ImFontAtlas = null,
    Font: [*c]ImFont = null,
    FontSize: f32 = 0,
    FontScale: f32 = 0,
    CurveTessellationTol: f32 = 0,
    CircleTessellationMaxError: f32 = 0,
    InitialFringeScale: f32 = 0,
    InitialFlags: ImDrawListFlags = 0,
    ClipRectFullscreen: ImVec4_c = @import("std").mem.zeroes(ImVec4_c),
    TempBuffer: ImVector_ImVec2 = @import("std").mem.zeroes(ImVector_ImVec2),
    DrawLists: ImVector_ImDrawListPtr = @import("std").mem.zeroes(ImVector_ImDrawListPtr),
    Context: ?*ImGuiContext = null,
    ArcFastVtx: [48]ImVec2_c = @import("std").mem.zeroes([48]ImVec2_c),
    ArcFastRadiusCutoff: f32 = 0,
    CircleSegmentCounts: [64]ImU8 = @import("std").mem.zeroes([64]ImU8),
};
pub const ImDrawListSharedData = struct_ImDrawListSharedData;
pub const struct_ImDrawCmdHeader = extern struct {
    ClipRect: ImVec4_c = @import("std").mem.zeroes(ImVec4_c),
    TexRef: ImTextureRef_c = @import("std").mem.zeroes(ImTextureRef_c),
    VtxOffset: c_uint = 0,
};
pub const ImDrawCmdHeader = struct_ImDrawCmdHeader;
pub const struct_ImVector_ImVec4 = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImVec4_c = null,
};
pub const ImVector_ImVec4 = struct_ImVector_ImVec4;
pub const struct_ImVector_ImTextureRef = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImTextureRef_c = null,
};
pub const ImVector_ImTextureRef = struct_ImVector_ImTextureRef;
pub const struct_ImVector_ImU8 = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImU8 = null,
};
pub const ImVector_ImU8 = struct_ImVector_ImU8;
pub const struct_ImDrawList = extern struct {
    CmdBuffer: ImVector_ImDrawCmd = @import("std").mem.zeroes(ImVector_ImDrawCmd),
    IdxBuffer: ImVector_ImDrawIdx = @import("std").mem.zeroes(ImVector_ImDrawIdx),
    VtxBuffer: ImVector_ImDrawVert = @import("std").mem.zeroes(ImVector_ImDrawVert),
    Flags: ImDrawListFlags = 0,
    _VtxCurrentIdx: c_uint = 0,
    _Data: [*c]ImDrawListSharedData = null,
    _VtxWritePtr: [*c]ImDrawVert = null,
    _IdxWritePtr: [*c]ImDrawIdx = null,
    _Path: ImVector_ImVec2 = @import("std").mem.zeroes(ImVector_ImVec2),
    _CmdHeader: ImDrawCmdHeader = @import("std").mem.zeroes(ImDrawCmdHeader),
    _Splitter: ImDrawListSplitter = @import("std").mem.zeroes(ImDrawListSplitter),
    _ClipRectStack: ImVector_ImVec4 = @import("std").mem.zeroes(ImVector_ImVec4),
    _TextureStack: ImVector_ImTextureRef = @import("std").mem.zeroes(ImVector_ImTextureRef),
    _CallbacksDataBuf: ImVector_ImU8 = @import("std").mem.zeroes(ImVector_ImU8),
    _FringeScale: f32 = 0,
    _OwnerName: [*c]const u8 = null,
};
pub const ImDrawList = struct_ImDrawList;
pub const ImDrawCallback = ?*const fn (parent_list: [*c]const ImDrawList, cmd: [*c]const ImDrawCmd) callconv(.c) void;
pub const struct_ImDrawCmd = extern struct {
    ClipRect: ImVec4_c = @import("std").mem.zeroes(ImVec4_c),
    TexRef: ImTextureRef_c = @import("std").mem.zeroes(ImTextureRef_c),
    VtxOffset: c_uint = 0,
    IdxOffset: c_uint = 0,
    ElemCount: c_uint = 0,
    UserCallback: ImDrawCallback = null,
    UserCallbackData: ?*anyopaque = null,
    UserCallbackDataSize: c_int = 0,
    UserCallbackDataOffset: c_int = 0,
};
pub const ImDrawCmd = struct_ImDrawCmd;
pub const struct_ImVector_ImDrawCmd = extern struct {
    Size: c_int = 0,
    Capacity: c_int = 0,
    Data: [*c]ImDrawCmd = null,
};
pub const ImVector_ImDrawCmd = struct_ImVector_ImDrawCmd;
pub const struct_ImDrawChannel = extern struct {
    _CmdBuffer: ImVector_ImDrawCmd = @import("std").mem.zeroes(ImVector_ImDrawCmd),
    _IdxBuffer: ImVector_ImDrawIdx = @import("std").mem.zeroes(ImVector_ImDrawIdx),
};
pub const ImGuiInputTextFlags = c_int;
pub const struct_ImGuiInputTextCallbackData = extern struct {
    Ctx: ?*ImGuiContext = null,
    EventFlag: ImGuiInputTextFlags = 0,
    Flags: ImGuiInputTextFlags = 0,
    UserData: ?*anyopaque = null,
    ID: ImGuiID = 0,
    EventKey: ImGuiKey = @import("std").mem.zeroes(ImGuiKey),
    EventChar: ImWchar = 0,
    EventActivated: bool = false,
    BufDirty: bool = false,
    Buf: [*c]u8 = null,
    BufTextLen: c_int = 0,
    BufSize: c_int = 0,
    CursorPos: c_int = 0,
    SelectionStart: c_int = 0,
    SelectionEnd: c_int = 0,
};
pub const ImGuiInputTextCallbackData = struct_ImGuiInputTextCallbackData;
pub const ImGuiTableRowFlags = c_int;
pub const ImGuiInputTextCallback = ?*const fn (data: [*c]ImGuiInputTextCallbackData) callconv(.c) c_int;
pub const ImGuiWindowFlags_NoMove: c_int = 4;
pub const ImGuiWindowFlags_NoSavedSettings: c_int = 256;
pub const ImGuiWindowFlags_NoBringToFrontOnFocus: c_int = 8192;
pub const ImGuiWindowFlags_NoDecoration: c_int = 43;
pub const ImGuiInputTextFlags_EnterReturnsTrue: c_int = 64;
pub const ImGuiInputTextFlags_AutoSelectAll: c_int = 4096;
pub const ImGuiDir = c_int;
pub const ImGuiKey_A: c_int = 546;
pub const ImGuiKey_C: c_int = 548;
pub const ImGuiKey_I: c_int = 554;
pub const ImGuiKey_Q: c_int = 562;
pub const ImGuiKey_W: c_int = 568;
pub const ImGuiKey_Slash: c_int = 600;
pub const ImGuiKey = c_uint;
pub const ImGuiCol_Text: c_int = 0;
pub const ImGuiCol_TextDisabled: c_int = 1;
pub const ImGuiCol_WindowBg: c_int = 2;
pub const ImGuiCol_ChildBg: c_int = 3;
pub const ImGuiCol_PopupBg: c_int = 4;
pub const ImGuiCol_Border: c_int = 5;
pub const ImGuiCol_FrameBg: c_int = 7;
pub const ImGuiCol_FrameBgHovered: c_int = 8;
pub const ImGuiCol_FrameBgActive: c_int = 9;
pub const ImGuiCol_ScrollbarBg: c_int = 14;
pub const ImGuiCol_ScrollbarGrab: c_int = 15;
pub const ImGuiCol_ScrollbarGrabHovered: c_int = 16;
pub const ImGuiCol_ScrollbarGrabActive: c_int = 17;
pub const ImGuiCol_CheckMark: c_int = 18;
pub const ImGuiCol_Button: c_int = 22;
pub const ImGuiCol_ButtonHovered: c_int = 23;
pub const ImGuiCol_ButtonActive: c_int = 24;
pub const ImGuiCol_Separator: c_int = 28;
pub const ImGuiCol_InputTextCursor: c_int = 34;
pub const ImGuiCol_TableBorderStrong: c_int = 47;
pub const ImGuiCol_TableBorderLight: c_int = 48;
pub const ImGuiCol_TextSelectedBg: c_int = 52;
pub const ImGuiCol_NavCursor: c_int = 57;
pub const ImGuiCond_Always: c_int = 1;
pub const ImGuiTableFlags_BordersInnerH: c_int = 128;
pub const ImGuiTableColumnFlags_WidthStretch: c_int = 8;
pub const ImGuiTableColumnFlags_WidthFixed: c_int = 16;
pub const ImTextureFormat = c_uint;
pub const ImTextureStatus = c_uint;
pub extern fn igCreateContext(shared_font_atlas: [*c]ImFontAtlas) ?*ImGuiContext;
pub extern fn igGetStyle() [*c]ImGuiStyle;
pub extern fn igNewFrame() void;
pub extern fn igRender() void;
pub extern fn igGetDrawData() [*c]ImDrawData;
pub extern fn igBegin(name: [*c]const u8, p_open: [*c]bool, flags: ImGuiWindowFlags) bool;
pub extern fn igEnd() void;
pub extern fn igBeginChild_Str(str_id: [*c]const u8, size: ImVec2_c, child_flags: ImGuiChildFlags, window_flags: ImGuiWindowFlags) bool;
pub extern fn igEndChild() void;
pub extern fn igGetWindowDrawList() [*c]ImDrawList;
pub extern fn igGetWindowPos() ImVec2_c;
pub extern fn igGetWindowWidth() f32;
pub extern fn igSetNextWindowPos(pos: ImVec2_c, cond: ImGuiCond, pivot: ImVec2_c) void;
pub extern fn igSetNextWindowSize(size: ImVec2_c, cond: ImGuiCond) void;
pub extern fn igPushStyleColor_Vec4(idx: ImGuiCol, col: ImVec4_c) void;
pub extern fn igPopStyleColor(count: c_int) void;
pub extern fn igSetNextItemWidth(item_width: f32) void;
pub extern fn igGetContentRegionAvail() ImVec2_c;
pub extern fn igSeparator() void;
pub extern fn igSameLine(offset_from_start_x: f32, spacing: f32) void;
pub extern fn igDummy(size: ImVec2_c) void;
pub extern fn igAlignTextToFramePadding() void;
pub extern fn igGetFrameHeightWithSpacing() f32;
pub extern fn igPushID_Int(int_id: c_int) void;
pub extern fn igPopID() void;
pub extern fn igTextColored(col: ImVec4_c, fmt: [*c]const u8, ...) void;
pub extern fn igButton(label: [*c]const u8, size: ImVec2_c) bool;
pub extern fn igInputTextWithHint(label: [*c]const u8, hint: [*c]const u8, buf: [*c]u8, buf_size: usize, flags: ImGuiInputTextFlags, callback: ImGuiInputTextCallback, user_data: ?*anyopaque) bool;
pub extern fn igBeginTable(str_id: [*c]const u8, columns: c_int, flags: ImGuiTableFlags, outer_size: ImVec2_c, inner_width: f32) bool;
pub extern fn igEndTable() void;
pub extern fn igTableNextRow(row_flags: ImGuiTableRowFlags, min_row_height: f32) void;
pub extern fn igTableNextColumn() bool;
pub extern fn igTableSetupColumn(label: [*c]const u8, flags: ImGuiTableColumnFlags, init_width_or_weight: f32, user_data: ImGuiID) void;
pub extern fn igBeginDisabled(disabled: bool) void;
pub extern fn igEndDisabled() void;
pub extern fn igSetKeyboardFocusHere(offset: c_int) void;
pub extern fn igGetItemRectMin() ImVec2_c;
pub extern fn igGetItemRectMax() ImVec2_c;
pub extern fn igGetMainViewport() [*c]ImGuiViewport;
pub extern fn igCalcTextSize(text: [*c]const u8, text_end: [*c]const u8, hide_text_after_double_hash: bool, wrap_width: f32) ImVec2_c;
pub extern fn igIsKeyPressed_Bool(key: ImGuiKey, repeat: bool) bool;
pub extern fn ImDrawList_AddImage(self: [*c]ImDrawList, tex_ref: ImTextureRef_c, p_min: ImVec2_c, p_max: ImVec2_c, uv_min: ImVec2_c, uv_max: ImVec2_c, col: ImU32) void;
pub const pid_t = c_int;
pub const struct___sigset_t = extern struct {
    __bits: [16]c_ulong = @import("std").mem.zeroes([16]c_ulong),
};
pub const sigset_t = struct___sigset_t;
pub extern fn setenv([*c]const u8, [*c]const u8, c_int) c_int;
pub extern fn unsetenv([*c]const u8) c_int;
pub extern fn index([*c]const u8, c_int) [*c]u8;
pub const Sint8 = i8;
pub const Uint8 = u8;
pub const Sint16 = i16;
pub const Uint16 = u16;
pub const Sint32 = i32;
pub const Uint32 = u32;
pub const Sint64 = i64;
pub const Uint64 = u64;
comptime {
    if (!(@sizeOf(Uint8) == @as(c_ulong, 1))) @compileError("static assertion failed \"sizeof(Uint8) == 1\"");
}
comptime {
    if (!(@sizeOf(Sint8) == @as(c_ulong, 1))) @compileError("static assertion failed \"sizeof(Sint8) == 1\"");
}
comptime {
    if (!(@sizeOf(Uint16) == @as(c_ulong, 2))) @compileError("static assertion failed \"sizeof(Uint16) == 2\"");
}
comptime {
    if (!(@sizeOf(Sint16) == @as(c_ulong, 2))) @compileError("static assertion failed \"sizeof(Sint16) == 2\"");
}
comptime {
    if (!(@sizeOf(Uint32) == @as(c_ulong, 4))) @compileError("static assertion failed \"sizeof(Uint32) == 4\"");
}
comptime {
    if (!(@sizeOf(Sint32) == @as(c_ulong, 4))) @compileError("static assertion failed \"sizeof(Sint32) == 4\"");
}
comptime {
    if (!(@sizeOf(Uint64) == @as(c_ulong, 8))) @compileError("static assertion failed \"sizeof(Uint64) == 8\"");
}
comptime {
    if (!(@sizeOf(Sint64) == @as(c_ulong, 8))) @compileError("static assertion failed \"sizeof(Sint64) == 8\"");
}
pub extern fn SDL_GetError() [*c]const u8;
pub const struct_SDL_Window = opaque {
};
pub const SDL_Window = struct_SDL_Window;
pub const SDL_WINDOW_RESIZABLE: c_int = 32;
pub extern fn SDL_CreateWindow(title: [*c]const u8, x: c_int, y: c_int, w: c_int, h: c_int, flags: Uint32) ?*SDL_Window;
pub const enum_SDL_Scancode = c_uint;
pub const SDL_Scancode = enum_SDL_Scancode;
pub const SDL_Keycode = Sint32;
pub const struct_SDL_Keysym = extern struct {
    scancode: SDL_Scancode = @import("std").mem.zeroes(SDL_Scancode),
    sym: SDL_Keycode = 0,
    mod: Uint16 = 0,
    unused: Uint32 = 0,
};
pub const SDL_Keysym = struct_SDL_Keysym;
pub const SDL_JoystickID = Sint32;
pub const SDL_JoystickPowerLevel = c_int;
pub const SDL_TouchID = Sint64;
pub const SDL_FingerID = Sint64;
pub const SDL_GestureID = Sint64;
pub const SDL_QUIT: c_int = 256;
pub const SDL_WINDOWEVENT: c_int = 512;
pub const struct_SDL_CommonEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
};
pub const SDL_CommonEvent = struct_SDL_CommonEvent;
pub const struct_SDL_DisplayEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    display: Uint32 = 0,
    event: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
    data1: Sint32 = 0,
};
pub const SDL_DisplayEvent = struct_SDL_DisplayEvent;
pub const struct_SDL_WindowEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    event: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
    data1: Sint32 = 0,
    data2: Sint32 = 0,
};
pub const SDL_WindowEvent = struct_SDL_WindowEvent;
pub const struct_SDL_KeyboardEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    state: Uint8 = 0,
    repeat: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
    keysym: SDL_Keysym = @import("std").mem.zeroes(SDL_Keysym),
};
pub const SDL_KeyboardEvent = struct_SDL_KeyboardEvent;
pub const struct_SDL_TextEditingEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    text: [32]u8 = @import("std").mem.zeroes([32]u8),
    start: Sint32 = 0,
    length: Sint32 = 0,
};
pub const SDL_TextEditingEvent = struct_SDL_TextEditingEvent;
pub const struct_SDL_TextEditingExtEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    text: [*c]u8 = null,
    start: Sint32 = 0,
    length: Sint32 = 0,
};
pub const SDL_TextEditingExtEvent = struct_SDL_TextEditingExtEvent;
pub const struct_SDL_TextInputEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    text: [32]u8 = @import("std").mem.zeroes([32]u8),
};
pub const SDL_TextInputEvent = struct_SDL_TextInputEvent;
pub const struct_SDL_MouseMotionEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    which: Uint32 = 0,
    state: Uint32 = 0,
    x: Sint32 = 0,
    y: Sint32 = 0,
    xrel: Sint32 = 0,
    yrel: Sint32 = 0,
};
pub const SDL_MouseMotionEvent = struct_SDL_MouseMotionEvent;
pub const struct_SDL_MouseButtonEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    which: Uint32 = 0,
    button: Uint8 = 0,
    state: Uint8 = 0,
    clicks: Uint8 = 0,
    padding1: Uint8 = 0,
    x: Sint32 = 0,
    y: Sint32 = 0,
};
pub const SDL_MouseButtonEvent = struct_SDL_MouseButtonEvent;
pub const struct_SDL_MouseWheelEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    which: Uint32 = 0,
    x: Sint32 = 0,
    y: Sint32 = 0,
    direction: Uint32 = 0,
    preciseX: f32 = 0,
    preciseY: f32 = 0,
    mouseX: Sint32 = 0,
    mouseY: Sint32 = 0,
};
pub const SDL_MouseWheelEvent = struct_SDL_MouseWheelEvent;
pub const struct_SDL_JoyAxisEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    axis: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
    value: Sint16 = 0,
    padding4: Uint16 = 0,
};
pub const SDL_JoyAxisEvent = struct_SDL_JoyAxisEvent;
pub const struct_SDL_JoyBallEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    ball: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
    xrel: Sint16 = 0,
    yrel: Sint16 = 0,
};
pub const SDL_JoyBallEvent = struct_SDL_JoyBallEvent;
pub const struct_SDL_JoyHatEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    hat: Uint8 = 0,
    value: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
};
pub const SDL_JoyHatEvent = struct_SDL_JoyHatEvent;
pub const struct_SDL_JoyButtonEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    button: Uint8 = 0,
    state: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
};
pub const SDL_JoyButtonEvent = struct_SDL_JoyButtonEvent;
pub const struct_SDL_JoyDeviceEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: Sint32 = 0,
};
pub const SDL_JoyDeviceEvent = struct_SDL_JoyDeviceEvent;
pub const struct_SDL_JoyBatteryEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    level: SDL_JoystickPowerLevel = @import("std").mem.zeroes(SDL_JoystickPowerLevel),
};
pub const SDL_JoyBatteryEvent = struct_SDL_JoyBatteryEvent;
pub const struct_SDL_ControllerAxisEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    axis: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
    value: Sint16 = 0,
    padding4: Uint16 = 0,
};
pub const SDL_ControllerAxisEvent = struct_SDL_ControllerAxisEvent;
pub const struct_SDL_ControllerButtonEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    button: Uint8 = 0,
    state: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
};
pub const SDL_ControllerButtonEvent = struct_SDL_ControllerButtonEvent;
pub const struct_SDL_ControllerDeviceEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: Sint32 = 0,
};
pub const SDL_ControllerDeviceEvent = struct_SDL_ControllerDeviceEvent;
pub const struct_SDL_ControllerTouchpadEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    touchpad: Sint32 = 0,
    finger: Sint32 = 0,
    x: f32 = 0,
    y: f32 = 0,
    pressure: f32 = 0,
};
pub const SDL_ControllerTouchpadEvent = struct_SDL_ControllerTouchpadEvent;
pub const struct_SDL_ControllerSensorEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: SDL_JoystickID = 0,
    sensor: Sint32 = 0,
    data: [3]f32 = @import("std").mem.zeroes([3]f32),
    timestamp_us: Uint64 = 0,
};
pub const SDL_ControllerSensorEvent = struct_SDL_ControllerSensorEvent;
pub const struct_SDL_AudioDeviceEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: Uint32 = 0,
    iscapture: Uint8 = 0,
    padding1: Uint8 = 0,
    padding2: Uint8 = 0,
    padding3: Uint8 = 0,
};
pub const SDL_AudioDeviceEvent = struct_SDL_AudioDeviceEvent;
pub const struct_SDL_TouchFingerEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    touchId: SDL_TouchID = 0,
    fingerId: SDL_FingerID = 0,
    x: f32 = 0,
    y: f32 = 0,
    dx: f32 = 0,
    dy: f32 = 0,
    pressure: f32 = 0,
    windowID: Uint32 = 0,
};
pub const SDL_TouchFingerEvent = struct_SDL_TouchFingerEvent;
pub const struct_SDL_MultiGestureEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    touchId: SDL_TouchID = 0,
    dTheta: f32 = 0,
    dDist: f32 = 0,
    x: f32 = 0,
    y: f32 = 0,
    numFingers: Uint16 = 0,
    padding: Uint16 = 0,
};
pub const SDL_MultiGestureEvent = struct_SDL_MultiGestureEvent;
pub const struct_SDL_DollarGestureEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    touchId: SDL_TouchID = 0,
    gestureId: SDL_GestureID = 0,
    numFingers: Uint32 = 0,
    @"error": f32 = 0,
    x: f32 = 0,
    y: f32 = 0,
};
pub const SDL_DollarGestureEvent = struct_SDL_DollarGestureEvent;
pub const struct_SDL_DropEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    file: [*c]u8 = null,
    windowID: Uint32 = 0,
};
pub const SDL_DropEvent = struct_SDL_DropEvent;
pub const struct_SDL_SensorEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    which: Sint32 = 0,
    data: [6]f32 = @import("std").mem.zeroes([6]f32),
    timestamp_us: Uint64 = 0,
};
pub const SDL_SensorEvent = struct_SDL_SensorEvent;
pub const struct_SDL_QuitEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
};
pub const SDL_QuitEvent = struct_SDL_QuitEvent;
pub const struct_SDL_UserEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    windowID: Uint32 = 0,
    code: Sint32 = 0,
    data1: ?*anyopaque = null,
    data2: ?*anyopaque = null,
};
pub const SDL_UserEvent = struct_SDL_UserEvent;
pub const struct_SDL_SysWMmsg = opaque {};
pub const SDL_SysWMmsg = struct_SDL_SysWMmsg;
pub const struct_SDL_SysWMEvent = extern struct {
    type: Uint32 = 0,
    timestamp: Uint32 = 0,
    msg: ?*SDL_SysWMmsg = null,
};
pub const SDL_SysWMEvent = struct_SDL_SysWMEvent;
pub const union_SDL_Event = extern union {
    type: Uint32,
    common: SDL_CommonEvent,
    display: SDL_DisplayEvent,
    window: SDL_WindowEvent,
    key: SDL_KeyboardEvent,
    edit: SDL_TextEditingEvent,
    editExt: SDL_TextEditingExtEvent,
    text: SDL_TextInputEvent,
    motion: SDL_MouseMotionEvent,
    button: SDL_MouseButtonEvent,
    wheel: SDL_MouseWheelEvent,
    jaxis: SDL_JoyAxisEvent,
    jball: SDL_JoyBallEvent,
    jhat: SDL_JoyHatEvent,
    jbutton: SDL_JoyButtonEvent,
    jdevice: SDL_JoyDeviceEvent,
    jbattery: SDL_JoyBatteryEvent,
    caxis: SDL_ControllerAxisEvent,
    cbutton: SDL_ControllerButtonEvent,
    cdevice: SDL_ControllerDeviceEvent,
    ctouchpad: SDL_ControllerTouchpadEvent,
    csensor: SDL_ControllerSensorEvent,
    adevice: SDL_AudioDeviceEvent,
    sensor: SDL_SensorEvent,
    quit: SDL_QuitEvent,
    user: SDL_UserEvent,
    syswm: SDL_SysWMEvent,
    tfinger: SDL_TouchFingerEvent,
    mgesture: SDL_MultiGestureEvent,
    dgesture: SDL_DollarGestureEvent,
    drop: SDL_DropEvent,
    padding: [56]Uint8,
};
pub const SDL_Event = union_SDL_Event;
comptime {
    if (!(@sizeOf(SDL_Event) == @sizeOf(@TypeOf(@as([*c]SDL_Event, null).*.padding)))) @compileError("static assertion failed \"sizeof(SDL_Event) == sizeof(((SDL_Event *)NULL)->padding)\"");
}
pub extern fn SDL_PollEvent(event: [*c]SDL_Event) c_int;
pub extern fn SDL_WaitEventTimeout(event: [*c]SDL_Event, timeout: c_int) c_int;
pub const SDL_RENDERER_SOFTWARE: c_int = 1;
pub const struct_SDL_Renderer = opaque {
};
pub const SDL_Renderer = struct_SDL_Renderer;
pub const struct_SDL_Texture = opaque {
};
pub const SDL_Texture = struct_SDL_Texture;
pub extern fn SDL_CreateRenderer(window: ?*SDL_Window, index: c_int, flags: Uint32) ?*SDL_Renderer;
pub extern fn SDL_QueryTexture(texture: ?*SDL_Texture, format: [*c]Uint32, access: [*c]c_int, w: [*c]c_int, h: [*c]c_int) c_int;
pub extern fn SDL_SetRenderDrawColor(renderer: ?*SDL_Renderer, r: Uint8, g: Uint8, b: Uint8, a: Uint8) c_int;
pub extern fn SDL_RenderClear(renderer: ?*SDL_Renderer) c_int;
pub extern fn SDL_RenderPresent(renderer: ?*SDL_Renderer) void;
pub extern fn SDL_Init(flags: Uint32) c_int;
pub extern fn fcntl(c_int, c_int, ...) c_int;
pub const posix_spawnattr_t = extern struct {
    __flags: c_int = 0,
    __pgrp: pid_t = 0,
    __def: sigset_t = @import("std").mem.zeroes(sigset_t),
    __mask: sigset_t = @import("std").mem.zeroes(sigset_t),
    __prio: c_int = 0,
    __pol: c_int = 0,
    __fn: ?*anyopaque = null,
    __pad: [56]u8 = @import("std").mem.zeroes([56]u8),
};
pub const posix_spawn_file_actions_t = extern struct {
    __pad0: [2]c_int = @import("std").mem.zeroes([2]c_int),
    __actions: ?*anyopaque = null,
    __pad: [16]c_int = @import("std").mem.zeroes([16]c_int),
};
pub extern fn posix_spawnp(noalias [*c]pid_t, noalias [*c]const u8, [*c]const posix_spawn_file_actions_t, noalias [*c]const posix_spawnattr_t, noalias [*c]const [*c]u8, noalias [*c]const [*c]u8) c_int;
pub extern fn posix_spawn_file_actions_init([*c]posix_spawn_file_actions_t) c_int;
pub extern fn posix_spawn_file_actions_destroy([*c]posix_spawn_file_actions_t) c_int;
pub extern fn posix_spawn_file_actions_addclose([*c]posix_spawn_file_actions_t, c_int) c_int;
pub extern fn posix_spawn_file_actions_adddup2([*c]posix_spawn_file_actions_t, c_int, c_int) c_int;
pub extern fn waitpid(pid_t, [*c]c_int, c_int) pid_t;
pub extern fn pipe([*c]c_int) c_int;
pub extern fn close(c_int) c_int;
pub extern fn read(c_int, ?*anyopaque, usize) isize;
pub extern fn access([*c]const u8, c_int) c_int;
pub extern fn ImGui_ImplSDL2_InitForSDLRenderer(window: ?*SDL_Window, renderer: ?*SDL_Renderer) bool;
pub extern fn ImGui_ImplSDL2_ProcessEvent(event: [*c]const SDL_Event) bool;
pub extern fn ImGui_ImplSDL2_NewFrame() void;
pub extern fn ImGui_ImplSDLRenderer2_Init(renderer: ?*SDL_Renderer) bool;
pub extern fn ImGui_ImplSDLRenderer2_NewFrame() void;
pub extern fn ImGui_ImplSDLRenderer2_RenderDrawData(data: [*c]ImDrawData, renderer: ?*SDL_Renderer) void;
pub extern fn amy_gui_io(font: [*c]const u8, pixels: f32) void;
pub extern fn amy_gui_typing() bool;
pub extern fn amy_gui_icon(renderer: ?*SDL_Renderer, base: [*c]const u8) ?*SDL_Texture;
pub extern var environ: [*c][*c]u8;

pub const NULL = __helpers.cast(?*anyopaque, @as(c_int, 0));
pub const SDL_WINDOWPOS_UNDEFINED_MASK = __helpers.promoteIntLiteral(c_uint, 0x1FFF0000, .hex);
pub inline fn SDL_WINDOWPOS_UNDEFINED_DISPLAY(X: anytype) @TypeOf(SDL_WINDOWPOS_UNDEFINED_MASK | X) {
    _ = &X;
    return SDL_WINDOWPOS_UNDEFINED_MASK | X;
}
pub const SDL_WINDOWPOS_UNDEFINED = SDL_WINDOWPOS_UNDEFINED_DISPLAY(@as(c_int, 0));
pub const SDL_INIT_VIDEO = @as(c_uint, 0x00000020);
pub const O_NONBLOCK = @as(c_int, 0o4000);
pub const F_SETFL = @as(c_int, 4);
