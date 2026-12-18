"""The window's keys as the shell's input, through libghostty-vt's key encoder: it writes what the
program's modes ask for (legacy sequences, kitty's protocol), as the kernel's terminal does
(programs/ghostty/display.c)."""

from std.ffi import external_call

from tina import Record

comptime _SHIFT: UInt16 = 1
comptime _COMPOSING: UInt32 = 1  # In a KEY's flags.


def _codes() -> List[StaticString]:
    """The W3C codes in GhosttyKey's order (ghostty/vt/key/event.h): a key's value is its place."""
    return [
        "", "Backquote", "Backslash", "BracketLeft", "BracketRight", "Comma", "Digit0", "Digit1",
        "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7", "Digit8", "Digit9", "Equal",
        "IntlBackslash", "IntlRo", "IntlYen", "KeyA", "KeyB", "KeyC", "KeyD", "KeyE", "KeyF",
        "KeyG", "KeyH", "KeyI", "KeyJ", "KeyK", "KeyL", "KeyM", "KeyN", "KeyO", "KeyP", "KeyQ",
        "KeyR", "KeyS", "KeyT", "KeyU", "KeyV", "KeyW", "KeyX", "KeyY", "KeyZ", "Minus", "Period",
        "Quote", "Semicolon", "Slash", "AltLeft", "AltRight", "Backspace", "CapsLock",
        "ContextMenu", "ControlLeft", "ControlRight", "Enter", "MetaLeft", "MetaRight", "ShiftLeft",
        "ShiftRight", "Space", "Tab", "Convert", "KanaMode", "NonConvert", "Delete", "End", "Help",
        "Home", "Insert", "PageDown", "PageUp", "ArrowDown", "ArrowLeft", "ArrowRight", "ArrowUp",
        "NumLock", "Numpad0", "Numpad1", "Numpad2", "Numpad3", "Numpad4", "Numpad5", "Numpad6",
        "Numpad7", "Numpad8", "Numpad9", "NumpadAdd", "NumpadBackspace", "NumpadClear",
        "NumpadClearEntry", "NumpadComma", "NumpadDecimal", "NumpadDivide", "NumpadEnter",
        "NumpadEqual", "NumpadMemoryAdd", "NumpadMemoryClear", "NumpadMemoryRecall",
        "NumpadMemoryStore", "NumpadMemorySubtract", "NumpadMultiply", "NumpadParenLeft",
        "NumpadParenRight", "NumpadSubtract", "NumpadSeparator", "NumpadUp", "NumpadDown",
        "NumpadRight", "NumpadLeft", "NumpadBegin", "NumpadHome", "NumpadEnd", "NumpadInsert",
        "NumpadDelete", "NumpadPageUp", "NumpadPageDown", "Escape", "F1", "F2", "F3", "F4", "F5",
        "F6", "F7", "F8", "F9", "F10", "F11", "F12", "F13", "F14", "F15", "F16", "F17", "F18",
        "F19", "F20", "F21", "F22", "F23", "F24", "F25", "Fn", "FnLock", "PrintScreen",
        "ScrollLock", "Pause",
    ]


def _printable(key: StringSlice) -> Bool:
    """Whether a browser's key is the text it types rather than a name (Enter, F1, ArrowUp)."""
    var bytes = key.as_bytes()
    if len(bytes) == 0 or bytes[0] < 0x20 or bytes[0] == 0x7F:
        return False
    if len(bytes) == 1:
        return True
    for byte in bytes:
        var c = Int(byte)
        if not (c >= ord("A") and c <= ord("Z") or c >= ord("a") and c <= ord("z") or c >= ord("0") and c <= ord("9")):
            return True
    return False


def _unshifted(code: StringSlice) -> UInt32:
    """The key's codepoint without Shift, on a US layout, as kitty's protocol reports it; 0 for none."""
    var bytes = code.as_bytes()
    if len(bytes) == 4 and code.startswith("Key"):
        return UInt32(bytes[3]) + 32
    if len(bytes) == 6 and code.startswith("Digit"):
        return UInt32(bytes[5])
    var named: List[StaticString] = ["Backquote", "Backslash", "BracketLeft", "BracketRight", "Comma", "Equal", "Minus", "Period", "Quote", "Semicolon", "Slash", "Space"]
    var values = "`\\[],=-.';/ ".as_bytes()
    for at in range(len(named)):
        if code == named[at]:
            return UInt32(values[at])
    return 0


struct Keys(Movable):
    """libghostty-vt's key encoder and the event it encodes."""

    var encoder: Int  # GhosttyKeyEncoder.
    var event: Int  # GhosttyKeyEvent.
    var codes: List[StaticString]
    var bytes: List[UInt8]  # The last key's.

    def __init__(out self) raises:
        var handles = List[Int](length=2, fill=0)
        if (
            external_call["ghostty_key_encoder_new", Int32](0, handles.unsafe_ptr()) != 0
            or external_call["ghostty_key_event_new", Int32](0, handles.unsafe_ptr().unsafe_offset(1)) != 0
        ):
            raise Error("terminal: libghostty-vt's key encoder")
        self.encoder = handles[0]
        self.event = handles[1]
        self.codes = _codes()
        self.bytes = List[UInt8](length=128, fill=0)

    def __deinit__(deinit self):
        external_call["ghostty_key_event_free", NoneType](self.event)
        external_call["ghostty_key_encoder_free", NoneType](self.encoder)

    def encode(mut self, record: Record, terminal: Int) -> Span[UInt8, origin_of(self.bytes)]:
        """A KEY record as the bytes the terminal's program reads now: none for most releases."""
        var code = record.code()
        var key = 0
        for at in range(1, len(self.codes)):
            if self.codes[at] == code:
                key = at
                break
        var mods = UInt16(record.modifiers & 0x3F)  # Shift, Control, Alt, Meta, Caps and Num Lock: the same bits.
        var text = record.key()
        var printable = _printable(text)
        _ = external_call["ghostty_key_event_set_action", Int32](self.event, Int32(record.action))
        _ = external_call["ghostty_key_event_set_key", Int32](self.event, Int32(key))
        _ = external_call["ghostty_key_event_set_mods", Int32](self.event, mods)
        # A browser's key is the text Shift already made (`:`), so Shift is spent on it.
        _ = external_call["ghostty_key_event_set_consumed_mods", Int32](self.event, mods & _SHIFT if printable else UInt16(0))
        _ = external_call["ghostty_key_event_set_composing", Int32](self.event, record.flags & _COMPOSING != 0)
        external_call["terminal_key_text", NoneType](self.event, text.unsafe_ptr(), text.byte_length() if printable else 0)
        _ = external_call["ghostty_key_event_set_unshifted_codepoint", Int32](self.event, _unshifted(code))
        _ = external_call["ghostty_key_encoder_set_from_terminal", Int32](self.encoder, terminal)
        var written = 0
        if external_call["ghostty_key_encoder_encode", Int32](
            self.encoder, self.event, self.bytes.unsafe_ptr(), len(self.bytes), Pointer(to=written)
        ) != 0:
            written = 0
        return Span(self.bytes)[:written]
