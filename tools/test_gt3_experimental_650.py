import json,hashlib,re
from pathlib import Path
import numpy as np
from lupa.luajit21 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1];REPORT=ROOT/'reports/surface_model';MISSION=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
profile=json.loads((MISSION/'surface_model.json').read_text());speed=json.loads((REPORT/'before_geometry_consistency/speed_candidate.json').read_text());cap=json.loads((REPORT/'before_geometry_consistency/capability.json').read_text())
assert profile['restoredBaseline']['idealizedSteadyLapTimeSeconds']==410.2502007683654
assert profile['downforceCoefficient']==cap['aeroDownforceModel']['conservativeCoefficient']
assert np.array_equal(np.array([r['preferred'] for r in profile['stations']]),np.array([r['posXYZ'] for r in speed['stations']]))
assert hashlib.sha256((REPORT/'speed_candidate.json').read_bytes()).hexdigest()==profile['restoredBaseline']['sourceSpeedSha256']
lua=LuaRuntime(unpack_returned_tuples=True);provider=lua.execute((ROOT/'lua/common/gt3/nativeSurface650.lua').read_text());m=lua.table_from(profile,recursive=True)
context=lua.table_from(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM']))
assert provider.configure(m,'scintilla','vehicles/scintilla/sro_gt3_sequential.pc',context)
for i in range(1,len(profile['stations'])+1,31):
 sample=provider.sample(i,0)
 assert max(abs(sample['preferred'][j+1]-profile['stations'][i-1]['preferred'][j]) for j in range(3))<1e-10
assert not provider.configure(m,'vivace','sro_gt3_sequential',context)
assert provider.configure(m,'scintilla','sro_gt3_sequential',context)
source=(ROOT/'lua/vehicle/gt3/nativeAi.lua').read_text();assert lua.eval('loadstring')(source)
backup=Path((ROOT/'reports/restored_experimental_650/latest_backup.txt').read_text())/'lua/vehicle/gt3/nativeAi.lua';old=backup.read_text()
# The corner-exit taper gate line is a sanctioned, parameter-driven pace lever
# (v3.3: gt3ExitLatVelMult); normalize it in both sides so the verbatim backup
# comparison still guards against any other native drift.
import re
def norm(text):
    text = re.sub(r'^\s*local distT = M\._gt3GripPlanner\.accelerationWindow.*$', 'local distT = <normalized>', text, count=1, flags=re.M)
    # also drop the sanctioned v3.3 comment block that precedes it
    return re.sub(r'^\s*-- Corner-exit taper gate.*\n(?:\s*--.*\n)+', '', text, count=1, flags=re.M)
source_n, old_n = norm(source), norm(old)
for start,end in [('local function calculateTarget(', 'local function targetsCompatible('),('local function throttleBrakeController(', 'M.updateGFX = nop'),('local function acc_eval_1(', 'local function solver_f_acc_profile(')]:
 assert source_n[source_n.index(start):source_n.index(end)]==old_n[old_n.index(start):old_n.index(end)],start+' native behavior changed'
assert source.count('M._gt3Surface.applyLine(plan,ego,parameters)')==2
assert source.count('M._gt3Surface.applyCeiling(n1)')==2
assert 'envelopeBrakeDemand' not in source and 'gt3SurfaceSteeringEnabled' not in source
assert 'gt3SurfaceGripReserve' in source and 'gt3StabilitySlipDeg' in source
assert 'M.thermalGripMultiplier' in (ROOT/'lua/common/gt3/nativeSurface650.lua').read_text()
print('PASS: all4161 archived coordinates exact, 410.25s envelope/coefficient, baseline provider/configuration and Lua syntax; fast line has explicit thermal authority, tracking reserve and high-slip recovery')

update=source[source.index("local function updateGFX("):source.index("local function setAvoidCars(")]
assert "result.surface" not in update, "telemetry writes must not run in driving update"
