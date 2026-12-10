"""Exercise the mission flowgraph -> garage state machine as a sequence matrix.

The restart bug that shipped (``cachedNodes`` nil inside ``enter``, garage never
became ready, trackside and Start Race dead) only appeared for a particular
order of flowgraph states. A single happy-path test cannot see it, so this
drives the real hooks from the mission script (``openGarage`` and
``onFlowgraphStateStarted``) against the real ``gt3SessionFlow`` module, with
only the heavy leaves stubbed (route loading, grid staging, vehicle setup,
surface model context).

Sequences covered:
  a) first load: Start Screen only -> garage opens, warm-up is not entered
     before Race; Race then enters it.
  b) restart: Fade Transition -> Start Screen -> Countdown -> Fail Conditions
     -> Race -> Reset on a finished session -> old session dropped, garage
     re-opened un-entered, route reloaded, Race enters, no latched error.
  c) a Countdown belonging to a live launch must not touch the garage.
  d) enter() with a cleared route: reloads when loadNodes repopulates it, and
     latches a readable error (no crash) when the route stays empty.
"""
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'

lua = LuaRuntime()
lua.execute("local a = ...; package.path = a..'/lua/common/?.lua;'..a..'/lua/ge/extensions/?.lua;'..package.path",
            ROOT.as_posix())
for name, filename in (('survey', 'surface_model.json'), ('race', 'race.race.json')):
    lua.globals()[name] = lua.table_from(json.loads((MISSION / filename).read_bytes()), recursive=True)

lua.globals().sessionModule = lua.execute((ROOT / 'lua/ge/extensions/gt3SessionFlow.lua').read_text())
# The mission script returns a factory: calling it builds the mission instance
# (setmetatable(o, C) then o:init(args)).
lua.globals().missionFactory = lua.execute((MISSION / 'script.lua').read_text())

