#!/usr/bin/env python3
"""Write a copy of an LODP .miz with the campaign settings and the repo's scripts.
Usage: python3 -I add_campaign.py SOURCE.miz TARGET.miz REPO_DIR [SAVE_DIR]
Follows docs/campaign-setup.md. Edits only the text that has to change. SOURCE is
never written. The .miz holds game master password hashes: keep it out of git."""
import math, os, re, sys, zipfile
from math import hypot

TOK = re.compile(r'\s*(?:(\{)|(\})|(,)|(=)|(\[)|(\])|"((?:[^"\\]|\\.|\\\n)*)"|([-+]?[0-9][-+0-9.eE]*)|(true|false|nil))', re.S)

class T(dict):
    """A Lua table with the place of each value in the text: at[key] = (start, end)."""
    def __init__(s): s.at = {}; s.entry = {}

def parse(s):
    pos = s.index('{')
    def nxt():
        nonlocal pos
        while True:
            c = re.compile(r'\s*--[^\n]*').match(s, pos)
            if not c: break
            pos = c.end()
        m = TOK.match(s, pos)
        if not m: raise ValueError('cannot read: ' + repr(s[pos:pos + 80]))
        pos = m.end(); return m
    def val(m):
        if m[1]: return table(m.start(1))
        if m[7] is not None: return m[7]
        if m[9]: return {'true': True, 'false': False, 'nil': None}[m[9]]
        return float(m[8]) if re.search('[.eE]', m[8]) else int(m[8])
    def table(start):
        t = T(); t.start = start
        while True:
            m = nxt()
            if m[2]: t.end = m.end(); return t
            if m[3]: continue
            e = m.start(5); k = val(nxt()); nxt(); nxt(); m = nxt()
            t[k] = val(m); st = next(m.start(i) for i in (1, 7, 8, 9) if m[i] is not None) - (m[7] is not None)
            t.at[k] = (st, pos); t.entry[k] = (e, pos)
    m = nxt(); return table(m.start(1))

class Doc:
    def __init__(s, text): s.nl = '\r\n' if '\r\n' in text else '\n'; s.text = text; s.t = parse(text); s.edits = []
    def put(s, a, b, new): s.edits.append((a, b, new.replace('\n', s.nl)))
    def done(s):
        last = len(s.text) + 1
        for a, b, new in sorted(s.edits, reverse=True):
            assert b <= last, 'overlapping edits'; last = a
            s.text = s.text[:a] + new + s.text[b:]
        s.edits = []; s.t = parse(s.text)

def lua(v, ind):
    if v is True or v is False: return str(v).lower()
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, str): return '"' + v.replace('\\', '\\\\').replace('"', '\\"') + '"'
    if not v: return '{}'
    pad = '\t' * ind
    return '\n' + pad + '{\n' + ''.join('%s\t[%s] = %s,%s\n' % (pad, lua(k, 0), lua(x, ind + 1),
        ' -- end of [%s]' % lua(k, 0) if isinstance(x, dict) and x else '') for k, x in v.items()) + pad + '}'

def as_list(items): return {i + 1: x for i, x in enumerate(items)}
def props(z): return {p['key'].strip(): p['value'] for p in z['properties'].values()}

NUMBERS = {'Batumi': 22, 'Gudauta': 21, 'Nalchik': 27} # for aircraftOnly
HOME, AIRFIELDS = (12, 29), (16, 18, 20, 21, 22, 23, 26, 27, 28, 32) # DCS airbase numbers of the campaign, Caucasus

