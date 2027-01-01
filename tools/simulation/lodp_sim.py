#!/usr/bin/env python3
"""LODP campaign model: 8 v 8 pilots, two-hour Sundays, maps 2-4.

Not DCS. The rules (capture, contest, surrender, garrisons, defence groups, prices,
income, carry-over) are copied from the v11 mission scripts. Pilot behaviour (sorties,
kills, losses) is ASSUMED, see ASSUME below.

  python3 lodp_sim.py            all tables, results.json next to this file
"""
import json, math, os, random, sys
from collections import Counter
from multiprocessing import Pool

RED, BLUE = 1, 2
# name: x, z (metres, DCS), kind, map, owner, garrison on capture, garrison at start
Z = {
 "Maykop": (-26431,458035,"MOB",2,BLUE,0,0), "Sochi": (-164515,462228,"MOB",2,BLUE,1,0),
 "Gudauta": (-196709,516448,"FOB",2,RED,1,1), "FH08": (-183581,490970,"FARP",2,RED,0,0),
 "FJ21": (-157411,509871,"FARP",2,RED,0,0),
 "Sukhumi": (-220597,564402,"MOB",3,BLUE,1,0), "Batumi": (-355813,617377,"MOB",3,BLUE,0,0),
 "FH66": (-206518,550021,"FARP",3,BLUE,0,0), "FH86": (-200863,573628,"FARP",3,BLUE,1,0),
 "GH02": (-237676,601432,"FARP",3,BLUE,0,0), "KQ73": (-23822,626967,"FARP",3,BLUE,0,0),
 "Senaki": (-281790,647281,"MOB",3,RED,0,0), "MinVody": (-51273,705678,"MOB",3,RED,1,0),
 "GH30": (-259252,628146,"FARP",3,RED,0,0), "KM56": (-297580,649268,"FARP",3,RED,0,0),
 "KP98": (-68992,654412,"FARP",3,RED,1,0), "LP15": (-104056,676934,"FARP",3,RED,0,0),
 "GJ21": (-148903,607952,"FARP",3,0,1,0), "GJ35": (-109926,617380,"FARP",3,0,1,0),
 "KQ61": (-49882,625402,"FARP",3,0,1,0),
 "Nalchik": (-124957,760408,"FOB",4,BLUE,1,1), "LP52": (-123602,725445,"FARP",4,BLUE,0,0),
 "LP87": (-72707,747849,"FARP",4,BLUE,0,0), "Mozdok": (-83447,834463,"MOB",4,RED,1,0),
 "Beslan": (-148574,843687,"MOB",4,RED,0,0),
}
HOME = {BLUE: (-5401,243126), RED: (-315487,896622)}
FORWARD = {(2,RED):"Sukhumi", (3,BLUE):"Sochi", (3,RED):"Nalchik", (4,BLUE):"MinVody"}

ASSUME = {            # not measured
 "prep": 12,          # minutes from landing or respawn to takeoff
 "respawn": 4,        # extra minutes after a loss
 "jet": 13.0, "helo": 4.0,        # km per minute
 "cap_time": 35,      # minutes a fighter stays on station
 "sam_loss": .22,     # chance to lose a jet over a defence group whose SAMs live
 "ground_loss": .04,  # same over other armed units
 "intercept": .09,    # per enemy fighter on station, before own escort counts
 "fighter_duel": .0035,           # per minute and enemy fighter
}
# Two ways the squadron may fly. focus = share of sorties on the side's one objective,
# push = how often a transport goes for an open base instead of strengthening its own.
# "loose" is set so that it takes hardly any enemy base, as on the three Sundays in June.
BASE_ASSUME = dict(ASSUME)
STYLES = {
 "loose":     dict(cap=4, strike=3, helo=1, kills=3.0, focus=.35, push=.2),
 "organised": dict(cap=3, strike=3, helo=2, kills=5.0, focus=.80, push=.90),
}
RULES = dict(          # v11
 fight=110,            # minutes: 120 less the 10 minute countdown
 need={2:5, 3:15, 4:5}, hold=5,
 closed=(),            # bases of map 3 taken out
 regen=True,           # defence groups and half-dead garrisons are full again each Sunday
 contest_heal=True,    # a base that throws off an attack gets a new garrison
 sunday_lead=None,     # lead in bases that wins the map at the end of a Sunday
 siege=None,           # last stands: attacker wins with 1 more airfield at the end of a Sunday;
                       # after this many Sundays without that the front goes back to map 3
 season=None,          # after this many Sundays the side with the front in its favour wins
 fox3_home=False,      # fighters fly from Anapa and Tbilisi only, because AIM-120C, R-77 and SD-10 are only there
 stipend=0,            # score points every pilot gets at the start of each Sunday
 assume={},            # overrides for ASSUME
 clock=None,           # after this many Sundays on a map the side with more bases wins it
 redeploy=20,          # minutes lost when a map is won and the next one is loaded
 bank=20000, style="organised", adv=0.0, players=8, fee=400,
)

