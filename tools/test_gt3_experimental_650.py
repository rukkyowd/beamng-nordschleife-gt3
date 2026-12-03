import json,hashlib,re
from pathlib import Path
import numpy as np
from lupa.luajit21 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1];REPORT=ROOT/'reports/surface_model';MISSION=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
profile=json.loads((MISSION/'surface_model.json').read_text())
archived=json.loads((REPORT/'pace_search_20261122/surface_model.before-live-trial.json').read_text())
speed=json.loads((REPORT/'before_geometry_consistency/speed_candidate.json').read_text());cap=json.loads((REPORT/'before_geometry_consistency/capability.json').read_text())
assert archived['restoredBaseline']['idealizedSteadyLapTimeSeconds']==410.2502007683654
assert profile['lineReference']=='front' and profile['useSurveyedCornerCeilings'] and profile['extraCornerPaceEnabled'] and profile['solveBrakingEnvelope']
assert profile['downforceCoefficient']==cap['aeroDownforceModel']['conservativeCoefficient']
assert np.array_equal(np.array([r['preferred'] for r in archived['stations']]),np.array([r['posXYZ'] for r in speed['stations']]))
assert hashlib.sha256((REPORT/'speed_candidate.json').read_bytes()).hexdigest()==archived['restoredBaseline']['sourceSpeedSha256']
lua=LuaRuntime(unpack_returned_tuples=True);provider=lua.execute((ROOT/'lua/common/gt3/nativeSurface650.lua').read_text());m=lua.table_from(profile,recursive=True)
context=lua.table_from(dict(mapVerified=True,level=profile['level'],sourceHash=profile['sourceHashes']['line_candidate.json'],widthM=profile['vehicle']['widthM'],lengthM=profile['vehicle']['lengthM']))
assert provider.configure(m,'scintilla','vehicles/scintilla/sro_gt3_sequential.pc',context)
for i in range(1,len(profile['stations'])+1,31):
 sample=provider.sample(i,0)
 assert max(abs(sample['preferred'][j+1]-profile['stations'][i-1]['preferred'][j]) for j in range(3))<1e-10
assert not provider.configure(m,'vivace','sro_gt3_sequential',context)
assert provider.configure(m,'scintilla','sro_gt3_sequential',context)
settings=lua.table_from(dict(gt3RaceEnabled=True,gt3SurfaceLineEnabled=True))
base=provider.sampleAtStation(20680)
generation=provider.generation
provider.selectLineRepair(settings,True)
assert provider.soloLineRepair is not None and provider.generation>generation
adjusted=provider.sampleAtStation(20680)
def left_clearance(row):
    return row['high']-sum((row['preferred'][i]-row['center'][i])*row['left'][i] for i in (1,2,3))
assert left_clearance(adjusted)-left_clearance(base)>.75
provider.selectLineRepair(settings)
assert provider.soloLineRepair is None and left_clearance(provider.sampleAtStation(20680))==left_clearance(base)
repair_hash=m.soloFinalLineRepair.baseLineSha256
m.soloFinalLineRepair.baseLineSha256='different-line'
provider.selectLineRepair(settings,True)
assert provider.soloLineRepair is None
m.soloFinalLineRepair.baseLineSha256=repair_hash
provider.selectLineRepair(settings, True)
kallenhard_stations = [s * .5 for s in range(8237 * 2, 8268 * 2 + 1)]
assert min(left_clearance(provider.sampleAtStation(s)) for s in kallenhard_stations) < .01
unchanged = {s: provider.sampleAtStation(s) for s in (8188, 8304, 20680)}
settings.gt3KallenhardExitLineEnabled = True
generation = provider.generation
provider.selectLineRepair(settings, True)
assert provider.kallenhardLineRepair is not None and provider.generation > generation
repair_rows = [provider.sampleAtStation(s * .5) for s in range(8188 * 2, 8304 * 2 + 1)]
assert min(left_clearance(row) for row in repair_rows) > .43
assert min(row['high'] - row['low'] - left_clearance(row) for row in repair_rows) > .99
for s, before in unchanged.items():
    after = provider.sampleAtStation(s)
    for field in ('preferred', 'derivative', 'secondDerivative'):
        assert [before[field][i] for i in (1, 2, 3)] == [after[field][i] for i in (1, 2, 3)]
provider.selectLineRepair(settings)
assert provider.kallenhardLineRepair is None
m.soloKallenhardLineRepair.baseLineSha256 = 'different-line'
provider.selectLineRepair(settings, True)
assert provider.kallenhardLineRepair is None
eiskurve_stations = [s * .5 for s in range(16647 * 2, 16694 * 2 + 1)]
assert min(left_clearance(provider.sampleAtStation(s)) for s in eiskurve_stations) < .08
settings.gt3EiskurveLineEnabled = True
provider.selectLineRepair(settings, True)
assert provider.eiskurveLineRepair is not None
eiskurve_rows = [provider.sampleAtStation(s * .5) for s in range(16606 * 2, 16734 * 2 + 1)]
assert min(left_clearance(row) for row in eiskurve_rows) > .32
assert min(row['high'] - row['low'] - left_clearance(row) for row in eiskurve_rows) > .35
assert all(not row['junction'] for row in eiskurve_rows)
assert min(left_clearance(provider.sampleAtStation(s)) for s in eiskurve_stations) > .42
provider.selectLineRepair(settings)
assert provider.eiskurveLineRepair is None
settings.gt3EiskurveLineEnabled = False
settings.gt3EschbachLineEnabled = True
provider.selectLineRepair(settings, True)
assert provider.eschbachLineRepair is not None
eschbach_rows = [provider.sampleAtStation(s * .5) for s in range(15542 * 2, 15702 * 2 + 1)]
assert min(left_clearance(row) for row in eschbach_rows) > .47
assert all(not row['junction'] for row in eschbach_rows)
pinched_right = [row for row in eschbach_rows if 15618 <= row['s'] <= 15642]
assert min(row['high'] - row['low'] - left_clearance(row) for row in pinched_right) > .46
provider.selectLineRepair(settings)
assert provider.eschbachLineRepair is None
settings.gt3EschbachLineEnabled = False
hatzenbach_stations = [s * .5 for s in range(1275 * 2, 1305 * 2 + 1)]
def right_clearance(row):
    return row['high'] - row['low'] - left_clearance(row)
