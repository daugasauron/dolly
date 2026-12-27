"""The first that enya finds for each word of a table, WORD|PACKAGE a line, natively.  Usage: words ROOT TABLE (words.mjs writes ROOT)"""

from std.sys import argv

from finder import Finder, lines_of


def main() raises:
    var finder = Finder(String(argv()[1]))
    var wrong = 0
    for line in lines_of(String(argv()[2])):
        var said = line.split("|")
        finder.query = String(said[0])
        finder.find()
        var first = finder.entries[finder.found[0].entry].package if finder.found else String("nothing")
        if first != said[1]:
            wrong += 1
            print(line, "finds", first)
    if wrong:
        raise Error(String(wrong, " words find another"))
    print("every word finds its program")
