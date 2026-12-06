"""Run unassisted one-car reference laps from the ready GT3 garage."""
import argparse
import hashlib
import json
import math
import os
import time
from datetime import datetime, timezone
from pathlib import Path

from beamng_native_mcp import call
from brake_census import SURFACE, rows, segment_summary, track_length

MISSION = 'gheo_nordschleife_2026/aiRace/001-Scintilla'
USER_ROOT = Path(os.environ['LOCALAPPDATA']) / 'BeamNG/BeamNG.drive/current'
ROOT = Path(__file__).resolve().parents[1]
REPORT_ROOT = ROOT / 'reports/solo-reference'
# The committed 100 m dwell baseline the newest verified lap produced. A
# run without it still reports its raw numbers, just no delta.
BASELINE = ROOT / 'docs/agent-work/ai-pace/baseline_20261206.json'

CONTEXT = """
local id=gameplay_missions_missionManager.getForegroundMissionId()
local m=id and gameplay_missions_missions.getMissionById(id)
local s=m and m.script
local f=s and s.sessionFlow
local player=s and s.playerVehicleId
local car=player and be:getObjectByID(player)
local live={}
for _,v in ipairs(getAllVehicles()) do
  if v:getActive() then live[#live+1]=v:getID() end
end
"""

SNAPSHOT = CONTEXT + """
local t=s and s.timing and s.timing[player]
local stock=f and f.timingNode and f.timingNode.race
local state=stock and stock.states[player]
local last=state and state.historicTimes[#state.historicTimes]
local finish=f and f.finishedState
local result
for _,v in ipairs(finish and finish.vehicles or {}) do
  if v.id==player then result=v;break end
end
t=t or result
return jsonEncode({
  mission=id,solo=s and s.soloSession,validation=m and m.gt3ValidationGridSize,
  paceProfile=s and s.gt3SoloPaceProfile,
  activeIds=live,vehicleId=player,model=car and car:getJBeamFilename(),
  token=f and f.token,phase=f and f.phase,ready=f and f.ready,slot=f and f.gridSlot,
  phaseSeconds=f and f.elapsed,waiting=f and f.waiting,prepared=f and f.prepared,
  gearConfirmed=f and f.gearReady[player],wheelsConfirmed=f and f.wheelsReady[player],
  stable=f and f.stable,green=f and f.green,lights=f and f.lights,
  rearmed=f and f.rearmed,formationLost=f and f.formationLost,distanceToLine=f and f.distanceToLine,
  halted=f and f.halted,error=f and f.error,blockers=f and f.blockers,ids=f and f.ids,
  driverChoice=f and f.driverMode,driver=s and s.playerDriver,raceActive=s and s.raceActive,
  runId=s and s.fullTelemetryRunId,recordedIds=s and s.fullTelemetryIds,
  clock=finish and finish.raceTime or s and s.raceClock,
  node=s and s.lastNode[player],speedKph=car and car:getVelocity():length()*3.6,
  retired=s and s.retirements and s.retirements[player],
  finishDnf=result and result.dnf,finishRetirementReason=result and result.retirementReason,
  paused=simTimeAuthority.getPause(),
  lastLap=t and t.lastLap,lastLapNo=t and t.lastLapNo,lastSectors=t and t.lastSectors,
  lapStart=t and t.lapStart,sector=t and t.sector,stockIds=stock and stock.vehIds,
  stockLap=state and state.currentLap,
  stockLastLap=last and last.duration,stockLastLapNo=last and last.lap+1,
  stockLastLapStart=last and last.beginTime,stockLastLapEnd=last and last.endTime,
  stockWaiting=state and state.waitingForRollingStart,
  appliedGripReserve=f and f.referenceGripReserve,appliedPaceBias=f and f.referencePaceBias,
})
"""