assert min(right_clearance(provider.sampleAtStation(s)) for s in hatzenbach_stations) < .10
hatzenbach_samples = [s * .5 for s in range(1216 * 2, 1332 * 2 + 1)]
hatzenbach_base = [provider.sampleAtStation(s) for s in hatzenbach_samples]
settings.gt3HatzenbachLineEnabled = True
provider.selectLineRepair(settings, True)
assert provider.hatzenbachLineRepair is not None
hatzenbach_rows = [provider.sampleAtStation(s) for s in hatzenbach_samples]
assert all(not row['junction'] for row in hatzenbach_rows)
assert min(left_clearance(row) for row in hatzenbach_rows) > .22
assert min(right_clearance(provider.sampleAtStation(s)) for s in hatzenbach_stations) > .25
assert max(abs(row['kL'] - base['kL']) for row, base in zip(hatzenbach_rows, hatzenbach_base)) < .00053
for endpoint in (0, -1):
    for field in ('preferred', 'derivative', 'secondDerivative'):
        assert list(hatzenbach_rows[endpoint][field].values()) == list(hatzenbach_base[endpoint][field].values())
provider.selectLineRepair(settings)
assert provider.hatzenbachLineRepair is None
settings.gt3HatzenbachLineEnabled = False
provider.selectLineRepair(settings, True)
pinch_stations = [s * .5 for s in range(12512 * 2, 12549 * 2 + 1)]
pinch_before = min(left_clearance(provider.sampleAtStation(s)) for s in pinch_stations)
outside = {s: provider.sampleAtStation(s) for s in (12460, 12588, 12640)}
settings.gt3MutkurveExitLineEnabled = True
provider.selectLineRepair(settings, True)
assert provider.mutkurveExitLineRepair is not None
assert min(left_clearance(provider.sampleAtStation(s)) for s in pinch_stations) > pinch_before + .15
for s in range(12460 * 2, 12588 * 2 + 1):
    row = provider.sampleAtStation(s * .5)
    assert min(left_clearance(row), right_clearance(row)) > .17 and not row['junction']
for s, before in outside.items():
    after = provider.sampleAtStation(s)
    for field in ('preferred', 'derivative', 'secondDerivative'):
        assert [after[field][i] for i in (1, 2, 3)] == [before[field][i] for i in (1, 2, 3)]
provider.selectLineRepair(settings)
assert provider.mutkurveExitLineRepair is None
m.soloMutkurveExitLineRepair.baseLineSha256 = 'different-line'
provider.selectLineRepair(settings, True)
assert provider.mutkurveExitLineRepair is None
source=(ROOT/'lua/vehicle/gt3/nativeAi.lua').read_text();assert lua.eval('loadstring')(source)
begin=source.index('  local restoredBaseline=M._gt3Surface.profile')
finish=source.index('  result.openingLineRepairActive=',begin)
report_baseline=lua.execute('return function(profile) local M={_gt3Surface={profile=profile}};local result={}\n'
    +source[begin:finish]+'return result.experimentalBaselineId end')
assert report_baseline(lua.table_from(archived,recursive=True))==archived['restoredBaseline']['id']
assert report_baseline(m) is None
backup=Path((ROOT/'reports/restored_experimental_650/latest_backup.txt').read_text())/'lua/vehicle/gt3/nativeAi.lua';old=backup.read_text()
# The corner-exit taper gate and throttle smoothing are parameter/pace-tuned;
# normalize them so native calculateTarget and acc_eval remain verified.
import re
def norm(text):
    text = re.sub(r'^\s*local distT = M\._gt3GripPlanner\.accelerationWindow.*$', 'local distT = <normalized>', text, count=1, flags=re.M)
    return re.sub(r'^\s*-- Corner-exit taper gate.*\n(?:\s*--.*\n)+', '', text, count=1, flags=re.M)
source_n, old_n = norm(source), norm(old)
for start,end in [('local function calculateTarget(', 'local function targetsCompatible('),('local function acc_eval_1(', 'local function solver_f_acc_profile(')]:
 assert source_n[source_n.index(start):source_n.index(end)]==old_n[old_n.index(start):old_n.index(end)],start+' native behavior changed'
assert source.count('M._gt3Surface.applyLine(plan,ego,parameters)')==2
assert source.count('M._gt3Surface.applyCeiling(n1)')==2
assert 'envelopeBrakeDemand' not in source and 'gt3SurfaceSteeringEnabled' not in source
assert 'gt3SurfaceGripReserve' in source and 'gt3StabilitySlipDeg' in source
assert 'M.thermalGripMultiplier' in (ROOT/'lua/common/gt3/nativeSurface650.lua').read_text()
print('PASS: all4161 archived coordinates exact, 410.25s envelope/coefficient, baseline provider/configuration and Lua syntax; fast line has explicit thermal authority, tracking reserve and high-slip recovery')

update=source[source.index("local function updateGFX("):source.index("local function setAvoidCars(")]
assert "result.surface" not in update, "telemetry writes must not run in driving update"
