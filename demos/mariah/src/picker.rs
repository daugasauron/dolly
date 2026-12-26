//! The one line with a list below it: opening and saving by path, going to a file or line, searching the files'
//! texts, choosing a language, and every command.

use crate::commands::{self, Command};
use crate::files;
use crate::languages::LANGUAGES;
use gpui::{Entity, Subscription, UniformListScrollHandle};
use gpui_component::input::InputState;
use std::path::{Path, PathBuf};

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Open,
    SaveAs,
    Rename,
    File,
    Line,
    Text,
    Language,
    Commands,
}

#[derive(Clone)]
pub enum Act {
    /// The line becomes this folder's path.
    Enter(PathBuf),
    Open(PathBuf, usize),
    Save(PathBuf),
    Rename(PathBuf),
    Line(usize),
    Speak(&'static str),
    Do(Command),
}

#[derive(Clone)]
pub struct Choice {
    pub label: String,
    pub detail: String,
    pub act: Act,
}

pub struct Picker {
    pub kind: Kind,
    pub input: Entity<InputState>,
    pub choices: Vec<Choice>,
    pub at: usize,
    pub scroll: UniformListScrollHandle,
    /// Where relative paths begin.
    pub root: PathBuf,
    pub all: Vec<PathBuf>,
    pub busy: bool,
    pub _typed: Subscription,
}

impl Kind {
    pub fn title(self) -> &'static str {
        match self {
            Self::Open => "Open",
            Self::SaveAs => "Save as",
            Self::Rename => "Rename to",
            Self::File => "Go to file",
            Self::Line => "Go to line",
            Self::Text => "Search in files",
            Self::Language => "Language",
            Self::Commands => "Commands",
        }
    }

    pub fn placeholder(self) -> &'static str {
        match self {
            Self::Open | Self::SaveAs | Self::Rename => "a path",
            Self::File => "a part of its name",
            Self::Line => "a number",
            Self::Text => "words, as they stand in the files",
            Self::Language | Self::Commands => "a name",
        }
    }
}

pub fn short(path: &Path, root: &Path) -> String {
    path.strip_prefix(root).unwrap_or(path).to_string_lossy().into_owned()
}

/// A typed path: from the root, or the whole one.
pub fn full(root: &Path, typed: &str) -> PathBuf {
    match typed.strip_prefix("~/") {
        Some(rest) => PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(rest),
        None => root.join(typed),
    }
}

/// The folder a typed path stands in and what is typed after it.
fn halves(typed: &str) -> (&str, &str) {
    typed.rfind('/').map_or(("", typed), |at| typed.split_at(at + 1))
}

impl Picker {
    pub fn choose(&mut self, typed: &str) {
        let wanted = typed.trim();
        self.at = 0;
        self.choices = match self.kind {
            Kind::Open | Kind::SaveAs | Kind::Rename => {
                let paths = self.paths(typed);
                // The folder above is there for whoever wants it, not for Enter.
                self.at = usize::from(paths.len() > 1 && paths[0].label == "..");
                paths
            }
            Kind::File => {
                let mut fits: Vec<(usize, String, &PathBuf)> = self
                    .all
                    .iter()
                    .filter_map(|path| {
                        let shown = short(path, &self.root);
                        // The name counts before the folders it lies in.
                        let name = shown.rsplit('/').next().unwrap_or_default();
                        let fit = files::fit(name, wanted).or_else(|| files::fit(&shown, wanted).map(|fit| fit + 2000))?;
                        Some((fit, shown, path))
                    })
                    .collect();
                fits.sort();
                fits.into_iter()
                    .take(500)
                    .map(|(_, shown, path)| {
                        let (folder, name) = halves(&shown);
                        Choice { label: name.into(), detail: folder.into(), act: Act::Open(path.clone(), 0) }
                    })
                    .collect()
            }
            Kind::Line => wanted
                .parse::<usize>()
                .ok()
                .map(|line| Choice { label: format!("Line {line}"), detail: String::new(), act: Act::Line(line.max(1)) })
                .into_iter()
                .collect(),
            Kind::Text => std::mem::take(&mut self.choices),
            Kind::Language => LANGUAGES
                .iter()
                .filter(|language| files::fit(language.title, wanted).is_some())
                .map(|language| Choice { label: language.title.into(), detail: String::new(), act: Act::Speak(language.name) })
                .collect(),
            Kind::Commands => commands::TABLE
                .iter()
                .filter(|entry| !matches!(entry.command, Command::Commands) && files::fit(entry.title, wanted).is_some())
                .map(|entry| Choice {
                    label: entry.title.into(),
                    detail: entry.keys.first().map(|keys| commands::shown(keys)).unwrap_or_default(),
                    act: Act::Do(entry.command),
                })
                .collect(),
        };
    }

