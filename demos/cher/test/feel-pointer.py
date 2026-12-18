#!/usr/bin/env python3
"""The pointer of feel-measure.mjs, through X's own input (XTest), as a mouse moves: put at X0 Y0
(the screen's pixels), pressed, held still REST seconds, then moved left and right along the row,
AMPLITUDE pixels each way at SPEED pixels a second, RATE moves a second, for SECONDS; held still REST
seconds and released. Each move is a line on stdout: its wall-clock milliseconds and its x.
Usage: feel-pointer.py X0 Y0 SECONDS SPEED AMPLITUDE RATE REST"""
import ctypes
import sys
import time

x0, y0, seconds, speed, amplitude, rate, rest = (float(value) for value in sys.argv[1:8])
x11 = ctypes.cdll.LoadLibrary("libX11.so.6")
xtst = ctypes.cdll.LoadLibrary("libXtst.so.6")
x11.XOpenDisplay.restype = ctypes.c_void_p
display = ctypes.c_void_p(x11.XOpenDisplay(None))
if not display:
    sys.exit("feel-pointer: no X display")


def move(x):
    xtst.XTestFakeMotionEvent(display, -1, int(round(x)), int(y0), 0)
    x11.XFlush(display)
    print(f"{time.time() * 1000:.3f} {int(round(x))}", flush=True)


def button(pressed):
    xtst.XTestFakeButtonEvent(display, 1, pressed, 0)
    x11.XFlush(display)


def hold(x, duration):
    """Still at x for the duration, reported as moves are."""
    started = time.time()
    while time.time() - started < duration:
        move(x)
        time.sleep(1 / rate)


hold(x0, 0.2)
button(1)
hold(x0, rest)
started, x, step = time.time(), x0, 0
period = 2 * amplitude / speed
while True:
    step += 1
    due = started + step / rate
    elapsed = due - started
    if elapsed > seconds:
        break
    phase = (elapsed % period) / period
    x = x0 + amplitude * (2 * phase if phase < 0.5 else 2 - 2 * phase)
    time.sleep(max(0.0, due - time.time()))
    move(x)
hold(x, rest)
button(0)
