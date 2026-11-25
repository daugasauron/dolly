#!/usr/bin/env python3
"""clustering.py NAME=HISTORY.json ...: does the volatility state's equation, its numbers read off the stock's own days
by likelihood (as dh-gui does), give back how that stock's volatility clusters? For each name: the numbers, then the
clustering's moments of the days as they were against the same moments of 40 histories of the same length drawn from
the fitted equation (Student days of the fitted degrees of freedom): their mean and the 5th to 95th percentile.
Pure Python (no numpy on the host); outside git."""
import json, math, random, statistics as st, sys

MEAN_SIZE = 0.7978846


def closes_of(path):
    given, closes = json.load(open(path))['c'], []
    for i, close in enumerate(given):  # dh-gui's rule: a close a quarter away from both its neighbours is a bad print
        if 0 < i < len(given) - 1 and abs(math.log(close / closes[-1])) > 0.25 and abs(math.log(close / given[i + 1])) > 0.25: continue
        closes.append(close)
    return closes


def unlikelihood(moved, at):
    keep = 1 / (1 + math.exp(-at[0])); swing, lean = at[1], at[2]; level = math.exp(at[3]); tails = 2 + math.exp(at[4])
    state = total = 0.0; half = (tails + 1) / 2; scale = tails - 2
    for move in moved:
        e = move / (level * math.exp(state))
        total += state + half * math.log(1 + e * e / scale)
        state = max(-3.0, min(3.0, keep * state + swing * (abs(e) - MEAN_SIZE) + lean * e))
    return total + len(moved) * (at[3] + math.lgamma(tails / 2) - math.lgamma((tails + 1) / 2) + 0.5 * math.log(math.pi * (tails - 2)))


def estimate(moved):
    """dh-gui's Nelder and Mead: the same start, steps and stop."""
    n = 5
    squares = sum(m * m for m in moved)
    points, values = [], []
    for i in range(n + 1):
        start = [3.5, 0.1, 0.0, 0.5 * math.log(squares / len(moved)), 1.5]
        if i < n: start[i] += 0.3
        points.append(start); values.append(unlikelihood(moved, start))
    for _ in range(2000):
        order = sorted(range(n + 1), key=lambda i: values[i])
        best, worst = order[0], order[n]
        if values[worst] - values[best] < 1e-7: break
        centre = [sum(points[order[i]][j] for i in range(n)) / n for j in range(n)]
        tried = [2 * centre[j] - points[worst][j] for j in range(n)]
        further = [3 * centre[j] - 2 * points[worst][j] for j in range(n)]
        value = unlikelihood(moved, tried)
        if value < values[best]:
            beyond = unlikelihood(moved, further)
            if beyond < value: tried, value = further, beyond
        elif value >= values[order[n - 1]]:
            tried = [(centre[j] + points[worst][j]) / 2 for j in range(n)]
            value = unlikelihood(moved, tried)
            if value >= values[worst]:
                for i in order[1:]:
                    points[i] = [(points[best][j] + points[i][j]) / 2 for j in range(n)]
                    values[i] = unlikelihood(moved, points[i])
                continue
        points[worst], values[worst] = tried, value
    at = points[min(range(n + 1), key=lambda i: values[i])]
    return 1 / (1 + math.exp(-at[0])), at[1], at[2], math.exp(at[3]), 2 + math.exp(at[4])


def acf(xs, lag):
    m = st.mean(xs); v = sum((x - m) ** 2 for x in xs)
    return sum((xs[i] - m) * (xs[i + lag] - m) for i in range(len(xs) - lag)) / v


def corr(xs, ys):
    mx, my = st.mean(xs), st.mean(ys)
    return sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / math.sqrt(sum((x - mx) ** 2 for x in xs) * sum((y - my) ** 2 for y in ys))


def after_large(moved):
    """dh-gui's Stock tab: after a fall (0) or a rise (1) of more than two deviations of the 20 days before, the size of
    the move 5 days later over the mean size of those 20 days."""
    later = [[], []]
    for t in range(20, len(moved) - 5):
        window = moved[t - 20:t]
        dev = math.sqrt(st.mean(x * x for x in window)); size = st.mean(abs(x) for x in window)
        if abs(moved[t]) > 2 * dev: later[moved[t] > 0].append(abs(moved[t + 5]) / size)
    return [st.mean(x) if x else float('nan') for x in later]


def measures(moved):
    size = [abs(x) for x in moved]
    m = st.mean(moved); d = [x - m for x in moved]; v = st.mean(x * x for x in d)
    return {
        "|r| acf 1": acf(size, 1), "|r| acf 5": acf(size, 5), "|r| acf 20": acf(size, 20), "|r| acf 60": acf(size, 60),
        "leverage 1": corr(moved[:-1], size[1:]), "leverage 1-10": sum(corr(moved[:-k], size[k:]) for k in range(1, 11)),
        "skewness": st.mean(x ** 3 for x in d) / v ** 1.5, "excess kurtosis": st.mean(x ** 4 for x in d) / v ** 2 - 3,
        "5 days after a fall": after_large(moved)[0], "5 days after a rise": after_large(moved)[1],
    }


def simulate(n, keep, swing, lean, level, tails, rng):
    unit = math.sqrt((tails - 2) / tails); state = 0.0; out = []
    for _ in range(n):
        e = rng.gauss(0, 1) / math.sqrt(rng.gammavariate(tails / 2, 2) / tails) * unit
        out.append(level * math.exp(state) * e)
        state = max(-3.0, min(3.0, keep * state + swing * (abs(e) - MEAN_SIZE) + lean * e))
    return out


def main():
    rng = random.Random(20261124)
    for arg in sys.argv[1:]:
        name, path = arg.split("=", 1)
        closes = closes_of(path)
        moved = [math.log(b / a) for a, b in zip(closes, closes[1:])]
        mean = st.mean(moved); moved = [x - mean for x in moved]
        keep, swing, lean, level, tails = estimate(moved)
        own = measures(moved)
        drawn = [measures(simulate(len(moved), keep, swing, lean, level, tails, rng)) for _ in range(40)]
        print(f"{name}: {len(moved)} days; keep {keep:.3f} (half gone in {math.log(.5) / math.log(keep):.0f} days), swing {swing:.3f}, lean {lean:+.3f}, "
              f"a usual day {100 * level:.2f}%, {tails:.1f} degrees of freedom", flush=True)
        for key, value in own.items():
            xs = sorted(d[key] for d in drawn if d[key] == d[key])
            lo, hi = xs[int(0.05 * len(xs))], xs[int(0.95 * len(xs)) - 1]
            print(f"  {key:22} own {value:+7.3f}   drawn {st.mean(xs):+7.3f} ({lo:+.3f} to {hi:+.3f}){'' if lo <= value <= hi else '   OUTSIDE'}", flush=True)


if __name__ == "__main__": main()
