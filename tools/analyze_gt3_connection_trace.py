"""Inspect actual plan-anchor error and force demand in a read-only trace."""
import argparse,json,math
from pathlib import Path
from lupa.luajit21 import LuaRuntime
p=argparse.ArgumentParser();p.add_argument('trace',type=Path);p.add_argument('--from-time',type=float,default=506);p.add_argument('--to-time',type=float,default=510);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[1];lua=LuaRuntime(unpack_returned_tuples=True)
profile=json.loads((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json').read_text())
surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text());tab=lambda v:lua.table_from(v,recursive=True)
assert surface.configure(tab(profile),'scintilla','sro_gt3_sequential',tab(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])))
rows=[]
for r in json.loads(a.trace.read_text())['rows']:
    if not a.from_time<=r['time']<=a.to_time:continue
    e=r['egoPosition'];n=r['points'][0];s=surface.projectPreferred(tab(e));anchor=surface.projectPreferred(tab(n['pos']))
    lat=lambda point,s:sum((point[k]-s.preferred[k+1])*s.left[k+1] for k in (0,1))
    force=[]
    for q in r['points'][:8]:
        if not q.get('force'):continue
        _,normal,lateral,mu=surface.forceBudget(r['speed']**2,tab(q['force']))
        force.append(dict(index=q['index'],pathIndex=q['pathIndex'],geometry=q.get('forceGeometry'),connection=q['connection'],clipped=q['clipped'],distanceM=math.dist(e,q['pos']),utilizationAtCurrentSpeed=abs(lateral)/max(.01,mu*max(0,normal)),normalG=normal/9.80665))
    rows.append(dict(time=r['time'],speedKph=r['speed']*3.6,egoPreferredOffsetM=lat(e,s),planAnchorPreferredOffsetM=lat(n['pos'],anchor),planAnchorForwardDistanceM=sum((n['pos'][k]-e[k])*r['direction'][k] for k in range(3)),connectionLengthM=r['connectionLength'],connectionClearanceM=r['connectionClearance'],connectionFeasible=r['connectionFeasible'],targetSpeedKph=r['targetSpeed']*3.6,forces=force))
a.output.write_text(json.dumps(dict(trace=str(a.trace),rows=rows,limitation='Current-speed demand at future points is diagnostic; braking before those points can make an initially higher demand feasible. The native plan anchor is observed, not assumed equal to the vehicle front.'),indent=2)+'\n')
for r in rows[::3]:print(json.dumps({k:v for k,v in r.items() if k!='forces'}))