def km(a, b): return math.hypot(a[0]-b[0], a[1]-b[1]) / 1000
def poisson(l):
    L, k, p = math.exp(-l), 0, 1.0
    while True:
        p *= random.random()
        if p <= L: return k
        k += 1

class Base:
    """units[side] = Counter of sam / armour / soft / inf / crate"""
    def __init__(s, name, owner):
        s.name, s.pos, s.kind = name, Z[name][:2], Z[name][2]
        s.garr, s.owner, s.lastdef = Z[name][5], owner, owner
        s.units = {RED: Counter(), BLUE: Counter()}
        s.mob = {RED: 0, BLUE: 0}
    def n(s, side): return sum(s.units[side].values())
    def add_mob(s, side):   # HAWK 11 + Tor = 12 sam, BMP-3 + T-55
        s.units[side]["sam"], s.units[side]["mobarm"] = 12, 2
    def add_garrison(s, side):  # 4 trucks, 3 BMP-3, 3 T-55
        s.units[side]["gsoft"], s.units[side]["garm"] = 4, 6

ORDER = ("sam", "garm", "mobarm", "crate", "inf", "gsoft", "truck")
POWER = {"sam":0, "garm":3, "mobarm":3, "crate":3, "inf":1, "gsoft":.5, "truck":.5}
SCORE = {"sam":25, "garm":25, "mobarm":25, "crate":30, "inf":3, "gsoft":25, "truck":8}

def kill(c, n, order=ORDER):
    pts = 0
    for k in order:
        t = min(n, c[k]); c[k] -= t; n -= t; pts += t*SCORE[k]
        if n <= 0: break
    return pts

