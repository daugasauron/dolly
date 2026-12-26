"""The first that the house's finder finds for each word of the table that cher's is held to, natively, and that Enter does the line
shown after amy's list has changed.  Usage: words ROOT TABLE (demos/enya/test/words.mjs writes ROOT)"""

from std.sys import argv
from std.testing import assert_equal

from finder import LISTED, Finder, lines_of
from hall import Hall


def main() raises:
    var hall = Hall(1280, 800)
    var root = String(argv()[1])
    var finder = Finder(root)
    finder.begin(hall, [])
    # The image's own programs, asked for by what they are.
    var own = {"ladybird": "web", "adele": "files"}
    var wrong = 0
    for line in lines_of(String(argv()[2])):
        var said = line.split("|")
        finder.typed = String(said[0])
        finder.find()
        var first = finder.entries[finder.found[0]].name if finder.found else String("nothing")
        if finder.package(0) != said[1] and own.get(String(said[1]), String("-")) != first:
            wrong += 1
            print(line, "finds", first)
    for pair in [("city", "city"), ("snow globe", "globe"), ("snow-globe", "globe"), ("film", "film")]:  # The house's alone.
        finder.typed = String(pair[0])
        finder.find()
        assert_equal(finder.entries[finder.found[0]].name, String(pair[1]))
    if wrong:
        raise Error(String(wrong, " words find another"))

    finder.typed = String("craft")
    finder.find()
    finder.move(1)
    var shown = finder.said()
    var list = String(root, LISTED)
    var before = lines_of(list)
    with open(list, "w") as f:
        f.write("aaa-craft - craft\n")
        for line in before:
            f.write(line.replace("wordcraft - ", "wordcraft installed "), "\n")
    finder.refresh(hall)
    assert_equal(finder.said(), shown)
    print("every word finds its program, and Enter does the line shown")
