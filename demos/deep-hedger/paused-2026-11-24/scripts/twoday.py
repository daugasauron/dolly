"""twoday.py CAPTURE [EXPIRY]: one expiry's out-of-the-money contracts, market against model, in volatility and in the market's band."""
import math, sys, statistics as st
sys.argv, keep = [sys.argv[0], sys.argv[1]], sys.argv
import importlib.util, io, contextlib
spec = importlib.util.spec_from_file_location("smile", __file__.replace("twoday.py", "smile.py"))
m = importlib.util.module_from_spec(spec)
with contextlib.redirect_stdout(io.StringIO()): spec.loader.exec_module(m)
e = int(keep[2]) if len(keep) > 2 else 0
years = m.days[e] / 252
print("strike/F side | market bid ask (vol %) | model bid ask (vol %) | model middle in the band | market spread, model's, in price bp of F")
for i, c in enumerate(m.chain):
    k, ex, call, bid, ask = c[:5]
    if int(ex) != e or (k >= 1) != (call > 0): continue
    q = [st.mean(r["quote"][i][j] for r in m.last) for j in range(2)]
    charge = st.mean(r["quote"][i][-3 + m.kind] for r in m.last)
    mb, ma = q[0] - charge, q[1] + charge
    iv = lambda p: (lambda v: "  -  " if v is None else "%5.1f" % (100 * v))(m.implied(p, k, call, years))
    print("%.3f %s | %s %s | %s %s | %+.2f | %5.1f %5.1f" % (k, "call" if call > 0 else "put ", iv(bid), iv(ask), iv(mb), iv(ma), ((mb + ma) / 2 - bid) / (ask - bid), 1e4 * (ask - bid), 1e4 * (ma - mb)))
