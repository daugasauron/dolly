"""whitney: Dolly's native renderer, the layer apps target instead of SDL or Qt, on aretha.

So far its text (`text`): a font, a glyph atlas in one aretha mask, lines of text as mask draws.
"""

from .text import Atlas, Font, Glyph
