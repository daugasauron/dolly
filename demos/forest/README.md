# Forest

Every line a repository ever had, as a forest that was felled. A file is a trunk, a line is a ray from the pith to the bark,
a change is a ring as thick as what it wrote, and the wood's colour is the day a line was written. Where a line was taken
away the wood is hollow; a file that is gone has a dark rim and moss.

- `forest`: Dolly's own history, with the page to itself.
- `forest-build`: the program, `forest FOLDER`.
- `forest-lines`: each line Dolly's repository ever had, and when.

`python3 demos/forest/weave.py . REVISION FOLDER WITHOUT` writes the history from a repository. It leaves out names and private
files, and what the expression in the file `WITHOUT` finds, which is what the project took out on purpose and is kept outside the repository; it is run on published commits only.

All trunks grow from the first day in some twenty seconds. While it loads, the page shows the first tenth of the days as a film
(`public/`, the native build's pictures: `film NAME 120` at 2400 x 900 and at 900 x 2200, scale 2.4), and the program goes on from the day the film has reached. Drag, wheel or pinch; a tap flies to a trunk and then to a line, which turns level so that one reads on along
the bark. The band below is the time. Typing looks for a word in all that was ever written, on the graphics card; Enter goes from one place to the next.

`forest` needs WebGPU (`gpu@0`). `grove.hpp` reads the history and says where the trunks stand, `look.hpp` has the shaders. Outside
Dolly the program reads a script and writes its card calls to the file `TAPE` names.
