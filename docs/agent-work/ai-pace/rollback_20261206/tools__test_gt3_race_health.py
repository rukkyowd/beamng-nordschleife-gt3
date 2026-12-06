"""Actual Lua race-health decisions, using verified engine state fields."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().health=lua.execute((root/'lua/common/gt3/nativeRaceHealth.lua').read_text())
lua.execute('''
local p={x=0,y=0,z=0}
local function update(damage)
 return health.update(.1,p,50,60,1,{engine={isBroken=false}},damage)
end
assert(update({brokenBreakGroups={door_L=true},wheels={{isBroken=false}}})==nil)
for _,name in ipairs({'spoiler_L','spoiler_R','spoiler_trunk_L','spoiler_trunk_R'}) do
 health.reset();assert(update({brokenBreakGroups={[name]=true}})=='aero_attachment_failure')
 assert(update({})=='aero_attachment_failure') -- latched until reset
end
health.reset();assert(update({wheels={{isBroken=true}}})=='wheel_failure')
health.reset();assert(update({wheels={{isTireDeflated=true}}})=='wheel_failure')
health.reset();assert(update({})==nil)
for i=1,21 do health.update(.1,p,0,40,1,{engine={isBroken=true}}) end
assert(health.retired=='engine_failure')
health.reset()
assert(not health.update(2,p,0,0,0,{},nil,-1))
assert(health.update(1.1,p,0,0,0,{},nil,-1)=='rollover')
health.reset()
assert(not health.update(5,p,0,0,0,{},nil,1),'an upright car waiting on traffic is not a rollover')
''')

# Execute the actual vehicle-side update before the route logic. The first
# field attempt crossed 1000 between +901.8 and +1685.8 aggregate damage.
native = (root/'lua/vehicle/gt3/nativeAi.lua').read_text(encoding='utf-8')
start = native.index('  if parameters.gt3RaceEnabled then', native.index('local function updateGFX'))
end = native.index('  if mapData ~= mapmgr.mapData then', start)
lua.execute('''
  local commands={}
  local holds,shifts=0,0
  local dt,objectId=.05,42
  local parameters={gt3RaceEnabled=true}
  local beamstate={damage=2.685039,brokenBreakGroups={}}
  local obj={
    getPosition=function() return {x=0,y=0,z=0} end,
    getVelocity=function() return {length=function() return 25 end} end,
    getDirectionVectorUp=function() return {z=1} end,
    queueGameEngineLua=function(_,code) commands[#commands+1]=code end,
  }
  local wheel={isBroken=false,isTireDeflated=false}
  local wheels={wheels={wheel}}
  local powertrain={getDevicesByCategory=function() return {{isBroken=false}} end}
  local lastCommand={throttle=1}
  local controller={mainController={gearboxBehavior='arcade'}}
  function controller.mainController.setGearboxMode(mode)
    shifts=shifts+1
    controller.mainController.gearboxBehavior=mode
  end
  local function driveCar(steering,throttle,brake,parkingBrake)
    assert(steering==0 and throttle==0 and brake==1 and parkingBrake==1)
    holds=holds+1
  end
  local M={_gt3Health=health,_gt3SoloBattle={reset=function() end},_gt3SoloPlanner={}}
  local function frame()
''' + native[start:end] + '''
    return 'continue'
  end
  health.reset()
  assert(frame()=='continue','establish the normal nonzero damage baseline')
  beamstate.damage=beamstate.damage+100
  assert(frame()=='continue','a minor impact leaves recovery available')
  beamstate.damage=2.685039+901.8
  assert(frame()=='continue','damage below the stock crash threshold can continue')
  beamstate.damage=2.685039+1685.8
  assert(frame()==nil and frame()==nil,'retirement cuts propulsion before any planner branch')
  assert(M.gt3SoloPlanState.owner=='retirement_hold' and M.gt3RetirementReason=='severe_crash_damage')
  assert(holds==2 and shifts==1 and #commands==1
    and commands[1]:find('reportRetirement(42,"severe_crash_damage")',1,true))
  health.reset()
  M.gt3RetirementReported=nil
  beamstate.damage=2.685039
  assert(frame()=='continue')
  beamstate.brokenBreakGroups.spoiler_L=true
  assert(frame()==nil and M.gt3RetirementReason=='aero_attachment_failure'
    and holds==3 and #commands==2)
  parameters.gt3RaceEnabled=false
  assert(frame()=='continue' and holds==3 and #commands==2,'human-controlled slot unaffected')
''')

control = (root/'lua/ge/extensions/gt3RaceControl.lua').read_text(encoding='utf-8')
lua.globals().yellow = lua.execute(
    "local M,bridgePrev,seenEvents,eventSeq={},{},{},0\n"
    + control[control.index("local YELLOW_STOP_KPH"):control.index("local function buildEvents")]
    + "\nreturn {update=updateYellow, sector=M.getLocalYellowSector, position=M.getLocalYellowPosition}"
)
lua.execute('''
local car={id=1,lapFrac=.12}
local events={}
local function frame(time,speed)
  yellow.update({raceTime=time},{car},'racing',{[1]=speed},1,events)
end
frame(20,0); frame(23,0)
assert(yellow.sector()==1 and yellow.position()==.12)
frame(68,0)
assert(not yellow.sector())
frame(69,0); frame(76,0)
assert(not yellow.sector() and #events==2,'a timed-out wreck cannot flag the same stop again')
frame(77,20); frame(78,0); frame(81,0)
assert(yellow.sector()==1,'a new stop can trigger once the car has moved')
car.dnf=true
frame(82,0); frame(87,0)
assert(not yellow.sector(),'a DNF clears the active flag without leaving the race')
frame(92,0)
assert(not yellow.sector() and #events==4,'a retired car cannot rearm the yellow')
''')
print('PASS retirement triggers, yellow timeout, rearming after movement, and DNF clearing')
