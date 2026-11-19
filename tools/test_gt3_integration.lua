-- Execute real controller and director, using only engine boundary doubles.
local function v(x,y,z)
 return {x=x,y=y,z=z,length=function(self) return math.sqrt(self.x^2+self.y^2+self.z^2) end,
 squaredDistance=function(self,b) return (self.x-b.x)^2+(self.y-b.y)^2+(self.z-b.z)^2 end}
end
local planner=require('gt3/racePlanner')
local sample=_testCircle.samples[1]
local position=v(sample.pos.x,sample.pos.y,sample.pos.z)
local velocity=v(sample.tangent.x*20,sample.tangent.y*20,0)
local params={staticFrictionCoefMult=0.95,turnForceCoef=2,underSteerBrakeControl='on',abBrakeControl='on',throttleTcs='on'}
ai={mode='manual',extAggression=0.9,extAvoidCars='auto',speedMode='off'}
function ai.setParameters(t) for k,x in pairs(t) do params[k]=x end end
function ai.getParameters() return params end
function ai.setAggression(x) ai.extAggression=x end
function ai.setSpeedMode(x) ai.speedMode=x end
function ai.setAvoidCars(x) ai.extAvoidCars=x end
function ai.setRacing() end
function ai.setSpeedProfileMode() end
function ai.setTractionModel() end
input={throttle=0,brake=0,state={},allowedInputSources={}}
function input.setAllowedInputSource(k,source,enabled)
 if not source then input.allowedInputSources[k]=nil;return end
 input.allowedInputSources[k]=input.allowedInputSources[k] or {};input.allowedInputSources[k][source]=enabled
end
function input.event(k,value,filter,angle,lock,clock,source)
 source=source or 'local';local allowed=input.allowedInputSources[k]
 if not allowed or allowed[source] then input.state[k]={val=value,source=source,filter=filter} end
