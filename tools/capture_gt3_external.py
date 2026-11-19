"""Poll all mission participants through BeamNG's native MCP for cross-validation."""
import argparse
import datetime
import json
import time
from pathlib import Path
from beamng_native_mcp import call

MISSION = 'gheo_nordschleife_2026/aiRace/001-Scintilla'
STATE = '''local id=gameplay_missions_missionManager.getForegroundMissionId();
local m=id and gameplay_missions_missions.getMissionById(id); local s=m and m.script;
local states={}; if m and m.mgr then for _,st in pairs(m.mgr.states.states) do if st.active then states[#states+1]=st.name end end end;
return jsonEncode({mission=id,race=s and s.raceActive,player=s and s.playerVehicleId,ai=s and s.aiVehIds,runId=s and s.fullTelemetryRunId,nodes=s and s.lastNode,states=states})'''


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--seconds', type=float, default=1200)
    p.add_argument('--interval', type=float, default=5)
    args = p.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    start = time.monotonic()
    failures = 0
    with args.output.open('a', encoding='utf-8') as stream:
        while time.monotonic()-start < args.seconds:
            stamp = datetime.datetime.now(datetime.timezone.utc).isoformat()
            try:
                race = call('run_lua', {'code': STATE})
                if not isinstance(race, dict) or race.get('mission', '').lower() != MISSION.lower():
                    stream.write(json.dumps({'type': 'status', 'utc': stamp, 'race': race})+'\n'); stream.flush()
                    print('Mission absent; capture stopped', flush=True); break
                ids = list(dict.fromkeys([race.get('player'), *(race.get('ai') or [])]))
                for vid in ids:
                    if vid is None:
                        continue
                    row = {'type': 'external', 'utc': stamp, 'requestMonotonic': time.monotonic(),
                           'runId': race.get('runId'), 'vehicleId': vid, 'source': 'beamng-game MCP get_vehicle'}
                    try:
                        row['state'] = call('get_vehicle', {'id': vid})
                    except Exception as exc:
                        row['error'] = str(exc)
                    row['responseMonotonic'] = time.monotonic()
                    stream.write(json.dumps(row, allow_nan=False)+'\n')
                stream.write(json.dumps({'type': 'status', 'utc': stamp, 'race': race})+'\n'); stream.flush()
                print(json.dumps({'runId': race.get('runId'), 'race': race.get('race'), 'nodes': race.get('nodes'), 'ids': ids}), flush=True)
                failures = 0
                if not race.get('race'):
                    break
            except Exception as exc:
                failures += 1
                stream.write(json.dumps({'type': 'error', 'utc': stamp, 'error': str(exc)})+'\n'); stream.flush()
                if failures >= 3:
                    print('Three consecutive MCP failures; monitoring ended', flush=True); break
            time.sleep(args.interval)


if __name__ == '__main__':
    main()