START = """
assert(id==mission and s and s.soloSession and not m.gt3ValidationGridSize,'Expected solo mission')
assert(s.gt3SoloPaceProfile==paceProfile,'Garage pace profile differs from the requested profile')
assert(f and f.phase=='GARAGE_WARMUP' and f.ready and not f.waiting,'Garage is not ready')
assert(car and car:getJBeamFilename()=='scintilla' and #live==1 and live[1]==player
  and #f.ids==1 and f.ids[1]==player and f.gridSlot==1,'Expected one supplied Scintilla')
assert(not s.fullTelemetryIds,'An existing recorder is active')
assert(f:setDriverMode('ai'),'Could not select AI driver')
s:startFullTelemetry()
local recorderReady=s.fullTelemetryIds and #s.fullTelemetryIds==1 and s.fullTelemetryIds[1]==player
local accepted=recorderReady and f:requestStart()
if accepted and (gripReserve or paceBias) then
  local prepare=f.prepareRolling
  f.prepareRolling=function(flow)
    flow.prepareRolling=nil
    prepare(flow)
    local acknowledge=string.format([[
      local g=gameplay_missions_missions.getMissionById(%q)
      local f=g and g.script and g.script.sessionFlow
      if f and f.token==%d then ]],id,flow.token)
    local function override(parameter,field,value)
      if value==nil then return end
      car:queueLuaCommand('ai.setParameters({'..parameter..'='..value..'});'..
        'obj:queueGameEngineLua('..string.format('%q',acknowledge..'f.'..field..'=')..
        '..tostring(ai.getParameters().'..parameter..').." end")')
    end
    override('gt3SoloGripReserve','referenceGripReserve',gripReserve)
    override('gt3ValidationPaceBias','referencePaceBias',paceBias)
  end
end
return jsonEncode({runId=s.fullTelemetryRunId,vehicleId=player,token=f.token,
  recordedIds=s.fullTelemetryIds,startAccepted=accepted})
"""


def start_code(grip_reserve, pace_profile, pace_bias=None):
    reserve = json.dumps(grip_reserve) if grip_reserve is not None else 'nil'
    bias = json.dumps(pace_bias) if pace_bias is not None else 'nil'
    return CONTEXT + f'local mission,gripReserve,paceProfile,paceBias={json.dumps(MISSION)},{reserve},{json.dumps(pace_profile)},{bias}\n' + START


def lua(code):
    return call('run_lua', {'code': code})


def utc_now():
    return datetime.now(timezone.utc).isoformat()


def save(path, data):
    path.write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')


def read_manifest(path, run, vehicle):
    manifest = json.loads(path.read_text(encoding='utf-8'))
    cars = manifest.get('vehicles') or []
    assert manifest['runId'] == run and len(cars) == 1, 'Manifest roster mismatch'
    assert cars[0]['id'] == vehicle and cars[0]['sampleHz'] == 25, 'Manifest Scintilla or rate mismatch'
    return cars[0]


