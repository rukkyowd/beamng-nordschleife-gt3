"""Check the actual Lua repair against archived collision geometry and body poses."""
import json
from pathlib import Path
import numpy as np
from lupa.luajit21 import LuaRuntime
from gt3_surface_model import load_collision, CollisionSurface
from gt3_line_geometry import front_reference_body_frame, footprint_box_center, longitudinal_footprint_offsets
from gt3_wall_geometry import wall_intersections

root=Path(__file__).resolve().parents[1]
profile_path=root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'
profile=json.loads(profile_path.read_text())
steering=json.loads((profile_path.parent/'steering_calibration.json').read_text())
baseline=json.loads((root/'reports/pace_stability_recovery/opening_repair_baseline/surface_model.json').read_text())
assert profile['stations']==baseline['stations'], 'Archived station positions and derivatives must remain unchanged'
lua=LuaRuntime(unpack_returned_tuples=True)
provider=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
provider.profile=lua.table_from(profile,recursive=True)
settings=dict(gt3RaceEnabled=True,gt3SurfaceLineEnabled=True,gt3OpeningLineRepairEnabled=True)
provider.selectLineRepair(lua.table_from(dict(settings,gt3OpeningLineRepairEnabled=False)))
assert provider.lineRepair is None, 'Repair is opt-in only'
provider.profile.lineClearanceRepair.baseLineSha256='different-line'
provider.selectLineRepair(lua.table_from(settings))
assert provider.lineRepair is None, 'Repair cannot apply to an unmatched line'
provider.profile.lineClearanceRepair.baseLineSha256=profile['sourceHashes']['line_candidate.json']
generation=provider.generation
provider.selectLineRepair(lua.table_from(settings))
assert provider.lineRepair is not None and provider.generation>generation, 'Activation invalidates cached geometry'
provider.selectLineRepair(lua.table_from(dict(settings,gt3RaceEnabled=False)))
assert provider.lineRepair is None, 'Disabled racing restores base geometry'
provider.selectLineRepair(lua.table_from(settings))
repair=profile['lineClearanceRepair']
rolling=profile['rollingLineClearanceRepair']
assert provider.rollingLineRepair is not None
for edge in (rolling['centerM']-rolling['halfLengthM'], rolling['centerM']+rolling['halfLengthM']):
    assert provider.repairOffset(edge,provider.rollingLineRepair)==(0,0,0), 'Rolling repair joins C2'

for s in (0,repair['centerM']-repair['halfLengthM'],repair['centerM']+repair['halfLengthM'],1000):
    assert provider.repairOffset(s)==(0,0,0), 'Repair must meet baseline with zero displacement/slope/curvature'
for s in np.arange(261,369,.7):
    h=.001;w,dw,ddw=provider.repairOffset(float(s))
    before=provider.repairOffset(float(s-h))[0];after=provider.repairOffset(float(s+h))[0]
    assert abs((after-before)/(2*h)-dw)<1e-7
    assert abs((after-2*w+before)/h**2-ddw)<1e-7
triangles,materials,_=load_collision(root/'reports/surface_model/sources')
surface=CollisionSurface(triangles,materials)
stations=profile['stations'];axis=np.array([r['s'] for r in stations]);vehicle=profile['vehicle']
wall_failures=[];support_failures=[];maximum_height_error=0;poses=0
for s in np.r_[np.arange(83,142,.5),np.arange(250,380.001,.5)]:
    index=int(np.searchsorted(axis,s,side='right')-1)
    fraction=(s-axis[index])/(axis[index+1]-axis[index])
    sample=provider.sample(index+1,float(fraction))
    xyz=lambda table:np.array([table[k] for k in (1,2,3)])
    p=xyz(sample.preferred);up=xyz(sample.up);tangent=xyz(sample.tangent)
    ground=surface.vertical_hit(p)
    if ground:maximum_height_error=max(maximum_height_error,abs(ground['z']-p[2]))
    body,_=front_reference_body_frame(tangent,up,sample.kL,steering['frontReferenceToRearAxleM'])
    # Cover the kinematic body pose and the nearly tangent body headings
    # actually recorded at contact; check both with the original0.5m allowance.
    base_left=np.cross(up,body);base_left/=np.linalg.norm(base_left)
    headings=[body,tangent]
    for angle in (-5,5):
        a=np.deg2rad(angle);headings.append(body*np.cos(a)+base_left*np.sin(a))
    for forward in headings:
        left=np.cross(up,forward);left/=np.linalg.norm(left)
        tracking_errors=(-.45,0,.45) if s<142 else (0,)
        for tracking_error in tracking_errors:
            poses+=1
            placed=p+left*tracking_error
            walls=wall_intersections(surface,footprint_box_center(placed,forward,vehicle['lengthM'],'front'),
                forward,up,vehicle['widthM']+1,vehicle['lengthM'],vehicle['heightM'])
            if walls:wall_failures.append(dict(stationM=float(s),triangle=walls[0]))
            for longitudinal in longitudinal_footprint_offsets(vehicle['lengthM'],'front'):
                for side in (-1,1):
                    probe=placed+forward*longitudinal+left*side*(vehicle['widthM']*.5+.5)
                    hit=surface.support_hit(probe)
                    if not hit or hit['material'] not in ('asph','karussel'):
                        support_failures.append(dict(stationM=float(s),material=hit and hit['material']))

result=dict(status='Offline evidence only; live tracking and pace remain unvalidated.',
    archivedStationsUnchanged=True,posesChecked=poses,wallViolations=len(wall_failures),
    supportViolations=len(support_failures),maximumCenterHeightErrorM=maximum_height_error,
    wallExamples=wall_failures[:10],supportExamples=support_failures[:10])
(root/'reports/pace_stability_recovery/opening_line_repair_geometry_audit.json').write_text(json.dumps(result,indent=2))
print(json.dumps(result,indent=2))
if wall_failures or support_failures or maximum_height_error>.03:
    raise SystemExit('Local repair does not meet offline geometry acceptance')
