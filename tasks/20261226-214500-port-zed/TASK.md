# Port Zed as Dolly's graphical text editor

- STATUS: OPEN
- PRIORITY: 80
- TAGS: next,editor,rust

The owner, 26 December 2026: "I wanted to PORT a nice visual text editor absolutely not create a new one. There are ENOUGH text editors in the world. I just
want one to be available that is a good fit for dolly and that has a GUI. I was thinking Zed?" Until then Geany (`demos/gtk-apps`) is the graphical editor.

**What speaks for it.** Zed draws with GPUI, and Pi GPUI and Padu run on GPUI in Dolly today (`demos/gpui`: a platform on whitney, for GPUI 0.2.2). Rust builds
inside Dolly. The news of 2026 say that GPUI 0.3 is a repository of its own and has a web platform through WebAssembly; read in search results, not checked.

The owner decided it at 21:49: "Geany is nice but it's too simple. I want something like zed as well. Keep geany as is."

**Measured, 26 December.** Release v1.33.0. Its Cargo.lock names 1,832 packages, for all systems and all parts together. The repository with its history is
570 MB. It takes GPUI from its own repository (`zed-industries/gpui`, revision 72729192efec, still called 0.2.2), with `gpui_wgpu` and `gpui_web` in it.

**What is not known.**
- The download's size: only the packages Dolly's build needs count. More than small files needs the owner's yes, asked on 26 December.
- What Dolly's adapter, made for the published 0.2.2, needs for that revision.
- What of Zed can stay out by its own switches: calls (WebRTC), collaboration, extensions (a WebAssembly runtime inside), language servers, its own terminal.
- Build time and memory in the tab, and the size of the program.

**First step.** Answer these four from the sources' own files (Cargo.toml, Cargo.lock), then decide. Done when Zed opens a folder in cher, highlights, edits and
saves, tested in Chrome and Firefox.
