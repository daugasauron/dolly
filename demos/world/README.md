# World

- `world`: fly over a land that is twenty lines of C, and change them.
- `world-build`: the program and the sources of the land, as a package.

`float height(float x, float z)` stands beside the land it makes. Drag a number sideways or change a line: Dolly's compiler compiles it in
the tab, and the old land becomes the new one while one looks. `sun`, `mist`, `snow`, `green` and `clouds` say what lights and covers it.

`W A S D` or the arrows fly, `E` and `Q` go up and down. A finger or the mouse held on the land flies to that spot, which stays under it and comes
nearer; on sky or sea it is the land behind. Let go, the eye rests there. A land that is changed by hand may stand far higher: the eye goes up with it, its peaks stay in the picture. A click or a short tap on the code writes in it, `Escape` leaves it.
A finger that stays on the code flies as well.

The buttons below are lands: Alps, where it begins, Dunes, Islands, Crater, City, and Bursts, where a division by zero leaves a chasm. For Alps,
Dunes and Islands the eye goes to a place chosen for its view (`ready.h`); Crater, City and Bursts lay themselves before the eye.

`land.c` is the text. `fields.c` includes it and is a program of its own: asked for a place, it answers with eight squares of 512 by 512
heights about it, 1.5 m apart in the first and twice as far in each after it, on as many threads as help. `fly.c` starts the compiler and
that program, keeps the land before until the new one is whole, and flies.

`world.mojo` draws: each pixel is a ray over the heights, block by block past those that lie lower. All else follows from the heights. For
each point a kernel finds how high above it the sun does not reach, how steep, how rough and how open it lies; from that come the woods, the
grass, the rubble, the snow in the hollows. Where the land stands upright between two flat places it is a house, and its height says which;
how far the nearest such step is says where the pavement ends, where cars stand and what is on a roof.
The clouds are worked out into a dome about the eye, one of 128 parts a picture.

`live.c` writes the text again with each plain number taken from a table (`K[3]`), and that is what is compiled. So a number that is drawn or
typed needs no compiler: the running program is asked again with the new value. Only another shape of the text is compiled, and its program kept
under the shape's name; `ready.sh` makes those of the buttons' lands with the image, so that none of them waits. Far away, where a coordinate's sign
turns, Crater, City and Bursts are other shapes and compiled in the tab.

A page that opens shows the code at once, over a sky and a sea the processor paints; the page then makes the kernels for its card, during
which nothing can move; then the land rises out of the sea. Pictures that take too long are found with fewer pixels (`Detail` in
`main.mojo`): at least half of them a side while 30 a second hold, more again when there is time.

`Fly` flies by itself until a hand steers.

A law that crashes, hangs or is no C leaves the land that stands; what the compiler says is at its line.
