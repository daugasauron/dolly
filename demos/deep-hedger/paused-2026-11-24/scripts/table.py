#!/usr/bin/env python3
"""table.py DATA TAG NAME... : the multi-name table, a column a name, each cell "as it is / B", from the captured
fits capture-TAG-NAME-base and capture-TAG-NAME-b (chain.txt as dh-gui wrote it, fit.out dh-fit's reports) and the
name's history DATA/NAME/history.json. Measures are means over the fit's last ten reports, as analyse.py and smile.py."""
import json, math, os, sys, statistics as st

HERE = os.path.dirname(os.path.abspath(__file__))
VARIANTS = os.environ.get("VARIANTS", "base,b").split(",")


def moments(xs):
    m = st.mean(xs); d = [x - m for x in xs]; v = st.mean(x * x for x in d)
    return st.mean(x ** 3 for x in d) / v ** 1.5, st.mean(x ** 4 for x in d) / v ** 2 - 3


def history_moments(path, keep, swing, lean, level):
    """The stock's own days: raw, and calmed by the state equation with the history's numbers (dh-gui's filter)."""
    given, closes = json.load(open(path))['c'], []
    for i, close in enumerate(given):  # dh-gui's rule: a close a quarter away from both its neighbours is a bad print
        if 0 < i < len(given) - 1 and abs(math.log(close / closes[-1])) > 0.25 and abs(math.log(close / given[i + 1])) > 0.25: continue
        closes.append(close)
    moved = [math.log(b / a) for a, b in zip(closes, closes[1:])]
    mean = st.mean(moved); moved = [m - mean for m in moved]
    state, calmed = 0.0, []
    for move in moved:
        e = move / (level * math.exp(state)); calmed.append(e * level)
        state = max(-3.0, min(3.0, keep * state + swing * (abs(e) - 0.7978846) + lean * e))
    return moments(moved), moments(calmed)


def load(folder):
    lines = open(f"{folder}/chain.txt").read().split("\n")
    cost, tick = float(lines[0].split()[1]), float(lines[0].split()[3])
    state = [float(x) for x in next(l for l in lines if l.startswith("state")).split()[1:]]
    rest = [l for l in lines if not l.startswith(("state", "calm"))]
    days = [int(x) for x in rest[1].split()[1:]]
    chain = [[float(x) for x in l.split()] for l in rest[2:] if l.strip()]
    reports, r, nodes = [], None, None
    for line in open(f"{folder}/fit.out"):
        f = line.split()
        if line.startswith("DH nodes"): nodes = [float(x) for x in f[2:]]
        if line.startswith("DH iteration"): r = {"iteration": int(f[2]), "loss": float(f[4]), "quote": {}, "closure": None, "forward": {}, "law": {}}
        elif r is None: continue
        elif line.startswith("DH law "): r["law"][int(f[2])] = [float(x) for x in f[3:]]
        elif line.startswith("DH quote"): r["quote"][int(f[2])] = [float(x) for x in f[3:]]
        elif line.startswith("DH closure"): r["closure"] = [float(x) for x in f[2:]]
        elif line.startswith("DH forward"): r["forward"][int(f[2])] = [float(x) for x in f[3:]]
        elif line.startswith("DH end") and r["quote"]: reports.append(r); r = None
    return dict(cost=cost, tick=tick, state=state, days=days, chain=chain, reports=reports, nodes=nodes)


def law_moments(weights, g):
    """A period's law of a shock, the state apart (a sum of hats on the nodes g): skewness, excess kurtosis (lawshape.py)."""
    m = [0.0] * 5
    for k, w in enumerate(weights):
        a, peak, b = g[k], g[k + 1], g[k + 2]
        for lo, hi in ((a, peak), (peak, b)):
            for j in range(20):
                x = lo + (hi - lo) * (j + .5) / 20; h = (x - a) / (peak - a) if x < peak else (b - x) / (b - peak)
                mass = w * h * (hi - lo) / 20 * 2 / (b - a)
                for n in range(5): m[n] += mass * x ** n
    mu = m[1] / m[0]; var = m[2] / m[0] - mu * mu
    skew = (m[3] / m[0] - 3 * mu * m[2] / m[0] + 2 * mu ** 3) / var ** 1.5
    kurt = (m[4] / m[0] - 4 * mu * m[3] / m[0] + 6 * mu * mu * m[2] / m[0] - 3 * mu ** 4) / var ** 2 - 3
    return skew, kurt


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
def call_delta(vol, k, years):
    s = vol * math.sqrt(years); return cdf(-math.log(k) / s + s / 2)
def at(curve, x):
    for (x0, v0), (x1, v1) in zip(curve, curve[1:]):
        if x0 <= x <= x1: return v0 + (v1 - v0) * (x - x0) / (x1 - x0)
    return None
