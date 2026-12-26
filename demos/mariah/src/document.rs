//! One open file: its text in the editor, and what of it lies on the disk.

use crate::languages::{self, Language};
use gpui::{App, AppContext as _, Context, Entity, Window};
use gpui_component::RopeExt as _;
use gpui_component::input::{InputState, Rope, TabSize};
use std::io::{BufWriter, Write as _};
use std::path::{Path, PathBuf};
use std::time::SystemTime;

/// Larger files are read without colours: their grammar would hold the first picture up.
const COLOURED: usize = 4 << 20;

pub struct Document {
    pub path: Option<PathBuf>,
    pub name: String,
    pub input: Entity<InputState>,
    pub language: &'static Language,
    pub changed: bool,
    /// Someone else wrote the file while it is changed here.
    pub outside: bool,
    saved: Rope,
    stamp: Option<SystemTime>,
}

fn stamp(path: &Path) -> Option<SystemTime> {
    std::fs::metadata(path).and_then(|data| data.modified()).ok()
}

pub fn read(path: &Path) -> Result<String, String> {
    let bytes = std::fs::read(path).map_err(|error| error.to_string())?;
    if bytes.iter().take(8192).any(|byte| *byte == 0) {
        return Err("not a text".into());
    }
    String::from_utf8(bytes).map_err(|_| "not a text in UTF-8".into())
}

/// What one step to the right is in a text: a tab, or the least indentation of its first lines.
fn step(text: &str) -> TabSize {
    let mut tabs = 0;
    let mut least = 9;
    let mut indented = 0;
    for line in text.lines().take(2000) {
        let spaces = line.len() - line.trim_start_matches(' ').len();
        if line.starts_with('\t') {
            tabs += 1;
        } else if spaces >= 2 && spaces < line.len() {
            indented += 1;
            least = least.min(spaces);
        }
    }
    let hard_tabs = tabs > indented;
    TabSize { tab_size: if hard_tabs || least > 8 { 4 } else { least }, hard_tabs }
}

impl Document {
    pub fn new(path: Option<PathBuf>, text: String, wrap: bool, window: &mut Window, cx: &mut App) -> Self {
        let first = text.lines().next().unwrap_or_default();
        let mut language = path.as_deref().map_or(languages::named(languages::PLAIN), |path| languages::of(path, first));
        if text.len() > COLOURED {
            language = languages::named(languages::PLAIN);
        }
        let mut tabs = step(&text);
        if language.name == "make" {
            tabs = TabSize { tab_size: 8, hard_tabs: true };
        }
        let input = cx.new(|cx| {
            let mut input = InputState::new(window, cx).code_editor(language.name).tab_size(tabs).soft_wrap(wrap);
            input.set_value(text, window, cx);
            input
        });
        let saved = input.read(cx).text().clone();
        let name = path.as_deref().and_then(Path::file_name).map_or("untitled".into(), |name| name.to_string_lossy().into_owned());
        let stamp = path.as_deref().and_then(stamp);
        Self { path, name, input, language, changed: false, outside: false, saved, stamp }
    }

    /// The text is another now: is it the disk's?
    pub fn compare(&mut self, cx: &App) {
        let text = self.input.read(cx).text();
        self.changed = text.len() != self.saved.len() || *text != self.saved;
    }

    /// Whether the file is no longer what was read or written here.
    pub fn written_outside(&self) -> bool {
        self.path.as_deref().is_some_and(|path| stamp(path) != self.stamp)
    }

    pub fn save(&mut self, path: PathBuf, cx: &mut App) -> std::io::Result<()> {
        let text = self.input.read(cx).text().clone();
        if let Some(folder) = path.parent() {
            std::fs::create_dir_all(folder)?;
        }
        let mut file = BufWriter::new(std::fs::File::create(&path)?);
        for chunk in text.chunks() {
            file.write_all(chunk.as_bytes())?;
        }
        file.flush()?;
        if self.path.as_ref() != Some(&path) {
            self.name = path.file_name().unwrap_or_default().to_string_lossy().into_owned();
            self.speak(languages::of(&path, &text.slice_line(0).to_string()), cx);
        }
        (self.stamp, self.saved, self.changed, self.outside) = (stamp(&path), text, false, false);
        self.path = Some(path);
        Ok(())
    }

