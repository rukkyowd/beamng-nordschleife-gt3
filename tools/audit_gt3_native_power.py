"""Attribute recorded power reductions; no counterfactual safe-throttle claim."""
import argparse,json,collections
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__);p.add_argument('capture',type=Path);p.add_argument('--seconds',type=float,default=1e9);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
counts=collections.Counter();sectors=collections.Counter();examples=[];current=None;episodes=[];previous=None;settled=0
for line in a.capture.open():
 r=json.loads(line)
 if r.get('type')!='sample':continue
 if r['simTime']>a.seconds:break
 dt=r.get('dtSim',.04);counts['observedSeconds']+=dt
 tracking=r.get('lineTracking')or{};slip=r.get('bodySlipAngleDeg')
 rate=(slip-previous)/dt if isinstance(slip,(int,float))and previous is not None and dt>0 else 999
 previous=slip
 stable=(tracking.get('active')and abs(tracking.get('crossTrackM',99))<.5 and abs(tracking.get('lateralSpeedMps',99))<.3 and isinstance(slip,(int,float))and abs(slip)<2 and abs(rate)<5 and len(r.get('wheels',[]))==4 and all(isinstance(w.get('slipAngle'),(int,float))and abs(w['slipAngle'])<3 for w in r['wheels']))
 settled=settled+dt if stable else 0
 screened=False
 request=r.get('requestedThrottle');coef=r.get('appliedThrottleCoef');reason=None
 if isinstance(request,(int,float))and isinstance(coef,(int,float))and request>.5 and (r.get('brake')or 0)<.01 and r.get('speedMps',0)>10:
  counts['powerRequestedSeconds']+=dt
  if coef<.5:
   counts['nativeCoefficientBelowHalfSeconds']+=dt
   terms={k:r.get(k)for k in ['oversteerThrottleCoef','understeerThrottleCoef','tractionThrottleCoef']if isinstance(r.get(k),(int,float))}
   reason=min(terms,key=terms.get)if terms else 'unknown'
   counts[reason]+=dt
   stable=abs(r.get('bodySlipAngleDeg')or 0)<3
   headroom=(r.get('targetSpeed')or 0)-r['speedMps']>3
   loaded=len(r.get('wheels',[]))==4 and min(w.get('downForce')or 0 for w in r['wheels'])>300 and isinstance(r.get('wheelDataAgeSim'),(int,float))and r['wheelDataAgeSim']<.1
   if stable:counts['lowBodySlipReductionSeconds']+=dt
   if stable and headroom and loaded and abs(r.get('lateralG')or 0)<.8:
    screened=True
    if settled>=.5:counts['settledTrackingPowerReductionSeconds']+=dt
    counts['screenedLowLateralHeadroomReductionSeconds']+=dt;sectors[r.get('sectorName')or 'unknown']+=dt
    if len(examples)<25:examples.append({k:r.get(k)for k in ['simTime','nearestNodeId','sectorName','speedKph','targetSpeed','bodySlipAngleDeg','lateralG','requestedThrottle','appliedThrottleCoef','oversteerThrottleCoef','understeerThrottleCoef','tractionThrottleCoef','throttle','pedalDecision']})
 if screened:
  if current is None:current={'start':r['simTime'],'end':r['simTime'],'seconds':0,'sector':r.get('sectorName')}
  current['end']=r['simTime'];current['seconds']+=dt
 elif current:episodes.append(current);current=None
if current:episodes.append(current)
result=dict(longestScreenedEpisodes=sorted(episodes,key=lambda r:r['seconds'],reverse=True)[:10],capture=str(a.capture),counts=dict(counts),screenedSectorSeconds=dict(sectors),examples=examples,limitations=['Observed native command attribution only; low body slip/lateral demand does not prove safe extra engine torque.','Combined tire-force, axle load and transient recovery constraints still apply.'])
a.output.write_text(json.dumps(result,indent=2));print(json.dumps(dict(counts=counts,sectors=sectors),indent=2))
