"""Exercise the standalone battle layer with measured road-frame conventions."""

from pathlib import Path

from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime()
lua.globals().package.path = (root / 'lua/common/?.lua').as_posix() + ';' + lua.globals().package.path
lua.execute(r"""
local function fakeRacecraft()
  local fake={THREAT_SCORE=1}
  function fake.vehicleRelation(ego,car)
    if car.otherRoad then return nil end
    return car.forward,car.lateral,car.longitudinal,
      car.bodyLength or 4.5,car.width or 2,car.closing or 0
  end
  function fake.trafficThreat(ego,car) return car.threat or 0 end
  function fake.defenseThreat(ego,car) return car.defense or 0 end
  return fake
end
package.loaded['gt3/nativeRacecraft']=fakeRacecraft()

_G.TEST_SURFACE={}
local surface=TEST_SURFACE
surface.reference={s=0,center={0,0,0},preferred={0,0,0},
  left={0,1,0},lateral={0,1,0},low=-4,high=4,kL=0,tangent={1,0,0}}
surface.futureKL=0
function surface.projectPreferred(pos) return surface.reference end
function surface.sampleAtStation(station)
  return {s=station,kL=surface.futureKL,lateral={0,1,0},left={0,1,0},tangent={1,0,0},
    center={station,0,0},preferred={station,0,0},low=-4,high=4}
end

_G.TEST_EGO={pos={x=0,y=0,z=0},width=2,length=4.5,speed=50,
  dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},vel={x=50,y=0,z=0}}
function TEST_AHEAD(overrides)
  local car={id=1,forward=30,lateral=0,longitudinal=30,bodyLength=4.5,width=2,closing=5,threat=1,
    vel={x=35,y=0,z=0}}
  for k,v in pairs(overrides or {}) do car[k]=v end
  return car
end
""")

battle = lua.execute((root / "lua/common/gt3/raceSoloBattle.lua").read_text())
lua.globals().TEST_BATTLE = battle