def telemetry_metrics(path, clock_end, lap_start):
    # The vehicle recorder carries the governor clock and its age, so the
    # timed window can exclude the rollout and any samples after the finish.
    first_damage = maximum_damage = minimum_margin = None
    timed_damage = timed_maximum = timed_margin = None
    samples = off_track = timed_samples = timed_off_track = 0
    damage_samples = margin_samples = timed_damage_samples = timed_margin_samples = 0
    last_sample = end = None
    active_profiles, planner_revisions, configured_reserves = set(), set(), set()
    attack_support_samples = attack_preview_samples = attack_lift_samples = 0
    keepout_blocked = keepout_fade = corner_bonus = corner_support = 0
    would_support = keepout_suppressed = keepout_faded = 0
    maximum_dropped = 0
    entry_samples = timed_entry_samples = 0
    maximum_entry_fraction = 0
    pace_lines = {}
    resets = []
    if path.is_file():
        with path.open(encoding='utf-8') as stream:
            for line in stream:
                row = json.loads(line)
                if row.get('event') == 'vehicleReset':
                    resets.append(row['simTime'])
                if row['type'] == 'end':
                    end = row
                if row['type'] != 'sample' or row.get('missionSimTime') is None:
                    continue
                mission_clock = row['missionSimTime'] + (row.get('contextAgeSim') or 0)
                if clock_end is not None and mission_clock > clock_end:
                    continue
                samples += 1
                timed = lap_start is not None and mission_clock >= lap_start
                timed_samples += timed
                damage = row.get('engineDamageSum')
                planner = row.get('standaloneSoloPlanner') or {}
                if planner.get('paceProfile'):
                    active_profiles.add(planner['paceProfile'])
                if planner.get('plannerRevision'):
                    planner_revisions.add(planner['plannerRevision'])
                reserve = planner.get('gripReserveConfigured')
                if reserve is not None:
                    configured_reserves.add(round(reserve, 4))
                keepout = planner.get('cornerPaceKeepoutMargin')
                if keepout is not None:
                    if keepout <= 0:
                        keepout_blocked += 1
                    elif keepout < 1:
                        keepout_fade += 1
                corner_bonus += bool(planner.get('cornerGripBonus'))
                corner_support += bool(planner.get('cornerPaceSupport'))
                # Would-support is emitted for both profiles, so a stable lap
                # can report the support its keepouts removed.
                would = bool(planner.get('cornerPaceWouldSupport'))
                would_support += would
                if would and keepout is not None:
                    if keepout <= 0:
                        keepout_suppressed += 1
                    elif keepout < 1:
                        keepout_faded += 1
                dropped = row.get('droppedIntervals')
                if isinstance(dropped, int):
                    maximum_dropped = max(maximum_dropped, dropped)
                if planner.get('attackSupport'):
                    attack_support_samples += 1
                if planner.get('attackPreview'):
                    attack_preview_samples += 1
                    attack_lift_samples += bool(planner.get('coastingThroughCorner'))
                entry_fraction = planner.get('brakeEntryOverspeedFraction', 0)
                if entry_fraction > 0:
                    entry_samples += 1
                    timed_entry_samples += timed
                    maximum_entry_fraction = max(maximum_entry_fraction, entry_fraction)
                margin = planner.get('roadBodyMarginM')
                line_station = planner.get('paceLineStartStationM')
                if line_station is not None:
                    command, achieved = planner['lineOffsetM'], planner['offset']
                    line = pace_lines.setdefault(line_station, {
                        'commandPeakM': planner['paceLinePeakOffsetM'], 'commandReachedM': 0,
                        'achievedAtCommandPeakM': None, 'maximumTrackingErrorM': 0, 'trackingErrorSumM': 0,
                        'planMinimumMarginM': planner['paceLineMinimumPlanMarginM'],
                        'predictedExitGainMps': planner['paceLineExitSpeedGainMps'],
                        'minimumApprovedBodyMarginM': float('inf'), 'minimumForecastMarginM': float('inf'),
                        'samples': 0, 'timedSamples': 0, 'approvedOffTrackSamples': 0, 'ordinarySpeedPlanSamples': 0})
                    error = abs(achieved - command)
                    line['samples'] += 1
                    line['timedSamples'] += timed
                    line['ordinarySpeedPlanSamples'] += bool(planner.get('paceLineUsesOrdinarySpeedPlan'))
                    line['trackingErrorSumM'] += error
                    line['maximumTrackingErrorM'] = max(line['maximumTrackingErrorM'], error)
                    if abs(command) >= abs(line['commandReachedM']):
                        line['commandReachedM'] = command
                        line['achievedAtCommandPeakM'] = achieved
                    approved = planner['paceLineApprovedBodyMarginM']
                    line['minimumApprovedBodyMarginM'] = min(line['minimumApprovedBodyMarginM'], approved)
                    line['minimumForecastMarginM'] = min(line['minimumForecastMarginM'], planner['projectedEdgeMargin'])
                    line['approvedOffTrackSamples'] += approved < 0
                if damage is not None:
                    damage_samples += 1
                    first_damage = damage if first_damage is None else first_damage
                    maximum_damage = damage if maximum_damage is None else max(maximum_damage, damage)
                    if timed:
                        timed_damage_samples += 1
                        timed_damage = damage if timed_damage is None else timed_damage
                        timed_maximum = damage if timed_maximum is None else max(timed_maximum, damage)
                if margin is not None:
                    margin_samples += 1
                    minimum_margin = margin if minimum_margin is None else min(minimum_margin, margin)
                    off_track += margin < 0
                    if timed:
                        timed_margin_samples += 1
                        timed_margin = margin if timed_margin is None else min(timed_margin, margin)
                        timed_off_track += margin < 0
                last_sample = {key: row.get(key) for key in (
                    'simTime', 'missionSimTime', 'nearestNodeId', 'sectorName', 'speedKph',
                    'bodySlipAngleDeg', 'engineDamageSum')}
                last_sample.update(reason=planner.get('reason'), roadBodyMarginM=margin)
    for line in pace_lines.values():
        line['meanTrackingErrorM'] = line.pop('trackingErrorSumM') / line['samples']
    return {
        'racingSamples': samples, 'damageSamples': damage_samples, 'marginSamples': margin_samples,
        'firstEngineDamage': first_damage, 'peakEngineDamage': maximum_damage,
        'addedEngineDamage': maximum_damage - first_damage if first_damage is not None else None,
        'offTrackSamples': off_track, 'minimumRoadBodyMarginM': minimum_margin,
        'timedSamples': timed_samples, 'timedDamageSamples': timed_damage_samples,
        'timedMarginSamples': timed_margin_samples,
        'timedAddedEngineDamage': timed_maximum - timed_damage if timed_damage is not None else None,
        'timedOffTrackSamples': timed_off_track, 'timedMinimumRoadBodyMarginM': timed_margin,
        'vehicleResetsSimTime': resets, 'lastSample': last_sample, 'recorderFooter': end,
        'activePaceProfiles': sorted(active_profiles), 'plannerRevisions': sorted(planner_revisions),
        'configuredGripReserves': sorted(configured_reserves), 'maximumDroppedIntervals': maximum_dropped,
        'cornerPaceKeepoutBlockedSamples': keepout_blocked, 'cornerPaceKeepoutFadeSamples': keepout_fade,
        'cornerPaceBonusSamples': corner_bonus, 'cornerPaceSupportSamples': corner_support,
        'cornerPaceWouldSupportSamples': would_support,
        'cornerPaceKeepoutSuppressedSamples': keepout_suppressed,
        'cornerPaceKeepoutFadedSupportSamples': keepout_faded,
        'attackSupportSamples': attack_support_samples, 'attackPreviewSamples': attack_preview_samples,
        'attackLiftSamples': attack_lift_samples,
        'brakeEntryMarginSamples': entry_samples, 'timedBrakeEntryMarginSamples': timed_entry_samples,
        'maximumBrakeEntryOverspeedFraction': maximum_entry_fraction,
        'paceLinesByStartStationM': pace_lines,
    }