def smile_measures(curve, years):
    """At the money, the 25-delta risk reversal (put less call) and butterfly, or None."""
    if len(curve) < 4: return None
    atm, wings = at(curve, 0), []
    for target in (0.75, 0.25):
        found = None
        for (x0, v0), (x1, v1) in zip(curve, curve[1:]):
            d0, d1 = call_delta(v0, math.exp(x0), years), call_delta(v1, math.exp(x1), years)
            if (d0 - target) * (d1 - target) <= 0 and d0 != d1: found = v0 + (v1 - v0) * (d0 - target) / (d0 - d1)
        wings.append(found)
    if atm is None or None in wings: return None
    return atm, wings[0] - wings[1], (wings[0] + wings[1]) / 2 - atm


def measure(fit, history):
    days, chain, last = fit["days"], fit["chain"], fit["reports"][-10:]
    n = len(days)
    kind = min(range(3), key=lambda k: st.mean(r["closure"][k * (2 + n) + 1] for r in last))
    def width(r):
        out, variance, before = [], 0, 0
        for e, d in enumerate(days):
            variance += (d - before) * r["forward"][e][2] ** 2; before = d; out.append(math.sqrt(variance))
        return out
    def outside(price, bid, ask): return (price - ask if price > ask else price - bid if price < bid else 0) / max(ask - bid, 3 * fit["tick"])
    def beyond(e): return e * e if abs(e) <= 1 else 2 * abs(e) - 1
    loss_all, loss_out, inside, far = [], [], [], {1: [], -1: []}
    for r in last:
        w = width(r)
        for i, (k, e, call, bid, ask) in enumerate(chain):
            q = r["quote"][i]
            mbid, mask = q[0] - q[11 + kind], q[1] + q[11 + kind]
            loss = beyond(outside(mbid, bid, ask)) + beyond(outside(mask, bid, ask))
            out = (k >= 1) == (call > 0)
            loss_all.append(loss)
            if out: loss_out.append(loss)
            inside += [bid <= mbid <= ask, bid <= mask <= ask]
            if out and abs(math.log(k)) > 1.5 * w[int(e)]: far[1 if call > 0 else -1].append(((q[0] + q[1]) / 2 - bid) / (ask - bid))
    rr, fly, atm = [], [], []
    for e, d in enumerate(days):
        years = d / 252
        curves = {name: [] for name in ("mbid", "mask", "bid", "ask")}
        for i, (k, ex, call, bid, ask) in enumerate(chain):
            if int(ex) != e or (k >= 1) != (call > 0): continue
            q = [st.mean(r["quote"][i][j] for r in last) for j in range(14)]
            for name, price in (("mbid", bid), ("mask", ask), ("bid", q[0] - q[11 + kind]), ("ask", q[1] + q[11 + kind])):
                vol = implied(price, k, call, years)
                if vol: curves[name].append((math.log(k), vol))
        m = {name: smile_measures(sorted(c), years) for name, c in curves.items()}
        if all(m.values()):
            centre = lambda a, b, j: 50 * (m[a][j] + m[b][j])
            atm.append(centre("bid", "ask", 0) - centre("mbid", "mask", 0))
            rr.append((d, centre("mbid", "mask", 1), centre("bid", "ask", 1)))
            fly.append((d, centre("mbid", "mask", 2), centre("bid", "ask", 2)))
    f = [[st.mean(r["forward"][e][j] for r in last) for j in range(6)] for e in range(n)]  # a period's day, ten reports' mean
    laws = [[st.mean(law_moments(r["law"][e], fit["nodes"])[j] for r in last) for j in range(2)] for e in range(n)]
    keep, swing, lean, level = fit["state"][:4]
    (raw_skew, raw_kurt), (calm_skew, calm_kurt) = history_moments(history, keep, swing, lean, level)
    closure = [st.mean(r["closure"][kind * (2 + n) + j] for r in last) for j in range(2 + n)]
    ratio = {True: [], False: []}  # the model's spread over the market's, out of the money and in it
    for r in last:
        for i, (k, e, call, bid, ask) in enumerate(chain):
            q = r["quote"][i]
            ratio[(k >= 1) == (call > 0)].append((q[1] + q[11 + kind] - q[0] + q[11 + kind]) / (ask - bid))
    return dict(iterations=fit["reports"][-1]["iteration"], contracts=len(chain), expiries=n, days=days,
                kind=kind, miss=closure[1], numbers=closure[2:],
                ratio_out=st.quantiles(ratio[True], n=4), ratio_in=st.median(ratio[False]) if ratio[False] else float("nan"),
                loss=st.mean(loss_all), loss_out=st.mean(loss_out), inside=100 * st.mean(inside),
                skew=(min(x[3] for x in f), max(x[3] for x in f)), kurt=(min(x[4] for x in f), max(x[4] for x in f)),
                law_skew=(min(x[0] for x in laws), max(x[0] for x in laws)), law_kurt=(min(x[1] for x in laws), max(x[1] for x in laws)),
                own=(calm_skew, calm_kurt, raw_skew, raw_kurt), state=fit["state"], cost=fit["cost"],
                rr=rr, fly=fly, atm=atm,
                far=tuple(st.median(far[s]) if far[s] else float("nan") for s in (1, -1)), farn=tuple(len(far[s]) // len(last) for s in (1, -1)))


def main():
    data, tag, names = sys.argv[1], sys.argv[2], sys.argv[3:]
    cols = {}
    for name in names:
        cells = {}
        for variant in VARIANTS:
            folder = f"{HERE}/capture-{tag}-{name}-{variant}"
            try: cells[variant] = measure(load(folder), f"{data}/{name}/history.json")
            except Exception as error: cells[variant] = None; print(f"<!-- {name} {variant}: {error!r} -->")
        cols[name] = cells
    def cell(name, show):
        out = [show(cols[name][v]) if cols[name][v] else "-" for v in VARIANTS]
        return " / ".join(out)
    def rng(a, b): return f"{a:+.1f} to {b:+.1f}"
    def gap(rows, short):
        """Model less market, in vol points: the shortest expiry and the mean over the rest."""
        if not rows: return "-"
        first = rows[0]; rest = rows[1:] or rows
        return f"{first[2] - first[1]:+.1f}, {st.mean(r[2] - r[1] for r in rest):+.1f}"
    lines = []
    head = "| | " + " | ".join(names) + " |"
    lines += [head, "|---" * (len(names) + 1) + "|"]
    any_cell = lambda name: next((cols[name][v] for v in VARIANTS if cols[name][v]), None)
    rows = [
        ("contracts, expiries (days)", lambda name: (lambda c: f"{c['contracts']}, {c['expiries']} ({c['days'][0]} to {c['days'][-1]})")(any_cell(name)) if any_cell(name) else "-"),
        ("stock cost, bp", lambda name: f"{1e4 * any_cell(name)['cost']:.2f}" if any_cell(name) else "-"),
        ("history: keep, swing, lean, a usual day % (degrees of freedom)", lambda name: (lambda s: f"{s[0]:.3f}, {s[1]:.3f}, {s[2]:+.3f}, {100 * s[3]:.2f}" + (f" ({s[4]:.1f})" if len(s) > 4 else "") + (f", a path starts at {math.exp(s[5]):.2f} of the usual volatility" if len(s) > 5 else ""))(max((cols[name][v] for v in VARIANTS if cols[name][v]), key=lambda c: len(c['state']))['state']) if any_cell(name) else "-"),
        ("the stock's own days calmed by the state: skewness, excess kurtosis (the days as they were)",lambda name: (lambda o: f"{o[0]:+.2f}, {o[1]:.1f} ({o[2]:+.2f}, {o[3]:.1f})")(any_cell(name)['own']) if any_cell(name) else "-"),
        ("iterations", lambda name: cell(name, lambda c: f"{c['iterations']}")),
        ("loss a contract, all", lambda name: cell(name, lambda c: f"{c['loss']:.3f}")),
        ("loss, out of the money", lambda name: cell(name, lambda c: f"{c['loss_out']:.3f}")),
        ("bids and asks inside the market's", lambda name: cell(name, lambda c: f"{c['inside']:.0f}%")),
        ("a shock's law by period, the state apart: skewness (against the calmed days')", lambda name: cell(name, lambda c: rng(*c['law_skew']))),
        ("the same: excess kurtosis", lambda name: cell(name, lambda c: rng(*c['law_kurt']))),
        ("the paths' days by period, the state in: skewness (against the days as they were)", lambda name: cell(name, lambda c: rng(*c['skew']))),
        ("the same: excess kurtosis", lambda name: cell(name, lambda c: rng(*c['kurt']))),
        ("at the money, model less market, vol points: mean over expiries", lambda name: cell(name, lambda c: f"{st.mean(c['atm']):+.1f}" if c['atm'] else "-")),
        ("25-delta risk reversal, model less market: shortest expiry, mean of the rest", lambda name: cell(name, lambda c: gap(c['rr'], True))),
        ("25-delta butterfly, model less market: shortest expiry, mean of the rest", lambda name: cell(name, lambda c: gap(c['fly'], True))),
        ("market's 25-delta risk reversal and butterfly, shortest and longest expiry", lambda name: (lambda c: f"{c['rr'][0][1]:.1f}, {c['fly'][0][1]:.1f}; {c['rr'][-1][1]:.1f}, {c['fly'][-1][1]:.1f}" if c['rr'] else "-")(any_cell(name)) if any_cell(name) else "-"),
        ("far calls / far puts: model's middle in the market's band (0 bid, 1 ask)", lambda name: cell(name, lambda c: f"{c['far'][0]:+.2f}/{c['far'][1]:+.2f}")),
        ("model's spread over the market's, out of the money: median (quartiles); in the money: median", lambda name: cell(name, lambda c: f"{c['ratio_out'][1]:.2f} ({c['ratio_out'][0]:.2f} to {c['ratio_out'][2]:.2f}); {c['ratio_in']:.2f}")),
        ("the nearest closure; its miss (log half-spreads: quartile range and median's size); an expiry's number, least to most", lambda name: cell(name, lambda c: f"{c['kind'] + 1}; {c['miss']:.2f}; {min(c['numbers']):.3g} to {max(c['numbers']):.3g}")),
    ]
    for label, show in rows:
        lines.append(f"| {label} | " + " | ".join(show(name) for name in names) + " |")
    print("\n".join(lines))


main()
