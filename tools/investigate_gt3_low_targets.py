"""Same-node set-speed comparisons plus production-solver force-axis replay.

Retains risky examples as flagged evidence; replay is not a lap simulation.
"""
import argparse
import bisect
import collections
import itertools
import json
import math
import statistics
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
REFERENCES=[('20261107T180036Z_462458',38073,538.84),
            ('20261109T045742Z_394395',38069,343.28),
            ('20261109T203212Z_1547438',38066,496.52)]
CONTROLS=[('20261109T155006Z_166198',38069,488.44),
          ('20261109T161513Z_280525',38065,489.68),
          ('20261109T165704Z_361685',38081,487.16)]

def median(a):return statistics.median(a) if a else None

def cell(position):return tuple(math.floor(x/10) for x in position)

def match_binding(binding,grid):
    if not binding:return None
    c=cell(binding['posXYZ']);candidates=[]
    for offset in itertools.product((-1,0,1),repeat=3):
        for r in grid.get(tuple(a+b for a,b in zip(c,offset)),[]):
            d=math.dist(binding['posXYZ'],r['position'])
            if d<=5:candidates.append((d,r))
    if not candidates:return None
    d,r=min(candidates,key=lambda x:x[0])
    return dict(distanceM=d,run=r['run'],node=r['node'],time=r['time'],speedKph=r['speed'],
                actualCurvaturePerM=r['actualCurvature'],lateralG=r['lateralG'],
                plannedCurvaturePerM=abs(binding['curvature'] or 0),
                horizontalCeilingKph=binding['horizontalSpeedCeiling']*3.6)

def solver_pair():
    s=(ROOT/'lua/vehicle/gt3/nativeAi.lua').read_text()
    s=s[s.index('local function acc_eval_1('):s.index('local function setRacing(')]
    # Explicit legacy model, independent of which version is currently installed.
    s=s.replace('curvature, longitudinalMax)','curvature)')
    s=s.replace('local ax_max_tyre = longitudinalMax or acc_max','local ax_max_tyre = acc_max')
    for speed,node in [('n2SpeedSq','n2'),('vx_possible_next','n1'),('vx_tmp','n1')]:
        s=s.replace(f'acc_eval({speed}, {node}.acc_max, abs({node}.curvature), {node}.gt3BrakeAccel)',
                    f'acc_eval({speed}, {node}.gt3BrakeAccel or {node}.acc_max, abs({node}.curvature))')
    corrected=s.replace('curvature)\n  local ax_max_tyre = acc_max',
                        'curvature, longitudinalMax)\n  local ax_max_tyre = longitudinalMax or acc_max')
    for speed,node in [('n2SpeedSq','n2'),('vx_possible_next','n1'),('vx_tmp','n1')]:
        corrected=corrected.replace(f'acc_eval({speed}, {node}.gt3BrakeAccel or {node}.acc_max, abs({node}.curvature))',
                  f'acc_eval({speed}, {node}.acc_max, abs({node}.curvature), {node}.gt3BrakeAccel)')
    runtime=LuaRuntime(unpack_returned_tuples=True)
    prefix='local max,min,sqrt,abs=math.max,math.min,math.sqrt,math.abs; local function square(x) return x*x end;local M={speedMode="off",_gt3Surface={acceleration=function() return nil end}};\n'
    suffix='\nreturn function(p) solver_b_acc_profile(p);return p[1].speed end'
    return runtime,runtime.execute(prefix+s+suffix),runtime.execute(prefix+corrected+suffix)

def replay(row,lua,old,new):
    points=row.get('nativePlanPoints') or []
    if len(points)<3 or row.get('nativePlanPointsTruncated'):return None
    nodes=[]
    for i,n in enumerate(points):
        if not isinstance(n.get('accelerationBudget'),(int,float)):return None
        if i==len(points)-1:
            if not isinstance(n.get('targetSpeed'),(int,float)):return None
            sq=n['targetSpeed'] # native last endpoint is already m/s
        else:
            if not all(isinstance(n.get(k),(int,float)) for k in ('horizontalSpeedCeiling','crestSpeedCeiling','curvature')):return None
            sq=min(n['horizontalSpeedCeiling'],n['crestSpeedCeiling'])**2
        distance=math.dist(n['posXYZ'],points[i+1]['posXYZ']) if i+1<len(points) else 0
        nodes.append(dict(speed=sq,acc_max=n['accelerationBudget'],gt3BrakeAccel=n.get('brakingAccelerationBudget'),
                          curvature=n.get('curvature') or 0,length=distance,trafficSqVel=math.inf))
    def table():
        p=lua.table_from(nodes,recursive=True);p.planCount=len(nodes);p.stopSeg=math.inf;return p
    return (new(table())-old(table()))*3.6