class Campaign:
    def __init__(s, rules):
        s.r = r = dict(RULES); r.update(rules)
        s.st = dict(STYLES[r["style"]]); s.st.update(r.get("roster", {}))
        s.bank = {RED: r["bank"], BLUE: r["bank"]}
        s.score = {RED: [2000.0]*12, BLUE: [2000.0]*12}
        s.log = []; s.stat = Counter(); s.winner = None; s.on_map = 0
        s.open_map(3)

    def judge(s):
        """Season over: front first, then map wins, then bases held."""
        a = (s.map - 3, s.stat["win2"] - s.stat["win1"], sum((b.owner == BLUE) - (b.owner == RED) for b in s.bases))
        v = next((x for x in a if x), 0); s.stat["judged"] = 1
        s.winner = BLUE if v > 0 else RED if v < 0 else random.choice((RED, BLUE))

    def open_map(s, m):
        s.map, s.on_map = m, 0
        s.bases = [Base(n, v[4]) for n, v in Z.items() if v[3] == m and n not in s.r["closed"]]
        s.need = min(s.r["need"][m], len(s.bases))
        for b in s.bases:
            if not b.owner: continue
            if b.kind == "FARP": b.units[b.owner]["truck"] = 4
            if b.kind == "MOB": b.add_mob(b.owner)
            if Z[b.name][6]: b.add_garrison(b.owner)

    def spawns(s, side, helo=False):
        out = [(b.pos, True) for b in s.bases if b.owner == side]
        f = FORWARD.get((s.map, side))
        if f: out.append((Z[f][:2], False))
        out.append((HOME[side], False))
        return out

    # --- one Sunday ---------------------------------------------------------------
    def sunday(s):
        r, st = s.r, s.st
        day = Counter(); start_map = s.map; wins = []
        n = {RED: r["players"], BLUE: r["players"]}
        if random.random() < .5: n[random.choice((RED, BLUE))] -= 1       # somebody can't make it
        form = {RED: random.gauss(0,.12) - r["adv"]/2, BLUE: random.gauss(0,.12) + r["adv"]/2}
        s.skill = {k: math.exp(v) for k, v in form.items()}
        if s.on_map or s.log: s.reload()
        if s.log:
            for side in (RED, BLUE): s.score[side] = [x + r["stipend"] for x in s.score[side]]
        s.on_map += 1
        pilots = []
        for side in (RED, BLUE):
            roles = ["cap"]*st["cap"] + ["strike"]*st["strike"] + ["helo"]*st["helo"]
            if n[side] < r["players"]: roles.remove("cap")
            pilots += [dict(side=side, role=x, id=i, free=random.uniform(0,6)) for i, x in enumerate(roles)]
        cap = {RED: [], BLUE: []}; events = []; s.goal = {RED: None, BLUE: None}; goal_t = {RED:-99, BLUE:-99}
        holding = 0; holder = None; t = 0; seq = 0
        while t < r["fight"]:
            for side in (RED, BLUE):
                cap[side] = [e for e in cap[side] if e > t]
                g = s.goal[side]
                if g is None or g.owner == side or t - goal_t[side] > 45:
                    s.goal[side] = s.pick(side); goal_t[side] = t
            for p in pilots:
                if p["free"] > t: continue
                seq += 1
                ev = s.launch(p, t)
                if ev: events.append((ev[0], seq, p, ev))
            due = sorted(e for e in events if e[0] <= t) if events else []
            if due:
                events = [e for e in events if e[0] > t]
                for _, _, p, ev in due: s.arrive(p, ev, t, cap, day)
            for side in (RED, BLUE):                                       # fighters meet
                foe = 3 - side
                if cap[side] and cap[foe] and random.random() < ASSUME["fighter_duel"]*len(cap[side])*len(cap[foe])*s.skill[foe]/s.skill[side]:
                    cap[side].pop(); day["loss%d"%side] += 1; s.pay(foe, 0, 100)
            for b in s.bases: s.ground(b, t, day)
            if t and t % 30 == 0: s.income()
            own = {k: sum(b.owner == k for b in s.bases) for k in (RED, BLUE)}
            lead = next((k for k in own if own[k] >= s.need), None)
            holding = holding + 1 if lead and lead == holder else 0
            holder = lead
            t += 1
            if lead and holding >= r["hold"]:
                wins.append(s.win(lead)); 
                if s.winner: break
                t += r["redeploy"]; holding = 0; holder = None; events = []; cap = {RED:[],BLUE:[]}
                s.goal = {RED: None, BLUE: None}
                for p in pilots: p["free"] = t + random.uniform(0,6)
        day["top"] = max(sum(b.owner == k for b in s.bases) for k in (RED, BLUE))
        day["lead"] = sum((b.owner == BLUE) - (b.owner == RED) for b in s.bases)
        if not wins:                                                       # end-of-day rules
            own = {k: sum(b.owner == k for b in s.bases) for k in (RED, BLUE)}
            d = own[BLUE] - own[RED]
            # maps 2 and 4 start 2-3, so count change from the start of the map
            base = {2:-1, 3:0, 4:1}.get(s.map, 0)
            if s.map != 3 and r["siege"]:
                att = BLUE if s.map == 4 else RED
                if sum(b.owner == att for b in s.bases) >= 4: wins.append(s.win(att))
                elif s.on_map >= r["siege"]: wins.append(s.win(3-att))
            elif r["sunday_lead"] and abs(d-base) >= r["sunday_lead"]: wins.append(s.win(BLUE if d > base else RED))
            elif r["clock"] and s.on_map >= r["clock"] and d != base: wins.append(s.win(BLUE if d > base else RED))
        day.update(poor=sum(x < 510 for k in (RED,BLUE) for x in s.score[k][st["cap"]:st["cap"]+st["strike"]]), money=0)
        s.trace = getattr(s, "trace", []) + [(day["poor"]/(2*st["strike"]), (s.bank[RED]+s.bank[BLUE])/2)]
        day.update(map=start_map, wins=len(wins))
        s.log.append(day)

    def win(s, side):
        s.stat["win%d" % side] += 1
        m = s.map + (1 if side == BLUE else -1)
        if m in (1, 5): s.winner = side
        else: s.open_map(m)
        return side

    def reload(s):
        """What a mission restart does to the units on an unfinished map."""
        if not s.r["regen"]: return
        for b in s.bases:
            if b.owner in (RED, BLUE):
                if b.kind == "MOB": b.add_mob(b.owner)
                u = b.units[b.owner]
                if u["gsoft"] + u["garm"] > 0: b.add_garrison(b.owner)
                if u["truck"] > 0: u["truck"] = 4

    def income(s):
        s.bank[RED] += 100; s.bank[BLUE] += 100   # home factories; the third one is small change

    # --- decisions ------------------------------------------------------------------
    def reach(s, side, pos): return min(km(p, pos) for p, _ in s.spawns(side))
    def pick(s, side):
        best, bs = None, 1e9
        for b in s.bases:
            if b.owner == side: continue
            v = s.reach(side, b.pos)/40 + b.n(3-side)/6 + (2 if b.units[3-side]["sam"] > 3 else 0) + random.gauss(0,.8)
            if v < bs: best, bs = b, v
        return best
    def target(s, side):
        if random.random() < s.st["focus"] and s.goal[side]: return s.goal[side]
        c = [b for b in s.bases if b.owner != side]
        if not c: return None
        c.sort(key=lambda b: s.reach(side, b.pos))
        return random.choice(c[:4])

    def launch(s, p, t):
        side, role = p["side"], p["role"]
        prep = ASSUME["prep"] + random.uniform(-3, 5)
        if role == "cap":
            way = 10
            if s.r["fox3_home"]:
                mid = tuple(sum(b.pos[i] for b in s.bases)/len(s.bases) for i in (0, 1))
                way = km(HOME[side], mid)/ASSUME["jet"]
            p["way"] = way; s.stat["capsorties"] += 1
            up = t + prep + way
            p["free"] = 1e9
            return (int(up), "cap")
        b = s.target(side)
        if role == "strike":
            if not b or b.n(3-side) == 0:
                b = max((x for x in s.bases), key=lambda x: x.n(3-side)*random.random(), default=None)
                if not b or b.n(3-side) == 0: p["free"] = t+5; return None
            sc = s.score[side][p["id"]]; fee = 0
            cost = 110 if b.units[3-side]["sam"] and sc > 700 or sc > 1200 else 0   # else free bombs, 20% less effect
            opts = sorted((km(pos, b.pos), f) for pos, f in s.spawns(side))
            pick = next(((d, f) for d, f in opts if not f or s.r["fee"] + cost <= sc))
            free = cost == 0
            d, f = pick; fee = s.r["fee"] if f else 0
            s.stat["sorties"] += 1
            s.score[side][p["id"]] -= cost + fee
            p["free"] = 1e9
            return (int(t + prep + d/ASSUME["jet"]), "strike", b, d, fee, free)
        # transport helicopter: 12 (Mi-8) or 28 (CH-47) troops, or one crate for the defence
        seats = random.choice((3, 7)); foe = 3 - side
        weak = [x for x in s.bases if x.owner != side and (x.units[foe]["garm"]+x.units[foe]["mobarm"]+x.units[foe]["crate"]) <= 1 and x.units[foe]["sam"] <= 3]
        if weak and (random.random() > s.st["push"] or s.bank[side] < 50*seats): weak = []; b = None
        if s.goal[side] in weak: b = s.goal[side]
        elif weak: b = min(weak, key=lambda x: s.reach(side, x.pos) + random.uniform(0, 20))
        elif b and s.bank[side] >= 50*seats and random.random() < (1 - s.st["focus"])*s.st["push"]*.5: pass           # goes in too early
        else:
            mine = [x for x in s.bases if x.owner == side]
            if not mine: p["free"] = t+5; return None
            b = min(mine, key=lambda x: min([km(x.pos, y.pos) for y in s.bases if y.owner == foe] or [999]) + 25*x.units[side]["crate"] + random.uniform(0,25))
            if s.bank[side] < 400: p["free"] = t+15; return None
            s.bank[side] -= 400
            d = s.reach(side, b.pos) or 20
            d = max(d, 25)                                                    # crates come from another base
            p["free"] = 1e9
            return (int(t + prep/2 + 3 + d/ASSUME["helo"]), "fortify", b, d)
        s.bank[side] -= 50*seats
        d = max(8, min(km(pos, b.pos) for pos, _ in s.spawns(side)))
        p["free"] = 1e9
        return (int(t + prep/2 + 3 + d/ASSUME["helo"]), "land", b, d, seats*4)

    def pay(s, side, pid, pts):
        s.score[side][pid] += pts; s.bank[side] += 2*pts

    def arrive(s, p, ev, t, cap, day):
        side, foe, kind = p["side"], 3-p["side"], ev[1]
        A = ASSUME
        if kind == "cap":
            cap[side].append(t + A["cap_time"]); p["free"] = t + A["cap_time"] + p["way"]; return
        b = ev[2]; back = ev[3]/(A["jet"] if kind == "strike" else A["helo"])
        u = b.units[foe]
        risk = A["intercept"]*len(cap[foe])/(1 + .7*len(cap[side]))*s.skill[foe]/s.skill[side]
        if kind == "strike":
            live = u["sam"]/12
            if live: risk += A["sam_loss"]*max(live, .35)
            elif b.n(foe): risk += A["ground_loss"] + .05*min(u["crate"], 3)
        else:
            risk *= 1.3
            if u["sam"]: risk += .5
            armed = u["garm"]+u["mobarm"]+u["crate"]
            if kind == "land": risk += min(.6, .12*armed + .02*u["inf"])
        lost = random.random() < min(risk, .9)
        if kind == "strike":
            k = poisson(s.st["kills"]*s.skill[side]*(.7 if u["sam"] else 1)*(.4 if lost else 1)*(.8 if ev[5] else 1))
            pts = kill(u, k)
            if not lost: s.pay(side, p["id"], pts + 10 + ev[4])
            if not lost and ev[4]: s.bank[side] -= 2*ev[4]                   # the fee refund is not income
            if lost: s.pay(foe, 0, 100) if cap[foe] else None
        elif not lost:
            if kind == "land": b.units[side]["inf"] += ev[4]; s.stat["drops"] += 1
            else: b.units[side]["crate"] += 1
        day["loss%d"%side] += lost
        p["free"] = t + back + (A["respawn"] if lost else 0)
        if lost: p["free"] = t + A["respawn"]

    # --- the v11 capture rules, once a minute --------------------------------------
    def ground(s, b, t, day):
        r, B = b.n(RED), b.n(BLUE)
        if r and B:
            for side, few, many in ((RED, r, B), (BLUE, B, r)):
                if few <= 3 and many >= 10: b.units[side].clear()             # surrender
            if b.n(RED) and b.n(BLUE):
                pw = {k: sum(POWER[u]*c for u, c in b.units[k].items()) for k in (RED, BLUE)}
                for side in (RED, BLUE):
                    k = poisson(.045*pw[3-side])
                    if k: kill(b.units[side], k, ("inf","garm","mobarm","crate","truck","gsoft","sam"))
            r, B = b.n(RED), b.n(BLUE)
        old = b.owner
        if not r and not B: new = old if old in (RED, BLUE) else 0
        elif r and B: new = 3
        else:
            side, c = (RED, r) if r else (BLUE, B)
            new = side if c >= 4 or old == side else 0
        if new != old:
            b.owner = new
            if new in (RED, BLUE):
                taken = b.lastdef != new
                if taken:
                    day["cap%d"%new] += 1; day["hostile" if b.lastdef in (RED,BLUE) else "neutral"] += 1
                    if b.kind == "MOB": day["airfield"] += 1
                    s.bank[new] += 100
                else: day["held"] += 1
                if b.garr and (taken or s.r["contest_heal"]): b.add_garrison(new)
                if b.kind == "MOB" and not any(b.units[new][x] for x in ("sam","mobarm")): b.add_mob(new)
                b.lastdef = new
            elif new == 0: day["to_neutral"] += 1

