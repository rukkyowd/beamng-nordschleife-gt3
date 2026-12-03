"""Verify automatic enrollment from the native mission's authoritative transition roster."""
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua'
lua = LuaRuntime()
lua.execute("package.path = ... .. '/lua/common/?.lua;' .. package.path", ROOT.as_posix())
roster = json.loads((SCRIPT.parent / 'racers.vehGroup.json').read_text(encoding='utf-8'))
lua.globals().roster = lua.table_from(roster, recursive=True)
lua.execute("function jsonReadFile(path) if path:match('racers%.vehGroup%.json$') then return roster end end; function log() end")
source = SCRIPT.read_text(encoding='utf-8')
lua.globals().new_all_ai = lua.execute(source)
# isAllAi() is `self.sessionFlow == nil`, so a human-grid car is the same
# mission with a session attached rather than a second build flag.
lua.execute('''
local base = new_all_ai
function new_human_grid()
  local controller = base()
  controller.sessionFlow = {phase = 'GRID'}
  return controller
end
''')

lua.execute('''
local function exercise(new, allAi)
  local controller = new()
  local player = 7
  local spawned = {101, 102}
  local state = {active=true,transitionStack={aiVehIds=spawned}}
  controller.mission = {mgr={
    states={states={race=state}},
    variables={get=function(_,name) assert(name=='playerId'); return player end},
  }}
  controller:updateVehicleIds()
  assert(controller.playerVehicleId==7)
  assert(controller.aiVehIds[1]==101 and controller.aiVehIds[2]==102)
  assert(#controller.aiVehIds==(allAi and 3 or 2))
  if allAi then assert(controller.aiVehIds[3]==7) end
  assert(#spawned==2, 'the transition payload belongs to BeamNG')

  player=102
  controller:updateVehicleIds()
  assert(controller.playerVehicleId==7, 'spectating never transfers the enrolled player role')
  assert(#controller.aiVehIds==(allAi and 3 or 2), 'repeated ticks never duplicate a racer')

  controller:updateVehicleIds({aiVehIds={101,102,103}})
  assert(controller.aiVehIds[3]==103, 'the explicit complete roster takes precedence')
  assert(#controller.aiVehIds==(allAi and 4 or 3))
  local assigned={}
  for _,id in ipairs({7,101,102,103}) do
    local number=controller.vehicleRosterMap[id].carNumber
    assert(not assigned[number], 'each car needs a unique race identity')
    assigned[number]=true
  end
end
exercise(new_all_ai,true)
exercise(new_human_grid,false)
''')
print('PASS native mission enrollment, authoritative transition data, spectating, and unique racer roles')
