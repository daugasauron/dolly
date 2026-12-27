"""The pointer asks for a window that has opened since the last picture: the scene drawn has no words of it, and what
stands behind its windows are the grids of the bent ones. It must not be found there, nor anything be read by them
(the house ended so on 26 December).  Usage: opened [wild]: only the grids full of numbers."""

from std.memory import bitcast
from std.random import random_ui64, seed
from std.sys import argv
from std.testing import assert_equal

from sheet import GRID_X, GRID_Y, HEAD, SHEET
from space import Turn, vec
from stage import Eye, Sheet, Stage

comptime WIDTH = 1280
comptime HEIGHT = 800


def drawn(mut stage: Stage, shape: List[Float32], eye: Eye) raises -> List[Sheet]:
    """The scene of two bent windows far beside the eye, then the list with a third."""
    var sheets = List[Sheet]()
    for _ in range(2):
        var bent = Sheet(600, 400, 30)
        bent.at = vec(90000, 0, 0)
        bent.shape = shape.copy()
        bent.place = 0
        sheets.append(bent^)
    stage.set(sheets, eye, 0, 0)
    sheets.append(Sheet(600, 400, 30))
    return sheets^


def main() raises:
    var stage = Stage(WIDTH, HEIGHT, cpu=True)
    var eye = Eye(vec(0, 0, stage.focal()), Turn.none(), 0, 0, 1000, 0, 1)
    if len(argv()) == 1:
        # The grid holds, word for word, a window before the eye: what an old house would have found.
        var before = Sheet(600, 400, 30)
        before.place = 0
        stage.set([before.copy()], eye, 0, 0)
        assert_equal(stage.under(eye, WIDTH / 2, HEIGHT / 2, [before.copy()])[0], 0, "a window that is drawn is found")
        var shape = List[Float32](length=GRID_X * GRID_Y, fill=0)
        for n in range(SHEET):
            shape[n] = bitcast[DType.float32](stage.written[HEAD + n])
        var sheets = drawn(stage, shape, eye)
        assert_equal(stage.under(eye, WIDTH / 2, HEIGHT / 2, sheets)[0], -1, "one that is not drawn yet is not")
    seed(26)
    for _ in range(40):
        var shape = List[Float32](length=GRID_X * GRID_Y, fill=0)
        for n in range(len(shape)):
            shape[n] = bitcast[DType.float32](UInt32(0x40404040) | UInt32(random_ui64(0, 0xFFFFFFFF)) & 0x03030303)
        var sheets = drawn(stage, shape, eye)
        for spot in range(1000):
            assert_equal(stage.under(eye, Float32(spot % 40) * 32, Float32(spot // 40) * 32, sheets)[0], -1, "nor by any numbers")
    print("opened: a window not drawn yet is not found")
