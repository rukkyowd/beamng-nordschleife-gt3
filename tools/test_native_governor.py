"""Execute the current native mission governor and its queued vehicle commands."""
import json
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
mission = root / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("package.path=.....'/lua/common/?.lua;'..package.path",root.as_posix())
lua.globals().raceData = lua.table_from(json.loads((mission / 'race.race.json').read_text()), recursive=True)
lua.execute('''
function log() end
function ui_message() end
function deepcopy(value)
 if type(value)~='table' then return value end
 local result={};for k,v in pairs(value) do result[k]=deepcopy(v) end;return result
end
function serialize() return '{"start", "finish"}' end
function jsonReadFile() return raceData end
local V = {}; V.__index = V
function vec3(x,y,z) return setmetatable({x=x,y=y,z=z}, V) end
function V.__sub(a,b) return vec3(a.x-b.x,a.y-b.y,a.z-b.z) end
function V:length() return math.sqrt(self.x^2+self.y^2+self.z^2) end
function V:squaredDistance(b) local d=self-b; return d.x^2+d.y^2+d.z^2 end
function V:cross(b) return vec3(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
commands = {}; pos=vec3(0,0,0)
vehicle = {queueLuaCommand=function(_,cmd) commands[#commands+1]=cmd end,
 getPosition=function() return pos end, getVelocity=function() return vec3(40,0,0) end}
be = {getObjectByID=function(_,id) assert(id==101); return vehicle end}
controller = {setFreeze=function() end, getControllerSafe=function() end}
electrics={values={}}
ai = {gt3NativeRaceVersion=650034,setParameters=function(p) params=params or {}; for k,v in pairs(p) do params[k]=v end end, setAggression=function(v) aggression=v end,
 signalGo=function() end, setRacing=function() end,
 driveUsingPath=function(p) pathArgs=p; aggression=p.aggression end,
 setSpeedProfileMode=function(v) profile=v end,
 setSpeedMode=function(v) speedMode=v end, setSpeed=function(v) speed=v end,
 setSafetyDistance=function(v) safety=v end,
 setLateralOffsetRange=function(v) offsetRange=v end,
 setLateralOffsetScale=function(v) offsetScale=v end}
function runCommands()
 for _,cmd in ipairs(commands) do assert(loadstring(cmd))() end
 commands={}
end
''')
source=(mission/'script.lua').read_text()
lua.execute('requireForMission=require')
# This traversal also checks human-reset exclusion. Exercise that supported
# mode explicitly even when the current exhibition defaults to all-AI.
factory = lua.execute(source.replace('local ALL_AI_MODE=true','local ALL_AI_MODE=false'))
lua.globals().governor = factory()
lua.execute('''
governor.playerVehicleId=7; governor.aiVehIds={101}
-- Isolate sector ownership from battle modifiers; no racecraft state is
-- present yet, as on the first startup tick. Sector updates must still run.
governor.updateRacecraft=function() end
local productionTelemetryUpdate=governor.updateFullTelemetry
governor:stopFullTelemetry('test_stop')
assert(governor.fullTelemetrySuppressed)
governor.raceActive=true
productionTelemetryUpdate(governor,0.1)
assert(governor.fullTelemetryIds==nil, 'explicit telemetry stop must not restart on next update')
governor.raceActive=false
governor.mission={mgr={states={states={race={active=true,transitionStack={aiVehIds={101,102,103}}}}},variables={get=function(_,name) assert(name=='playerId');return 7 end}}}
governor:updateVehicleIds()
assert(#governor.aiVehIds==3,'complete authoritative roster must replace early partial grid')
governor.mission=nil; governor.aiVehIds={101}
-- Telemetry physics/filesystem behavior is exercised in test_fulltelemetry.py.
governor.updateFullTelemetry=function() end
governor.cachedAiPath={'start','finish'}
governor:loadNodes()
assert(#governor.cachedNodes==1039)
governor:stageGrid(); runCommands()
oldAi=ai; oldAi.gt3NativeRaceVersion=nil
oldAi.setMode=function(mode) assert(mode=='disabled'); oldDisabled=true end
local replacement={}; for k,v in pairs(oldAi) do replacement[k]=v end
replacement.gt3NativeRaceVersion=650034
require=function(name) assert(name=='gt3/nativeAi'); return replacement end
pos=governor.cachedNodes[1].pos
governor:startRaceLaunch(); runCommands()
assert(oldDisabled and ai==replacement and package.loaded.ai==replacement, 'unique module installed before launch')
assert(aggression>1.18 and aggression<=1.65)
assert(params.staticFrictionCoefMult<=1.08)
assert(params.gt3RaceEnabled and params.gt3RoadEdgeClearance==0.5)
assert(safety==1.1 and offsetScale==0.1 and offsetRange==0.15)
assert(speedMode=='off' and speed==nil and profile=='Back')
assert(pathArgs.avoidCars=='on')
assert(params.gt3SessionAggression==1.28 and params.gt3SessionTurnForce==1.9)
-- Traverse actual geometry, including the lap wrap and curb-heavy sectors.
for i=1,#governor.cachedNodes do
 pos=governor.cachedNodes[i].pos
 governor:onUpdate(0.02,0.02,0.02); runCommands()
 assert(aggression<=1.65 and params.staticFrictionCoefMult<=1.08)
 local fields=raceData.pathnodes[i].customFields.values
 assert(math.abs(fields.aggression-aggression)<0.001, 'node pace conflicts with governor i='..i..' expected='..tostring(fields.aggression)..' actual='..tostring(aggression))
 assert(math.abs(fields.turnForceCoef-params.turnForceCoef)<0.001, 'node steering conflicts with governor')
 assert(params.lookAheadKv>=(i<=20 and 0.30 or 0.5) and params.lookAheadKv<=0.66, tostring(i)..' kv='..tostring(params.lookAheadKv))
 if i<=15 then assert(params.lookAheadKv<=0.45, 'T13 tracking must retain the shorter sightline') end
 if (i>=23 and i<=28) or (i>=364 and i<=411) or (i>=604 and i<=631) or (i>=819 and i<=841) or (i>=879 and i<=903) then
  assert(params.lookAheadKv>=0.60-0.035-1e-6, 'tuned lookahead floor respects bounded transition i='..i..' kv='..params.lookAheadKv)
 end
 if i==744 then assert(safety==1.5, 'Wippermann curb clearance') end
 if i==94 then assert(aggression==1.65, 'flat approach is not capped by crest sector name') end
 if i==862 then assert(params.staticFrictionCoefMult==0.93, 'jump reserve preserved') end
end
-- Battle modifiers use separate safety and friction fields in queued commands.
governor.racecraftState[101]={battle=true,attacking=true,gapAhead=.5,gapBehind=5}
governor.lastNode[101]=10;pos=governor.cachedNodes[13].pos
governor:onUpdate(.02,.02,.02);runCommands()
assert(params.staticFrictionCoefMult<=1.08 and params.staticFrictionCoefMult~=1.3)
assert(math.abs(params.gt3SessionAggression-aggression)<.005 and math.abs(params.gt3SessionTurnForce-params.turnForceCoef)<.005)
governor.lastNode[101]=1038
governor.racecraftState[101]=nil
pos=governor.cachedNodes[1].pos
governor:onUpdate(0.02,0.02,0.02); runCommands()
assert(governor.lastNode[101]==0, 'lap wrap')
governor.lastNode[101]=743
governor:onVehicleReset(101); runCommands()
assert(safety==1.5 and speedMode=='off')
governor:onVehicleReset(7); assert(#commands==0, 'human reset protected')
-- Optional Peregrinus API absence must keep stock native AI working.
ai.setSafetyDistance=nil; ai.setLateralOffsetRange=nil; ai.setLateralOffsetScale=nil
governor:onVehicleReset(101); runCommands()
governor:onStop(); runCommands(); assert(not governor.raceActive and not params.gt3RaceEnabled)
-- A partial spawn at the default map location must never launch at waypoint 1.
governor.aiVehIds={101};governor:loadNodes();pos=vec3(800,-1250,350)
governor:startRaceLaunch();runCommands()
assert(not governor.raceActive and governor.launchError:find('outside the starting grid'))
''')
lua.execute('require=requireForMission')
all_ai_factory=lua.execute(source.replace('local ALL_AI_MODE=false','local ALL_AI_MODE=true'))
lua.globals().allAiGovernor=all_ai_factory()
lua.execute('''
allAiGovernor.playerVehicleId=7
allAiGovernor.mission={mgr={states={states={race={active=true,transitionStack={aiVehIds={101,102,103}}}}},variables={get=function()return 7 end}}}
allAiGovernor:updateVehicleIds();allAiGovernor:updateVehicleIds()
assert(#allAiGovernor.aiVehIds==4,'all-AI mode adds the provided player exactly once')
local count=0;for _,id in ipairs(allAiGovernor.aiVehIds) do if id==7 then count=count+1 end end
assert(count==1,'all-AI player enrollment is idempotent')
''')
print('PASS: native governor, 1039 nodes, pace/grip, lap wrap, human reset exclusion, all-AI enrollment and stock API fallback')
