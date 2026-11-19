"""Run a paired Scintilla GT3 battle on the Nordschleife to test Phase 2 racecraft."""
import json
import time
import shutil
import sys
from pathlib import Path
from beamng_native_mcp import call
from watch_gt3_surface_check import tail_sample

ROOT = Path(__file__).resolve().parents[1]
USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'


def lua(code):
    return call('run_lua', {'code': code})


def main():
    seconds = 120
    if len(sys.argv) > 1:
        seconds = float(sys.argv[1])

    print("Step 1: Staging scenario...")
    stage_code = """
    gameplay_missions_missionManager.stopForegroundMissionInstantly()
    if simTimeAuthority then simTimeAuthority.pause(false); simTimeAuthority.set(1) end
    local id = 'gheo_nordschleife_2026/aiRace/001-Scintilla'
    local m = gameplay_missions_missions.getMissionById(id)
    if not m then return 'mission object not found' end
    gameplay_missions_missionManager.startAsScenario(m)
    return 'staged'
    """
    lua(stage_code)

    inspect_code = (ROOT / 'tools/inspect_gt3_surface_runtime.lua').read_text()
    staged = False
    for i in range(30):
        time.sleep(1.5)
        state = lua(inspect_code)
        if state.get('buttons') and not state.get('raceActive') and state.get('aiVehicles'):
            staged = True
            break
        print(f"[{i+1}/30] Waiting for staging...")

    if not staged:
        print("Failed to stage grid", file=sys.stderr)
        sys.exit(1)

    print("Step 2: Identifying Scintilla racers...")
    veh_code = """
    local out = {}
    for i = 0, be:getObjectCount() - 1 do
        local v = be:getObject(i)
        if v:getJBeamFilename() == 'scintilla' then
            v:setActive(1)
            out[#out+1] = v:getID()
        end
    end
    return jsonEncode(out)
    """
    res = lua(veh_code)
    scintilla_ids = json.loads(res) if isinstance(res, str) else res
    print(f"Found {len(scintilla_ids)} Scintillas: {scintilla_ids}")
    if len(scintilla_ids) < 2:
        print("Need at least 2 Scintillas for battle test", file=sys.stderr)
        sys.exit(1)

    racer_ids = scintilla_ids[:2]
    leader_id, chaser_id = racer_ids[0], racer_ids[1]

    print("Step 3: Configuring GT3 Native AI and racecraft on both cars...")
    config_code = f"""
    local m = gameplay_missions_missions.getMissionById('gheo_nordschleife_2026/aiRace/001-Scintilla')
    local s = m and m.script
    s.aiVehIds = {{{racer_ids[0]}, {racer_ids[1]}}}
    s.playerVehicleId = {racer_ids[0]}

    local calib = jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/matched_coast_calibration.json')
    for _, id in ipairs({{{racer_ids[0]}, {racer_ids[1]}}}) do
        local v = be:getObjectByID(id)
        if v then
            v:setActive(1)
            v:queueLuaCommand("ai.setMode('manual'); ai.startFollowing()")
            v:queueLuaCommand("ai.setParameters({{gt3RaceEnabled=true, gt3SurfaceForceEnabled=true, gt3SurfaceCornerBudgetEnabled=true, gt3FrontVelocityConnectionEnabled=true, gt3LineTrackingEnabled=true, gt3TirePeakBudgetEnabled=true, gt3NativePowerPaceEnabled=true, gt3ClearAirPaceEnabled=true, gt3OpeningLineRepairEnabled=true, gt3SurfaceGripReserveOverride=1.0}})")
            v:queueLuaCommand("if ai.setGt3CoastCalibration then ai.setGt3CoastCalibration(jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/matched_coast_calibration.json'),'scintilla','sro_gt3_sequential') end")
        end
    end
    return true
    """
    lua(config_code)

    print("Step 4: Starting race...")
    lua((ROOT / 'tools/start_observed_gt3_grid.lua').read_text())
    call('resume_physics')
    start_telemetry_code = """
    local m = gameplay_missions_missions.getMissionById('gheo_nordschleife_2026/aiRace/001-Scintilla')
    local s = m and m.script
    if s and not s.fullTelemetryRunId then
        s:startFullTelemetry()
    end
    if simTimeAuthority and simTimeAuthority.getPause() then
        simTimeAuthority.pause(false)
        simTimeAuthority.set(1)
    end
    return s and s.fullTelemetryRunId or 'no_run_id'
    """
    res_run = lua(start_telemetry_code)
    print("Telemetry launch response:", res_run)

    run_id = None
    for attempt in range(25):
        time.sleep(0.5)
        active = lua("local s=gameplay_missions_missions.getMissionById('gheo_nordschleife_2026/aiRace/001-Scintilla').script; return jsonEncode({run=s.fullTelemetryRunId, error=s.launchError})")
        if isinstance(active, str):
            try:
                active = json.loads(active)
            except Exception:
                active = {}
        run_id = active.get('run') if isinstance(active, dict) else None
        if run_id:
            break

    print(f"Race started! Telemetry Run ID: {run_id}")
    started = time.monotonic()
    last_print = started
    baselines = {}
    overtake_count = 0
    current_leader = None
    dmg1, dmg2 = 0.0, 0.0

    while time.monotonic() - started < seconds:
        time.sleep(1.0)
        call('resume_physics')
        lua("if simTimeAuthority and simTimeAuthority.getPause() then simTimeAuthority.pause(false); simTimeAuthority.set(1) end; return true")
        samples = {}
        for vid in racer_ids:
            row = tail_sample(USER / f'gt3_fulltelemetry_{run_id}_veh_{vid}.jsonl')
            if row:
                samples[vid] = row
                if vid not in baselines and isinstance(row.get('engineDamageSum'), (int, float)):
                    baselines[vid] = row['engineDamageSum']

        if len(samples) >= 2 and time.monotonic() - last_print >= 5:
            last_print = time.monotonic()
            v1, v2 = samples[racer_ids[0]], samples[racer_ids[1]]
            
            # Position & gap
            n1, n2 = v1.get('nearestNodeId', 0), v2.get('nearestNodeId', 0)
            spd1, spd2 = v1.get('speedKph', 0), v2.get('speedKph', 0)
            mode1 = v1.get('racecraftMode', 'racing_line')
            mode2 = v2.get('racecraftMode', 'racing_line')
            atk1, def1 = v1.get('racecraftAttacking', False), v1.get('racecraftDefending', False)
            atk2, def2 = v2.get('racecraftAttacking', False), v2.get('racecraftDefending', False)
            dmg1 = (v1.get('engineDamageSum', 0) or 0) - (baselines.get(racer_ids[0], 0) or 0)
            dmg2 = (v2.get('engineDamageSum', 0) or 0) - (baselines.get(racer_ids[1], 0) or 0)

            leader = racer_ids[0] if n1 >= n2 else racer_ids[1]
            if current_leader and leader != current_leader:
                overtake_count += 1
                print(f">>> OVERTAKE DETECTED! Veh {leader} passed Veh {current_leader} at Node {max(n1, n2)}! <<<")
            current_leader = leader

            status = {
                'simTime': round(v1.get('simTime', 0), 1),
                'car1': {'id': racer_ids[0], 'node': n1, 'speed': round(spd1, 1), 'mode': mode1, 'atk': atk1, 'def': def1, 'dmgDelta': round(dmg1, 2)},
                'car2': {'id': racer_ids[1], 'node': n2, 'speed': round(spd2, 1), 'mode': mode2, 'atk': atk2, 'def': def2, 'dmgDelta': round(dmg2, 2)},
                'nodeGap': abs(n1 - n2),
                'leader': current_leader,
                'overtakes': overtake_count
            }
            print(json.dumps(status), flush=True)

            if dmg1 > 5 or dmg2 > 5:
                print(f"DAMAGE DETECTED: car1={dmg1}, car2={dmg2}! Stopping battle.", file=sys.stderr)
                break

    call('pause_physics')
    print(f"Battle run complete. Total overtakes: {overtake_count}. Damage: Car 1 delta = {dmg1:.2f}, Car 2 delta = {dmg2:.2f}")


if __name__ == '__main__':
    main()
