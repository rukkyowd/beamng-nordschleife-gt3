"""Exercise garage reload, surveyed formation, green handoff and stock race gate."""
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
lua = LuaRuntime()
lua.execute("package.path = ... .. '/lua/common/?.lua;' .. package.path", ROOT.as_posix())
for name, filename in (('survey', 'surface_model.json'), ('race', 'race.race.json')):
    data = json.loads((MISSION / filename).read_bytes())
    lua.globals()[name] = lua.table_from(data, recursive=True)
lua.globals().sessionModule = lua.execute((ROOT / 'lua/ge/extensions/gt3SessionFlow.lua').read_text())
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
function vector:length() return math.sqrt(self:dot(self)) end
function vector:normalized() return self*(1/self:length()) end
function quatFromDir() return {x=0,y=0,z=0,w=1} end
function deepcopy(source)
  local copy={}
  for k,v in pairs(source) do copy[k]=v end
  return copy
end
function jsonReadFile(path)
  if path=='race' then return race end
  -- BeamNG raises on a file that does not exist yet. The garage records start
  -- out missing, so reading them must not break the broadcast.
  if path:find('^settings/') then error('could not open '..path) end
  return survey
end
function serialize() return '{}' end
function log(level,tag,message) assert(level~='E',message) end
local sent
guihooks={trigger=function(_,payload) sent=payload end}
local cars={}
local gears={}
for id=1,6 do
  cars[id]={getID=function() return id end,getRefNodeId=function() return 10 end,
    getInitialWidth=function() return survey.vehicle.widthM end, commands={}, speed=0}
  cars[id].queueLuaCommand=function(self,command)
    assert(loadstring(command))
    self.commands[#self.commands+1]=command
  end
  cars[id].getVelocity=function(self) return vec3(self.speed,0,0) end
  cars[id].applyClusterVelocityScaleAdd=function(self,node,scale,x,y,z)
    assert(gears[id] and scale==0 and node==10)
    self.speed=vec3(x,y,z):length()
  end
end
be={getObjectByID=function(_,id) return cars[id] end}
local placed={}
map={safeTeleport=function(id,x,y,z,rx,ry,rz,rw,statics,visibility,traffic,centered,repair)
  assert(repair)
  placed[id]=vec3(x,y,z)
end}
local vars={['$abs_slipratiotarget']=3}
race.rollingStartPosition=-1
local tuningCalls=0
core_vehicle_manager={getVehicleData=function() return {config={vars=vars}} end}
core_vehicle_partmgmt={setConfigVars=function(override,respawn)
  assert(respawn and override['$spoiler_angle_R']==11 and override['$tirepressure_F']==27)
  assert(override['$abs_slipratiotarget']==3,'Garage adjustments must preserve other tuning variables')
  tuningCalls=tuningCalls+1
  for key,value in pairs(override) do vars[key]=value end
end}

local raceCalls=0
local path={config={linearPathnodes={1,2,3,1}},pathnodes={objects={}}}
for index=1,3 do
  path.pathnodes.objects[index]={pos=vec3(race.pathnodes[index].pos),
    setNormal=function(self,normal) self.timingNormal=normal end}
end
local raceNode={pinIn={reset={value=false},rolling={value=false},autoStartAI={value=true},pathData={value=path}},
  pinOut={active={},flow={},complete={},raceData={}},pinInLocal={rolling={}}}
function raceNode:work()
  assert(self.pinIn.rolling.value and self.pinIn.autoStartAI.value==false)
  self.started=true
  raceCalls=raceCalls+1
end
local startNode={pinIn={reset={},flow={value=true}},pinOut={build={},flow={}},
  startFromUi=function(self) self.done=true end}
local countdownNode={pinIn={flow={value=true}},pinOut={flow={},finished={},ongoing={}}}
local graphs={
  {name='Start Screen',nodes={[7107795]=startNode}},
  {name='Countdown',nodes={[29]=countdownNode}},
  {name='Race',nodes={[237]=raceNode,[78]={workOnce=function() error('stock AI restart') end}}}
}
local script={
  mission={mgr={graphs=graphs},missionFolder='mission',missionTypeData={raceFile='race'}},
  playerVehicleId=1, aiVehIds={2,3,4,5,6}, cachedNodes={{pos=vec3(race.pathnodes[1].pos)}},
  updateVehicleIds=function() end
}
function script:loadSurfaceModelContext()
  return {mapVerified=true,level=survey.level,sourceHash=survey.sourceHashes['line_candidate.json']}
end
function script:launchRaceChecked(transData,mode,slots)
  assert(not self.raceActive)
  if mode=='warmup' then assert(not slots); self.warmup=true
  else assert(mode=='formation' and #slots==6); self.formation=true end
end
function script:startRollingTiming() self.raceActive=true end

local m={script=script}
gameplay_missions_missionManager={getForegroundMissionId=function() return 'test' end}
gameplay_missions_missions={getMissionById=function() return m end}
local radio={}
extensions={gt3CrewChief={onRollingCountdown=function(count) radio[#radio+1]=count end}}

local session=sessionModule.new(script)
script.sessionFlow=session
session.park=function(_,player) assert(player==cars[1]) end
session:patchGraph()
startNode:work()
assert(startNode.pinOut.flow.value and not startNode.pinOut.build.value)
countdownNode:work()
assert(countdownNode.pinOut.finished.value)
session:enter()
assert(session.ready and script.warmup and session.gridSlot==3 and not script.raceActive)
getmetatable(vec3(0,0,0)).cross=function(a,b)
  return vec3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
end
local cam={}
commands={setFreeCamera=function() cam.free=true; cam.active='free' end,setGameCamera=function() cam.game=true end}
core_camera={setByName=function(_,name) cam.active=name end,getActiveCamName=function() return cam.active end,setPosRot=function(_,x,y,z) cam.pos=vec3(x,y,z) end}
castRay=function() return nil end
cars[1].getPosition=function() return vec3(0,0,0) end
cars[1].getDirectionVector=function() return vec3(0,1,0) end
sessionModule.setCamera(session.token,true)
assert(cam.free and session.trackside and sent.trackside,'Trackside must switch to the free camera even with every car parked')
assert(cam.pos and cam.pos.z>4 and cam.pos.z<8,'Trackside must frame the parked player car')
session:update(.1)
sessionModule.setCamera(session.token,false)
assert(cam.game and not session.trackside and not sent.trackside)
sessionModule.setCamera(session.token,'drone')
assert(session.camera=='drone' and not session.trackside and sent.camera=='drone','Drone selects the FPV Cam chaseDrone mode without the trackside tracker')
sessionModule.setCamera(session.token,'pit')
assert(session.camera=='pit' and sent.camera=='pit')
raceNode:work()
assert(raceCalls==0 and not raceNode.pinOut.active.value)
assert(not session:changeSetup('bias',30))
assert(session:changeSetup('bias',65) and session:changeSetup('wing',11) and session:changeSetup('frontPressure',27))
assert(session:requestStart(4) and not session:requestStart(1))
assert(sent.startCover,'Cover must arrive before grid placement')
session:update(.15)
assert(tuningCalls==0 and not next(placed))
session:update(.15)
assert(tuningCalls==1 and session.waiting and not next(placed))
session:update(1)
assert(not next(placed))
sessionModule.onVehicleSpawned(1)
session:update(.1)
assert(not next(placed))
session:update(.25)
assert(session.phase=='STAGING_ROLLING' and #session.slots==6 and session.slots[4].id==1)
assert(session.slots[1].lane==-2.2 and session.slots[2].lane==2.2)
assert(session.slots[4].leader==session.slots[2].id)
for _,slot in ipairs(session.slots) do
  assert(placed[slot.id] and cars[slot.id].speed==0)
  slot.car.getPosition=function() return placed[slot.id] end
  slot.car.getDirectionVector=function() return slot.dir end
end
session:update(.4)
assert(script.formation and session.phase=='STAGING_ROLLING')
sessionModule.gearConfirmed(session.token,1,1)
assert(not session.gearReady[1])
local originalToken=session.token
session:update(5.1)
assert(session.rearmed and not session.error and session.prepared)
session:update(.4)
for id=1,5 do sessionModule.gearConfirmed(session.token,id,3) end
session:update(5.1)
assert(not session.error and session.halted and #session.blockers==1 and session.blockers[1].slot,
  'A failed rollout reports named blockers and stops the loop instead of failing the session')
sessionModule.retryRollout(originalToken)
assert(session.token==originalToken and session.gridSlot==4 and session.setup.bias==65 and not session.error)
session:update(.4)
for id=1,6 do gears[id]=true; sessionModule.gearConfirmed(session.token,id,3) end
session:update(.01)
assert(session.phase=='ROLLING_COUNTDOWN' and not script.raceActive and not sent.startCover,
  'The cover is gone once the cars are on their slots')
for id=1,6 do assert(math.abs(cars[id].speed*3.6-110)<.001) end
session:update(.8)
assert(#radio==0)
for id=1,6 do sessionModule.wheelsConfirmed(session.token,id) end
session:update(.8)
assert(not sent.startCover and session.rollingVisible,'Reveal only after the cars are moving in formation')
assert(#radio==0)
session:update(.8)
assert(#radio==0 and session.distanceToLine>350,'Starting lights must wait until the pack approaches the line')
local surveySurface=require('gt3/nativeSurface650')
local lead=session.slots[1]
placed[lead.id]=vec3(surveySurface.sampleAtStation(session.startStation-338).center)
session:update(.1)
assert(#radio==1 and radio[1]==5 and session.distanceToLine>=333 and session.distanceToLine<=343)
for i=1,5 do session:update(1) end
assert(sent.phase=='RACING' and sent.green and sent.lights==0)
assert(table.concat(radio,',')=='5,4,3,2,1,0')
local savedFuel
function jsonWriteFile(_,values) savedFuel=values end
sessionModule.receiveFuel(session.token,1,55)
sessionModule.receiveFuel(session.token,2,47)
assert(session:getFuelRate()==nil,'A single lap must not produce a range estimate')
sessionModule.receiveFuel(session.token,3,38)
assert(#savedFuel==2 and session:getFuelRate()==8.5)
sessionModule.receiveFuel(session.token,4,45)
assert(session:getFuelRate()==8.5,'A refuel is not a consumption sample')
assert(script.raceActive and cars[1].commands[#cars[1].commands]:find('setMode("disabled")',1,true))
raceNode:work()
assert(raceCalls==1 and raceNode.pinIn.autoStartAI.value and not raceNode.pinIn.rolling.value)
local timed=path.pathnodes.objects
assert(timed[1].timingNormal:dot(timed[2].pos-timed[3].pos)>0)
session:stop()
assert(not next(sent))
''')
print('PASS garage reload gate, six surveyed slots, gear-gated placement, countdown, player release, official race gate')