def one(a):
    rules, seed, limit = a
    random.seed(seed); ASSUME.clear(); ASSUME.update(BASE_ASSUME); ASSUME.update(rules.get("assume", {})); c = Campaign(rules)
    while not c.winner and len(c.log) < limit:
        c.sunday()
        if c.r["season"] and len(c.log) >= c.r["season"] and not c.winner: c.judge()
    first = next((i+1 for i, d in enumerate(c.log) if d["wins"]), None)
    tot = sum((Counter({k: v for k, v in d.items() if k not in ("map","lead","top")}) for d in c.log), Counter())
    return dict(winner=c.winner, judged=c.stat["judged"], sundays=len(c.log), first=first, tot=tot, broke=c.stat["broke"], sorties=c.stat["sorties"], capsorties=c.stat["capsorties"],
        poor=sum(x < 510 for k in (RED,BLUE) for x in c.score[k][3:6])/6, bank=(c.bank[RED]+c.bank[BLUE])/2,
        trace=c.trace, still=sum(1 for d in c.log if d["cap1"]+d["cap2"] == 0), winday=sum(1 for d in c.log if d["wins"]),
        log=[{k: d[k] for k in ("map","cap1","cap2","hostile","neutral","airfield","wins","lead","top")} for d in c.log])

def pct(v, q): v = sorted(v); return v[min(len(v)-1, int(q*len(v)))]

