from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute("""
events={}
function jsonEncode(v) return v end
function deepcopy(v) return v end
local player={getID=function() return 10 end,setActive=function(_,v) assert(v==1);events[#events+1]='active' end,queueLuaCommand=function(_,cmd) events[#events+1]='park' end}
local racer={getID=function() return 20 end}
be={getObjectByID=function(_,id) if id==10 then return player elseif id==20 then return racer end end,
enterVehicle=function(_,seat,v) events[#events+1]=v==player and 'enterPlayer' or 'enterAI' end}
mission={missionFolder='/test',missionTypeData={racerCount=1,playerStartIndex=2},lastUserSettings={},script={playerVehicleId=10,aiVehIds={20},updateVehicleIds=function() end,stopFullTelemetry=function() events[#events+1]='flush' end}}
gameplay_missions_missions={getMissionById=function() return mission end}
gameplay_missions_missionManager={getForegroundMissionId=function() return 'gheo_nordschleife_2026/aiRace/001-Scintilla' end,onScreenFadeState=function(state) assert(state==1 and events[#events]=='restart');events[#events+1]='fadeHandoff' end,startFromWithinMission=function(_,settings,instant) assert(instant==false);assert(events[#events]=='enterPlayer');assert(settings.setupModuleVehicles==1);events[#events+1]='restart' end}
""")
lua.execute((root/'tools/isolate_gt3_ai.lua').read_text())
lua.execute("assert(events[1]=='active' and events[2]=='park' and events[3]=='enterAI')")
lua.execute((root/'tools/reload_gt3_validation.lua').read_text())
lua.execute("assert(events[#events]=='fadeHandoff')")
print('PASS: player remains active while parked; capture flush and player restoration precede restart')