results = lua.execute(r"""
local b=TEST_BATTLE
local surface,ego=TEST_SURFACE,TEST_EGO
local ahead=TEST_AHEAD
local function run(objects,frames)
  local result
  for _=1,frames or 1 do result=b.update(surface,ego,objects,nil,.05,9) end
  return result
end

local out={}
out.clear=run({},1)
out.follow=run({ahead({forward=60,longitudinal=60,closing=0})},1)

b.reset()
out.attack=run({ahead({})},20)

b.reset()
surface.reference.low,surface.reference.high=-.6,.6
out.narrow=run({ahead({})},20)
surface.reference.low,surface.reference.high=-4,4

b.reset()
out.alongside=run({ahead({forward=0,longitudinal=-1,lateral=1.5,closing=0})},10)

out.far=run({ahead({forward=150,longitudinal=150,threat=0,cap=nil})},1)

surface.futureKL=.01
b.reset()
out.defend=run({ahead({forward=-15,longitudinal=-15,threat=0,defense=2,cap=nil})},20)
surface.futureKL=0

b.reset()
local car=ahead({lateral=0})
run({car},20)
out.committedFirst=b.offsetM
car.lateral=-2
out.committed=run({car},10)

b.reset()
local switchCar=ahead({})
run({switchCar},20)
surface.reference.high=.5
out.roomSwitch=run({switchCar},30)
surface.reference.high=4

b.reset()
local stopped=ahead({id=3,forward=4.8,longitudinal=7.05,vel={x=0,y=0,z=0}})
local beside=ahead({id=2,forward=-2.5,longitudinal=-.25,lateral=2.1})
out.blocked=run({beside,stopped})
local slower=ahead({id=4,forward=20,longitudinal=22.25,vel={x=7,y=0,z=0}})
stopped.lateral=5
out.otherCarStillLimits=run({slower,stopped})
stopped.lateral,stopped.otherRoad=0,true
out.stackedRoad=run({stopped})
stopped.otherRoad=false
ego.speed=0
out.hold=run({stopped},20)
stopped.forward,stopped.longitudinal=8,10.25
stopped.vel.x=2
out.releasePending=run({stopped},2)
out.released=run({stopped},8)

b.reset()
ego.speed=24
surface.profile={lengthM=1000}
function surface.project(pos)
  return {s=pos.x,preferred={pos.x,pos.y,0},lateral={0,1,0},tangent={1,0,0}}
end
local aroundBend=ahead({id=5,forward=30,longitudinal=32.25,lateral=5,
  pos={x=31,y=5,z=0},vel={x=12,y=0,z=0}})
out.aroundBend=run({aroundBend})

b.reset()
ego.speed,ego.vel.x,ego.vel.y=16,16,0
surface.project=nil
b.pass={id=6,phase='pass',path={station=0,trackLength=1000,transition=20,initial=0,target=-2.9,slope=0,commitment=6}}
b.pathCheckIn=.2
local yielding=ahead({id=6,forward=14,longitudinal=16.25,lateral=1.55,vel={x=15,y=2.5,z=0}})
local stillAhead=ahead({id=7,forward=22,longitudinal=24.25,vel={x=16,y=0,z=0}})
out.openingLane=b.update(surface,ego,{yielding,stillAhead},{gt3SoloBattlePathEnabled=true},.04,9)
stillAhead.forward,stillAhead.longitudinal,stillAhead.vel.x=7,9.25,0
out.openingWithBlocker=b.update(surface,ego,{yielding,stillAhead},{gt3SoloBattlePathEnabled=true},.04,9)
b.reset()
out.yellow=b.update(surface,ego,{}, {gt3SoloBattlePathEnabled=true,gt3RacecraftLocalYellow=true},.04,9)
out.yellowApproach=b.update(surface,ego,{}, {gt3SoloBattlePathEnabled=true,gt3RacecraftLocalYellow=true,
  gt3RacecraftYellowDistanceM=165},.04,9)
out.blue=b.update(surface,ego,{ahead({})},{gt3SoloBattlePathEnabled=true,gt3RacecraftBlueFlag=true},.04,9)
local approachingFromRear=ahead({forward=-21.25,longitudinal=-19,closing=1.5,vel={x=17.5,y=0,z=0}})
b.reset()
out.earlyDefense=b.update(surface,ego,{approachingFromRear},{gt3SoloBattlePathEnabled=true},.04,9)

b.reset()
surface.reference.s=40
ego.speed,ego.vel.x=30,30
function surface.sampleAtStation(station)
  return {s=station,preferred={station,0,0},center={station,0,0},
    left={0,1,0},lateral={0,1,0},up={0,0,1},roadLow=-5,roadHigh=5}
end
local departing=ahead({id=8,forward=58,longitudinal=60.25,lateral=-2.7,vel={x=32,y=0,z=0}})
local blocker=ahead({id=9,forward=35,longitudinal=37.25,vel={x=20,y=0,z=0}})
local options={gt3SoloBattlePathEnabled=true}
local jointOptions={gt3SoloBattlePathEnabled=true,gt3SoloBattleJointEnabled=true}
b.reset()
local alongside=ahead({id=10,forward=0,longitudinal=-1,lateral=-2.7,closing=0,vel={x=30,y=0,z=0}})
ego.pos.y=2.70
local firstHold=b.update(surface,ego,{alongside},jointOptions,.04,10)
assert(firstHold.mode=='hold_lane' and firstHold.offsetM==2.70,
  'start holding the observed lane immediately when a car is alongside')
ego.pos.y=2.55
local holdWithDrift=b.update(surface,ego,{alongside},jointOptions,.04,10)
assert(holdWithDrift.offsetM==2.70,'keep the lane target when the car drifts towards its neighbor')
b.reset()
local rollingNeighbor=ahead({id=10,forward=2.2,longitudinal=4.45,lateral=-4.4,closing=0,vel={x=30,y=0,z=0}})
ego.pos.y=2.2
local rollingHold=b.update(surface,ego,{rollingNeighbor},jointOptions,.04,10,nil,true)
assert(rollingHold.mode=='hold_lane' and rollingHold.offsetM==2.2 and not rollingHold.brakeDemandMps2,
  'hold the staggered rolling lane before the cars converge on the racing line')
ego.pos.y=0
local function jointPullOut(gap,extra)
  b.reset()
  ego.pos.y=-1.5
  local leader=ahead({id=8,forward=gap+2.25,longitudinal=gap+4.5,lateral=1.5,vel={x=20,y=0,z=0}})
  local cars={leader}
  if extra then cars[2]=extra end
  local path={station=40,trackLength=1000,transition=25,initial=-1.5,target=-2.9,slope=0,commitment=8}
  b.pass={id=8,phase='pass',path=path}
  b.pathCheckIn=.24
  local result=b.update(surface,ego,cars,jointOptions,.04,10)
  ego.pos.y=0
  return result
end
local jointOpen=jointPullOut(19)
assert(jointOpen.speedCap>=30 and jointOpen.trafficPaceSource=='pull_out_clearance')
assert(jointOpen.trafficLine=='pass' and not jointOpen.brakeDemandMps2)
local jointBlocked=jointPullOut(19,ahead({id=9,forward=15,longitudinal=17.25,lateral=-1.35,vel={x=10,y=0,z=0}}))
assert(jointBlocked.speedCap<30 and jointBlocked.trafficPaceSource=='following_gap'
  and jointBlocked.followingVehicleId==9)
local jointEmergency=jointPullOut(3)
assert(jointEmergency.speedCap<30 and jointEmergency.collisionVehicleId==8 and jointEmergency.brakeDemandMps2>0)
b.reset()
ego.speed,ego.vel.x,ego.pos.y,ego.vel.y=33.94,33.94,2.89,-.39
local passingRival=ahead({id=8,forward=7.55,longitudinal=9.80,lateral=-2.89,
  posMiddle={x=47.55,y=0,z=0},length=4.76,width=2.29,vel={x=27.96,y=.03,z=0}})
function surface.project(pos)
  local frame=surface.sampleAtStation(pos.x)
  frame.tangent={1,0,0}
  return frame
end
local settledPass={station=0,trackLength=1000,transition=28,initial=0,target=3,slope=0,commitment=8}
b.pass={id=8,phase='pass',path=settledPass}
b.pathCheckIn=.24
local steadyPass=b.update(surface,ego,{passingRival},jointOptions,.04,11)
assert(steadyPass.releasedFollowingVehicleId==8 and not steadyPass.brakeDemandMps2,
  'a small measured correction on a checked pass lane should not trigger full braking')
passingRival.hasVelocity=false
local missingVelocity=b.update(surface,ego,{passingRival},jointOptions,.04,11)
assert(missingVelocity.collisionVehicleId==8,
  'keep collision braking when the rival has no measured velocity')
passingRival.hasVelocity=true
passingRival.vel.y=.7
local movingIntoLane=b.update(surface,ego,{passingRival},jointOptions,.04,11)
assert(movingIntoLane.collisionVehicleId==8 and movingIntoLane.brakeDemandMps2>0,
  'retain emergency braking if the rival moves into the passing lane')
ego.speed,ego.vel.x,ego.pos.y,ego.vel.y=30,30,0,0
surface.project=nil
b.reset()
b.pass={id=8,phase='pass',path={station=0,trackLength=1000,transition=25,initial=0,target=.45,slope=0,commitment=8}}
out.activeBlocker=b.update(surface,ego,{departing,blocker},options,.04,10)
b.reset()
departing.forward,departing.longitudinal=1,3.25
b.pass={id=8,phase='pass',path={station=0,trackLength=1000,transition=25,initial=0,target=.45,slope=0,commitment=8}}
out.overlapTarget=b.update(surface,ego,{departing,blocker},options,.04,10)

b.reset()
ego.speed,ego.vel.x=20,20
local firstLead=ahead({id=8,forward=8.35,longitudinal=10.60,closing=0,vel={x=20,y=0,z=0}})
local secondLead=ahead({id=9,forward=8.85,longitudinal=11.10,lateral=2.15,closing=0,vel={x=20,y=0,z=0}})
local activePath={station=40,trackLength=1000,transition=35,initial=0,target=-2.65,slope=0,commitment=8}
b.pass={id=8,phase='pass',path=activePath}
b.pathCheckIn=.24
local twoLeads=b.update(surface,ego,{firstLead,secondLead},options,.04,10)
assert(twoLeads.followingVehicleId==9 and twoLeads.releasedFollowingVehicleId==8)
assert(twoLeads.speedCap==twoLeads.constraints[2].speedMps,
  'the pull-out allowance cannot exceed the nearby second car cap')
secondLead.forward,secondLead.longitudinal=7.85,10.10
local secondLimits=b.update(surface,ego,{firstLead,secondLead},options,.04,10)
assert(secondLimits.followingVehicleId==9 and secondLimits.speedCap==secondLimits.constraints[2].speedMps,
  'the active pass cannot loosen the cap of another car')

b.reset()
surface.reference.s=45
ego.speed,ego.vel.x,ego.pos.y=23,23,2.0
local beforeNarrowing=surface.sampleAtStation
function surface.sampleAtStation(station)
  local row=beforeNarrowing(station)
  if station>=65 then row.roadHigh=2.7 end
  return row
end
local movingLead=ahead({id=10,forward=45,longitudinal=47.25,lateral=-2,vel={x=20,y=0,z=0}})
b.pass={id=10,phase='pass',path={station=0,trackLength=1000,transition=30,initial=0,target=2.9,slope=0,commitment=10}}
out.narrowingRetreat=b.update(surface,ego,{movingLead},options,.04,10)

b.reset()
surface.sampleAtStation=beforeNarrowing
surface.reference.s=50
ego.speed,ego.vel.x,ego.pos.y=26,26,2.7
local equalLeader=ahead({id=10,forward=25,longitudinal=27.25,lateral=-2.7,vel={x=26,y=0,z=0}})
b.clock=2
b.pass={id=10,phase='pass',stalledSince=.4,path={station=0,trackLength=1000,
  transition=30,initial=0,target=2.7,slope=0,commitment=10}}
out.stalledRetreat=b.update(surface,ego,{equalLeader},options,.04,10)
assert(not b.passRetry,'a lost closing advantage must not back out of a committed pass')

b.reset()
local pathModule=require('gt3/raceSoloBattlePath')
local realCheck=pathModule.check
local laneBlocked=true
pathModule.check=function(s,path,...)
  if path.station==0 or (laneBlocked and path.target==0) then return nil,'traffic_clearance' end
  return realCheck(s,path,...)
end
ego.pos.y=2.5
b.pass={id=10,phase='pass',path={station=0,trackLength=1000,transition=30,
  initial=0,target=2.7,slope=0,commitment=10}}
out.blockedRetreat=b.update(surface,ego,{equalLeader},options,.04,10)
assert(out.blockedRetreat.holdingAbortLane and out.blockedRetreat.path.target>2)
assert(not out.blockedRetreat.pathBlock,'no extra pathBlock scrub on a checked held abort lane')
assert(out.blockedRetreat.speedCap==nil or out.blockedRetreat.speedCap<ego.speed,
  'no extra passSpeedLimit on a checked held abort lane')
laneBlocked=false
b.pathCheckIn=0
out.clearRetreat=b.update(surface,ego,{equalLeader},options,.04,10)
assert(not out.clearRetreat.holdingAbortLane and out.clearRetreat.path.target==0)
pathModule.check=realCheck

b.reset()
surface.reference.s=100
ego.speed,ego.vel.x,ego.vel.y,ego.pos.y=56,56,-3.4,-3.35
local distantLead=ahead({id=10,forward=34,longitudinal=36.25,lateral=3.35,vel={x=54,y=0,z=0}})
function surface.sampleAtStation(station)
  local row=beforeNarrowing(station)
  row.roadLow,row.roadHigh=-7,7
  return row
end
b.pass={id=10,phase='pass',path={station=0,trackLength=1000,transition=75,initial=0,
  target=-2.7,slope=0,commitment=10}}
out.divergingRetreat=b.update(surface,ego,{distantLead},options,.04,14)
surface.sampleAtStation=beforeNarrowing
b.reset()
b.pass={id=10,phase='pass',path={station=0,trackLength=1000,transition=75,initial=0,
  target=-2.7,slope=0,commitment=10}}
out.divergingNoReturn=b.update(surface,ego,{distantLead},options,.04,14)
ego.vel.y=0

b.reset()
surface.reference.s=50
ego.speed,ego.vel.x,ego.pos.y=30,30,2.3
b.pass={id=11,phase='pass',path={station=0,trackLength=1000,transition=30,initial=0,target=2.3,slope=0,commitment=11}}
b.pathCheckIn=.20
local adjacent=ahead({id=11,forward=15,longitudinal=17.25,lateral=-2.28,vel={x=24,y=0,z=0}})
out.settledPass=b.update(surface,ego,{adjacent},options,.04,10)
adjacent.vel.y=1.0
out.convergingLane=b.update(surface,ego,{adjacent},options,.04,10)
adjacent.vel.y,adjacent.vel.x,adjacent.forward,adjacent.longitudinal=0,6,5,7.25
out.settledEmergency=b.update(surface,ego,{adjacent},options,.04,10)

b.reset()
surface.project=function(pos)
  return {s=pos.x,tangent={1,0,0},lateral={0,1,0},preferred={pos.x,0,0}}
end
ego.pos.y=2.52
b.pass={id=11,phase='pass',path={station=0,trackLength=1000,transition=30,initial=0,target=2.52,slope=0,commitment=11}}
b.pathCheckIn=.24
adjacent.posMiddle={x=57.25,y=0,z=0}
adjacent.vel.x,adjacent.vel.y=15,.42
out.projectedClearPass=b.update(surface,ego,{adjacent},options,.04,10)
local stopped=ahead({id=17,forward=5,longitudinal=7.25,vel={x=0,y=0,z=0}})
out.projectedClearPassWithBlocker=b.update(surface,ego,{adjacent,stopped},options,.04,10)
adjacent.vel.y=.85
out.projectedConvergingPass=b.update(surface,ego,{adjacent},options,.04,10)
surface.project=nil

surface.sampleAtStation=beforeNarrowing
surface.reference.s=50
ego.speed,ego.vel.x,ego.pos.y=24,24,0
local slowLeader=ahead({id=13,forward=29,longitudinal=31.25,closing=0,vel={x=24,y=0,z=0}})
b.reset()
out.noPaceGain=b.update(surface,ego,{slowLeader},options,.04,10,{clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=45})
b.reset()
local nearLeader=ahead({id=13,forward=4.5,longitudinal=6.75,lateral=2,closing=0,vel={x=24,y=0,z=0}})
out.passFromSmallGain=b.update(surface,ego,{nearLeader},options,.04,10,{clearAirPaceMps=25.4,usableDriveMps2=3,passPreviewDistanceM=240})
b.reset()
out.passFromMatchedSpeed=b.update(surface,ego,{slowLeader},options,.04,10,{clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=240})
b.reset()
local pacedGrid={gt3SoloBattlePathEnabled=true,gt3ValidationPaceLimitMps=25}
local paceLimitedPass=b.update(surface,ego,{slowLeader},pacedGrid,.04,10,
  {clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=240})
assert(not paceLimitedPass.path and paceLimitedPass.departureForecast.clearAirPaceMps==25
  and paceLimitedPass.departureForecast.rejection=='insufficient_pass_distance',
  'a staged pace ceiling cannot create imaginary acceleration for a matched-speed pass')
b.reset()
function surface.sampleAtStation(station)
  local row=beforeNarrowing(station)
  if station>=130 then row.roadLow,row.roadHigh=-2.8,2.8 end
  return row
end
local laneTooShort=b.update(surface,ego,{slowLeader},options,.04,10,
  {clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=240})
assert(laneTooShort.departureForecast.requiredDistanceM>80 and not laneTooShort.path
  and laneTooShort.pathRejection=='road_clearance','a pull-out must fit until the forecast clears the opponent')
surface.sampleAtStation=beforeNarrowing
b.reset()
function surface.sampleAtStation(station)
  local row=beforeNarrowing(station)
  row.roadLow,row.roadHigh=-3.85,3.85
  return row
end
out.matchedWithTighterRoad=b.update(surface,ego,{slowLeader},options,.04,10,{clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=240})
surface.sampleAtStation=beforeNarrowing
b.reset()
local blockedOptions={gt3SoloBattlePathEnabled=true,gt3RacecraftLocalYellow=true}
out.matchedUnderYellow=b.update(surface,ego,{slowLeader},blockedOptions,.04,10,{clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=240})

b.reset()
surface.project=function(pos)
  return {s=pos.x,tangent={1,0,0},lateral={0,1,0},preferred={pos.x,0,0}}
end
local acceleratingLead=ahead({id=13,forward=29,longitudinal=31.25,closing=0,
  vel={x=24,y=0,z=0},posMiddle={x=79,y=0,z=0}})
b.clock=.2
b.opponentTracks[13]={station=78,speed=23.1,time=.2,acceleration=4}
out.matchedAcceleration=b.update(surface,ego,{acceleratingLead},options,.05,10,
  {clearAirPaceMps=40,usableDriveMps2=3,passPreviewDistanceM=240})
surface.project=nil

b.reset()
local freeLaneCar=ahead({id=14,forward=18,longitudinal=20.25,lateral=-2.45,closing=3,vel={x=21,y=0,z=0}})
local centerBlocker=ahead({id=15,forward=34,longitudinal=36.25,closing=3,vel={x=21,y=0,z=0}})
out.targetLaneBlocker=b.update(surface,ego,{freeLaneCar,centerBlocker},options,.04,10)

b.reset()
surface.reference.s=68
ego.speed,ego.vel.x,ego.pos.y=22,22,0
local overtaker=ahead({id=16,forward=49,longitudinal=51.25,closing=4,vel={x=18,y=0,z=0}})
b.cover={id=16,defending=true,mode='cover_merge',path={station=30,trackLength=1000,transition=25,
  initial=1.45,target=0,slope=0,commitment=16}}
out.armedSwitchback=b.update(surface,ego,{overtaker},options,.04,10)
b.switchback.age=7.99
out.expiredSwitchback=b.update(surface,ego,{overtaker},options,.04,10)

b.reset()
surface.reference.s=995
ego.pos.x=995
function surface.project(pos)
  return {s=pos.x,preferred={pos.x,0,0},lateral={0,1,0},tangent={1,0,0}}
end
local acrossFinish=ahead({id=17,forward=9,longitudinal=11.25,lateral=0,vel={x=10,y=0,z=0},
  pos={x=4,y=0,z=0}})
b.update(surface,ego,{acrossFinish},nil,.05,10)
assert(b.egoStation==995 and b.opponentTracks[17].station==1004)
surface.reference.s,ego.pos.x,acrossFinish.pos.x=2,2,12
b.update(surface,ego,{acrossFinish},nil,.05,10)
assert(b.egoStation==1002 and b.opponentTracks[17].station==1012)
b.update(surface,ego,{},nil,.61,10)
assert(b.opponentTracks[17]==nil)

b.reset()
surface.reference.s,ego.pos.x,ego.pos.y=50,50,0
ego.speed,ego.vel.x=22,22
local laterPass=ahead({id=16,forward=18,longitudinal=20.25,
  pos={x=68,y=0,z=0},vel={x=20,y=0,z=0}})
b.coveredOpponent=16
local late=b.update(surface,ego,{laterPass},nil,.05,10)
assert(late.switchbackOpponentId==16,'the same defensive rival can clear after the cover has ended')
b.switchback=nil
assert(b.update(surface,ego,{laterPass},nil,.05,10).switchbackOpponentId==nil,'a defense can arm only once')

b.reset()
surface.reference.s=50
ego.speed,ego.vel.x,ego.pos.y=28,28,0
local secondGearLeader=ahead({id=18,forward=20,longitudinal=22.25,closing=0,vel={x=28,y=0,z=0}})
out.secondGearPass=b.update(surface,ego,{secondGearLeader},options,.04,10,{clearAirPaceMps=55,usableDriveMps2=4,passPreviewDistanceM=240})
assert(out.secondGearPass.path and out.secondGearPass.path.commitment==18,
  'matched-pace trailing car commits to pass slow leader')
assert(out.secondGearPass.speedCap==nil or out.secondGearPass.speedCap>=28,
  'active pass pull-out does not brake below leader speed')

b.reset()
ego.speed,ego.vel.x,ego.pos.y=27,27,0
local slightPullAway=ahead({id=19,forward=20,longitudinal=22.25,closing=-1.0,vel={x=28,y=0,z=0}})
out.slightDipPass=b.update(surface,ego,{slightPullAway},options,.04,10,{clearAirPaceMps=55,usableDriveMps2=4,passPreviewDistanceM=240})
assert(out.slightDipPass.path and out.slightDipPass.path.commitment==19,
  'slight negative closing after braking does not block pass commitment')

b.reset()
surface.reference.s,ego.pos.x,ego.speed,ego.vel.x=40,40,70,70
local narrowsAfterLaneChange=false
function surface.sampleAtStation(station)
  local edge=narrowsAfterLaneChange and station>=200 and 2.7 or 5
  return {s=station,preferred={station,0,0},center={station,0,0},
    left={0,1,0},lateral={0,1,0},up={0,0,1},tangent={1,0,0},roadLow=-edge,roadHigh=edge,kL=0,kN=0}
end
function surface.forceBudget(speedSq,row) return 0,18,speedSq*row.kL,1.5 end
local fastLeader=ahead({id=21,forward=65,longitudinal=67.25,closing=10,vel={x=60,y=0,z=0}})
local racePace=b.update(surface,ego,{fastLeader},options,.04,10,{condition=1})
assert(racePace.path and racePace.path.transition==126,'commit at race pace with room to settle')
assert(racePace.releasedFollowingVehicleId==21 and racePace.speedCap==nil,
  'a committed pass releases its opponent before the lane change scrubs approach speed')
assert(math.abs(math.abs(racePace.path.target)-2.70)<1e-8,'prefer the wider clearance when the road can carry it')
b.reset()
local approachLeader=ahead({id=24,forward=80,longitudinal=82.25,closing=10,vel={x=60,y=0,z=0}})
local longApproach=b.update(surface,ego,{approachLeader},options,.04,10,{condition=1})
assert(longApproach.path and longApproach.path.commitment==24 and longApproach.releasedFollowingVehicleId==24,
  'plan the pass before the following cap has to slow a high-speed approach')
b.reset()
narrowsAfterLaneChange=true
local endsAtNarrowing=b.update(surface,ego,{fastLeader},options,.04,10,{condition=1})
assert(not endsAtNarrowing.path and endsAtNarrowing.pathRejection=='road_clearance',
  'reject a corridor that narrows before a race-speed pass can settle')

b.reset()
narrowsAfterLaneChange=false
ego.speed,ego.vel.x=28,28
local straightSample=surface.sampleAtStation
function surface.sampleAtStation(station)
  local row=straightSample(station)
  if station>=70 and station<110 then row.kL=station==90 and .012 or .006 end
  return row
end
local loadedPlanner=package.loaded['gt3/raceSoloPlanner']
local lateApexTime=6.038
package.loaded['gt3/raceSoloPlanner']={compareAtStation=function(_,_,_,_,_,path)
  if not path then return {seconds=5.955,exitSpeedMps=25.39} end
  if path.kind=='late_apex' then return {seconds=lateApexTime,exitSpeedMps=33.99} end
  return {seconds=6.116,exitSpeedMps=32.85}
end}
local cornerOptions={gt3SoloBattlePathEnabled=true,gt3SoloBattleCornerEnabled=true}
local slowCornerLeader=ahead({id=22,forward=28,longitudinal=30.25,closing=6,vel={x=22,y=0,z=0}})
local availablePace={clearAirPaceMps=27}
local losingMove=b.update(surface,ego,{slowCornerLeader},cornerOptions,.04,10,availablePace)
assert(losingMove.cornerDecision and not losingMove.path and losingMove.pathRejection=='slower_than_following',
  'a slower ordinary pass cannot make a slower late apex look like a gain')
b.reset()
lateApexTime=5.50
local winningMove=b.update(surface,ego,{slowCornerLeader},cornerOptions,.04,10,availablePace)
assert(winningMove.path and winningMove.path.kind=='late_apex','commit when the late apex beats following')

b.reset()
lateApexTime=6.038
local setupOptions={gt3SoloBattlePathEnabled=true,gt3SoloBattleCornerEnabled=true,gt3SoloBattleJointEnabled=true}
local equalCornerLeader=ahead({id=23,forward=14,longitudinal=16.25,closing=-.4,vel={x=28.4,y=0,z=0}})
pathModule.check=function() return 1.2 end
local exitMove=b.update(surface,ego,{equalCornerLeader},setupOptions,.04,10,availablePace)
assert(exitMove.path and exitMove.path.kind=='late_apex'
  and exitMove.path.prediction.exitSpeedMps>exitMove.path.referencePrediction.exitSpeedMps,
  'compare a checked setup line before a straight-line pass is forecast to complete')
pathModule.check=realCheck

b.reset()
surface.sampleAtStation=straightSample
surface.profile.driveCalibration={}
package.loaded['gt3/raceSoloPlanner']={passEntrySpeed=function(_,_,_,_,path)
  return path.transition>54 and 30 or 24
end}
local leftOnly={gt3SoloBattlePathEnabled=true,gt3ValidationPassSide=-1}
local approach={condition=1,clearAirPaceMps=40}
local avoidBrake=b.update(surface,ego,{slowCornerLeader},leftOnly,.04,10,approach)
assert(avoidBrake.path and avoidBrake.path.transition>54 and avoidBrake.pathCandidates[1].entrySpeedMps==30,
  'choose the checked longer path when the first path would introduce a brake pulse')
b.reset()
pathModule.check=function(_,path)
  if path.transition>54 then return nil,'traffic_clearance',nil,24 end
  return 1.2
end
local blockedRetry=b.update(surface,ego,{slowCornerLeader},leftOnly,.04,10,approach)
assert(not blockedRetry.path and blockedRetry.pathCandidates[1].rejection=='entry_speed_loss'
  and blockedRetry.pathCandidates[1].entryRetryRejection=='traffic_clearance',
  'discard a gentler pull-out when a second car blocks its extended trajectory')
pathModule.check=realCheck
local brakeZoneOptions={gt3SoloBattlePathEnabled=true,gt3SoloBattleJointEnabled=true,gt3ValidationPassSide=-1}
pathModule.check=function(_,_,_,_,_,_,_,allowSlow)
  if allowSlow then return 1.2,nil,26 end
  return nil,'transition_grip'
end
package.loaded['gt3/raceSoloPlanner']={passEntrySpeed=function() return 26 end}
b.reset()
local brakingForRoad=b.update(surface,ego,{slowCornerLeader},brakeZoneOptions,.04,10,{condition=1,clearAirPaceMps=26})
assert(brakingForRoad.path and brakingForRoad.pathSpeedLimit==26,
  'a checked pass can use the braking already needed for the road and carries its cap at commitment')
b.reset()
local brakingForPath=b.update(surface,ego,{slowCornerLeader},brakeZoneOptions,.04,10,{condition=1,clearAirPaceMps=27})
assert(not brakingForPath.path and brakingForPath.pathRejection=='entry_speed_loss',
  'reject a pass that needs substantially more braking than the road does')
pathModule.check=realCheck
package.loaded['gt3/raceSoloPlanner']=loadedPlanner

b.reset()
surface.profile.driveCalibration=nil
local previewOptions={gt3SoloBattlePathEnabled=true,gt3SoloBattleJointEnabled=true,gt3ValidationPassSide=1}
local previewLeader=ahead({id=31,forward=44,longitudinal=46.25,lateral=0,closing=6,vel={x=22,y=0,z=0}})
local previewBlocker=ahead({id=32,forward=44,longitudinal=46.25,lateral=2.95,closing=6,vel={x=22,y=0,z=0}})
pathModule.check=function(_,_,_,traffic,_,_,horizon)
  if #traffic==2 and horizon>70 then return nil,'traffic_clearance',nil,32 end
  return 1.2
end
local previewPace={clearAirPaceMps=60,usableDriveMps2=6}
local blockedAtOverlap=b.update(surface,ego,{previewLeader,previewBlocker},previewOptions,.04,10,previewPace)
assert(not blockedAtOverlap.path and blockedAtOverlap.pathCandidates[1].blockingVehicleId==32
  and blockedAtOverlap.pathCandidates[1].overlapPreviewM>70)
b.reset()
local openAtOverlap=b.update(surface,ego,{previewLeader},previewOptions,.04,10,previewPace)
assert(openAtOverlap.path and openAtOverlap.trafficLine=='pass')
pathModule.check=realCheck

b.reset()
local linkedSample=surface.sampleAtStation
function surface.sampleAtStation(station)
  local row=linkedSample(station)
  if station>=surface.reference.s+20 and station<=surface.reference.s+145 then row.kL=.006 end
  return row
end
local linkedHorizon
pathModule.check=function(_,_,_,_,_,_,horizon)
  if horizon>150 then linkedHorizon=horizon;return nil,'road_clearance' end
  return 1.2
end
previewOptions.gt3SoloBattleCornerEnabled=true
local linkedAbort=b.update(surface,ego,{previewLeader},previewOptions,.04,10,previewPace)
assert(not linkedAbort.path and linkedAbort.pathRejection=='road_clearance' and linkedHorizon>=165,
  'check the lane through the linked exit before starting a passing move')
surface.sampleAtStation=linkedSample
pathModule.check=realCheck

b.reset()
ego.speed,ego.vel.x,ego.pos.y=50,50,-2.65
function surface.project(pos)
  return {s=pos.x,preferred={pos.x,0,0},lateral={0,1,0},tangent={1,0,0}}
end
local pulsingLead=ahead({id=23,forward=40,longitudinal=40.25,closing=20.5,
  posMiddle={x=78,y=0,z=0},vel={x=29.5,y=-1.46,z=0}})
b.pass={id=23,phase='pass',path={station=0,trackLength=1000,transition=30,initial=0,target=-2.72,slope=0,commitment=23}}
b.pathCheckIn=.24
local projectedConvergence=b.update(surface,ego,{pulsingLead},options,.04,10)
assert(projectedConvergence.releasedFollowingVehicleId==23 and projectedConvergence.speedCap==nil
  and not projectedConvergence.collisionVehicleId,
  'release the committed opponent immediately so the approach speed carries into the checked path')
pulsingLead.forward,pulsingLead.longitudinal,pulsingLead.posMiddle.x=12,14.25,52
local closingEmergency=b.update(surface,ego,{pulsingLead},options,.04,10)
assert(not closingEmergency.holdingApproachSpeedForVehicleId and closingEmergency.collisionVehicleId==23,
  'closer convergence keeps the emergency brake active')

b.reset()
ego.speed,ego.vel.x,ego.pos.y=24,24,0
local nearLane=ahead({id=33,forward=14,longitudinal=16.25,lateral=2.5,closing=16,
  posMiddle={x=54,y=2.5,z=0},vel={x=8,y=-.31,z=0}})
local jointFollow={gt3SoloBattlePathEnabled=true,gt3SoloBattleJointEnabled=true,gt3SoloBattleFollowOnly=true}
local adjacent=b.update(surface,ego,{nearLane},jointFollow,.04,10)
assert(adjacent.followingVehicleId==33 and not adjacent.brakeDemandMps2,
  'retain ordinary protection but avoid emergency braking for a separate adjacent footprint')
nearLane.vel.y=-.50
local intersecting=b.update(surface,ego,{nearLane},jointFollow,.04,10)
assert(intersecting.collisionVehicleId==33 and intersecting.brakeDemandMps2>0,
  'retain emergency braking as the body sweep approaches the adjacent vehicle')

b.reset()
ego.speed,ego.vel.x=12,12
nearLane.forward,nearLane.longitudinal,nearLane.posMiddle.x=4.5,6.75,44.5
nearLane.vel.y=-.30
local shortAdjacent=b.update(surface,ego,{nearLane},jointFollow,.04,10)
assert(shortAdjacent.followingGap<2.5 and not shortAdjacent.brakeDemandMps2,
  'a short longitudinal gap alone does not trigger emergency braking across a verified side gap')
nearLane.vel.y=-.50
local shortCrossing=b.update(surface,ego,{nearLane},jointFollow,.04,10)
assert(shortCrossing.collisionVehicleId==33 and shortCrossing.brakeDemandMps2>0,
  'keep emergency braking for a short gap when side clearance is closing')

b.reset()
nearLane.forward,nearLane.longitudinal,nearLane.posMiddle.x=.75,3,40.75
nearLane.posMiddle.y,nearLane.vel.y=2.34,0
local clearOverlap=b.update(surface,ego,{nearLane},jointFollow,.04,10)
assert(clearOverlap.followingGap<0 and not clearOverlap.brakeDemandMps2,
  'use the surveyed side gap even when the bodies overlap longitudinally')
b.reset()
local separated=b.update(surface,ego,{nearLane},jointOptions,.04,10,nil,true)
assert(separated.mode=='hold_lane' and separated.releasedFollowingVehicleId==nearLane.id and not separated.speedCap,
  'two cars holding separate lanes can race side by side without a following cap')
local inLane=ahead({id=34,forward=8,longitudinal=10.25,lateral=0,
  posMiddle={x=48,y=0,z=0},vel={x=6,y=0,z=0}})
local boxed=b.update(surface,ego,{nearLane,inLane},jointOptions,.04,10,nil,true)
assert(boxed.followingVehicleId==inLane.id and boxed.speedCap<ego.speed,
  'a car still in the driven lane keeps its own cap')
nearLane.vel.y=-1
local unsafeOverlap=b.update(surface,ego,{nearLane},jointFollow,.04,10)
assert(unsafeOverlap.collisionVehicleId==33 and unsafeOverlap.brakeDemandMps2>0,
  'retain emergency braking when an overlapping car is converging laterally')

-- Reported from a three-car race: a rival drew alongside, laterally clear and
-- already faster, and the car being overtaken braked so hard that the place
-- was handed over. Neither the gap law nor the stop branch may touch it.
b.reset()
local savedSpeed,savedVelX=ego.speed,ego.vel.x
ego.speed,ego.vel.x=62,62
local clearFaster=ahead({id=41,forward=-.57,longitudinal=-.57,lateral=-2.59,
  bodyLength=4.5,width=2.245,closing=-1.9,vel={x=64.6,y=0,z=0}})
local handedOver=b.update(surface,ego,{clearFaster},jointOptions,.04,10)
assert(not handedOver.brakeDemandMps2,
  'no brake demand for a laterally clear rival alongside that is already faster')
assert(not handedOver.speedCap or handedOver.speedCap>=ego.speed,
  'no pace cut for a laterally clear rival alongside')
ego.speed,ego.vel.x=savedSpeed,savedVelX
nearLane.posMiddle.y=2.5

b.reset()
ego.speed,ego.vel.x=23,23
nearLane.forward,nearLane.longitudinal,nearLane.posMiddle.x=10,12.25,50
nearLane.vel.x,nearLane.vel.y=23.2,-.32
local sidePartner=ahead({id=37,forward=0,longitudinal=-.5,lateral=2.5,vel={x=30,y=0,z=0}})
local openSide=true
pathModule.check=function(_,candidate,_,traffic)
  assert(candidate.target<0 and #traffic==2,'check the available lane against every nearby footprint')
  if openSide then return .6 end
  return nil,'traffic_clearance'
end
local spaced=b.update(surface,ego,{nearLane,sidePartner},jointOptions,.04,10,{condition=1})
assert(spaced.mode=='hold_lane' and spaced.path.target<0,
  'preserve door-to-door clearance by moving into the available portion of the current lane')
b.reset()
openSide=false
local boxedIn=b.update(surface,ego,{nearLane,sidePartner},jointOptions,.04,10,{condition=1})
assert(boxedIn.mode=='hold_lane' and not boxedIn.path,
  'keep the lane when the spacing move would interfere with traffic')

b.reset()
ego.pos.y=2.4
local beforeNarrowing=surface.sampleAtStation
function surface.sampleAtStation(station)
  local row=beforeNarrowing(station)
  row.roadHigh=3.9
  return row
end
pathModule.check=function(_,candidate,_,traffic)
  assert(candidate.overlapAdjustment=='road_margin' and #traffic==1)
  return .5
end
local insideRoom=b.update(surface,ego,{sidePartner},jointOptions,.04,10,{condition=1})
assert(insideRoom.path and math.abs(insideRoom.path.target-1.95)<.001,
  'move into verified room toward center before the outside narrows')
b.reset()
pathModule.check=function() return nil,'traffic_clearance' end
local noInsideRoom=b.update(surface,ego,{sidePartner},jointOptions,.04,10,{condition=1})
assert(not noInsideRoom.path and noInsideRoom.mode=='hold_lane',
  'keep both lanes when the rival prevents an inward adjustment')
surface.sampleAtStation=beforeNarrowing
pathModule.check=realCheck

b.reset()
ego.speed,ego.vel.x=50,50
local openingPath={station=17,trackLength=1000,transition=63,initial=0,target=-2.92,slope=0,commitment=23}
ego.pos.y=pathModule.offsetAt(openingPath,23)
ego.vel.y=-2.5
pulsingLead.forward,pulsingLead.longitudinal,pulsingLead.posMiddle.x,pulsingLead.vel.y=34,36.25,74,0
b.pass={id=23,phase='pass',path=openingPath}
b.pathCheckIn=.24
local stillOpening=b.update(surface,ego,{pulsingLead},options,.04,10)
assert(stillOpening.constraints[1].reactionSideClearanceM<-.10 and stillOpening.releasedFollowingVehicleId==23
  and stillOpening.speedCap==nil and not stillOpening.collisionVehicleId,
  'release the named constraint during a verified pull-out instead of braking for the lane change')
ego.vel.y=0

b.reset()
surface.project=nil
surface.profile.driveCalibration=nil
ego.speed,ego.vel.x,ego.pos.y=28,28,.50
local firstOpening=ahead({id=25,forward=38,longitudinal=40.25,lateral=.50,closing=6,vel={x=22,y=0,z=0}})
local closesOpening=ahead({id=26,forward=36,longitudinal=38.25,lateral=-2.3,closing=3,vel={x=25,y=0,z=0}})
local oldPassPath={station=0,trackLength=1000,transition=80,initial=0,target=2.65,slope=0,commitment=25}
local oppositeBlocked=false
local checkedAlternatives=0
pathModule.check=function(_,path,_,traffic)
  if path==oldPassPath then return nil,'traffic_clearance',nil,26 end
  if path.target<-.25 then
    assert(path.initial==.50 and #traffic==2,'check from the measured pose against both cars')
    checkedAlternatives=checkedAlternatives+1
    if oppositeBlocked then return nil,'traffic_clearance',nil,26 end
  end
  return 1.2
end
b.pass={id=25,phase='pass',path=oldPassPath}
local crossover=b.update(surface,ego,{firstOpening,closesOpening},options,.04,10,{condition=1})
assert(crossover.replannedPassFromVehicleId==25 and crossover.passPhase=='pass' and crossover.path.target<0,
  'use the checked opposite side without returning behind the same leader first')
b.reset()
b.pass={id=25,phase='pass',path=oldPassPath}
oppositeBlocked=true
local bothBlocked=b.update(surface,ego,{firstOpening,closesOpening},options,.04,10,{condition=1})
assert(bothBlocked.passPhase=='abort' and bothBlocked.path.target==0 and not bothBlocked.replannedPassFromVehicleId,
  'return safely when neither path can fit')
assert(checkedAlternatives>=2)
b.reset()
oldPassPath.target=2.35
b.pass={id=25,phase='pass',path=oldPassPath}
local staysOut=b.update(surface,ego,{firstOpening,closesOpening},options,.04,10,{condition=1})
assert(staysOut.replannedPassFromVehicleId==25 and staysOut.passPhase=='pass'
  and staysOut.path.target>=oldPassPath.target+.25 and staysOut.path.commitment==25,
  'keep attacking on the same side when a checked wider line is open and the crossover is blocked')
b.reset()
ego.speed,ego.vel.x,ego.pos.y=55,55,2.35
firstOpening.lateral,firstOpening.vel.x=2.35,48
pathModule.check=function(_,path)
  if path==oldPassPath then return nil,'traffic_clearance',nil,25 end
  if path.target>2.35 and path.transition<ego.speed*1.8 then return .5 end
  return nil,'traffic_clearance',nil,25
end
b.pass={id=25,phase='pass',path=oldPassPath}
local quickerCorrection=b.update(surface,ego,{firstOpening},options,.04,10,{condition=1})
assert(quickerCorrection.passPhase=='pass' and quickerCorrection.replannedPassFromVehicleId==25,
  'check a quicker correction when a long pull-out cannot reach the remaining same-side room')
b.reset()
ego.speed,ego.vel.x,firstOpening.vel.x=28,28,22
ego.pos.y,ego.id=0,40
firstOpening.lateral=0
local concurrent=ahead({id=30,forward=-2.45,longitudinal=-.2,lateral=-3.15,closing=0,vel={x=28,y=0,z=0}})
pathModule.check=function() return 1 end
local sharedOpening=b.update(surface,ego,{firstOpening,concurrent},options,.04,10,{condition=1})
assert(sharedOpening.path and sharedOpening.path.target<0
  and sharedOpening.pathCandidates[2].rejection=='contested_opening'
  and sharedOpening.pathCandidates[2].blockingVehicleId==30,
  'a level attacker has priority on its side while the other car can use the opposite opening')
ego.id=nil
pathModule.check=realCheck

local driverProfiles=require('gt3/raceSoloPlanner').driverProfiles
local attacker={driver=driverProfiles['fast-corner-reserve']}
local conservativeDriver={driver=driverProfiles['earlier-braking']}
local fartherLead=ahead({id=27,forward=75,longitudinal=77.25,closing=9,vel={x=19,y=0,z=0}})
ego.pos.y=0
b.reset()
local earlyAttack=b.update(surface,ego,{fartherLead},options,.04,10,attacker)
b.reset()
local waitingAttack=b.update(surface,ego,{fartherLead},options,.04,10,conservativeDriver)
assert(earlyAttack.passPhase=='pass' and waitingAttack.path,
  'once a lane is feasible, do not keep waiting just because the opening is already in range')

b.reset()
b.pathCheckIn=.20
surface.reference.junction=true
local beforeExit=b.update(surface,ego,{fartherLead},options,.04,10,attacker)
assert(not beforeExit.path and beforeExit.pathRejection=='surface','keep the lane while the road is unverified')
surface.reference.junction=false
local justPastExit=b.update(surface,ego,{fartherLead},options,.04,10,attacker)
assert(justPastExit.passPhase=='pass','check the lane on the first clear frame when the chaser has a run')

function surface.sampleAtStation(station)
  local row=straightSample(station)
  if station>=70 and station<100 then row.kL=.006 end
  return row
end
local approachingRival=ahead({id=28,forward=-41.25,longitudinal=-39,closing=10,threat=0,vel={x=38,y=0,z=0}})
b.reset()
local earlyCover=b.update(surface,ego,{approachingRival},options,.04,10,attacker)
b.reset()
local waitingCover=b.update(surface,ego,{approachingRival},options,.04,10,conservativeDriver)
assert(earlyCover.coverPhase=='defend' and earlyCover.path.target==1.60 and not waitingCover.path,
  'an early defender takes a checked inside line while the patient driver holds line')

b.reset()
pathModule.check=function(_,path,_,_,_,_,_,_,condition)
  assert(path.gripLimited and condition==.90)
  if math.abs(path.target)>1.3 then return nil,'road_clearance' end
  return .49
end
local narrowedCover=b.update(surface,ego,{approachingRival},options,.04,10,{condition=.90,driver=attacker.driver})
assert(narrowedCover.coverPhase=='defend' and math.abs(narrowedCover.path.target-1.20)<1e-8,
  'use a smaller defensive move only when it clears the modeled road and grip checks')
pathModule.check=realCheck

b.reset()
ego.pos.y=-2.65
local narrowingRival=ahead({id=29,forward=1,longitudinal=3.25,lateral=-2.65,closing=4,vel={x=24,y=0,z=0}})
local overlapPath={station=0,trackLength=1000,transition=30,initial=0,target=-2.65,slope=0,commitment=29}
local nearbyRoadClear=true
pathModule.check=function(_,path,_,_,_,_,horizon)
  assert(path==overlapPath)
  if nearbyRoadClear and horizon<=20 then return 1 end
  return nil,'road_clearance'
end
b.pass={id=29,phase='pass',path=overlapPath}
local distantNarrowing=b.update(surface,ego,{narrowingRival},options,.04,10)
assert(distantNarrowing.passPhase=='pass' and distantNarrowing.pathSpeedLimit==26.7,
  'ease off in a checked alongside lane when the narrowing is farther ahead')
b.reset()
b.pass={id=29,phase='pass',path=overlapPath}
nearbyRoadClear=false
local immediateNarrowing=b.update(surface,ego,{narrowingRival},options,.04,10)
assert(immediateNarrowing.pathSpeedLimit==22.5,'retain the stronger reduction when the nearby lane also fails')
pathModule.check=realCheck

b.reset()
ego.speed,ego.vel.x,ego.pos.y=70,70,-2.65
local wideRival=ahead({id=39,forward=1,longitudinal=3.25,lateral=-4.25,closing=0,vel={x=70,y=0,z=0}})
local widePass={station=0,trackLength=1000,transition=20,initial=0,target=-2.65,slope=0,commitment=39,joint=true}
b.pass={id=39,phase='pass',path=widePass}
pathModule.check=function(_,path,_,_,_,_,horizon)
  if path==widePass and horizon>100 then return nil,'road_clearance' end
  return .6
end
local adjustPass=b.update(surface,ego,{wideRival},jointOptions,.27,10,{condition=1})
assert(adjustPass.passPhase=='pass' and adjustPass.path.passLaneAdjustment=='narrowing'
  and math.abs(adjustPass.path.target+2.2)<.001 and not adjustPass.pathSpeedLimit,
  'keep the pass at pace by using verified space on the same side of the rival')
b.reset()
b.pass={id=39,phase='pass',path=widePass}
local longSample=surface.sampleAtStation
function surface.sampleAtStation(station)
  local row=longSample(station)
  if station>surface.reference.s+285 then row.roadLow=-3.8 end
  return row
end
local narrowedPreview
pathModule.check=function(_,path,_,_,_,_,horizon)
  if path~=widePass then narrowedPreview=horizon end
  return .6
end
local earlyInset=b.update(surface,ego,{wideRival},jointOptions,.27,10,{condition=1})
assert(earlyInset.path.passLaneAdjustment=='narrowing' and narrowedPreview>=320,
  'take the checked inside part of the lane before the near road preview reaches the narrowing')
surface.sampleAtStation=longSample
b.reset()
wideRival.lateral=-2.65
b.pass={id=39,phase='pass',path=widePass}
local noSpace=b.update(surface,ego,{wideRival},jointOptions,.27,10,{condition=1})
assert(noSpace.path==widePass and not noSpace.pathSpeedLimit,
  'continue the locally safe lane when the rival occupies the potential inward adjustment')
b.reset()
wideRival.lateral=-3.15
b.pass={id=39,phase='pass',path=widePass}
local tightTrackingRoom=b.update(surface,ego,{wideRival},jointOptions,.27,10,{condition=1})
assert(tightTrackingRoom.path==widePass and not tightTrackingRoom.pathSpeedLimit,
  'keep the settled lane if an inward correction would consume the tracking reserve')
pathModule.check=realCheck

b.reset()
ego.pos.y=-1.53
function surface.project(pos)
  return {s=pos.x,preferred={pos.x,0,0},lateral={0,1,0},tangent={1,0,0}}
end
local convergingRival=ahead({id=40,forward=3,longitudinal=5.25,lateral=-2.55,
  posMiddle={x=surface.reference.s+3,y=1.02,z=0},vel={x=69,y=-.4,z=0}})
local settledOverlap={station=(surface.reference.s-40)%1000,trackLength=1000,
  transition=20,initial=-1.53,target=-1.53,slope=0,commitment=40,joint=true}
b.pass={id=40,phase='pass',path=settledOverlap}
pathModule.check=function() return .6 end
local separateLanes=b.update(surface,ego,{convergingRival},jointOptions,.27,10,{condition=1})
assert(separateLanes.path and separateLanes.path.passLaneAdjustment=='side_clearance'
  and separateLanes.path.target<settledOverlap.target,
  'check an outward adjustment when the rival starts coming across during overlap')
surface.project=nil
pathModule.check=realCheck

b.reset()
ego.pos.y=-2.65
ego.speed,ego.vel.x=70,70
local fastRival=ahead({id=34,forward=30,longitudinal=32.25,lateral=-2.65,closing=6,vel={x=64,y=0,z=0}})
local fastPath={station=0,trackLength=1000,transition=30,initial=0,target=-2.65,slope=0,commitment=34,joint=true}
b.pass={id=34,phase='pass',path=fastPath}
pathModule.check=function(_,path,_,cars,_,_,horizon)
  if path==fastPath and horizon>150 then
    assert(#cars==0,'the far check detects road limitations')
    return nil,'road_clearance'
  end
  return 1
end
local earlyRetreat=b.update(surface,ego,{fastRival},jointOptions,.04,10)
assert(earlyRetreat.passPhase=='abort' and earlyRetreat.path.target==0 and earlyRetreat.path.transition>130,
  'start a longer return before the usual race-speed preview reaches the narrowing')
pathModule.check=realCheck

b.reset()
ego.speed,ego.vel.x,ego.pos.y=40,40,-2.65
surface.profile.driveCalibration={}
local clearedRival=ahead({id=35,forward=-17,longitudinal=-14.75,lateral=-2.65,vel={x=35,y=0,z=0}})
local settledPass={station=0,trackLength=1000,transition=20,initial=0,target=-2.65,slope=0,commitment=35}
b.pass={id=35,phase='pass',path=settledPass}
pathModule.check=function() return 1 end
local mergeEntrySpeed=36
package.loaded['gt3/raceSoloPlanner']={passEntrySpeed=function(_,_,_,_,candidate)
  return candidate==settledPass and 48 or mergeEntrySpeed
end}
local keepPassingLane=b.update(surface,ego,{clearedRival},options,.27,10,{condition=1})
assert(keepPassingLane.path==settledPass and keepPassingLane.passPhase=='pass',
  'defer a discretionary return that would require braking on an otherwise clear straight')
mergeEntrySpeed=40
local pacedMerge=b.update(surface,ego,{clearedRival},options,.27,10,{condition=1})
assert(pacedMerge.passPhase=='merge' and pacedMerge.path.target==0,
  'merge when the return can hold the existing pace')
surface.profile.driveCalibration=nil
package.loaded['gt3/raceSoloPlanner']=loadedPlanner
pathModule.check=realCheck

b.reset()
ego.speed,ego.vel.x,ego.pos.y=30,30,1.5
b.overlapLane=1.5
local canMerge=false
pathModule.check=function()
  if canMerge then return .5 end
  return nil,'traffic_clearance'
end
local waitingForMerge=b.update(surface,ego,{},jointOptions,.04,10)
assert(waitingForMerge.mode=='hold_lane' and not waitingForMerge.path and b.overlapLane==1.5,
  'keep the occupied lane while the return to the preferred line is blocked')
canMerge=true
local checkedLaneReturn=b.update(surface,ego,{},jointOptions,.26,10)
assert(checkedLaneReturn.path and checkedLaneReturn.path.target==0 and checkedLaneReturn.mode=='hold_lane',
  'return only after the projected merge clears traffic')
pathModule.check=realCheck

return out
""")


