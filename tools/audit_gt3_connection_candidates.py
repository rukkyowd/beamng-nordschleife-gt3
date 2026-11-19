"""Replay connection selection near a recorded tracking departure.

The replay anchor is the recorded front point projected to the surface. Native
plan[1] is not logged, so this is a reference/selection audit, not an exact
controller replay or proof of driveability.
"""
import argparse,json,math
from pathlib import Path
from lupa.luajit21 import LuaRuntime
p=argparse.ArgumentParser();p.add_argument('run');p.add_argument('vehicle',type=int);p.add_argument('--times',type=float,nargs='+',required=True);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[1];user=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current'
profile=json.loads((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json').read_text())
calibration=json.loads((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/steering_calibration.json').read_text())
lua=LuaRuntime(unpack_returned_tuples=True);surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
tab=lambda x:lua.table_from(x,recursive=True)
assert surface.configure(tab(profile),'scintilla','sro_gt3_sequential',tab(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])))
surface.selectLineRepair(tab(dict(gt3RaceEnabled=True,gt3SurfaceLineEnabled=True,gt3OpeningLineRepairEnabled=True)))
chosen={}
for line in (user/f'gt3_fulltelemetry_{a.run}_veh_{a.vehicle}.jsonl').open():
    r=json.loads(line)
    if 'simTime' not in r:continue
    for t in a.times:
        if abs(r['simTime']-t)<abs(chosen.get(t,{}).get('simTime',1e10)-t):chosen[t]=r
out=[]
for t,r in chosen.items():
    anchor=surface.projectPreferred(tab(r['frontPosXYZ']))
    delta=[r['frontPosXYZ'][k]-anchor.preferred[k+1] for k in (0,1)]
    front_offset=[r['frontPosXYZ'][k]-r['posXYZ'][k] for k in range(3)]
    velocity=surface.frontReferenceVelocity(tab(r['velXYZ']),tab(r['upVecXYZ']),r['yawRate'],tab(front_offset))
    condition=min(1,r['staticFrictionCoef']/surface.rawMu(r['speedMps']))*r['nativeThermalGripMultiplier']
    for front_tangent in (False,True):
        direction,_=surface.connectionDirection(tab(dict(dirVec=r['dirVecXYZ'],gt3FrontVelocity=[velocity[k] for k in (1,2,3)])),tab(dict(gt3FrontVelocityConnectionEnabled=front_tangent)))
        derivative=[(direction[k+1]-anchor.tangent[k+1])*anchor.parameterSpeed for k in (0,1)]
        for measured_footprint in (False,True):
            surface.profile.frontReferenceToRearAxleM=calibration['frontReferenceToRearAxleM'] if measured_footprint else None
            selected=surface.selectConnection(anchor,tab(delta),tab(derivative),max(12,min(40,r['speedMps']*.7)),None)
            length=selected.length;peak=0;min_normal=1e10
            for i in range(math.ceil(length)+1):
                d=length*i/math.ceil(length)
                b,s,_=surface.connectionPoint(anchor,tab(delta),tab(derivative),length,d)
                before,_,_=surface.connectionPoint(anchor,tab(delta),tab(derivative),length,max(0,d-.1))
                middle,_,_=surface.connectionPoint(anchor,tab(delta),tab(derivative),length,max(0,d-.1)+.1)
                after,_,_=surface.connectionPoint(anchor,tab(delta),tab(derivative),length,max(0,d-.1)+.2)
                ab=[middle[k]-before[k] for k in (1,2,3)];bc=[after[k]-middle[k] for k in (1,2,3)]
                la=math.sqrt(sum(x*x for x in ab));lb=math.sqrt(sum(x*x for x in bc))
                if min(la,lb)<1e-6:continue
                curvature=[2*(bc[k]/lb-ab[k]/la)/(la+lb) for k in range(3)]
                tangent=[after[k]-before[k] for k in (1,2,3)];norm=math.sqrt(sum(x*x for x in tangent));tangent=[x/norm for x in tangent]
                u=[s.up[k] for k in (1,2,3)];lateral=[u[1]*tangent[2]-u[2]*tangent[1],u[2]*tangent[0]-u[0]*tangent[2],u[0]*tangent[1]-u[1]*tangent[0]]
                norm=math.sqrt(sum(x*x for x in lateral));lateral=[x/norm for x in lateral]
                data=tab(dict(kL=sum(x*y for x,y in zip(curvature,lateral)),kN=sum(x*y for x,y in zip(curvature,u)),up=u,lateral=lateral,conditionScale=condition,frictionMult=r['staticFrictionCoefMult'],gripReserve=r['surfaceGripReserve']))
                _,normal,lat,mu=surface.forceBudget(r['speedMps']**2,data)
                peak=max(peak,abs(lat)/max(.01,mu*max(0,normal)));min_normal=min(min_normal,normal/9.80665)
            out.append(dict(time=r['simTime'],speedKph=r['speedKph'],frontTangent=front_tangent,measuredFrontBodyLever=measured_footprint,lengthM=length,minimumClearanceM=selected.minimumClearance,corridorFeasible=selected.feasible,peakInstantaneousForceUtilization=peak,minimumPredictedNormalG=min_normal))
a.output.write_text(json.dumps(dict(run=a.run,rows=out,limitation=__doc__),indent=2)+'\n')
for r in out:print(json.dumps(r))
