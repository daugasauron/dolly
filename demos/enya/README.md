# enya

cher's launcher: a whitney window in Mojo ([`enya.mojo`](enya.mojo)) that finds an application, a
desktop entry of `/usr/share/applications` (its Name, else its Exec), as its name is typed, with the
characters in order and any case, best first, as Neovim's telescope finds files, and runs it; Tab
puts its command in the line for arguments. A line with a space runs as typed, unless it is an
application's whole name (`pi gpui`). A click runs one too. It is gone once it runs something or loses the focus. In
cher's session it is the leader's Space, centred over the screen without a frame (`popup enya`).

- `enya`: the launcher.
- `amy-guide`: what the packages are for and how each is used, by groups.
