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
session:enter()
assert(session.ready and script.warmup and session.gridSlot==3 and not script.raceActive)
getmetatable(vec3(0,0,0)).cross=function(a,b)
  return vec3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
end
local cam={}
commands={setFreeCamera=function() cam.free=true; cam.active='free' end,setGameCamera=function() cam.game=true end}
core_camera={setByName=function(_,name) cam.active=name end,getActiveCamName=function() return cam.active end,setPosRot=function(_,x,y,z) cam.pos=vec3(x,y,z) end}
castRay=function() return nil end
sessionModule.setCamera(session.token,true)
assert(cam.free and session.trackside and sent.trackside,'Trackside must switch to the free camera even with every car parked')
local parkedShot=cam.pos and (cam.pos-vec3(10,0,0)):length()
assert(parkedShot and parkedShot>6 and parkedShot<9 and math.abs(cam.pos.z-2.2)<.01,
  'the pit box shot must be a low three-quarter on the car')
assert(session.cameraAim and math.abs(session.cameraAim.x-10)<.01,'the pit box shot must aim at the car')
session:update(.1)
sessionModule.setCamera(session.token,false)
assert(not session.trackside and not sent.trackside,
  'the pit box must release the trackside tracker')
-- The garage pit box is the front three-quarter showcase shot on the free
-- camera, because the stock orbit centres the car under the card.
assert(cam.free and cam.pos and math.abs(cam.pos.z-1.35)<.25 and cam.pos.x>12 and cam.pos.x<15,
  'the garage pit box must frame the car clear of the card')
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
assert(cam.pos.x>12 and cam.pos.x<15,"the frame camera is not off the car's front quarter")

-- The framing angles: rear quarter, rear wing, front wheel, and the payload.
assert(sessionModule.setCameraAngle(session.token,3) and session.cameraAngle==3 and sent.cameraAngle==3,
  'the rear wing angle must reach the payload')
assert(math.abs(cam.pos.x-10.5)<.01 and math.abs(cam.pos.y+6.2)<.01 and math.abs(cam.pos.z-1.55)<.01,
  'the rear wing angle must stand behind and above the car')
assert(sessionModule.setCameraAngle(session.token,2))
assert(math.abs(cam.pos.x-13.4)<.01 and math.abs(cam.pos.y+4.5)<.01,
  'the rear three-quarter angle must stand behind the quarter')
assert(sessionModule.setCameraAngle(session.token,4) and math.abs(cam.pos.z-.7)<.01,
  'the front wheel angle must be a low shot')
assert(not sessionModule.setCameraAngle(session.token,9),'an unknown framing angle must be refused')
sessionModule.setCameraAngle(session.token,1)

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
assert(session.camera=='pit' and not session.trackside and sent.camera=='pit',
  'placing the grid must end the garage shot, not leave the payload claiming it')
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
assert(session.camera=='trackside' and session.cameraCar==script.playerVehicleId,
  'the rolling reveal must be the station camera on the player car, not a trailing shot')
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
session:stop()
assert(not next(sent))
''')
print('PASS garage reload gate, six surveyed slots, gear-gated placement, countdown, player release, official race gate')
