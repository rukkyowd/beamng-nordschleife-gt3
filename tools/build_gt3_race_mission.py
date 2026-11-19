"""GT3 race-mission factory: build a complete AI-vs-AI GT3 mission for any map.

Replicates the validated Nordschleife pipeline end to end. Stages (in order):

  prepare   BeamNG must be OPEN. Waits for the map in freeroam, spawns a
            Scintilla GT3, then exports the collision mesh (all detail LODs),
            navigation ribbon and vehicle dimensions into
            userfolder/temp/gt3_surface_model/ via the bundled MCP server.
  scaffold  Offline. Resamples the track centerline (navigation ribbon, or a
            dense --source-race) into a closed AI plan at --step spacing,
            generates curvature-based sector tunings and stamps the mission
            folder (race.race.json, script.lua, info.json, vehicle group,
            coast calibration) into this mod.
  corridor  Offline. Builds the physical corridor from the collision mesh
            (build_gt3_surface_corridor.py --mission <new>) which also emits
            barrier_survey_input.json for the in-game survey.
  survey    BeamNG must be OPEN on the map. Runs the gt3SurfaceSurvey
            extension over barrier_survey_input.json -> barriers.jsonl.
  final     Offline. patch_barrier_misses -> racing line -> speed envelope ->
            runtime compile; asserts footprintViolations==0 then writes
            surface_model.json into the mission folder.
  validate  Post-race telemetry scan: per-vehicle contact drops and slip
            clusters + lap progress.

Typical flows:
  game open, fresh map:
    python tools/build_gt3_race_mission.py prepare --map gheo_spa_2026
    python tools/build_gt3_race_mission.py scaffold --map gheo_spa_2026 --name 001-ScintillaSPA
    python tools/build_gt3_race_mission.py corridor --map gheo_spa_2026 --name 001-ScintillaSPA
    python tools/build_gt3_race_mission.py survey
    python tools/build_gt3_race_mission.py final   --map gheo_spa_2026 --name 001-ScintillaSPA
  ...then restart the game (mod rescan) and race the new mission.
  Survey + final can be chained: python ... survey --then-final --map gheo_spa_2026 --name ...
"""
import argparse
import json
import math
import re
import shutil
import subprocess
import sys
import time
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TEMPLATES = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
REPORTS = ROOT / 'reports/surface_model'
USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'
LIVE = USER / 'temp/gt3_surface_model'
MCP_URL = 'http://127.0.0.1:29292/mcp'

# Curvature regime templates (numbers proven on the Nordschleife campaign).
CLASS_TUNINGS = {
    'straight': dict(name_suffix='Fast Sweeps', agg=1.18, tf=1.85, kv=0.65, fric=1.02, paceGain=1.00),
    'fast':     dict(name_suffix='Fast Sweeps', agg=1.15, tf=2.00, kv=0.62, fric=1.03, paceGain=1.03),
    'medium':   dict(name_suffix='Flowing Curves', agg=1.12, tf=1.95, kv=0.60, fric=1.01, paceGain=1.03),
    'slow':     dict(name_suffix='Braking & Corners', agg=1.03, tf=1.90, kv=0.56, fric=0.95, paceGain=1.03),
}


def info(msg):
    print(f'[gt3-mission] {msg}', flush=True)


def die(msg):
    raise SystemExit(f'[gt3-mission] ERROR: {msg}')


def mission_dir(args):
    return ROOT / 'gameplay/missions' / args.map / 'aiRace' / args.name


def require_scaffold(args):
    d = mission_dir(args)
    if not (d / 'race.race.json').is_file():
        die(f'{d} missing race.race.json; run stage `scaffold` first')
    return d


# ---------------------------------------------------------------------------
# geometry: closed-loop resample + curvature sectors


def resample_loop(points, step):
    """Closed-loop resample of [(x,y,z)] at fixed spacing."""
    n = len(points)
    acc = [0.0]
    for i in range(1, n + 1):
        a, b = points[i - 1], points[i % n]
        acc.append(acc[-1] + math.dist(a, b))
    total = acc[-1]
    if total < 10 * step:
        raise SystemExit(f'loop length {total:.0f}m too short for {step}m steps')
    samples = []
    seg = 0
    for target in [step * i for i in range(int(round(total / step)))]:
        while seg + 1 < n + 1 and acc[seg + 1] < target:
            seg += 1
        a, b = points[seg % n], points[(seg + 1) % n]
        d = acc[seg + 1] - acc[seg]
        t = (target - acc[seg]) / d if d > 1e-9 else 0.0
        samples.append([a[k] + (b[k] - a[k]) * t for k in range(3)])
    return samples, total


