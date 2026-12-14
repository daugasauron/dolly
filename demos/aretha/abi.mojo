"""The C ABI of aretha (aretha.h): the CPU's operations on pixels in C's memory.

An image is its pixels, its height and its stride in pixels (a row's length); a rectangle lies in
the image.
"""

from layout import TileTensor, row_major

import aretha.cpu as cpu
from aretha import Rect


@export("aretha_fill")
def aretha_fill(
    pixels: MutPointer[UInt32, MutUntrackedOrigin],
    height: Int32,
    stride: Int32,
    x: Int32,
    y: Int32,
    width: Int32,
    rows: Int32,
    colour: UInt32,
) abi("C"):
    cpu.fill(
        TileTensor(pixels, row_major(Int(height), Int(stride))),
        Rect(Int(x), Int(y), Int(width), Int(rows)),
        colour,
    )


@export("aretha_blit")
def aretha_blit(
    pixels: MutPointer[UInt32, MutUntrackedOrigin],
    height: Int32,
    stride: Int32,
    x: Int32,
    y: Int32,
    width: Int32,
    rows: Int32,
    source: ImmPointer[UInt32, ImmUntrackedOrigin],
    source_height: Int32,
    source_width: Int32,
) abi("C"):
    cpu.blit(
        TileTensor(pixels, row_major(Int(height), Int(stride))),
        Rect(Int(x), Int(y), Int(width), Int(rows)),
        TileTensor(source, row_major(Int(source_height), Int(source_width))),
    )


@export("aretha_over")
def aretha_over(
    pixels: MutPointer[UInt32, MutUntrackedOrigin],
    height: Int32,
    stride: Int32,
    x: Int32,
    y: Int32,
    width: Int32,
    rows: Int32,
    source: ImmPointer[UInt32, ImmUntrackedOrigin],
) abi("C"):
    cpu.over(
        TileTensor(pixels, row_major(Int(height), Int(stride))),
        Rect(Int(x), Int(y), Int(width), Int(rows)),
        TileTensor(source, row_major(Int(rows), Int(width))),
    )


@export("aretha_mask")
def aretha_mask(
    pixels: MutPointer[UInt32, MutUntrackedOrigin],
    height: Int32,
    stride: Int32,
    x: Int32,
    y: Int32,
    width: Int32,
    rows: Int32,
    coverage: ImmPointer[UInt8, ImmUntrackedOrigin],
    colour: UInt32,
) abi("C"):
    cpu.mask(
        TileTensor(pixels, row_major(Int(height), Int(stride))),
        Rect(Int(x), Int(y), Int(width), Int(rows)),
        TileTensor(coverage, row_major(Int(rows), Int(width))),
        colour,
    )
