"""Check the production aiRace registration, course references, and lifecycle."""
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
info = json.loads((MISSION / 'info.json').read_text(encoding='utf-8'))
assert info['missionType'] == 'aiRace' and info['startCondition']['type'] == 'automatic'
assert info['startTrigger']['level'] == MISSION.parent.parent.name
race_path = ROOT / info['missionTypeData']['raceFile'].lstrip('/')
race = json.loads(race_path.read_text(encoding='utf-8'))
nodes = set(range(len(race['pathnodes'])))
assert race['startNode'] in nodes and race['endNode'] in nodes
assert {segment['from'] for segment in race['segments']} == nodes
assert {segment['to'] for segment in race['segments']} == nodes
assert any(segment['from'] == race['endNode'] and segment['to'] == race['startNode'] for segment in race['segments'])
car = info['setupModules']['vehicles']['vehicles'][0]
assert car['model'] == 'scintilla' and car['config'] == 'sro_gt3_sequential'

lua = LuaRuntime()
lua.execute("package.path = ... .. '/lua/common/?.lua;' .. package.path", ROOT.as_posix())
roster = json.loads((MISSION / 'racers.vehGroup.json').read_text(encoding='utf-8'))
lua.globals().roster = lua.table_from(roster, recursive=True)
lua.execute("function jsonReadFile(path) if path:match('racers%.vehGroup%.json$') then return roster end end; function log() end")
lua.globals().new = lua.execute((MISSION / 'script.lua').read_text(encoding='utf-8'))
lua.execute('''
function log() end
local c=new()
local spawnGroup=function(group) return group end
core_multiSpawn={spawnGroup=spawnGroup}
function deepcopy(group)
  local copy={}
  for index,entry in ipairs(group) do
    copy[index]={}
    for key,value in pairs(entry) do copy[index][key]=value end
  end
  return copy
end
local liveryGrid={{model='scintilla',config='sro_gt3_winnabet',driverStyle='attacker'}}
c:useMatchedValidationGrid()
assert(core_multiSpawn.spawnGroup(liveryGrid,1,{name='unrelated'})==liveryGrid)
local validationGrid=core_multiSpawn.spawnGroup(liveryGrid,1,{name='gt3-racers'})
assert(validationGrid[1].config=='sro_gt3_sequential' and validationGrid[1].driverStyle=='attacker')
assert(liveryGrid[1].config=='sro_gt3_winnabet' and core_multiSpawn.spawnGroup==spawnGroup)
local standaloneSettings
for index=1,math.huge do
  local name,value=debug.getupvalue(c.launchRaceChecked,index)
  if not name then break end
  if name=='getStandaloneSettings' then standaloneSettings=value;break end
end
assert(standaloneSettings,'race launch configures its standalone drivers')
function serialize(value) return string.format('%q',value) end
local field='gt3RaceDriverProfile='
local grid={aiVehIds={101,102,103}}
assert(standaloneSettings(grid,nil,roster.data[1]):find(field..'"gentler-exit"',1,true))
assert(standaloneSettings(grid,nil,roster.data[2]):find(field..'"fast-corner-reserve"',1,true))
local production=standaloneSettings(grid,nil,roster.data[1])
assert(production:find('gt3SoloBattleJointEnabled=true',1,true))
assert(production:find('gt3SoloGripReserve=1.04',1,true))
assert(production:find('gt3SoloPaceProfile="stable"',1,true))
grid.gt3SoloPaceProfile='attack'
for _,entry in ipairs(roster.data) do
  assert(standaloneSettings(grid,nil,entry):find('gt3SoloPaceProfile="attack"',1,true))
end
grid.gt3SoloPaceProfile='stable'
for _,entry in ipairs(roster.data) do
  assert(standaloneSettings(grid,nil,entry):find('gt3SoloPaceProfile="stable"',1,true))
end
assert(standaloneSettings(grid,nil,roster.data[3]):find(field..'"earlier-braking"',1,true))
assert(standaloneSettings({aiVehIds={101}},nil,roster.data[1]):find(field..'false',1,true))
assert(standaloneSettings({aiVehIds={101},productionStandaloneDefaults=false},nil,roster.data[1])=='')
local resolvePace
for index=1,math.huge do
  local name,value=debug.getupvalue(c.onStart,index)
  if not name then break end
  if name=='resolveSoloPaceProfile' then resolvePace=value;break end
end
assert(resolvePace,'the session resolves the stored pace profile')
assert(resolvePace({gt3SoloPaceProfile='attack'})=='stable',
  'a stored attack must not override the stable default')
assert(resolvePace({gt3SoloPaceProfile='attack',gt3SoloPaceProfileRequested=true})=='attack',
  'a requested attack is honoured')
local requested={gt3SoloPaceProfile='attack',gt3SoloPaceProfileRequested=true}
assert(resolvePace(requested)=='attack' and requested.gt3SoloPaceProfile=='attack'
  and requested.gt3SoloPaceProfileRequested==nil,'a start request must not persist')
assert(resolvePace({gt3SoloPaceProfileRequested=true})=='stable')
assert(resolvePace({})=='stable','an empty start uses the production default')
local stages={}
function c:stopFullTelemetry(reason) stages[#stages+1]=reason end
function c:updateVehicleIds() self.aiVehIds={101,102}; stages[#stages+1]='enroll' end
function c:loadNodes() stages[#stages+1]='load' end
function c:getRaceAiPath() stages[#stages+1]='route' end
function c:stageGrid() stages[#stages+1]='stage' end
extensions={load=function(name) assert(name=='gt3CrewChief'); stages[#stages+1]='radio' end}
c:onStart()
assert(table.concat(stages,',')=='mission_start_reset,enroll,load,route,stage,radio')
assert(c.gt3SoloPaceProfile=='stable','production starts on the stable pace')
local released={}
be={getObjectByID=function(_,id)
  return {getPosition=function() return {} end,queueLuaCommand=function(_,cmd)
    local ai={endGt3TireSession=function() released[id]=true end,
      setParameters=function(p) assert(p.gt3RaceEnabled==false) end}
    local chunk=assert(loadstring(cmd))
    setfenv(chunk,setmetatable({ai=ai},{__index=_G}))
    chunk()
  end}
end}
c.raceActive=true
c.playerVehicleId=103
local official={time=30,states={[101]={active=true},[102]={complete=true},[103]={active=true}}}
c.sessionFlow={timingNode={race=official,pinIn={playerId={value=103}}}}
c:retireAi(101,'recovery_no_progress')
assert(c.retirements[101].reason=='recovery_no_progress' and official.states[101].isDNF
  and official.states[101].complete and not official.states[101].active)
c:retireAi(102,'wheel_failure')
c:retireAi(999,'engine_failure')
assert(not c.retirements[102] and not c.retirements[999])
c.aiVehIds[3]=103
function c:isAllAi() return false end
c:retireAi(103,'severe_crash_damage')
assert(not c.retirements[103] and official.states[103].active,'human drivers keep control')
function c:isAllAi() return true end
c:retireAi(103,'severe_crash_damage')
assert(c.retirements[103].reason=='severe_crash_damage' and official.states[103].isDNF
  and not official.states[103].complete and not official.states[103].active,
  'the primary on activateRaceNode retires without completing the field')
c.sessionFlow=nil
c:onStop()
assert(stages[#stages]=='mission_stopped' and released[101] and released[102])
assert(not c.raceActive and not c.aiVehIds and not c.playerVehicleId)
-- The launch is submitted one car per frame, so each car's commands - and the
-- garage's formation hold - must stay together and in order.
local veh={id=101, commands={}}
function veh:getID() return self.id end
function veh:queueLuaCommand(text) self.commands[#self.commands+1]=text end
c.launchPackets=nil
c:queueLaunchPacket(veh, {'one','two'})
assert(c:queueLaunchCommand(101,'hold'), 'a formation hold must join its car packet')
assert(not c:queueLaunchCommand(999,'x'), 'an unknown car must not join a packet')
assert(#c.launchPackets==1 and #c.launchPackets[1].commands==3
  and c.launchPackets[1].commands[3]=='hold', 'the hold must ride after the launch commands')
-- Before the green flag the broadcast feed must carry the parked grid, not an
-- empty field: the tower, leaderboard and ticker show it through the launch.
local gridCars={}
for id=201,203 do gridCars[id]={getVelocity=function() return {length=function() return 0 end} end} end
be={getObjectByID=function(_,id) return gridCars[id] end}
c.sessionFlow={phase='LAUNCH', ids={201,202,203}, gridSlot=2}
c.playerVehicleId=201
c.aiVehIds={202,203}
c.vehicleRosterMap={[201]={carNumber='1',driverName='A. Rossi'},
  [202]={carNumber='2',driverName='L. Weber'},[203]={carNumber='9',driverName='M. Jager'}}
local grid=c:getRaceState()
assert(#grid.vehicles==3 and grid.vehicles[1].id==202 and grid.vehicles[2].id==201
  and grid.vehicles[3].id==203, 'the pre-race feed must publish the parked grid, player in P2')
assert(grid.vehicles[1].carNumber=='2' and grid.vehicles[2].carNumber=='1'
  and grid.vehicles[2].isPlayer and grid.raceActive==false
  and grid.sessionPhase=='LAUNCH', 'the pre-race grid must keep the roster and the phase')
''')
print('PASS aiRace registration, closed route, provided Scintilla, start hooks and finish/reset cleanup')
