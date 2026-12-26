//! What a file holds that this program will not write back, said before its first save over the
//! original. It is measured, not listed: the file is opened again, written to memory unchanged and
//! compared with itself. `demos/craft/craft_sources.py` puts this file into each app's engine; the
//! app's patch gives it `rewritten` (open, save, unpack) and calls `before_writing`.

use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

/// A package's files, by their paths.
pub type Parts = Vec<(String, Vec<u8>)>;

/// Set by an app with a window: a loss is a question there, else a line on stderr.
pub static ASKS: AtomicBool = AtomicBool::new(false);
/// The files whose original has nothing more to lose.
static SETTLED: Mutex<BTreeSet<PathBuf>> = Mutex::new(BTreeSet::new());

/// What a person would miss: the element of the format's markup that is one of it.
const THINGS: &[(&str, &str, &str)] = &[
    ("xl/", "sp", "drawn shapes"),
    ("xl/", "pic", "pictures"),
    ("xl/", "cfRule", "conditional formats"),
    ("xl/", "dataValidation", "drop-downs and input checks"),
    ("xl/", "hyperlink", "links"),
    ("xl/", "comment", "comments"),
    ("xl/", "slicer", "slicers"),
    ("xl/", "sparkline", "sparklines"),
    ("xl/", "mergeCell", "merged cells"),
    ("xl/charts/", "chartSpace", "charts"),
    ("word/", "comment", "comments"),
    ("word/", "footnote", "footnotes"),
    ("word/", "sdt", "form fields"),
    ("word/", "ffData", "form fields"),
    ("word/", "oMath", "equations"),
    ("word/", "tbl", "tables"),
    ("word/", "blip", "pictures"),
    ("word/", "txbxContent", "text boxes"),
    ("word/charts/", "chartSpace", "charts"),
    ("ppt/charts/", "chartSpace", "charts"),
    ("ppt/slides/", "sp", "shapes"),
    ("ppt/slides/", "pic", "pictures"),
    ("ppt/slides/", "tbl", "tables"),
    ("ppt/slides/", "timing", "slides' animations"),
    ("ppt/slides/", "transition", "slides' transitions"),
    ("ppt/slides/", "oleObj", "embedded objects"),
    ("ppt/comments/", "cm", "comments"),
    ("ppt/notesSlides/", "fld", "dates and page numbers on notes pages"),
];
/// Parts of a package, by the start of their path and a piece of it.
const PARTS: &[(&str, &str, &str)] = &[
    ("docMetadata/LabelInfo", "", "the sensitivity label"),
    ("xl/pivotTables/pivotTable", "", "pivot tables"),
    ("xl/ctrlProps/", "", "form controls"),
    ("xl/externalLinks/externalLink", "", "links to other workbooks"),
    ("xl/threadedComments/", "", "comment threads"),
    ("word/diagrams/data", "", "SmartArt drawings"),
    ("ppt/diagrams/data", "", "SmartArt drawings"),
    ("", "vbaProject.bin", "macros"),
];
const DESCRIPTIONS: &str = "descriptions of pictures and tables, for the blind";

/// The names and texts of an XML part's start tags, without a drawing's second form for older programs.
fn tags(xml: &str) -> impl Iterator<Item = (&str, &str)> {
    let mut rest = xml;
    std::iter::from_fn(move || loop {
        rest = &rest[rest.find('<')? + 1..];
        let end = match rest.as_bytes().first()? {
            b'!' if rest.starts_with("!--") => rest.find("-->")?,
            _ => rest.find('>')?,
        };
        let tag = &rest[..end];
        rest = &rest[end..];
        if tag.starts_with(['/', '?', '!']) {
            continue;
        }
        let name = tag.split(|c: char| c.is_whitespace() || c == '/').next().unwrap_or_default();
        let local = name.rsplit(':').next().unwrap_or_default();
        if local == "Fallback" && !tag.ends_with('/') {
            rest = &rest[rest.find(&format!("</{name}>"))?..];
            continue;
        }
        return Some((local, tag));
    })
}