def tyre_metrics(path, lap_start, lap_end, window=30.0):
    # Tyre state inside one timed lap: opening temperatures against closing ones,
    # so a cold start is distinguishable from a warmed set. KTS condition and the
    # applied grip multiplier ride along because the grip overlay samples them.
    if not path.is_file() or lap_start is None or lap_end is None:
        return None
    opening, closing, peaks, conditions, grips = {}, {}, {}, {}, {}
    working, layers = {}, {}
    working_open, working_close, working_peak = {}, {}, {}
    samples = 0
    opening_edge, closing_edge = lap_start + window, lap_end - window
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            row = json.loads(line)
            if row.get('type') != 'sample' or row.get('missionSimTime') is None:
                continue
            clock = row['missionSimTime'] + (row.get('contextAgeSim') or 0)
            if not lap_start <= clock <= lap_end:
                continue
            wheels = row.get('wheels') or []
            if not wheels:
                continue
            samples += 1
            for wheel in wheels:
                if not isinstance(wheel, dict):
                    continue
                name = wheel.get('name')
                if name is None:
                    continue
                temp = wheel.get('tireTemp')
                if temp is not None:
                    if clock <= opening_edge:
                        opening.setdefault(name, []).append(temp)
                    if clock >= closing_edge:
                        closing.setdefault(name, []).append(temp)
                    peaks[name] = max(peaks.get(name, temp), temp)
                condition = wheel.get('tyreConditionPercent')
                if condition is not None:
                    conditions.setdefault(name, []).append(condition)
                grip = wheel.get('appliedGripMultiplier')
                if grip is not None:
                    grips.setdefault(name, []).append(grip)
                # tireTemp reports the engine carcass getter, which holds ambient on
                # this car; the KTS working temperature and layer stack carry the
                # real thermal state, so both are recorded alongside it.
                hot = wheel.get('tyreWorkingTempC')
                if hot is not None:
                    working.setdefault(name, []).append(hot)
                    working_peak[name] = max(working_peak.get(name, hot), hot)
                    if clock <= opening_edge:
                        working_open.setdefault(name, []).append(hot)
                    if clock >= closing_edge:
                        working_close.setdefault(name, []).append(hot)
                stack = wheel.get('tyreThermalLayersC')
                if isinstance(stack, list) and stack:
                    layers.setdefault(name, []).append(sum(stack) / len(stack))
    if not samples:
        return None

    def mean(values):
        return round(sum(values) / len(values), 3) if values else None

    return {'samples': samples, 'openingWindowS': window, 'closingWindowS': window,
            # tireTemp is the engine carcass getter, which sits at ambient on this
            # car and now reports null when it does not move. The KTS working
            # temperature and layer stack are the thermal channels to read.
            'carcassTempSamples': len(peaks), 'perWheel': {
        name: {'openingTempC': mean(opening.get(name)), 'closingTempC': mean(closing.get(name)),
               'peakTempC': peaks.get(name), 'conditionPercent': mean(conditions.get(name)),
               'workingTempC': mean(working.get(name)),
               'openingWorkingTempC': mean(working_open.get(name)),
               'closingWorkingTempC': mean(working_close.get(name)),
               'peakWorkingTempC': working_peak.get(name),
               'thermalLayerMeanC': mean(layers.get(name)),
               'appliedGripMultiplier': mean(grips.get(name))}
        for name in sorted(set(peaks) | set(conditions) | set(grips) | set(working) | set(layers))}}


