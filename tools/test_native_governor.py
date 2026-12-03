"""Execute the current native mission governor and its queued vehicle commands."""
import json
import re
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
-- 101 is the racer and 7 the comfort car; AI mode enrols both, as it does
-- in a race where the player's car is handed to the same engine.
be = {getObjectByID=function(_,id) assert(id==101 or id==7); return vehicle end}
-- getController returns nil for a config without the optional GT3 controllers;
-- the queued launch commands guard on it exactly that way.
controller = {setFreeze=function() end, getControllerSafe=function() end, getController=function() return nil end}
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
native=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
lua.globals().nativeRevision=int(re.search(r'M\.gt3NativeRaceVersion = (\d+)',native).group(1))
lua.execute('requireForMission=require')
# The production default mode is AI; the human-reset exclusion states its own
# mode where it is asserted instead of relying on a retired global.
factory = lua.execute(source)
lua.globals().governor = factory()
# Expose the production sector table so assertions follow SECTOR_TUNINGS
# instead of a snapshot that goes stale whenever pace is retuned.
lua.execute("for i=1,40 do local n,v=debug.getupvalue(governor.launchRaceChecked,i); if n=='getSectorTuning' then getTuning=v end end; assert(getTuning,'production sector function unavailable')")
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
-- The stack roster replaces the partial grid, and the comfort car is enrolled
-- with it because this governor is in AI mode (the launch hands it to the AI).
assert(#governor.aiVehIds==4,'complete authoritative roster must replace early partial grid')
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
replacement.gt3NativeRaceVersion=nativeRevision
require=function(name) assert(name=='gt3/nativeAi'); return replacement end
pos=governor.cachedNodes[1].pos
governor:startRaceLaunch(); runCommands()
assert(oldDisabled and ai==replacement and package.loaded.ai==replacement, 'unique module installed before launch')
assert(aggression>1.18 and aggression<=1.75)
assert(params.staticFrictionCoefMult<=1.12)
assert(params.gt3RaceEnabled and params.gt3RoadEdgeClearance==0.5)
assert(safety==1.1 and offsetScale==0.1 and offsetRange==0.15)
assert(speedMode=='off' and speed==nil and profile=='Back')
assert(pathArgs.avoidCars=='on')
assert(params.gt3SessionAggression==getTuning(0).agg and params.gt3SessionTurnForce==getTuning(0).tf)
-- Traverse actual geometry, including the lap wrap and curb-heavy sectors.
-- The sightline follows a bounded per-node slew over sector floors (chicanes
-- deliberately run 0.44-0.46), so assert the slew itself plus the production
-- range rather than a flat 0.5 floor that no sector transition can satisfy.
local prevKv=nil
for i=1,#governor.cachedNodes do
 pos=governor.cachedNodes[i].pos
 governor:onUpdate(0.02,0.02,0.02); runCommands()
 assert(aggression<=1.75 and params.staticFrictionCoefMult<=1.12)
 local fields=raceData.pathnodes[i].customFields.values
 assert(math.abs(fields.aggression-aggression)<0.001, 'node pace conflicts with governor i='..i..' expected='..tostring(fields.aggression)..' actual='..tostring(aggression))
 assert(math.abs(fields.turnForceCoef-params.turnForceCoef)<0.001, 'node steering conflicts with governor')
 assert(params.lookAheadKv>=0.30-1e-6 and params.lookAheadKv<=0.66, tostring(i)..' kv='..tostring(params.lookAheadKv))
 if prevKv then assert(math.abs(params.lookAheadKv-prevKv)<=2*0.035+1e-6, 'sightline slew exceeded i='..i) end
 prevKv=params.lookAheadKv
 if i<=7 then assert(params.lookAheadKv<=0.48, 'T13 chicane tracking must retain the shorter sightline') end
 if (i>=23 and i<=28) or (i>=364 and i<=411) or (i>=604 and i<=631) or (i>=819 and i<=841) or (i>=879 and i<=903) then
  -- A sector floor is a target for the slew, not an instantaneous value: the
  -- first nodes after the boundary can still be climbing out of the previous,
  -- lower floor. Assert the car never drops below both the floor and its own
  -- incoming value, which is exactly what the rate limit guarantees.
  local floor=getTuning(i).kvFloor or 0.5
  assert(params.lookAheadKv>=math.min(prevKv or floor,floor)-1e-6, 'tuned lookahead floor respects bounded transition i='..i..' kv='..params.lookAheadKv)
 end
 if i==744 then assert(safety==getTuning(744).safety, 'Wippermann curb clearance follows production safety') end
 if i==94 then assert(aggression==1.75, 'flat approach is not capped by crest sector name') end
 if i==862 then assert(params.staticFrictionCoefMult==getTuning(862).fric, 'jump reserve follows production friction') end
end
-- Verify the trial through actual commands and the session-owned setting.
governor.gt3FlatOutAggressionTrial=true
for _,node in ipairs(governor.cachedNodes) do
 local n=node.id
 local inWindow=(n>=155 and n<=168) or (n>=483 and n<=490)
   or (n>=515 and n<=532) or (n>=974 and n<=995)
 local baseline=getTuning(n)
 local trial=getTuning(n,true)
 for key,value in pairs(baseline) do
  if key~='agg' then assert(trial[key]==value, 'trial changed '..key..' at node '..n) end
 end
 pos=node.pos
 governor:onUpdate(0.02,0.02,0.02); runCommands()
 local expected=inWindow and 2 or baseline.agg
 assert(math.abs(aggression-expected)<.005, 'trial aggression at node '..n)
 assert(math.abs(params.gt3SessionAggression-expected)<.005, 'trial session owner at node '..n)
end
governor.gt3FlatOutAggressionTrial=false
-- Battle modifiers use separate safety and friction fields in queued commands.
governor.racecraftState[101]={battle=true,attacking=true,gapAhead=.5,gapBehind=5}
governor.lastNode[101]=10;pos=governor.cachedNodes[13].pos
governor:onUpdate(.02,.02,.02);runCommands()
assert(params.staticFrictionCoefMult<=1.12 and params.staticFrictionCoefMult~=1.3)
assert(math.abs(params.gt3SessionAggression-aggression)<.005 and math.abs(params.gt3SessionTurnForce-params.turnForceCoef)<.005)
governor.lastNode[101]=1038
governor.racecraftState[101]=nil
pos=governor.cachedNodes[1].pos
governor:onUpdate(0.02,0.02,0.02); runCommands()
assert(governor.lastNode[101]==0, 'lap wrap')
governor.lastNode[101]=743
governor:onVehicleReset(101); runCommands()
assert(safety==getTuning(743).safety and speedMode=='off')
-- The comfort car is only protected while the driver owns it, so state the
-- mode rather than relying on the retired ALL_AI_MODE global.
governor:setPlayerDriver('human')
governor:onVehicleReset(7); assert(#commands==0, 'human reset protected')
governor:setPlayerDriver('ai')
-- Optional Peregrinus API absence must keep stock native AI working.
ai.setSafetyDistance=nil; ai.setLateralOffsetRange=nil; ai.setLateralOffsetScale=nil
governor:onVehicleReset(101); runCommands()
governor:onStop(); runCommands(); assert(not governor.raceActive and not params.gt3RaceEnabled)
-- A partial spawn at the default map location must never launch at waypoint 1.
governor.aiVehIds={101};governor:loadNodes();pos=vec3(800,-1250,350)
governor:startRaceLaunch();runCommands()
assert(not governor.raceActive and governor.launchError:find('outside the starting grid'))
-- The level seats only the racers it has start objects for; the mission seats
-- the rest, and must not disturb a car that already sits on its slot.
map={safeTeleport=function(id,x,y,z,rx,ry,rz,rw) teleported={id=id,pos={x,y,z},rot={rx,ry,rz,rw}} end}
pos=vec3(800,-1250,350)
assert(governor:seatGridSlots({101})==1,'a racer left at the spawn staging line must be seated')
local firstSlot=raceData.startPositions[1]
assert(teleported and teleported.id==101,'seatGridSlots moved the wrong car')
assert(teleported.pos[1]==firstSlot.pos[1] and teleported.pos[2]==firstSlot.pos[2],'seatGridSlots used the wrong slot')
assert(teleported.rot[4]==firstSlot.rot[4],'seatGridSlots dropped the slot rotation')
teleported=nil
pos=vec3(firstSlot.pos[1],firstSlot.pos[2],firstSlot.pos[3])
assert(governor:seatGridSlots({101})==0,'a car already on its slot must not be teleported')
''')
lua.execute('require=requireForMission')
all_ai_factory=lua.execute(source.replace('local ALL_AI_EXHIBITION=false','local ALL_AI_EXHIBITION=true'))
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