lua.execute('''
local vector = {}
vector.__index = vector
function vec3(x,y,z)
  if type(x)=='table' then return vec3(x.x or x[1],x.y or x[2],x.z or x[3]) end
  return setmetatable({x=x,y=y,z=z},vector)
end
function vector.__add(a,b) return vec3(a.x+b.x,a.y+b.y,a.z+b.z) end
function vector.__sub(a,b) return vec3(a.x-b.x,a.y-b.y,a.z-b.z) end
function vector.__mul(a,k) return vec3(a.x*k,a.y*k,a.z*k) end
function vector:dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function vector:cross(b) return vec3(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function vector:length() return math.sqrt(self:dot(self)) end
function vector:normalized() return self*(1/self:length()) end
function quat(x,y,z,w)
  return setmetatable({x=x,y=y,z=z,w=w},{__mul=function() return quat(0,0,0,1) end})
end
function quatFromDir() return {x=0,y=0,z=0,w=1} end
function deepcopy(source)
  local copy={}
  for k,v in pairs(source) do copy[k]=v end
  return copy
end
local savedIntent
function jsonWriteFile(path,value) if path:find("gt3-session-intent",1,true) then savedIntent=deepcopy(value) end end
function jsonReadFile(path)
  if path:find("gt3-session-intent",1,true) then return savedIntent end
  if path=='race' then return race end
  if type(path)=='string' and path:find('surface_model.json',1,true) then return survey end
  return nil
end
local errors = {}
function log(level,tag,message)
  if level=='E' then errors[#errors+1]=tostring(message) end
end
local function resetErrors() errors = {} end
local function errorText() return table.concat(errors,' || ') end
function serialize() return "{}" end
local sent
guihooks={trigger=function(_,payload) sent=payload end}
local cars={}
for id=1,6 do
  cars[id]={commands={}}
  cars[id].getID=function() return id end
  cars[id].getRefNodeId=function() return 10 end
  cars[id].getInitialWidth=function() return survey.vehicle.widthM end
  cars[id].queueLuaCommand=function(self,command) self.commands[#self.commands+1]=command end
  cars[id].getVelocity=function() return vec3(0,0,0) end
  cars[id].getPosition=function() return vec3(0,0,0) end
  cars[id].getDirectionVector=function() return vec3(0,1,0) end
  cars[id].getDirectionVectorUp=function() return vec3(0,0,1) end
end
be={getObjectByID=function(_,id) return cars[id] end}
spawn={safeTeleport=function() end}
scenetree={findObject=function()
  return {getPosition=function() return vec3(0,0,0) end,
          getRotation=function() return quat(0,0,0,1) end}
end}
commands={setFreeCamera=function() end,setGameCamera=function() end}
core_camera={setByName=function() end,setPosRot=function() end,setPosition=function() end,
  setRotation=function() end,getActiveCamName=function() return 'free' end}
castRay=function() return nil end
core_vehicle_manager={getVehicleData=function() return {config={vars={}}} end}
core_vehicle_partmgmt={setConfigVars=function() end}

local raceNode={pinIn={reset={value=false},rolling={value=false},autoStartAI={value=true},pathData={value=nil}},
  pinOut={active={},flow={},complete={},raceData={},time={}},pinInLocal={rolling={}}}
function raceNode:work()
  local primary=self.race and self.race.states and self.race.states[1]
  if primary and primary.complete then
    assert(primary.historicTimes[#primary.historicTimes].endTime,'stock completion requires a timed lap')
  end
end
local startNode={pinIn={reset={},flow={value=true}},pinOut={build={},flow={}},
  startFromUi=function(self) self.done=true end}
local countdownNode={pinIn={flow={value=true}},pinOut={flow={},finished={},ongoing={}}}
local graphs={
  {name='Start Screen',nodes={[7107795]=startNode}},
  {name='Countdown',nodes={[29]=countdownNode}},
  {name='Race',nodes={[237]=raceNode,[78]={workOnce=function() end}}}
}
local mission={mgr={graphs=graphs},missionFolder='mission',missionTypeData={raceFile='race'}}

local currentMission = {script=nil}
gameplay_missions_missionManager={getForegroundMissionId=function() return 'test' end}
gameplay_missions_missions={getMissionById=function() return currentMission end}
extensions={gt3CrewChief={onRollingCountdown=function() end}}
extensions.load=function(name)
  if name=='gt3SessionFlow' then extensions.gt3SessionFlow=sessionModule end
end
extensions.reload=function() end

local function newScript(allAi)
  local script = missionFactory({mission=mission})
  -- The shipped mission runs all-AI mode; passing false exercises the same
  -- state machine with the human-grid build flag instead.
  if allAi == false then function script:isAllAi() return false end end
  script.vehicleRosterMap={}
  script.playerVehicleId=1
  script.aiVehIds={2,3,4,5,6}
  script.cachedNodes={{pos=vec3(race.pathnodes[1].pos)}}
  function script:updateVehicleIds() end
  function script:loadNodes()
    self.nodeLoads=(self.nodeLoads or 0)+1
    if self.loadNodesProvide~=false then
      self.cachedNodes={{pos=vec3(race.pathnodes[1].pos)}}
    end
  end
  function script:stageGrid() self.staged=(self.staged or 0)+1 end
  function script:startRaceLaunch() self.raceLaunch=(self.raceLaunch or 0)+1 end
  function script:launchRaceChecked(transData,mode,slots)
    assert(not self.raceActive)
    if mode=='warmup' then assert(not slots,'warm-up must not bring a formation grid'); self.warmup=true
    else self.formation=true end
  end
  function script:startRollingTiming() self.raceActive=true end
  function script:loadSurfaceModelContext()
    return {mapVerified=true, level=survey.level,
      sourceHash=survey.sourceHashes['line_candidate.json']}
  end
  return script
end

local function attach(script)
  currentMission.script = script
  resetErrors()
  return script
end

-- (a) first load: Start Screen opens the garage, Race enters it.
local s1 = attach(newScript(false))
s1:onFlowgraphStateStarted('Start Screen', nil, nil)
assert(s1.sessionFlow, 'Start Screen must open a garage session')
assert(s1.sessionFlow.phase=='GARAGE_WARMUP', 'garage phase expected, got '..tostring(s1.sessionFlow.phase))
assert(not s1.sessionFlow.ids and not s1.sessionFlow.ready,
  'the warm-up must not be entered before the Race state')
assert(#errors==0, errorText())
local token1 = s1.sessionFlow.token
s1:onFlowgraphStateStarted('Race', nil, nil)
assert(s1.sessionFlow.token==token1, 'Race must enter the garage it opened')
assert(s1.sessionFlow.ready and s1.warmup, 'Race must start the warm-up')

-- (a2) all-AI mode ships on: the field is configured from the surveyed grid at
-- staging, so the pit warm-up launch must not run for the parked player car.
local s6 = attach(newScript())
s6:onFlowgraphStateStarted('Start Screen', nil, nil)
s6:onFlowgraphStateStarted('Race', nil, nil)
assert(s6.sessionFlow.ready and s6.warmup, 'all-AI mode must warm up the opponents')
assert(s6.sessionFlow.error==nil, tostring(s6.sessionFlow.error))
assert(#errors==0, errorText())
assert(s1.sessionFlow.error==nil, tostring(s1.sessionFlow.error))
assert(#errors==0, errorText())

-- The stock timing node stops after the primary's completion pin. A DNF
-- must keep that pin low while any rival is active, even after one finishes.
local timed=s6.sessionFlow
timed.phase='RACING'
raceNode.started=true
raceNode.pinIn.playerId={value=1}
raceNode.pinIn.vehId_1={value=1}
local primary={active=false,isDNF=true,complete=false,historicTimes={},endTime=42}
raceNode.race={finishCount=1,time=130,states={[1]=primary,[2]={complete=true},[3]={active=true}}}
raceNode:work()
assert(not primary.complete,'a finished rival cannot end the field while another is racing')
raceNode.race.states[3]={active=false,isDNF=true,complete=true}
raceNode:work()
assert(primary.complete and raceNode.pinOut.complete.value and raceNode.pinOut.time.value==42,
  'the field may end once the remaining rival retires, without a timed lap for the DNF')
raceNode:work() -- Stock completion must stay guarded even on a repeated final tick.
timed.phase='GARAGE_WARMUP'
raceNode.race,raceNode.started=nil,false

-- (b) restart on a finished session: every observed state, in order.
local s2 = attach(newScript())
s2:onFlowgraphStateStarted('Start Screen', nil, nil)
s2:onFlowgraphStateStarted('Race', nil, nil)
assert(s2.sessionFlow.ready, 'first run must reach a ready garage')
local old = s2.sessionFlow
old.phase = 'FINISHED'
old.ids = nil
s2.cachedNodes = nil
s2:onFlowgraphStateStarted('Fade Transition', nil, nil)
assert(s2.sessionFlow~=old, 'restart must replace the finished session')
assert(s2.sessionFlow.phase=='GARAGE_WARMUP', 'restart must re-open a garage')
assert(not s2.sessionFlow.ids, 'restart must not enter the warm-up from Fade Transition')
assert(s2.cachedNodes and #s2.cachedNodes>0, 'restart must reload the route')
assert(s2.sessionFlow.error==nil, tostring(s2.sessionFlow.error))
s2:onFlowgraphStateStarted('Start Screen', nil, nil)
s2:onFlowgraphStateStarted('Countdown', nil, nil)
s2:onFlowgraphStateStarted('Fail Conditions', nil, nil)
local token2 = s2.sessionFlow.token
s2:onFlowgraphStateStarted('Race', nil, nil)
assert(s2.sessionFlow.token==token2, 'Race must enter the garage opened at restart')
assert(s2.sessionFlow.ready and s2.sessionFlow.error==nil, tostring(s2.sessionFlow.error))
s2:onFlowgraphStateStarted('Reset', nil, nil)
assert(s2.sessionFlow.error==nil, 'Reset must not latch an error: '..tostring(s2.sessionFlow.error))
assert(#errors==0, errorText())

-- Restart directly from the ready garage, including the paused HUD handoff.
local garageRestart = attach(newScript())
garageRestart:onFlowgraphStateStarted('Start Screen')
garageRestart:onFlowgraphStateStarted('Race')
local oldGarage = garageRestart.sessionFlow
assert(oldGarage.ready)
garageRestart:onFlowgraphStateStarted('Fade Transition')
local newGarage = garageRestart.sessionFlow
assert(newGarage.token~=oldGarage.token and not newGarage.ids, 'restart must discard the old garage')
garageRestart:onFlowgraphStateStarted('Start Screen')
garageRestart:onFlowgraphStateStarted('Countdown')
garageRestart:onFlowgraphStateStarted('Race')
assert(garageRestart.sessionFlow==newGarage and newGarage.ready, 'restart must enter the new garage')
sent = nil
newGarage:update(0,.25)
assert(sent and sent.token==newGarage.token and sent.ready, 'paused physics must still publish garage state')
assert(newGarage.elapsed==0, 'the UI heartbeat must not advance simulation time')
sent = nil
sessionModule.publishState()
assert(sent and sent.token==newGarage.token and sent.ready, 'a reloaded HUD must receive the active garage')
local paused = true
simTimeAuthority = {getPause=function() return paused end, pause=function(value) paused=value end}
assert(newGarage:requestStart(newGarage.gridSlot) and not paused,
  'begin rolling start must release paused physics')
simTimeAuthority = nil
assert(#errors==0, errorText())

-- (c) a countdown belonging to the live launch leaves the garage alone.
local s3 = attach(newScript())
s3:onFlowgraphStateStarted('Start Screen', nil, nil)
s3:onFlowgraphStateStarted('Race', nil, nil)
local sess3 = s3.sessionFlow
assert(sess3.ready, 'live session must be ready')
local snapshot = {token=sess3.token, phase=sess3.phase, ready=sess3.ready, gridSlot=sess3.gridSlot}
s3:onFlowgraphStateStarted('Countdown', nil, nil)
assert(s3.sessionFlow==sess3, 'a live countdown must not replace the session')
assert(sess3.token==snapshot.token and sess3.phase==snapshot.phase
  and sess3.ready==snapshot.ready and sess3.gridSlot==snapshot.gridSlot,
  'a live countdown must not touch the garage')
assert(#errors==0, errorText())

-- (d) enter() reloads a cleared route, and fails cleanly when it stays empty.
local s4 = attach(newScript())
s4:onFlowgraphStateStarted('Start Screen', nil, nil)
local sess4 = s4.sessionFlow
s4.cachedNodes = nil
sess4:enter()
assert(s4.nodeLoads and s4.nodeLoads>=1, 'enter must ask the mission to reload the route')
assert(sess4.ready and sess4.error==nil, 'enter must recover once the route is back: '..tostring(sess4.error))
assert(#errors==0, errorText())

local s5 = attach(newScript())
s5:onFlowgraphStateStarted('Start Screen', nil, nil)
local sess5 = s5.sessionFlow
s5.cachedNodes = nil
s5.loadNodesProvide = false
local ok = pcall(sess5.enter, sess5)
assert(ok, 'enter must not raise when the route is missing')
assert(not sess5.ready, 'a missing route must not leave the garage ready')
assert(type(sess5.error)=='string' and sess5.error:find('route is not loaded',1,true),
  'a missing route must latch a readable error, got '..tostring(sess5.error))

-- A finished race reopens the same graph with its stored garage intent.
local finished=attach(newScript(false))
finished:onFlowgraphStateStarted('Start Screen')
finished:onFlowgraphStateStarted('Race')
local old=finished.sessionFlow
assert(old.ready)
assert(old:changeSetup('fuel',49))
old:selectGrid(4)
old:finish()
local finishState={id=51,name='Finish Screen',active=true,transitionStack={aiVehIds={2,3,4,5,6}}}
local raceState={id=49,name='Race',graph=graphs[3]}
mission.mgr.states={states={finishState,raceState},
  stopState=function(_,id) assert(id==51);finishState.active=false end,
  startState=function(_,id,stack) assert(id==49);finished:onFlowgraphStateStarted('Race',raceState,stack) end}
map={safeTeleport=function() end}
assert(finished:returnToGarage())
assert(finished.sessionFlow.token~=old.token)
finished.sessionFlow:update(.6)
assert(finished.sessionFlow.ready and finished.sessionFlow.setup.fuel==49 and finished.sessionFlow.gridSlot==4)
print('PASS flowgraph matrix: first load, restart chain, live countdown, route reload and guarded failure')

-- A one-car setting survives a restart and enters the same rolling and timing
-- state machines even when the stock group spawner produced no opponents.
savedIntent = nil
mission.mgr.states = nil
mission.fgVariables = {racerCount=2,playerStartIndex=6}
mission.missionTypeData.playerStartIndex = 6
mission.lastUserSettings = {gt3SoloSession=true}
local variables = {playerId=1}
mission.mgr.variables = {
  changeInstant=function(_,name,value) variables[name]=value end,
  get=function(_,name) return variables[name] end
}
local spawnCalls = 0
local stockSpawn = function(node)
  node.pinOut.loaded.value = false
  if not node.pinIn.flow.value then return end
  if node.state == 0 then
    if variables.racerCount > 0 then spawnCalls=spawnCalls+1 end
    node.state = 3
  end
  node.pinOut.flow.value = true
end
local emptySpawn = {
  nodeType='gameplay/traffic/trafficSpawnGroup', state=0, vehicleIds={},
  pinIn={flow={value=true},reset={},quantity={value=0}},
  pinOut={flow={},loaded={},vehicleIds={}}, work=stockSpawn,
}
graphs[#graphs+1] = {name='Spawn Vehicles',nodes={[162]=emptySpawn}}
local starts, preps, ticks = 0, 0, 0
local stockTiming = function(node)
  if not node.pinIn.flow.value then return end
  if node.started then ticks=ticks+1; return end
  assert(node.pinIn.rolling.value and not node.pinIn.autoStartAI.value)
  starts=starts+1
  node.race = {states={[1]={}},prepareForGreen=function() preps=preps+1 end}
  node.started = true
end
raceNode.nodeType='activateRaceNode'
raceNode.work=function() error('A previous garage wrapped this node') end
mission.mgr.getAvailableNodeTemplates=function()
  return {}, {
    [emptySpawn.nodeType]={node={work=stockSpawn}},
    [raceNode.nodeType]={node={work=stockTiming}},
  }
end
local points = {}
for i=1,3 do points[i]={pos=vec3(i,i*i,0),setNormal=function() end} end
raceNode.pinIn.flow = {value=false}
raceNode.pinIn.playerId = {value=1}
raceNode.pinIn.vehId_1 = {}
raceNode.pinIn.pathData.value = {config={linearPathnodes={1,2,3,1}},
  pathnodes={objects=points},autoConfig=function() end,getAiPath=function() return {} end}

local solo=attach(newScript())
solo.updateVehicleIds=nil -- Resolve the actual mission roster from flowgraph data.
function solo:getRaceAiPath() end
function solo:stageGrid() self.raceActive=false end
solo:onStart()
assert(solo.soloSession and variables.racerCount==0 and variables.playerStartIndex==1)
assert(not mission.gt3ValidationGridSize and mission.missionTypeData.playerStartIndex==6)
emptySpawn:work()
assert(emptySpawn.pinOut.flow.value and emptySpawn.pinOut.loaded.value)
assert(#emptySpawn.pinOut.vehicleIds.value==0 and spawnCalls==0)
emptySpawn:work()
assert(not emptySpawn.pinOut.loaded.value, 'empty group acknowledgment must be a single pulse')
solo:onFlowgraphStateStarted('Race', nil, {aiVehIds={}})
local f=solo.sessionFlow
assert(f.ready and solo.warmup and #f.ids==1 and f.ids[1]==1 and f.gridSlot==1)
assert(f:setDriverMode('ai') and f:requestStart())
local player = cars[1]
local positioned,velocity
local surface=require('gt3/nativeSurface650')
map.safeTeleport=function(id,x,y,z)
  assert(id==1, 'only the supplied car can be placed on a solo grid')
  positioned=vec3(x,y,z)
end
player.getPosition=function() return positioned or vec3(0,0,0) end
-- Before the grid is armed the session has no slots yet, and the garage pit
-- box still frames the car, so the stub keeps its own heading.
player.getDirectionVector=function() return (f.slots and f.slots[1] and f.slots[1].dir) or vec3(0,1,0) end
player.getVelocity=function() return velocity or vec3(0,0,0) end
player.applyClusterVelocityScaleAdd=function(_,_,_,x,y,z) velocity=vec3(x,y,z) end
player.queueLuaCommand=function(self,command)
  self.commands[#self.commands+1]=command
  -- The launch pulls away on its own throttle; this harness has no engine.
  if command:find("setGearboxMode('arcade')",1,true) then velocity=vec3(0,1.6,0) end
end
f:update(.4)
assert(f.phase=='LAUNCH', 'the start must pull the car out first, not teleport: '..tostring(f.phase))
assert(not f.launchRoll, 'the roll must wait for the car to report its release')
sessionModule.launchReleased(f.token,f.launchAttempt)
assert(f.launchReleased)
f:update(3.8)
assert(player:getVelocity():length()>1, 'the launch must pull the car away')
assert(f.phase=='LAUNCH' and f.launchCut, 'the cut must cover the grid teleport')
f:update(.4)
assert(f.phase=='STAGING_ROLLING' and #f.slots==1 and f.slots[1].leader==nil)
f:update(.4)
assert(solo.formation and not solo.raceActive)
sessionModule.gearConfirmed(f.token,1,3)
f:update(.01)
assert(sessionModule.formationReleased(f.token,1))
f:update(.01)
assert(f.phase=='ROLLING_COUNTDOWN' and math.abs(player:getVelocity():length()*3.6-110)<.001)
raceNode:work()
assert(starts==0 and not raceNode.started, 'timing must wait for the stock flow pin')
raceNode.pinIn.flow.value = true
raceNode:work()
assert(starts==1 and preps==1 and ticks==0)
positioned=vec3(surface.sampleAtStation(f.startStation-320).center)
f:update(1.6)
assert(not f.stable and not f.green, 'solo still waits for wheel acknowledgment')
sessionModule.wheelsConfirmed(f.token,1)
f:update(1.6)
assert(f.stable and f.lights==1)
for i=1,5 do f:update(1) end
assert(f.green and f.phase=='RACING' and solo.raceActive and f.driverMode=='ai')
assert(player.commands[#player.commands]:find('setGearboxMode("arcade")',1,true))
raceNode:work()
assert(starts==1 and ticks==1, 'green must release the prepared stock race')
solo:onFlowgraphStateStarted('Fade Transition')
solo:onFlowgraphStateStarted('Race', nil, {aiVehIds={}})
assert(solo.sessionFlow~=f and solo.sessionFlow.ready and #solo.sessionFlow.ids==1)

mission.lastUserSettings = {}
solo:onStart()
assert(not solo.soloSession and variables.racerCount==12 and variables.playerStartIndex==6)
assert(emptySpawn.work==stockSpawn, 'removing the solo wrapper must restore field spawning')
solo:onFlowgraphStateStarted('Race', nil, {aiVehIds={}})
assert(not solo.sessionFlow.ready, 'a field garage must wait for opponents')
solo.sessionFlow:enter({aiVehIds={2,3}})
assert(solo.sessionFlow.ready and #solo.sessionFlow.ids==3, 'field roster restored')
assert(#errors==0, errorText())
print('PASS solo pre-spawn mode, one-car formation to stock green, restart and field restore')
''')
print('PASS garage lifecycle holds for every covered flowgraph sequence')