def curvature_per_node(pts):
    n = len(pts)
    ks = []
    for i in range(n):
        a, b, c = pts[(i - 1) % n], pts[i], pts[(i + 1) % n]
        ab = (b[0] - a[0], b[1] - a[1])
        bc = (c[0] - b[0], c[1] - b[1])
        ac = (c[0] - a[0], c[1] - a[1])
        lab, lbc, lac = math.hypot(*ab) or 1e-9, math.hypot(*bc) or 1e-9, math.hypot(*ac) or 1e-9
        cross = ab[0] * bc[1] - ab[1] * bc[0]
        area2 = lab * lbc * lac
        ks.append(abs(2 * cross / area2) if area2 > 1e-9 else 0.0)
    return ks


def step_guess(pts):
    total = sum(math.dist(pts[i], pts[(i + 1) % len(pts)]) for i in range(len(pts)))
    return total / len(pts)


def generate_sectors(pts):
    """Rolling max-curvature regimes -> SECTOR_TUNINGS-style rows."""
    ks = curvature_per_node(pts)
    n = len(pts)
    window = max(6, int(round(120.0 / step_guess(pts))))
    classes = []
    for i in range(n):
        kmax = max(ks[j % n] for j in range(i - window // 3, i + window))
        if kmax <= 0.001:
            classes.append('straight')
        elif kmax <= 0.0025:
            classes.append('fast')
        elif kmax <= 0.007:
            classes.append('medium')
        else:
            classes.append('slow')
    # median filter over +/- nodes to drop single-node flickers
    filtered = classes[:]
    for i in range(n):
        votes = [classes[(i + d) % n] for d in (-4, -2, -1, 0, 1, 2, 4)]
        filtered[i] = max(set(votes), key=votes.count)
    classes = filtered
    # contiguous runs; merge short stubs (<6 nodes) into predecessor
    runs = []
    for i in range(n):
        if classes[i] != (runs[-1][0] if runs else None):
            runs.append([classes[i], i, i])
        else:
            runs[-1][2] = i
    merged = []
    for idx, (cls, a, b) in enumerate(runs):
        if merged and (b - a + 1) < 6 and idx > 0:
            merged[-1][2] = b
        else:
            merged.append([cls, a, b])
    name_counts = {}
    out = []
    for cls, a, b in merged:
        t = CLASS_TUNINGS[cls]
        name_counts[cls] = name_counts.get(cls, 0) + 1
        out.append({'from': a, 'to': b, 'name': f'{t["name_suffix"]} {chr(64 + name_counts[cls])}.0',
                    'agg': t['agg'], 'tf': t['tf'], 'kv': t['kv'], 'fric': t['fric'], 'paceGain': t['paceGain']})
    return out


# ---------------------------------------------------------------------------
# scaffold stage


def scaffold(args):
    out_dir = mission_dir(args)
    if out_dir.exists() and not args.force:
        die(f'{out_dir} exists (use --force to overwrite)')
    centers, start_positions = None, None
    if args.source_race:
        j = json.loads(Path(args.source_race).read_text())
        src_pts = [p['pos'] for p in j['pathnodes']]
        start_positions = j.get('startPositions')
        info(f'source race: {len(src_pts)} pathnodes')
        if len(src_pts) < args.min_pathnodes and not args.allow_sparse:
            die(f'--source-race has only {len(src_pts)} pathnodes (<{args.min_pathnodes}); '
                'capture the navigation ribbon and use it instead (default), or pass --allow-sparse')
        centers, _ = resample_loop(src_pts, args.step)
        widths = [10.0] * len(centers)
        laterals = None
    else:
        ribbon = LIVE / 'navigation_ribbon.json'
        if not ribbon.exists():
            die(f'no navigation ribbon at {ribbon}; run stage `prepare` first (or pass --source-race)')
        data = json.loads(ribbon.read_text())
        level = data.get('level', '')
        if level and args.map not in level.split('/')[-1].split('.')[0]:
            die(f'ribbon belongs to level {level!r}, not {args.map}; re-run `prepare` on the correct map')
        edges = data['edges']
        info(f"ribbon: {len(edges)} edges, level {level!r}")
        mid = [e['middle'] for e in edges]
        centers, _ = resample_loop(mid, args.step)
        widths, laterals = [], []
        for p in centers:
            d = min(edges, key=lambda e: math.dist(p, e['middle']))
            widths.append(math.dist(d['left'], d['right']))
            laterals.append([d['left'][k] - d['middle'][k] for k in range(3)])
    info(f'resampled {len(centers)} nodes @ {step_guess(centers):.1f}m')
    sectors = generate_sectors(centers)
    info(f'generated {len(sectors)} sector rows')

    # laterals: nearest-edge left direction (per-node); else axis fallback
    if laterals is None:
        laterals = [[0, 0, 1]] * len(centers)
    pathnodes = []
    for i, (p, lat, w) in enumerate(zip(centers, laterals, widths)):
        a = centers[(i - 1) % len(centers)]
        b = centers[(i + 1) % len(centers)]
        tx, ty, tz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        lt = math.hypot(tx, ty, tz) or 1e-9
        tx, ty, tz = tx / lt, ty / lt, tz / lt
        dot = lat[0] * tx + lat[1] * ty + lat[2] * tz
        nrx, nry, nrz = lat[0] - dot * tx, lat[1] - dot * ty, lat[2] - dot * tz
        lnn = math.hypot(nrx, nry, nrz)
        if lnn < 1e-6:
            nrx, nry, nrz = 0.0, 0.0, 1.0
        sector = next(s for s in sectors if s['from'] <= i <= s['to'])
        pathnodes.append({
            'customFields': {'names': {}, 'tags': {}, 'types': {}, 'values': {
                'sectorName': sector['name'],
                'aiAggression': sector['agg'],
                'turnForceCoef': sector['tf'],
            }},
            'mode': 'manual', 'name': f'Pathnode {i}',
            'navRadiusScale': 1,
            'normal': [nrx / lnn, nry / lnn, nrz / lnn],
            'oldId': i, 'pos': p,
            'radius': max(6.0, w / 2.0),
            'recovery': -1, 'reverseRecovery': -1,
            'sidePadding': [1, 3], 'useAsSplit': (sector['from'] == i),
            'visible': True,
        })
    segments = [{'from': i, 'to': (i + 1) % len(pathnodes)} for i in range(len(pathnodes))]
    if not start_positions:
        n0, n1 = centers[0], centers[1 % len(centers)]
        yaw = math.atan2(n1[1] - n0[1], n1[0] - n0[0])
        rot = [0.0, 0.0, math.sin(yaw / 2), math.cos(yaw / 2)]
        grid_back = max(2, int(round(7.0 / step_guess(centers))))
        start_positions = [{
            'done': False, 'name': f'start{i}',
            'pos': list(centers[(0 - i * grid_back) % len(centers)]),
            'rot': rot, 'smoothing': 1, 'lag': i,
        } for i in range(2)]
    race = {
        'authors': [], 'classification': 'racing', 'date': int(time.time()),
        'defaultLaps': args.laps, 'forwardPrefabs': [], 'hideMission': False,
        'name': args.title or args.name.replace('-', ' ').lstrip('0123456789 '),
        'pacenotes': [], 'pathnodes': pathnodes, 'prefabs': [],
        'reversePrefabs': [], 'reverseStartPosition': [],
        'rollingReverseStartPosition': [], 'rollingStartPosition': [],
        'description': f'GT3 AI race plan for {args.map} ({len(pathnodes)} nodes @ {step_guess(centers):.0f}m)',
        'difficulty': 'medium', 'endNode': len(pathnodes) - 1,
        'startNode': 0, 'simplifyAiPath': False,
        'startPositions': start_positions,
        'segments': segments,
    }
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / 'race.race.json').write_text(json.dumps(race, indent=1))
    info(f'wrote race.race.json ({len(pathnodes)} nodes, {len(start_positions)} grid slots)')

    write_script(args, out_dir)
    write_info(args, out_dir)
    for f in ('racers.vehGroup.json', 'coast_calibration.json'):
        src = TEMPLATES / f
        if src.exists():
            shutil.copy2(src, out_dir / f)
            info(f'copied {f}')
    info(f'scaffold complete -> {out_dir}')


def write_tuning_rows(sectors):
    rows = []
    for s in sectors:
        rows.append('  {{ from = {from}, to = {to}, name = "{name}", agg = {agg}, tf = {tf}, kv = {kv}, fric = {fric}, paceGain = {paceGain} }},'
                    .format(**s))
    return rows


def write_script(args, out_dir):
    src = (TEMPLATES / 'script.lua').read_text(encoding='utf-8')
    # Bake the validated posture: the surface model line/force hooks and the
    # AI-vs-AI roster are load-bearing for every mission this factory stamps
    # (an experimental off-flip in the template must not propagate silently).
    src = re.sub(r'local SURFACE_LINE_ENABLED=\w+', 'local SURFACE_LINE_ENABLED=true', src)
    src = re.sub(r'local SURFACE_FORCE_ENABLED=\w+', 'local SURFACE_FORCE_ENABLED=true', src)
    src = re.sub(r'local ALL_AI_MODE=\w+', 'local ALL_AI_MODE=true', src)
    model_path = f'/gameplay/missions/{args.map}/aiRace/{args.name}/surface_model.json'
    src = re.sub(r"local SURFACE_MODEL_PATH='[^']*'", f"local SURFACE_MODEL_PATH='{model_path}'", src)
    for old, new in (
        ('mods/unpacked/scintillagt3races/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json',
         f'mods/unpacked/scintillagt3races/gameplay/missions/{args.map}/aiRace/{args.name}/race.race.json'),
        ('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json',
         f'/gameplay/missions/{args.map}/aiRace/{args.name}/race.race.json'),
        ('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/coast_calibration.json',
         f'/gameplay/missions/{args.map}/aiRace/{args.name}/coast_calibration.json'),
    ):
        # the bare path is a suffix of the mods-fallback path: longest first, no hard guard
        src = src.replace(old, new)
    if f'/gameplay/missions/{args.map}/aiRace/{args.name}/' not in src:
        die('script.lua path substitution produced no mission-relative references; template drifted')
    race = json.loads((out_dir / 'race.race.json').read_text())
    sectors = generate_sectors([n['pos'] for n in race['pathnodes']])
    lines = src.split('\n')
    try:
        start_idx = next(i for i, l in enumerate(lines) if l.startswith('local SECTOR_TUNINGS = {'))
    except StopIteration:
        die('template script.lua: SECTOR_TUNINGS not found')
    end_idx = next((i for i in range(start_idx, len(lines)) if lines[i].rstrip() == '}'), None)
    if end_idx is None or end_idx <= start_idx:
        die('template script.lua: SECTOR_TUNINGS closing brace not found')
    rows = write_tuning_rows(sectors)
    # Lua syntax: drop the trailing comma on the last row before the closing brace
    rows[-1] = rows[-1].rstrip(',\n').rstrip(',') if rows[-1].endswith(',') else rows[-1]
    if rows[-1].rstrip().endswith(','):
        rows[-1] = rows[-1].rstrip()[:-1]
    block = ['-- Auto-generated curvature sectors for ' + args.map,
             f'-- ({len(sectors)} segments @ {args.step:.0f}m plan; hand-tune like the Nordschleife table as needed)',
             'local SECTOR_TUNINGS = {'] + rows + ['}', '']
    lines[start_idx:end_idx + 1] = block
    (out_dir / 'script.lua').write_text('\n'.join(lines), encoding='utf-8')
    info(f'wrote script.lua ({len(sectors)} sectors, paths -> {args.name})')


def write_info(args, out_dir):
    base = json.loads((TEMPLATES / 'info.json').read_text())
    base['name'] = args.title or args.name.replace('-', ' ')
    base['description'] = (f'GT3 race on {args.map}. Race {args.laps} lap(s) in equal Scintilla GT3 '
                           'machinery with deterministic racecraft intelligence.')
    race_file = f'/gameplay/missions/{args.map}/aiRace/{args.name}/race.race.json'
    base['missionTypeData']['raceFile'] = race_file
    base['missionTypeData']['startText'] = (f'{args.laps} lap(s) against 2 Civetta Scintilla GT3 opponents. '
                                            'Maximum uncapped aggression (2.00), unrestricted engine, and live telemetry.')
    base['missionTypeData']['playerStartIndex'] = 1
    base['startTrigger'] = {'level': args.map, 'pos': base['startTrigger']['pos'],
                            'rot': base['startTrigger']['rot'], 'radius': 15, 'type': 'coordinates'}
    replaced = False
    for layer_dir in base['layers']:
        if 'gheo_nordschleife_2026/aiRace/001-Scintilla' in layer_dir['dir']:
            layer_dir['dir'] = layer_dir['dir'].replace(
                'gheo_nordschleife_2026/aiRace/001-Scintilla', f'{args.map}/aiRace/{args.name}')
            replaced = True
        layer_dir['isMissionFolderDir'] = layer_dir['dir'].endswith(f'/aiRace/{args.name}/')
        if layer_dir['isMissionFolderDir']:
            layer_dir['isMissionTypeDir'] = False
    if not replaced:
        die('template info.json layers missing the mission folder entry')
    # startTrigger must sit on the new mission's grid, not the Nords grid
    race = json.loads((out_dir / 'race.race.json').read_text())
    sp = race['startPositions'][0]
    base['startTrigger']['pos'] = sp['pos']
    base['startTrigger']['rot'] = sp['rot']
    (out_dir / 'info.json').write_text(json.dumps(base, indent=1))
    info('wrote info.json')


# ---------------------------------------------------------------------------
# prepare + survey stages (game-side via the bundled MCP server)


def rpc(method, params=None, timeout=30):
    request = urllib.request.Request(MCP_URL, data=json.dumps({
        'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}
    }).encode(), headers={'Content-Type': 'application/json', 'Accept': 'application/json, text/event-stream'})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        result = json.load(response)
    if 'error' in result:
        raise RuntimeError(result['error'])
    return result['result']


def lua_call(code, timeout=180):
    result = rpc('tools/call', {'name': 'run_lua', 'arguments': {'code': code}}, timeout=timeout)
    if result.get('isError'):
        raise RuntimeError(result)
    text = '\n'.join(c['text'] for c in result.get('content', []) if c['type'] == 'text')
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


def game_state():
    return lua_call("""
local vehicles={}
for _,veh in ipairs(getAllVehicles() or {}) do vehicles[#vehicles+1]=veh:getID()..':'..tostring(veh:getJBeamFilename()) end
return jsonEncode({level=tostring(getMissionLevelIdentifier and getMissionLevelIdentifier() or getCurrentLevelIdentifier()),
  vehicles=vehicles})
""")


def wait_for_level(args):
    try:
        rpc('tools/list', {}, timeout=10)
    except Exception as err:
        die(f'BeamNG MCP not reachable at {MCP_URL} ({err}). Start the game (0.40 bundles the MCP server).')
    for attempt in range(int(args.wait_level_minutes * 4)):
        try:
            st = game_state()
        except Exception as err:
            info(f'bridge hiccup ({err}); retrying')
            time.sleep(15)
            continue
        level = str(st.get('level', ''))
        if args.map in level:
            info(f'level active: {level}')
            return st
        if attempt == 0:
            info(f'game is on {level!r}; load the {args.map} map in freeroam (waiting {args.wait_level_minutes} min) ...')
        time.sleep(15)
    die(f'level {args.map} not active after waiting')


def ensure_scintilla():
    st = game_state()
    for v in st.get('vehicles', []):
        if 'scintilla' in v.lower():
            info(f'scintilla already present: {v}')
            return int(v.split(':')[0])
    lua_call("""
local pos=vec3(0,0,0)
local road=scenetree.findObject('aiRoad')
if road and road.getEdgeCount and road:getEdgeCount()>0 then
  pos=road:getMiddleEdgePosition(math.floor(road:getEdgeCount()*0.02)); pos.z=pos.z+1.0
end
local ok,err=pcall(function()
  core_vehicle_manager.spawnNewVehicle('scintilla',{position=pos,
    config='vehicles/scintilla/sro_gt3_sequential.pc', color='gold', mode='freeroam'})
end)
return jsonEncode({ok=ok,error=tostring(err),pos=tostring(pos)})
""")
    time.sleep(6)
    st = game_state()
    for v in st.get('vehicles', []):
        if 'scintilla' in v.lower():
            info(f'spawned {v}')
            return int(v.split(':')[0])
    die('could not spawn a Scintilla automatically; spawn `scintilla / sro_gt3_sequential` in freeroam and re-run this stage')


def find_colmesh():
    res = lua_call("""
local found={}
for _,id in ipairs(scenetree.findClassObjects('TSStatic')) do
  local o=scenetree.findObject(id)
  local sn=string.lower(o.shapeName or '')
  if string.find(sn,'colmesh',1,true) or string.find(sn,'collision',1,true) or string.find(sn,'_col%.',1,false) then
    found[#found+1]={id=o:getID(),shape=o.shapeName,pos=o:getPosition():toTable(),tex=tostring(o:getTransform())}
  end
end
return jsonEncode({candidates=found})
""") or {}
    candidates = res.get('candidates', [])
    if not candidates:
        die('no TSStatic colmesh/collision shape found on this map; extend find_colmesh() name filters')
    if len(candidates) > 1:
        info(f'multiple colmesh candidates: {[c["shape"] for c in candidates]}; using the first listed (verify in collision_scene.json)')
    return candidates[0]


def export_collision(colmesh):
    identity = '1, 0, 0, 255\n0, 1, 0, 255\n0, 0, 1, 255\n'
    tex = colmesh['tex']
    if not tex.endswith(identity):
        numbers = [float(x) for x in re.findall(r'[-0-9.]+', tex)][:9]
        rotation = [numbers[0], numbers[1], numbers[2], numbers[4], numbers[5], numbers[6], numbers[8], numbers[9], numbers[10]] if len(numbers) >= 11 else None
        identity_r = [1, 0, 0, 0, 1, 0, 0, 0, 1]
        if not rotation or any(abs(a - b) > 1e-4 for a, b in zip(rotation, identity_r)) or any(abs(numbers[i] - (255 if i % 4 == 3 else 0)) > 1e-6 for i in range(min(11, len(numbers)))):
            die(f"colmesh transform is not the identity convention the tools assume:\n{tex}\n"
                'Nords colmesh sat at identity; extend load_collision() scene support before proceeding')
    scene = {
        'source': colmesh['shape'], 'ok': True, 'result': 'true',
        'objects': [{'id': colmesh['id'], 'shape': colmesh['shape'], 'position': colmesh['pos'],
                     'scale': [1, 1, 1], 'rotationMatrix': tex, 'materials': []}],
    }
    (LIVE / 'collision_scene.json').write_text(json.dumps(scene, indent=1))
    info(f"collision_scene: {scene['source']}")
    stem = colmesh['shape'].split('/')[-1].split('.')[0].lower()
    exports = {'exports': [], 'source': scene['source']}
    for detail in range(12):
        out = f'/temp/gt3_surface_model/collision_{detail:02d}.gltf'
        res = lua_call(f"""
local ok,result=pcall(function() return exportShapeToGltf({_q(colmesh['shape'])},{_q(out)},{detail},'') end)
return jsonEncode({{ok=ok,result=tostring(result),output={_q(out)},detail={detail}}})
""")
        if isinstance(res, str):
            res = {'ok': True, 'result': res, 'output': out, 'detail': detail}
        if not res.get('ok'):
            info(f"detail {detail}: export stopped ({res.get('result', '?')})")
            break
        exports['exports'].append({'detail': {'meshName': 'Colmesh', 'name': f'Collision-{detail + 1}',
                                             'objectDetailNum': detail, 'size': -(detail + 1), 'subShapeNum': 0},
                                   'ok': True, 'result': 'true', 'output': out})
        info(f'detail {detail} -> collision_{detail:02d}.gltf')
    if not exports['exports']:
        die('collision export produced no details')
    (LIVE / 'exports.json').write_text(json.dumps(exports, indent=1))
    also = f'/temp/gt3_surface_model/{stem}_collision.gltf'
    lua_call(f"local ok,r=pcall(function() return exportShapeToGltf({_q(colmesh['shape'])},{_q(also)},0,'') end); return jsonEncode({{ok=ok}})")
    info(f"primary export -> {also}")


def _q(s):
    return "'" + str(s).replace("'", "\\'") + "'"


def export_ribbon():
    res = lua_call("""
local edges={}
local obj=scenetree.findObject('aiRoad')
local used='aiRoad'
if not (obj and obj.getEdgeCount and obj:getEdgeCount()>3) then
  obj=nil
  for _,cls in ipairs({'CatmullRomTexas','BeamNGRoad','StaticRoad','Road'}) do
    for _,id in ipairs(scenetree.findClassObjects(cls) or {}) do
      local o=scenetree.findObject(id)
      if o and o.getEdgeCount and o:getEdgeCount()>50 then obj=o;used=cls..'/'..tostring(id) break end
    end
    if obj then break end
  end
end
assert(obj,'navigation road not found (checked aiRoad, CatmullRomTexas, BeamNGRoad, StaticRoad, Road)')
local function xyz(p) return {p.x,p.y,p.z} end
for i=0,obj:getEdgeCount()-1 do
  edges[#edges+1]={index=i,left=xyz(obj:getLeftEdgePosition(i)),middle=xyz(obj:getMiddleEdgePosition(i)),right=xyz(obj:getRightEdgePosition(i))}
end
local data={schemaVersion=1,level=tostring(getCurrentLevelIdentifier()),road=tostring(used),exportedUtc=os.date('!%Y-%m-%dT%H:%M:%SZ'),edges=edges}
jsonWriteFile('/temp/gt3_surface_model/navigation_ribbon.json',data,true)
return jsonEncode({road=tostring(used),edges=#edges})
""")
    info(f"ribbon: {res}" if not isinstance(res, dict) else f"ribbon: {res.get('edges')} edges on {res.get('road')}")


def export_dims(vehicle_id):
    res = lua_call(f"""
local vehicle=be:getObjectByID({vehicle_id})
assert(vehicle,'vehicle gone')
local data=assert(core_vehicle_manager.getVehicleData(vehicle:getID()))
local mass=0
for _,node in pairs(data.vdata.nodes or {{}}) do mass=mass+(node.nodeWeight or 0) end
local result={{vehicleModel=vehicle:getJBeamFilename(),vehicleConfig=vehicle:getField('partConfig',''),
  widthM=vehicle:getInitialWidth(),lengthM=vehicle:getInitialLength(),heightM=vehicle:getInitialHeight(),
  nodeMassKg=mass,source='fresh spawned Scintilla GT3 engine initial dimensions and summed loaded node weights'}}
jsonWriteFile('/temp/gt3_surface_model/vehicle_dimensions.json',result,true)
return jsonEncode(result)
""")
    info('vehicle_dimensions.json written')


def prepare(args):
    wait_for_level(args)
    vehicle = ensure_scintilla()
    export_ribbon()
    export_collision(find_colmesh())
    export_dims(vehicle)
    missing = [f for f in ('navigation_ribbon.json', 'collision_scene.json', 'exports.json',
                           'vehicle_dimensions.json') if not (LIVE / f).exists()]
    if missing:
        die(f'prepare incomplete; missing {missing} in {LIVE}')
    info(f'prepare complete -> {LIVE}')


def survey(args):
    if not (LIVE / 'barrier_survey_input.json').exists():
        die('barrier_survey_input.json missing; run stage `corridor` first (corridor emits the survey input)')
    lua_call("""
extensions.load('gt3SurfaceSurvey')
assert(gt3SurfaceSurvey,'Survey extension unavailable (load the scintillagt3races mod first)')
return jsonEncode(gt3SurfaceSurvey.start('/temp/gt3_surface_model/barrier_survey_input.json',
  '/temp/gt3_surface_model/barriers.jsonl'))
""")
    info('survey started')
    deadline = time.time() + args.survey_timeout_minutes * 60
    target = LIVE / 'barriers.jsonl'
    last_size = -1
    while time.time() < deadline:
        time.sleep(20)
        st = lua_call("return jsonEncode(gt3SurfaceSurvey and gt3SurfaceSurvey.status() or {state='missing'})")
        if isinstance(st, dict) and st.get('state') == 'complete':
            info(f"survey complete: {st}")
            break
        if isinstance(st, dict) and st.get('state') == 'failed':
            die(f'survey failed: {st.get("error")}')
        if target.exists() and target.stat().st_size != last_size:
            last_size = target.stat().st_size
            with target.open() as f:
                rows = sum(1 for _ in f)
            total = len(json.loads((LIVE / 'barrier_survey_input.json').read_text()))
            info(f'survey rows {rows}/{total} ({st.get("next", "?") if isinstance(st, dict) else "?"})')
    else:
        die('survey timeout; poll gt3SurfaceSurvey.status() in game')
    info(f'survey output -> {target}')


# ---------------------------------------------------------------------------
# corridor + final stages (offline)


def run_py(script, extra=None):
    cmd = [sys.executable, str(ROOT / 'tools' / script)] + (extra or [])
    info(f'>> {script} {" ".join(extra or [])}')
    res = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True)
    out = (res.stdout or '').strip()
    if out:
        print('[py] ' + out[-3000:])
    if res.returncode != 0:
        print((res.stderr or '')[-3000:])
        die(f'{script} failed (exit {res.returncode})')


