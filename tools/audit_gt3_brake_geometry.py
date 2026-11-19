"""Separate actual added braking for recovery curves from surveyed track limits."""
import argparse,collections,json
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__);p.add_argument('capture',type=Path);p.add_argument('--seconds',type=float,default=180);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
counts=collections.Counter();totals=collections.defaultdict(collections.Counter);examples={}
for line in a.capture.open():
    try:r=json.loads(line)
    except json.JSONDecodeError:break
    if r.get('type')!='sample':continue
    if r['simTime']>a.seconds:break
    d=r.get('pedalDecision') or {};dt=r.get('dtSim',.04)
    if d.get('action')=='brake' and (d.get('nativeBrake') or 0)<=.01:counts['guardBrakeRequestedSeconds']+=dt
    if (r.get('brake') or 0)<=.01:continue
    counts['actualBrakeSeconds']+=dt
    if (d.get('nativeBrake') or 0)>.01:
        counts['actualNativeBrakeSeconds']+=dt;continue
    counts['actualAddedBrakeSeconds']+=dt
    ceiling=d.get('ceilingMps');candidates=[]
    for point in r.get('nativePlanPoints',[]):
        if point.get('pathIndex')!=d.get('limitingPathIndex') or ceiling is None:continue
        caps=[v for k in ('horizontalSpeedCeiling','crestSpeedCeiling','crestKinkSpeedCeiling') if isinstance(v:=point.get(k),(int,float))]
        if caps and min(abs(v-ceiling) for v in caps)<.03:candidates.append(point)
    def kind(point):
        if point.get('surfaceForceGeometry')=='preferred_spline':return 'preferred_spline'
        if point.get('surfaceClipped'):return 'clipped_path'
        if point.get('connectionActive'):return 'connection'
        if point.get('surfaceForceGeometry')=='actual_path':return 'connection_neighbor_or_other_actual_path'
        return 'unknown_geometry'
    kinds={kind(point) for point in candidates}
    category=next(iter(kinds)) if len(kinds)==1 else ('ambiguous_duplicate_path_index' if kinds else 'unmatched_ceiling')
    counts[category]+=dt;t=totals[category];t['seconds']+=dt
    t['requiredDecelIntegral']+=(d.get('requiredDecelMps2') or 0)*dt
    t['nativeTargetHeadroomIntegral']+=((r.get('targetSpeed') or 0)-r['speedMps'])*dt
    if r.get('surfaceConnectionForceChecked'):t['forceCheckedSeconds']+=dt
    if r.get('surfaceConnectionForceFeasible'):t['forceFeasibleSeconds']+=dt
    if (r.get('surfaceConnectionMarginRecoveryM') or 0)>.001:t['marginRecoverySeconds']+=dt
    if (d.get('limitingDistanceM') or 0)>(r.get('surfaceConnectionLengthM') or 1e10):t['beyondConnectionLengthSeconds']+=dt
    if r.get('surfaceConnectionEgoAnchored'):t['actualEgoAnchorSeconds']+=dt
    if category not in examples:
        examples[category]={k:r.get(k) for k in ('simTime','nearestNodeId','speedKph','targetSpeed','bodySlipAngleDeg','surfaceConnectionLengthM','surfaceConnectionForceUtilization','surfaceConnectionMarginRecoveryM')}
        examples[category]['decision']=d
summary={}
for category,t in totals.items():
    s=t['seconds'];summary[category]={k:v for k,v in t.items() if not k.endswith('Integral')}
    summary[category]['meanRequiredDecelMps2']=t['requiredDecelIntegral']/s
    summary[category]['meanNativeTargetHeadroomMps']=t['nativeTargetHeadroomIntegral']/s
result=dict(capture=str(a.capture),seconds=a.seconds,counts=dict(counts),categories=summary,examples=examples,
    limitation='Applied pedal attribution only. Duplicate path indices with differing geometry are explicitly ambiguous. A native target above current speed does not by itself prove that braking for a future corner is unnecessary.')
a.output.write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(dict(counts=result['counts'],categories=summary),indent=2))