def observe(journal, attempt, timeout, target_laps=1, bridge_grace=120.0):
    expected = [attempt['vehicleId']]
    start = time.monotonic()
    last_status = None
    idle_since = None
    previous = None
    phase_key = None
    next_message = start
    consecutive_errors = 0
    bridge_errors = 0
    bridge_since = None
    # One dropped bridge call must not cost a ten-minute lap. Keep retrying
    # inside a bounded grace window and journal the recovery.
    while time.monotonic() - start < timeout:
        try:
            status = lua(SNAPSHOT)
        except (RuntimeError, OSError) as error:
            consecutive_errors += 1
            bridge_errors += 1
            bridge_since = bridge_since or time.monotonic()
            attempt['bridgeErrors'] = bridge_errors
            journal.write(json.dumps({'utc': utc_now(), 'bridgeError': str(error)}) + '\n')
            journal.flush()
            gap = time.monotonic() - bridge_since
            if consecutive_errors >= 4 and gap > bridge_grace:
                journal.write(json.dumps({'utc': utc_now(), 'bridgeUnavailable': True,
                                          'gapSeconds': round(gap, 1)}) + '\n')
                journal.flush()
                return 'bridge_unavailable', last_status
            time.sleep(2)
            continue
        if consecutive_errors:
            attempt['bridgeRecoveries'] = attempt.get('bridgeRecoveries', 0) + 1
            journal.write(json.dumps({'utc': utc_now(), 'bridgeRecovered': consecutive_errors,
                                      'gapSeconds': round(time.monotonic() - bridge_since, 1)}) + '\n')
            journal.flush()
            bridge_since = None
        consecutive_errors = 0
        status['utc'] = utc_now()
        journal.write(json.dumps(status) + '\n')
        journal.flush()
        key = (status.get('phase'), status.get('lights'), status.get('stable'), status.get('halted'))
        if key != phase_key or time.monotonic() >= next_message:
            print(json.dumps({k: status.get(k) for k in (
                'utc', 'runId', 'vehicleId', 'phase', 'clock', 'node', 'speedKph',
                'gearConfirmed', 'wheelsConfirmed', 'stable', 'lights', 'lastLapNo', 'lastLap')}), flush=True)
            next_message = time.monotonic() + 30
            phase_key = key
        last_status = status
        if status.get('runId') != attempt['runId'] or status.get('token') != attempt['token']:
            return 'session_replaced', status
        if any(status.get(key) != expected for key in ('activeIds', 'ids')):
            return 'roster_changed', status
        finished = status['phase'] == 'FINISHED'
        if not finished and status.get('recordedIds') != expected:
            return 'roster_changed', status
        if status.get('lastLap') and status.get('stockLastLap'):
            if status.get('lastLapNo') != status.get('stockLastLapNo'):
                return 'stock_lap_number_mismatch', status
            laps = attempt.setdefault('completedLaps', [])
            if not laps or laps[-1]['lapNo'] != status.get('lastLapNo'):
                # The timing node re-arms lapStart at the crossing, so a banked
                # lap ends there and its window is [lapStart - lastLap, lapStart].
                duration, end = status.get('lastLap'), status.get('lapStart')
                laps.append({'lapNo': status.get('lastLapNo'), 'durationS': duration,
                             'startClock': end - duration if None not in (end, duration) else None,
                             'endClock': end, 'sectors': status.get('lastSectors'),
                             # Lap 1 leaves the restart with the freshest, warmest
                             # rubber, so name that instead of calling it cold.
                             'trackCondition': 'first-lap-after-restart' if not laps else 'warm'})
                print(json.dumps({'lapCompleted': laps[-1]}), flush=True)
            if len(laps) >= target_laps:
                return 'official_lap', status
        if finished:
            return 'retired' if status.get('finishDnf') else 'finished_without_official_lap', status
        if status.get('halted') or status.get('error'):
            return 'rollout_failed', status
        if status.get('retired'):
            return 'retired', status
        if status['phase'] == 'RACING':
            clock, node = status['clock'], status.get('node')
            if clock >= 2 and status.get('stockIds') != expected:
                return 'stock_timing_roster_mismatch', status
            if status.get('lastLap') and not status.get('stockLastLap') and clock - status['lapStart'] >= 15:
                return 'stock_lap_missing', status
            if status.get('speedKph', 0) <= 5 and node == previous:
                idle_since = clock if idle_since is None else idle_since
                if clock - idle_since >= 30:
                    return 'stalled', status
            else:
                idle_since = None
            previous = node
        time.sleep(5 if status['phase'] == 'RACING' and not status.get('green') else .4)
    return 'timeout', last_status


