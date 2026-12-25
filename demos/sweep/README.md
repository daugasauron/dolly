# sweep: a search over 100,000 files, seen

A folder is a city: every block a file, its height its size, every district a folder. Type, and each key searches all
the files. A block lights when its file is read, by whichever thread, and stays lit where the text is in it.

What is seen is what happened: each search notes for every file when it was read and how often the text is in it. It is
over sooner than an eye can follow, so it is shown slower, and the screen says by how much. The files stay in Dolly's
filesystem; every search opens and reads them again.

- `tree.c`: the files, their plan (a squarified treemap) and the search, on threads.
- `city.mojo`: the kernels. A pixel is a ray through the plan's cells, stepping over what is empty by their halves; the
  light of the files read is gathered over the ground and lights the streets, the walls and the haze.
- `acts.mojo`: others at work in the city, followed in a file of lines, each a column of light over the file it is at.
- `town.mojo`: the program: what is typed, the time and its bar, the hands. `sweep.mojo` shows it.
- `stage.mojo`: the device's buffers, the folders' signs. `sweep.mojo`: the loop, the hands, what is typed.
- `test/look.mojo` draws it to a file on this machine's own device, without Dolly.

In the room of `shakira` (branch `swarm/wm-3d`) it stands as a thing, drawn by the room's own eye.

## Images

- `sweep-build`: `sweep`, as a package.
- `agents-repo`: Dolly's repository, and a record of ten agents at work in it.

The record holds who read or wrote which file, when, its size after and the line; no text. It was made from the agents own records of
what they called. A file named in a shell command counts as read, unless the command writes it. They worked in copies of the
repository; here they are in one.
