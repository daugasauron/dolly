#!/usr/bin/env python3
"""Two fits of the same quotes with the same settings and seed (capture-1 and the first 1,000 iterations of
capture-long): how far their picks and gains differ, beside the stated noise. twofits.py DIR1 DIR2"""
import math, sys, statistics as st
spot, paths = 349.17, 1024
def load(folder, upto=1000):
    lines = open(f"{folder}/chain.txt").read().split("\n")
    lines = [l for l in lines if not l.startswith(("state", "calm"))]
    chain = [[float(x) for x in l.split()] for l in lines[2:] if l.strip()]
    reports, r = [], None
    for line in open(f"{folder}/fit.out"):
        if line.startswith("DH iteration"): r = {"iteration": int(line.split()[2]), "quote": {}}
        elif line.startswith("DH quote") and r is not None:
            f = line.split(); r["quote"][int(f[2])] = [float(x) for x in f[3:]]
        elif line.startswith("DH end") and r and r["quote"]:
            if r["iteration"] <= upto: reports.append(r)
            r = None
    return chain, reports
def gains(chain, r):
    out = {}
    for i, (k, e, call, bid, ask) in enumerate(chain):
        if (k >= 1) != (call > 0): continue
        q = r["quote"][i]
        out[(i, "sell")] = ((bid - q[1]) * spot, q[4] * spot / math.sqrt(20 * paths))
        out[(i, "buy")] = ((q[0] - ask) * spot, q[5] * spot / math.sqrt(20 * paths))
    return out
(chain, a), (_, b) = load(sys.argv[1]), load(sys.argv[2])
print(f"reports to iteration 1000: {len(a)} and {len(b)}; the same chain: {chain == _}")
ga, gb = [gains(chain, r) for r in a[-10:]], [gains(chain, r) for r in b[-10:]]
mean = lambda g, key: st.mean(x[key][0] for x in g)
picks_a = {k for k in ga[-1] if ga[-1][k][0] > 0}; picks_b = {k for k in gb[-1] if gb[-1][k][0] > 0}
print(f"picks at the last report: {len(picks_a)} and {len(picks_b)}, in both {len(picks_a & picks_b)}")
ratios, within = [], []
for key in sorted(picks_a | picks_b):
    k, e, call, bid, ask = chain[key[0]]
    noise = ga[-1][key][1]
    da, db = mean(ga, key), mean(gb, key)
    sa = st.pstdev(x[key][0] for x in ga)
    ratios.append(abs(da - db) / noise); within.append(sa / noise)
    print(f"  {key[1]:4} {k * spot:6.1f} {'call' if call > 0 else 'put '} expiry {int(e)}: gain, mean of the last ten reports {da:+.3f} and {db:+.3f}; last report {ga[-1][key][0]:+.3f} and {gb[-1][key][0]:+.3f}; "
          f"stated noise {noise:.3f}; deviation over one fit's ten reports {sa:.3f}")
print(f"between the two fits, |difference of ten-report means| over the stated noise: median {st.median(ratios):.1f}, largest {max(ratios):.1f}")
print(f"within a fit, a gain's deviation over ten reports over the stated noise: median {st.median(within):.1f}")