def investigate(user):
    references=collections.defaultdict(list);normal=collections.defaultdict(list)
    changes=collections.defaultdict(list);interventions=[];inputs=[];grid=collections.defaultdict(list)
    lua,old,new=solver_pair()
    for category,sources in [('set',REFERENCES),('normal',CONTROLS)]:
        for run,vehicle,cutoff in sources:
            path=user/f'gt3_fulltelemetry_{run}_veh_{vehicle}.jsonl'
            if not path.exists():continue
            rows=[];slips=[];lastMode=None
            for line in path.open():
                try:r=json.loads(line)
                except ValueError:continue
                if r.get('type')!='sample' or r['simTime']>cutoff:continue
                if abs(r.get('bodySlipAngleDeg') or 0)>15:slips.append(r['simTime'])
                mode=r.get('speedMode')
                if mode!=lastMode:interventions.append(dict(run=run,time=r['simTime'],node=r.get('nearestNodeId'),mode=mode));lastMode=mode
                if category=='normal' and mode in ('set','limit','legal'):continue
                if category=='set' and mode!='set':continue
                if r['speedKph']<50:continue
                if category=='normal' and len(rows)%5==0 and r.get('brake',0)>.1:
                    delta=replay(r,lua,old,new)
                    if delta is not None:changes[r['sectorName']].append(delta)
                clear=[r.get('roadEdgeClearanceL'),r.get('roadEdgeClearanceR')]
                edge=all(isinstance(x,(int,float)) for x in clear) and min(clear)>=0
                contact=len(r.get('wheels',[]))==4 and all((w.get('downForce') or 0)>200 for w in r['wheels'])
                binding=next((p for p in r.get('nativePlanPoints',[]) if p.get('pathIndex')==r.get('plannerConstraintPathIndex')),None)
                bindingSummary=None
                if binding:
                    bindingSummary={k:binding.get(k) for k in ('posXYZ','pathIndex','curvature','verticalCurvature','horizontalSpeedCeiling','crestSpeedCeiling','accelerationBudget','brakingAccelerationBudget')}
                    bindingSummary['distanceFromCarM']=math.dist(r['posXYZ'],binding['posXYZ'])
                rows.append(dict(time=r['simTime'],node=r['nearestNodeId'],sector=r['sectorName'],speed=r['speedKph'],
                     target=(r.get('targetSpeed') or 0)*3.6,throttle=r.get('throttle',0),brake=r.get('brake',0),
                     slip=abs(r.get('bodySlipAngleDeg') or 0),clear=edge,contact=contact,run=run,
                     reason=r.get('plannerConstraintReason','unavailable'),binding=bindingSummary,
                     position=r['posXYZ'],actualCurvature=abs(r.get('yawRate') or 0)/r['speedMps'],lateralG=r.get('lateralG')))
            inputs.append(dict(file=str(path),category=category,cutoff=cutoff))
            for r in rows:
                i=bisect.bisect_left(slips,r['time']-5)
                r['qualified']=r['slip']<3 and r['clear'] and r['contact'] and not(i<len(slips) and slips[i]<=r['time']+5)
                (references if category=='set' else normal)[r['node']].append(r)
                if category=='set' and r['qualified']:grid[cell(r['position'])].append(r)
    nodes=[]
    for node in sorted(set(references)&set(normal)):
        a,b=references[node],normal[node]
        if len(a)<3 or len(b)<3:continue
        q=[r for r in a if r['qualified']]
        byRun=[]
        for run in sorted({r['run'] for r in a}):
            rr=[r for r in a if r['run']==run];qq=[r for r in rr if r['qualified']]
            byRun.append(dict(run=run,samples=len(rr),medianKph=median([r['speed'] for r in rr]),
                             screenedSamples=len(qq),screenedMedianKph=median([r['speed'] for r in qq])))
        representative=min(b,key=lambda r:abs(r['target']-median([x['target'] for x in b])))
        nodes.append(dict(node=node,sector=b[0]['sector'],referenceKph=median([r['speed'] for r in a]),
          qualifiedReferenceKph=median([r['speed'] for r in q]),normalKph=median([r['speed'] for r in b]),
          normalTargetKph=median([r['target'] for r in b]),normalBrakeFraction=sum(r['brake']>.1 for r in b)/len(b),
          normalThrottleMedian=median([r['throttle'] for r in b]),referenceSamples=len(a),qualifiedSamples=len(q),
          normalRuns=len({r['run'] for r in b}),observedGapKph=median([r['speed'] for r in a])-median([r['speed'] for r in b]),
          referenceByRun=byRun,normalConstraintReasons=dict(collections.Counter(r['reason'] for r in b)),
          representativeBinding=representative['binding'],representativeNormalRun=representative['run'],
          representativeNormalTime=representative['time'],
          bindingPointSetSpeedMatch=match_binding(representative['binding'],grid)))
    sectors=collections.defaultdict(list)
    for n in nodes:sectors[n['sector']].append(n)
    return dict(inputs=inputs,interventions=interventions,nodes=nodes,
      sectorComparisons=[dict(sector=s,matchedNodes=len(v),medianGapKph=median([x['observedGapKph'] for x in v]),
        peakGapKph=max(x['observedGapKph'] for x in v),qualifiedNodes=sum(x['qualifiedSamples']>=3 for x in v)) for s,v in sectors.items()],
      forceAxisReplay={s:dict(samples=len(v),medianFirstPointTargetDeltaKph=median(v),maxDeltaKph=max(v)) for s,v in changes.items()},
      limits=['All matched examples retained; qualified references additionally exclude slip, low wheel load and estimated road overrun.',
      'Set mode is a pace experiment, not a control failure by itself; entry speeds, damage and downstream braking remain uncontrolled.',
      'Qualified means screened for local slip/load/estimated clearance, not certified safe: cumulative vehicle damage is unavailable in this screen.',
      'Replay resets local squared ceilings and endpoint speeds on captured geometry, not car dynamics. Geometry/traffic/stop interpolation may differ; deltas are model sensitivity, not lap gains.',
      'Native path indices are not mission node IDs. Comparisons at same mission nodes cover finite stretches, not identical tire positions.'])

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--user-root',type=Path,default=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current');p.add_argument('--output',type=Path,required=True)
    a=p.parse_args();r=investigate(a.user_root);a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(r,indent=2))
    print(json.dumps(dict(matchedNodes=len(r['nodes']),sectors=len(r['sectorComparisons']),largest=sorted(r['sectorComparisons'],key=lambda x:-x['medianGapKph'])[:12],replay=r['forceAxisReplay']),indent=2))
