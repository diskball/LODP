"""split 0: today's map 3. 1: map 3 split into three maps of 5 bases. 2: map 3 cut to 8 coast bases. All with the Sunday 2 deadline.
dead: Sundays before a map is decided on most bases. back=2: a last stand that holds for two Sundays sends the front back one map."""
import sys; sys.dont_write_bytecode=True
import lodp_sim as L
from lodp_sim import *
SPLIT={"Sukhumi":(3,2),"FH66":(3,2),"FH86":(3,2),"GJ21":(3,1),"GJ35":(3,1),
 "Batumi":(4,2),"GH02":(4,2),"GH30":(4,0),"Senaki":(4,1),"KM56":(4,1),
 "KQ73":(5,2),"KQ61":(5,2),"MinVody":(5,1),"KP98":(5,1),"LP15":(5,1)}
Z0,F0=dict(L.Z),dict(L.FORWARD)
Z1={n:(v[:3]+SPLIT[n]+v[5:] if n in SPLIT else v[:3]+(6 if v[3]==4 else 2,)+v[4:]) for n,v in Z0.items()}
F1={(2,RED):"Sukhumi",(3,BLUE):"Sochi",(3,RED):"Senaki",(4,BLUE):"Sochi",(4,RED):"Nalchik",(5,BLUE):"Maykop",(5,RED):"Nalchik",(6,BLUE):"MinVody"}
COAST=("Sukhumi","FH86","GH02","Senaki","GH30","KM56","Batumi","GJ21")   # 3 Blue, 3 Red, 2 neutral
Z2=dict(Z0); Z2["Batumi"]=Z0["Batumi"][:4]+(0,)+Z0["Batumi"][5:]
OUT=tuple(n for n,v in Z0.items() if v[3]==3 and n not in COAST)
class C(Campaign):
    def __init__(s,rules,split):
        s.split=split; s.mid=4 if split==1 else 3; s.last=(2,6) if split==1 else (2,4)
        for d,x in ((L.Z,Z1 if split==1 else Z2 if split==2 else Z0),(L.FORWARD,F1 if split==1 else F0)): d.clear(); d.update(x)
        super().__init__(dict(rules,closed=OUT if split==2 else (),need={m:99 for m in range(2,7)}))
    def open_map(s,m): super().open_map(s.mid if not hasattr(s,'map') else m)
    def win(s,side):
        s.stat["win%d"%side]+=1; m=s.map+(1 if side==BLUE else -1)
        if m in (1,s.last[1]+1): s.winner=side
        else: s.open_map(m)
        return side
def job(a):
    st,split,dead,back,adv,limit,seed=a
    random.seed(seed); L.ASSUME.clear(); L.ASSUME.update(L.BASE_ASSUME)
    c=C(dict(FIX,fee=200,stipend=500,style=st,adv=adv),split); maps=[]; full=0; first=[]
    while len(maps)<limit and not c.winner:
        m=c.map; maps.append(m); ob=c.bases; c.sunday()
        w=c.log[-1]["wins"]; full+=w>0; first+=[m==c.mid and w>0]
        if not w:
            if m in c.last:
                if back and c.on_map>=back: c.win(BLUE if m==2 else RED)
            elif c.on_map>=dead:
                n=[sum(b.owner==k for b in ob) for k in (RED,BLUE)]
                c.win(BLUE if n[1]>n[0] else RED if n[0]>n[1] else random.choice((RED,BLUE)))   # tie-break as a coin
    first=any(first[:2]); roll=c.winner
    if not c.winner:
        v=(c.map-c.mid) or c.stat["win2"]-c.stat["win1"] or sum((b.owner==BLUE)-(b.owner==RED) for b in c.bases); c.winner=BLUE if v>0 else RED if v<0 else 0
    return maps,full,roll,c.winner,len(maps),first
if __name__=='__main__':
    n=300
    with Pool() as p:
        for st in ('organised','loose'):
            for split,dead,back in ((0,2,None),(2,2,None),(1,2,None),(1,1,None)):
                for adv in (0,.2):
                    r=p.map(job,[(st,split,dead,back,adv,8,s) for s in range(n)],chunksize=20)
                    A=Counter(m for x in r for m in x[0]); T=sum(A.values())
                    print(f"{st:9} split{split:d} dead{dead} back{back or 0} adv{adv} all-bases wins {sum(x[1] for x in r)/n:.2f} middle map won outright by Sunday 2 {sum(x[5] for x in r)/n:.0%} rolled {sum(x[2] is not None for x in r)/n:.0%} Blue {sum(x[3]==2 for x in r)/n:.0%} even {sum(x[3]==0 for x in r)/n:.0%} Sundays {sum(x[4] for x in r)/n:.1f} maps {sum(len(set(x[0])) for x in r)/n:.1f} per map { {m:f'{A[m]/T:.0%}' for m in sorted(A)} }",flush=True)
