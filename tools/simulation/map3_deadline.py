import sys; sys.dont_write_bytecode=True
from map3_two_sundays import *
def job(a):
    st,cl,back,adv,seed=a
    random.seed(seed); L.ASSUME.clear(); L.ASSUME.update(L.BASE_ASSUME)
    c=Campaign(dict(FIX,fee=200,stipend=500,style=st,closed=SETS[cl],adv=adv))
    maps=[]; first=None; leave=0; instant=0
    while len(maps)<8 and not c.winner:
        maps.append(c.map); m=c.map
        c.r["clock"]=2 if m==3 else None
        c.sunday()
        if m!=3 and not c.log[-1]["wins"] and back and c.on_map>=back: c.win(BLUE if m==2 else RED)
        if first is None and c.stat["win1"]+c.stat["win2"]: first=BLUE if c.stat["win2"] else RED; leave=len(maps)
    j=c.winner is None; fr=c.map
    if j: c.judge()
    return first,leave,not j,c.winner,fr,maps
if __name__=='__main__':
    with Pool() as p:
        for st in('organised','loose'):
            for cl in ("15","9","5w: Sukhumi Senaki GH02 GH30 GJ21"):
              for back in (None,2):
                for adv in ((0,.2) if cl!="9" else (0,)):
                    r=p.map(job,[(st,cl,back,adv,s) for s in range(300)],chunksize=20); n=300
                    A=[m for x in r for m in x[5]]
                    print(f"{st:9} {cl[:3]:3} back{back} adv{adv} left by S2 {sum(0<x[1]<=2 for x in r)/n:.0%} first Blue {sum(x[0]==2 for x in r)/n:.0%} rolled {sum(x[2] for x in r)/n:.0%} BlueWins {sum(x[3]==2 for x in r)/n:.0%} front end {dict(Counter(x[4] for x in r))} sundays off map3 {sum(m!=3 for m in A)/len(A):.0%} sawboth {sum({2,4}<=set(x[5]) for x in r)/n:.0%}",flush=True)
