"""Separate speed-control experiments and flag pace hypotheses, never safe-speed claims."""
import argparse
import collections
import json
from pathlib import Path


def audit(path):
    segments=[]; nodes=collections.defaultdict(lambda:collections.Counter())
    active=None
    for line in path.open(encoding='utf-8'):
        r=json.loads(line)
        if r.get('type')!='sample':continue
        mode=r.get('speedMode'); setting=r.get('routeSpeedKph')
        regime='speed_control_experiment' if mode in ('set','limit','legal') else 'normal_or_unclassified'
        key=(mode,setting)
        if active is None or key!=active['_key']:
            active={'_key':key,'mode':mode,'requestedSpeedKph':setting,'regime':regime,'startSimTime':r['simTime'],'startNode':r.get('nearestNodeId'),'samples':0}
            segments.append(active)
        active.update(endSimTime=r['simTime'],endNode=r.get('nearestNodeId'));active['samples']+=1
        node=r.get('nearestNodeId');c=nodes[(node,regime)]
        c['samples']+=1;c['seconds']+=r['dtSim'];c['maxSpeedKph']=max(c['maxSpeedKph'],r['speedKph'])
        moving=r['speedKph']>36
        calm=moving and abs(r.get('bodySlipAngleDeg') or 0)<3 and abs(r.get('lateralG') or 0)<0.8
        edges=[r[k] for k in ('roadEdgeClearanceL','roadEdgeClearanceR') if isinstance(r.get(k),(int,float))]
        # Both road-clearance measurements are required: missing geometry cannot
        # masquerade as an unobstructed road.
        calm=calm and len(edges)==2 and min(edges)>0.5
        if calm and (r.get('brake') or 0)>.1:c['lowDemandBrakingSeconds']+=r['dtSim']
        if calm and (r.get('throttle') or 0)<.8 and (r.get('brake') or 0)<.05:c['lowDemandPartialThrottleSeconds']+=r['dtSim']
        if calm and (r.get('throttle') or 0)>.95 and (r.get('brake') or 0)<.02:c['observedFullThrottleSeconds']+=r['dtSim']
    for s in segments:del s['_key']
    return {'file':path.name,'segments':segments,'nodes':[{'node':n,'regime':regime,**dict(c)} for (n,regime),c in nodes.items()],
            'limits':['Requested UI setpoint is unavailable in older captures; targetSpeed is not a substitute.',
                      'Speed mode identifies controller state, not who changed it. User identifies this run as a UI experiment.',
                      'Low-demand braking/partial throttle are investigation candidates: future corners, crests, damage and traffic can justify them.',
                      'Observed full throttle is evidence only at the measured speed/conditions; it does not establish maximum safe entry speed.']}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('input',type=Path);p.add_argument('--output',required=True,type=Path);a=p.parse_args()
    result=audit(a.input);a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps({'segments':len(result['segments']),'output':str(a.output)}))
