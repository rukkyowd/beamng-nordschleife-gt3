"""Compare achieved checkpoint times and actual pedals in two recorded prefixes."""
import argparse
import json
from collections import Counter
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
USER=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'


def summarize(run, vehicle, seconds):
    nodes={};pedals=Counter();integrals=Counter();decisions=Counter();first=None;last=None
    slip=0;max_damage=None;revisions=set();repair=set()
    capture=USER/f'gt3_fulltelemetry_{run}_veh_{vehicle}.jsonl'
    with capture.open(encoding='utf-8') as stream:
        for line in stream:
            try:row=json.loads(line)
            except json.JSONDecodeError:break  # An active writer can have an incomplete final line.
            if row.get('type')!='sample':continue
            if row['simTime']>seconds:break
            first=first or row;last=row
            node=row.get('nearestNodeId',0)
            for checkpoint in range(50,1001,50):
                if checkpoint<=node<1000 and checkpoint not in nodes:nodes[checkpoint]=row['simTime']
            dt=row.get('dtSim',.04)
            pedals['brake' if row.get('brake',0)>.01 else 'power' if row.get('throttle',0)>.05 else 'coast']+=dt
            for pedal in ('throttle','brake'):
                integrals[pedal]+=max(0,min(1,row.get(pedal) or 0))*dt
            decision=row.get('pedalDecision') or {}
            decisions[str(decision.get('reason'))]+=dt
            if decision.get('brakeResponseGain'):decisions['measuredBrakeResponse']+=dt
            if decision.get('raceApproachHeadroom'):decisions['lateApproachEligible']+=dt
            slip=max(slip,abs(row.get('bodySlipAngleDeg') or 0))
            damage=row.get('engineDamageSum')
            if isinstance(damage,(int,float)):max_damage=damage if max_damage is None else max(max_damage,damage)
            revisions.add(row.get('nativeControllerRevision'));repair.add(row.get('openingLineRepairActive'))
    if not first:raise RuntimeError(f'No samples in {capture}')
    status_path=ROOT/'reports/pace_stability_recovery'/run/'status.json'
    status=json.loads(status_path.read_text()) if status_path.exists() else {}
    return dict(run=run,vehicle=vehicle,observedUntilSim=last['simTime'],nodes=nodes,
        pedalSeconds=dict(pedals),pedalIntegralsSeconds=dict(integrals),decisionSeconds=dict(decisions),maximumSlipDeg=slip,
        damageIncrease=max_damage-first['engineDamageSum'] if max_damage is not None else None,
        revisions=sorted(revisions,key=str),openingRepairStates=sorted(repair,key=str),
        outcome=status.get('outcome','not_terminal_or_missing_status'),sourceHashes=status.get('sourceHashes',{}))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline_run');p.add_argument('baseline_vehicle',type=int)
    p.add_argument('candidate_run');p.add_argument('candidate_vehicle',type=int)
    p.add_argument('--seconds',type=float,default=150)
    p.add_argument('--output',type=Path,required=True)
    args=p.parse_args()
    baseline=summarize(args.baseline_run,args.baseline_vehicle,args.seconds)
    candidate=summarize(args.candidate_run,args.candidate_vehicle,args.seconds)
    effective=min(args.seconds,baseline['observedUntilSim'],candidate['observedUntilSim'])
    if effective<args.seconds-.1:
        baseline=summarize(args.baseline_run,args.baseline_vehicle,effective)
        candidate=summarize(args.candidate_run,args.candidate_vehicle,effective)
    a=baseline.pop('sourceHashes');b=candidate.pop('sourceHashes')
    delta={str(k):candidate['nodes'][k]-v for k,v in baseline['nodes'].items() if k in candidate['nodes']}
    result=dict(requestedPrefixSeconds=args.seconds,prefixSeconds=effective,baseline=baseline,candidate=candidate,
        checkpointDeltaSeconds=delta,
        sourceHashesMatch=(a==b) if a and b else None,
        controllerLuaHashesMatch=(all(a.get(k)==b.get(k) for k in set(a)|set(b) if k.endswith('.lua'))) if a and b else None,
        sourceComparisonStatus=('matched' if a==b else 'different') if a and b else 'unavailable_until_both_statuses_exist',
        changedOrMissingSources=sorted(k for k in set(a)|set(b) if a.get(k)!=b.get(k)) if a and b else [],
        limitation='Prefix evidence only; this does not prove a faster clean full or repeat lap.')
    if delta:
        reference=min(map(int,delta));result['checkpointReferenceNode']=reference
        result['checkpointDeltaRelativeToReferenceSeconds']={k:v-delta[str(reference)]for k,v in delta.items()}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in result.items() if k not in ('baseline','candidate')},indent=2))
    for label,value in [('baseline',baseline),('candidate',candidate)]:
        print(label,json.dumps({k:value[k] for k in ('outcome','observedUntilSim','pedalSeconds','pedalIntegralsSeconds','maximumSlipDeg','damageIncrease')}))