def check(name, mode, offset=None, cap=None, offset_gt=None, offset_lt=None):
    row = results[name]
    assert row["mode"] == mode, (name, row)
    if offset is not None:
        assert abs(row["offsetM"] - offset) < 1e-9, (name, row)
    if cap is not None:
        assert row["speedCap"] == cap, (name, row)
    if offset_gt is not None:
        assert row["offsetM"] > offset_gt, (name, row)
    if offset_lt is not None:
        assert row["offsetM"] < offset_lt, (name, row)


check("clear", "clear", offset=0)
check("follow", "follow", offset=0)
check("attack", "attack")
assert results["attack"]["speedCap"] > 35
assert abs(results["attack"]["offsetM"]) > 0.5, results["attack"]
assert abs(results["attack"]["offsetM"]) <= 3.0, results["attack"]
check("narrow", "follow", offset=0)
check("alongside", "hold_lane", offset=0)
assert results["alongside"]["speedCap"] is None, results["alongside"]
check("far", "clear")
check("defend", "defend", offset_gt=0.3)
check("committed", "attack", offset_gt=0.5)
assert results["committedFirst"] > 0.5, results["committedFirst"]
check("roomSwitch", "attack", offset_lt=-0.3)
assert results["blocked"]["followingVehicleId"] == 3
assert results["blocked"]["collisionVehicleId"] == 3
assert results["otherCarStillLimits"]["followingVehicleId"] == 4
assert results["stackedRoad"]["speedCap"] is None
assert results["hold"]["stopHold"] and results["hold"]["speedCap"] == 0
assert results["releasePending"]["speedCap"] == 0
assert results["released"]["speedCap"] > 0 and not results["released"]["stopHold"]
assert results["aroundBend"]["followingVehicleId"] == 5
assert results["openingLane"]["releasedFollowingVehicleId"] == 6
assert results["openingLane"]["followingVehicleId"] == 7
assert results["openingWithBlocker"]["collisionVehicleId"] == 7
assert results["yellow"]["raceFlag"] == 'local_yellow' and results["yellow"]["speedCap"] == 24
assert abs(results["yellowApproach"]["speedCap"]**2 - (24**2 + 12*100)) < 1e-6
assert results["blue"]["raceFlag"] == 'blue' and results["blue"]["path"] is None
assert results["earlyDefense"]["rearThreatDistanceM"] == 19

