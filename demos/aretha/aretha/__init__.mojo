"""The aretha package: Dolly's display library. Pixels put together for a screen: windows, their decorations
and text, thumbnails.

A frame is a list of draws (`draws`) over damaged rectangles, which the compositor (`compositor`)
draws with one kernel (`compose`) on its device: tina's, the same code on an accelerator or the CPU,
from tina's pixel functions and triangles.
"""

from .compositor import Compositor
from .draws import BGRA_PREMULTIPLIED, FILL, IMAGE, MASK, OVER, RGBA, TRIANGLE, Draw
from tina.pixels import Pixels, Rect, intersect, merged
from tina.triangles import Triangle, Vertex
