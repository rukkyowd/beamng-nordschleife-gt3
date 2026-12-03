"""Start the provided Scintilla mission vehicle, never the freeroam default.

Requires Nordschleife already loaded. Refuses to interrupt an active race.
"""
import argparse
import time
from beamng_native_mcp import call

CODE="""
local id='gheo_nordschleife_2026/aiRace/001-Scintilla'
extensions.load('core_multiSpawn');extensions.load('gameplay_seatOccupants')
assert(core_multiSpawn,'Mission grid spawner unavailable')
local m=gameplay_missions_missions.getMissionById(id)
assert(m,'GT3 mission unavailable: load gheo_nordschleife_2026 first')
local gridSize=tonumber(...)
m.gt3ValidationGridSize=gridSize
if gridSize then
  local data=assert(m.missionTypeData)
  m.gt3ValidationGridDefaults=m.gt3ValidationGridDefaults or {racerCount=data.racerCount,playerStartIndex=data.playerStartIndex}
  data.racerCount,data.playerStartIndex=gridSize-1,gridSize
end
local foreground=gameplay_missions_missionManager.getForegroundMissionId()
local current=foreground and gameplay_missions_missions.getMissionById(foreground)
assert(not (current and current.script and current.script.raceActive),'Race active; preserve running capture')
package.loaded[m.missionFolder..'/script']=nil
local settings=deepcopy(m.lastUserSettings or {})
settings.setupModuleVehicles=1
if current and current.script and current.script.stopFullTelemetry then
  current.script:stopFullTelemetry('before_validation')
end
if foreground then
  gameplay_missions_missionManager.startFromWithinMission(m,settings,false)
else
  gameplay_missions_missionManager.startWithFade(m,settings)
end
return jsonEncode({requestedMission=id,providedVehicleIndex=1})
"""

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--grid-cars', type=int, choices=range(3,7))
    args=parser.parse_args()
    # Mission teardown can restore the saved freeroam Vivace. Replace that
    # fallback too, then verify the actual active player before requesting start.
    level=call('run_lua',{'code':'return getCurrentLevelIdentifier()'})
    if level!='gheo_nordschleife_2026':
        raise SystemExit('Nordschleife must finish loading before spawning or starting the mission')
    active=call('run_lua',{'code':"local id=gameplay_missions_missionManager.getForegroundMissionId();local m=id and gameplay_missions_missions.getMissionById(id);return m and m.script and m.script.raceActive or false"})
    if active is True:
        raise SystemExit('Race active; preserve running capture')
    call('spawn',{'model':'scintilla','config':'vehicles/scintilla/sro_gt3_sequential.pc','add':False})
    for _ in range(30):
        player=call('get_player_vehicle_id')
        vehicles=call('get_vehicles')
        if isinstance(vehicles,list) and any(v.get('id')==player and v.get('jbeam')=='scintilla' for v in vehicles):
            break
        time.sleep(1)
    else:
        raise SystemExit('Player Scintilla not confirmed; mission not started')
    call('run_lua', {'code': "local v=be:getPlayerVehicleID(0) and be:getObjectByID(be:getPlayerVehicleID(0)); if v then spawn.safeTeleport(v, vec3(-112.408, -2071.531, 387.409), quat(0.0258464, -0.0265206, -0.7156602, 0.6974662)) end"})
    argument=str(args.grid_cars) if args.grid_cars else 'nil'
    print(call('run_lua',{'code':f'return (function(...)\n{CODE}\nend)({argument})'}))