end
function log(_,_,message) error(message) end
electrics={values={}};playerInfo={anyPlayerSeated=false}
sensors={gx2=0,gy2=0};wheels={wheels={}}
function serialize(t)
 if type(t)=='string' then return string.format('%q',t) end
 if type(t)~='table' then return tostring(t) end
 local parts={};for k,val in pairs(t) do parts[#parts+1]='['..serialize(k)..']='..serialize(val) end
 return '{'..table.concat(parts,',')..'}'
end
local car={};local playerId=-1;local exists=true;local commands={}
function car:getID() return 100 end
function car:isPlayerControlled() return playerId==100 end
function car:getPosition() return position end
function car:getVelocity() return velocity end
function car:getFrontPosition() return v(position.x+velocity.x/20*1.6,position.y+velocity.y/20*1.6,0) end
function car:getDirectionVector() return v(sample.tangent.x,sample.tangent.y,0) end
function car:getDirectionVectorRight() return v(-sample.left.x,-sample.left.y,0) end
function car:getYawAngularVelocity() return 0 end
function car:queueLuaCommand(code) commands[#commands+1]=code;assert(loadstring(code))() end
function car:queueGameEngineLua(code) assert(loadstring(code))() end
obj=car;be={getObjectByID=function(_,id) if id==100 and exists then return car end end,getPlayerVehicleID=function() return playerId end}
function getAllVehicles() return exists and {car} or {} end
local model={stationSamples={}}
for _,s in ipairs(_testCircle.samples) do model.stationSamples[#model.stationSamples+1]={position=s.pos,normal={x=0,y=0,z=1},widthEstimate=10} end
function jsonReadFile(path) if path:find('gt3_ai_model',1,true) then return model end end
guihooks={trigger=function() end};extensions={}
local pilot=dofile('lua/vehicle/controller/gt3RacePilot.lua');pilot.init()
local frozen=0
controller={getController=function() return pilot end,setFreeze=function(m) frozen=m end,mainController={gearboxBehavior='arcade',shiftToGearIndex=function() end}}
function controller.mainController.setGearboxMode(mode) controller.mainController.gearboxBehavior=mode end
extensions.gt3RaceControl=dofile('lua/ge/extensions/gt3RaceControl.lua')
local d=extensions.gt3RaceControl
assert(#d.getState().vehicles==0,'unregistered ambient Scintilla never discovered')
assert(d.register(100))
assert(electrics.values.throttleOverride==0 and electrics.values.brakeOverride==1 and input.state.parkingbrake.val==1,'stage pedal hold')
assert(electrics.values.steeringOverride==nil,'stage steering unrestricted')
assert(input.allowedInputSources.steering.gt3RacePilot,'exclusive input authority while staged')
assert(controller.mainController.gearboxBehavior=='realistic','grid brakes cannot select arcade reverse')
ai.mode='disabled';pilot.updateGFX(0.1)
assert(pilot.getState().active and input.state.parkingbrake.val==1,'stage with disabled AI')
ai.mode='manual';assert(d.setPhase(100,'racing'));pilot.updateGFX(0.02)
assert(input.state.parkingbrake.val==0,'parking brake released')
assert(frozen==0,'vehicle unfrozen on green launch')
assert(controller.mainController.gearboxBehavior=='arcade','native automatic race shifts restored on green')
assert(pilot.getState().plan.lineActuation=='custom_trajectory','native supercharged active')
local count=#commands
for i=1,100 do pilot.updateGFX(0.02) end
assert(#commands==count and pilot.getState().active,'no GE pedal lease required')
assert(electrics.values.throttleOverride~=nil and input.state.steering.source=='gt3RacePilot','custom pedals and steering executed')
assert(input.state.steering.filter=='FILTER_AI','user steering assists cannot reshape custom command')
local before=input.state.steering.val
input.event('steering',1,0,nil,nil,nil,'ai')
assert(input.state.steering.val==before,'native AI cannot overwrite custom steering')
assert(params.staticFrictionCoefMult==0.95,'native artificial grip is not raised')
assert(d.getState().focusedVehicleId==100,'focus opponent not player ID')
-- Sweeper maintenance and measured G-G telemetry.
velocity=v(sample.tangent.x*75,sample.tangent.y*75,0);pilot.updateGFX(0.1)
assert(pilot.getState().plan.brakeEnvelope<115,'executed path speed ceiling')
velocity=v(sample.tangent.x*110,sample.tangent.y*110,0);pilot.updateGFX(0.1)
assert(pilot.getState().plan.brakeEnvelope<110 and pilot.getState().throttle==0,'overspeed cannot command maintenance throttle')
sensors.gx2=12;pilot.updateGFX(0.1)
assert(pilot.getState().plan.frictionUtilization>0)
wheels.wheels={{angularVelocity=0,radius=0.3}};pilot.updateGFX(0.1)
wheels.wheels={};sensors.gx2=0
local state=pilot.getState()
assert(pilot.setTraffic({session=state.session,sequence=1,cars={}}))
assert(not pilot.setTraffic({session=state.session,sequence=1,cars={}}),'traffic replay')
pilot.updateGFX(0.6);assert(not pilot.getState().plan.trafficFresh,'stale traffic expires, not control')
playerInfo.anyPlayerSeated=true;pilot.updateGFX(0.01)
assert(not pilot.getState().active and electrics.values.throttleOverride==nil,'manual takeover')
assert(params.staticFrictionCoefMult==0.95 and ai.extAggression==0.9,'settings restored')
playerId=100;d.publish();assert(#d.getState().vehicles==0 and not d.register(100),'GE excludes player')
playerId=-1;playerInfo.anyPlayerSeated=false;velocity=v(sample.tangent.x*20,sample.tangent.y*20,0)
d.register(100);d.setPhase(100,'racing');pilot.updateGFX(0.1)
d.unregister(100);d.register(100)
d.setEnabled(false);assert(not pilot.getState().active)
d.setEnabled(true);assert(pilot.getState().active)
pilot.reset();assert(not pilot.getState().active)
d.onVehicleResetted(100);d.onUpdate(0.1,0.1)
assert(pilot.getState().active and pilot.getState().phase=='staged','reset restages')
exists=false;assert(#d.getState().vehicles==0,'orphan purged')
exists=true;d.register(100);d.onClientEndMission()
assert(#d.getState().vehicles==0 and not pilot.getState().active,'mission cleanup')
assert(not d.applyDocument({revision=1,grid={risk=1.7}}),'legacy risk mailbox rejected')
assert(d.applyDocument({revision=1,grid={tireMu=1.55}}))
assert(not d.applyDocument({revision=1,grid={}}),'stale calibration revision')
for _,code in ipairs(commands) do
 assert(not code:find('throttle=') and not code:find('brake=') and not code:find('.accept('),'no serialized pedal decisions')
end
print('PASS local actuation, stage/green, trail/ABS, no lease, player, conflict, reset, telemetry, director lifecycle')
-- Real lifecycle nodes: staging, green, individual finish, and graph shutdown.
ui_imgui={ImVec4=function() return {} end};_flowgraph_createNode=function(c) return c end
local Grid=dofile('flowEditor/RaceScenario/customNodes/gt3GridLifecycleNode.lua')
local gridNode=setmetatable({data={phase='staged'},mgr={variables={get=function(_,key) if key=='racer1Id' then return 100 end end}},
 pinIn={flow={value=true},raceData={value=nil}},pinOut={flow={}}},{__index=Grid})
gridNode:work();assert(pilot.getState().phase=='staged')
gridNode.data.phase='racing';gridNode:work();assert(pilot.getState().phase=='racing')
gridNode.data.phase='monitor';gridNode.pinIn.raceData.value={states={[100]={complete=true}}}
gridNode:work();assert(#d.getState().vehicles==0 and not pilot.getState().active)
local Racer=dofile('flowEditor/RaceScenario/customNodes/aggressionModifierNode.lua')
local raceNode=setmetatable({pinIn={flow={value=true},vehId={value=100},raceData={value={states={[100]={complete=false}}}}},
 pinOut={flow={},nodeName={}}},{__index=Racer})
raceNode:init();raceNode:work();assert(pilot.getState().phase=='racing')
raceNode.pinIn.raceData.value.states[100].complete=true;raceNode:work()
assert(#d.getState().vehicles==0 and not pilot.getState().active)
gridNode.data.phase='staged';gridNode:work();gridNode:_executionStopped()
assert(#d.getState().vehicles==0)
-- New director sessions reset traffic sequence; missing API failures reach HUD.
local cfg={session='new-session',revision=1,phase='staged',calibration={}}
assert(pilot.configure(cfg));assert(pilot.setTraffic({session='new-session',sequence=1,cars={}}))
pilot.release('test_complete')
local old=input.setAllowedInputSource;input.setAllowedInputSource=nil
d.register(100);assert(d.getState().vehicles[1].status=='missing_control_api')
input.setAllowedInputSource=old;d.onClientEndMission()
print('PASS real flowgraph node lifecycle, new session sequencing and capability failure reporting')
-- Tab spectating an authorized AI must not revoke control of that opponent.
local originalLookup=be.getObjectByID
be.getObjectByID=function(self,id)
 if id==7 then return {getID=function() return 7 end} end
 return originalLookup(self,id)
end
assert(d.setRaceContext(7))
playerId=100;playerInfo.anyPlayerSeated=true;ai.mode='manual'
assert(d.register(100),'selected mission opponent can stage')
pilot.updateGFX(0.02);assert(pilot.getState().active,'spectating keeps grid hold')
d.setPhase(100,'racing');pilot.updateGFX(0.02)
assert(pilot.getState().active and #d.getState().vehicles==1,'Tab must retain pilot and HUD')
assert(not d.register(7),'original human car remains protected while watching AI')
ai.mode='disabled';pilot.updateGFX(0.02)
assert(not pilot.getState().active and electrics.values.throttleOverride==nil,'disable native AI to take manual control')
d.onClientEndMission();playerId=-1;playerInfo.anyPlayerSeated=false;ai.mode='manual';be.getObjectByID=originalLookup
print('PASS Tab spectating, stable mission human identity and explicit manual takeover')
-- Ownership failure paths and real observation adapters, not only planner outputs.
local function config(rev,phase)
 return {session='ownership',revision=rev,phase=phase or 'racing',calibration={}}
end
assert(pilot.configure(config(1)))
electrics.values.throttleOverride=0.37
pilot.updateGFX(0.02)
assert(not pilot.getState().active and electrics.values.throttleOverride==0.37,'foreign pedal preserved')
assert(input.allowedInputSources.steering==nil,'our source restriction restored')
electrics.values.throttleOverride=nil
input.setAllowedInputSource('steering','otherController',true)
local ok,reason=pilot.configure(config(2))
assert(not ok and reason=='input_owner_conflict','do not steal another input owner')
input.setAllowedInputSource('steering',nil)
assert(pilot.configure(config(3)))
input.setAllowedInputSource('steering',nil);input.setAllowedInputSource('steering','otherController',true)
pilot.updateGFX(0.02)
assert(not pilot.getState().active and input.allowedInputSources.steering.otherController,'foreign policy preserved on release')
input.setAllowedInputSource('steering',nil)
_G.v={data={nodes={{nodeWeight=600},{nodeWeight=600}}}}
energyStorage={getStorages=function() return {{remainingVolume=60,fuelLiquidDensity=0.75}} end}
beamstate={deformGroupDamage={suspension={damage=0.5}}}
wheels.wheels={{isBroken=true,angularVelocity=0,radius=0.3,downForce=200,lastSideSlip=2,brakeThermalEfficiency=0.6,isPropulsed=true}}
assert(pilot.configure(config(4)))
assert(pilot.setTraffic({session='ownership',sequence=1,cars={{id=100,position={x=position.x,y=position.y,z=position.z},velocity={x=velocity.x,y=velocity.y,z=velocity.z},lap=2},
 {id=200,position=7,velocity={x=0,y=0,z=0}}}}),'malformed optional car safely discarded')
pilot.updateGFX(0.02)
assert(pilot.getState().active)
local h=pilot.getState().plan.health
assert(h.damageFraction>0 and h.massRatio>1 and h.fuelMassKg==45 and h.brakes<1 and h.aero<1,'real adapters affect physical budget')
assert(pilot.getState().capabilities.raceLaps and not pilot.getState().capabilities.pitRoute)
local oldPosition=position;position=_G.v -- invalid native observation, deterministic hold
pilot.updateGFX(0.02)
assert(pilot.getState().reason=='invalid_kinematics' and electrics.values.brakeOverride==1 and not pilot.getState().plan.customLineApplied)
position=oldPosition
pilot.release('done');_G.v=nil;energyStorage=nil;beamstate=nil;wheels.wheels={}
assert(input.state.steering.val==0 and input.state.parkingbrake.val==0,'owned latches cleared')
print('PASS conflict preservation, capability-backed damage/fuel/slip, malformed traffic, invalid observation hold')
