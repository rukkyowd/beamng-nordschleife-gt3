"""Project exact real spline points without manufactured along-track error."""
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
profile=json.loads((root/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json').read_text())
lua=LuaRuntime(unpack_returned_tuples=True)
surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
context=dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM'])
assert surface.configure(lua.table_from(profile,recursive=True),'scintilla','sro_gt3_sequential',lua.table_from(context))
worst_before=0;worst_after=0;tested=0
for repair in (False,True):
    surface.selectLineRepair(lua.table_from(dict(gt3RaceEnabled=True,gt3SurfaceLineEnabled=True,gt3OpeningLineRepairEnabled=repair)))
    for index in list(range(1,len(profile['stations'])+1,37))+list(range(53,76)):
        for fraction in (.2,.6,.9):
            point=surface.sample(index,fraction).preferred
            road=surface.project(point)
            projected=surface.projectPreferred(point)
            assert projected is not None
            error=sum((projected.preferred[k]-point[k])**2 for k in (1,2,3))**.5
            worst_after=max(worst_after,error)
            if road:worst_before=max(worst_before,sum((road.preferred[k]-point[k])**2 for k in (1,2,3))**.5)
            assert error<1e-5,(index,fraction,error)
            tested+=1
assert worst_before>.1,'real geometry must exercise the old phase error'
print(f'PASS {tested} real preferred-point projections; worst original phase error {worst_before:.3f}m, refined {worst_after:.8f}m')
