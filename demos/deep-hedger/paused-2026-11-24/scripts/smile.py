#!/usr/bin/env python3
"""The smile's level, slope and curvature by expiry, the market's against the model's, from a captured fit:
smile.py CAPTURE_DIR. At-the-money volatility, risk reversal (25-delta put less 25-delta call) and butterfly
(their mean less the at-the-money), each for the bid's curve and the ask's, from out-of-the-money contracts."""
import math, sys, statistics as st
folder = sys.argv[1]
lines = open(f"{folder}/chain.txt").read().split("\n")
lines = [l for l in lines if not l.startswith(("state", "calm"))]
days = [int(x) for x in lines[1].split()[1:]]
chain = [[float(x) for x in l.split()] for l in lines[2:] if l.strip()]
reports, r = [], None
for line in open(f"{folder}/fit.out"):
    f = line.split()
    if line.startswith("DH iteration"): r = {"quote": {}, "closure": None, "forward": {}}
    elif r is None: continue
    elif line.startswith("DH quote"): r["quote"][int(f[2])] = [float(x) for x in f[3:]]
    elif line.startswith("DH closure"): r["closure"] = [float(x) for x in f[2:]]
    elif line.startswith("DH forward"): r["forward"][int(f[2])] = [float(x) for x in f[3:]]
    elif line.startswith("DH end") and r["quote"]: reports.append(r); r = None
last = reports[-10:]
def cdf(x): return 0.5 * math.erfc(-x / math.sqrt(2))
def black(vol, k, call, years):
    s = vol * math.sqrt(years); d1 = -math.log(k) / s + s / 2
    return cdf(d1) - k * cdf(d1 - s) if call > 0 else k * cdf(s - d1) - cdf(-d1)
def implied(price, k, call, years):
    if price <= max(call * (1 - k), 0) + 1e-9: return None
    lo, hi = 1e-4, 5
    for _ in range(60):
        mid = (lo + hi) / 2
        if black(mid, k, call, years) > price: hi = mid
        else: lo = mid
    return (lo + hi) / 2
def delta(vol, k, years):
    s = vol * math.sqrt(years)
    return cdf(-math.log(k) / s + s / 2)  # a call's; a put's is this less one
def at(curve, x):
    """The curve's volatility at log-moneyness x, between its two neighbours."""
    for (x0, v0), (x1, v1) in zip(curve, curve[1:]):
        if x0 <= x <= x1: return v0 + (v1 - v0) * (x - x0) / (x1 - x0)
    return None
WINGS = (0.75, 0.25)
def measures(curve, years):
    """At the money, and at the strikes where a call's delta is 0.25 and 0.75 (a put's -0.25)."""
    if len(curve) < 4: return None
    atm = at(curve, 0)
    wings = []
    for target in WINGS:
        found = None
        for (x0, v0), (x1, v1) in zip(curve, curve[1:]):
            d0, d1 = delta(v0, math.exp(x0), years), delta(v1, math.exp(x1), years)
            if (d0 - target) * (d1 - target) <= 0 and d0 != d1:
                w = (d0 - target) / (d0 - d1); found = v0 + (v1 - v0) * w
        wings.append(found)
    if atm is None or None in wings: return None
    return atm, wings[0] - wings[1], (wings[0] + wings[1]) / 2 - atm
if len(sys.argv) > 2: WINGS = (1 - float(sys.argv[2]), float(sys.argv[2]))
kind = min(range(3), key=lambda k: st.mean(r["closure"][k * (2 + len(days)) + 1] for r in last))
print("volatility in percent: at the money; risk reversal (25-delta put less call); butterfly. Each as bid's curve / ask's curve.")
print(f"{'expiry':>8} {'market atm':>14} {'model atm':>14} | {'market rr':>14} {'model rr':>14} | {'market fly':>14} {'model fly':>14} | model break-evens: atm, rr, fly")
for e, d in enumerate(days):
    years = d / 252
    curves = {name: [] for name in ("market bid", "market ask", "model bid", "model ask", "even")}
    for i, (k, ex, call, bid, ask) in enumerate(chain):
        if int(ex) != e or (k >= 1) != (call > 0): continue
        q = [st.mean(r["quote"][i][n] for r in last) for n in range(14)]
        for name, price in (("market bid", bid), ("market ask", ask), ("model bid", q[0] - q[11 + kind]), ("model ask", q[1] + q[11 + kind]), ("even", (q[0] + q[1]) / 2)):
            vol = implied(price, k, call, years)
            if vol: curves[name].append((math.log(k), vol))
    m = {name: measures(sorted(curve), years) for name, curve in curves.items()}
    def pair(a, b, n):
        return "      -       " if not m[a] or not m[b] else f"{100 * m[a][n]:6.1f}/{100 * m[b][n]:6.1f} "
    even = "-" if not m["even"] else f"{100 * m['even'][0]:.1f}, {100 * m['even'][1]:+.1f}, {100 * m['even'][2]:+.1f}"
    print(f"{d:5d} d  {pair('market bid', 'market ask', 0)} {pair('model bid', 'model ask', 0)} | {pair('market bid', 'market ask', 1)} {pair('model bid', 'model ask', 1)} | "
          f"{pair('market bid', 'market ask', 2)} {pair('model bid', 'model ask', 2)} | {even}")
print("\nThe law's days by period, last report: deviation a year %, skewness, excess kurtosis, clustering")
for e, d in enumerate(days):
    f = last[-1]["forward"][e]
    print(f"{d:5d} d  {100 * f[2] * math.sqrt(252):5.1f}  {f[3]:+.2f}  {f[4]:5.1f}  {f[5]:.2f}")