def limit_stock(files, stock, log, only={}, farps='', forward=()):
    """Limited munitions with starting amounts, and dynamic cargo, at every base. sws.lua uses the same rules."""
    listed = [l.strip().split(' = ') for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'weapon_list.txt')) if l.strip()]
    simple = lambda x: re.sub(r'[\s_-]', '', x.lower())
    long_range = tuple(simple(x) for x in stock['longRange'].split(','))
    def amount(kind, name):
        _, group, item = name.split('.', 2)
        if group == 'missiles' and simple(item).startswith(long_range): return int(stock[kind + 'LongRange'])
        what = {'missiles': 'Missiles', 'bombs': 'Bombs', 'torpedoes': 'Bombs', 'nurs': 'Rockets'}.get(group)
        return int(stock[kind + what]) if what else int(stock['equipment'])
    types = {}
    for name, ws in listed: types.setdefault(ws, name)
    W = Doc(files['warehouses'].decode('utf-8')); count = {}
    for part, places in W.t.items():
        for num, w in places.items():
            kind = 'farp' if part != 'airports' else 'home' if num in HOME else 'base' if num in AIRFIELDS else 'farp'
            count[kind] = count.get(kind, 0) + 1
            assert not w['weapons'] and w['unlimitedAircrafts'] and w['unlimitedFuel'], (part, num)
            for k, v in (('unlimitedMunitions', 'false'), ('dynamicCargo', 'true')): a, b = w.at[k]; W.put(a, b, v)
            if kind != 'home' and w.get('allowHotStart'):
                a, b = w.at['allowHotStart']; W.put(a, b, 'false'); log('hot start turned off at', part, num)
            rule = farps if part == 'warehouses' else only.get(num)
            if rule:
                starts = tuple(simple(x) for x in rule.split(',')); allowed = []
                a, b = w.at['unlimitedAircrafts']; W.put(a, b, 'false')
                for sort, types_ in w['aircrafts'].items():
                    for name, item in types_.items():
                        yes = sort == 'helicopters' and 'helicopters' in starts or simple(name).startswith(starts) or part == 'airports' and num in forward # sws.lua takes the others out on maps where it is fought over
                        a, b = item.at['initialAmount']; W.put(a, b, '100' if yes else '0')
                        if not yes and item.get('unlimited'): a, b = item.at['unlimited']; W.put(a, b, 'false') # it wins over unlimitedAircrafts
                        if yes and sort != 'helicopters': allowed.append(name)
                if part == 'airports': log('aircraft at airport', num, 'besides helicopters:', 'all, limited by sws.lua' if num in forward else ', '.join(sorted(allowed)))
                else: assert not allowed, (num, allowed)
            a, b = w.at['weapons']
            W.put(a, b, lua(as_list({'wsType': as_list(int(x) for x in ws.split(',')), 'initialAmount': amount(kind, name)}
                for ws, name in types.items()), 3).lstrip())
    W.done()
    for part, places in W.t.items(): # nothing that is limited may be unlimited one by one
        for num, w in places.items():
            loose = [i for i in w['weapons'].values() if i.get('unlimited')]
            if not w['unlimitedAircrafts']: loose += [k for d in w['aircrafts'].values() for k, i in d.items() if i['unlimited'] and not i['initialAmount']]
            assert not loose and not w['unlimitedMunitions'], (part, num, loose)
    files['warehouses'] = W.text.encode()
    log('limited stock:', len(types), 'weapon types at', count)