def backup_reports():
    if REPORTS.exists():
        stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')
        backup = ROOT / 'reports/surface_model_backup' / stamp
        backup.mkdir(parents=True, exist_ok=True)
        for f in REPORTS.glob('*.json'):
            shutil.copy2(f, backup / f.name)
        info(f'existing reports backed up -> {backup}')


def corridor(args):
    mission = require_scaffold(args)
    backup_reports()
    run_py('build_gt3_surface_corridor.py', ['--mission', str(mission / 'race.race.json')])
    report = json.loads((REPORTS / 'corridor.json').read_text())
    info(f"corridor: {report['lengthM']:.0f}m, stationStep {report['stationStepM']:.2f}m, "
         f"unresolved {report['unresolvedStations']}/{len(report['stations'])}")
    if not (LIVE / 'barrier_survey_input.json').exists():
        die('corridor did not emit barrier_survey_input.json')
    info('survey input ready for the in-game `survey` stage')


def final(args):
    mission = require_scaffold(args)
    cap = REPORTS / 'capability.json'
    if args.capability_source and Path(args.capability_source).is_file():
        shutil.copy2(args.capability_source, cap)
        info(f'capability.json <- {args.capability_source}')
    elif not cap.exists():
        die(f'{cap} missing; pass --capability-source (vehicle calibration, reused across maps)')
    evidence = REPORTS / 'capability_evidence.jsonl'
    if not evidence.exists():
        die(f'{evidence} missing; pass --capability-source or copy the Nords campaign artifacts '
            '(report dir backup restores them)')
    if not (LIVE / 'barriers.jsonl').exists():
        die('barriers.jsonl missing; run the in-game `survey` stage first')
    run_py('patch_barrier_misses.py')
    run_py('build_gt3_surface_line.py')
    run_py('build_gt3_surface_speed.py', ['--mission', str(mission)])
    line = json.loads((REPORTS / 'line_candidate.json').read_text())
    if not (line.get('optimizer', {}).get('success') and
            line.get('validation', {}).get('footprintViolations') == 0):
        die('line checkpoint failed asserts')
    run_py('compile_gt3_surface_runtime.py', ['--mission', str(mission)])
    info(f'compute complete -> {mission / "surface_model.json"}')


