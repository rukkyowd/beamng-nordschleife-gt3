"""Compare achieved crest contact loads with steady-path predictions at CG/front.
Read-only diagnostic: summing wheel downforce is not a certified force balance.
"""
import argparse,json,math
from pathlib import Path
from lupa.luajit21 import LuaRuntime
p=argparse.ArgumentParser(description=__doc__);p.add_argument('captures',nargs='+',type=Path);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[1];profile=json.loads((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json').read_text())
lua=LuaRuntime(unpack_returned_tuples=True);surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text());tab=lambda x:lua.table_from(x,recursive=True)
assert surface.configure(tab(profile),'scintilla','sro_gt3_sequential',tab(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])))
mass=profile['vehicle']['nodeMassKg'];g=9.80665;reports=[]
for capture in a.captures:
 observations=[]
 for line in capture.open():
  r=json.loads(line)
  if r.get('type')!='sample' or not 118<=r.get('nearestNodeId',0)<=132:continue
  wheels=r.get('wheels',[])
  if len(wheels)!=4 or r.get('wheelDataAgeSim',999)>.1 or any(w.get('downForce')is None for w in wheels):continue
  speed=r['speedMps'];q={k:r.get(k)for k in ['simTime','nearestNodeId','speedKph','bodySlipAngleDeg','brake','throttle','steering','yawRate','lineTracking']}
  loads={w['name']:w['downForce']/(mass*g)for w in wheels}
  q.update(totalWheelLoadG=sum(loads.values()),frontLoadG=loads['FR']+loads['FL'],rearLoadG=loads['RR']+loads['RL'],rightLoadG=loads['FR']+loads['RR'],leftLoadG=loads['FL']+loads['RL'],wheelLoadG=loads)
  for key in ['frontPosXYZ','cgPosXYZ']:
   pos=r.get(key)
   if not pos:continue
   ref=surface.projectPreferred(tab(pos))
   if not ref:continue
   normal=speed**2*ref.kN+g*ref.up[3]
   modeledAero=profile['downforceCoefficient']*min(speed**2,profile['calibratedMaxSpeedMps']**2)
   result=dict(stationM=ref.s,normalCurvature=ref.kN,steadyLoadG=(normal+modeledAero)/g,modeledAeroLoadG=modeledAero/g,projectionDistanceM=ref.distanceM)
   aero=r.get('aeroForceXYZ')
   if aero:
    actualAero=-sum(aero[i]*ref.up[i+1]for i in range(3))/(mass*g)
    result['recordedAeroLoadG']=actualAero;result['steadyLoadWithRecordedAeroG']=normal/g+actualAero
   q[key.replace('PosXYZ','Reference')]=result
  q['wheelMaterials']={w['name']:w.get('material1')for w in wheels};observations.append(q)
 reports.append(dict(capture=str(capture),observations=observations,lowestContactLoadSamples=sorted([r for r in observations if abs(r.get('bodySlipAngleDeg')or 0)<10],key=lambda r:r['totalWheelLoadG'])[:10]))
result=dict(reports=reports,limitations=['Steady curvature at CG projection does not include suspension pitch/roll dynamics or actual deviated wheel paths.','Engine per-wheel downforce sum and recorded aero are diagnostic quantities with differing directions/timing; these observations do not certify a force balance or safe speed.','Post-spin samples above10deg slip are excluded from lowest-load ranking but preserved in observations.'])
a.output.write_text(json.dumps(result,indent=2));print(json.dumps([dict(capture=r['capture'],samples=len(r['observations']),lowest=r['lowestContactLoadSamples'][:2])for r in reports],indent=2))
