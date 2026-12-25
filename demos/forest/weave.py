"""weave.py REPOSITORY REVISION OUT WITHOUT: every line a repository's main line ever had, as sheet shows them: OUT/text, rows and signs as sheet-pack
writes them, OUT/files (rows and name), OUT/lives (two words a row: the commit that wrote it and the one that took it away, 0xFFFFFFFF none) and OUT/commits (TIME WHO
SUBJECT). A file's lines stand in one order in which each version is found: a line goes where it was written, one taken away keeps its place. What the expression in the file WITHOUT
finds is left out whole: files of such a name, lines, and what a commit said."""
import array
import os
import re
import subprocess
import sys

if len(sys.argv) != 5:
    sys.exit("weave.py REPOSITORY REVISION OUT WITHOUT: the file WITHOUT holds an expression for what was taken out of the project on purpose; it is not in the repository")
repository, revision, out = sys.argv[1:4]
without = re.compile(open(sys.argv[4]).read().strip(), re.I)
os.environ["GIT_NO_LAZY_FETCH"] = "1"
WIDE, HEADER, HUE, NEVER = 100, 1 << 31, 28, 0xFFFFFFFF
left_out = re.compile(r"\.(mp4|webm|jpe?g|png|webp|gz|woff2?|ttf|ico|wasm|acts|csv|tsv|svg|ipynb|lock)$|(^|/)(package-lock|pnpm-lock)|(^|/)generated/")
names = subprocess.run(["git", "-C", repository, "log", "--format=%an", revision], capture_output=True, check=True, text=True).stdout.splitlines()
private = re.compile("|".join(["home.?planner|apartment|family", re.escape("/".join(repository.split("/")[:3])), *(rf"\b{re.escape(name)}\b" for name in sorted(set(names)) if not name.startswith("Claude"))]), re.I)  # Nobody's name either.
# What has a credential's shape, as scripts/secrets.mjs knows them: a made-up one in a test too.
credential = re.compile(r"sk-ant-[\w-]{20}|sk-or-v1-[0-9a-f]{32}|sk-proj-[\w-]{20}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_\w{40}|AKIA[A-Z2-7]{16}|xox[baprs]-[A-Za-z0-9-]{20}|PRIVATE KEY-----")
log = subprocess.Popen(["git", "-c", "gc.auto=0", "-C", repository, "log", "--first-parent", "-m", "-p", "-U0", "--reverse", "--no-renames", "--no-ext-diff",
    "--no-textconv", "--no-color", "--format=%x01%ct%x02%s%x02%(trailers:key=Co-Authored-By,valueonly,separator=%x20)", revision], stdout=subprocess.PIPE)


class Line:
    __slots__ = ("text", "born", "gone", "next")

    def __init__(self, text, born):
        self.text, self.born, self.gone, self.next = text, born, NEVER, None


class File:
    def __init__(self):
        self.first = Line("", -1)  # Before all.
        self.stands = [self.first]


files, commits, clock_before = {}, [], 0
file = None
hunk = None  # Where its new lines go, after which line, and they.
to_come = 0  # Of the hunk's lines.


def finish():
    global hunk
    if hunk:
        at, after, lines = hunk
        for one in lines:
            one.next, after.next = after.next, one
            after = one
        file.stands[at:at] = lines
        hunk = None


for raw in log.stdout:
    if to_come and raw[:1] in b"+-":
        to_come -= 1
        if raw[:1] == b"+":
            hunk[2].append(Line(raw[1:].rstrip(b"\r\n").decode("utf-8", "replace"), len(commits) - 1))
    elif raw[:1] == b"\x01":
        finish()
        clock, subject, author = raw[1:].decode("utf-8", "replace").rstrip("\n").split("\x02")
        model = re.search(r"Claude (\w+ [\d.]+)|(Codex|GPT[-\w.]*|Kimi[-\w. ]*|Gemini[-\w. ]*)", author)
        clock_before = max(clock_before, int(clock))
        commits.append((clock_before, (model[1] or model[2]).strip().replace(" ", "-") if model else "by-hand", "(not shown)" if private.search(subject) or credential.search(subject) else "A change" if without.search(subject) else subject))
        file = None
    elif raw.startswith(b"diff --git "):
        finish()
        name = raw.decode("utf-8", "replace").rstrip("\n").split(" b/", 1)[-1]
        file = None if '"' in name or private.search(name) or without.search(name) or left_out.search(name) else files.setdefault(name, File())
    elif file and raw.startswith(b"@@ -"):
        finish()
        a, b, c, d = (int(n) if n is not None else 1 for n in re.match(rb"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", raw).groups())
        at = c if d else c + 1  # Hunks come from above down: STANDS is the new version up to here.
        after = file.stands[at - 1]
        gone = file.stands[at:at + b]
        assert len(gone) == b, (name, raw)
        for one in gone:
            one.gone, after = len(commits) - 1, one
        del file.stands[at:at + b]
        hunk, to_come = (at, after, []), b + d
