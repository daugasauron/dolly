"""yahoo-names.py RUN: the NAMES line ticker-runs3.sh takes for a Yahoo run's folder (folder:symbol:cost), the stock cost being
half the stock's own spread as its quote gave it in market hours, and half a tick over the price where that is less or
missing. Reads RUN/NAME/NOTE.txt and chain.json."""
import json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__)) + '/yahoo/'
run = sys.argv[1]
out = []
for name in sorted(os.listdir(HERE + run)):
    folder = HERE + run + '/' + name
    if not os.path.exists(folder + '/chain.json'): continue
    spot = json.load(open(folder + '/chain.json'))['underlyingPrice'][0]
    note = open(folder + '/NOTE.txt').read()
    found = re.search(r"bid ([0-9.]+) ask ([0-9.]+)", note)
    half_tick = 0.005 / spot * 1e4
    half_spread = (float(found[2]) - float(found[1])) / 2 / spot * 1e4 if found else 0
    out.append('%s:%s:%.2f' % (name, name, max(half_tick, half_spread)))
print(' '.join(out))
