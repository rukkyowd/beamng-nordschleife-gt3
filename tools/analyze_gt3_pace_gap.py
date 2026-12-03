"""Compare achieved station-crossing times with an unvalidated offline envelope.
The modeled speeds are an analysis reference, never a command or a safe target.
"""
import argparse,json
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('capture',type=Path);p.add_argument('--laps',type=Path,required=True)
p.add_argument('--lap-index',type=int,default=1);p.add_argument('--output',type=Path,required=True)
p.add_argument('--model-report',type=Path,help='line and speed report to compare with the capture')
a=p.parse_args();root=Path(__file__).resolve().parents[1]
report=a.model_report or root/'reports/surface_model'
model=json.loads((report/'speed_candidate.json').read_text())
line=json.loads((report/'line_candidate.json').read_text())
points=np.array([r['posXYZ']for r in model['stations']]);station=np.array([r['stationM']for r in model['stations']]);length=line['lengthM']
speeds=np.array([r['targetSpeedKph']/3.6 for r in model['stations']])
ds=np.asarray(line['segmentLengthsM']) if 'segmentLengthsM' in line else np.linalg.norm(np.roll(points,-1,axis=0)-points,axis=1)
dt=2*ds/(speeds+np.roll(speeds,-1));mt=np.r_[0,np.cumsum(dt)]
ss=np.r_[station,length];tree=cKDTree(points)
laps=json.loads(a.laps.read_text())['laps'];lap=laps[a.lap_index]
assert lap['completed'],'Requires a completed achieved lap'
rows=[]
for raw in a.capture.open():
 r=json.loads(raw)
 if r.get('type')!='sample':continue
 t=r['simTime']
 if t<lap['startSim']:continue
 if t>=lap['endSim']:break
 if r.get('posXYZ')is None:continue
 rows.append(dict(time=t-lap['startSim'],pos=r['posXYZ'],brake=r.get('brake',0),throttle=r.get('throttle',0),speed=r.get('speedKph',0),sector=r.get('sectorName'),reason=(r.get('pedalDecision')or{}).get('reason')))
position=np.array([r['pos']for r in rows]);_,nearest=tree.query(position)
# Project onto adjacent surveyed line segments, retaining exact station scale.
progress=[]
for pos,index in zip(position,nearest):
 best=None
 for i in ((int(index)-1)%len(points),int(index)):
  j=(i+1)%len(points);delta=points[j]-points[i];f=float(np.clip(np.dot(pos-points[i],delta)/np.dot(delta,delta),0,1))
  distance=float(np.linalg.norm(pos-points[i]-f*delta));s=float(station[i]+f*((station[j]if j else length)-station[i]))
  if best is None or distance<best[0]:best=(distance,s)
 progress.append(best[1])
progress=np.array(progress);times=np.array([r['time']for r in rows])
# Restrict to the monotone central lap, excluding start/finish alignment offsets.
keep=(progress>50)&(progress<length-50);indices=np.flatnonzero(keep)
start,end=int(indices[0]),int(indices[-1])+1;values=progress[start:end]
backward=int(np.sum(np.diff(values)<-5));jumps=int(np.sum(np.diff(values)>100))
assert jumps==0,'Projection discontinuity: do not interpret gap'
monotone=np.maximum.accumulate(values);actualTimes=times[start:end]
chunks=[]
for low in np.arange(100,length-100,1000):
 high=min(low+1000,length-100)
 if low<monotone[0]or high>monotone[-1]:continue
 achieved=float(np.interp(high,monotone,actualTimes)-np.interp(low,monotone,actualTimes))
 modeled=float(np.interp(high,ss,mt)-np.interp(low,ss,mt))
 selection=[r for r,s in zip(rows,progress)if low<=s<high]
 chunks.append(dict(startStationM=float(low),endStationM=float(high),achievedSeconds=achieved,modeledSeconds=modeled,gapSeconds=achieved-modeled,sectorNames=sorted(set(r['sector']for r in selection if r['sector'])),meanBrakeInput=float(np.mean([r['brake']for r in selection])),meanThrottleInput=float(np.mean([r['throttle']for r in selection]))))
result=dict(capture=str(a.capture),lapIndex=a.lap_index,achievedLapSeconds=lap['elapsedSeconds'],modeledLapSeconds=float(mt[-1]),reportedModelSeconds=model['idealizedSteadyLapTimeSeconds'],projectionBackwardStepsOver5M=backward,chunks=chunks,largestLosses=sorted(chunks,key=lambda r:r['gapSeconds'],reverse=True)[:5],limitations=['Offline envelope is unvalidated and omits the current per-wheel KTS peak forecast and tracking dynamics. A positive gap does not establish safe recoverable time.','Station intervals omit first/last100m; lap boundary alignment differs from telemetry nearest-node wrap.','Projection uses vehicle reference position and adjacent archived segments, not exact wheel contact.'])
a.output.write_text(json.dumps(result,indent=2));print(json.dumps({k:result[k]for k in ['achievedLapSeconds','modeledLapSeconds','projectionBackwardStepsOver5M','largestLosses']},indent=2))
