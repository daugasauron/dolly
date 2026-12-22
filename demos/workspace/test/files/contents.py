"""What an Office file holds, and what a saved copy of it no longer does.

contents.py FILE          counts, a line each
contents.py BEFORE AFTER  what AFTER has less of: "comments 14 -> 0"; its words, where they differ
"""
import collections
import re
import sys
import xml.etree.ElementTree as ElementTree
import zipfile

# What a person would miss: a name, and the elements of the format's markup that are one each.
THINGS = {
    "word": {"paragraphs": "p", "tables": "tbl", "table cells": "tc", "links": "hyperlink", "insertions": "ins", "deletions": "del",
             "comments": "comment", "footnotes": "footnote", "form fields": "sdt ffData", "fields": "instrText fldSimple", "section breaks": "sectPr",
             "pictures": "blip imagedata", "text boxes": "txbxContent", "equations": "oMath", "list paragraphs": "numPr", "bookmarks": "bookmarkStart",
             "protection": "documentProtection"},
    "xl": {"sheets": "sheet", "merged ranges": "mergeCell", "links": "hyperlink",
           "conditional formats": "cfRule", "drop-downs and checks": "dataValidation", "tables": "table", "pivot tables": "pivotTableDefinition",
           "names": "definedName", "comments": "comment", "pictures": "blip", "shapes": "sp", "protected sheets": "sheetProtection",
           "filters": "autoFilter", "frozen panes": "pane", "slicers": "slicer", "sparklines": "sparkline"},
    "ppt": {"slides": "sldId", "shapes": "sp", "pictures": "blip", "tables": "tbl", "connectors": "cxnSp", "groups": "grpSp", "links": "hlinkClick",
            "transitions": "transition", "animations": "timing", "comments": "cm", "placeholders": "ph", "media": "videoFile audioFile"},
}
# Parts a package has or has not, by their path without its numbers.
PARTS = {"charts": r"/charts/chart\.xml", "SmartArt": r"/diagrams/data\.xml", "macros": r"vbaProject\.bin", "embedded files": r"/embeddings/",
         "speaker notes": r"/notesSlides/", "layouts": r"/slideLayouts/slideLayout\.xml", "headers": r"/header\.xml", "footers": r"/footer\.xml",
         "form controls": r"/ctrlProps/", "queries and connections": r"connections\.xml|externalLinks/externalLink", "threaded comments": r"/threadedComments/",
         "embedded fonts": r"/fonts/"}


def elements(root):
    """Each element once: not a drawing's second form for older programs, nor Word's lines above footnotes."""
    for element in root:
        if element.tag.endswith("}Fallback") or element.tag.endswith("}footnote") and (not len(element) or any(key.endswith("}type") for key in element.keys())):
            continue
        yield element
        yield from elements(element)


def contents(path):
    counts, words = collections.Counter(), []
    with zipfile.ZipFile(path) as package:
        names = [name for name in package.namelist() if not name.endswith("/")]
        family = next(name.split("/")[0] for name in names if name.split("/")[0] in THINGS)
        kinds = {tag: thing for thing, tags in THINGS[family].items() for tag in tags.split()}
        for name in names:
            plain = re.sub(r"\d+(?=\.)", "", name)
            for part, pattern in PARTS.items():
                counts[part] += re.search(pattern, plain) is not None
            # The look a document is made from, and a chart's own markup, are not its contents.
            if not name.startswith(f"{family}/") or not name.endswith(".xml") or re.search(r"/(theme|charts|slideLayouts|slideMasters|diagrams|glossary)/", name):
                continue
            for element in elements(ElementTree.fromstring(package.read(name))):
                tag = element.tag.rpartition("}")[2]
                if tag in kinds:
                    counts[kinds[tag]] += 1
                if family == "xl" and tag in ("row", "col") and element.get("hidden") in ("1", "true"):
                    counts["hidden rows and columns"] += 1
                # A cell of a sheet: what it computes, and what it shows until something computes it again.
                if tag == "c" and "/worksheets/" in name:
                    inside = {child.tag.rpartition("}")[2]: child for child in element}
                    counts["formulas"] += "f" in inside
                    shows = "is" in inside or "v" in inside and bool(inside["v"].text)
                    counts["results of formulas" if "f" in inside else "values"] += shows
                # A sheet's words are its shared strings, the ones of its cells; a slide's and a page's are in place.
                if tag == "t" and element.text and "/revisions/" not in name:
                    words += element.text.split()
    if family == "xl":
        words = sorted(set(words))
    return +counts, "".join(words) if family != "xl" else words


def lost(before, after):
    (had, said), (has, says) = contents(before), contents(after)
    for thing, count in had.items():
        if has[thing] < count:
            yield f"{thing} {count} -> {has[thing]}"
    if isinstance(said, list):
        gone = set(said) - set(says)
        if gone:
            yield f"words {len(said)} -> {len(said) - len(gone)}: {' '.join(sorted(gone)[:8])}"
    # A page's parts may be written in another order: letters are compared, not where they stand.
    elif collections.Counter(said) - collections.Counter(says):
        yield f"letters {len(said)} -> {len(said) - (collections.Counter(said) - collections.Counter(says)).total()}"


if len(sys.argv) == 2:
    counts, words = contents(sys.argv[1])
    print("\n".join(f"{thing} {count}" for thing, count in counts.items()), f"\nwords or letters {len(words)}")
else:
    print("\n".join(lost(*sys.argv[1:3])) or "nothing")
