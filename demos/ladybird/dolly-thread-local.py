#!/usr/bin/env python3
# Usage: dolly-thread-local.py SOURCE_DIR [--dry-run]
# On Dolly the browser's helpers are threads of one process (LibWebView/Process.cpp), and a Web
# Worker's helper is a second LibWeb and JavaScript VM on a thread of its own. What each of those
# programs keeps in static storage is its own as a process's would be: every static variable of
# LibJS, LibWeb, LibGC, LibRegex, LibWasm, LibUnicode, WebContent and WebWorker (namespace-scope and
# in functions, constants of plain types aside) becomes `static thread_local`; so a WebContent for
# each tab can run beside the others too. AK's strings, which the threads share, count their
# references atomically instead, and the few singletons of other libraries keep the first helper's
# (ladybird-dolly.patch).
import pathlib
import re
import sys

DIRECTORIES = ["Libraries/LibJS", "Libraries/LibWeb", "Libraries/LibGC", "Libraries/LibRegex", "Libraries/LibWasm",
               "Libraries/LibUnicode", "Services/WebContent", "Services/WebWorker"]

# A constant of a plain type, its value known when compiled or made once and never changed, stays shared.
SHARED = re.compile(r"^static\s+(constexpr|consteval|inline\s+constexpr)\b"
                    r"|^static\s+const\s+(bool|char|int|unsigned|long|short|float|double|size_t|ssize_t|[ui](8|16|32|64)|(Unicode|Code)Point|StringView|ReadonlyBytes|Utf16View)\b"
                    r"|^static\s+(bool|char|int|unsigned|long|short|float|double|size_t|[ui](8|16|32|64)|StringView)\s+const\b"
                    # LibGC's decommit worker, a thread that serves every heap under its lock and never ends.
                    r"|^static\s+AK::NeverDestroyed<DecommitWorker>")
# Already per thread, or a function, or a lambda.
NOT_STORAGE = re.compile(r"\bthread_local\b|\bconstexpr\b|=\s*\[|^static\s+(ALWAYS_INLINE|NEVER_INLINE|inline\s+[A-Za-z_]|void\b|consteval\b|_Thread_local)"
                         # A process's signal dispositions are the process's.
                         r"|^static\s+struct\s+sigaction\b")


def is_variable(text):
    if not text.startswith("static ") or NOT_STORAGE.search(text) or SHARED.search(text):
        return False
    head = text.split("=", 1)[0]
    # A function declares parameters before any initializer; storage made by NeverDestroyed or
    # Singleton is a variable whatever its parentheses.
    if "(" in head and not re.search(r"\b(NeverDestroyed|Singleton)<", head):
        return False
    return text.rstrip().endswith((";", "{", ",", "(", "[", "=")) or "=" in text


STRINGS = re.compile(r'"(\\.|[^"\\])*"|\'(\\.|[^\'\\])*\'|//.*$')


def transform(path, dry_run):
    lines = path.read_text().splitlines(keepends=True)
    changed = 0
    # The kinds of the braces open: a class's body holds static members, which stay as declared.
    scopes = []
    for index, line in enumerate(lines):
        indent = line[: len(line) - len(line.lstrip())]
        text = line.strip()
        in_class = bool(scopes) and scopes[-1] == "class"
        code = STRINGS.sub("", text)
        for position, character in enumerate(code):
            if character == "{":
                before = code[:position]
                scopes.append("class" if re.search(r"\b(struct|class|union)\b[^;(){}=]*$", before) and "enum" not in before else "block")
            elif character == "}" and scopes:
                scopes.pop()
        if in_class or not is_variable(text):
            continue
        lines[index] = indent + "static thread_local " + text[len("static "):] + ("\n" if line.endswith("\n") else "")
        changed += 1
    if changed and not dry_run:
        path.write_text("".join(lines))
    return changed


def main():
    root = pathlib.Path(sys.argv[1])
    dry_run = "--dry-run" in sys.argv
    total = 0
    for entry in DIRECTORIES:
        target = root / entry
        paths = [target] if target.is_file() else sorted(target.rglob("*.cpp"))
        for path in paths:
            if "/Tests/" in str(path):
                continue
            count = transform(path, dry_run)
            total += count
            if count and dry_run:
                print(f"{count:3} {path.relative_to(root)}")
    # What LibWeb's generators write is made when it is built: their tables, filled as they are asked for
    # (a property's initial value, whose references are not counted atomically), are per thread too.
    for path in sorted((root / "Meta/Generators").glob("generate_libweb_*.py")):
        text, count = re.subn(r"^    static (?=NeverDestroyed<)", "    static thread_local ", path.read_text(), flags=re.M)
        total += count
        if count and dry_run:
            print(f"{count:3} {path.relative_to(root)}")
        elif count:
            path.write_text(text)
    print(f"{total} static variables made per thread")


main()
