"""whitney: Dolly's native renderer, the layer apps target instead of SDL or Qt, on aretha.

So far: its window (`window`), a /dev/win window drawn with aretha; its drawing, a frame's draws with
a stack of clips (`draw`); and its text (`text`): a font, a glyph atlas in one aretha mask, lines of
text as mask draws.
"""

from .draw import DrawList
from .text import BOLD, BOLD_ITALIC, ITALIC, REGULAR, Atlas, Font, Glyph, default_atlas
from .window import Window, show
