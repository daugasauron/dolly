"""Which program a command is, whatever way it was asked for: one that is open is shown, not started again (`Hall.wants`)."""

from std.pathlib import Path

comptime SAME = "/etc/shakira/same"  # PACKAGE COMMAND: the house's own command for one of amy's programs.
comptime OPEN = "/etc/shakira/open "
comptime EDIT = "/etc/shakira/edit "
comptime BRING = "/etc/shakira/bring "
# Ends of names for which /etc/shakira/open starts another program than the viewer.
comptime OTHERS: List[String] = [
    "mp4", "webm", "mkv", "mov", "mp3", "ogg", "opus", "wav", "m4a", "flac", "html", "htm", "svg", "gif", "webp", "xlsx", "docx", "pptx",
]


def bare(word: String) -> String:
    """The path as it is without the shell's quotes."""
    if word.byte_length() < 2 or not word.startswith("'") or not word.endswith("'"):
        return word
    return String(word.removeprefix("'").removesuffix("'")).replace("'\\''", "'")


def quoted(path: String) -> String:
    return "'" + path.replace("'", "'\\''") + "'"


def thing(command: String) -> String:
    """The program, and the file it is asked for: `file PATH` in the viewer, `edit PATH`, else the command itself. Empty: each one asked for
    is a new one."""
    if command == "box" or command.startswith("box "):
        return String()
    if command.startswith(EDIT):
        return "edit " + bare(String(command.removeprefix(EDIT)))
    if command.startswith("view "):
        return "file " + bare(String(command.removeprefix("view ")))
    if command.startswith("adele "):
        return "adele " + bare(String(command.removeprefix("adele ")))
    if command.startswith(OPEN):
        var path = bare(String(command.removeprefix(OPEN)))
        for end in materialize[OTHERS]():
            if path.endswith("." + end):
                return command
        return "file " + path
    return command


def shows(asked: String, open_: String) -> Bool:
    """Whether the window of the command OPEN_ is what the command ASKED wants. A file asked for is also the one that is being edited."""
    var wanted = thing(asked)
    var there = thing(open_)
    if not wanted or not there:
        return False
    return wanted == there or (wanted.startswith("file ") and there == "edit " + wanted.removeprefix("file "))


def viewed(asked: String, open_: String) -> Bool:
    """Whether ASKED edits the file that the viewer OPEN_ shows: the editor takes its place."""
    var wanted = thing(asked)
    return wanted.startswith("edit ") and thing(open_) == "file " + wanted.removeprefix("edit ")


def own_command(package: String) -> String:
    """The house's command for the program that amy calls PACKAGE; empty: it has none."""
    try:
        for line in Path(SAME).read_text().splitlines():
            var said = line.split(" ", 1)
            if len(said) == 2 and said[0] == package:
                return String(said[1])
    except:
        pass
    return String()
