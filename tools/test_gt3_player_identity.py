from pathlib import Path
from lupa.luajit21 import LuaRuntime
s=Path('gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua').read_text(encoding='utf-8');a=s.index('function C:updateVehicleIds(');b=s.index('function C:loadNodes()',a)
l=LuaRuntime();# updateVehicleIds consults the session's control mode; include the real
# helper so the sliced function runs with production semantics.
l.globals().C=l.execute('local C={};function C:isAllAi() return self.sessionFlow==nil end;'+s[a:b]+' return C')
l.execute('''
local focus=10
local session=setmetatable({sessionFlow={},mission={mgr={variables={get=function()return focus end}}}},{__index=C})
session:updateVehicleIds({aiVehIds={20,30}});assert(session.playerVehicleId==10)
focus=20;session:updateVehicleIds(nil);assert(session.playerVehicleId==10,'spectator focus cannot enroll an AI as human')
session.playerVehicleId=nil;focus=40;session:updateVehicleIds({aiVehIds={50,60}});assert(session.playerVehicleId==40,'fresh session captures new human role')
''')
print('PASS production enrollment identity across spectator changes and fresh sessions')

for all_ai in (False, True):
 l=LuaRuntime()
 l.globals().C=l.execute('local C={};function C:isAllAi() return self.sessionFlow==nil end;'+s[a:b]+' return C')
 l.globals().allAI=all_ai
 l.globals().SESSION_FLOW = l.eval('nil') if all_ai else l.eval('{}')
 l.execute('''
 local focus=10
 local sourceIds={20,30}
 local first={driverName='A. Rossi',carNumber='1'}
 local second={driverName='L. Weber',carNumber='2'}
 local session=setmetatable({sessionFlow=SESSION_FLOW,mission={mgr={variables={get=function()return focus end}}},
   playerStartIndex=3,roster={first,second}},{__index=C})
 session:updateVehicleIds({aiVehIds=sourceIds})
 assert(#sourceIds==2,'enrollment never mutates the flowgraph roster')
 assert(#session.aiVehIds==(allAI and 3 or 2))
 assert(session.vehicleRosterMap[20]==first and session.vehicleRosterMap[30]==second,'spawn order keeps actual livery identities')
 local supplied=session.vehicleRosterMap[10]
 assert(supplied.driverName=='GT3 03' and supplied.carNumber=='3','additional supplied car has its own identity')
 focus=20;session:updateVehicleIds(nil)
 assert(session.playerVehicleId==10 and session.vehicleRosterMap[10].carNumber=='3','repeat refresh preserves identity and map')
 session.playerStartIndex=1;session:updateVehicleIds(nil)
 assert(session.vehicleRosterMap[10]==first and session.vehicleRosterMap[20]==second,'human slot reserves its configured roster entry')
 assert(session.vehicleRosterMap[30].carNumber=='3')
 session.roster={};session.playerStartIndex=3;session:updateVehicleIds(nil)
 local seen={}
 for _,id in ipairs({10,20,30})do
   local entry=session.vehicleRosterMap[id]
   assert(entry and not seen[entry.carNumber],'empty roster still has distinct display numbers')
   seen[entry.carNumber]=true
 end
 ''')
print('PASS three-car unique roster mapping, provided-player slot, repeat refresh, empty roster and both control modes')

# Test the actual GE payload publisher, including the new controller role.
l=LuaRuntime()
l.execute('''
state={raceActive=true,vehicles={
 {id=10,isPlayer=true,aiControlled=true,position=2,speed=180,driverName='GT3 03',carNumber='3'},
 {id=20,aiControlled=true,position=1,speed=216,driverName='A. Rossi',carNumber='1'}}}
local mission={script={getRaceState=function()return state end}}
gameplay_missions_missionManager={getForegroundMissionId=function()return 'gheo_nordschleife_2026/aiRace/001-Scintilla' end}
gameplay_missions_missions={getMissionById=function()return mission end}
guihooks={trigger=function()end}
''')
l.globals().bridge=l.execute(Path('lua/ge/extensions/gt3RaceControl.lua').read_text(encoding='utf-8-sig'))
l.execute('''
local payload=bridge.publish()
assert(payload and #payload.vehicles==2,'AI-controlled player reaches pilot payload')
assert(payload.vehicles[1].id==10 and payload.vehicles[1].aiControlled and payload.vehicles[1].isPlayer)
assert(payload.vehicles[1].speed==50,'pilot speed converts km/h to m/s once')
state.vehicles[1].aiControlled=false
payload=bridge.publish();assert(#payload.vehicles==1 and payload.vehicles[1].id==20,'human remains excluded')
assert(payload.playerId==10,'control role does not move player timing identity')
''')
print('PASS actual GE publisher forwards AI-controlled player and retains human timing identity')

