//! What a file's name says of its language, and each language's grammar and queries.

use gpui::SharedString;
use gpui_component::highlighter::{LanguageConfig, LanguageRegistry};
use std::path::Path;

/// No grammar: its text is one colour, and nothing is parsed.
pub const PLAIN: &str = "text";

/// A language's name in the registry, as people write it, the ends of its files' names, and what a comment's line
/// begins with.
pub struct Language {
    pub name: &'static str,
    pub title: &'static str,
    files: &'static [&'static str],
    pub comment: &'static str,
}

const fn language(name: &'static str, title: &'static str, files: &'static [&'static str], comment: &'static str) -> Language {
    Language { name, title, files, comment }
}

pub const LANGUAGES: &[Language] = &[
    language(PLAIN, "Plain text", &["txt", "log"], "#"),
    language("bash", "Shell", &["sh", "bash", "zsh", ".profile", ".bashrc", ".zshrc", ".sloprc"], "#"),
    language("c", "C", &["c", "h"], "//"),
    language("cpp", "C++", &["cc", "cpp", "cxx", "hh", "hpp", "ino"], "//"),
    language("css", "CSS", &["css", "scss"], ""),
    language("dollyfile", "Dollyfile", &["Dollyfile"], "#"),
    language("go", "Go", &["go"], "//"),
    language("html", "HTML", &["html", "htm", "svg", "xml"], ""),
    language("java", "Java", &["java"], "//"),
    language("javascript", "JavaScript", &["js", "mjs", "cjs", "jsx"], "//"),
    language("json", "JSON", &["json", "jsonl", "lock"], "//"),
    language("lua", "Lua", &["lua"], "--"),
    language("make", "Makefile", &["mk", "Makefile", "makefile", "GNUmakefile"], "#"),
    language("markdown", "Markdown", &["md", "markdown"], ""),
    language("mojo", "Mojo", &["mojo", "🔥"], "#"),
    language("python", "Python", &["py", "pyi"], "#"),
    language("rust", "Rust", &["rs"], "//"),
    language("toml", "TOML", &["toml", "ini", "conf", "desktop"], "#"),
    language("tsx", "TSX", &["tsx"], "//"),
    language("typescript", "TypeScript", &["ts", "mts", "cts"], "//"),
    language("yaml", "YAML", &["yaml", "yml"], "#"),
    language("zig", "Zig", &["zig", "zon"], "//"),
];

pub fn named(name: &str) -> &'static Language {
    LANGUAGES.iter().find(|language| language.name == name).unwrap_or(&LANGUAGES[0])
}

/// By the file's name, else by its first line's interpreter.
pub fn of(path: &Path, first_line: &str) -> &'static Language {
    let name = path.file_name().unwrap_or_default().to_string_lossy();
    let end = name.rsplit_once('.').map(|(_, end)| end.to_ascii_lowercase()).unwrap_or_default();
    let by_name = |language: &&Language| language.files.iter().any(|file| *file == end || *file == name);
    if name.starts_with("Dollyfile") {
        return named("dollyfile");
    }
    if let Some(found) = LANGUAGES.iter().find(by_name) {
        return found;
    }
    let interpreter = first_line.strip_prefix("#!").unwrap_or_default();
    for (word, name) in [("python", "python"), ("node", "javascript"), ("janis", "javascript"), ("sh", "bash"), ("slop", "bash"), ("mojo", "mojo")] {
        if interpreter.contains(word) {
            return named(name);
        }
    }
    &LANGUAGES[0]
}

pub fn register() {
    let registry = LanguageRegistry::singleton();
    let add = |name: &'static str, grammar: tree_sitter_language::LanguageFn, within: &[&'static str], highlights: &str, injections: &str| {
        let within = within.iter().map(|name| SharedString::from(*name)).collect();
        registry.register(name, &LanguageConfig::new(name, grammar.into(), within, highlights, injections, ""));
    };
    let shell = tree_sitter_bash::HIGHLIGHT_QUERY;
    add(PLAIN, tree_sitter_json::LANGUAGE, &[], "", "");
    add("bash", tree_sitter_bash::LANGUAGE, &[], shell, "");
    add("c", tree_sitter_c::LANGUAGE, &[], tree_sitter_c::HIGHLIGHT_QUERY, "");
    add("cpp", tree_sitter_cpp::LANGUAGE, &[], &format!("{}\n{}", tree_sitter_c::HIGHLIGHT_QUERY, tree_sitter_cpp::HIGHLIGHT_QUERY), "");
    add("css", tree_sitter_css::LANGUAGE, &[], tree_sitter_css::HIGHLIGHTS_QUERY, "");
    add("dollyfile", tree_sitter_bash::LANGUAGE, &[], &format!("{shell}\n{}", include_str!("queries/dollyfile.scm")), "");
    add("go", tree_sitter_go::LANGUAGE, &[], include_str!("queries/go.scm"), "");
    add("java", tree_sitter_java::LANGUAGE, &[], tree_sitter_java::HIGHLIGHTS_QUERY, "");
    add("javascript", tree_sitter_javascript::LANGUAGE, &[], include_str!("queries/javascript.scm"), "");
    add("json", tree_sitter_json::LANGUAGE, &[], include_str!("queries/json.scm"), "");
    add("lua", tree_sitter_lua::LANGUAGE, &[], tree_sitter_lua::HIGHLIGHTS_QUERY, "");
    add("make", tree_sitter_make::LANGUAGE, &[], tree_sitter_make::HIGHLIGHTS_QUERY, "");
    add("markdown_inline", tree_sitter_md::INLINE_LANGUAGE, &[], include_str!("queries/markdown_inline.scm"), "");
    add("mojo", tree_sitter_mojo::LANGUAGE, &[], include_str!("queries/mojo.scm"), "");
    add("python", tree_sitter_python::LANGUAGE, &[], tree_sitter_python::HIGHLIGHTS_QUERY, "");
    add("rust", tree_sitter_rust::LANGUAGE, &[], include_str!("queries/rust.scm"), "");
    add("toml", tree_sitter_toml_ng::LANGUAGE, &[], tree_sitter_toml_ng::HIGHLIGHTS_QUERY, "");
    add("tsx", tree_sitter_typescript::LANGUAGE_TSX, &[], include_str!("queries/typescript.scm"), "");
    add("typescript", tree_sitter_typescript::LANGUAGE_TYPESCRIPT, &[], include_str!("queries/typescript.scm"), "");
    add("yaml", tree_sitter_yaml::LANGUAGE, &[], tree_sitter_yaml::HIGHLIGHTS_QUERY, "");
    add("zig", tree_sitter_zig::LANGUAGE, &[], include_str!("queries/zig.scm"), "");
    // Those that hold others come after them.
    add("html", tree_sitter_html::LANGUAGE, &["javascript", "css"], include_str!("queries/html.scm"), tree_sitter_html::INJECTIONS_QUERY);
    let fenced = r#"((inline) @injection.content (#set! injection.language "markdown_inline"))
        (fenced_code_block (info_string (language) @injection.language) (code_fence_content) @injection.content)"#;
    let named: Vec<&'static str> = LANGUAGES[1..].iter().map(|language| language.name).filter(|name| *name != "markdown").chain(["markdown_inline"]).collect();
    add("markdown", tree_sitter_md::LANGUAGE, &named, include_str!("queries/markdown.scm"), fenced);
}
