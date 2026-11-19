"""End-to-end verification of automatic mission wiring for GT3 AI opponents.
Ensures zero manual UI intervention is needed.
"""
from pathlib import Path
import json
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
mission = root / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-scintilla-gt3-nordschleife'

# 1. Verify flowgraph transition wiring
flow = json.loads((mission / 'gt3Race.flow.json').read_text(encoding='utf-8'))
assert [182, 'aiVehIds', 383, 'aiVehIds', False] in flow['graphs']['35']['links'], "Graph 35 must pass aiVehIds to transition node 383"
assert [8100002, 'aiVehIds', 81, 'aiVehIds', False] in flow['graphs']['46']['links'], "Graph 46 must pass aiVehIds to transition node 81"
assert [206, 'aiVehIds', 8100004, 'vehicleIds', False] in flow['graphs']['49']['links'], "Graph 49 must feed aiVehIds to gt3MissionPilotNode"

# 2. Test Lua runtime lifecycle
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().missionFolder = '/' + mission.relative_to(root).as_posix()

# Setup mocks
lua.execute('''
package.path = package.path .. ";./lua/ge/extensions/?.lua;./lua/common/?.lua;./lua/vehicle/?.lua"

function serialize(t)
    if type(t)=='string' then return string.format('%q',t) end
    if type(t)~='table' then return tostring(t) end
    local parts={};for k,val in pairs(t) do parts[#parts+1]='['..serialize(k)..']='..serialize(val) end
    return '{'..table.concat(parts,',')..'}'
end
function log() end

be = {
    _playerVehId = 7,
    getPlayerVehicleID = function(self, idx) return self._playerVehId end,
    getObjectByID = function(self, id)
        if id == 7 or id == 101 or id == 102 then
            return {
                getID = function() return id end,
                isPlayerControlled = function() return id == 7 end,
                getVelocity = function() return {x=0,y=0,z=0,length=function() return 0 end} end,
                getPosition = function() return {x=0,y=0,z=0,squaredDistance=function() return 0 end} end,
                queueLuaCommand = function() end
            }
        end
        return nil
    end
}

function getAllVehicles()
    return {
        be:getObjectByID(7),
        be:getObjectByID(101),
        be:getObjectByID(102)
    }
end

extensions = {
    load = function(name)
        local ok, mod = pcall(require, name)
        if ok then extensions[name] = mod return mod end
    end
}
''')

# Test constructor
ctor = lua.execute((mission / 'constructor.lua').read_text(encoding='utf-8'))()
m_inst = lua.table_from({'missionFolder': lua.globals().missionFolder})
assert ctor.getFgPath(m_inst).endswith('/gt3Race.flow.json')
assert ctor.fgPath == 'gt3Race.flow.json'

# Test script.lua
script_fn = lua.execute((mission / 'script.lua').read_text(encoding='utf-8'))
script_inst = script_fn(lua.table_from({'mission': m_inst}))
assert script_inst.onMissionStart is not None
assert script_inst.onCountdownEnded is not None
assert script_inst.onMissionEnd is not None

# Test gt3RaceControl auto-discovery in Lua
ctrl = lua.require('gt3RaceControl')
assert ctrl is not None

# Simulate mission start with player 7 and opponents 101, 102
ctrl.onCountdownStarted()
state = ctrl.getState()
veh_ids = [v.id for v in state.vehicles.values()]
assert 7 not in veh_ids, "Player vehicle (7) must NEVER be an opponent"
assert 101 in veh_ids, "Opponent 101 must be auto-discovered"
assert 102 in veh_ids, "Opponent 102 must be auto-discovered"

for v in state.vehicles.values():
    assert v.phase == 'staged', f"Vehicle {v.id} should be staged during countdown"

# Green flag / race start
ctrl.onCountdownEnded()
state = ctrl.getState()
for v in state.vehicles.values():
    assert v.phase == 'racing', f"Vehicle {v.id} should be racing after green flag"

# Clean finish / end of mission
ctrl.onClientEndMission()
state = ctrl.getState()
assert len(list(state.vehicles.values())) == 0, "All vehicles must be released after mission end"

print("PASS automatic opponent discovery, flowgraph transition wiring, and green-flag lifecycle")