    fn paths(&self, typed: &str) -> Vec<Choice> {
        let (folder, name) = halves(typed);
        let at = full(&self.root, folder);
        let mut choices = Vec::new();
        if self.kind == Kind::SaveAs && !name.is_empty() {
            let path = at.join(name);
            let detail = if path.is_dir() {
                None
            } else if path.exists() {
                Some("asks before it writes over the file that is there")
            } else {
                Some("a new file")
            };
            if let Some(detail) = detail {
                choices.push(Choice { label: format!("Save {name}"), detail: detail.into(), act: Act::Save(path) });
            }
        }
        if self.kind == Kind::Rename && !name.is_empty() && !at.join(name).exists() {
            choices.push(Choice { label: format!("Rename to {name}"), detail: String::new(), act: Act::Rename(at.join(name)) });
        }
        if name.is_empty() {
            if let Some(above) = at.parent() {
                choices.push(Choice { label: "..".into(), detail: "the folder above".into(), act: Act::Enter(above.to_path_buf()) });
            }
        }
        let wanted = if self.kind == Kind::Open { name } else { "" };
        let mut fits: Vec<(usize, Choice)> = files::listed(&at)
            .into_iter()
            .filter(|(_, is_folder)| *is_folder || self.kind != Kind::Rename)
            .filter(|(entry, _)| wanted.starts_with('.') || !entry.starts_with('.'))
            .filter_map(|(entry, is_folder)| {
                let fit = if wanted.is_empty() { 0 } else { files::fit(&entry, wanted)? };
                let path = at.join(&entry);
                let choice = match (is_folder, self.kind) {
                    (true, _) => Choice { label: format!("{entry}/"), detail: "folder".into(), act: Act::Enter(path) },
                    (false, Kind::Open) => Choice { label: entry, detail: String::new(), act: Act::Open(path, 0) },
                    (false, _) => Choice { label: entry, detail: "is here".into(), act: Act::Save(path) },
                };
                Some((fit, choice))
            })
            .collect();
        fits.sort_by_key(|(fit, _)| *fit);
        choices.extend(fits.into_iter().map(|(_, choice)| choice));
        if self.kind == Kind::Open && !name.is_empty() && !at.join(name).exists() {
            choices.push(Choice { label: format!("New file {name}"), detail: "made when it is saved".into(), act: Act::Open(at.join(name), 0) });
        }
        choices
    }
}

/// The lines of the files that hold the words, at most 1000.
pub fn search(files: &[PathBuf], root: &Path, wanted: &str) -> Vec<Choice> {
    let mut found = Vec::new();
    // Letters of both sizes only where the words have none but small ones.
    let small = wanted.chars().all(|letter| !letter.is_uppercase());
    for path in files {
        if std::fs::metadata(path).is_ok_and(|data| data.len() > 4 << 20) {
            continue;
        }
        let Ok(text) = crate::document::read(path) else { continue };
        for (number, line) in text.lines().enumerate() {
            if line.contains(wanted) || (small && line.to_lowercase().contains(wanted)) {
                let label: String = line.trim().chars().take(200).collect();
                let detail = format!("{}:{}", short(path, root), number + 1);
                found.push(Choice { label, detail, act: Act::Open(path.clone(), number + 1) });
                if found.len() == 1000 {
                    return found;
                }
            }
        }
    }
    found
}