def main(src, dst, repo, save_dir=None, admins=None): # admins: DCS names who may end a Sunday, with commas
    assert os.path.realpath(src) != os.path.realpath(dst) and not os.path.exists(dst), 'target must be a new file'
    guide = open(repo + '/docs/campaign-setup.md', encoding='utf-8').read()
    want = {m[0]: (m[1], m[2]) for m in re.findall(r'^\| `(.+?)` \| (\d) \| (\w+)', guide, re.M)}
    stock = dict(re.findall(r'^\| `((?:home|base|farp)(?:LongRange|Missiles|Bombs|Rockets|Bases)|equipment|longRange)` \| `(.+?)`', guide, re.M))
    config = dict(re.findall(r'^\| `(startMap|lastMap|forward\w+|sundays\d|seasonSundays|sundayPoints)` \| `(.+?)`', guide, re.M))
    scoring = dict(re.findall(r'^\| `(applyFactors)` \| `(.+?)`', guide, re.M))
    shop = dict(re.findall(r'^\| `(drone|recon|tankers|resupply|repair|convoy|battery|capture|cancelSeconds|droneMinutes|tankerMinutes|tankerSouth|reconMinutes|salvo|droneStart\d)` \| `(.+?)`', guide, re.M))
    assert len(shop) == 15, shop
    forces = re.findall(r'^\| `(Start_(\d)_\w+)` \| (?:at `(.+?)`|x (-?\d+), y (-?\d+)) \| (\w+) \| ([^|]+?) \| ([^|]+?) \| `(.+?)` \| *(\d*) *\| *(\d*) *\|', guide, re.M)
    tracks = re.findall(r'^\| `(AWACS_(\d)_\w+)` \| x (-?\d+), y (-?\d+) \| (\d+) \| (\d+) \| `(.+?)` \|', guide, re.M); assert len(tracks) == 6, tracks
    only = dict(re.findall(r'^\| `(\w+)` \| `aircraftOnly` = `(.+?)`', guide, re.M))
    for n in want:
        if n.startswith('FARP_') and 'FARP' in only: only[n] = only['FARP']
    if admins: config['admins'] = admins
    zin = zipfile.ZipFile(src); files = {i.filename: zin.read(i) for i in zin.infolist()}
    M = Doc(files['mission'].decode('utf-8')); R = Doc(files['l10n/DEFAULT/mapResource'].decode('utf-8'))
    m = M.t; zones = m['triggers']['zones']; byname = {z['name']: z for z in zones.values()}
    log = print

    # --- zones
    owned = {n for n, z in byname.items() if 'owner' in props(z) and not n.startswith('Loadzone ')}
    if owned ^ set(want): log('!! zones in only one of mission and guide:', sorted(owned ^ set(want)))
    def rewrite(z, change, drop=()):
        new = [(p['key'], p['value']) for p in z['properties'].values() if p['key'].strip() not in drop]
        for k, v in change.items():
            i = [i for i, p in enumerate(new) if p[0].strip() == k]
            if i: new[i[0]] = (new[i[0]][0], v)
            else: new.append((k, v))
        a, b = z.at['properties']
        M.put(a, b, lua(as_list({'key': k, 'value': v} for k, v in new), 4).lstrip())
    even = {'Batumi': {'zoneType': 'MOB'}, 'Beslan': {'zoneType': 'MOB'}, 'Nalchik': {'garrison': 'true', 'garrisonAtStart': 'true'}, 'Gudauta': {'garrison': 'true', 'garrisonAtStart': 'true'}, 'Mozdok': {'garrison': 'true'},
            **{n: {'garrison': 'true', 'garrisonAtStart': 'true'} for n in ('Blue Factory 2', 'Red Factory 2')}}
    for name in sorted(owned & set(want)):
        map_, owner = want[name]; old = props(byname[name])['owner']
        rewrite(byname[name], {'campaignMap': map_, 'owner': owner, **even.get(name, {}), **({'aircraftOnly': only[name]} if name in only else {})})
        if old != owner: log('owner  %-20s %s -> %s' % (name, old, owner))
    for name, z in byname.items():
        if name.startswith('Loadzone ') and 'owner' in props(z): rewrite(z, {}, ('owner', 'zoneType')); log('load zone owner removed:', name)
    rewrite(byname['ownedZonesConfig'], {'victoryCountdown': '300', 'surrenderMax': '3', 'surrenderEnemies': '10'})
    if save_dir: rewrite(byname['persistenceConfig'], {'serverDir': save_dir}); log('saves go to', save_dir)
    assert 'campaignConfig' not in byname, 'already has a campaignConfig zone'
    base = byname['ownedZonesConfig']; key = max(m['currentKey'], max(z['zoneId'] for z in zones.values())) + 1
    new = {k: v for k, v in base.items() if k not in ('properties',)}
    # defence sites clear of the runways, metres north and east of the zone centre
    model = byname['MOB_DEFENCES_Mozdok_1']; extra = []
    for base_, sites in (('Batumi', ((-819, 28), (-1110, 435))), ('Beslan', ((800, -700), (800, 700))), ('Nalchik', ((900, -520), (-900, 520)))):
        for i, (north, east) in enumerate(sites, 1):
            key += 1
            extra.append({**model, 'name': 'MOB_DEFENCES_%s_%d' % (base_, i), 'zoneId': key, 'x': byname[base_]['x'] + north, 'y': byname[base_]['y'] + east})
    # The load zone of GJ21 lies on a 31 degree slope, where nobody can land. It goes to level ground near the FARP
    lz = byname['Loadzone GJ21']
    for k, v in (('x', -149552), ('y', 607652)): a, b = lz.at[k]; M.put(a, b, repr(v))
    shelter = next(g for co in m['coalition'].values() for c in co['country'].values() for g in (c.get('static') or {}).get('group', {}).values()
        if g['units'][1]['type'] == 'Shelter' and hypot(g['x'] - lz['x'], g['y'] - lz['y']) < 610)
    for o in (shelter, shelter['units'][1], shelter['route']['points'][1]): # 60 m from the middle
        for k, v in (('x', -149552), ('y', 607712)): a, b = o.at[k]; M.put(a, b, repr(v))
    log('Loadzone GJ21 moved to level ground, with its shelter')
    # F16Temp is the template for the dynamic F-16 slots. It gets the password of F18Temp, so that nobody flies the template itself
    groups = {g['name']: g for co in m['coalition'].values() for c in co['country'].values() for g in (c.get('plane') or {}).get('group', {}).values()}
    f16 = groups['F16Temp']; assert 'password' not in f16
    a, b = f16.at['name']; M.put(a, b, lua('F16Temp', 0) + ',\n["password"] = ' + lua(groups['F18Temp']['password'], 0))
    log('F16Temp locked like F18Temp')
    # Red Factory 2 and the building on it go to the middle of map 4
    fz = byname['Red Factory 2']; dx, dy = -71737 - fz['x'], 789740 - fz['y']; moved = 0
    def shift(o):
        for k, by in (('x', dx), ('y', dy)): a, b = o.at[k]; M.put(a, b, repr(o[k] + by))
    for co in m['coalition'].values():
        for c in co['country'].values():
            for cat in ('static', 'vehicle'):
                for g in (c.get(cat) or {}).get('group', {}).values():
                    if g['name'] == 'RED  JTAC': a, b = g.at['name']; M.put(a, b, '"RED JTAC"'); log('renamed: RED JTAC')
                    if hypot(g['x'] - fz['x'], g['y'] - fz['y']) < 2500:
                        assert cat == 'static', g['name']
                        shift(g); moved += 1
                        for u in g['units'].values(): shift(u)
                        for r in ((g.get('route') or {}).get('points') or {}).values(): shift(r)
    shift(fz); log('Red Factory 2 moved with', moved, 'building(s)')
    key += 1
    new.update(name='campaignConfig', zoneId=key, y=base['y'] + 45000, properties=as_list({'key': k, 'value': v} for k, v in config.items()))
    if stock:
        assert len(stock) == 15, stock; key += 1
        extra.append({**new, 'name': 'stockConfig', 'zoneId': key, 'y': base['y'] + 50000, 'properties': as_list({'key': k, 'value': v} for k, v in stock.items())})
        limit_stock(files, stock, log, {NUMBERS[n]: v for n, v in only.items() if not n.startswith('FARP')}, only.get('FARP', ''),
            {NUMBERS[n] for k, v in config.items() if k.startswith('forward') for n in v.split(',') if n in only})
    if scoring:
        key += 1; extra.append({**new, 'name': 'killLogConfig', 'zoneId': key, 'y': base['y'] + 55000, 'properties': as_list({'key': k, 'value': v} for k, v in scoring.items())})
    key += 1; extra.append({**new, 'name': 'helpersConfig', 'zoneId': key, 'y': base['y'] + 60000, 'properties': as_list({'key': k, 'value': v} for k, v in shop.items())})
    for name, map_, at_, x, y, side, title, units, target, km, short in forces:
        assert target in byname, target; key += 1
        values = {'startForce': units, 'side': side, 'campaignMap': map_, 'title': title, 'roadTo': target, 'roadKm': km, 'whenShort': short}
        extra.append({**new, 'name': name, 'zoneId': key, 'radius': 300, 'x': byname[at_]['x'] if at_ else int(x), 'y': byname[at_]['y'] if at_ else int(y),
            'properties': as_list({'key': k, 'value': v} for k, v in values.items() if v)})
    log('ground forces:', len(forces))
    # each map has its own AWACS tracks. The groups start on those of startMap, awacs.lua moves them on the others
    for name, map_, x, y, heading, length, group in tracks:
        key += 1; x, y = int(x), int(y)
        values = {'awacs': group, 'campaignMap': map_, 'heading': heading, 'length': length}
        extra.append({**new, 'name': name, 'zoneId': key, 'radius': 1000, 'x': x, 'y': y, 'properties': as_list({'key': k, 'value': v} for k, v in values.items())})
        if map_ != config['startMap']: continue
        g = groups[group]; h = math.radians(int(heading)); half = int(length) * 500; points = g['route']['points']; assert len(points) == 2, group
        ends = [(x + s * math.cos(h) * half, y + s * math.sin(h) * half) for s in (-1, 1)]
        for o, end in [(points[1], 0), (points[2], 1), (g, 0)] + [(u, 0) for u in g['units'].values()]:
            for k, v in zip('xy', ends[end]): a, b = o.at[k]; M.put(a, b, repr(round(v, 3)))
        for u in g['units'].values():
            for k, v in (('heading', h), ('psi', -h)): a, b = u.at[k]; M.put(a, b, repr(v))
        log(group, 'moved to', name)
    n = max(zones) + 1; at = zones.end - 1
    at = M.text.rindex('\n', 0, at) + 1
    M.put(at, at, ''.join('\t\t\t[%d] = %s, -- end of [%d]\n' % (n + i, lua(z, 3), n + i) for i, z in enumerate([new] + extra)))
    a, b = m.at['currentKey']; M.put(a, b, str(key))

    # --- placed ground units
    sides = {'red': 'red', 'blue': 'blue', 'neutrals': 'neutral'}
    for side, co in m['coalition'].items():
        for c in co['country'].values():
            for g in (c.get('vehicle') or {}).get('group', {}).values():
                if g.get('lateActivation'): continue
                near = [n for n in want if n in byname and hypot(byname[n]['x'] - g['x'], byname[n]['y'] - g['y']) < 2500]
                supply = re.match(r'FARP_logistics_(red|blue)-\d+$', g['name'])
                clash = [n for n in near if want[n][1] != sides[side]]
                if supply or clash:
                    log('late   %s group %s at %s' % (side, g['name'], near))
                    if 'lateActivation' in g: a, b = g.at['lateActivation']; M.put(a, b, 'true')
                    else: M.put(g.start + 1, g.start + 1, '\n\t\t\t\t\t\t\t\t["lateActivation"] = true,')

    # --- scripts
    res = R.t; keyof = {v: k for k, v in res.items()}
    have = {os.path.basename(f).lower(): f for f in files if f.startswith('l10n/DEFAULT/') and f.endswith('.lua')}
    for d, _, fs in os.walk(repo + '/Scripts'):
        for f in fs:
            if f.lower() in have:
                data = open(os.path.join(d, f), 'rb').read(); old = files[have[f.lower()]]
                if data.replace(b'\r', b'') != old.replace(b'\r', b''): 
                    log('script updated:', f); data = data.replace(b'\r', b'') # keep the line ends the mission had
                    files[have[f.lower()]] = data.replace(b'\n', b'\r\n') if b'\r\n' in old else data
                del have[f.lower()]
    for f in have.values(): log('script kept as it is:', f)
    files['l10n/DEFAULT/campaign.lua'] = open(repo + '/Scripts/DML/campaign.lua', 'rb').read()
    num = max([m['maxDictId']] + [int(x) for k in res for x in re.findall(r'(\d+)$', str(k))]) + 1
    files['l10n/DEFAULT/startForce.lua'] = open(repo + '/Scripts/DML/startForce.lua', 'rb').read()
    files['l10n/DEFAULT/helpers.lua'] = open(repo + '/Scripts/DML/helpers.lua', 'rb').read()
    files['l10n/DEFAULT/awacs.lua'] = open(repo + '/Scripts/DML/awacs.lua', 'rb').read()
    files['l10n/DEFAULT/shelters.lua'] = open(repo + '/Scripts/DML/shelters.lua', 'rb').read()
    ck = 'ResKey_Action_%d' % num; num += 1; fk = 'ResKey_Action_%d' % num; num += 1; hk = 'ResKey_Action_%d' % num; num += 1; wk = 'ResKey_Action_%d' % num; num += 1; sk = 'ResKey_Action_%d' % num
    # kill recording: killPoints then killLog, right after cfxZones (docs/kill-database.md)
    kill = {}
    for f in ('killPoints.lua', 'killLog.lua'):
        if not os.path.exists(repo + '/Scripts/DML/' + f): log('!! not in the repo:', f); continue
        files['l10n/DEFAULT/' + f] = open(repo + '/Scripts/DML/' + f, 'rb').read()
        num += 1; kill['ResKey_Action_%d' % num] = f
    a, b = m.at['maxDictId']; M.put(a, b, str(num))
    R.put(res.end - 1, res.end - 1, ''.join('\t["%s"] = "%s",\n' % kv for kv in {ck: 'campaign.lua', fk: 'startForce.lua', hk: 'helpers.lua', wk: 'awacs.lua', sk: 'shelters.lua', **kill}.items())); R.done()
    files['l10n/DEFAULT/mapResource'] = R.text.encode()

    # --- load order: zones, persistence, campaign, the rest as it was
    pk, zk = keyof['persistence.lua'], keyof['cfxZones.lua']
    idx = next(i for i, r in m['trigrules'].items() if any(x.get('file') == pk for x in r['actions'].values()))
    rule = m['trigrules'][idx]; acts = list(rule['actions'].values())
    assert any(x.get('file') == zk for x in acts), 'cfxZones and persistence are in different triggers'
    p = next(x for x in acts if x.get('file') == pk); acts.remove(p)
    i = next(i for i, x in enumerate(acts) if x.get('file') == zk) + 1
    acts[i:i] = [{**p, 'file': k} for k in [*kill, pk, ck, fk, hk, wk, sk]]
    a, b = rule.at['actions']; M.put(a, b, lua(as_list(acts), 3).lstrip())
    line = m['trig']['actions'][idx]
    call = 'a_do_script_file(getValueResourceByKey(\\"%s\\"));'
    assert line.count(call % pk) == 1 and line.count(call % zk) == 1
    line = line.replace(call % pk, '').replace(call % zk, call % zk + ''.join(call % k for k in [*kill, pk, ck, fk, hk, wk, sk]))
    a, b = m['trig']['actions'].at[idx]; M.put(a, b, '"' + line + '"')
    M.done(); files['mission'] = M.text.encode()

    # --- write: same order and compression as the source, new file last
    with zipfile.ZipFile(dst, 'x', zipfile.ZIP_DEFLATED) as out:
        for name, data in files.items():
            info = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0)); info.compress_type = zipfile.ZIP_DEFLATED
            out.writestr(info, data)

    # --- read back: both copies of the trigger must agree, and nothing else may differ
    z = zipfile.ZipFile(dst); assert z.testzip() is None
    t = parse(z.read('mission').decode()); r = parse(z.read('l10n/DEFAULT/mapResource').decode())
    for i, rule in t['trigrules'].items():
        a = [x['file'] for x in rule['actions'].values() if x['predicate'] == 'a_do_script_file']
        assert a == re.findall(r'a_do_script_file\(getValueResourceByKey\(\\"(.+?)\\"\)', t['trig']['actions'][i]), i
        for f in a: assert 'l10n/DEFAULT/' + r[f] in files, f
        if a: log('trigger %s: %s' % (rule['comment'], ', '.join(r[f] for f in a)))
    for k in t:
        if t[k] != m[k]: log('changed section:', k)
    log('zones:', len(zones), '->', len(t['triggers']['zones']))

if __name__ == '__main__': main(*sys.argv[1:6])
