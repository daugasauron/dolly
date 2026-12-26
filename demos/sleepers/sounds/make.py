# The island's sounds, reckoned: python3 make.py DIRECTORY (or blender -b --python make.py -- DIRECTORY) writes them as WAV files (16 bits, 24 kHz, one ear).
# The song is one of eight bars that comes round every 19.2 seconds; each sleeper hums a voice of it.
import sys
import wave

import numpy as np

RATE = 24000
OUT = sys.argv[-1]
BAR = 2.4
LONG = 8 * BAR
rng = np.random.default_rng(4)


def write(name, sound, loud=0.8):
    sound = np.asarray(sound, float)
    sound = sound / max(np.abs(sound).max(), 1e-9) * loud
    with wave.open(f"{OUT}/{name}.wav", "wb") as file:
        file.setnchannels(1), file.setsampwidth(2), file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())


def time(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def note(name):
    step = {"C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0, "B": 2}[name[0]]
    return 440 * 2 ** ((step + ("#" in name)) / 12 + int(name[-1]) - 4)


def band(sound, low, high):
    """What of a sound lies between two pitches, its edges soft; it runs round, so a loop stays one."""
    seen = np.fft.rfft(sound)
    pitch = np.fft.rfftfreq(len(sound), 1 / RATE)
    seen *= 1 / (1 + (pitch / high) ** 6) * (1 - 1 / (1 + (pitch / max(low, 1)) ** 6))
    return np.fft.irfft(seen, len(sound))


def noise(seconds, low, high):
    return band(rng.standard_normal(int(RATE * seconds)), low, high)


def room(sound, seconds=1.8, wet=0.3):
    """A sound in a wide place, round in its own length."""
    t = time(min(seconds * 2.5, len(sound) / RATE))
    tail = band(rng.standard_normal(len(t)) * np.exp(-t * 6.9 / seconds), 150, 4500)
    tail /= np.sqrt((tail ** 2).sum())
    return sound + wet * np.fft.irfft(np.fft.rfft(sound) * np.fft.rfft(tail, len(sound)), len(sound))


def sung(lines, voice):
    """Notes (bar, how long in bars, name, how loud) laid round the song."""
    song = np.zeros(int(RATE * LONG))
    for start, length, name, loud in lines:
        sound = voice(note(name), length * BAR) * loud
        at = (int(start * BAR * RATE) + np.arange(len(sound))) % len(song)
        np.add.at(song, at, sound)
    return song


def hum(pitch, seconds):
    """A great throat, its mouth shut."""
    t = time(seconds + 1.2)
    shape = np.minimum(t / 0.55, 1) * np.clip((seconds + 1.2 - t) / 1.4, 0, 1)
    waver = 1 + 0.006 * np.sin(2 * np.pi * 4.6 * t) * np.minimum(t / 1.2, 1)
    turn = 2 * np.pi * np.cumsum(pitch * waver) / RATE
    tone = sum(a * np.sin(k * turn + k) for k, a in ((1, 1), (2, 0.55), (3, 0.26), (4, 0.16), (5, 0.05), (6, 0.04)))
    return shape ** 1.4 * (tone + 0.025 * noise(seconds + 1.2, 200, 900)[:len(t)] / 0.1)


def pad(pitch, seconds):
    t = time(seconds + 2.0)
    shape = np.minimum(t / 1.4, 1) * np.clip((seconds + 2.0 - t) / 2.0, 0, 1)
    return shape * sum(np.sin(2 * np.pi * pitch * k * (1 + d) * t + d * 900) * a for k, a in ((1, 1), (2, 0.3), (3, 0.09)) for d in (-0.0016, 0.0013))


def pluck(pitch, seconds):
    """A thumb piano's tongue."""
    t = time(2.2)
    return np.exp(-t * 2.6) * np.sin(2 * np.pi * pitch * t) + 0.35 * np.exp(-t * 9) * np.sin(2 * np.pi * pitch * 2.0 * t) + 0.16 * np.exp(-t * 24) * np.sin(2 * np.pi * pitch * 5.4 * t)


CHORDS = (("D3", "A3", "E4"), ("D3", "A3", "F#4"), ("B2", "F#3", "D4"), ("B2", "A3", "D4"), ("G2", "D3", "B3"), ("G2", "D3", "A3"), ("A2", "E3", "B3"), ("A2", "E3", "A3"))
write("ground", room(sung([(bar, 1, name, 0.5) for bar, chord in enumerate(CHORDS) for name in chord], pad), 3, 0.5), 0.35)
write("tortoise", room(sung([(0, 1.5, "D2", 1), (1.5, 0.5, "A2", 0.8), (2, 1.6, "B2", 0.9), (3.6, 0.4, "A2", 0.7), (4, 1.2, "G2", 1), (5.2, 0.8, "B2", 0.8), (6, 1.8, "A2", 1)], hum), 2.5, 0.35), 0.6)
tune = [(0, "F#5"), (0.5, "A5"), (0.75, "B5"), (1.5, "A5"), (2, "F#5"), (2.5, "E5"), (2.75, "D5"), (3.5, "E5"), (4, "B5"), (4.5, "A5"), (4.75, "F#5"), (5.5, "D5"), (6, "E5"), (6.5, "F#5"), (6.75, "A5"), (7.25, "E5")]
write("flowers", room(sung([(at, 1, name, 0.8) for at, name in tune] + [(bar + 0.25 * k, 1, name[:-1] + str(int(name[-1]) + 1), 0.28) for bar, chord in enumerate(CHORDS) for k, name in enumerate(chord)], pluck), 2.0, 0.4), 0.5)

t = time(LONG)
swell = 0.5 + 0.5 * np.sin(2 * np.pi * t * 3 / LONG) ** 3 * np.sign(np.sin(2 * np.pi * t * 3 / LONG))
write("sea", noise(LONG, 90, 900) * (0.25 + 0.75 * swell) + 0.5 * noise(LONG, 900, 5000) * swell ** 3, 0.5)
write("wind", noise(LONG, 120, 520) * (0.5 + 0.4 * np.sin(2 * np.pi * t * 2 / LONG)) + 0.25 * noise(LONG, 700, 2500) * (0.5 + 0.5 * np.sin(2 * np.pi * t * 5 / LONG + 1)), 0.4)

for k in range(3):  # Feet in grass.
    t = time(0.16)
    write(f"step_{k}", noise(0.16, 700 + 300 * k, 5200) * np.exp(-t * 42) * np.minimum(t / 0.006, 1) + 0.6 * np.sin(2 * np.pi * (95 + 12 * k) * t) * np.exp(-t * 60), 0.5)
t = time(0.24)
write("hop", np.sin(2 * np.pi * np.cumsum(330 + 900 * t) / RATE) * np.exp(-t * 15) * np.minimum(t / 0.01, 1) * 0.5 + noise(0.24, 500, 3000) * np.exp(-t * 26), 0.4)
t = time(0.3)
write("land", noise(0.3, 60, 1500) * np.exp(-t * 26) + np.sin(2 * np.pi * 70 * t) * np.exp(-t * 22), 0.6)
t = time(0.13)
write("wing", noise(0.13, 250, 2400) * np.sin(np.pi * t / 0.13) ** 2, 0.35)

# The tortoise gets up: earth that tears, a groan of stone, and a breath as long as the sleep was.
t = time(6.0)
shape = np.minimum(t / 0.8, 1) * np.clip((6 - t) / 1.6, 0, 1)
crackle = np.zeros(len(t))
for at in rng.integers(0, len(t) - 2400, 130):
    crackle[at:at + 2400] += noise(0.1, 300, 4200) * np.exp(-time(0.1) * rng.uniform(30, 90)) * rng.uniform(0.3, 1.6) * shape[at]
groan = sum(np.sin(2 * np.pi * np.cumsum((38 + 15 * np.sin(t * 0.9) + 1.2 * np.sin(t * 23)) * k) / RATE) / k for k in (1, 2, 3, 5))
write("rise", noise(6.0, 25, 130) * 3.0 * shape + crackle + 0.35 * groan * shape, 0.9)
t = time(3.4)
throat = sum(np.sin(2 * np.pi * np.cumsum((73.4 - 9 * np.clip(t - 1.6, 0, 2)) * k * (1 + 0.004 * np.sin(29 * t))) / RATE) * a for k, a in ((1, 1), (2, 0.8), (3, 0.5), (4, 0.42), (5, 0.2), (7, 0.1)))
write("call", room(np.concatenate([throat * np.minimum(t / 0.5, 1) * np.clip((3.4 - t) / 1.4, 0, 1) ** 1.3, np.zeros(RATE * 2)]), 3.2, 0.7), 0.85)
t = time(1.1)
write("tread", noise(1.1, 25, 160) * np.exp(-t * 6) * 2 + np.sin(2 * np.pi * 42 * t * np.exp(-t * 0.6)) * np.exp(-t * 5), 0.7)

# A small light rings: a glass rod, its tone the song's own D.
t = time(1.6)
write("chime", np.minimum(t / 0.002, 1) * sum(a * np.exp(-t * d) * np.sin(2 * np.pi * 587.33 * k * t) for k, a, d in ((1, 1, 3.2), (2.76, 0.35, 6), (5.4, 0.16, 11), (1.003, 0.5, 3.0))), 0.45)
# The giants' lines and the lamp: a chord that opens.
t = time(5.0)
write("opens", room(sum(np.minimum(np.maximum(t - 0.18 * n, 0) / 0.5, 1) * np.clip((5 - t) / 2.5, 0, 1) * np.sin(2 * np.pi * note(name) * t + n) for n, name in enumerate(("D3", "A3", "D4", "F#4", "A4", "E5"))), 3.0, 0.5), 0.5)