finish()
if log.wait():
    sys.exit("git log failed")

os.makedirs(out, exist_ok=True)
rows, lives, text = array.array("I"), array.array("I"), open(out + "/text", "wb")
words = letters = 0


def row(line, marks, born, gone):
    global words, letters
    rows.append(words | marks)
    lives.extend((born, gone))
    text.write(line + bytes(4 - len(line) % 4))
    words += len(line) // 4 + 1
    letters += len(line)


def lines_of(name):
    lines, one = [], files[name].first.next
    while one:
        lines.append(one)
        one = one.next
    return [one for one in lines if not without.search(one.text)]


names = sorted(name for name in files if 0 < len(lines_of(name)) <= 20_000)  # What is longer is data, written by nobody.
begins, printable = [], bytes(c if 32 <= c < 127 else 32 if c < 32 else 126 for c in range(256))
for name in names:
    begins.append(len(rows))
    lines = lines_of(name)
    born, gone = min(one.born for one in lines), max(one.gone for one in lines)
    row(b"", 0, born, gone)
    row(name.encode("ascii", "replace")[:WIDE], HEADER, born, gone)
    hashes = name.endswith((".py", ".sh", ".toml", ".yml", ".yaml", ".txt")) or "Dollyfile" in name
    for one in lines:
        line = ("" if private.search(one.text) or credential.search(one.text) else one.text).expandtabs(4)
        comment = line.lstrip().startswith("#" if hashes else ("//", "/*", ";;", "* "))
        line = line.encode("utf-8", "replace").translate(printable)[:WIDE * 6]
        if comment:
            line = bytes(c | 128 for c in line)
        for at in range(0, max(len(line), 1), WIDE):
            row(line[at:at + WIDE], 0, one.born, one.gone)
begins.append(len(rows))
signs = []


def sign(start, end, at):
    while start < end:
        slash = names[start].find("/", at)
        stop = start + 1
        if slash >= 0:
            while stop < end and names[stop].startswith(names[start][:slash + 1]):
                stop += 1
            first, last = begins[start], begins[stop]
            told = len(signs)
            if last - first > len(rows) / 9 and stop - start > 1:
                sign(start, stop, slash + 1)
            if told == len(signs) and last - first > len(rows) / 70:
                for i in range(first, last):
                    rows[i] |= (1 + len(signs) % 7) << HUE
                signs.append(f"{names[start][:slash]} {first} {last}\n")
        start = stop


sign(0, len(names), 0)
rows.append(words)
for name, numbers in (("rows", rows), ("lives", lives)):
    with open(f"{out}/{name}", "wb") as into:
        numbers.tofile(into)
with open(out + "/signs", "w") as into:
    into.write(f"{len(names)} files, {letters} characters\n" + "".join(signs))
with open(out + "/files", "w") as into:  # How many rows each has, and its name.
    into.writelines(f"{end - at - 2} {name.encode('ascii', 'replace')[:WIDE].decode()}\n" for name, at, end in zip(names, begins, begins[1:]))
with open(out + "/commits", "w") as into:
    into.writelines(f"{clock} {who} {subject}\n" for clock, who, subject in commits)
text.close()
print(len(commits), "commits,", len(names), "files,", len(rows) - 1, "rows ever,", sum(lives[i] == NEVER for i in range(1, len(lives), 2)), "of them standing,", words * 4 // 1_000_000, "MB,", len(signs), "signs")