assert results["activeBlocker"]["path"]["commitment"] == 9
assert results["overlapTarget"]["path"]["commitment"] == 8

assert results["narrowingRetreat"]["passPhase"] == "abort"
assert results["narrowingRetreat"]["path"]["target"] == 0
assert results["narrowingRetreat"]["followingVehicleId"] == 10
assert results["stalledRetreat"]["passPhase"] == "pass"
assert results["stalledRetreat"]["pathRejection"] != "lost_closing_advantage"
assert results["divergingRetreat"]["passPhase"] == "abort"
assert results["divergingRetreat"]["pathRejection"] == "path_tracking"
assert results["divergingNoReturn"]["pathBlock"] == "path_tracking"
assert results["divergingNoReturn"]["pathSpeedLimit"] < 56

assert results["settledPass"]["releasedFollowingVehicleId"] == 11
assert results["settledPass"]["speedCap"] is None
assert results["convergingLane"]["releasedFollowingVehicleId"] == 11
assert results["convergingLane"]["speedCap"] is None
assert results["settledEmergency"]["releasedFollowingVehicleId"] == 11
assert results["settledEmergency"]["collisionVehicleId"] == 11
assert results["projectedClearPass"]["releasedFollowingVehicleId"] == 11
assert results["projectedClearPass"]["collisionVehicleId"] is None
assert results["projectedClearPassWithBlocker"]["collisionVehicleId"] == 17
assert results["projectedConvergingPass"]["collisionVehicleId"] == 11