fn contents(parts: &Parts) -> BTreeMap<&'static str, usize> {
    let mut counts = BTreeMap::new();
    let mut add = |thing| *counts.entry(thing).or_insert(0) += 1;
    for (path, bytes) in parts {
        for (start, piece, thing) in PARTS {
            if path.starts_with(start) && path.contains(piece) && !path.ends_with(".rels") {
                add(*thing);
            }
        }
        let things: Vec<_> = THINGS.iter().filter(|(start, ..)| path.starts_with(start)).collect();
        if things.is_empty() || !path.ends_with(".xml") {
            continue;
        }
        for (name, tag) in tags(&String::from_utf8_lossy(bytes)) {
            // Word's own lines above footnotes are footnotes of a type.
            if let Some((.., thing)) = things.iter().find(|(_, element, _)| *element == name)
                && !(name == "footnote" && tag.contains(":type="))
            {
                add(*thing);
            }
            if [" altText=\"", " altTextSummary=\"", " descr=\""].iter().any(|a| tag.split_once(a).is_some_and(|(_, value)| !value.starts_with('"'))) {
                add(DESCRIPTIONS);
            }
        }
    }
    counts
}

/// What `after` holds less of than `before`, in words.
fn lost(before: &Parts, after: &Parts) -> Vec<String> {
    let has = contents(after);
    contents(before)
        .into_iter()
        .filter_map(|(thing, had)| {
            let left = has.get(thing).copied().unwrap_or(0);
            (left < had).then(|| if thing.starts_with("the ") { thing.to_string() } else { format!("{} of {had} {thing}", had - left) })
        })
        .collect()
}

/// What saving `path` with this program loses; nothing for a file that is no Office package.
fn losses(path: &Path) -> Vec<String> {
    crate::rewritten(path).map(|(before, after)| lost(&before, &after)).unwrap_or_default()
}

/// The path to write a document to that was opened from `source`, or None to write nothing. Over its
/// original it asks; in a copy of the same kind it says on stderr what is missing.
pub fn before_writing(target: &str, source: Option<&str>) -> Option<String> {
    let (path, Some(source)) = (Path::new(target), source.map(Path::new)) else { return Some(target.to_string()) };
    if path == source {
        return before_save(path).map(|path| path.to_string_lossy().into_owned());
    }
    if path.extension() == source.extension() {
        tell(source);
    }
    Some(target.to_string())
}

fn tell(path: &Path) {
    let losses = losses(path);
    if !losses.is_empty() {
        eprintln!("Not kept from {}: {}", path.display(), losses.join("; "));
    }
}

/// The file itself, a new one beside it if the person wants a copy, or None.
fn before_save(path: &Path) -> Option<PathBuf> {
    if SETTLED.lock().is_ok_and(|settled| settled.contains(path)) {
        return Some(path.to_path_buf());
    }
    let losses = losses(path);
    if !losses.is_empty() && !ASKS.load(Ordering::Relaxed) {
        tell(path);
    } else if !losses.is_empty() {
        let name = path.file_name().unwrap_or_default().to_string_lossy();
        let answer = std::process::Command::new("zenity")
            .args(["--question", "--no-markup", "--title", "Not everything in this file can be kept"])
            .args(["--ok-label", "Save a copy", "--extra-button", "Save over it", "--cancel-label", "Do not save", "--text"])
            .arg(format!("Saving over {name} here would lose:\n\n- {}\n\nA copy leaves {name} as it is.", losses.join("\n- ")))
            .output()
            .ok()?;
        if answer.status.success() {
            return Some(copy_of(path));
        }
        if !answer.stdout.starts_with(b"Save over it") {
            return None;
        }
    }
    if let Ok(mut settled) = SETTLED.lock() {
        settled.insert(path.to_path_buf());
    }
    Some(path.to_path_buf())
}

/// `report.xlsx` as `report (copy).xlsx`, or `(copy 2)` where that exists.
fn copy_of(path: &Path) -> PathBuf {
    let (stem, extension) = (path.file_stem().unwrap_or_default().to_string_lossy(), path.extension().unwrap_or_default().to_string_lossy());
    (1..)
        .map(|n| path.with_file_name(format!("{stem} (copy{}).{extension}", if n == 1 { String::new() } else { format!(" {n}") })))
        .find(|copy| !copy.exists())
        .unwrap_or_else(|| path.to_path_buf())
}
