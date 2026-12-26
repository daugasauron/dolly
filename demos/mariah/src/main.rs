//! mariah: a text editor in a window of Dolly's, made of GPUI and gpui-component's editor.

mod commands;
mod document;
mod files;
mod icons;
mod languages;
mod look;
mod picker;
mod workspace;

use gpui::{AppContext as _, Application, Bounds, TitlebarOptions, WindowBounds, WindowOptions, point, px, size};
use gpui_component::Root;
use std::path::PathBuf;
use workspace::Workspace;

const HELP: &str = "mariah [FOLDER] [+LINE] [FILE[:LINE]]...

A text editor. It opens the files, each in a tab, beside the tree of FOLDER (else of the first file's
folder, else of this one), and ends when its window is closed, so EDITOR=mariah serves Git and others.
Control+K shows every key.";

/// "file:12" where no file has that name.
fn place(argument: &str) -> (PathBuf, usize) {
    if let Some((path, line)) = argument.rsplit_once(':') {
        if let (Ok(line), false) = (line.parse(), std::path::Path::new(argument).exists()) {
            return (path.into(), line);
        }
    }
    (argument.into(), 0)
}

fn main() {
    let mut folder = None;
    let mut open: Vec<(PathBuf, usize)> = Vec::new();
    let mut line = 0;
    for argument in std::env::args().skip(1) {
        match argument.as_str() {
            "-h" | "--help" => return println!("{HELP}"),
            "--version" => return println!("mariah {}", env!("CARGO_PKG_VERSION")),
            _ if argument.starts_with('+') && argument[1..].parse::<usize>().is_ok() => line = argument[1..].parse().unwrap_or(0),
            _ => {
                let (path, own) = place(&argument);
                let path = std::path::absolute(&path).unwrap_or(path);
                if path.is_dir() {
                    folder = Some(path);
                } else {
                    open.push((path, own.max(std::mem::take(&mut line))));
                }
            }
        }
    }
    let first = open.first().and_then(|(path, _)| path.parent()).map(PathBuf::from);
    let here = || std::env::current_dir().unwrap_or("/".into());
    let root = folder.or(first).unwrap_or_else(here);
    Application::new().with_assets(icons::Icons).run(move |cx| {
        gpui_component::init(cx);
        languages::register();
        look::apply(cx);
        commands::bind(cx);
        cx.on_window_closed(|cx| {
            if cx.windows().is_empty() {
                cx.quit();
            }
        })
        .detach();
        let options = WindowOptions {
            titlebar: Some(TitlebarOptions { title: Some("mariah".into()), ..Default::default() }),
            window_bounds: Some(WindowBounds::Windowed(Bounds { origin: point(px(0.0), px(0.0)), size: size(px(1100.0), px(720.0)) })),
            ..Default::default()
        };
        let opened = cx.open_window(options, |window, cx| {
            let workspace = cx.new(|cx| Workspace::new(root, window, cx));
            workspace.update(cx, |workspace, cx| {
                for (path, line) in open {
                    workspace.open(path, line, window, cx);
                }
                workspace.greet(cx);
            });
            let closing = workspace.clone();
            window.on_window_should_close(cx, move |window, cx| closing.update(cx, |workspace, cx| workspace.may_quit(window, cx)));
            cx.new(|cx| Root::new(workspace, window, cx))
        });
        if let Err(error) = opened {
            eprintln!("mariah: {error:#}");
            std::process::exit(1);
        }
    });
}