    pub fn rename(&mut self, path: PathBuf, cx: &mut App) -> std::io::Result<()> {
        if let Some(old) = self.path.as_ref().filter(|old| old.exists()) {
            std::fs::rename(old, &path)?;
        }
        self.name = path.file_name().unwrap_or_default().to_string_lossy().into_owned();
        let first = self.input.read(cx).text().slice_line(0).to_string();
        self.speak(languages::of(&path, &first), cx);
        self.stamp = stamp(&path);
        self.path = Some(path);
        Ok(())
    }

    pub fn speak(&mut self, language: &'static Language, cx: &mut App) {
        self.language = language;
        self.input.update(cx, |input, cx| input.set_highlighter(language.name, cx));
    }

    /// The disk's text in place of ours, the cursor where it was.
    pub fn reload(&mut self, window: &mut Window, cx: &mut App) {
        self.stamp = self.path.as_deref().and_then(stamp);
        self.outside = false;
        let Some(text) = self.path.as_deref().and_then(|path| read(path).ok()) else { return };
        self.input.update(cx, |input, cx: &mut Context<InputState>| {
            let at = input.cursor().min(text.len());
            input.edit(0..input.text().len(), &text, window, cx);
            input.select(at..at, cx);
        });
        self.saved = self.input.read(cx).text().clone();
        self.changed = false;
    }

    /// Keeps ours: the next save writes over the other's.
    pub fn keep(&mut self) {
        self.stamp = self.path.as_deref().and_then(stamp);
        self.outside = true;
    }
}

/// The lines the selection touches: the first's number and the last's.
fn lines(input: &InputState) -> (usize, usize) {
    let selection = input.selection();
    let first = input.text().offset_to_point(selection.start).row;
    let last = input.text().offset_to_point(selection.end);
    // A selection that ends before a line's first letter does not touch it.
    (first, if last.column == 0 && last.row > first { last.row - 1 } else { last.row })
}

pub fn comment(input: &mut InputState, mark: &str, window: &mut Window, cx: &mut Context<InputState>) {
    let (first, last) = lines(input);
    let range = input.text().line_start_offset(first)..input.text().line_end_offset(last);
    let old = input.text().slice(range.clone()).to_string();
    let full = |line: &&str| !line.trim().is_empty();
    let marked = old.lines().filter(full).all(|line| line.trim_start().starts_with(mark));
    let left = old.lines().filter(full).map(|line| line.len() - line.trim_start().len()).min().unwrap_or(0);
    let new: Vec<String> = old
        .split('\n')
        .map(|line| {
            if line.trim().is_empty() {
                line.into()
            } else if marked {
                let (space, rest) = line.split_at(line.find(mark).unwrap_or(0));
                let rest = &rest[mark.len()..];
                format!("{space}{}", rest.strip_prefix(' ').unwrap_or(rest))
            } else {
                format!("{}{mark} {}", &line[..left], &line[left..])
            }
        })
        .collect();
    let new = new.join("\n");
    let selection = input.selection();
    input.edit(range.clone(), &new, window, cx);
    if selection.is_empty() {
        let at = (selection.start + new.len()).saturating_sub(old.len()).clamp(range.start, range.start + new.len());
        input.select(at..at, cx);
    } else {
        input.select(range.start..range.start + new.len(), cx);
    }
}

pub fn duplicate(input: &mut InputState, window: &mut Window, cx: &mut Context<InputState>) {
    let (first, last) = lines(input);
    let (start, end) = (input.text().line_start_offset(first), input.text().line_end_offset(last));
    let copy = format!("\n{}", input.text().slice(start..end));
    let selection = input.selection();
    input.edit(end..end, &copy, window, cx);
    input.select(selection.start + copy.len()..selection.end + copy.len(), cx);
}

pub fn carry(input: &mut InputState, up: bool, window: &mut Window, cx: &mut Context<InputState>) {
    let (first, last) = lines(input);
    let count = input.text().lines_len();
    if (up && first == 0) || (!up && last + 1 >= count) {
        return;
    }
    let selection = input.selection();
    let text = input.text();
    let (from, to) = if up { (first - 1, last) } else { (first, last + 1) };
    let range = text.line_start_offset(from)..text.line_end_offset(to);
    let held = text.slice(text.line_start_offset(first)..text.line_end_offset(last)).to_string();
    let other = if up { from } else { to };
    let other = text.slice(text.line_start_offset(other)..text.line_end_offset(other)).to_string();
    let new = if up { format!("{held}\n{other}") } else { format!("{other}\n{held}") };
    input.edit(range, &new, window, cx);
    let by = other.len() + 1;
    let moved = |at: usize| if up { at - by } else { at + by };
    input.select(moved(selection.start)..moved(selection.end), cx);
}