l.execute('''
commands={}
be={getObjectByID=function(_,id)return {queueLuaCommand=function(_,code)commands[#commands+1]={id=id,code=code}end}end}
extensions={gt3RaceControl=bridge}
pilotSnapshot={actuator={active=true,throttle=.7,brake=0,steering=-.1},plan={zone='partial_throttle',entrySpeed=60}}
ai={getPilotTelemetry=function()return pilotSnapshot end}
serialize=function()return 'pilotSnapshot' end
local function reply(command)
  obj={getID=function()return command.id end,queueGameEngineLua=function(_,code)assert(loadstring(code))()end}
  assert(loadstring(command.code))()
end
bridge.publish();assert(#commands==1 and commands[1].id==20,'requests target only AI-controlled racers')
local old=commands[1];reply(old)
local p=bridge.publish();assert(p.vehicles[1].actuator.throttle==.7 and p.vehicles[1].plan.entrySpeed==60,'real request/callback reaches UI')
local delayed=commands[#commands]
bridge.onUpdate(1.1)
p=bridge.publish();assert(p.vehicles[1].actuator==nil,'missing replies age out independently of fresh standings')
reply(delayed);p=bridge.publish();assert(p.vehicles[1].actuator==nil,'late old request cannot refresh cached controls')
local pending=commands[#commands]
state.raceTime=10;bridge.publish();state.raceTime=0;bridge.publish()
reply(pending);p=bridge.publish();assert(p.vehicles[1].actuator==nil,'old session reply cannot cross restart')
reply(commands[#commands]);p=bridge.publish();assert(p.vehicles[1].actuator.active,'current generation reply accepted')
''')
print('PASS asynchronous pilot controls, independent expiry, request binding and restart isolation')

# The lightweight native observer must not call the expensive full trace or write controls.
native=Path('lua/vehicle/gt3/nativeAi.lua').read_text(encoding='utf-8-sig')
snapshot=native[native.index('M.getPilotTelemetry = function()'):native.index('-- Read-only telemetry snapshot; planner channels')]
l=LuaRuntime()
l.execute('''
local function dot(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end
function v(x,y,z)return {x=x,y=y,z=z,dot=dot}end
ego={vel=v(60,2,0),dirVec=v(1,0,0),rightVec=v(0,1,0)}
electrics={values={throttle=.7,brake=0,steering_input=-.2}}
sensors={gx=9.80665}
parameters={gt3RaceEnabled=true}
currentRoute={plan={targetSpeed=65}}
max=math.max;abs=math.abs
function updateGFX()end
M={updateGFX=updateGFX,_gt3Racecraft={state={mode='hold_lane'}},gt3Stability={active=false}}
''')
l.execute(snapshot)
l.execute('''
local p=M.getPilotTelemetry()
assert(p.actuator.active and p.actuator.throttle==.7 and p.actuator.steering==-.2)
assert(p.plan.entrySpeed==65 and p.plan.zone=='partial_throttle' and p.plan.lateralG==1 and p.plan.racecraft=='hold_lane')
electrics.values.brake=.5;p=M.getPilotTelemetry();assert(p.plan.zone=='braking')
parameters.gt3RaceEnabled=false;assert(not M.getPilotTelemetry().actuator.active)
assert(electrics.values.throttle==.7 and electrics.values.brake==.5,'observer never alters applied commands')
''')
print('PASS lightweight native observer reports applied controls and actual planning state without actuation')
