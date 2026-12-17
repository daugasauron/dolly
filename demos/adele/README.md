# adele

cher's file browser and picker: a whitney window in Mojo ([`adele.mojo`](adele.mojo)) on tina's
directory core ([`tina/directory.mojo`](../tina/tina/directory.mojo)). Every command is a key, as in
Neovim (j, k, l, h, /, ., space, Enter, y, q). `adele pick` prints the paths chosen, one a line, or
nothing and status 1 where cancelled: how a program asks for files (tina's `pick`, or any program
reading its output, as zenity's file selection is read).

- `adele`: the file browser and picker.
