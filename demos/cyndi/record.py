"""Runs FILE's cells once and keeps what the kernel said, for cyndi to show before anything ran.

python3 record.py FILE NAME WIDTH DENSITY writes .FILE.run/NAME beside FILE: the kernel's frames
(kernel.py's head) after a frame "ran CELL SIZE" with each cell's source, a page of rows for each
table, and the figures' pixels as files. WIDTH is the results' width, DENSITY in thousandths.
"""
import os, re, subprocess, sys

path, name, width, density = os.path.abspath(sys.argv[1]), *sys.argv[2:5]
folder = os.path.join(os.path.dirname(path), f".{os.path.basename(path)}.run")
os.makedirs(folder, exist_ok=True)
PAGE_ROWS = 12  # cyndi.zig's page_rows
kernel = subprocess.Popen([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "kernel.py"), path],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE)
kept = open(os.path.join(folder, name), "wb")


def ask(kind, number, payload, *arguments):
    kernel.stdin.write(" ".join(map(str, (kind, number, len(payload), *arguments))).encode() + b"\n" + payload)
    kernel.stdin.flush()


def answer():
    kind, number, size, *arguments = kernel.stdout.readline().decode().split()
    return kind, number, arguments, kernel.stdout.read(int(size))


def keep(kind, number, arguments, payload):
    kept.write(" ".join(map(str, (kind, number, len(payload), *arguments))).encode() + b"\n" + payload)


with open(path, encoding="utf-8") as file:
    text = file.read()
starts = [0, *(match.start() for match in re.finditer(r"(?m)^# %%", text) if match.start())]
cell = figures = 0
for start, end in zip(starts, [*starts[1:], len(text)]):
    source = text[start:end]
    if all(not line.strip() or line.strip().startswith("#") for line in source.splitlines()):
        continue
    cell += 1
    keep("ran", cell, (), source.encode())
    ask("run", cell, source.encode(), text.count("\n", 0, start) + 1, width, density)
    tables = []
    while True:
        kind, number, arguments, payload = answer()
        if kind in ("missing", "loading"):
            continue  # This Python's own state, not the run's.
        if kind == "error":
            sys.exit(payload.decode())
        if kind == "figure":
            figures += 1
            figure = os.path.join(folder, f"{name}-{figures}.rgba")
            with open(payload.decode(), "rb") as pixels, open(figure, "wb") as copy:
                copy.write(pixels.read())
            os.unlink(payload.decode())
            payload = figure.encode()
        if kind == "table":
            tables.append(arguments[0])
        if kind == "done":
            arguments[1] = 0  # The same bytes on every build.
        keep(kind, number, arguments, payload)
        if kind == "done":
            break
    for table in tables:
        ask("rows", table, b"", 0, PAGE_ROWS, 0)
        keep(*answer())
kernel.stdin.close()
kernel.wait()
