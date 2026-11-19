"""Observed force envelopes and same-position challenges to native corner ceilings.

Outputs observations and calibration gaps, never certified tire limits or speed floors.
"""
import argparse
import bisect
import collections
import itertools
import json
import math
import statistics
from pathlib import Path

def quantiles(values):
    a=sorted(values)
    return {f'p{int(q*100)}':a[int((len(a)-1)*q)] for q in (.1,.5,.9)} if a else None

def cell(p): return tuple(math.floor(x/10) for x in p)

def clean(r):
    clear=[r.get('roadEdgeClearanceL'),r.get('roadEdgeClearanceR')]
    return (r.get('speedMps',0)>10 and abs(r.get('bodySlipAngleDeg') or 0)<2.5
            and all(isinstance(x,(int,float)) and x>.25 for x in clear)
            and len(r.get('wheels',[]))==4
            and all((w.get('downForce') or 0)>300 for w in r['wheels']))

def coast_resistance(before,after,distance):
    elapsed=after['simTime']-before['simTime']
    return (-9.80665*(after['posXYZ'][2]-before['posXYZ'][2])/distance
            -(after['speedMps']-before['speedMps'])/elapsed)

def build(paths):
    bins=collections.defaultdict(lambda:collections.defaultdict(list))
    reference=collections.defaultdict(list);queries=[];sources=[]
    for path in paths:
        rows=[];incidents=[];meta=None;bad=0
        with path.open() as stream:
            for line in stream:
                try:r=json.loads(line)
                except ValueError:bad+=1;continue
                if r.get('type')=='meta':meta=r
                if r.get('type')!='sample':continue
                rows.append(r)
                if abs(r.get('bodySlipAngleDeg') or 0)>8:incidents.append(r['simTime'])
        # Limit each source to its first complete traversal, if one is present.
        crossings=[];previous=None
        for r in rows:
            n=r.get('nearestNodeId')
            if n==0 and previous!=0 and (not crossings or r['simTime']-crossings[-1]>30):crossings.append(r['simTime'])
            previous=n
        end=crossings[1] if len(crossings)>1 else (rows[-1]['simTime'] if rows else 0)
        sources.append(dict(file=str(path),meta=meta,malformed=bad,cutoffSimTime=end))
        for i,r in enumerate(rows):
            if r['simTime']>end or not clean(r):continue
            incident=bisect.bisect_left(incidents,r['simTime']-5)
            if incident<len(incidents) and incidents[incident]<=r['simTime']+5:continue
            key=f"gear_{r.get('gear')}_speed_{int(r['speedMps']//10)*10}_{int(r['speedMps']//10)*10+10}mps"
            bucket=bins[key]
            for field in ('lateralG','longitudinalG','measuredGrip','plannerGripBudget'):
                if isinstance(r.get(field),(int,float)):bucket[field].append(r[field])
            bucket['normalLoadN'].append(sum(w['downForce'] for w in r['wheels']))
            if r.get('brake',0)>.5:bucket['achievedBrakingG'].append(max(0,-r.get('longitudinalG',0)))
            if r.get('speedMode')=='set' and i%3==0:
                reference[cell(r['posXYZ'])].append(dict(position=r['posXYZ'],speedMps=r['speedMps'],
                    actualCurvature=abs(r.get('yawRate') or 0)/r['speedMps'],
                    lateralG=r.get('lateralG'),run=path.name,node=r.get('nearestNodeId')))
            if i>=20:
                window=rows[i-20:i+1]
                if all(clean(w) and w.get('throttle',1)<.01 and w.get('brake',1)<.01
                       and w.get('gear')==r.get('gear') for w in window):
                    old=window[10]
                    distance=sum((x['speedMps']+y['speedMps'])*.5*(y['simTime']-x['simTime'])
                                 for x,y in zip(window[10:],window[11:]))
                    if distance>1:bucket['coastResistanceMps2'].append(coast_resistance(old,r,distance))
            if i%5==0 and r.get('brake',0)>.1 and r.get('speedMode') not in ('set','limit','legal'):
                idx=r.get('plannerConstraintPathIndex')
                for n in r.get('nativePlanPoints') or []:
                    if n.get('pathIndex')==idx and n.get('posXYZ'):
                        queries.append(dict(position=n['posXYZ'],curvature=n.get('curvature'),
                          ceilingMps=min(n.get('horizontalSpeedCeiling',1e9),n.get('crestSpeedCeiling',1e9)),
                          requestNode=r.get('nearestNodeId'),requestTime=r['simTime'],run=path.name))
                        break
        del rows
    matches=[]
    for q in queries:
        c=cell(q['position']);near=[]
        for offset in itertools.product((-1,0,1),repeat=3):
            for r in reference.get(tuple(a+b for a,b in zip(c,offset)),[]):
                distance=math.dist(q['position'],r['position'])
                if distance<=5:near.append((distance,r))
        if not near:continue
        distance,r=min(near,key=lambda x:x[0])
        if r['speedMps']>q['ceilingMps']+2:
            matches.append({**q,'reference':r,'distanceM':distance,
                            'observedCeilingMarginKph':(r['speedMps']-q['ceilingMps'])*3.6})
    return dict(schemaVersion=1,sources=sources,
      bins={k:{field:{'samples':len(v),**quantiles(v)} for field,v in values.items() if v}
            for k,values in bins.items()},geometryChallenges=sorted(matches,key=lambda x:-x['observedCeilingMarginKph']),
      limitations=['Observed demands are lower bounds on achieved capability, not measured maximum grip.',
        'World-position matching within5m does not establish identical tire paths or entry conditions.',
        'Yaw/speed curvature and native curvature have different spatial/temporal filtering.',
        'Coasting bins without sustained zero-pedal observations remain unavailable.',
        'No independent aero fit, damage audit or surveyed tire-edge clearance; no automatic speed overrides.'])

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('inputs',nargs='+',type=Path);parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args();result=build(args.inputs)
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2))
    print(json.dumps({'forceBins':len(result['bins']),'geometryChallenges':len(result['geometryChallenges']),
      'coastBins':sum('coastResistanceMps2' in x for x in result['bins'].values()),'output':str(args.output)}))
