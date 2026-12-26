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

The owner, 21:50: "And yes of course you can download zeds source code." Here since 21:51, in `work/swarm/scratch-zed/up`: Zed 1.33.0 (20 MB, SHA-256
ce352266…) and its GPUI (7 MB, 865b0674…). Counted from Cargo.lock (`scratch-zed/closure.py`), without the libraries that by their names are other systems':

| What | Zed's own crates | Libraries | Of them on this PC |
| --- | ---: | ---: | ---: |
| All of Zed | 223 | 1,254 | 48 |
| The editor with its panels | 166 | 1,212 | 47 |
| The same without calls, extensions, agents | 127 | 1,021 | 45 |

The third row cuts those crates out of the graph by name, which their users' code must still allow. So leaving parts out spares less than hoped: a few libraries,
HTTP and TLS among them, hang on the parts an editor needs.

**What is not known.**
- The libraries' size, about a thousand files. The owner is told it before they are fetched.
- What Dolly's adapter, made for the published 0.2.2, needs for that revision.
- What of Zed can stay out by its own switches: calls (WebRTC), collaboration, extensions (a WebAssembly runtime inside), language servers, its own terminal.
- Build time and memory in the tab, and the size of the program.

**First step.** Answer these four from the sources' own files (Cargo.toml, Cargo.lock), then decide. Done when Zed opens a folder in cher, highlights, edits and
saves, tested in Chrome and Firefox.
