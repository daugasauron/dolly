//! The folder's files as the rows of a tree: only open folders are read.

use std::collections::HashSet;
use std::path::{Path, PathBuf};

#[derive(Clone, PartialEq)]
pub struct Row {
    pub path: PathBuf,
    pub name: String,
    pub depth: usize,
    pub folder: bool,
}

pub struct Files {
    pub root: PathBuf,
    pub open: HashSet<PathBuf>,
    pub rows: Vec<Row>,
}

/// Folders first, then by name; what cannot be read is empty.
pub fn listed(folder: &Path) -> Vec<(String, bool)> {
    let mut found: Vec<(String, bool)> = std::fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| (entry.file_name().to_string_lossy().into_owned(), entry.path().is_dir()))
        .collect();
    found.sort_by_cached_key(|(name, folder)| (!folder, name.to_lowercase(), name.clone()));
    found
}

impl Files {
    pub fn new(root: PathBuf) -> Self {
        let mut files = Self { root, open: HashSet::new(), rows: Vec::new() };
        files.read();
        files
    }

    /// Whether the rows are others than before.
    pub fn read(&mut self) -> bool {
        let mut rows = Vec::new();
        self.add(&self.root, 0, &mut rows);
        let changed = rows != self.rows;
        self.rows = rows;
        changed
    }

    fn add(&self, folder: &Path, depth: usize, rows: &mut Vec<Row>) {
        for (name, is_folder) in listed(folder) {
            if name == ".git" {
                continue;
            }
            let path = folder.join(&name);
            let open = is_folder && self.open.contains(&path);
            rows.push(Row { path: path.clone(), name, depth, folder: is_folder });
            if open {
                self.add(&path, depth + 1, rows);
            }
        }
    }

    pub fn toggle(&mut self, folder: &Path) {
        if !self.open.remove(folder) {
            self.open.insert(folder.to_path_buf());
        }
        self.read();
    }

    /// Opens the folders above a file of the tree: its row.
    pub fn reveal(&mut self, path: &Path) -> Option<usize> {
        for folder in path.ancestors().skip(1).take_while(|folder| *folder != self.root) {
            if !folder.starts_with(&self.root) {
                return None;
            }
            self.open.insert(folder.to_path_buf());
        }
        self.read();
        self.rows.iter().position(|row| row.path == path)
    }
}

/// Every file below a folder, but for hidden folders and those of builds, at most `most`.
pub fn below(root: &Path, most: usize) -> Vec<PathBuf> {
    let mut found = Vec::new();
    let mut folders = vec![root.to_path_buf()];
    while let Some(folder) = folders.pop() {
        for (name, is_folder) in listed(&folder) {
            let path = folder.join(&name);
            if !is_folder {
                found.push(path);
            } else if !name.starts_with('.') && !matches!(name.as_str(), "node_modules" | "target" | "__pycache__") && !path.is_symlink() {
                folders.push(path);
            }
            if found.len() >= most {
                return found;
            }
        }
    }
    found
}

/// How well the letters of `wanted` lie in `text` in their order: less is better, None where they don't.
pub fn fit(text: &str, wanted: &str) -> Option<usize> {
    let (text, wanted) = (text.to_lowercase(), wanted.to_lowercase());
    if let Some(at) = text.rfind(&wanted) {
        let begins = at == 0 || !text.as_bytes()[at - 1].is_ascii_alphanumeric();
        return Some(text.len() + if begins { 0 } else { 100 });
    }
    let mut from = 0;
    let mut gaps = 0;
    for letter in wanted.chars().filter(|letter| *letter != ' ') {
        let at = text[from..].find(letter)?;
        gaps += at;
        from += at + letter.len_utf8();
    }
    Some(1000 + gaps * 10 + text.len())
}