assert results["noPaceGain"]["path"] is None
assert results["passFromSmallGain"]["path"]["commitment"] == 13
assert results["passFromMatchedSpeed"]["path"]["commitment"] == 13
assert results["matchedAcceleration"]["path"] is None
assert results["matchedAcceleration"]["departureForecast"]["rejection"] == "insufficient_pass_distance"
assert abs(results["passFromMatchedSpeed"]["path"]["target"]) == 2.75
assert abs(results["matchedWithTighterRoad"]["path"]["target"]) == 2.48
assert results["matchedUnderYellow"]["path"] is None

assert results["targetLaneBlocker"]["path"]["commitment"] == 15

assert results["armedSwitchback"]["switchbackOpponentId"] == 16
assert results["expiredSwitchback"]["switchbackOpponentId"] is None

lua.execute(r"""
local paths=require('gt3/raceSoloBattlePath')
local track={profile={lengthM=1000}}
function track.sampleAtStation(s)
  local x=(s+500)%1000-500
  return {s=s%1000,preferred={x,0,0},center={x,0,0},left={0,1,0},lateral={0,1,0},up={0,0,1},
    roadLow=-5,roadHigh=5,kL=0,kN=0}
end
local ego={speed=18,width=2.2,length=4.7}
local footprint={profile={lengthM=1000,steeringCalibration={frontReferenceToRearAxleM=3.77}}}
local roadWidth,yawSide=1.43,0
function footprint.sampleAtStation(station)
  local row=track.sampleAtStation(station)
  row.roadLow,row.roadHigh=-roadWidth,roadWidth
  return row
end
function footprint.frontBodyFrame()
  local forward=math.sqrt(1-yawSide^2)
  return {forward,yawSide,0},{yawSide,-forward,0}
end
local bodyPath=paths.build(footprint,footprint.sampleAtStation(50),0,0,0,ego.speed,4)
assert(paths.check(footprint,bodyPath,ego,{},10),'room for the ordinary path on a straight')
bodyPath.kind='late_apex'
assert(paths.check(footprint,bodyPath,ego,{},10),
  'a corner tactic may use the last of the road that a settled lane leaves spare')
roadWidth=1.25
local _,tightCorner=paths.check(footprint,bodyPath,ego,{},10)
assert(tightCorner=='road_clearance','a corner tactic still keeps the body inside the road')
roadWidth=1.43
bodyPath.kind=nil
roadWidth,yawSide=1.75,.20
local _,rearOutside=paths.check(footprint,bodyPath,ego,{},10)
assert(rearOutside=='road_clearance','sample the full rear reach of the front-referenced body')

local reference=track.sampleAtStation(985)
local leader={forward=39,offset=0,speed=3,lateralSpeed=0,halfWidth=1.1,halfLength=2.35}
local left=paths.build(track,reference,0,2.9,0,ego.speed,3)
local right=paths.build(track,reference,0,-2.9,0,ego.speed,3)
local outsideTracking=paths.build(track,reference,0,3.2,0,ego.speed,3)
local _,outsideReason=paths.check(track,outsideTracking,ego,{},10)
assert(outsideReason=='unreachable_offset','wide pavement does not defeat the tracked offset limit')
assert(paths.advance(left,5)==20 and paths.advance(left,980)==-5)
assert(paths.offsetAt(left,0)==0 and paths.offsetAt(left,90)==2.9)
assert(paths.check(track,left,ego,{leader},10) and paths.check(track,right,ego,{leader},10))
outsideTracking.offsetLimit=paths.RACE_OFFSET
assert(paths.check(track,outsideTracking,ego,{},10),
  'a race pass can use more width when its complete footprint fits the surveyed road')
local faster={speed=34,width=2.2,length=4.7}
local feasible,_,curvatureLimit=paths.check(track,left,faster,{},10,0,30,true)
assert(feasible and curvatureLimit and curvatureLimit<faster.speed,
  'a committed path receives a speed limit when the same transition tightens at higher speed')
function track.forceBudget(speedSq,row)
  return 0,9.80665,speedSq*row.kL,1.6*row.conditionScale
end
assert(not paths.check(track,left,ego,{leader},.5))
assert(paths.check(track,left,ego,{leader},.5,nil,nil,false,1),
  'lateral force budget stays available when remaining longitudinal braking is low')
local _,rejection=paths.check(track,left,ego,{},10,nil,nil,false,.10)
assert(rejection=='transition_grip','loss of tire grip blocks a new commitment')
local safeGrip,_,gripLimit=paths.check(track,left,ego,{},10,0,30,true,.10)
assert(safeGrip and gripLimit and gripLimit<ego.speed,
  'an existing commitment receives a reduced cap when the tires lose grip')
local matching={id=14,forward=10,offset=0,speed=18,lateralSpeed=0,halfWidth=1.1,halfLength=2.35}
assert(paths.check(track,left,ego,{matching},10), 'constant speeds leave the gap open')
local _,earlyOverlap,_,matchingObstacle=paths.check(track,left,ego,{matching},10,nil,nil,false,nil,
  {speed=36,acceleration=7})
assert(earlyOverlap=='traffic_clearance' and matchingObstacle==14,
  'pulling out from equal pace checks for earlier overlap under acceleration')
local crossing={id=12,forward=48,offset=3,speed=2,lateralSpeed=0,halfWidth=1.1,halfLength=2.35}
assert(not paths.check(track,left,ego,{leader,crossing},10))
local _,occupied,_,blockedBy=paths.check(track,left,ego,{leader,crossing},10,nil,nil,false,1)
assert(occupied=='traffic_clearance' and blockedBy==12, 'the check identifies which car occupies the opening')
assert(paths.check(track,right,ego,{leader,crossing},10))
local sample=track.sampleAtStation
local junctionMargin,junctionCurve=5,0
function track.sampleAtStation(s)
  local row=sample(s)
  row.tangent={1,0,0}
  row.junction=s>=150 and s<=175
  if row.junction then row.kL=junctionCurve end
  row.roadHigh=row.junction and 12 or junctionMargin
  return row
end
local junctionPath=paths.build(track,track.sampleAtStation(50),0,2.9,0,ego.speed,3)
junctionPath.settledJunction=true
assert(paths.check(track,junctionPath,ego,{},10,100,35,true),
  'a settled commitment can use the verified road width through a short straight junction')
local throughJunction=paths.build(track,track.sampleAtStation(135),0,2.9,0,ego.speed,3)
local _,unverified=paths.check(track,throughJunction,ego,{},10,0,55,true,1)
assert(unverified=='surface','an ordinary lane change still needs verified junction width')
throughJunction.verifiedStraightJunctions=true
assert(paths.check(track,throughJunction,ego,{},10,0,55,true,1),
  'a checked lane change can use the width shared by both sides of a short straight junction')
junctionCurve=.004
local _,curvedJunction=paths.check(track,throughJunction,ego,{},10,0,55,true,1)
assert(curvedJunction=='surface','do not infer junction width through a turn')
junctionCurve=0
junctionMargin=4.2
local _,junctionRejection=paths.check(track,junctionPath,ego,{},10,100,10,true)
assert(junctionRejection=='road_clearance','the junction cannot borrow width from the intersecting road')
junctionPath.recovery=true
local _,junctionMerge=paths.check(track,junctionPath,ego,{},10,100,10,true)
assert(junctionMerge=='surface','a merge needs verified samples through the whole lateral transition')
track.sampleAtStation=sample
function track.sampleAtStation(s)
  local row=sample(s)
  if s>1015 then row.roadHigh=3.6 end
  return row
end
local safe,reason=paths.check(track,left,ego,{leader},10)
assert(not safe and reason=='road_clearance','reject a lane that narrows down-course')
local _,requestedOffset=paths.sample(track,left,reference.s+left.transition+18)
assert(requestedOffset==2.9,'steering and force samples keep the same checked lateral position')
assert(paths.check(track,right,ego,{leader},10))
track.sampleAtStation=sample
leader.forward=11
assert(not paths.check(track,left,ego,{leader},10), 'reject longitudinal overlap before the lane change')
function track.sampleAtStation(station)
  local x=(station+500)%1000-500
  local y=.006*math.max(0,x-42)^2
  return {s=station%1000,preferred={x,y,0},center={x,y,0},left={0,1,0},
    lateral={0,1,0},up={0,0,1},roadLow=-5,roadHigh=5}
end
local turn=paths.build(track,track.sampleAtStation(0),0,0,0,34,nil)
local approaching={speed=34,width=2.2,length=4.7}
assert(not paths.check(track,turn,approaching,{},10),
  'constant-speed test rejects a downstream turn')
local reachable,_,immediateLimit=paths.check(track,turn,approaching,{},10,nil,nil,false,.80)
assert(reachable and not immediateLimit, 'a downstream turn with braking room allows the present speed')
local _,tooLate=paths.check(track,turn,approaching,{},10,44,20,false,.80)
assert(tooLate=='transition_grip', 'current speed over the immediate force limit still blocks commitment')
local forceBudget=track.forceBudget
function track.forceBudget(speedSq,row)
  local _,normal,lateral,mu=forceBudget(speedSq,row)
  return 11,normal,lateral,mu
end
local highSpeed={speed=44,width=2.2,length=4.7}
local _,_,conservative=paths.check(track,turn,highSpeed,{},10,22,40,true,.80)
turn.joint=true
local _,_,supported=paths.check(track,turn,highSpeed,{},10,22,40,true,.80)
assert(conservative and supported and supported>conservative,
  'a checked lane uses its available braking grip instead of slowing prematurely')
local _,_,atBend=paths.check(track,turn,highSpeed,{},10,44,20,true,.80)
assert(atBend and atBend<highSpeed.speed,'the lane still slows for a binding lateral limit')
track.forceBudget=forceBudget
track.sampleAtStation=sample
local steering={wheelbaseM=2.65,points={
  {input=1,wheelAngleRad=.25},{input=0,wheelAngleRad=0},{input=-1,wheelAngleRad=-.25},
}}
local ceiling=paths.steeringSpeedLimit(steering,0,.012,3,70)
assert(ceiling<50 and ceiling>25, 'high-speed steering slew limits abrupt changes')
assert(paths.steeringSpeedLimit(steering,.003,.004,10,70)==70, 'a settled lane has no extra cap')
function track.sampleAtStation(station)
  local row=sample(station)
  local rise=-.005*math.max(0,15-(station-reference.s))
  row.lateral={0,math.sqrt(1-rise^2),rise}
  row.kN=-.001
  return row
end
left.gripLimited=true
local bankKnot=paths.sample(track,left,reference.s+15)
assert(bankKnot.kN>-.007 and bankKnot.kN<-.001,
  'bank-slope interpolation does not create a false crest during the lane change')
local center=paths.build(track,reference,0,0,0,ego.speed,nil)
center.gripLimited=true
assert(math.abs(paths.sample(track,center,reference.s+15).kN+.001)<1e-8,
  'the surveyed crest is preserved with zero lateral displacement')
function track.sampleAtStation(station)
  local row=sample(station)
  row.kL,row.kN=.004,.001
  return row
end
left.gripLimited=true
local parallel=paths.sample(track,left,reference.s+left.transition+2)
local curveScale=1-.004*left.target
assert(math.abs(parallel.kL-.004/curveScale)<1e-8 and math.abs(parallel.kN-.001/curveScale)<1e-8,
  'a settled offset preserves the surveyed turn and crest curvature')
track.sampleAtStation=sample
local corner=paths.build(track,reference,0,2.9,0,ego.speed,3)
assert(paths.setAnchors(corner,{{distance=20,offset=-.45},{distance=50,offset=.32},{distance=95,offset=2.9}}))
assert(math.abs(paths.offsetAt(corner,20)+.45)<1e-8)
assert(math.abs(paths.offsetAt(corner,50)-.32)<1e-8)
assert(math.abs(paths.sample(track,corner,5).kL)<.001)
assert(not paths.setAnchors(corner,{{distance=20,offset=0},{distance=19,offset=1}}))
""")

