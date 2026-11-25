"""needles.py CAPTURE...: per period of the last report, the largest kernel weight over the mean of its two neighbours, and the state."""
import sys
for c in sys.argv[1:]:
    laws={}; last=''
    for l in open(c+'/fit.out'):
        if l.startswith('DH law '):
            p=l.split(); laws[int(p[2])]=[float(x) for x in p[3:]]
        if l.startswith('DH iteration'): last=l
    out=[]
    for i in sorted(laws):
        w=laws[i]; k=max(range(1,len(w)-1), key=lambda k: w[k]/((w[k-1]+w[k+1])/2+1e-9) if w[k]>0.02 else 0)
        out.append('%d:%.2f@%d(x%.1f)'%(i,w[k],k,w[k]/((w[k-1]+w[k+1])/2+1e-9)))
    p=last.split(); d={p[i]:p[i+1] for i in range(1,len(p)-1)}
    print(c.split('/')[-1], 'iteration',p[2],'loss',d.get('loss'),'keep',d.get('keep'),'swing',d.get('swing'),'lean',d.get('lean'))
    print('  ',' '.join(out))