def load_baseline(path=BASELINE):
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None
    return data if data.get('bins') else None


def pace_bins(path, lap_start, lap_end, width=100.0):
    """Seconds spent in each 100 m station bin of one timed lap."""
    if not path.is_file() or lap_start is None or lap_end is None:
        return None
    dwell = {}
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            row = json.loads(line)
            if row.get('type') != 'sample' or row.get('missionSimTime') is None:
                continue
            clock = row['missionSimTime'] + (row.get('contextAgeSim') or 0)
            if not lap_start <= clock <= lap_end:
                continue
            station = (row.get('standaloneSoloPlanner') or {}).get('station')
            dt = row.get('dtSim')
            if station is None or not dt or dt <= 0:
                continue
            start = math.floor(station / width) * width
            dwell[start] = dwell.get(start, 0.0) + dt
    return {start: round(seconds, 3) for start, seconds in sorted(dwell.items()) if seconds > 0} or None


def baseline_delta(baseline, path, lap_start, lap_end, width=100.0):
    """This lap against the committed baseline, per 100 m bin and per sector."""
    bins = pace_bins(path, lap_start, lap_end, width)
    expected = {row['startM']: row['dwellSeconds'] for row in baseline.get('bins') or []}
    if not bins or not expected:
        return None
    deltas = {start: round(seconds - expected[start], 3)
              for start, seconds in bins.items() if start in expected}
    if not deltas:
        return None
    worst = sorted(deltas.items(), key=lambda item: item[1], reverse=True)[:10]
    return {'baselineRunId': baseline.get('runId'), 'baselineSeconds': baseline.get('lapSeconds'),
            'binsCompared': len(deltas), 'totalDeltaS': round(sum(deltas.values()), 3),
            'worstBins': [{'startM': start, 'deltaS': delta} for start, delta in worst]}


def sector_delta(baseline, lap):
    expected = baseline.get('sectorsS') or []
    actual = lap.get('sectors') or []
    if len(expected) != 3 or len(actual) != 3:
        return None
    return [round(float(value) - float(reference), 3) for value, reference in zip(actual, expected)]


