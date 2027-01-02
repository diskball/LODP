import sys; sys.dont_write_bytecode=True
import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lodp_sim as L
from lodp_sim import *
ALL=[n for n,v in Z.items() if v[3]==3]
keep=lambda *k: tuple(n for n in ALL if n not in k)
SETS={
 "15":(),
 "9":keep("Sukhumi","Batumi","Senaki","MinVody","FH86","GH02","GH30","KM56","GJ21"),
 "7: 4 airfields GH02 GH30 GJ21":keep("Sukhumi","Batumi","Senaki","MinVody","GH02","GH30","GJ21"),
 "5w: Sukhumi Senaki GH02 GH30 GJ21":keep("Sukhumi","Senaki","GH02","GH30","GJ21"),
 "3: Sukhumi Senaki GJ21":keep("Sukhumi","Senaki","GJ21"),
}
class C2(Campaign): pass
base_mob, base_gar = Base.add_mob, Base.add_garrison
def light(on):
    if on:
        def m(s,side): s.units[side]["sam"],s.units[side]["mobarm"]=1,2   # Tor, BMP-3, T-55
        Base.add_mob=m; Base.add_garrison=lambda s,side:None
    else: Base.add_mob,Base.add_garrison=base_mob,base_gar
def job(a):
    st,name,lt,extra,seed=a
    light(lt); random.seed(seed); L.ASSUME.clear(); L.ASSUME.update(L.BASE_ASSUME)
    c=Campaign(dict(FIX,fee=200,stipend=500,style=st,closed=SETS[name],**extra))
    ap=[]
    for i in range(2):
        c.sunday(); 
        if c.stat["win1"]+c.stat["win2"]: return (i+1, 2 if c.stat["win2"] and c.log[-1]["wins"] else 1, 0)
        o=[sum(b.owner==k for b in c.bases) for k in (1,2)]
    return (0,0,o[1]-o[0])
if __name__=='__main__':
    with Pool() as p:
        for st in('organised','loose'):
            for nm in SETS:
                for lt in (0,1):
                    for lab,ex in (("",{}),("+20%blue",dict(adv=.2)))[:2 if nm[0] in "15" else 1]:
                        r=p.map(job,[(st,nm,lt,ex,s) for s in range(300)],chunksize=20)
                        print(f"{st:9} {nm:36} light{lt} {lab:9} left S1 {sum(x[0]==1 for x in r)/3:3.0f}% by S2 {sum(x[0]>0 for x in r)/3:3.0f}%  tie at S2 {sum(x[0]==0 and x[2]==0 for x in r)/3:3.0f}%",flush=True)
