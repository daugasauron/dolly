"""lawshape.py NAME...: each period's own law of a shock (the state apart): deviation a year, skewness, excess kurtosis."""
import sys, math
E='/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/'
for c in sys.argv[1:]:
    laws={}
    for l in open(E+'capture-%s/fit.out'%c):
        if l.startswith('DH nodes'): g=[float(x) for x in l.split()[2:]]
        if l.startswith('DH law '):
            p=l.split(); laws[int(p[2])]=[float(x) for x in p[3:]]
    out=[]
    for i in sorted(laws):
        w=laws[i]; m=[0]*5
        for k in range(49):
            a,pk,b=g[k],g[k+1],g[k+2]
            # moments of a hat by Simpson over its two halves, fine enough for a table
            for lo,hi in ((a,pk),(pk,b)):
                for j in range(20):
                    x=lo+(hi-lo)*(j+.5)/20; h=(x-a)/(pk-a) if x<pk else (b-x)/(b-pk)
                    mass=w[k]*h*(hi-lo)/20*2/(b-a)
                    for n in range(5): m[n]+=mass*x**n
        mu=m[1]/m[0]; var=m[2]/m[0]-mu*mu
        sk=(m[3]/m[0]-3*mu*m[2]/m[0]+2*mu**3)/var**1.5
        ku=(m[4]/m[0]-4*mu*m[3]/m[0]+6*mu*mu*m[2]/m[0]-3*mu**4)/var**2-3
        out.append('%.0f%%/%+.2f/%.1f'%(100*math.sqrt(var*252),sk,ku))
    print(c,'a shock by period (deviation a year / skewness / excess kurtosis):',' '.join(out))
