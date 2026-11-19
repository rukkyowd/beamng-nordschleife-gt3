"""Verify the fresh staged mission loaded the rebuilt model context."""
import sys, time
sys.path.insert(0, 'tools')
from beamng_native_mcp import call

for _ in range(120):
    s = call('run_lua', {'code': 'local id=gameplay_missions_missionManager.getForegroundMissionId();local m=id and gameplay_missions_missions.getMissionById(id);local sc=m and m.script;return jsonEncode({mission=id,active=sc and sc.raceActive or false,pending=sc and sc.pendingTask or nil})'})
    if isinstance(s, dict) and s.get('active'):
        break
    time.sleep(1)
print(s)

v = call('run_lua', {'code': """local id=gameplay_missions_missionManager.getForegroundMissionId()
local m=assert(gameplay_missions_missions.getMissionById(id))
local model=jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json')
local c=m.script:loadSurfaceModelContext()
return jsonEncode({mapVerified=c.mapVerified,hashMatch=c.sourceHash==model.sourceHashes['line_candidate.json'],reference=model.lineReference,frontRef=model.frontReferenceToRearAxleM})"""})
print(v)
assert v.get('mapVerified') and v.get('hashMatch') and v.get('reference') == 'front', v
print('PASS fresh mission loaded corrected model')