lua.execute(r"""
local provider=require('gt3/nativeSurface650')
provider.profile={lengthM=1000,stations={
  {s=0,center={-5,0,0}},{s=10,center={5,0,0}},
  {s=400,center={.2,-5,0}},{s=410,center={.2,5,0}},
  {s=600,center={-5,0,4}},{s=610,center={5,0,4}},
}}
provider.grid={['0:0']={1,3,5}}
function provider.sample(index,fraction)
  local a,b=provider.profile.stations[index],provider.profile.stations[index+1]
  return {index=index,s=a.s+(b.s-a.s)*fraction,center={
    a.center[1]+(b.center[1]-a.center[1])*fraction,
    a.center[2]+(b.center[2]-a.center[2])*fraction,a.center[3],
  }}
end
local crossing={x=0,y=.4,z=0}
assert(provider.project(crossing).index==3)
assert(provider.project(crossing,{direction={x=1,y=0,z=0}}).index==1)
assert(provider.project(crossing,{station=1005}).index==1)
assert(provider.project({x=0,y=.4,z=4},{station=1005}).index==5)
""")

lua.execute(r"""
-- A car that has stopped or spun in the racing line is an obstacle to get
-- past, not a pace target to match. The pull-out must be sized for the speed
-- actually carried and judged across the overlap, not across a race-speed
-- settling distance that reaches the next corner.
local b=TEST_BATTLE
local surface={profile={lengthM=2000,minimumNormalLoadG=.5,
  steeringCalibration={wheelbaseM=2.6596,frontReferenceToRearAxleM=3.77,
    points={{input=-1,wheelAngleRad=.5587},{input=-.5,wheelAngleRad=.2733},
      {input=0,wheelAngleRad=0},{input=.5,wheelAngleRad=-.2696},{input=1,wheelAngleRad=-.5551}}}}}
local mass=1230
function surface.forceBudget(v2,row) return 0,mass*9.80665,mass*v2*row.kL,1.2 end
surface.reference={s=0,center={0,0,0},preferred={0,0,0},left={0,1,0},lateral={0,1,0},
  roadLow=-5,roadHigh=5,kL=0,kN=0,tangent={1,0,0},up={0,0,1}}
function surface.projectPreferred() return surface.reference end
surface.pinch=nil
function surface.sampleAtStation(station)
  local lo,hi=-5,5
  if surface.pinch and station>=surface.pinch then lo,hi=-3.35,3.35 end
  return {s=station,kL=0,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,0,0},roadLow=lo,roadHigh=hi}
end
local ego={pos={x=0,y=0,z=0},width=2.23,length=4.5,speed=25,
  dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},vel={x=25,y=0,z=0}}
local observations={clearAirPaceMps=55,usableDriveMps2=4,passPreviewDistanceM=200,condition=1,aeroScale=1}
local options={gt3SoloBattlePathEnabled=true}
local function stoppedAt(gap)
  return {id=21,forward=gap,longitudinal=gap+2.25,lateral=0,bodyLength=4.5,width=2,
    closing=25,threat=1,vel={x=0,y=0,z=0}}
end
local function run(gap,pinchAt)
  b.reset()
  surface.pinch=pinchAt
  local lead=stoppedAt(gap)
  local result
  for _=1,3 do result=b.update(surface,ego,{lead},options,.05,9,observations) end
  return result
end
local wide=run(60)
assert(wide.mode=='attack' and wide.path and wide.path.target<0,
  'pass a stopped car with a lane change sized for the carried speed')
assert(wide.speedCap==nil or wide.speedCap>10,
  'a stopped car never pins the pass to a standing start')
assert(not wide.stopHold,'a checked pass lane does not hold the car behind a stopped rival')
local pinched=run(60,130)
assert(pinched.mode=='attack','a pinch beyond the overlap cannot veto the move')
surface.pinch=nil
b.reset()
-- A preferred line that swings across an eight-metre road makes a constant
-- offset lane illegal somewhere inside the settled distance. Hold the lane
-- across the overlap and come back once past instead of writing the move off.
local drift={profile={lengthM=3000}}
function drift.sampleAtStation(station)
  local d=2*math.cos(station*math.pi/60)
  return {s=station,kL=0,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,d,0},roadLow=-4,roadHigh=4}
end
drift.reference=drift.sampleAtStation(40)
function drift.projectPreferred() return drift.reference end
b.reset()
local fastEgo={pos={x=40,y=drift.reference.preferred[2],z=0},width=2.23,length=4.5,speed=45,
  dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},vel={x=45,y=0,z=0}}
local fastLead={id=22,forward=40,longitudinal=42.25,lateral=0,bodyLength=4.5,width=2,
  closing=27,threat=1,vel={x=18,y=0,z=0}}
local driftPass
for _=1,3 do driftPass=b.update(drift,fastEgo,{fastLead},options,.05,9,observations) end
assert(driftPass.mode=='attack' and driftPass.path and driftPass.path.anchors,
  'hold the pass lane across the overlap and return when the road swings')
b.reset()
-- Defence must not need an empty road ahead: in a train there is always a car
-- in front, and the inside line still has to be held against the car behind.
local turn={profile={lengthM=2000}}
function turn.sampleAtStation(station)
  return {s=station,kL=.006,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,0,0},roadLow=-4,roadHigh=4}
end
turn.reference=turn.sampleAtStation(0)
function turn.projectPreferred() return turn.reference end
local followEgo={pos={x=0,y=0,z=0},width=2.23,length=4.5,speed=30,
  dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},vel={x=30,y=0,z=0}}
local trainLead={id=41,forward=20,longitudinal=22.25,lateral=0,bodyLength=4.5,width=2,
  closing=0,threat=1,vel={x=30,y=0,z=0}}
local trainChaser={id=42,forward=-12,longitudinal=-9.75,lateral=0,bodyLength=4.5,width=2,
  closing=3,threat=1,defense=2,vel={x=33,y=0,z=0}}
local defending
for _=1,6 do defending=b.update(turn,followEgo,{trainLead,trainChaser},options,.05,9,observations) end
assert(defending.mode=='defend' and defending.side==1 and defending.offsetM>.3,
  'hold the inside line while following a car that cannot be passed')
b.reset()
followEgo.speed,followEgo.vel.x,trainLead.vel.x,trainChaser.vel.x=55,55,55,58
local fastDefense=b.update(turn,followEgo,{trainLead,trainChaser},options,.05,9,observations)
assert(fastDefense.mode~='defend' or fastDefense.path,
  'require a checked cover before moving off line at race speed')
b.reset()
followEgo.speed,followEgo.vel.x,trainLead.vel.x,trainChaser.vel.x=30,30,30,33
-- Nose to tail is not an attack position: from eight metres back the inside
-- lane is off the road and the late apex cuts across the rival, so nothing is
-- legal. Give the room back instead of following through the corner.
local solidPlanner=package.loaded['gt3/raceSoloPlanner']
package.loaded['gt3/raceSoloPlanner']={compareAtStation=function(_,_,_,_,_,path)
  if path then return {seconds=9.20,exitSpeedMps=34.5} end
  return {seconds=9.50,exitSpeedMps=33}
end,passEntrySpeed=function() return 30 end}
local pinchCorner={profile={lengthM=2000}}
function pinchCorner.sampleAtStation(station)
  local kL=0
  if station>=70 and station<110 then kL=station==90 and .012 or .006 end
  return {s=station,kL=kL,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,2.0,0},roadLow=-4,roadHigh=4,low=-4,high=4}
end
pinchCorner.profile=surface.profile
pinchCorner.forceBudget=surface.forceBudget
pinchCorner.reference=pinchCorner.sampleAtStation(0)
function pinchCorner.projectPreferred() return pinchCorner.reference end
local tightEgo={pos={x=0,y=2.0,z=0},width=2.23,length=4.5,speed=30,
  dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},vel={x=30,y=0,z=0}}
local tightLead={id=77,forward=8,longitudinal=10.25,lateral=0,bodyLength=4.5,width=6,
  closing=0,threat=1,vel={x=30,y=0,z=0}}
local cornerOn={gt3SoloBattlePathEnabled=true,gt3SoloBattleCornerEnabled=true}
local tightResult
for _=1,4 do tightResult=b.update(pinchCorner,tightEgo,{tightLead},cornerOn,.05,9,observations) end
assert(b.backoff and b.backoff.id==77,
  'drop back to the gap a corner line needs instead of following nose to tail')
assert(tightResult.speedCap and tightResult.speedCap<29.5,
  'the backoff has to slow the car to open the gap')
tightLead.forward,tightLead.longitudinal=11,13.25
local tacticalGap=b.update(pinchCorner,tightEgo,{tightLead},cornerOn,.05,9,observations)
assert(tacticalGap.speedCap and tacticalGap.speedCap>=30-1.2 and tacticalGap.speedCap<30,
  'opening room for a pass should only trim pace when the normal following gap is clear')
tightLead.forward,tightLead.longitudinal=8,10.25
b.reset()
function pinchCorner.sampleAtStation(station)
  return {s=station,kL=0,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,2.0,0},roadLow=-4,roadHigh=4,low=-4,high=4}
end
for _=1,4 do b.update(pinchCorner,tightEgo,{tightLead},cornerOn,.05,9,observations) end
assert(not b.backoff,'no backoff on a straight where the gap is just following')
-- A local yellow forbids overtaking, but a car stopped on the racing line has
-- to be passed: refusing queues the field behind it, every stopped car then
-- holds the yellow alive, and the session never goes green again.
function pinchCorner.sampleAtStation(station)
  local kL=0
  if station>=70 and station<110 then kL=station==90 and .012 or .006 end
  return {s=station,kL=kL,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,0,0},roadLow=-4.5,roadHigh=4.5,low=-4.5,high=4.5}
end
b.reset()
local yellowOptions={gt3SoloBattlePathEnabled=true,gt3RacecraftLocalYellow=true}
local wreck={id=88,forward=28,longitudinal=30.25,lateral=0,bodyLength=4.5,width=2,
  closing=30,threat=1,vel={x=0,y=0,z=0},speed=0}
local wreckResult
for _=1,3 do wreckResult=b.update(pinchCorner,tightEgo,{wreck},yellowOptions,.05,9,observations) end
assert(wreckResult.path,'pass a stopped car under a local yellow')
local wreckPath=wreckResult.path
for _=1,6 do wreckResult=b.update(pinchCorner,tightEgo,{wreck},yellowOptions,.05,9,observations) end
assert(wreckResult.path==wreckPath and wreckResult.passPhase=='pass',
  'the yellow permits the checked escape to continue through the next path validation')
b.reset()
local mover={id=89,forward=28,longitudinal=30.25,lateral=0,bodyLength=4.5,width=2,
  closing=5,threat=1,vel={x=25,y=0,z=0},speed=25}
local moverResult
for _=1,3 do moverResult=b.update(pinchCorner,tightEgo,{mover},yellowOptions,.05,9,observations) end
assert(not moverResult.path,'a moving rival is still not overtaken under a local yellow')
package.loaded['gt3/raceSoloPlanner']=solidPlanner
-- A car that has already stopped behind a wreck cannot build the eight metres
-- per second a normal pull-out assumes. The blocked-lane exception sat behind
-- that speed gate, so the ego stayed at 0 km/h with a zero speed cap while the
-- stopped car held the yellow alive: a deadlock the mission watchdog could not
-- break, because every reset re-latched the same stop hold.
local crawlSurface={profile={lengthM=1000}}
function crawlSurface.sampleAtStation(station)
  return {s=station,kL=0,kN=0,lateral={0,1,0},left={0,1,0},tangent={1,0,0},up={0,0,1},
    center={station,0,0},preferred={station,0,0},roadLow=-6,roadHigh=6,low=-6,high=6}
end
function crawlSurface.project(pos)
  return {s=pos.x,preferred={pos.x,0,0},lateral={0,1,0},left={0,1,0},tangent={1,0,0},
    low=-6,high=6,roadLow=-6,roadHigh=6}
end
crawlSurface.reference=crawlSurface.sampleAtStation(0)
function crawlSurface.projectPreferred() return crawlSurface.reference end
-- Measured from the stuck car: ego offset -1.23 m, spun rival +1.95 m and
-- 3.5 m up the road, so the lane is blocked and the stop hold is latched.
local stuckEgo={id=50,pos={x=0,y=-1.23,z=0},width=2,length=4.5,speed=0,
  dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},vel={x=0,y=0,z=0}}
local spunRival={id=51,forward=5.8,longitudinal=8.05,lateral=0,bodyLength=4.5,width=2,
  closing=0,threat=1,vel={x=0,y=0,z=0},pos={x=5.8,y=1.95,z=0},dirVec={x=.707,y=.707,z=0}}
local function crawlFrom(parameters)
  b.reset()
  local result
  for _=1,3 do result=b.update(crawlSurface,stuckEgo,{spunRival},parameters,.05,9,observations) end
  return result
end
local crawlUnderYellow=crawlFrom(yellowOptions)
assert(crawlUnderYellow.path and crawlUnderYellow.passPhase=='pass',
  'plan a lane round a stopped car from a standstill behind it')
assert(crawlUnderYellow.speedCap and crawlUnderYellow.speedCap>0 and not crawlUnderYellow.stopHold,
  'a committed lane round the wreck releases the zero stop hold')
assert(math.abs(crawlUnderYellow.path.target)>=1.4,
  'the standstill pull-out aims clear of the wreck instead of nudging past it')
local crawlPaths=require('gt3/raceSoloBattlePath')
local earlyMove=math.abs(crawlPaths.offsetAt(crawlUnderYellow.path,4)
  -crawlPaths.offsetAt(crawlUnderYellow.path,0))
assert(earlyMove>=.15,
  'the crawl leaves the blocked line in its first metres, not after the wreck: '..earlyMove)
local crawlClear=crawlFrom(options)
assert(crawlClear.path and crawlClear.speedCap and crawlClear.speedCap>0 and not crawlClear.stopHold,
  'the same standstill escape works without a local yellow')
b.reset()
local jointYellow={gt3SoloBattlePathEnabled=true,gt3SoloBattleJointEnabled=true,gt3RacecraftLocalYellow=true}
local withoutPace
for _=1,3 do withoutPace=b.update(crawlSurface,stuckEgo,{spunRival},jointYellow,.05,9) end
assert(withoutPace.path and withoutPace.speedCap and withoutPace.speedCap>0,
  'a stopped driver can find a checked escape with no clear-air pace forecast')

-- Traffic can enter the approach while the last checked path is still cached.
local secondCar={id=53,forward=9,longitudinal=11.25,lateral=1.23,
  pos={x=9,y=0,z=0},width=2,length=4.5,vel={x=0,y=0,z=0},
  dirVec={x=1,y=0,z=0}}
local twoWrecks=b.update(crawlSurface,stuckEgo,{spunRival,secondCar},jointYellow,.05,9)
assert(twoWrecks.path==withoutPace.path,'exercise the cap before the scheduled path recheck')
assert(twoWrecks.followingVehicleId==secondCar.id and twoWrecks.speedCap<withoutPace.speedCap,
  'releasing the first wreck hold preserves a tighter cap from the second obstacle')
b.reset()
-- The exception must stay narrow: a rival still rolling under a local yellow
-- is not overtaken, and neither is one that is merely slow rather than unable
-- to move.
local rollingRival={id=52,forward=28,longitudinal=30.25,lateral=0,bodyLength=4.5,width=2,
  closing=0,threat=1,vel={x=20,y=0,z=0},pos={x=30.25,y=1.95,z=0}}
local rolling
for _=1,3 do rolling=b.update(crawlSurface,stuckEgo,{rollingRival},yellowOptions,.05,9,observations) end
assert(not rolling.path,'a rolling rival is still not passed under a local yellow')
b.reset()
b.reset()
""")

