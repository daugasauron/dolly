#!/usr/bin/env python3
"""What a captured fit says, for the trader's doubts: analyse.py CAPTURE_DIR [SPOT]
Reads chain.txt (as dh-gui wrote it) and fit.out (dh-fit's reports)."""
import math, sys, statistics as st
from collections import defaultdict

folder = sys.argv[1]
spot = float(sys.argv[2]) if len(sys.argv) > 2 else 349.17
lines = open(f"{folder}/chain.txt").read().split("\n")
lines = [l for l in lines if not l.startswith(("state", "calm"))]
days = [int(x) for x in lines[1].split()[1:]]
chain = [[float(x) for x in l.split()] for l in lines[2:] if l.strip()]  # strike/F, expiry, call, bid, ask
paths = int(sys.argv[3]) if len(sys.argv) > 3 else 1024

reports, report = [], None
for line in open(f"{folder}/fit.out"):
    if not line.startswith("DH "): continue
    f = line.split()
    kind = f[1]
    if kind == "iteration":
        report = {"iteration": int(f[2]), "loss": float(f[4]), "quote": {}, "forward": {}, "hedge": defaultdict(list), "closure": None,
                  "state": [float(f[f.index(word) + 1]) for word in ("keep", "swing", "lean")]}
    elif report is None: continue
    elif kind == "quote": report["quote"][int(f[2])] = [float(x) for x in f[3:]]
    elif kind == "forward": report["forward"][int(f[2])] = [float(x) for x in f[3:]]
    elif kind == "closure": report["closure"] = [float(x) for x in f[2:]]
    elif kind == "hedge": report["hedge"][int(f[3])].append([float(x) for x in f[4:]])
    elif kind == "end" and report["quote"]: reports.append(report)

def cdf(x): return 0.5 * math.erfc(-x / math.sqrt(2))
def black(vol, k, call, years):
    s = vol * math.sqrt(years); d1 = -math.log(k) / s + s / 2
    return cdf(d1) - k * cdf(d1 - s) if call > 0 else k * cdf(s - d1) - cdf(-d1)
def implied(price, k, call, years):
    lo, hi = 1e-4, 5
    for _ in range(60):
        mid = (lo + hi) / 2
        if black(mid, k, call, years) > price: hi = mid
        else: lo = mid
    return (lo + hi) / 2
def delta(vol, k, call, years):
    s = vol * math.sqrt(years)
    return cdf(-math.log(k) / s + s / 2) - (0 if call > 0 else 1)

def nearest(r):
    c, n = r["closure"], len(days)
    return min(range(3), key=lambda k: c[k * (2 + n) + 1])
def to_expiry(r):
    out, variance, before = [], 0, 0
    for e, d in enumerate(days):
        variance += (d - before) * r["forward"][e][2] ** 2; before = d; out.append(math.sqrt(variance))
    return out
def classes(r):
    """Each contract: out of the money or in, and near (within 1.5 deviations of the forward) or far."""
    width = to_expiry(r)
    return [("out" if (k >= 1) == (call > 0) else "in", "near" if abs(math.log(k)) <= 1.5 * width[int(e)] else "far") for k, e, call, bid, ask in chain]

print(f"{len(reports)} reports, iterations {reports[0]['iteration']} to {reports[-1]['iteration']}; loss {reports[0]['loss']:.3f} to {reports[-1]['loss']:.3f}")
last = reports[-10:]
keep, swing, lean = (st.mean(r["state"][n] for r in reports[-10:]) for n in range(3))
after = lambda e: 100 * (math.exp(swing * (abs(e) - 0.7978846) + lean * e) - 1)
print(f"the state, last ten reports: keeps {keep:.3f} a day (half gone in {math.log(0.5) / math.log(keep):.1f} days), swing {swing:+.3f}, lean {lean:+.3f}: "
      f"the next day's volatility {after(-2):+.0f}% after a fall of two units, {after(2):+.0f}% after a rise; loss, mean of the last ten reports {st.mean(r['loss'] for r in reports[-10:]):.3f}")
