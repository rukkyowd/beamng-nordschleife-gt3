"""Exercise GE refresh against authoritative mission IDs and preserve race state."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute('''
function log() end
local id='gheo_nordschleife_2026/aiRace/001-Scintilla'
mission={missionFolder='/gameplay/missions/'..id,
 script={aiVehIds={7,101},playerVehicleId=7,raceActive=true,lastNode={[101]=93}}}
gameplay_missions_missionManager={getForegroundMissionId=function() return id end}
gameplay_missions_missions={getMissionById=function(v) assert(v==id);return mission end}
factory=function(args) assert(args.mission==mission);return {updated=true} end
function loadfile(path)
 assert(path=='/gameplay/missions/'..id..'/script.lua')
 return function() return factory end
end
queued={}
be={getObjectByID=function(_,id)
 assert(id==101,'human or ambient vehicle touched')
 return {queueLuaCommand=function(_,cmd) queued[#queued+1]=cmd end}
end}
''')
lua.globals().extension=lua.execute((root/'lua/ge/extensions/gt3RaceControl.lua').read_text())
lua.execute('''
extension.onExtensionLoaded()
assert(mission.script.updated and mission.script.raceActive)
assert(mission.script.lastNode[101]==93 and #queued==1)
assert(package.loaded[mission.missionFolder..'/script']==factory)
gameplay_missions_missionManager.getForegroundMissionId=function() return 'other/mission' end
extension.onExtensionLoaded(); assert(#queued==1)
''')
assert not (root/'lua/vehicle/ai.lua').exists(), 'global native AI path must not conflict with Peregrinus'
assert (root/'lua/vehicle/gt3/nativeAi.lua').exists()
print('PASS unique native module, GE mission-cache refresh, preserved race state, human exclusion and unrelated mission isolation')