def planner_identity(laps, pace_profile, grip_reserve=None):
    """What the capture proves about the profile, planner and reserve per lap.

    A run whose capture lost these fields proves no more than its timing, so
    every list here withholds a lap instead of annotating it.
    """
    reserve = None if grip_reserve is None else round(grip_reserve, 4)
    return {
        'expectedPaceProfile': pace_profile,
        'missingPaceProfileLaps': [lap['lapNo'] for lap in laps
                                   if not lap['metrics'].get('activePaceProfiles')],
        'missingPlannerRevisionLaps': [lap['lapNo'] for lap in laps
                                       if not lap['metrics'].get('plannerRevisions')],
        'paceProfileMismatchLaps': [lap['lapNo'] for lap in laps
                                    if lap['metrics'].get('activePaceProfiles') != [pace_profile]],
        'revisions': sorted({revision for lap in laps
                             for revision in lap['metrics'].get('plannerRevisions') or []}),
        'recordedGripReserves': sorted({value for lap in laps
                                        for value in lap['metrics'].get('configuredGripReserves') or []}),
        'expectedGripReserve': reserve,
        'gripReserveMismatchLaps': [] if reserve is None else
            [lap['lapNo'] for lap in laps
             if lap['metrics'].get('configuredGripReserves') != [reserve]],
        'droppedIntervalLaps': [lap['lapNo'] for lap in laps
                                if lap['metrics'].get('maximumDroppedIntervals')],
    }


