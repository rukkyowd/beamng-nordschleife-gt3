"""Compare actual surveyed footprint and grip before a repeat-lap departure."""
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
USER = ROOT.parents[2]
run = '20261114T173916Z_5195376'
capture = USER / f'gt3_fulltelemetry_{run}_veh_99960.jsonl'
profile = json.loads((ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json').read_text())
lua = LuaRuntime(unpack_returned_tuples=True)
surface = lua.execute((ROOT / 'lua/common/gt3/nativeSurface650.lua').read_text())
context = dict(mapVerified=True, level=profile['level'], sourceHash=profile['sourceHashes']['line_candidate.json'], widthM=profile['vehicle']['widthM'], lengthM=profile['vehicle']['lengthM'])
assert surface.configure(lua.table_from(profile, recursive=True), 'scintilla', 'sro_gt3_sequential', lua.table_from(context))
rows = []
for line in capture.open():
    row = json.loads(line)
    t = row.get('simTime', -1)
    if not (60 <= t <= 72 or 505 <= t <= 514):
        continue
    if int(t * 5) == int((t - .04) * 5):
        continue
    front, direction, up = (row[k] for k in ('frontPosXYZ', 'dirVecXYZ', 'upVecXYZ'))
    right = [direction[1]*up[2]-direction[2]*up[1], direction[2]*up[0]-direction[0]*up[2], direction[0]*up[1]-direction[1]*up[0]]
    footprint = surface.footprint(lua.table_from(front), lua.table_from(direction), lua.table_from(right), profile['vehicle']['widthM'], profile['vehicle']['lengthM'])
    item = {k: row.get(k) for k in ('simTime', 'nearestNodeId', 'speedKph', 'bodySlipAngleDeg', 'throttle', 'brake', 'nativeThermalGripMultiplier', 'staticFrictionCoef', 'measuredGrip')}
    item['surveyedFootprint'] = {k: footprint[k] for k in ('complete', 'minClearanceL', 'minClearanceR')}
    rows.append(item)
output = ROOT / 'reports/pace_stability_recovery/repeat_departure_audit.json'
output.write_text(json.dumps(dict(run=run, rows=rows, limitation='Surveyed geometric footprint, not individual tire contact material. Negative clearance identifies departure from the surveyed allowed corridor.'), indent=2)+'\n')
for row in rows:
    if row['simTime'] > 510:
        print(json.dumps(row))
