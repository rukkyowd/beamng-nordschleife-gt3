"""Exercise garage reload, surveyed formation, green handoff and stock race gate."""
import json
import re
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
function serialize(value)
  -- Strings carry the compound into the vehicle chunk; tables keep the stub
  -- payload the queue tests were written against.
  if type(value)=='string' then return string.format('%q',value) end
  return '{}'
end
local records={}
function log(level,tag,message)
  assert(level~='E',message)
  records[#records+1]=tostring(message)
end
local function heldSeatLines()
  local n=0
  for _,message in ipairs(records) do
    if message:find('held camera',1,true) then n=n+1 end
  end
  return n
end
local sent
guihooks={trigger=function(_,payload) sent=payload end}
local cars={}
local gears={}
-- A frozen car keeps its pose whatever velocity is pushed into it, which is how
-- the launch looks before the queued release has run.
local launchFrozen=false
for id=1,6 do
  cars[id]={getID=function() return id end,getRefNodeId=function() return 10 end,
    getInitialWidth=function() return survey.vehicle.widthM end, commands={}, speed=0}
  cars[id].queueLuaCommand=function(self,command)
    assert(loadstring(command))
    self.commands[#self.commands+1]=command
    -- The launch pulls away on its own throttle; the stuck nudge is separate.
    if not launchFrozen and command:find("setGearboxMode('arcade')",1,true) then
      self.speed=math.max(self.speed,1.5)
    end
  end
  cars[id].getVelocity=function(self) return vec3(self.speed,0,0) end
  cars[id].applyClusterVelocityScaleAdd=function(self,node,scale,x,y,z)
    local speed=vec3(x,y,z):length()
    -- The stuck-car nudge is a slow pit-box roll (it may push harder when the
    -- car will not move); the formation push needs a gear.
    assert(scale==0 and node==10 and (gears[id] or speed<7), 'a formation push must be in gear')
    if not launchFrozen then self.speed=speed end
  end
end
be={getObjectByID=function(_,id) return cars[id] end}
local placed={}
map={safeTeleport=function(id,x,y,z,rx,ry,rz,rw,statics,visibility,traffic,centered,repair)
  assert(repair)
  placed[id]=vec3(x,y,z)
  -- The teleport removes the launch's pit-box roll, as the real reset does.
  cars[id].speed=0
end}
local vars={['$abs_slipratiotarget']=3}
race.rollingStartPosition=-1
local tuningCalls=0
core_vehicle_manager={getVehicleData=function() return {config={vars=vars}} end}
core_vehicle_partmgmt={setConfigVars=function(override,respawn)
  assert(respawn)
  assert(override['$spoiler_angle_R']==7 or override['$spoiler_angle_R']==11,
    'a reload must carry the wing it was asked for')
  if override['$spoiler_angle_R']==11 then assert(override['$tirepressure_F']==27) end
  assert(override['$abs_slipratiotarget']==3,'Garage adjustments must preserve other tuning variables')
  tuningCalls=tuningCalls+1
  for key,value in pairs(override) do vars[key]=value end
end}

local raceCalls, updateCalls, routeBuilds, preparedGreen=0,0,0,0
local path={config={linearPathnodes={1,2,3,1}},pathnodes={objects={}}}
for index=1,3 do
  path.pathnodes.objects[index]={pos=vec3(race.pathnodes[index].pos),
    setNormal=function(self,normal) self.timingNormal=normal end}
end
function path:autoConfig() end
function path:getAiPath()
  routeBuilds=routeBuilds+1
  return {'start','finish'},{{wp='start'},{wp='finish'}}
end
local raceNode={pinIn={flow={value=true},playerId={},vehId_1={},reset={value=false},rolling={value=false},autoStartAI={value=true},
    pathData={value=path},vehId_1={value=1}},
  pinOut={active={},flow={},complete={},raceData={}},pinInLocal={rolling={}}}
raceNode.race={states={},prepareForGreen=function() preparedGreen=preparedGreen+1 end}
function raceNode:work()
  -- The node starts once and then only updates, exactly like the stock race
  -- node: the start pins are forced for the start call only.
  if self.started then updateCalls=updateCalls+1; return end
  assert(self.pinIn.rolling.value and self.pinIn.autoStartAI.value==false)
  local prepared=self.pinIn.pathData.value.gt3PreparedTimingRoute
  assert(prepared and prepared[1][1]=='start' and prepared[2][2].wp=='finish')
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

-- The bay door: found by its shape (a prefab does not save object names),
-- rolls every slat up to the top slat's rest height in 0.75 s and returns to
-- the captured rest pose on lower().
local doorRest=vec3(11,22,33)
local function slat(z)
  local obj={pos=vec3(11,22,z)}
  function obj:getField(field)
    if field=='shapeName' then return '/art/shapes/gt3/bay_slat.dae' end
  end
  function obj:getPosition() return self.pos end
  function obj:setPosition(p) self.pos=vec3(p); return true end
  return obj
end
local fakeDoor=slat(33)
local fakeDoorB=slat(33.3)
function fakeDoor:getID() return 99 end
function fakeDoorB:getID() return 100 end
scenetree={findClassObjects=function() return {'gt3_bay_slat_a','gt3_bay_slat_b'} end,
  findObject=function(name) if name=='gt3_bay_slat_a' then return fakeDoor elseif name=='gt3_bay_slat_b' then return fakeDoorB end end,
  findObjectById=function(id) if id==99 then return fakeDoor elseif id==100 then return fakeDoorB end end}
local doorModule=require('gt3/bayDoor')
assert(doorModule.bind(), 'the shutter must bind to its slat group')
assert(doorModule.status().count==2, 'every slat must bind')
assert(doorModule.status().state=='closed' and not doorModule.status().open)
doorModule.lift()
doorModule.update(0.75)
assert(doorModule.status().open and math.abs(fakeDoor.pos.z-33.3)<0.01,
  'every slat must roll up to the top slat rest height in 0.75 s')
assert(math.abs(fakeDoorB.pos.z-33.3)<0.01, 'the top slat must stay at its rest height')
assert(math.abs(doorModule.status().top-33.3)<0.01 and math.abs(doorModule.status().span-.3)<0.01,
  'the capture must record the shutter top and span at spawn')
doorModule.lower()
assert(fakeDoor.pos.z==doorRest.z and fakeDoorB.pos.z==33.3, 'lower must snap every slat back to its rest pose')
-- A mission with no prefab must leave the door module unbound, not throw.
local findDoors=scenetree.findClassObjects
scenetree.findClassObjects=function() return {} end
doorModule.reset()
assert(not doorModule.bind(), 'a missing door must not bind')
scenetree.findClassObjects=findDoors
doorModule.reset()
assert(doorModule.bind(), 'the door must rebind when the prefab is back')
-- A live bay is reused; a respawn needs a fresh group name because the loader
-- refuses a name a deleted prefab still holds.
local spawnedNames={}
local materialFile
loadJsonMaterialsFile=function(path) materialFile=path end
spawnPrefab=function(name) spawnedNames[#spawnedNames+1]=name; return {delete=function() end} end
assert(doorModule.ensure('/deco_bay_v2.prefab') and #spawnedNames==1)
assert(materialFile=='/art/shapes/gt3/scintillagt3races_bay.materials.json',
  'the bay must load its props materials before the prefab spawn')
assert(doorModule.ensure('/deco_bay_v2.prefab') and #spawnedNames==1, 'a live bay must be reused')
doorModule.despawn()
assert(doorModule.ensure('/deco_bay_v2.prefab') and #spawnedNames==2)
assert(spawnedNames[1]~=spawnedNames[2], 'a respawn must get a fresh group name')
assert(doorModule.ensure('/deco_bay_v2.prefab') and #spawnedNames==2,
  'a live bay with the same path must be reused')
assert(doorModule.ensure('/deco_bay_other.prefab') and #spawnedNames==3,
  'a different prefab path must respawn the bay')

local session=sessionModule.new(script)
script.sessionFlow=session
session.park=function(_,player) assert(player==cars[1]) end
session:patchGraph()
startNode:work()
assert(startNode.pinOut.flow.value and not startNode.pinOut.build.value)
countdownNode:work()
assert(countdownNode.pinOut.finished.value)
-- The garage opens ready and the pit box frames the car, so the cars need a
-- pose and a heading before enter() seats that shot.
for id=1,6 do
  cars[id].getPosition=function() return vec3(id*10,0,0) end
  cars[id].getDirectionVector=function() return vec3(0,1,0) end
end
-- A non-mission car in the slot is replaced once, then the garage re-enters
-- with the mission car instead of tuning and launching the wrong vehicle.
cars[1].partConfig={configName='EX_GT3_NURBURGRING-GP3'}
cars[1].partConfigPath='vehicles/scintilla/EX_GT3_NURBURGRING-GP3.pc'
cars[1].getField=function(self,name,default)
  if name=='partConfig' then return self.partConfigPath end
  return default
end
local replaced=0
core_vehicles={replaceVehicle=function(model,opt,veh)
  replaced=replaced+1
  assert(model=='scintilla')
  assert(opt.config:find('sro_gt3_winnabet',1,true), 'the replace must use the mission car')
  cars[1].partConfig={configName='sro_gt3_winnabet'}
  cars[1].partConfigPath='vehicles/scintilla/sro_gt3_winnabet.pc'
  return {}
end}
session:enter()
assert(replaced==1, 'the garage must replace a non-mission player car')
session:enter()
assert(session.ready and script.warmup and session.gridSlot==3 and not script.raceActive)
assert(replaced==1, 'the mission car must not be replaced again')
-- The replace's return value is not the proof: the real call may return
-- nothing. The car is read back, and the old car's base setup is dropped.
cars[1].partConfig={configName='EX_GT3_NURBURGRING-GP3'}
cars[1].partConfigPath='vehicles/scintilla/EX_GT3_NURBURGRING-GP3.pc'
session.carSwap=nil
session.baseVars, session.baseSetup, session.appliedVars = 'stale', 'stale', {}
replaced=0
core_vehicles={replaceVehicle=function(model,opt,veh)
  replaced=replaced+1
  cars[1].partConfig={configName='sro_gt3_winnabet'}
  cars[1].partConfigPath='vehicles/scintilla/sro_gt3_winnabet.pc'
  return nil
end}
assert(session:missionCar(cars[1])==nil and replaced==1, 'the mission car must be requested')
assert(session:missionCar(cars[1])==cars[1], 'the swapped car must be read back and used')
assert(replaced==1 and session.baseVars==nil and session.baseSetup==nil and session.appliedVars==nil,
  'the read-back must drop the old car base setup')
getmetatable(vec3(0,0,0)).cross=function(a,b)
  return vec3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
end
local cam={}
commands={setFreeCamera=function() cam.free=true; cam.active='free' end,setGameCamera=function() cam.game=true end}
core_camera={setByName=function(_,name) cam.active=name end,getActiveCamName=function() return cam.active end,setPosRot=function(_,x,y,z) cam.pos=vec3(x,y,z) end}
castRay=function() return nil end
-- The cockpit is the garage's default view: the stock driver camera, read
-- back after it is set. The two screens are drawn over it.
sessionModule.setCamera(session.token,'pit')
assert(sessionModule.setCamera(session.token,'cockpit'))
assert(session.camera=='cockpit' and cam.active=='driver',
  'the cockpit garage camera must be the stock driver camera')
-- A cockpit door click flies from the live driver eye: the reader reports the
-- driver camera pose, so the pull-out starts exactly where the player looks.
assert(sessionModule.setCamera(session.token,'cockpit'))
core_camera.getPosition=function() return vec3(-4,1.3,1.1) end
core_camera.getForward=function() return vec3(0,1,0) end
assert(sessionModule.setCamera(session.token,'pit'))
assert(cam.pos and (cam.pos-vec3(-4,1.3,1.1)):length()<.001,
  'the cockpit door click must start the fly at the live driver eye')
assert(session.cameraAim and (session.cameraAim-vec3(-4,21.3,1.1)):length()<.001,
  'the fly must start aimed where the driver looked')
session:update(2)
assert(cam.pos and math.abs(cam.pos.x-10.8)<.01 and math.abs(cam.pos.z-3.0)<.25,
  'the cockpit fly must land on the wide pit box')
-- A build without the pose reader falls back to the authored seat point.
assert(sessionModule.setCamera(session.token,'cockpit'))
core_camera.getPosition=nil
core_camera.getForward=nil
assert(sessionModule.setCamera(session.token,'pit'))
local seatCar=be:getObjectByID(session.script.playerVehicleId)
local seatHeading=seatCar:getDirectionVector()
local seat=seatCar:getPosition()-seatHeading:cross(vec3(0,0,1))*.35+seatHeading*.1+vec3(0,0,1.12)
assert(cam.pos and (cam.pos-seat):length()<.01,
  'the cockpit door click must fall back to the driver seat')
assert(session.cameraAim and (session.cameraAim-(seat+seatHeading*20)):length()<.01,
  'the fallback fly must start aimed forward from the seat')
session:update(2)
sessionModule.setCamera(session.token,true)
assert(cam.free and session.trackside and sent.trackside,'Trackside must switch to the free camera even with every car parked')
local parkedShot=cam.pos and (cam.pos-vec3(10,0,0)):length()
assert(parkedShot and parkedShot>6 and parkedShot<9 and math.abs(cam.pos.z-2.2)<.01,
  'the parked trackside fallback must be a low three-quarter on the car')
assert(session.cameraAim and math.abs(session.cameraAim.x-10)<.01,'the parked fallback must aim at the car')
session:update(.1)
sessionModule.setCamera(session.token,false)
assert(not session.trackside and not sent.trackside,
  'the pit box must release the trackside tracker')
-- The garage pit box is the wide rear three-quarter on the free camera: the
-- stock orbit centres the car under the card, and a close shot cropped the car.
-- It stands further back and higher than the fallback so both stacks clear it.
assert(cam.free and cam.pos and math.abs(cam.pos.z-3.0)<.25 and math.abs(cam.pos.x-10.8)<.01
  and math.abs(cam.pos.y+6.2)<.01,
  'the garage pit box must be the wide both-stacks shot on the car')
-- A pit click must seat the shot even when the mode already reads 'pit' (the
-- garage can open on orbit before the car is ready).
session.camera, session.garagePit = 'pit', nil
cam.active, cam.free = 'orbit', false
assert(sessionModule.setCamera(session.token,'pit'))
assert(cam.free and session.garagePit and math.abs(cam.pos.z-3.0)<.01,
  'a pit box click must seat the garage shot, not no-op on the mode name')
sessionModule.setCamera(session.token,'drone')
assert(session.camera=='drone' and not session.trackside and sent.camera=='drone','Drone selects the FPV Cam chaseDrone mode without the trackside tracker')
sessionModule.setCamera(session.token,'pit')
assert(session.camera=='pit' and sent.camera=='pit')

-- A camera click during an apply is queued; the last click wins.
session.waiting=true
assert(sessionModule.setCamera(session.token,'gantry'))
assert(sessionModule.setCamera(session.token,'frame'))
assert(session.pendingCamera=='frame','the last camera click must win')
assert(session.camera=='pit','the camera must not move while the garage is applying')
session.waiting=false
session:update(.1)
assert(session.camera=='frame' and sent.camera=='frame','the queued camera was never seated')
assert(cam.pos and math.abs(cam.pos.z-1.35)<.25,'the frame camera is not at the showcase height')
assert(math.abs(cam.pos.x-12.4)<.01 and math.abs(cam.pos.y-2.2)<.01,
  "the frame camera is not off the car's front quarter")

-- The framing angles: rear quarter, rear wing, front wheel, and the payload.
assert(sessionModule.setCameraAngle(session.token,3) and session.cameraAngle==3 and sent.cameraAngle==3,
  'the rear wing angle must reach the payload')
assert(math.abs(cam.pos.x-10.5)<.01 and math.abs(cam.pos.y+6.2)<.01 and math.abs(cam.pos.z-1.55)<.01,
  'the rear wing angle must stand behind and above the car, inside the bay')
assert(sessionModule.setCameraAngle(session.token,2))
assert(math.abs(cam.pos.x-13.4)<.01 and math.abs(cam.pos.y+4.5)<.01 and math.abs(cam.pos.z-1.5)<.01,
  'the rear three-quarter angle must stand behind the quarter, inside the bay')
assert(sessionModule.setCameraAngle(session.token,4) and math.abs(cam.pos.z-.7)<.01,
  'the front wheel angle must be a low shot')
assert(not sessionModule.setCameraAngle(session.token,9),'an unknown framing angle must be refused')
sessionModule.setCameraAngle(session.token,1)

-- Tyres: the garage names the compound and the preheat, KTS owns both, and a
-- tyres choice is persisted so the launch cannot override it.
local intentWritten
jsonWriteFile=function(_,values) intentWritten=values end
assert(session.compound=='medium' and session.preheatMode=='soaked' and session.preheatTemp==nil,
  'the shipped default is the soaked launch the pace was calibrated on')
assert(sessionModule.setTyres(session.token,'soft','quick',105),'a tyre choice must be accepted in the garage')
assert(session.compound=='soft' and session.preheatMode=='quick' and session.preheatTemp==105)
assert(sent.tyres and sent.tyres.compound=='soft' and sent.tyres.preheatMode=='quick'
  and sent.tyres.preheatTemp==105,'the tyre choice must reach the payload')
assert(intentWritten and intentWritten.compound=='soft' and intentWritten.preheatMode=='quick'
  and intentWritten.preheatTemp==105 and intentWritten.compoundChosen==true,
  'the tyre choice must be persisted')
local compoundCommand=cars[1].commands[#cars[1].commands]
assert(compoundCommand and compoundCommand:find('setSlickCompoundPreset("soft")',1,true),
  'the compound must go through KTS instead of the config')
assert(not sessionModule.setTyres(session.token,'wet','quick',105),'an unknown compound must be refused')
assert(not sessionModule.setTyres(session.token,'soft','quick',500),'a preheat target outside the limit must be refused')
session.waiting=true
assert(not sessionModule.setTyres(session.token,'hard','soaked',120),'the compound must not change mid-apply')
session.waiting=false
-- A click sends only its own field: a preheat click must not write the
-- compound the card has not read back from KTS yet, and must not claim it.
session.compound, session.compoundChosen = 'medium', false
session.preheatMode, session.preheatTemp = 'soaked', nil
assert(sessionModule.setPreheatMode(session.token,'quick'),'a preheat click must be accepted')
assert(session.compound=='medium','a preheat click must not write the compound')
assert(not session.compoundChosen,'a preheat click must not claim the compound')
-- The readback fills the compound and only the compound: the preheat is the
-- garage's plan, so the calibrated soak is not replaced by the panel value.
sessionModule.receiveTyres(session.token,{available=true,compound='hard',profile='race',
  preheatMode='quick',preheatTemp=95})
assert(session.compound=='hard','the readback must fill a compound the card has not saved')
assert(session.preheatMode=='quick' and session.preheatTemp==nil,
  'the preheat must stay the garage plan, not the panel value')
-- A click that changes nothing claims nothing; a real compound change is saved.
session.compoundChosen=false
assert(sessionModule.setCompound(session.token,'hard'))
assert(not session.compoundChosen,'clicking the compound already on the card must not claim a choice')
assert(sessionModule.setCompound(session.token,'soft') and session.compoundChosen,
  'a real compound change is the garage choice')
sessionModule.receiveTyres(session.token,{available=true,compound='supersoft',preheatMode='cold'})
assert(session.compound=='soft','a saved garage compound must not be overridden by a readback')
assert(sessionModule.setPreheatTemp(session.token,'auto') and session.preheatTemp==nil,
  'the per-wheel default target must be restorable')
assert(sessionModule.setTyres(session.token,'soft','quick',105),'the tyre choice must be restorable')

-- A garage setup reload says "Applying setup..." and holds a camera click until
-- the new car spawns, then seats it instead of dropping it.
local heldBase=heldSeatLines()
session.camera, session.trackside = 'pit', false
session.changes = {frontPressure=27, wing=11}
assert(session:applySetupReload(),'the garage reload must start')
assert(session.waiting and session.garageReload,'a setup reload must publish applying')
assert(sent.waiting==true,'the payload must carry waiting')
assert(not sent.startCover,'a setup reload must not raise the start cover')
assert(sessionModule.setCamera(session.token,'drone'),'a camera click during the apply must be accepted')
assert(session.pendingCamera=='drone' and session.camera=='pit','the click must wait, not switch')
session:update(.1)
assert(session.waiting and session.camera=='pit','the garage must hold while the car reloads')
sessionModule.onVehicleSpawned(session.script.playerVehicleId)
session:update(.1)
assert(not session.waiting and not session.garageReload,'the reload must finish')
assert(session.camera=='drone' and session.pendingCamera==nil,'the held click must be seated')
assert(heldSeatLines()==heldBase+1,'one apply logs one held seat, got '..heldSeatLines())
-- The same apply can seat again (a click may arrive between the respawn and the
-- first seat); the line stays per apply instead of per seat.
session.pendingCamera='gantry'
session:update(.1)
assert(session.camera=='gantry','a second queued click still seats')
assert(heldSeatLines()==heldBase+1,'the held-seat line is per apply, got '..heldSeatLines())
-- A new apply starts its own line.
session.changes.wing=7
assert(session:applySetupReload(),'a second reload must start')
assert(sessionModule.setCamera(session.token,'drone'),'a click during the second apply')
sessionModule.onVehicleSpawned(session.script.playerVehicleId)
session:update(.1)
assert(session.camera=='drone','the second apply seats its click')
assert(heldSeatLines()==heldBase+2,'each apply logs its own held seat, got '..heldSeatLines())
-- A reload that never respawns must not leave the garage stuck on applying.
session.changes.wing = 11
assert(session:applySetupReload())
assert(sessionModule.setCamera(session.token,'chase'))
session:update(7)
assert(not session.waiting and session.error,'a reload that never respawns must time out')
assert(session.camera=='chase','the click is still seated: the car is there')
session.error=nil
session.appliedVars, session.changes, tuningCalls = nil, {}, 0
sessionModule.setCamera(session.token,'pit')

-- Pit and Detail are live before the car is ready; the rest wait for it.
session.ready=false
assert(sessionModule.setCamera(session.token,'pit') and session.camera=='pit')
assert(sessionModule.setCamera(session.token,'frame') and session.camera=='frame')
assert(not sessionModule.setCamera(session.token,'trackside') and session.camera=='frame',
  'a mode that needs the car must be refused before the garage is ready')
session.ready=true
sessionModule.setCamera(session.token,'pit')

-- Follow targets: a row opens trackside, Me holds the player, Next skips the
-- player, nil clears, and the pit box releases the target.
sessionModule.setCamera(session.token,'pit')
assert(sessionModule.followCar(session.token,2))
assert(session.followCar==2 and session.camera=='trackside','a row click from the pit box must open trackside')
assert(sessionModule.followCar(session.token,1) and session.followCar==1,'Me must target the player')
assert(sessionModule.followNext(session.token) and session.followCar==2,'Next must skip the player')
assert(sessionModule.followCar(session.token,nil) and session.followCar==nil,'nil must clear the target')
local surfaceModule=require('gt3/nativeSurface650')
local originalProject=surfaceModule.project
surfaceModule.project=function(point) return {s=point.x,distanceM=0} end
local realStart=session.startStation
session.startStation=0
assert(sessionModule.followLeader(session.token) and session.followCar==6,'Leader must be the car furthest along the lap')
session.startStation=realStart
surfaceModule.project=originalProject
assert(sessionModule.followCar(session.token,3))
sessionModule.setCamera(session.token,'pit')
assert(session.followCar==nil,'the pit box must release the followed car')

-- Trackside is a surveyed station camera: off the road, above the shoulder,
-- fixed while the car approaches, and cut to the next station once it is past.
surfaceModule.project=function(point) return {s=point.x,distanceM=0} end
cars[1].getPosition=function() return vec3(1000,0,0) end
cars[1].speed=0
sessionModule.setCamera(session.token,'trackside')
local lapLength=surfaceModule.profile.lengthM
assert(session.cameraStation and math.abs(session.cameraStation-1020)<.001,
  'a parked car must be framed from a near station')
cars[1].speed=30
sessionModule.setCamera(session.token,'pit')
sessionModule.setCamera(session.token,'trackside')
local station=session.cameraStation
assert(station and math.abs(station-1060)<.001,'a moving car must be framed from 60 m ahead')
local frame=surfaceModule.sampleAtStation(station)
assert(frame,'the station must resolve a surveyed frame')
local offset=cam.pos-vec3(frame.center)
local sideVector=vec3(frame.left):normalized()
local upVector=vec3(frame.up):normalized()
local lateral=offset:dot(sideVector)
assert(math.abs(lateral)>8.5 and math.abs(lateral)<9.5,'the station camera must stand off the road edge: '..tostring(lateral))
-- The surveyed frame is banked, so remove the lateral term before measuring the
-- height along the road normal.
local height=(offset-sideVector*lateral):dot(upVector)
assert(math.abs(height-3.2)<.01,'the station camera must stand above the shoulder: '..tostring(height))
local focus=session.cameraFocus
assert(focus and math.abs(focus.x-1000)<.01 and math.abs(focus.z-1.7)<.01,'the station camera must look at the car')
local firstPosition=cam.pos
cars[1].getPosition=function() return vec3(station+40,0,0) end
session:update(.1)
assert(session.cameraStation==station,'the station must hold while the car is near it')
assert(math.abs(cam.pos.x-firstPosition.x)<1e-6 and math.abs(cam.pos.y-firstPosition.y)<1e-6
  and math.abs(cam.pos.z-firstPosition.z)<1e-6,'the camera must not move within a station beyond the pan')
cars[1].getPosition=function() return vec3(station+130,0,0) end
session:update(.1)
assert(session.cameraStation~=station,'the camera must cut once the car is well past the station')
assert(math.abs(session.cameraStation-((station+190)%lapLength))<.001,'the cut must take the next station ahead')

-- A blocked sightline steps the station back toward the car. Without that the
-- occlusion pull-in drags the camera onto the road, which is what it looked
-- like in game over most of the lap.
castRay=function(from,to)
  local reach=math.sqrt((to.x-from.x)^2+(to.y-from.y)^2)
  if reach>34 then return {pt=from+(to-from)*.5} end
  return nil
end
local carS=2000
surfaceModule.project=function() return {s=carS,distanceM=0} end
local function placeCar(s)
  carS=s
  cars[1].getPosition=function() return vec3(surfaceModule.sampleAtStation(carS).center) end
end
placeCar(2000)
cars[1].speed=30
sessionModule.setCamera(session.token,'pit')
sessionModule.setCamera(session.token,'trackside')
assert(session.cameraStation and math.abs(session.cameraStation-2030)<.001,
  'a blocked station must step back toward the car: '..tostring(session.cameraStation))
local stepped=surfaceModule.sampleAtStation(session.cameraStation)
local steppedSide=vec3(stepped.left):normalized()
local steppedUp=vec3(stepped.up):normalized()
local steppedSign=(cam.pos-vec3(stepped.center)):dot(steppedSide)>0 and 1 or -1
local steppedPose=vec3(stepped.center)+steppedSide*steppedSign*9+steppedUp*3.2
assert((cam.pos-steppedPose):length()<.01,'the stepped-back station must keep the shoulder pose')

-- A car off the surveyed line (the pit box) gets no station: the shot falls
-- back to a view of the car instead of framing a stretch of track elsewhere.
surfaceModule.project=function() return {s=1000,distanceM=40} end
cars[1].speed=0
cars[1].getPosition=function() return vec3(0,0,0) end
sessionModule.setCamera(session.token,'pit')
sessionModule.setCamera(session.token,'trackside')
assert(session.cameraStation==nil,'a car off the surveyed line must not get a station')
assert(cam.pos and math.abs(cam.pos.z-2.2)<.01 and cam.pos.y<-6 and cam.pos.x>3,
  'the pit box shot must be a low three-quarter on the car')
assert(session.cameraAim and math.abs(session.cameraAim.z-1)<.01,'the pit box shot must aim at the car')

-- A parked field jitters at a few mm/s; the garage shot must stay on the
-- player's car rather than latching onto an AI car at the grid.
surfaceModule.project=originalProject
cars[2].speed=.4
sessionModule.setCamera(session.token,'pit')
sessionModule.setCamera(session.token,'trackside')
session:update(.1)
assert(session.cameraCar==1,'the garage shot must frame the player, not a jittering AI car')
assert(session.cameraFocus and math.abs(session.cameraFocus.x)<1,'the shot must aim at the player car')
cars[2].speed=0

-- T3 motion: a switch flies from the live camera, the aim eases, the chase
-- pulls back with speed, and the ease does not depend on the frame rate.
castRay=function() return nil end
core_camera.getPosition=function() return vec3(500,0,60) end
placeCar(3000)
cars[1].speed=0
sessionModule.setCamera(session.token,'pit')
sessionModule.setCamera(session.token,'trackside')
assert((cam.pos-vec3(500,0,60)):length()<.001,'a mode switch must start from the live camera pose')
for i=1,40 do session:update(.1) end
local stationPosition=cam.pos
local easedFrame=surfaceModule.sampleAtStation(session.cameraStation)
local easedUp=vec3(easedFrame.up):normalized()
local easedSide=vec3(easedFrame.left):normalized()
local easedSign=(cam.pos-vec3(easedFrame.center)):dot(easedSide)>0 and 1 or -1
local easedPose=vec3(easedFrame.center)+easedSide*easedSign*9+easedUp*3.2
assert((cam.pos-easedPose):length()<.01,'the eased switch must settle on the shoulder station')
local parkedCar=vec3(surfaceModule.sampleAtStation(3000).center)
assert((session.cameraAim-(parkedCar+vec3(0,0,1.7))):length()<.01,'the aim must settle on the car')
session.cameraPosition, session.cameraAim = vec3(500,0,60), nil
session:update(.05)
local total=(vec3(500,0,60)-stationPosition):length()
assert((cam.pos-vec3(500,0,60)):length()<total*.5,
  'the mode switch must ease over about half a second, not snap')
-- The aim follows the car smoothly between the 4 Hz payload frames.
placeCar(3030)
session:update(.1)
local movedCar=vec3(surfaceModule.sampleAtStation(3030).center)
assert((session.cameraAim-parkedCar):length()>1 and (session.cameraAim-movedCar):length()>1,
  'the aim must ease toward the car, not snap')
for i=1,30 do session:update(.1) end
assert((session.cameraAim-(movedCar+vec3(0,0,1.7))):length()<.01,'the aim must settle on the car')
-- Chase: 8 m at rest, further back with speed.
sessionModule.setCamera(session.token,'chase')
for i=1,20 do session:update(.1) end
assert(math.abs((movedCar.y-cam.pos.y)-8)<.05,'a parked chase sits 8 m behind: '..tostring(movedCar.y-cam.pos.y))
cars[1].speed=30
for i=1,20 do session:update(.1) end
assert(math.abs((movedCar.y-cam.pos.y)-11.6)<.1,
  'the chase must pull back with speed: '..tostring(movedCar.y-cam.pos.y))
-- One 0.2 s step lands where two 0.1 s steps land.
cars[1].speed=0
for i=1,10 do session:update(.1) end
session.cameraPosition, session.cameraAim = vec3(0,0,0), nil
session:update(.2)
local coarse=cam.pos
session.cameraPosition, session.cameraAim = vec3(0,0,0), nil
session:update(.1)
session:update(.1)
assert((cam.pos-coarse):length()<1e-6,'the ease must not depend on the frame rate')
core_camera.getPosition=nil
surfaceModule.project=originalProject
cars[1].getPosition=function() return vec3(10,0,0) end
cars[1].speed=0
raceNode:work()
assert(raceCalls==0 and not raceNode.pinOut.active.value and routeBuilds==1)
raceNode:work()
assert(routeBuilds==1,'Garage frames keep the prepared route')
assert(not session:changeSetup('bias',30))
assert(session:changeSetup('bias',65) and session:changeSetup('wing',11) and session:changeSetup('frontPressure',27))
assert(session:requestStart(4) and not session:requestStart(1))
-- The run is stamped at the start: the garage reopens before the finish is
-- recorded, so a live read would credit the run with the next compound.
assert(session.runTyres and session.runTyres.compound=='soft' and session.runTyres.preheatMode=='quick'
  and session.runTyres.preheatTemp==105,'the start must stamp the tyres the run uses')
session.runTyres={compound='hard',preheatMode='quick',preheatTemp=105}
sessionModule.recordRun({track='test',driver='human',bestLap=419,fuelUsed=8,setup={}})
assert(session.lastRun.compound=='hard' and session.lastRun.preheatMode=='quick'
  and session.lastRun.preheatTemp==105,'the run must carry the compound it started on')
assert(session.lastRun.isPersonalBest and session.lastRun.personalBest==419)
session.runTyres={compound='soft',preheatMode='quick',preheatTemp=105}
sessionModule.recordRun({track='test',driver='human',bestLap=421,fuelUsed=8,setup={}})
assert(session.lastRun.personalBest==421,
  'a faster lap on another compound must never set the personal best')
session.lastRun, session.history = nil, {}
assert(not sent.startCover,'the start click must not raise the cover: the pit roll must stay visible')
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
assert(session.phase=='LAUNCH' and not next(placed), 'the start must pull the car out before the grid') assert(not sent.startCover, 'the pit roll must be visible: the cover only comes at the cut')
assert(session.camera=='cockpit' and cam.active=='driver' and not session.garagePit,
  'the launch must be shown from the cockpit, not the external shot')
-- The launch waits for the car's own unfreeze report, and every copy of the
-- drive asks the car to report back.
assert(not session.launchRoll, 'the roll must wait for the car to report its release')
session:update(.2)
assert(fakeDoor.pos.z>doorRest.z+.04, 'the launch must lift the bay door')
local releaseCommand=cars[1].commands[#cars[1].commands]
assert(releaseCommand:find('launchReleased(1,1)',1,true) and releaseCommand:find("setGearboxMode('arcade')",1,true)
  and releaseCommand:find('ai.setGt3LaunchDrive(0.20)',1,true)
  and releaseCommand:find('ai.setGt3LaunchGuide(90.00, 6.5)',1,true),
  'the drive must report back, pull away in first and turn onto the lane: '..releaseCommand)
sessionModule.launchReleased(session.token+1,session.launchAttempt)
assert(not session.launchReleased, 'a foreign session token must not release the launch')
sessionModule.launchReleased(session.token,session.launchAttempt+1)
assert(not session.launchReleased, 'a stale launch attempt must not start this roll clock')
cars[1].speed=0
sessionModule.launchReleased(session.token,session.launchAttempt)
assert(session.launchReleased)
session:update(4)
assert(session.phase=='LAUNCH' and session.launchCut, 'the cut must cover the grid teleport')
assert(fakeDoor.pos.z==doorRest.z, 'the cut must close the bay door')
assert(cars[1].speed>1, 'the launch must have the car rolling before the cut')
assert(sent.startCover, 'the black cover must be up at the cut')
session:update(.4)
assert(session.phase=='STAGING_ROLLING' and #session.slots==6 and session.slots[4].id==1)
assert(not session.launchCut, 'the cut must be released once the grid is placed')
assert(sent.startCover, 'the grid placement must stay covered until it is prepared')
-- The grid hold is the other path that clears the launch: a guide or steering
-- left on the car would fight the formation and the AI at lights-out.
local holdCopy=cars[1].commands[#cars[1].commands]
assert(holdCopy:find('controller.setFreeze(true)',1,true)
  and holdCopy:find('setGt3LaunchGuide()',1,true) and holdCopy:find("input.event('steering',0",1,true),
  'the grid hold must clear the lane guide and the launch steering: '..holdCopy)
assert(session.camera=='pit' and cam.active=='orbit' and not session.trackside and sent.camera=='pit',
  'placing the grid must leave the cockpit for the grid shot, not leave the payload claiming it')
assert(session.slots[1].lane==-2.2 and session.slots[2].lane==2.2)
assert(session.slots[4].leader==session.slots[2].id)
for _,slot in ipairs(session.slots) do
  assert(placed[slot.id] and cars[slot.id].speed==0)
  slot.car.getPosition=function() return placed[slot.id] end
  slot.car.getDirectionVector=function() return slot.dir end
end
session:update(.4)
assert(script.formation and session.phase=='STAGING_ROLLING')
local armCopy=cars[1].commands[#cars[1].commands]
assert(armCopy:find("ai.setMode('manual')",1,true)
  and armCopy:find('gt3StandaloneSoloEnabled=true',1,true),
  'the formation arm must wake the player car planner: '..armCopy)
assert(not armCopy:find('setIgnitionLevel',1,true),
  'the arm must not run the engine while the car is held in gear at rest')
assert(armCopy:find('gt3PreviousGearboxMode=main.getGearboxMode()',1,true)
  < armCopy:find("ai.setMode('manual')",1,true),
  'the arm must save the gearbox mode before it switches the AI to manual')
sessionModule.gearConfirmed(session.token,1,1)
assert(not session.gearReady[1])
local originalToken=session.token
session:update(5.1)
assert(session.rearmed and not session.error and session.prepared)
session:update(.4)
for id=1,5 do sessionModule.gearConfirmed(session.token,id,3) end
sessionModule.gearProbe(session.token,6,
  'gear=0 target=3 max=6 mode=realistic ai=disabled frozen=true kmh=0 blocked=standalone_ai_mode')
session:update(5.1)
assert(not session.error and session.halted and #session.blockers==1 and session.blockers[1].slot,
  'A failed rollout reports named blockers and stops the loop instead of failing the session')
assert(session.blockers[1].reason:find('car reports gear=0 target=3',1,true),
  'the gear blocker must carry the car report, got '..tostring(session.blockers[1].reason))
local haltedStarter=false
for _,command in ipairs(cars[1].commands) do
  if command:find('ignitionLevel == 3',1,true) then haltedStarter=true end
end
assert(haltedStarter,'a halted rollout must release the starter')
sessionModule.retryRollout(originalToken)
assert(session.token==originalToken and session.gridSlot==4 and session.setup.bias==65 and not session.error)
session:update(.4)
for id=1,6 do gears[id]=true; sessionModule.gearConfirmed(session.token,id,3) end
session:update(.01)
for id=1,6 do assert(sessionModule.formationReleased(session.token,id)) end
session:update(.01)
assert(session.phase=='ROLLING_COUNTDOWN' and not script.raceActive and not sent.startCover,
  'The cover is gone once the cars are on their slots')
assert(session.camera=='trackside' and session.cameraCar==script.playerVehicleId,
  'the rolling reveal must be the station camera on the player car, not a trailing shot')
local engineStarted=false
for _,command in ipairs(cars[1].commands) do
  if command:find('setIgnitionLevel(3)',1,true) and command:find('engineRunning',1,true) then engineStarted=true end
end
assert(engineStarted,'the starter must run after the push, and only on a stopped engine')
local surveyLine=require('gt3/nativeSurface650')
placed[1]=vec3(surveyLine.sampleAtStation(session.startStation-300).center)
session:update(.05)
assert(session.cameraStation,'the rolling reveal must stand at a station')
raceNode:work()
assert(raceCalls==1 and raceNode.started and preparedGreen==1 and updateCalls==0,
  'the race start is built while the field rolls, not on the green frame')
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
assert(sent.countdown==5 and sent.countdownDuration==5)
cars[lead.id].speed=24
session:update(.25)
assert(session.stable and session.lights==1,'brief formation variation pauses the lights')
session:update(.20)
assert(not session.stable and sent.formationLost and sent.countdown==nil and not sent.green,
  'a sustained formation drop resets the lights and withholds green')
cars[lead.id].speed=110/3.6
session:update(1.5)
assert(session.stable and not sent.formationLost and sent.countdown==5)
local starterStopped=false
for _,command in ipairs(cars[1].commands) do
  if command:find('ignitionLevel == 3',1,true) then starterStopped=true end
end
assert(starterStopped,'the starter pulse must be released if the engine does not catch')
radio={}
radio[1]=5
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
assert(raceCalls==1 and updateCalls==1 and preparedGreen==1,
  'the green frame only runs the race update')
assert(raceNode.pinIn.autoStartAI.value and not raceNode.pinIn.rolling.value)
assert(routeBuilds==1 and path.gt3PreparedTimingRoute==nil,'Green must reuse the garage build')
local timed=path.pathnodes.objects
assert(timed[1].timingNormal:dot(timed[2].pos-timed[3].pos)>0)
-- A car that vanished during the launch must still reach the grid, and the
-- cut must be released or the cover would stay up for the whole race.
local savedLookup = be.getObjectByID
be.getObjectByID = function() return nil end
session.launchAge, session.launchCut, session.launchStarted, session.cutAt = 0, true, true, nil
local stagedWithoutPlayer = false
session.stage = function(self) stagedWithoutPlayer = true; self.phase = 'STAGING_ROLLING' end
session:updateLaunch(1, 1)
assert(stagedWithoutPlayer and session.phase == 'STAGING_ROLLING' and not session.launchCut,
  'a missing car must not leave the start cover up')
be.getObjectByID = savedLookup
-- (launch hardening) A release that lands late must still give the car its
-- whole roll, and one that never reports must not hold the start.
local function launchProbe()
  local s=sessionModule.new(script)
  s:resetLaunch()
  s.phase='LAUNCH'
  s.camera, s.garagePit, s.cameraCar='frame',true,1
  s.updateTrackside=function() end
  s.broadcast=function() end
  s.stage=function(self) self.phase='STAGING_ROLLING' end
  return s
end

cars[1].speed=0
local late=launchProbe()
late:updateLaunch(1.2,1.2)
assert(not late.launchRoll and late.launchPushes>=1,
  'the launch must nudge the car while it waits for the release, not hold the shot')
late:releaseConfirmed(late.launchAttempt)
assert(late.launchReleased)
late:updateLaunch(.4,.4)
assert(late.launchRoll and late.launchRoll>.3 and cars[1].speed>1,
  'a late release must still pull the car away')
local driveCopy=cars[1].commands[#cars[1].commands]
-- This probe never chose a lane heading, so its copies must not steer: a
-- guide without a target would aim the car at a default heading.
assert(driveCopy:find("setGearboxMode('arcade')",1,true) and driveCopy:find('ai.setGt3LaunchDrive(0.20)',1,true)
  and not driveCopy:find('setGt3LaunchGuide(',1,true)
  and driveCopy:find('launchReleased',1,true),
  'a launch without a lane heading must drive straight out, not steer to a default')
assert(not late.launchCut, 'a late release must not shorten the roll')
late:updateLaunch(3,3)
assert(not late.launchCut, 'the cut must wait for the full roll, not the request clock')
late:updateLaunch(.6,.6)
assert(late.launchCut, 'the cut must arrive once the roll is done')
local stopCopy=cars[1].commands[#cars[1].commands]
assert(stopCopy:find("input.event('throttle',0",1,true) and stopCopy:find('gt3LaunchGearboxMode',1,true)
  and stopCopy:find('setGt3LaunchGuide()',1,true) and stopCopy:find("input.event('steering',0",1,true),
  'the cut must zero the throttle and steering, clear the lane guide and put the gearbox mode back')
late:updateLaunch(.35,.35)
assert(late.phase=='STAGING_ROLLING','the cut must still land on the grid')

cars[1].speed=0
launchFrozen=true
local lost=launchProbe()
lost:updateLaunch(1.4,1.4)
assert(not lost.launchRoll, 'the roll must not start before the fallback timeout')
lost:updateLaunch(.2,.2)
assert(lost.launchRoll and lost.launchRoll>0,
  'a release that never reports must fall back to time, not hold the start')
for i=1,5 do lost:updateLaunch(.36,.36) end
assert(lost.launchBoosted, 'a car that never moves must be pushed harder')
assert(lost.launchReleases==lost.launchPushes,
  'every drive copy must ask the car to release again')
assert(not lost.launchCut, 'a parked car must not be cut away before the grace period')
lost:updateLaunch(3.2,3.2)
assert(not lost.launchCut, 'a parked car must not be cut to the grid')
assert(lost.phase=='GARAGE_WARMUP' and lost.error and lost.error:find('did not pull away',1,true),
  'a parked car must return a retry, not start from the grid')
launchFrozen=false

-- A `hold` or a reset that lands after the first release must be undone by the
-- next drive copy instead of parking the car for the rest of the shot.
cars[1].speed=0
local again=launchProbe()
again.launchReleased=true
again:updateLaunch(.4,.4)
assert(cars[1].speed>1)
local before=again.launchReleases
cars[1].speed=0
again:updateLaunch(.4,.4)
assert(cars[1].speed>1 and again.launchReleases>before,
  'a freeze that lands after the release must be released again')

-- The schedule must hold at a real frame cadence, not only at test-sized steps.
cars[1].speed=0
local cadence=launchProbe()
cadence:releaseConfirmed(cadence.launchAttempt)
assert(cadence.launchReleased)
for i=1,222 do cadence:updateLaunch(1/60,1/60) end
assert(cadence.launchPushes>=10,'a 60 Hz cadence must nudge on the interval: '..tostring(cadence.launchPushes))
assert(not cadence.launchCut,'the cut must not arrive before the roll is done')
-- The roll clock starts when the car actually moves, one push interval after
-- the release; allow that interval before the cut.
for i=1,24 do cadence:updateLaunch(1/60,1/60) end
assert(cadence.launchCut and cadence.phase=='LAUNCH','the cut must arrive at the end of the roll at 60 Hz')
for i=1,24 do cadence:updateLaunch(1/60,1/60) end
assert(cadence.phase=='STAGING_ROLLING','the cut must still land on the grid at 60 Hz')

-- The lane target wraps with the spawn heading: facing 350 degrees, the box's
-- right side is 80 (350 + 90), not 440. And a reset must not keep an earlier
-- attempt's heading for a copy that is queued before the next beginLaunch.
local facingNorth = cars[1].getDirectionVector
local yaw350 = math.rad(350)
cars[1].getDirectionVector=function() return vec3(math.sin(yaw350), math.cos(yaw350), 0) end
local wrapped=launchProbe()
wrapped:beginLaunch(cars[1])
assert(math.abs(wrapped.launchLaneYaw-80)<1e-9,
  'a 350 degree box must turn onto 80, not 440: '..tostring(wrapped.launchLaneYaw))
wrapped:releaseConfirmed(wrapped.launchAttempt)
wrapped:updateLaunch(.4,.4)
local wrappedCopy=cars[1].commands[#cars[1].commands]
assert(wrappedCopy:find('ai.setGt3LaunchGuide(80.00, 6.5)',1,true),
  'the wrapped lane heading must reach the car: '..wrappedCopy)
wrapped.launchLaneYaw=123
wrapped:resetLaunch()
assert(wrapped.launchLaneYaw==nil, 'a reset must clear the previous attempt lane heading')
cars[1].getDirectionVector=facingNorth

-- A Trackside, Chase or followed-car garage camera must not survive into the
-- launch: the launch owns the shot, and a live tracker moved the view to the
-- free camera on the first frame.
local tracked=launchProbe()
tracked.camera, tracked.trackside, tracked.followCar='trackside', true, 2
tracked.updateTrackside=session.updateTrackside
tracked:beginLaunch(cars[1])
assert(tracked.camera=='cockpit' and cam.active=='driver',
  'the launch must seat the cockpit from a trackside garage camera')
assert(not tracked.trackside and not tracked.revealCamera and tracked.followCar==nil,
  'the launch must release the garage tracker and its target')
tracked:updateLaunch(1/60,1/60)
assert(cam.active=='driver',
  'the garage tracker must not take the camera off the cockpit')

-- A build or car without a driver camera must keep the external shot instead
-- of leaving the launch on whatever camera happened to be active.
local savedSetByName=core_camera.setByName
core_camera.setByName=function(_,name)
  if name=='driver' then error('no cockpit') end
  cam.active=name
end
local blind=launchProbe()
blind:beginLaunch(cars[1])
assert(blind.camera=='frame' and blind.garagePit and cam.free,
  'a build without a driver camera must keep the external shot')
-- The fallback is the Detail front three-quarter, not the wide pit shot that
-- also uses garagePit.
blind.updateTrackside=session.updateTrackside
blind:updateTrackside(0)
local bp, bd = cars[1]:getPosition(), cars[1]:getDirectionVector()
local bs = bd:cross(vec3(0,0,1))
local bwant = bp+bd*2.2+bs*2.4+vec3(0,0,1.35)
assert(cam.pos and (cam.pos-bwant):length()<.01,
  'the no-cockpit fallback must frame the Detail front three-quarter')
-- A set that does not take must be caught by the readback, not trusted.
core_camera.setByName=function(_,name) cam.active=(name=='driver' and 'orbit') or name end
local deaf=launchProbe()
deaf:beginLaunch(cars[1])
assert(deaf.camera=='frame' and deaf.garagePit,
  'a driver camera that does not take must fall back to the external shot')
core_camera.setByName=savedSetByName
session:stop()
assert(not next(sent))

-- A garage restart and a stop both clear the start cover, so both must close
-- the door even if the previous attempt left it up. A fresh session keeps the
-- launch-attempt counter of the main flow untouched.
local doorSession=sessionModule.new(script)
doorModule.lift(); doorModule.update(0.75)
doorSession:resetLaunch()
assert(fakeDoor.pos.z==doorRest.z, 'resetLaunch must close the bay door')
doorModule.lift(); doorModule.update(0.75)
doorSession:stop()
assert(fakeDoor.pos.z==doorRest.z, 'stop must close the bay door')
''')
# The door must cross the bay, not run along the lane: the slat's long (X)
# axis is lateral to the car's forward at the spawn.
prefab = (MISSION / 'deco_bay_v2.prefab').read_text()
rot = [float(v) for v in re.search(r'rotationMatrix = "([^"]+)"', prefab).group(1).split()]
fx, fy = 0.708531141, -0.705679536
assert abs(rot[0] * fx + rot[1] * fy) < 0.01, 'the door width must cross the bay'
assert abs(rot[0] * rot[0] + rot[1] * rot[1] - 1) < 0.01, 'the door yaw must be unit length'
# The door owns exactly the 13 slats; the art props must use their own shape or
# bayDoor would lift every prop with the shutter.
assert prefab.count('bay_slat.dae') == 13, 'the door must own exactly 13 slats'
assert prefab.count('bay_art_') == 9, 'the bay art pass must carry its 9 plain props'
assert prefab.count('bay_sign_') == 1, 'the bay needs one number board'
assert prefab.count('bay_cabinet_') == 1, 'the bay needs one cabinet'
assert prefab.count('bay_wheel_') == 6, 'the bay needs six stacked tyres'
assert prefab.count('new PointLight') == 2, 'the bay needs its two ceiling lights'
# The DAE builder once used the float count as the vertex base, so every quad
# after the first pointed at the wrong vertex and the tyre tread vanished. Check
# the prefab's shapes here so that class of error fails the test, not a shot.
shapes = sorted(set(re.findall(r'shapeName = "([^"]+)"', prefab)))
for shape in shapes:
    assert (ROOT / shape.lstrip('/')).exists(), f'missing bay shape {shape}'
# Only the builder's meshes share one index per vertex. The slat and its copied
# plain props come from the game box and carry separate normal/UV indices.
for shape in [s for s in shapes if re.search(r'/bay_(sign|cabinet|wheel)_', s)]:
    path = ROOT / shape.lstrip('/')
    text = path.read_text(encoding='utf-8')
    counts = {}
    for key in ('positions', 'normals', 'map1'):
        match = re.search(rf'{key}-array" count="(\d+)"', text)
        assert match, f'{shape} has no {key} array'
        counts[key] = int(match.group(1))
    vertices = counts['positions'] // 3
    assert counts['normals'] // 3 == vertices, f'{shape} normals do not match positions'
    assert counts['map1'] // 2 == vertices, f'{shape} UVs do not match positions'
    block = re.search(r'<triangles.*?</triangles>', text, re.S).group(0)
    triangles = int(re.search(r'count="(\d+)"', block).group(1))
    inputs = block.count('<input ')
    indices = [int(value) for value in re.search(r'<p>([^<]+)</p>', block).group(1).split()]
    assert len(indices) == triangles * 3 * inputs, f'{shape} triangle list does not match its count'
    assert all(0 <= index < vertices for index in indices), f'{shape} has an index outside its vertices'
    if 'bay_wheel_' in shape:
        assert triangles == 144, f'{shape} must be the 24-segment wheel'
        normals = [float(value) for value in re.search(r'normals-array" count="\d+">([^<]+)', text).group(1).split()]
        uvs = [float(value) for value in re.search(r'map1-array" count="\d+">([^<]+)', text).group(1).split()]
        assert any(abs(normals[index]) < 0.1 for index in range(2, len(normals), 3)), f'{shape} has no tread'
        assert any(uvs[index] < 0.09 for index in range(1, len(uvs), 2)), f'{shape} has no tread UV band'
print(f'PASS bay shapes: {len(shapes)} files exist, the 3 built meshes have every <p> index in range')
print('PASS garage reload gate, six surveyed slots, gear-gated placement, countdown, player release, official race gate')
