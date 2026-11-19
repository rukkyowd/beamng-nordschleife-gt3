"""Race-matched KTS coast/aero evidence using coherent GFX force/CG frames.
Unsupported bins stay unavailable; does not install a runtime calibration.
"""
import argparse,json,hashlib
from collections import defaultdict
from pathlib import Path
import numpy as np
from fit_gt3_probe_calibration import coast_energy_resistance,fit_direct_aero_model
from gt3_line_geometry import project_samples
from gt3_probe_overlap import repeated_ranges
root=Path(__file__).resolve().parents[1];user=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--batch',type=Path,default=root/'reports/model_calibration/race_matched_probe_batch.json');p.add_argument('--output',type=Path,default=root/'reports/pace_stability_recovery/race_matched_probe_calibration.json');a=p.parse_args()
corridor=json.loads((root/'reports/surface_model/corridor.json').read_text());centers=np.array([r['navigationPosXYZ']for r in corridor['stations']]);axis=np.array([r['stationM']for r in corridor['stations']]);normals=np.array([r['surfaceHit']['normal']for r in corridor['stations']])
mass=json.loads((root/'reports/surface_model/capability.json').read_text())['vehicle']['nodeMassKg'];coast=defaultdict(lambda:defaultdict(list));aero=defaultdict(lambda:defaultdict(list));sources=[]
for entry in json.loads(a.batch.read_text())['runs']:
 path=user/f"gt3_fulltelemetry_{entry['run']}_veh_{entry['vehicle']}.jsonl"
 records=[json.loads(s)for s in path.open()];meta=records[0];config=meta['config']
 assert records[-1].get('reason')=='coast_probe_finished',path
 assert config.get('tireModEnabled')is True and config.get('tyrePreheat')=='soaked' and config.get('vehicleConfig')=='sro_gt3_sequential'
 assert any(r.get('event')=='aeroGetterRepeatability'and r.get('repeatable')for r in records)
 frames=[];seen=set()
 for r in records:
  f=r.get('loadFrame')
  if r.get('type')!='sample'or not f or f.get('error')or f['frameIndex']in seen:continue
  seen.add(f['frameIndex'])
  if f.get('originClosureErrorM',99)>.002:continue
  if not r.get('kagoniThermalExtensionLoaded'):continue
  wheels=r.get('wheels',[])
  if len(wheels)!=4 or any(w.get('tyreProfile')!='race'for w in wheels):continue
  velocity=np.array(f['velocityXYZ']);direction=np.array(f['dirXYZ']);up=np.array(f['upXYZ']);left=np.cross(up,direction)
  frames.append(dict(simTime=f['simTime'],speedMps=float(np.linalg.norm(velocity)),cgPosXYZ=f['cgXYZ'],velocity=velocity,left=left,aero=f.get('aeroXYZ'),loads=f['wheelLoadsN'],gear=r.get('gear'),throttle=r.get('throttle',1),brake=r.get('brake',1),parkingbrake=r.get('parkingbrake',1),phase=r.get('probePhase'),slipDeg=float(np.degrees(np.arctan2(np.dot(velocity,left),max(.1,abs(np.dot(velocity,direction))))))))
 source=dict(run=entry['run'],requestedKph=entry['speedKph'],file=str(path),sha256=hashlib.file_digest(path.open('rb'),'sha256').hexdigest(),gfxFrames=len(frames),coastSamples=0,aeroSamples=0)
 if len(frames)<12:sources.append(source);continue
 points=np.array([r['cgPosXYZ']for r in frames]);idx,fraction,_,_,_=project_samples(points,centers,axis,corridor['lengthM']);up=normals[idx]*(1-fraction[:,None])+normals[(idx+1)%len(normals)]*fraction[:,None];up/=np.linalg.norm(up,axis=1)[:,None]
 for i in range(5,len(frames)-5):
  r=frames[i];speed=r['speedMps'];window=frames[i-5:i+6]
  lateral=float(np.dot((frames[i+1]['velocity']-frames[i-1]['velocity'])/(frames[i+1]['simTime']-frames[i-1]['simTime']),r['left']))/9.80665
  if speed<15 or abs(r['slipDeg'])>1 or abs(lateral)>.2 or min(r['loads'].values(),default=0)<300:continue
  if not all(w['phase']=='coast'and w['gear']==r['gear']and w['throttle']<.01 and w['brake']<.01 and w['parkingbrake']<.01 for w in window):continue
  if r['aero']is not None:
   coefficient=-float(np.dot(r['aero'],up[i]))/mass/speed**2
   if 0<coefficient<.01:aero[int(speed//5)*5][entry['run']].append((coefficient,speed));source['aeroSamples']+=1
  distance=float(np.linalg.norm(np.diff(points[i-5:i+6],axis=0),axis=1).sum());resistance=coast_energy_resistance(window[0],window[-1],distance)
  if 0<resistance<5:coast[(r['gear'],int(speed//5)*5)][entry['run']].append((resistance,speed));source['coastSamples']+=1
 sources.append(source)
def combine(data,coasting):
 result=[]
 for key,runs in sorted(data.items()):
  runs={k:v for k,v in runs.items()if len(v)>=5}
  if len(runs)<2:continue
  for section in repeated_ranges(runs,coasting):
   cohort=section['cohort'];values=[x for v in cohort['values'].values()for x,_ in v]
   r=dict(minSpeedMps=section['low'],maxSpeedMps=section['high'],measurementRangeMps=[cohort['low'],cohort['high']],samples=len(values),runs=sorted(cohort['values']))
   if coasting:r.update(gear=key[0],observedLowQuantileMps2=cohort['score'],resistanceMps2=max(0,cohort['score']-.3),medianResistanceMps2=float(np.median(values)))
   else:r.update(coefficientMedian=float(np.median(values)),coefficientP10=cohort['score'],coefficientP90=float(np.quantile(values,.9)))
   result.append(r)
 return result
entries=combine(coast,True);bins=combine(aero,False);model=fit_direct_aero_model(bins,sources)
result=dict(schemaVersion=1,vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',conditions=dict(ktsEnabled=True,preheat='soaked',measurementPhase='after_wheels_gfx_cached_force'),sources=sources,entries=entries,directAeroBins=bins,directAeroModel=model,runtimeValidated=False,limitations=['Supported gear/speed intersections only; no coast extrapolation.','Direct aero model requires six sources, three requested speeds, repeated bins,35m/s range and <=5percent bin-median spread.','Aero sample screened straight/loaded/no-pedal; tire session remains active.','Calibration is not a closed-loop lap or suspension-load validation.'])
a.output.write_text(json.dumps(result,indent=2));print(json.dumps(dict(sourceCount=len(sources),coastSamples=sum(s['coastSamples']for s in sources),coastBins=len(entries),aeroBins=len(bins),directAeroModel=model),indent=2))