def run(name, rules, n=400, limit=26, pool=None):
    seeds = [(rules, 1000+i, limit) for i in range(n)]
    res = pool.map(one, seeds, chunksize=10) if pool else [one(x) for x in seeds]
    S = sum(x["sundays"] for x in res); T = sum((x["tot"] for x in res), Counter())
    fin = [x["sundays"] if x["winner"] else limit+1 for x in res]
    out = dict(name=name, finished=sum(1 for x in res if x["winner"])/n, median=pct(fin,.5), p10=pct(fin,.1), p90=pct(fin,.9),
        first=pct([x["first"] or limit+1 for x in res], .5), firstday=sum(1 for x in res if x["first"] == 1)/n,
        within8=sum(1 for f in fin if f <= 8)/n, blue=sum(x["winner"] == BLUE for x in res)/max(1, sum(1 for x in res if x["winner"])),
        hostile=T["hostile"]/S, neutral=T["neutral"]/S, airfield=T["airfield"]/S, held=T["held"]/S, losses=(T["loss1"]+T["loss2"])/S,
        decided=sum(x["winday"] for x in res)/S, multi=sum(1 for x in res if x["winner"] and x["sundays"] <= 2)/n,
        broke=sum(x["broke"] for x in res)/max(1, sum(x["sorties"] for x in res)), bank=sum(x["bank"] for x in res)/n,
        poor4=sum(x["trace"][3][0] for x in res if len(x["trace"]) > 3)/max(1, sum(len(x["trace"]) > 3 for x in res)),
        bank4=sum(x["trace"][3][1] for x in res if len(x["trace"]) > 3)/max(1, sum(len(x["trace"]) > 3 for x in res)),
        top8=[max([d["top"] for d in x["log"][:8] if d["map"] == 3] or [0]) for x in res],
        poor8=sum(x["trace"][7][0] for x in res if len(x["trace"]) > 7)/max(1, sum(len(x["trace"]) > 7 for x in res)),
        sorties_side=sum(x["sorties"] for x in res)/S/2, capsorties_side=sum(x["capsorties"] for x in res)/S/2,
        rolled=sum(1 for x in res if x["winner"] and not x["judged"])/n, front=Counter(x["log"][-1]["map"] for x in res),
        m3=[sum(d["lead"] for x in res for d in x["log"] if d["map"] == 3 and not d["wins"])/max(1, sum(1 for x in res for d in x["log"] if d["map"] == 3 and not d["wins"]))][0],
        best=pct([max(abs(d["lead"]) for d in x["log"][:8] if d["map"] == 3) for x in res], .5),
        perday=[sum(x["log"][i]["cap1"]+x["log"][i]["cap2"] for x in res if len(x["log"]) > i)/max(1, sum(len(x["log"]) > i for x in res)) for i in range(4)])
    print("%-40s fin%%%4.0f in8%4.0f med%3d p10-90 %2d-%2d 1st%3d day1%3.0f%% blue%3.0f%% host%5.1f neu%4.1f af%4.1f held%4.1f loss%5.1f decid%3.0f%% poor4%3.0f%% bank4%6.0f m3 %+.1f top8 %d poor8%3.0f%% rolled%3.0f%% strike/cap %.1f/%.1f" % (
        name, 100*out["finished"], 100*out["within8"], out["median"], out["p10"], out["p90"], out["first"], 100*out["firstday"], 100*out["blue"],
        out["hostile"], out["neutral"], out["airfield"], out["held"], out["losses"], 100*out["decided"], 100*out["poor4"], out["bank4"], out["m3"], pct(out["top8"], .5), 100*out["poor8"], 100*out["rolled"], out["sorties_side"], out["capsorties_side"]), flush=True)
    return out

