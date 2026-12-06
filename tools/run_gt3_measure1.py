"""Measure an attack-profile field on the same rolling grid and recorder as WP0."""
import argparse
import hashlib
import json
import time
from datetime import datetime, timezone

from brake_census import SURFACE, rows, segment_summary, track_length
from run_gt3_solo_reference import CONTEXT, MISSION, ROOT, USER_ROOT, lua, save, telemetry_metrics, utc_now

REPORT_ROOT = ROOT / 'reports/wp1_wp2_measure1'
BASELINE = 432.95000645146
MEASURE_1 = 421.05000627413
MEASURE_2 = 465.350006934255

SNAPSHOT = CONTEXT + """
local cars,stock={},f and f.timingNode and f.timingNode.race
local finished=f and f.finishedState
local results={}
for _,v in ipairs(finished and finished.vehicles or {}) do results[v.id]=v end
for _,vid in ipairs(f and f.ids or {}) do
  local t=s.timing and s.timing[vid] or results[vid] or {}
  local v=be:getObjectByID(vid)
  local stockState=stock and stock.states[vid]
  local last=stockState and stockState.historicTimes[#stockState.historicTimes]
  local retirement=s.retirements and s.retirements[vid]
  cars[#cars+1]={id=vid,lastLap=t.lastLap,lastLapNo=t.lastLapNo,lastSectors=t.lastSectors,
    lapStart=t.lapStart,stockLastLap=last and last.duration,node=s.lastNode[vid],
    stockActive=stockState and stockState.active,stockDnf=stockState and stockState.isDNF,
    stockComplete=stockState and stockState.complete,
    speedKph=v and v:getVelocity():length()*3.6,retirement=retirement or (t.dnf and t.retirementReason)}
end
return jsonEncode({mission=id,phase=f and f.phase,ready=f and f.ready,waiting=f and f.waiting,
  halted=f and f.halted,error=f and f.error,green=f and f.green,token=f and f.token,
  activeIds=live,ids=f and f.ids,recordedIds=s and s.fullTelemetryIds,
  runId=s and s.fullTelemetryRunId,clock=finished and finished.raceTime or s and s.raceClock,
  player=player,cars=cars,profile=s and s.gt3SoloPaceProfile,receipts=f and f.measure1Receipts})
"""

START = CONTEXT + """
assert(id==mission and s and not s.soloSession and not m.gt3ValidationGridSize
  and s.gt3SoloPaceProfile=='attack','Expected normal three-car attack mission')
assert(f and f.phase=='GARAGE_WARMUP' and f.ready and not f.waiting,'Garage is not ready')
assert(car and #live==3 and #f.ids==3,'Expected three active cars')
assert(not s.fullTelemetryIds,'An existing recorder is active')
for _,vid in ipairs(f.ids) do
  local v=be:getObjectByID(vid)
  assert(v and v:getActive() and v:getJBeamFilename()=='scintilla','Field vehicle mismatch')
end
assert(f:setDriverMode('ai'),'Could not select AI driver')
s.gt3FullHzLimit=1
s:startFullTelemetry()
local prepare=f.prepareRolling
f.measure1Receipts={}
f.prepareRolling=function(flow)
  flow.prepareRolling=nil
  prepare(flow)
  for _,slot in ipairs(flow.slots) do
    local callback=string.format([[
      local g=gameplay_missions_missions.getMissionById(%q)
      local f=g and g.script and g.script.sessionFlow
      if f and f.token==%d then
        f.measure1Receipts[tostring(%d)]=]],id,flow.token,slot.id)
    slot.car:queueLuaCommand(string.format([[
      local p=ai.getParameters()
      local surface=ai._gt3Surface and ai._gt3Surface.profile
      local steering=surface and surface.steeringCalibration
      local planner=ai._gt3SoloPlanner
      local receipt={profile=p.gt3SoloPaceProfile,grip=p.gt3SoloGripReserve,
        planner=planner and (p.gt3SoloPaceProfile=='attack' and planner.attackRevision or planner.revision),
        aiVersion=ai.gt3NativeRaceVersion,
        surfaceReference=steering and steering.referenceSha256,
        surfaceLoaded=surface~=nil}
      obj:queueGameEngineLua(%q..serialize(receipt)..' end')
    ]],callback))
  end
end
local accepted=s.fullTelemetryIds and #s.fullTelemetryIds==3 and f:requestStart()
return jsonEncode({runId=s.fullTelemetryRunId,ids=f.ids,player=player,token=f.token,startAccepted=accepted})
"""


