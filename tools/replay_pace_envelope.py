"""Counterfactual preview targets on a fixed trajectory, not a lap simulation."""
import collections
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
USER=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'
RUN='20261107T204154Z_305530'
manifest=json.loads((USER/f'gt3_fulltelemetry_{RUN}_manifest.json').read_text())
lua=LuaRuntime(unpack_returned_tuples=True)
module=lua.execute((ROOT/'lua/common/gt3/nativePaceEnvelope.lua').read_text())
module.configure(lua.table_from(manifest['nodes'],recursive=True))
groups=collections.defaultdict(lambda:collections.Counter())
for vehicle in manifest['vehicles']:
    if vehicle['role']!='ai':continue
    for line in (USER/f"gt3_fulltelemetry_{RUN}_veh_{vehicle['id']}.jsonl").open():
        try:r=json.loads(line)
        except ValueError:continue
        if r.get('type')!='sample' or r['speedMps']<10 or r.get('speedMode') in ('set','limit','legal'):continue
        pos=lua.table_from(dict(zip(('x','y','z'),r['posXYZ'])))
        target,node,active=module.limit(pos,r['speedMps'],r.get('staticFrictionCoef') or 1,True,r.get('speedMode'))
        g=groups[r['sectorName']];g['samples']+=1
        old=r.get('safetyTargetSpeed');native=r.get('geometryTargetSpeed')
        if isinstance(old,(int,float)) and isinstance(native,(int,float)):
            g['oldRestricting']+=old<native
            g['newRestricting']+=bool(active and target<native)
            g['targetIncreaseKphSum']+=(target-old)*3.6
for g in groups.values():
    g['oldRestrictingPct']=100*g['oldRestricting']/g['samples']
    g['newRestrictingPct']=100*g['newRestricting']/g['samples']
    g['meanEnvelopeIncreaseKph']=g['targetIncreaseKphSum']/g['samples']
output={'sourceRun':RUN,'method':'Replay targets on unchanged measured position/speed/grip; not a dynamics or lap-time validation',
        'sectors':dict(groups)}
path=ROOT/'docs/agent-work/pace-refinement/replay.json'
path.write_text(json.dumps(output,indent=2),encoding='utf-8')
for name in ('Quiddelbacher Crest','Flugplatz Fast Sweeps','Poststrasse Plunge','Kallenhard Triple Right','Kesselchen 3km Uphill Power'):
    print(name,dict(groups[name]))