FIX = dict(regen=False, contest_heal=False)
DECIDE = dict(sunday_lead=2, clock=2, siege=3)     # the Sunday decision
PLAN = dict(FIX, **DECIDE, season=8, fee=200, stipend=500)
SAFE = dict(sam_loss=.11, ground_loss=.02, intercept=.045); HOT = dict(sam_loss=.33, ground_loss=.06, intercept=.135)
VARIANTS = {
 "v11": {},
 "v11 + damage carries over": FIX,
 "v11 + 3 transports": dict(roster=dict(helo=3, cap=2)),
 "v11 + 9 bases on map 3": dict(closed=("KQ73","KQ61","KP98","GJ35","LP15","FH66")),
 "v11 + hold 11 of 15, 4 of 5": dict(need={2:4,3:11,4:4}),
 "v11 + fee 200": dict(fee=200),
 "v11 + 500 points a Sunday": dict(stipend=500),
 "v11 + fee 200 + 500 points": dict(fee=200, stipend=500),
 "v11 + Sunday decision": DECIDE,
 "v11 + Sunday decision + damage": dict(DECIDE, **FIX),
 "proposal": PLAN,
 # the rule that was kept: all bases, at the same time
 "all bases + damage + points": dict(FIX, fee=200, stipend=500),
 "all bases + damage + points, season 8": dict(FIX, fee=200, stipend=500, season=8),
 "9 bases + damage + points, season 8": dict(FIX, fee=200, stipend=500, season=8, closed=("KQ73","KQ61","KP98","GJ35","LP15","FH66")),
 "v11 + long-range missiles at home only": dict(fox3_home=True),
 "proposal + long-range missiles at home only": dict(PLAN, fox3_home=True),
 "proposal, Blue 20% stronger": dict(PLAN, adv=.2),
 "proposal, Red 20% stronger": dict(PLAN, adv=-.2),
 "proposal, half the losses": dict(PLAN, assume=SAFE),
 "proposal, 1.5x the losses": dict(PLAN, assume=HOT),
 "v11, Blue 20% stronger": dict(adv=.2),
 "v11, half the losses": dict(assume=SAFE),
 "v11, 1.5x the losses": dict(assume=HOT),
 "v11, 50% more kills": dict(roster=dict(kills=7.5)),
}

if __name__ == "__main__":
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 100
    out = {}
    with Pool() as pool:
        for st in (sys.argv[2:] or STYLES):
            print("==", st)
            for k, v in VARIANTS.items(): out[st + " | " + k] = run(k, dict(v, style=st), n, 16, pool)
    json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "results-%s.json" % "-".join(sys.argv[2:] or ["all"])), "w"), indent=1)