def settle_pending_setup():
    state = lua(CONTEXT + """
assert(f and f.phase=='GARAGE_WARMUP' and f.ready and not f.waiting,'Garage is not ready')
assert(not s.fullTelemetryIds,'An existing recorder is active')
local _,pending=f:pendingSetupVars()
assert(not pending or f:applySetupReload(),'Could not apply pending garage setup')
return jsonEncode({token=f.token,pending=pending})
""")
    if not state['pending']:
        return
    for _ in range(30):
        time.sleep(1)
        garage = lua(SNAPSHOT)
        if garage.get('token') != state['token'] or garage.get('error'):
            break
        if garage.get('ready') and not garage.get('waiting'):
            return
    raise RuntimeError('Garage setup did not finish before telemetry start')


def observe(attempt, journal, timeout):
    started = time.monotonic()
    latest = None
    last_attempt_state = None
    pending = set(attempt['ids'])
    outcomes = {}
    errors = 0
    while time.monotonic() - started < timeout:
        try:
            latest = lua(SNAPSHOT)
        except (RuntimeError, OSError) as error:
            errors += 1
            journal.write(json.dumps({'utc': utc_now(), 'bridgeError': str(error)}) + '\n')
            journal.flush()
            if errors >= 4:
                return 'bridge_unavailable', latest, outcomes
            time.sleep(2)
            continue
        errors = 0
        journal.write(json.dumps(dict(latest, utc=utc_now())) + '\n')
        journal.flush()
        if latest.get('token') != attempt['token']:
            return 'session_replaced', last_attempt_state or latest, outcomes
        last_attempt_state = latest
        for car in latest.get('cars', []):
            if car['id'] in pending and (car.get('lastLapNo') == 1 or car.get('retirement')):
                pending.remove(car['id'])
                outcomes[car['id']] = dict(car, observedClock=latest.get('clock'))
        if not pending or latest.get('phase') == 'FINISHED':
            return ('field_observed' if any(car.get('lastLap') for car in outcomes.values())
                    else 'field_dnf'), latest, outcomes
        if latest.get('halted') or latest.get('error'):
            return 'rollout_failed', latest, outcomes
        time.sleep(2)
    return 'timeout', latest, outcomes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--timeout', type=float, default=1800, help='wall seconds to observe')
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--measure2', action='store_true', help='record a WP4 comparison against WP0 and MEASURE 1')
    modes.add_argument('--awareness', action='store_true', help='record a WP5 comparison against the earlier field runs')
    args = parser.parse_args()
    report_root = ROOT / 'reports/wp4_whole_track/field' if args.measure2 else REPORT_ROOT
    if args.awareness:
        report_root = ROOT / 'reports/wp5_awareness/field'
    report = report_root / datetime.now(timezone.utc).strftime('attempt_%Y%m%dT%H%M%SZ_%f')
    report.mkdir(parents=True)
    result = {'requestedAt': utc_now(), 'baselineLapSeconds': BASELINE,
              'surfaceSha256': hashlib.sha256(SURFACE.read_bytes()).hexdigest(),
              'surfaceProviderSha256': hashlib.sha256((ROOT / 'lua/common/gt3/nativeSurface650.lua').read_bytes()).hexdigest()}
    if args.measure2 or args.awareness:
        result['measure1LapSeconds'] = MEASURE_1
    if args.awareness:
        result['measure2LapSeconds'] = MEASURE_2
    print(report, flush=True)
    cars = {}
    rates = {}
    try:
        if args.awareness:
            settle_pending_setup()
        save(report / 'garage.json', lua(SNAPSHOT))
        result.update(lua(CONTEXT + f'local mission={json.dumps(MISSION)}\n' + START))
        run = result['runId']
        print(json.dumps(result), flush=True)
        manifest_path = USER_ROOT / f'gt3_fulltelemetry_{run}_manifest.json'
        manifest = json.loads(manifest_path.read_bytes())
        save(report / 'manifest.json', manifest)
        assert sorted(car['sampleHz'] for car in manifest['vehicles']) == [5, 25, 25]
        assert sorted(car['id'] for car in manifest['vehicles']) == sorted(result['ids'])
        rates = {car['id']: car['sampleHz'] for car in manifest['vehicles']}
        save(report / 'attempt.json', result)
        if result['startAccepted']:
            with (report / 'phases.jsonl').open('w', encoding='utf-8') as journal:
                result['outcome'], result['finalState'], cars = observe(result, journal, args.timeout)
        else:
            result['outcome'] = 'start_rejected'
    except (ValueError, KeyError, TypeError, RuntimeError, OSError, AssertionError) as error:
        result.update(outcome='harness_error', error=str(error) or 'manifest did not match WP0 conditions')
    finally:
        if result.get('runId'):
            try:
                capture = 'awareness' if args.awareness else 'measure2' if args.measure2 else 'measure1'
                lua(CONTEXT + f"""if s and s.fullTelemetryRunId=={json.dumps(run)} then
                  s:stopFullTelemetry('{capture}_complete') end; return true""")
                time.sleep(2)
            except (RuntimeError, OSError) as error:
                result['stopError'] = str(error)
            latest = result.get('finalState') or {}
            timed = {item['id']: item for item in latest.get('cars', [])}
            result['cars'] = []
            for vehicle in result['ids']:
                car = dict(cars.get(vehicle) or timed.get(vehicle) or {'id': vehicle},
                           sampleHz=rates.get(vehicle))
                path = USER_ROOT / f'gt3_fulltelemetry_{run}_veh_{vehicle}.jsonl'
                if not path.is_file():
                    result['cars'].append(car)
                    continue
                try:
                    lap = car.get('lastLap')
                    finish = car.get('lapStart') if lap else car.get('observedClock', latest.get('clock'))
                    start = finish - lap if lap else car.get('lapStart')
                    car['telemetry'] = telemetry_metrics(path, finish, start)
                    if rates.get(vehicle) == 25:
                        samples = [row for row in rows(path) if finish is None or row.get('missionSimTime') is None
                                   or row['missionSimTime'] + (row.get('contextAgeSim') or 0) <= finish]
                        if len(samples) >= 2:
                            census = segment_summary(samples, track_length(), complete=lap is not None)
                            save(report / f'census_{vehicle}.json', census)
                            del census['brakeOnsets']
                            car['census'] = census
                    if (args.measure2 or args.awareness) and lap:
                        official = [row for row in rows(path) if row.get('missionSimTime') is not None
                                    and start <= row['missionSimTime'] + (row.get('contextAgeSim') or 0) <= finish]
                        if len(official) >= 2:
                            timed_census = segment_summary(official, track_length(), complete=True,
                                                           maximum_sample_interval=2.5/rates[vehicle])
                            save(report / f'timed_census_{vehicle}.json', timed_census)
                            del timed_census['brakeOnsets']
                            car['timedCensus'] = timed_census
                    car['deltaVsWp0Seconds'] = lap - BASELINE if lap else None
                    if args.measure2 or args.awareness:
                        car['deltaVsMeasure1Seconds'] = lap - MEASURE_1 if lap else None
                    if args.awareness:
                        car['deltaVsMeasure2Seconds'] = lap - MEASURE_2 if lap else None
                except (ValueError, OSError) as error:
                    car['collectionError'] = str(error)
                result['cars'].append(car)
        save(report / 'result.json', result)
    print(json.dumps(result), flush=True)
    return 0 if any(car.get('lastLap') for car in cars.values()) else 1


if __name__ == '__main__':
    raise SystemExit(main())
