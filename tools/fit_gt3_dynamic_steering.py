"""Passive, condition-screened steering plant fit; never enables a controller.

Use actual loaded front-wheel angles and matched KTS grip, not a kinematic
steering assumption. Hold out whole recordings when assessing predictions.
"""
import argparse,collections,hashlib,json,math
from pathlib import Path
import numpy as np
from lupa.luajit21 import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
MISSION=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
G=9.80665
dot=lambda a,b:sum(x*y for x,y in zip(a,b))
cross=lambda a,b:[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
def unit(a):
    length=math.sqrt(dot(a,a));return [x/max(1e-12,length) for x in a]

def collect(paths):
    profile=json.loads((MISSION/'surface_model.json').read_text())
    calibration=json.loads((MISSION/'steering_calibration.json').read_text())
    lua=LuaRuntime(unpack_returned_tuples=True);surface=lua.execute((ROOT/'lua/common/gt3/nativeSurface650.lua').read_text())
    tab=lambda a:lua.table_from(a,recursive=True)
    assert surface.configure(tab(profile),'scintilla','sro_gt3_sequential',tab(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])))
    data=[];sources=[];rejected=collections.Counter()
    for path in paths:
        window=collections.deque(maxlen=11);baseline_damage=None;last_node=None;accepted=0;read=0;ended=None
        for line in path.open():
            try:r=json.loads(line)
            except json.JSONDecodeError:break
            if r.get('type')!='sample':continue
            read+=1;t=r['simTime'];node=r.get('nearestNodeId')
            if last_node is not None and node is not None and last_node>1000 and node<15 and t>200:
                ended=t;break
            last_node=node
            damage=r.get('engineDamageSum')
            if baseline_damage is None:baseline_damage=damage
            if damage is not None and baseline_damage is not None and damage>baseline_damage+.05:
                rejected['after_damage']+=1;break
            if window and t-window[-1]['simTime']>.1:window.clear()
            window.append(r)
            if len(window)<11:continue
            w=list(window);r=w[5];v=r.get('longitudinalVel') or 0;yaw=r.get('yawRate') or 0
            if not (15<v<85 and abs(yaw)>.06 and abs(r.get('steering') or 0)>.015):rejected['speed_or_turn']+=1;continue
            if any((q.get('brake') or 0)>.03 or (q.get('parkingbrake') or 0)>.01 or abs(q.get('bodySlipAngleDeg') or 0)>3 for q in w):rejected['braking_or_sliding']+=1;continue
            if len({q.get('gear') for q in w})!=1 or max(q['speedMps'] for q in w)-min(q['speedMps'] for q in w)>2:rejected['gear_or_speed_change']+=1;continue
            if max(q['steering'] for q in w)-min(q['steering'] for q in w)>.035 or max(q['yawRate'] for q in w)-min(q['yawRate'] for q in w)>.06:rejected['turn_not_settled']+=1;continue
            wheels=r.get('wheels') or []
            if len(wheels)!=4 or (r.get('wheelDataAgeSim') is None or r['wheelDataAgeSim']>.1) or any((q.get('downForce') or 0)<250 or {q.get('material1'),q.get('material2')}!={4,10} for q in wheels):rejected['contact_not_loaded_asphalt']+=1;continue
            applied=[q.get('appliedGripMultiplier') for q in wheels]
            if any(q is None or not .3<q<2 for q in applied):rejected['missing_applied_tire_grip']+=1;continue
            front=[q for q in wheels if q.get('name') in ('FL','FR')]
            if len(front)!=2 or any(q.get('wheelHeadingAngleDeg') is None for q in front):rejected['missing_axle_angle']+=1;continue
            surface.selectLineRepair(tab(dict(gt3RaceEnabled=True,gt3SurfaceLineEnabled=True,gt3OpeningLineRepairEnabled=r.get('openingLineRepairActive') is True)))
            sample=surface.projectPreferred(tab(r['frontPosXYZ']))
            if not sample or sample.junction or abs(sample.lateral[3])>.04:rejected['bank_or_junction']+=1;continue
            normal=sum(q['downForce'] for q in wheels)/(profile['vehicle']['nodeMassKg']*G)
            raw_mu=r.get('staticFrictionCoef')
            if not raw_mu or normal<.65:rejected['missing_grip_or_low_load']+=1;continue
            actual_mu=raw_mu*min(applied)  # No configured AI planning multiplier.
            specific=v*yaw+G*sample.lateral[3]
            utilization=specific/(normal*actual_mu*G)
            if not .1<abs(utilization)<1.4:rejected['force_domain']+=1;continue
            angle=math.atan(sum(math.tan(math.radians(q['wheelHeadingAngleDeg'])) for q in front)/2)
            kappa=yaw/v;kinematic=math.atan(calibration['wheelbaseM']*kappa)
            direction,up=r['dirVecXYZ'],r['upVecXYZ'];left=unit(cross(up,direction))
            rotation=cross(up,[a-b for a,b in zip(r['frontPosXYZ'],r['posXYZ'])])
            front_velocity=[a+yaw*b for a,b in zip(r['velXYZ'],rotation)]
            beta=math.atan2(dot(front_velocity,left),dot(front_velocity,direction))
            preferred=[sample.preferred[k] for k in (1,2,3)];tangent=[sample.tangent[k] for k in (1,2,3)]
            target=r.get('nativeTargetPosXYZ');target_sample=surface.projectPreferred(tab(target)) if target else None
            if not target_sample:rejected['missing_target_geometry']+=1;continue
            target_preferred=[target_sample.preferred[k] for k in (1,2,3)]
            projected_left=unit(cross(up,tangent));ideal_body=unit([x*math.cos(beta)-y*math.sin(beta) for x,y in zip(tangent,projected_left)])
            ideal_right=unit(cross(ideal_body,up));chord=unit([a-b for a,b in zip(target_preferred,preferred)])
            ideal_input=math.asin(max(-1,min(1,dot(ideal_right,chord))))
            observed_offset=sum((r['frontPosXYZ'][k]-preferred[k])*sample.left[k+1] for k in (0,1))
            lookahead=r.get('steeringLookAheadM') or 0
            data.append(dict(source=path.name,time=r['simTime'],node=r.get('nearestNodeId'),speedMps=v,curvature=kappa,
                wheelAngleRad=angle,kinematicWheelAngleRad=kinematic,understeerResidualRad=angle-kinematic,
                specificLateralG=specific/G,normalLoadG=normal,actualMu=actual_mu,utilization=utilization,
                input=r['steering'],idealInputOnPreferred=ideal_input,lookaheadM=lookahead,
                observedOffsetM=observed_offset,inferredNativeEquilibriumOffsetM=(r['steering']-ideal_input)*lookahead))
            accepted+=1
        sources.append(dict(path=str(path),samplesRead=read,accepted=accepted,stoppedAtFirstLapSim=ended))
    return data,sources,dict(rejected),calibration

