"""The terminal's keys through libghostty-vt's encoder (keys.mojo): text, Enter, arrows in both
cursor modes, Control, a shifted key, a release, and kitty's protocol once a program asks for it."""

from std.ffi import external_call
from std.testing import assert_equal

from ghostty import Terminal
from keys import Keys
from tina import CONTROL, KEY, PRESS, RELEASE, Record

comptime SHIFT: UInt32 = 1


def key(text: StringSlice, code: StringSlice, modifiers: UInt32 = 0, action: UInt32 = PRESS) -> Record:
    """A KEY record as a browser's: its key (the text or a name) and its code."""
    var record = Record.of(KEY, action)
    var at = 0
    for byte in text.as_bytes():
        record.data[at] = byte
        at += 1
    for byte in code.as_bytes():
        record.data[at] = byte
        at += 1
    record.key_length = UInt16(text.byte_length())
    record.code_length = UInt16(code.byte_length())
    record.modifiers = modifiers
    return record^


def sent(mut keys: Keys, terminal: Terminal, record: Record) -> String:
    return String(unsafe_from_utf8=keys.encode(record, terminal.handle))


def main() raises:
    var pipe = List[Int32](length=2, fill=0)
    assert_equal(external_call["pipe", Int32](pipe.unsafe_ptr()), 0)
    var terminal = Terminal(80, 24, pipe[1])
    var keys = Keys()
    assert_equal(sent(keys, terminal, key("a", "KeyA")), "a")
    assert_equal(sent(keys, terminal, key("Enter", "Enter")), "\r")
    assert_equal(sent(keys, terminal, key("ArrowUp", "ArrowUp")), "\x1b[A")
    assert_equal(sent(keys, terminal, key("c", "KeyC", CONTROL)), "\x03")
    assert_equal(sent(keys, terminal, key(":", "Semicolon", SHIFT)), ":")
    assert_equal(sent(keys, terminal, key("é", "KeyE")), "é")
    assert_equal(sent(keys, terminal, key("a", "KeyA", action=RELEASE)), "")
    terminal.write("\x1b[?1h".as_bytes())  # The cursor keys' application mode, as vim asks.
    assert_equal(sent(keys, terminal, key("ArrowUp", "ArrowUp")), "\x1bOA")
    terminal.write("\x1b[>1u".as_bytes())  # Kitty's protocol, its first level.
    assert_equal(sent(keys, terminal, key("Escape", "Escape")), "\x1b[27u")
    print("terminal keys: checks passed")
