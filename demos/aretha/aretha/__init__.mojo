"""The aretha package: Dolly's display library. Pixels put together for a screen: windows, their decorations
and text, thumbnails.

A frame is a list of draws (`draws`) over damaged rectangles, which the compositor draws on one of
two paths: on the CPU a SIMD vector at a time (`cpu`), on the GPU a pixel a thread in one dispatch
from resident images (`gpu`). Both use the same pixel functions (`pixels`). C calls the CPU's
operations through `abi.mojo` (`aretha.h`).
"""

from .compositor import Compositor
from .draws import FILL, IMAGE, MASK, OVER, TRIANGLE, Draw, merged
from .pixels import Pixels, Rect
from .triangles import Triangle, Vertex
