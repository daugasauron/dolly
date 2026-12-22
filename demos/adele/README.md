# adele

cher's file browser and picker: a whitney window in Mojo ([`adele.mojo`](adele.mojo)) on tina's
directory core ([`tina/directory.mojo`](../tina/tina/directory.mojo)). Every command is a key, as in
Neovim (j, k, l, h, /, ., space, Enter, y, q), and the bar at the top has a button for each, the
settings' as checkboxes; `~/.config/adele/config` hides the bar, the tooltip of keys at the
bottom or the preview at the right of what the selected one holds (`bar off`, `tooltip off`,
`preview off`). On a phone the rows are a finger's height, a drag scrolls and a tap opens a folder. `adele pick` prints the paths chosen, one a line, or
nothing and status 1 where cancelled: how a program asks for files (tina's `pick`, or any program
reading its output, as zenity's file selection is read).

- `adele`: the file browser and picker.
