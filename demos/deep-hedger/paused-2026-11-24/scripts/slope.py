"""slope.py NAME...: one line a capture for the owner's question 4."""
import sys, re
E='/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/'
for c in sys.argv[1:]:
    rows={}
    for l in open(E+'capture-%s/fit.out'%c):
        if l.startswith('DH forward'):
            p=l.split(); rows.setdefault(int(p[2]),[]).append([float(x) for x in p[3:]])
    sk=[sum(x[3] for x in rows[i][-20:])/20 for i in sorted(rows)]; ku=[sum(x[4] for x in rows[i][-20:])/20 for i in sorted(rows)]
    a=open(E+'analyse-%s.log'%c).read().split('\n')
    allrow=[l for l in a if l.startswith('all ')]; outrow=[l for l in a if l.startswith('out all')]; far=[l for l in a if l.startswith('out far')]
    calls=[l for l in a if l.strip().startswith('calls:')][0].split(); puts=[l for l in a if l.strip().startswith('puts:')][0].split()
    sm=open(E+'smile-%s.log'%c).read().split('\n')
    def smile(d):
        l=[x for x in sm if x.strip().startswith('%d d'%d)][0]
        return l.split('|')[2].strip()
    print(c)
    print('  loss all %s OTM %s far %s | inside %s | day skew %.2f to %.2f, kurt %.1f to %.1f | fly mkt/model 21d: %s; 30d: %s; 41d: %s | far calls %s far puts %s (mid offset %s, %s)'%(
        allrow[1].split()[-1], outrow[1].split()[-1], far[1].split()[-1], allrow[0].split()[4], max(sk), min(sk), min(ku), max(ku), smile(21), smile(30), smile(41), calls[-1], puts[-1], calls[2], puts[2]))
