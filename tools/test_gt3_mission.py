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
assert(standaloneSettings(grid,nil,roster.data[3]):find(field..'"earlier-braking"',1,true))
assert(standaloneSettings({aiVehIds={101}},nil,roster.data[1]):find(field..'false',1,true))
assert(standaloneSettings({aiVehIds={101},productionStandaloneDefaults=false},nil,roster.data[1])=='')
local stages={}
function c:stopFullTelemetry(reason) stages[#stages+1]=reason end
function c:updateVehicleIds() self.aiVehIds={101,102}; stages[#stages+1]='enroll' end
function c:loadNodes() stages[#stages+1]='load' end
function c:getRaceAiPath() stages[#stages+1]='route' end
function c:stageGrid() stages[#stages+1]='stage' end
extensions={load=function(name) assert(name=='gt3CrewChief'); stages[#stages+1]='radio' end}
c:onStart()
assert(table.concat(stages,',')=='mission_start_reset,enroll,load,route,stage,radio')
local released={}
be={getObjectByID=function(_,id)
  return {queueLuaCommand=function(_,cmd)
    local ai={endGt3TireSession=function() released[id]=true end,
      setParameters=function(p) assert(p.gt3RaceEnabled==false) end}
    local chunk=assert(loadstring(cmd))
    setfenv(chunk,setmetatable({ai=ai},{__index=_G}))
    chunk()
  end}
end}
c.raceActive=true
c:onStop()
assert(stages[#stages]=='mission_stopped' and released[101] and released[102])
assert(not c.raceActive and not c.aiVehIds and not c.playerVehicleId)
''')
print('PASS aiRace registration, closed route, provided Scintilla, start hooks and finish/reset cleanup')