# ---------------------------------------------------------------------------
# validate stage


def scan_telemetry(path):
    rows = []
    with path.open('r', encoding='utf-8', errors='replace') as f:
        for line in f:
            if not line.strip():
                continue
            try:
                o = json.loads(line)
            except json.JSONDecodeError:
                continue
            if o.get('type') == 'sample':
                rows.append(o)
    rows.sort(key=lambda r: r.get('simTime') or 0)
    drops, slips = [], []
    for i in range(2, len(rows)):
        a, c = rows[i - 2], rows[i]
        if a.get('speedKph') is not None and c.get('speedKph') is not None and c['speedKph'] < a['speedKph'] - 8:
            drops.append((c.get('simTime'), a['speedKph'] - c['speedKph'], c.get('surfaceStationM')))
    for r in rows:
        slip = r.get('bodySlipAngleDeg')
        if slip is not None and abs(slip) > 20:
            slips.append((r.get('simTime'), slip, r.get('surfaceStationM')))
    return dict(file=path.name, rows=len(rows),
                seconds=(rows[-1].get('simTime') or 0) if rows else 0,
                max_station=max((r.get('surfaceStationM') or 0) for r in rows) if rows else 0,
                drops=drops, slips=slips)


def validate(args):
    files = sorted(USER.glob('gt3_fulltelemetry_*_veh_*.jsonl'), key=lambda p: p.stat().st_mtime, reverse=True)
    if args.run:
        files = [f for f in files if args.run in f.name]
    runs = {}
    for f in files:
        run_part = f.name.split('_veh_')[0]
        runs.setdefault(run_part, []).append(f)
    if not runs:
        die('no gt3_fulltelemetry_*.jsonl files found; race a session first (or pass --run <id>)')
    checks = [scan_telemetry(f) for run_files in list(runs.values())[:2] for f in run_files]
    for c in checks:
        info(f"{c['file']}: {c['rows']} rows, {c['seconds']:.1f}s, maxStation {c['max_station']:.0f}, "
             f"drops {len(c['drops'])}, slip>20deg {len(c['slips'])}")
        for t, d, st in c['drops'][:8]:
            info(f'    drop t={t} -{d:.0f}kph st={st}')
        for t, s, st in c['slips'][:8]:
            info(f'    slip  t={t} {s:.0f}deg st={st}')
    flagged = [c for c in checks if c['drops'] or c['slips']]
    if flagged:
        info('verdict: flagged regions above - check the stations against the sector table / junction merges')
    else:
        info('verdict: no hard contacts or big slips flagged in these runs')