print(f"\nMeans over the last {len(last)} reports (iterations {last[0]['iteration']} to {last[-1]['iteration']}), by where the contract is:")
print(f"{'':12}{'n':>4} {'both b-e in':>12} {'b-e in':>7} {'quotes in':>10} {'bid<mkt bid':>12} {'ask>mkt ask':>12} {'bid>mkt ask':>12} {'ask<mkt bid':>12} {'mkt spread $':>13} {'model spread $':>15} {'median ratio':>13} {'b-e gap/mkt':>12} {'risk left':>10}")
groups = defaultdict(lambda: defaultdict(list))
for r in last:
    kind, cls = nearest(r), classes(r)
    for i, (k, e, call, bid, ask) in enumerate(chain):
        q = r["quote"][i]
        mbid, mask = q[0] - q[11 + kind], q[1] + q[11 + kind]
        row = {"be": (bid <= q[0] <= ask) + (bid <= q[1] <= ask), "both": bid <= q[0] <= ask and bid <= q[1] <= ask, "in": (bid <= mbid <= ask) + (bid <= mask <= ask),
               "bidlow": mbid < bid, "askhigh": mask > ask, "bidhigh": mbid > ask, "asklow": mask < bid,
               "market": (ask - bid) * spot, "model": (mask - mbid) * spot, "ratio": (mask - mbid) / (ask - bid), "gap": (q[1] - q[0]) / (ask - bid),
               "left": (q[4] + q[5]) / (2 * q[7]) if q[7] > 0 else float("nan")}
        for name in (" ".join(cls[i]), cls[i][0] + " all", "all"):
            for key, value in row.items(): groups[name][key].append(value)
for name in ("out near", "out far", "out all", "in near", "in far", "in all", "all"):
    g = groups[name]
    if not g: continue
    n = len(g["be"]) // len(last)
    mean = lambda key: st.mean(g[key])
    print(f"{name:12}{n:4d} {100 * mean('both'):11.0f}% {50 * mean('be'):6.0f}% {50 * mean('in'):9.0f}% {100 * mean('bidlow'):11.0f}% {100 * mean('askhigh'):11.0f}% {100 * mean('bidhigh'):11.0f}% {100 * mean('asklow'):11.0f}% "
          f"{mean('market'):13.3f} {mean('model'):15.3f} {st.median(g['ratio']):13.2f} {st.median(g['gap']):12.3f} {100 * st.median([x for x in g['left'] if x == x]):9.0f}%")

# How far the model's bids and asks lie outside the market's, in spreads (a spread counts as three ticks at least): what the loss is of.
tick = float(lines[0].split()[3])
def outside(price, bid, ask): return (price - ask if price > ask else price - bid if price < bid else 0) / max(ask - bid, 3 * tick)
def beyond(e): return e * e if abs(e) <= 1 else 2 * abs(e) - 1
print("\nThe model's bids and asks against the market's, in market spreads, over the last reports (the loss is the mean of the last column):")
print(f"{'':12}{'outside, mean':>14} {'of those outside, median':>25} {'bid error, mean':>16} {'ask error, mean':>16} {'loss a contract':>16}")
for name in ("out near", "out far", "out all", "in all", "all"):
    errors, bids, asks, losses = [], [], [], []
    for r in last:
        kind, cls = nearest(r), classes(r)
        for i, (k, e, call, bid, ask) in enumerate(chain):
            if name != "all" and name not in (" ".join(cls[i]), cls[i][0] + " all"): continue
            q = r["quote"][i]
            b, a = outside(q[0] - q[11 + kind], bid, ask), outside(q[1] + q[11 + kind], bid, ask)
            errors += [abs(b), abs(a)]; bids.append(b); asks.append(a); losses.append(beyond(a) + beyond(b))
    out = [x for x in errors if x > 0]
    print(f"{name:12}{st.mean(errors):14.3f} {st.median(out):25.3f} {st.mean(bids):+16.3f} {st.mean(asks):+16.3f} {st.mean(losses):16.3f}")

