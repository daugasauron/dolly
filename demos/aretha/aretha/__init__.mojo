"""The aretha package: Dolly's display library. Pixels put together for a screen: windows, their decorations
and text, thumbnails.

Each operation is written once over `width` pixels (`pixels`) and run by a launcher: on the CPU a
SIMD vector at a time (`cpu`), on the GPU one pixel a thread (`gpu`). C calls it through `abi.mojo`
(`aretha.h`).
"""

from .compositor import FILL, IMAGE, MASK, OVER, Compositor, Draw, merged
from .pixels import Pixels, Rect