lua.execute(r"""
local b,surface,ego=TEST_BATTLE,TEST_SURFACE,TEST_EGO
local followOnly={gt3SoloBattleFollowOnly=true,gt3SoloBattleJointEnabled=true}
local attack={paceProfile='attack'}
local function observe(car,profile,options)
  b.reset()
  return b.update(surface,ego,{car},options or followOnly,.04,9,profile)
end
ego.speed,ego.vel.x,ego.vel.y=36,36,0
local matched=TEST_AHEAD({forward=8,longitudinal=10.25,vel={x=36,y=0,z=0},closing=0})
assert(observe(matched).speedCap<36,'legacy retains its normal gap cap at matched speed')
assert(observe(matched,attack).speedCap==nil,'matched speed does not consume clear-air pace')
local adjacent=TEST_AHEAD({forward=31,longitudinal=33.25,lateral=4,vel={x=24,y=0,z=0},closing=12})
assert(observe(adjacent,attack).speedCap==nil,'closing in a separate lane does not impose a gap cap')
adjacent.vel.y=-1.5
assert(observe(adjacent,attack).followingVehicleId==adjacent.id,
  'closing toward the occupied lane invokes the normal gap cap beyond the immediate sweep')
local crossing=TEST_AHEAD({forward=42,longitudinal=44.25,lateral=1,vel={x=27,y=2,z=0},closing=9})
assert(observe(crossing).speedCap and observe(crossing,attack).speedCap==nil,
  'an opponent leaving the lane before the cars meet does not cap the approach')
local immediate=TEST_AHEAD({forward=3,longitudinal=5.25,vel={x=34,y=0,z=0},closing=2})
local legacy,aware=observe(immediate),observe(immediate,attack)
assert(aware.brakeDemandMps2==legacy.brakeDemandMps2 and aware.brakeDemandMps2>0,
  'the closing filter preserves the immediate collision demand')
local wreck=TEST_AHEAD({forward=8,longitudinal=10.25,vel={x=0,y=0,z=0},closing=36})
local protected=observe(wreck,attack)
assert(protected.stopHold and protected.speedCap==0 and protected.brakeDemandMps2>0,
  'a stopped obstacle keeps stop room and independent emergency braking')
local yellow={gt3SoloBattleFollowOnly=true,gt3SoloBattleJointEnabled=true,gt3RacecraftLocalYellow=true}
assert(observe(adjacent,attack,yellow).speedCap<=24,
  'the footprint forecast leaves the local yellow pace authority in place')
b.reset()
""")

print("PASS following, closing and footprint overlap, stop and release, standstill crawl, isolated opponent caps and surveyed pass paths")