# Where the break-evens sit in the market's band: 0 at the bid, 1 at the ask.
print("\nWhere the model's middle of its two break-evens sits in the market's band (0 the bid, 0.5 the middle, 1 the ask), medians over the last reports:")
for name in ("out near", "out far", "in near", "in far"):
    spots = []
    for r in last:
        cls = classes(r)
        for i, (k, e, call, bid, ask) in enumerate(chain):
            if " ".join(cls[i]) == name: spots.append(((r["quote"][i][0] + r["quote"][i][1]) / 2 - bid) / (ask - bid))
    if spots: print(f"  {name:9} median {st.median(spots):+.2f}, quartiles {st.quantiles(spots, n=4)[0]:+.2f} to {st.quantiles(spots, n=4)[2]:+.2f}")

# Picks by report.
def picks(r):
    cls, found = classes(r), {}
    for i, (k, e, call, bid, ask) in enumerate(chain):
        if cls[i][0] != "out": continue
        q = r["quote"][i]
        if bid > q[1]: found[(i, "sell")] = ((bid - q[1]) * spot, q[4] * spot / math.sqrt(20 * paths))
        if ask < q[0]: found[(i, "buy")] = ((q[0] - ask) * spot, q[5] * spot / math.sqrt(20 * paths))
    return found