def clean_official_lap(result, laps, metrics, timing, identity, args):
    """Every condition behind a published pace number, in one place."""
    complete = all(
        len(lap.get('sectors') or []) == 3
        and lap['metrics'].get('timedSamples', 0) > 0
        and lap['metrics'].get('timedSamples') == lap['metrics'].get('timedMarginSamples')
        and lap['metrics'].get('timedSamples') == lap['metrics'].get('timedDamageSamples')
        and lap['metrics'].get('timedAddedEngineDamage') == 0
        and lap['metrics'].get('timedOffTrackSamples') == 0
        for lap in laps)
    return bool(
        result.get('outcome') == 'official_lap'
        and len(laps) >= args.laps
        and complete
        and not identity['missingPaceProfileLaps']
        and not identity['missingPlannerRevisionLaps']
        and not identity['paceProfileMismatchLaps']
        and not identity['gripReserveMismatchLaps']
        and not identity['droppedIntervalLaps']
        and bool(metrics.get('recorderFooter'))
        and len(timing.get('lastSectors', [])) == 3
        and metrics.get('timedSamples', 0) > 0
        and metrics.get('timedSamples') == metrics.get('timedMarginSamples')
        and metrics.get('timedSamples') == metrics.get('timedDamageSamples')
        and metrics.get('addedEngineDamage') == 0
        and metrics.get('offTrackSamples') == 0
        and (args.grip_reserve is None or timing.get('appliedGripReserve') == args.grip_reserve)
        and (args.pace_bias is None or timing.get('appliedPaceBias') == args.pace_bias)
        and (args.pace_profile == 'stable' or metrics.get('activePaceProfiles') == ['attack']))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--timeout', type=float, default=1800, help='wall seconds to observe')
    parser.add_argument('--grip-reserve', type=float, help='override planner grip reserve for this attempt')
    parser.add_argument('--pace-bias', type=float, help='match the reference car’s ID-based pace bias')
    parser.add_argument('--pace-profile', choices=('stable', 'attack'), default='stable',
                        help='verify the driving profile selected when the garage was opened')
    parser.add_argument('--report-root', type=Path, default=REPORT_ROOT, help='root for the attempt evidence')
    parser.add_argument('--laps', type=int, default=1,
                        help='consecutive official laps the recorder must cover (first lap is cold)')
    args = parser.parse_args()
    if args.grip_reserve is not None and not .50 <= args.grip_reserve <= 1.04:
        parser.error('--grip-reserve must be between 0.50 and 1.04')
    if args.pace_bias is not None and not -.015 <= args.pace_bias <= .015:
        parser.error('--pace-bias must be between -0.015 and 0.015')
    if not 1 <= args.laps <= 5:
        parser.error('--laps must be between 1 and 5')
    args.report_root.mkdir(parents=True, exist_ok=True)
    report = args.report_root / datetime.now(timezone.utc).strftime('attempt_%Y%m%dT%H%M%SZ_%f')
    report.mkdir()
    result = {'requestedAt': utc_now(), 'mission': MISSION, 'report': str(report),
              'requestedGripReserve': args.grip_reserve, 'requestedPaceBias': args.pace_bias, 'requestedPaceProfile': args.pace_profile,
              'surfaceSha256': hashlib.sha256(SURFACE.read_bytes()).hexdigest(),
              'surfaceProviderSha256': hashlib.sha256((ROOT / 'lua/common/gt3/nativeSurface650.lua').read_bytes()).hexdigest()}
    print(json.dumps(result), flush=True)
    try:
        save(report / 'garage.json', lua(SNAPSHOT))
        result.update(lua(start_code(args.grip_reserve, args.pace_profile, args.pace_bias)))
        run, vehicle = result['runId'], result['vehicleId']
        print(json.dumps(result), flush=True)
        manifest = USER_ROOT / f'gt3_fulltelemetry_{run}_manifest.json'
        telemetry = USER_ROOT / f'gt3_fulltelemetry_{run}_veh_{vehicle}.jsonl'
        result.update(manifest=str(manifest), telemetry=str(telemetry), trace=str(report / 'phases.jsonl'))
        result['manifestCar'] = read_manifest(manifest, run, vehicle)
        (report / 'manifest.json').write_bytes(manifest.read_bytes())
        save(report / 'attempt.json', result)
        if result['startAccepted']:
            with (report / 'phases.jsonl').open('w', encoding='utf-8') as journal:
                result['outcome'], result['finalState'] = observe(journal, result, args.timeout, args.laps)
        else:
            result['outcome'] = 'start_rejected'
    except (ValueError, TypeError, KeyError, RuntimeError, OSError, AssertionError) as error:
        result.update(outcome='harness_error', error=str(error))
    finally:
        if result.get('runId'):
            try:
                lua(CONTEXT + ("if s and s.fullTelemetryRunId==%s then "
                    "s:stopFullTelemetry(%s) end;return true") %
                    (json.dumps(result['runId']), json.dumps('solo_reference_' + result['outcome'])))
                time.sleep(2)
                last = result.get('finalState') or {}
                finish = last.get('lapStart') if last.get('lastLap') else last.get('clock')
                start = finish - last['lastLap'] if last.get('lastLap') else last.get('lapStart')
                result['telemetryMetrics'] = telemetry_metrics(telemetry, finish, start)
                completed = result.get('completedLaps') or []
                if completed:
                    result['laps'] = []
                    for lap in completed:
                        entry = dict(lap)
                        entry['metrics'] = telemetry_metrics(telemetry, lap['endClock'], lap['startClock'])
                        entry['tyres'] = tyre_metrics(telemetry, lap['startClock'], lap['endClock'])
                        result['laps'].append(entry)
                    save(report / 'laps.json', result['laps'])
                if start is not None and finish is not None:
                    samples = [row for row in rows(telemetry) if row.get('missionSimTime') is not None
                               and start <= row['missionSimTime'] + (row.get('contextAgeSim') or 0) <= finish]
                    if len(samples) >= 2:
                        complete = bool(last.get('lastLap'))
                        census = segment_summary(samples, track_length(), complete=complete)
                        census_name = 'official' if complete else 'partial'
                        save(report / f'{census_name}_brake_census.json', census)
                        del census['brakeOnsets']
                        result[f'{census_name}BrakeCensus'] = census
            except (ValueError, RuntimeError, OSError) as error:
                result['collectionError'] = str(error)
        metrics = result.get('telemetryMetrics') or {}
        timing = result.get('finalState') or {}
        laps = result.get('laps') or []
        # The committed baseline turns a ten-minute lap into a delta. A run
        # without one still reports its raw numbers.
        baseline = load_baseline()
        if baseline and result.get('telemetry'):
            for lap in laps:
                if lap.get('startClock') is None or lap.get('endClock') is None:
                    continue
                lap['paceBaseline'] = baseline_delta(baseline, Path(result['telemetry']),
                                                     lap['startClock'], lap['endClock'])
                if lap['paceBaseline']:
                    lap['paceBaseline']['sectorsDeltaS'] = sector_delta(baseline, lap)
            if laps:
                save(report / 'laps.json', laps)
        identity = planner_identity(laps, args.pace_profile, args.grip_reserve)
        result['plannerIdentity'] = identity
        if identity['missingPaceProfileLaps'] or identity['missingPlannerRevisionLaps']:
            print(json.dumps({'plannerIdentityMissing': identity}), flush=True)
        if identity['gripReserveMismatchLaps'] or identity['droppedIntervalLaps']:
            print(json.dumps({'plannerIdentitySuspect': identity}), flush=True)
        result['cleanOfficialLap'] = clean_official_lap(result, laps, metrics, timing, identity, args)
        save(report / 'result.json', result)
    print(json.dumps(result), flush=True)
    return 0 if result['cleanOfficialLap'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
