"""What an Office file holds, and what a saved copy of it no longer does.

contents.py FILE          counts, a line each
contents.py BEFORE AFTER  what AFTER has less of: "comments 14 -> 0"; its cells and words, where they differ
"""
import collections
import re
import sys
import xml.etree.ElementTree as ElementTree
import zipfile

# What a person would miss: a name, and the elements of the format's markup that are one each.
THINGS = {
    "word": {"paragraphs": "p", "tables": "tbl", "table cells": "tc", "links": "hyperlink", "insertions": "ins", "deletions": "del",
             "comments": "comment", "footnotes": "footnote", "form fields": "sdt ffData", "section breaks": "sectPr",
             "pictures": "blip imagedata", "text boxes": "txbxContent", "equations": "oMath", "list paragraphs": "numPr", "bookmarks": "bookmarkStart",
             "protection": "documentProtection"},
    "xl": {"sheets": "sheet", "merged ranges": "mergeCell", "links": "hyperlink", "conditional formats": "cfRule",
           "drop-downs and checks": "dataValidation", "comments": "comment", "pictures": "blip", "shapes": "sp",
           "filters": "autoFilter", "frozen panes": "pane", "slicers": "slicer", "sparklines": "sparkline"},
    "ppt": {"slides": "sldId", "shapes": "sp", "pictures": "blip", "tables": "tbl", "connectors": "cxnSp", "groups": "grpSp", "links": "hlinkClick",
            "transitions": "transition", "animations": "timing", "comments": "cm", "media": "videoFile audioFile", "embedded objects": "oleObj"},
}
# Parts a package has or has not, by their path without its numbers.
PARTS = {"SmartArt": r"/diagrams/data\.xml", "macros": r"vbaProject\.bin", "speaker notes": r"/notesSlides/notesSlide\.xml$",
         "layouts": r"/slideLayouts/slideLayout\.xml$", "headers": r"/header\.xml$", "footers": r"/footer\.xml$", "Excel tables": r"/tables/table\.xml",
         "pivot tables": r"/pivotTables/pivotTable\.xml$", "form controls": r"/ctrlProps/", "queries and connections": r"connections\.xml|externalLinks/externalLink\.xml$",
         "threaded comments": r"/threadedComments/", "embedded fonts": r"/fonts/", "sensitivity label": r"docMetadata/LabelInfo\.xml"}
# What the look of a document is made from, and a chart's own markup, are not its contents.
LOOKS = r"/(theme|charts|slideLayouts|slideMasters|notesMasters|diagrams|glossary|styles\.xml)"


def local(element):
    return element.tag.rpartition("}")[2]


def elements(element):
    """Each element once: not a drawing's second form for older programs, nor Word's lines above footnotes."""
    if local(element) == "Fallback" or local(element) == "footnote" and (not len(element) or any(key.endswith("}type") for key in element.keys())):
        return
    yield element
    for child in element:
        yield from elements(child)


def on(element, attribute):
    return element.get(attribute) in ("1", "true")


def text(element):
    return "".join(part.text or "" for part in element.iter() if local(part) == "t")


def cells(package):
    """What each cell shows, by its sheet's name and its place."""
    names = package.namelist()
    strings = [text(item) for item in ElementTree.fromstring(package.read("xl/sharedStrings.xml"))] if "xl/sharedStrings.xml" in names else []
    targets = {link.get("Id"): "xl/" + link.get("Target").removeprefix("/xl/") for link in ElementTree.fromstring(package.read("xl/_rels/workbook.xml.rels"))}
    shown = {}
    for sheet in ElementTree.fromstring(package.read("xl/workbook.xml")).iter():
        target = targets.get(next((value for key, value in sheet.items() if key.endswith("}id")), None)) if local(sheet) == "sheet" else None
        if target not in names:
            continue
        for cell in ElementTree.fromstring(package.read(target)).iter():
            if local(cell) != "c":
                continue
            inside = {local(child): child for child in cell}
            value = inside["v"].text if "v" in inside else text(inside["is"]) if "is" in inside else None
            if value and cell.get("t") == "s":
                value = strings[int(value)]
            elif value and cell.get("t", "n") == "n":
                value = f"{float(value):.12g}"
            if value or "f" in inside:
                shown[sheet.get("name"), cell.get("r")] = (value or "", "f" in inside)
    return shown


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
            # By its markup: GridCraft carries a chart through as charts/keptN.xml.
            counts["charts"] += "/charts/" in name and b"chartSpace" in package.read(name)
            if not name.startswith(f"{family}/") or not name.endswith(".xml") or re.search(LOOKS, name):
                continue
            for element in elements(ElementTree.fromstring(package.read(name))):
                tag = local(element)
                if tag in kinds:
                    counts[kinds[tag]] += 1
                counts["descriptions for the blind"] += bool(element.get("altText") or element.get("altTextSummary") or element.get("descr"))
                # A link of an old Word file is a field; saved, it is a link like the others.
                if tag == "instrText" and element.text or tag == "fldSimple":
                    counts["links" if "HYPERLINK" in (element.text or "") else "fields"] += 1
                if family == "xl":
                    counts["hidden rows and columns"] += tag in ("row", "col") and on(element, "hidden")
                    # Its options alone (without sheet="1") protect nothing.
                    counts["protected sheets"] += tag == "sheetProtection" and on(element, "sheet")
                    counts["protected workbook"] += tag == "workbookProtection" and on(element, "lockStructure")
                    # Excel's own note of a filter's range is no name of the author's.
                    counts["names"] += tag == "definedName" and element.get("name") != "_xlnm._FilterDatabase"
                if tag == "t" and element.text and "sharedStrings" not in name:
                    words += element.text.split()
        shown = cells(package) if family == "xl" else {}
        counts["formulas"] = sum(formula for value, formula in shown.values())
    return +counts, "".join(words), {place: value for place, (value, formula) in shown.items() if value}


def lost(before, after):
    (had, said, showed), (has, says, shows) = contents(before), contents(after)
    for thing, count in had.items():
        if has[thing] < count:
            yield f"{thing} {count} -> {has[thing]}"
    changed = [place for place, value in showed.items() if shows.get(place) != value]
    if changed:
        yield f"values of cells {len(showed)} -> {len(showed) - len(changed)}, first {'!'.join(changed[0])}"
    # The parts may be written in another order: letters are compared, not where they stand.
    gone = collections.Counter(said) - collections.Counter(says)
    if gone:
        yield f"letters {len(said)} -> {len(said) - gone.total()}"


if len(sys.argv) == 2:
    counts, words, shown = contents(sys.argv[1])
    print("\n".join(f"{thing} {count}" for thing, count in counts.items()), f"\nletters {len(words)}\nvalues of cells {len(shown)}")
else:
    print("\n".join(lost(*sys.argv[1:3])) or "nothing")
