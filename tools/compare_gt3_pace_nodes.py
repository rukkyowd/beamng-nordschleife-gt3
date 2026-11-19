"""Compare stable set-speed passages with normal mode at matching path nodes.

Observed reference speeds are evidence, never automatic speed commands.
"""
import argparse
import bisect
import collections
import json
import statistics
from pathlib import Path

def read(path):
    rows=[]
    for line in path.open():
        try:r=json.loads(line)
        except ValueError:continue
        if r.get('type')=='sample':rows.append(r)
    return rows

def collect(paths):
    groups=collections.defaultdict(list)
    for path in paths:
        rows=read(path)
        incidents=[r['simTime'] for r in rows if abs(r.get('bodySlipAngleDeg') or 0)>10]
        for r in rows:
            t=r['simTime'];i=bisect.bisect_left(incidents,t-3)
            if i<len(incidents) and incidents[i]<=t+3:continue
            if r.get('speedKph',0)<50 or abs(r.get('bodySlipAngleDeg') or 0)>3:continue
            offset=r.get('nativeLineOffsetM',r.get('racingLineOffsetM'))
            if not isinstance(offset,(int,float)) or abs(offset)>.75:continue
            wheels=r.get('wheels') or []
            if len(wheels)!=4 or any(not isinstance(w.get('downForce'),(int,float)) or w['downForce']<200 for w in wheels):continue
            mode=r.get('speedMode')
            if mode in ('limit','legal'):continue
            regime='set' if mode=='set' else 'normal'
            groups[(r.get('nearestNodeId'),regime)].append(r)
    result=[]
    for node in sorted({n for n,m in groups if n is not None}):
        a,b=groups.get((node,'set'),[]),groups.get((node,'normal'),[])
        if len(a)<3 or len(b)<3:continue
        sa,sb=statistics.median(r['speedKph'] for r in a),statistics.median(r['speedKph'] for r in b)
        result.append(dict(node=node,sector=b[0].get('sectorName'),setMedianKph=sa,normalMedianKph=sb,
                           observedDeltaKph=sa-sb,setSamples=len(a),normalSamples=len(b),
                           normalBrakeSeconds=sum(r.get('dtSim',0) for r in b if r.get('brake',0)>.1)))
    return sorted(result,key=lambda x:x['observedDeltaKph'],reverse=True)

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('inputs',nargs='+',type=Path);p.add_argument('--output',required=True,type=Path)
    a=p.parse_args();nodes=collect(a.inputs)
    result=dict(files=[str(p) for p in a.inputs],nodes=nodes,
                limits=['Different runs/modes, vehicle state and entry speeds are not controlled.',
                        'Exclude +/-3s around >10deg body slip, >.75m line offset, unloaded wheels.',
                        'No damage audit or verified barrier/curb clearance: retained speeds are candidates, not safe limits.',
                        'Set-speed examples are not a model of correct braking for the next corner.'])
    a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(result,indent=2))
    print(json.dumps(dict(matchedNodes=len(nodes),largestCandidates=nodes[:8]),indent=2))
