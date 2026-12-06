"""Start the provided Scintilla mission vehicle, never the freeroam default.

Requires Nordschleife already loaded. Use --solo for a normal one-car garage.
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
local gridSize,solo,restartActive,paceProfile=...
local manager=gameplay_missions_missionManager
local foreground=manager.getForegroundMissionId()
local current=foreground and gameplay_missions_missions.getMissionById(foreground)
assert(not (current and current.script and current.script.raceActive) or restartActive,
  'Race active; preserve running capture')
local data=assert(m.missionTypeData)
if gridSize then
  m.gt3ValidationGridDefaults=m.gt3ValidationGridDefaults or {racerCount=data.racerCount,playerStartIndex=data.playerStartIndex}
  data.racerCount,data.playerStartIndex=gridSize-1,gridSize
elseif m.gt3ValidationGridDefaults then
  data.racerCount=m.gt3ValidationGridDefaults.racerCount
  data.playerStartIndex=m.gt3ValidationGridDefaults.playerStartIndex
  m.gt3ValidationGridDefaults=nil
end
m.gt3ValidationGridSize=gridSize
package.loaded[m.missionFolder..'/script']=nil
if extensions.gt3SessionFlow then extensions.reload('gt3SessionFlow') end
local settings=deepcopy(m.lastUserSettings or {})
settings.setupModuleVehicles=1
settings.gt3SoloSession=solo
settings.gt3SoloPaceProfile=paceProfile
settings.gt3SoloPaceProfileRequested=true
if current and current.script and current.script.stopFullTelemetry then
  current.script:stopFullTelemetry('mission_relaunch')
end
if foreground then
  manager.startFromWithinMission(m,settings,false)
  -- MCP launches can complete this handoff without an active fade UI.
  manager.onScreenFadeState(1)
else
  manager.startWithFade(m,settings)
end
return jsonEncode({requestedMission=id,providedVehicleIndex=1,soloSession=solo,paceProfile=paceProfile})
"""

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    modes=parser.add_mutually_exclusive_group()
    modes.add_argument('--grid-cars', type=int, choices=range(3,7), help='use the legacy validation grid')
    modes.add_argument('--solo', action='store_true', help='start a one-car garage and rolling session')
    parser.add_argument('--pace-profile', choices=('stable', 'attack'), default='stable',
                        help='select the same driving profile for every AI in this mission')
    parser.add_argument('--restart-active', action='store_true', help='flush the active capture and relaunch the mission')
    args=parser.parse_args()
    # Mission teardown can restore the saved freeroam Vivace. Replace that
    # fallback too, then verify the actual active player before requesting start.
    level=call('run_lua',{'code':'return getCurrentLevelIdentifier()'})
    if level!='gheo_nordschleife_2026':
        raise SystemExit('Nordschleife must finish loading before spawning or starting the mission')
    foreground=call('run_lua', {'code': 'return gameplay_missions_missionManager.getForegroundMissionId() or false'})
    if foreground is False:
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
    grid=str(args.grid_cars) if args.grid_cars else 'nil'
    solo=str(args.solo).lower()
    restart=str(args.restart_active).lower()
    print(call('run_lua',{'code':f'return (function(...)\n{CODE}\nend)({grid},{solo},{restart},"{args.pace_profile}")'}))