settled = reports[len(reports) // 2:]
counts = [len(picks(r)) for r in settled]
print(f"\nPicks a report over the fit's second half ({len(settled)} reports): {min(counts)} to {max(counts)}, median {st.median(counts)}")
changes = weak = 0
for before, after in zip(settled, settled[1:]):
    a, b = picks(before), picks(after)
    for key in set(a) ^ set(b):
        gain, noise = (a.get(key) or b.get(key))
        changes += 1; weak += gain < 2 * noise
print(f"  picks that came or went from one report to the next: {changes}, of which with a gain under twice its noise: {weak}")
always = [key for key in picks(settled[-1]) if all(key in picks(r) for r in settled[-10:])]
print(f"  picks of the last report that were picks in each of the last ten: {len(always)} of {len(picks(settled[-1]))}")
for key in always:
    k, e, call, bid, ask = chain[key[0]]
    gains = [picks(r)[key][0] for r in settled[-10:]]
    print(f"    {key[1]:4} expiry {int(e)} strike {k * spot:.1f}ish {'call' if call > 0 else 'put'}: gain {st.mean(gains):+.3f} (over the ten: {min(gains):+.3f} to {max(gains):+.3f}), noise {picks(settled[-1])[key][1]:.3f}")

# The hedge a contract starts with, by report.
print("\nThe holding the hedger starts with (day 0), over the reports that hedged the contract, beside the Black delta at the market's middle:")
starts = defaultdict(list)
for r in settled:
    for contract, rows in r["hedge"].items(): starts[contract].append(rows[0][0])
for contract, values in starts.items():
    k, e, call, bid, ask = chain[contract]
    years = days[int(e)] / 252
    vol = implied((bid + ask) / 2, k, call, years)
    print(f"  expiry {int(e)} ({days[int(e)]} days) strike/forward {k:.3f} {'call' if call > 0 else 'put'}: {len(values)} reports, mean {st.mean(values):+.3f}, "
          f"deviation {st.pstdev(values):.3f}, range {min(values):+.3f} to {max(values):+.3f}; Black {delta(vol, k, call, years):+.3f}")

# Far out of the money, by expiry: the bid's and the ask's errors in spreads, where the break-evens sit, the market's price.
print("\nOut of the money beyond 1.5 deviations, by expiry (last reports): n, bid error, ask error, break-evens' place in the band, median market middle $, the period's excess kurtosis")
for e, d in enumerate(days):
    bids, asks, spots, mids = [], [], [], []
    for r in last:
        kind, cls = nearest(r), classes(r)
        for i, (k, ex, call, bid, ask) in enumerate(chain):
            if int(ex) != e or cls[i] != ("out", "far"): continue
            q = r["quote"][i]
            bids.append(outside(q[0] - q[11 + kind], bid, ask)); asks.append(outside(q[1] + q[11 + kind], bid, ask))
            spots.append(((q[0] + q[1]) / 2 - bid) / (ask - bid)); mids.append((bid + ask) / 2 * spot)
    if bids: print(f"  expiry {e} ({d:2d} days): {len(bids) // len(last):2d}  {st.mean(bids):+.3f}  {st.mean(asks):+.3f}  {st.median(spots):+.2f}  {st.median(mids):.3f}  {last[-1]['forward'][e][4]:.1f}")
print("The same split for calls and puts:")
for sign, word in ((1, "calls"), (-1, "puts")):
    bids, asks, spots = [], [], []
    for r in last:
        kind, cls = nearest(r), classes(r)
        for i, (k, ex, call, bid, ask) in enumerate(chain):
            if call != sign or cls[i] != ("out", "far"): continue
            q = r["quote"][i]
            bids.append(outside(q[0] - q[11 + kind], bid, ask)); asks.append(outside(q[1] + q[11 + kind], bid, ask)); spots.append(((q[0] + q[1]) / 2 - bid) / (ask - bid))
    if bids: print(f"  {word}: {len(bids) // len(last):2d}  {st.mean(bids):+.3f}  {st.mean(asks):+.3f}  {st.median(spots):+.2f}")

# What a pick is, counted: a pick is an out-of-the-money contract whose market bid is over the break-even to
# sell or whose ask is under the break-even to buy, that is, whose break-even lies outside the market's band.
print("\nPicks against the fit's misses, over the last reports:")
total = miss = whole = 0; left_pick, left_rest, gain_over_spread = [], [], []
for r in last:
    kind, cls, found = nearest(r), classes(r), picks(r)
    for i, (k, e, call, bid, ask) in enumerate(chain):
        if cls[i][0] != "out": continue
        q = r["quote"][i]
        outside_band = not (bid <= q[0] <= ask) or not (bid <= q[1] <= ask)
        picked = (i, "sell") in found or (i, "buy") in found
        miss += outside_band; total += picked
        left = (q[4] + q[5]) / (2 * q[7]) if q[7] > 0 else float("nan")
        (left_pick if picked else left_rest).append(left)
        if picked:
            mbid, mask = q[0] - q[11 + kind], q[1] + q[11 + kind]
            whole += mask < bid or mbid > ask
            gain_over_spread.append((found.get((i, "sell")) or found.get((i, "buy")))[0] / spot / (ask - bid))
n = len(last)
print(f"  picks a report {total / n:.1f}; out-of-the-money contracts with a break-even outside the market's bid and ask {miss / n:.1f}")
print(f"  picks whose whole model quote is outside the market's (inside: neither, on the far side) {whole / n:.1f}")
print(f"  a pick's gain as a share of the market's spread: median {st.median(gain_over_spread):.2f}")
print(f"  risk left, median: picks {100 * st.median(left_pick):.0f}%, the other out-of-the-money contracts {100 * st.median([x for x in left_rest if x == x]):.0f}%")
print("  the picks of the last report: strike/forward, days, type, market bid and ask $, break-evens $, gain $, risk left")
r = last[-1]
for (i, side), (gain, noise) in sorted(picks(r).items(), key=lambda item: -item[1][0] / item[1][1]):
    k, e, call, bid, ask = chain[i]; q = r["quote"][i]
    print(f"    {side:4} {k:.3f} {days[int(e)]:2d} {'call' if call > 0 else 'put '} {bid * spot:.2f} {ask * spot:.2f}  {q[0] * spot:.3f} {q[1] * spot:.3f}  {gain:+.3f} (noise {noise:.3f})  {100 * (q[4] + q[5]) / (2 * q[7]):.0f}%")