def fit(rows):
    if len(rows)<10:return None
    x=np.array([[r['utilization'],1] for r in rows]);y=np.array([r['understeerResidualRad'] for r in rows])
    groups=collections.Counter((r['source'],int(r['speedMps']//5),r['curvature']>0) for r in rows)
    base=np.array([1/groups[(r['source'],int(r['speedMps']//5),r['curvature']>0)] for r in rows])
    weight=base.copy();coef=None
    for _ in range(8):
        coef=np.linalg.lstsq(x*np.sqrt(weight[:,None]),y*np.sqrt(weight),rcond=None)[0]
        error=y-x@coef;scale=max(.001,1.4826*np.median(abs(error-np.median(error))))
        weight=base*np.minimum(1,1.5*scale/np.maximum(abs(error),1e-12))
    return dict(understeerRadPerUtilization=float(coef[0]),zeroOffsetRad=float(coef[1]))

def errors(rows,model):
    actual=np.array([r['wheelAngleRad'] for r in rows]);kin=np.array([r['kinematicWheelAngleRad'] for r in rows])
    estimate=kin+model['understeerRadPerUtilization']*np.array([r['utilization'] for r in rows])+model['zeroOffsetRad']
    return dict(samples=len(rows),kinematicRmsDeg=float(np.degrees(np.sqrt(np.mean((actual-kin)**2)))),fittedRmsDeg=float(np.degrees(np.sqrt(np.mean((actual-estimate)**2)))),fittedP90AbsErrorDeg=float(np.degrees(np.quantile(abs(actual-estimate),.9))))

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('captures',type=Path,nargs='+');p.add_argument('--output',type=Path,required=True);a=p.parse_args()
    rows,sources,rejected,calibration=collect(a.captures);model=fit(rows);holdout=[]
    for source in sources:
        train=[r for r in rows if r['source']!=Path(source['path']).name];test=[r for r in rows if r['source']==Path(source['path']).name]
        held=fit(train)
        if held and test:holdout.append(dict(source=source['path'],model=held,**errors(test,held)))
    bins=[]
    for low in sorted({int(r['speedMps']//5)*5 for r in rows}):
        rr=[r for r in rows if low<=r['speedMps']<low+5]
        item=dict(minSpeedMps=low,maxSpeedMps=low+5,samples=len(rr),files=len({r['source'] for r in rr}),medianObservedOffsetM=float(np.median([r['observedOffsetM'] for r in rr])),medianAbsObservedOffsetM=float(np.median([abs(r['observedOffsetM']) for r in rr])))
        if model:item.update(errors(rr,model))
        bins.append(item)
    result=dict(runtimeEnabled=False,model=model,sources=sources,rejected=rejected,holdout=holdout,bins=bins,rows=rows,
        limitation='Passive settled-asphalt first-lap fit. No controller enabled; no maximum-grip or full-course tracking validation. A steering understeer fit does not prove that a tracking correction will improve achieved race pace.')
    a.output.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({k:v for k,v in result.items() if k!='rows'},indent=2))
