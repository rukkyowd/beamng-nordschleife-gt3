"""Run a 6-car Civetta Scintilla GT3 multi-car battle on the Nordschleife."""
import json
import time
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'

sys.path.insert(0, str(ROOT / 'tools'))
from beamng_native_mcp import call
from watch_gt3_surface_check import tail_sample


def lua(code):
    return call('run_lua', {'code': code})


def main():
    duration = 150.0
    if len(sys.argv) > 1:
        duration = float(sys.argv[1])

    print("Step 1: Inspecting staged 6-car grid...", flush=True)
    inspect_code = """
    local m = gameplay_missions_missions.getMissionById('gheo_nordschleife_2026/aiRace/001-Scintilla')
    local s = m and m.script
    local out = {}
    for _, id in ipairs(s.aiVehIds or {}) do
        local r = s.vehicleRosterMap and s.vehicleRosterMap[id] or {}
        out[#out+1] = {
            id = id,
            driverName = r.driverName or ('Car ' .. id),
            carNumber = r.carNumber or tostring(id)
        }
    end
    return jsonEncode({grid=out, player=s.playerVehicleId, raceActive=s.raceActive})
    """
    res = lua(inspect_code)
    grid_info = json.loads(res) if isinstance(res, str) else res
    grid = grid_info.get('grid', [])
    racer_ids = [c['id'] for c in grid]
    
    print(f"Staged Grid ({len(grid)} racers):", flush=True)
    for idx, c in enumerate(grid):
        print(f"  P{idx+1}: {c['driverName']} (#{c['carNumber']}) [ID: {c['id']}]", flush=True)

    if len(racer_ids) < 3:
        print(f"Error: expected at least 5-6 racers, found {len(racer_ids)}", file=sys.stderr)
        sys.exit(1)

    print("\nStep 2: Configuring GT3 Native AI with aggression profile on all 6 cars...", flush=True)
    # Aggression gradient to encourage passing and hunting from the rear
    agg_profiles = {
        0: {"agg": 1.25, "tf": 2.05},  # P1: A. Rossi (disciplined pole pace)
        1: {"agg": 1.30, "tf": 2.10},  # P2: L. Weber
        2: {"agg": 1.25, "tf": 2.05},  # P3: M. Jager
        3: {"agg": 1.40, "tf": 2.15},  # P4: T. Carter (aggressive hunter)
        4: {"agg": 1.35, "tf": 2.10},  # P5: K. Burton
        5: {"agg": 1.45, "tf": 2.20},  # P6: R. Voss (hard charger from the back)
    }

    config_code = """
    local m = gameplay_missions_missions.getMissionById('gheo_nordschleife_2026/aiRace/001-Scintilla')
    local s = m and m.script
    local ids = {%(ids_csv)s}
    s.aiVehIds = ids

    for idx, id in ipairs(ids) do
        local v = be:getObjectByID(id)
        if v then
            v:setActive(1)
            v:queueLuaCommand("ai.setMode('manual'); ai.startFollowing()")
            v:queueLuaCommand("ai.setParameters({gt3RaceEnabled=true, gt3SurfaceForceEnabled=true, gt3SurfaceCornerBudgetEnabled=true, gt3FrontVelocityConnectionEnabled=true, gt3LineTrackingEnabled=true, gt3TirePeakBudgetEnabled=true, gt3NativePowerPaceEnabled=true, gt3ClearAirPaceEnabled=true, gt3OpeningLineRepairEnabled=true, gt3SurfaceGripReserveOverride=1.0})")
            v:queueLuaCommand("if ai.setGt3CoastCalibration then ai.setGt3CoastCalibration(jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/matched_coast_calibration.json'),'scintilla','sro_gt3_sequential') end")
        end
    end
    return true
    """ % {'ids_csv': ','.join(str(x) for x in racer_ids)}
    lua(config_code)

    # Set individual aggression values
    for idx, vid in enumerate(racer_ids):
        prof = agg_profiles.get(idx, {"agg": 1.30, "tf": 2.10})
        tune_code = f"""
        local v = be:getObjectByID({vid})
        if v then
            v:queueLuaCommand("ai.setAggression({prof['agg']}); ai.setParameters({{turnForceCoef={prof['tf']}}})")
        end
        return true
        """
        lua(tune_code)

    print("\nStep 3: Launching race start sequence...", flush=True)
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
    return s and s.fullTelemetryRunId or 'pending'
    """
    res_run = lua(start_telemetry_code)
    print("Telemetry launch response:", res_run, flush=True)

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

    print(f"GREEN FLAG! 6-Car Battle is LIVE! Run ID: {run_id}", flush=True)
    started = time.monotonic()
    last_print = started
    baselines = {}
    overtakes = 0
    prev_ranks = list(racer_ids)

    while time.monotonic() - started < duration:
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

        if len(samples) >= len(racer_ids) and time.monotonic() - last_print >= 5.0:
            last_print = time.monotonic()

            # Rank by nearestNodeId (handling lap wraps if needed)
            ranked = sorted(racer_ids, key=lambda vid: samples[vid].get('nearestNodeId', 0), reverse=True)

            # Check for rank changes (overtakes)
            for pos, vid in enumerate(ranked):
                old_pos = prev_ranks.index(vid) if vid in prev_ranks else pos
                if old_pos > pos:
                    overtakes += (old_pos - pos)
                    driver = next((c['driverName'] for c in grid if c['id'] == vid), f"Car {vid}")
                    overtaken_vid = prev_ranks[pos]
                    overtaken_driver = next((c['driverName'] for c in grid if c['id'] == overtaken_vid), f"Car {overtaken_vid}")
                    node = samples[vid].get('nearestNodeId', 0)
                    sector = samples[vid].get('sectorName', '')
                    print(f"\n⚡ OVERTAKE! {driver} passes {overtaken_driver} for P{pos+1} at Node {node} ({sector})!", flush=True)

            prev_ranks = list(ranked)

            sim_t = round(samples[ranked[0]].get('simTime', 0), 1)
            leader_vid = ranked[0]
            leader_node = samples[leader_vid].get('nearestNodeId', 0)
            sector = samples[leader_vid].get('sectorName', '')

            print(f"\n--- [T={sim_t}s | Sector: {sector} | Overtakes so far: {overtakes}] ---", flush=True)
            for pos, vid in enumerate(ranked):
                s = samples[vid]
                c_meta = next((c for c in grid if c['id'] == vid), {'driverName': f'Car {vid}', 'carNumber': '?'})
                node = s.get('nearestNodeId', 0)
                spd = round(s.get('speedKph', 0), 1)
                dmg = round((s.get('engineDamageSum', 0) or 0) - (baselines.get(vid, 0) or 0), 2)
                mode = s.get('racecraftMode', 'line')
                gap_nodes = leader_node - node
                print(f"  P{pos+1}: #{c_meta['carNumber']} {c_meta['driverName']:<12} | {spd:>5.1f} km/h | Node {node:>4} (Gap: {gap_nodes:>2} nodes) | Mode: {mode:<12} | Dmg: {dmg:.2f}", flush=True)

    call('pause_physics')
    print(f"\n==========================================", flush=True)
    print(f"6-Car Battle Completed! Total Overtakes Observed: {overtakes}", flush=True)
    print(f"==========================================", flush=True)


if __name__ == '__main__':
    main()