# ---------------------------------------------------------------------------


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('stage', choices=['prepare', 'scaffold', 'corridor', 'survey', 'final', 'validate', 'all'])
    ap.add_argument('--map', default='gheo_spa_2026', help='level id of the target map')
    ap.add_argument('--name', default='001-ScintillaSPA', help='mission folder name under aiRace/')
    ap.add_argument('--title', default=None, help='mission display name')
    ap.add_argument('--step', type=float, default=20.0, help='dense plan node spacing (m)')
    ap.add_argument('--laps', type=int, default=1)
    ap.add_argument('--force', action='store_true', help='overwrite an existing mission folder')
    ap.add_argument('--source-race', default=None, help='dense race.race.json path (offline scaffold without capture)')
    ap.add_argument('--min-pathnodes', type=int, default=50)
    ap.add_argument('--allow-sparse', action='store_true')
    ap.add_argument('--mcp-url', default=MCP_URL)
    ap.add_argument('--wait-level-minutes', type=float, default=15.0)
    ap.add_argument('--survey-timeout-minutes', type=float, default=30.0)
    ap.add_argument('--capability-source', default=None,
                    help='capability.json to reuse (vehicle-specific; e.g. the Nords campaign one)')
    ap.add_argument('--run', default=None, help='telemetry run id filter for validate')
    ap.add_argument('--then-final', action='store_true',
                    help="(with stage `survey`) continue straight into `final` once the survey completes")
    args = ap.parse_args()
    stages = {
        'prepare': prepare, 'scaffold': scaffold, 'corridor': corridor,
        'survey': survey, 'final': final, 'validate': validate,
    }
    if args.stage == 'all':
        prepare(args)
        scaffold(args)
        corridor(args)
        survey(args)
        final(args)
        info('done. restart the game, verify the mission appears, race it, then run `validate`.')
    else:
        stages[args.stage](args)
        if args.stage == 'survey' and args.then_final:
            final(args)


if __name__ == '__main__':
    main()
