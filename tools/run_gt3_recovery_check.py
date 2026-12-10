"""Run the staged production mission with a parked human car and bounded observation."""
import argparse
import json
import math
import time
import shutil
import hashlib
import sys
import traceback
from bisect import bisect_left
from collections import Counter, defaultdict
from statistics import median
from typing import NamedTuple
from lupa.luajit21 import LuaRuntime
from pathlib import Path
from beamng_native_mcp import call
from watch_gt3_surface_check import tail_sample

ROOT = Path(__file__).resolve().parents[1]
USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'
SURFACE = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'
DRIVER_PROFILES = ('reference', 'earlier-braking', 'gentler-exit', 'fast-corner-reserve')


def lua(code):
    return call('run_lua', {'code': code})


def read_race_timing(ids):
    return lua("""
        local m=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId())
        local s=m.script
        local byId={}
        for _,id in ipairs({%s}) do
          local t=s.timing and s.timing[id]
          if t then byId[tostring(id)]={lastLap=t.lastLap,lastLapNo=t.lastLapNo,
            lapStart=t.lapStart,lastSectors=t.lastSectors,sectorCrossing=t.sectorCrossing} end
        end
        return jsonEncode({run=s.fullTelemetryRunId,raceClock=s.raceClock,vehicles=byId,
          switchbackSwapAt=s.gt3ValidationSwitchbackSwapAt})
        """ % ','.join(map(str,ids)))


def record_official_laps(result, timing, run):
    if timing.get('run') != run:
        return
    for vehicle, sample in (timing.get('vehicles') or {}).items():
        lap_number = sample.get('lastLapNo')
        lap_time = sample.get('lastLap')
        if lap_number and lap_time:
            laps = result['officialLaps'][int(vehicle)]
            laps[lap_number] = {'seconds': lap_time, 'sectors': sample.get('lastSectors')}


def telemetry_samples(run, vehicle):
    path = USER / f'gt3_fulltelemetry_{run}_veh_{vehicle}.jsonl'
    if path.exists():
        with path.open(encoding='utf-8') as stream:
            for line in stream:
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if row.get('type') == 'sample':
                    yield row


class GridSample(NamedTuple):
    station: float
    speed: float
    dt: float
    damage: float | None
    unsafe: bool


def summarize_grid(run, ids, geometry=None, race_samples=None):
    cars = {}
    for vehicle in ids:
        rows = list(telemetry_samples(run, vehicle))
        observed = [row for row in rows if row['simTime'] >= .5]
        states = [row.get('standaloneSoloPlanner') or {} for row in observed]
        phases, replans, rejections = [], [], Counter()
        previous_phase, candidate_station = (None, None), None
        previous_replan = None
        other_following_cap_samples = other_following_cap_violations = 0
        for row, state in zip(observed, states):
            if geometry is not None and state.get('station') is not None and state.get('offset') is not None:
                geometry[round(row['simTime'] * 25)].append((vehicle, state))
            battle = state.get('battle') or {}
            if race_samples is not None and state.get('station') is not None:
                margin = state.get('roadBodyMarginM')
                race_samples[round(row['simTime'] * 25)][vehicle] = GridSample(
                    state['station'], row['speedMps'], row['dtSim'], row.get('engineDamageSum'),
                    state.get('owner')!='standalone' or margin is None or margin<0
                    or bool(battle.get('contactVehicleIds')))
            path = battle.get('path') or {}
            phase = battle.get('passPhase'), path.get('commitment')
            replanned_from = battle.get('replannedPassFromVehicleId') if phase[0] == 'pass' else None
            if replanned_from is not None and path.get('station') != previous_replan:
                previous_replan = path.get('station')
                replans.append({'simTime': row['simTime'], 'stationM': previous_replan, 'fromVehicle': replanned_from,
                                'opponent': phase[1], 'offsetM': path.get('target'), 'passSide': path.get('passSide'),
                                'speedKph': row['speedKph']})
            if phase[0] == 'pass' and phase[1] is not None:
                other_caps = [constraint['speedMps'] for constraint in battle.get('constraints', ())
                              if constraint.get('vehicleId') != phase[1] and constraint.get('speedMps') is not None]
                if other_caps:
                    other_following_cap_samples += 1
                    cap = battle.get('speedCap')
                    if cap is None or cap > min(other_caps)+.0001:
                        other_following_cap_violations += 1
            if phase != previous_phase:
                phases.append({'phase': phase[0], 'opponent': phase[1], 'simTime': row['simTime'],
                               'stationM': state.get('station'), 'speedKph': row.get('speedKph'),
                               'offsetM': path.get('target'), 'passSide': path.get('passSide'),
                               'reason': battle.get('pathBlock') or battle.get('pathRejection')})
                previous_phase = phase
            if battle.get('pathCandidateStation') != candidate_station:
                candidate_station = battle.get('pathCandidateStation')
                rejections.update(c['rejection'] for c in battle.get('pathCandidates', []) if c.get('rejection'))
        costs = sorted(state['controllerCostMs'] for state in states if state.get('controllerCostMs') is not None)
        margins = [state['roadBodyMarginM'] for state in states if state.get('roadBodyMarginM') is not None]
        damage = [row['engineDamageSum'] for row in rows if row.get('engineDamageSum') is not None]
        battles = [state.get('battle') or {} for state in states]
        aero_samples = [state['aeroPreviewScale'] for state in states
                        if state.get('aeroMeasuredScale') is not None and state.get('aeroPreviewScale') is not None]
        completed = []
        for start, merge, finish in zip(phases, phases[1:], phases[2:]):
            if ((start['phase'], merge['phase'], finish['phase']) == ('pass', 'merge', None)
                and start['opponent'] == merge['opponent']):
                completed.append({'opponent': start['opponent'], 'startedAt': start['simTime'],
                                  'startStationM': start['stationM'], 'completedAt': finish['simTime'],
                                  'finishStationM': finish['stationM']})
        cars[vehicle] = {'ownerSamples': dict(Counter(state.get('owner', 'unknown') for state in states)),
                         'modeSamples': dict(Counter(row.get('mode', 'none') for row in battles)),
                         'flagSamples': dict(Counter(row.get('raceFlag', 'green') for row in battles)),
                         'elapsedSimSeconds': rows[-1]['simTime'] if rows else 0,
                         'peakSpeedKph': max((row['speedKph'] for row in observed), default=None),
                         'validationPaceLimitsMps': sorted({row['validationPaceLimitMps'] for row in battles
                                                            if row.get('validationPaceLimitMps') is not None}),
                         'controllerP95Ms': costs[int((len(costs)-1)*.95)] if costs else None,
                         'measuredAeroSamples': len(aero_samples), 'minimumMeasuredAeroPreviewScale': min(aero_samples, default=None),
                         'contactSamples': sum(bool(row.get('contactVehicleIds')) for row in battles),
                         'minimumRoadBodyMarginM': min(margins, default=None),
                         'negativeRoadBodyMarginSamples': sum(margin < 0 for margin in margins),
                         'damageIncrease': max(damage)-damage[0] if damage else None,
                         'reasonSamples': dict(Counter(state.get('reason', 'unknown') for state in states)),
                         'passPhases': phases, 'passReplans': replans, 'completedPasses': completed,
                         'pathCandidateRejections': dict(rejections),
                         'otherFollowingCapSamples': other_following_cap_samples,
                         'otherFollowingCapViolations': other_following_cap_violations,
                         'serviceBrakeSeconds': sum(row['dtSim'] for row in observed if (row.get('brake') or 0) > .05)}
    return cars


def summarize_grid_racing(frames, track_length, cars, car_length):
    def signed_gap(ego, opponent):
        return (ego.station-opponent.station+track_length*.5)%track_length-track_length*.5

    close_seconds = Counter()
    timed_close_seconds = Counter()
    last_station, timed_start = {}, {}
    for frame, samples in sorted(frames.items()):
        for vehicle, sample in samples.items():
            previous = last_station.get(vehicle, 0)
            if previous>track_length-100 and sample.station<100:
                timed_start.setdefault(vehicle, frame)
            last_station[vehicle] = sample.station
            if sample.speed < 8:
                continue
            forward_gap = min(((other.station-sample.station) % track_length for peer, other in samples.items()
                               if peer!=vehicle), default=math.inf)
            if forward_gap<=sample.speed:
                close_seconds[vehicle] += sample.dt
                if vehicle in timed_start:
                    timed_close_seconds[vehicle] += sample.dt

    attempts = timed_attempts = 0
    timed_passers = set()
    for vehicle, summary in cars.items():
        first_timed_frame = timed_start.get(vehicle, math.inf)
        for phase in summary['passPhases']:
            if phase['phase']=='pass':
                attempts += 1
                timed_attempts += round(phase['simTime']*25)>=first_timed_frame
        for maneuver in summary['completedPasses']:
            opponent = maneuver['opponent']
            start, finish = (round(maneuver[key]*25) for key in ('startedAt','completedAt'))
            paired = [(samples[vehicle],samples[opponent]) for frame in range(start,finish+1)
                      if vehicle in (samples := frames.get(frame,{})) and opponent in samples]
            matched_fraction = len(paired)/(finish-start+1)
            clean = False
            if matched_fraction>=.8:
                first, last = paired[0],paired[-1]
                before, after = signed_gap(*first), signed_gap(*last)
                alongside = [(ego, other) for ego,other in paired if abs(signed_gap(ego,other))<car_length]
                maneuver.update(leadAtCommitM=before, leadAfterMergeM=after)
                if alongside:
                    maneuver.update(minimumOverlapSpeedKph=min(ego.speed for ego,_ in alongside)*3.6,
                                    minimumOpponentOverlapSpeedKph=min(other.speed for _,other in alongside)*3.6)
                damage_traces = [[row[index].damage for row in paired] for index in (0,1)]
                clean = (before < -car_length and after>car_length+1
                         and not any(sample.unsafe for row in paired for sample in row)
                         and all(None not in trace and max(trace)<=trace[0] for trace in damage_traces))
            timed = start>=first_timed_frame
            maneuver.update(clean=clean, timedLap=timed, matchedSampleFraction=matched_fraction)
            if clean and timed:
                timed_passers.add(vehicle)
    return {'timeWithinOneSecondByCar': {vehicle: close_seconds[vehicle] for vehicle in cars},
            'timedLapWithinOneSecondByCar': {vehicle: timed_close_seconds[vehicle] for vehicle in cars},
            'passAttempts': attempts, 'timedLapPassAttempts': timed_attempts,
            'carsWithCompletedPasses': sum(bool(car['completedPasses']) for car in cars.values()),
            'cleanTimedPassers': sorted(timed_passers),
            'cleanTimedPasses': sum(m['timedLap'] and m['clean'] for car in cars.values() for m in car['completedPasses'])}


def summarize_battle_fixture(run, ids, fixture):

    traces = [list(telemetry_samples(run, vehicle)) for vehicle in ids]
    if not all(traces):
        return {'failure': 'missing_samples'}
    follower, lead = traces[:2]
    summary = {'cars': {}, 'minimumBumperGapM': None, 'stopRestart': []}
    for vehicle, rows in zip(ids, traces):
        observed = [row for row in rows if row['simTime'] >= .5]
        states = [row.get('standaloneSoloPlanner') or {} for row in observed]
        damage = [row['engineDamageSum'] for row in rows if row.get('engineDamageSum') is not None]
        road_margins = [state['roadBodyMarginM'] for state in states if state.get('roadBodyMarginM') is not None]
        summary['cars'][vehicle] = {
            'elapsedSimSeconds': rows[-1]['simTime'],
            'ownerSamples': dict(Counter(state.get('owner', 'unknown') for state in states)),
            'reasonSamples': dict(Counter(state.get('reason', 'unknown') for state in states)),
            'flagSamples': dict(Counter((state.get('battle') or {}).get('raceFlag', 'green') for state in states)),
            'modeSamples': dict(Counter((state.get('battle') or {}).get('mode', 'none') for state in states)),
            'damageIncrease': max(damage) - damage[0] if damage else None,
            'contactSamples': sum(bool((state.get('battle') or {}).get('contactVehicleIds')) for state in states),
            'minimumRoadBodyMarginM': min(road_margins, default=None),
            'offTrackSamples': sum(margin < 0 for margin in road_margins),
            'preferredCorridorBreachSamples': sum((state.get('edgeMargin') or 0) < 0 for state in states),
            'serviceBrakeSeconds': sum(row['dtSim'] for row in observed if (row.get('brake') or 0) > .05),
        }

    lead_times = [row['simTime'] for row in lead]
    gaps = []
    side_gaps = []
    longitudinal_positions = []
    established_order = []
    first_overlap_station = None
    first_overlap_time = None
    corner_overlap_seconds = 0.0
    overlap_speeds = []
    spin_gaps = []
    for row in follower:
        index = bisect_left(lead_times, row['simTime'])
        other = min(lead[max(0, index - 1):index + 1], key=lambda sample: abs(sample['simTime'] - row['simTime']))
        if row['simTime'] < .5 or abs(other['simTime'] - row['simTime']) > .07:
            continue
        front, lead_front, direction = row.get('frontPosXYZ'), other.get('frontPosXYZ'), other.get('dirVecXYZ')
        if front and lead_front and direction:
            # Standard Scintilla initial length with a conservative rounding margin.
            dx, dy, dz = (a - b for a, b in zip(lead_front, front))
            fx, fy, fz = direction
            if fixture == 'spin-recovery' and 23 <= row['simTime'] < 28:
                follower_direction = row.get('dirVecXYZ')
                if follower_direction:
                    ux, uy, uz = follower_direction
                    heading = fx * ux + fy * uy + fz * uz
                    lateral = -fy * ux + fx * uy
                    lead_center = dx * ux + dy * uy + dz * uz - 2.375 * heading
                    spin_gaps.append(lead_center - 2.375 * abs(heading) - 1.12 * abs(lateral))
                continue
            longitudinal = dx * fx + dy * fy + dz * fz
            longitudinal_positions.append(longitudinal)
            if abs(longitudinal) >= 7.7:
                first = ids[1] if longitudinal > 0 else ids[0]
                if not established_order or established_order[-1]['leaderId'] != first:
                    established_order.append({'leaderId': first, 'simTime': row['simTime']})
            gaps.append(longitudinal - 4.75)
            if abs(longitudinal) < 4.75:
                side_gaps.append(abs(-dx * fy + dy * fx) - 2.24)
                overlap_speeds.append((row['speedKph'], other['speedKph']))
                planner = row.get('standaloneSoloPlanner') or {}
                if first_overlap_station is None:
                    first_overlap_station = planner.get('station')
                if first_overlap_time is None:
                    first_overlap_time = row['simTime']
                if abs(planner.get('lateralCurvature') or 0) >= .002:
                    corner_overlap_seconds += row['dtSim']
    if gaps:
        summary['minimumBumperGapM'] = min(gaps)
    if fixture in ('defense', 'defense-narrow', 'blue-yield', 'switchback'):
        covers = []
        for row in follower:
            battle = (row.get('standaloneSoloPlanner') or {}).get('battle') or {}
            phase = battle.get('coverPhase')
            if not covers or covers[-1]['phase'] != phase:
                covers.append({'phase': phase, 'simTime': row['simTime'],
                               'targetOffsetM': (battle.get('path') or {}).get('target')})
        summary['coverPhases'] = covers
        summary['minimumSideGapM'] = min(side_gaps, default=None)
        summary['pursuerMaximumLeadM'] = max(longitudinal_positions, default=None)
        if fixture == 'defense-narrow':
            exit_window = [row['speedMps'] for row in follower
                           if 12180 <= (row.get('standaloneSoloPlanner') or {}).get('station', 0) <= 12320]
            summary['minimumDefenseApproachSpeedMps'] = min(exit_window, default=None)
            summary['minimumDefenseApproachSamples'] = len(exit_window)
        if fixture == 'switchback':
            attempt, merge, completed = None, None, None
            armed = None
            for row in follower:
                battle = ((row.get('standaloneSoloPlanner') or {}).get('battle') or {})
                path = battle.get('path') or {}
                phase = battle.get('passPhase')
                if armed is None and battle.get('switchbackOpponentId') == ids[1]:
                    armed = row['simTime']
                if attempt is None and phase == 'pass' and path.get('kind') == 'switchback':
                    attempt = row['simTime']
                if attempt is not None and merge is None and phase == 'merge':
                    merge = row['simTime']
                if merge is not None and phase is None:
                    completed = row['simTime']
                    break
            summary['switchbackArmedAt'] = armed
            summary['switchbackCommitAt'] = attempt
            summary['switchbackMergeAt'] = merge
            summary['switchbackMergeCompleteAt'] = completed
            summary['defenderFinalLeadM'] = -longitudinal_positions[-1] if longitudinal_positions else None
            pursuer_phases = []
            for row in lead:
                battle = (row.get('standaloneSoloPlanner') or {}).get('battle') or {}
                phase = battle.get('passPhase')
                if not pursuer_phases or pursuer_phases[-1]['phase'] != phase:
                    pursuer_phases.append({'phase': phase, 'simTime': row['simTime'],
                                           'reason': battle.get('pathBlock') or battle.get('pathRejection')})
            summary['pursuerPassPhases'] = pursuer_phases
        return summary
    if fixture == 'retired-leader':
        summary['engineRetirementSeconds'] = sum(
            row['dtSim'] for row in lead
            if (row.get('standaloneSoloPlanner') or {}).get('reason') == 'engine_failure'
            and (row.get('standaloneSoloPlanner') or {}).get('owner') == 'retirement_hold'
        )
        summary['stationaryFollowerSeconds'] = sum(
            row['dtSim'] for row in follower
            if row['simTime'] >= 3 and row['speedMps'] < .4
            and ((row.get('standaloneSoloPlanner') or {}).get('battle') or {}).get('stopHold')
        )
        return summary
    if fixture.startswith('pass-'):
        phases = []
        replans = []
        rejections = Counter()
        corner_rejections = Counter()
        last_corner_check = None
        settled_follow_brake = 0
        hard_traffic_brake = 0
        path_limit_brake = 0
        first_commit_delta = None
        first_commit_speed = None
        first_commit_gap = None
        joint_brake = Counter()
        for row in follower:
            state = row.get('standaloneSoloPlanner') or {}
            battle = state.get('battle') or {}
            if state.get('trafficBrakeSource') and (row.get('brake') or 0) > .05:
                joint_brake[state['trafficBrakeSource']] += 1
            if battle.get('pathRejection'):
                rejections[battle['pathRejection']] += 1
            corner = battle.get('cornerDecision') or {}
            corner_check = battle.get('pathCandidateStation')
            if corner and corner_check != last_corner_check:
                last_corner_check = corner_check
                corner_rejections.update(item['rejection'] for item in corner.get('candidates', ())
                                         if item.get('rejection'))
            phase = battle.get('passPhase')
            path = battle.get('path') or {}
            replanned_from = battle.get('replannedPassFromVehicleId')
            if phase == 'pass' and replanned_from and (not replans or replans[-1]['stationM'] != path['station']):
                replans.append({'stationM': path['station'], 'fromVehicle': replanned_from,
                                'opponent': path.get('commitment'), 'offsetM': path['target'],
                                'passSide': path.get('passSide')})
            if phase == 'pass' and (row.get('brake') or 0) > .05:
                if battle.get('brakeDemandMps2', 0) > 0:
                    hard_traffic_brake += row['dtSim']
                if battle.get('pathSpeedLimit') is not None:
                    path_limit_brake += row['dtSim']
                if (state.get('offset') is not None and abs(state['offset'] - path['target']) <= .35
                    and (state['station'] - path['station']) % path['trackLength'] >= path['transition']
                    and battle.get('followingVehicleId') == path['commitment']):
                    settled_follow_brake += row['dtSim']
            if phase == 'pass' and first_commit_delta is None:
                index = bisect_left(lead_times, row['simTime'])
                nearby = lead[max(0, index - 1):index + 1]
                peer = min(nearby, key=lambda sample: abs(sample['simTime'] - row['simTime']))
                if abs(peer['simTime'] - row['simTime']) <= .07:
                    first_commit_delta = row['speedMps'] - peer['speedMps']
                    first_commit_speed = row['speedKph']
                    first_commit_gap = battle.get('gap')
            if not phases or phases[-1]['phase'] != phase:
                phases.append({'phase': phase, 'simTime': row['simTime'], 'targetOffsetM': path.get('target'),
                               'stationM': state.get('station'), 'actualOffsetM': state.get('offset'),
                               'commandOffsetM': state.get('lineOffsetM'), 'plannedOffsetM': battle.get('offsetM'),
                               'availableDriveMps2': state.get('usableDriveMps2'),
                               'followingCapMps': battle.get('speedCap'),
                               'reason': battle.get('pathBlock') or battle.get('pathRejection'),
                               'tactic': path.get('kind'), 'entryStation': path.get('entryStation'),
                               'opponent': path.get('commitment'), 'passSide': path.get('passSide'),
                               'comparisonStation': path.get('comparisonStation'),
                               'prediction': path.get('prediction')})
        summary['passPhases'] = phases
        summary['passReplans'] = replans
        summary['establishedOrder'] = established_order
        summary['pathRejectionSamples'] = dict(rejections)
        summary['cornerCandidateRejections'] = dict(corner_rejections)
        summary['firstCommitRelativeSpeedMps'] = first_commit_delta
        summary['firstCommitSpeedKph'] = first_commit_speed
        summary['firstCommitLeadGapM'] = first_commit_gap
        summary['jointTrafficBrakeSamples'] = dict(joint_brake)
        first_commit = next((row['simTime'] for row in phases if row['phase'] == 'pass'), None)
        if first_commit is not None and first_overlap_time is not None and first_commit < first_overlap_time:
            pullout = [row for row in follower if first_commit <= row['simTime'] < first_overlap_time]
            pullout_brake = Counter()
            traffic_brake = Counter()
            for row in pullout:
                if (row.get('brake') or 0) > .05:
                    state = row.get('standaloneSoloPlanner') or {}
                    pullout_brake[state.get('reason', 'unknown')] += row['dtSim']
                    if state.get('trafficBrakeSource'):
                        traffic_brake[state['trafficBrakeSource']] += row['dtSim']
            if pullout:
                summary['firstPulloutSeconds'] = first_overlap_time - first_commit
                summary['minimumPulloutSpeedKph'] = min(row['speedKph'] for row in pullout)
                summary['pulloutBrakeSecondsByControllerReason'] = dict(pullout_brake)
                summary['pulloutTrafficBrakeSecondsBySource'] = dict(traffic_brake)
        first_merge = next((row['simTime'] for row in phases if row['phase'] == 'merge'), None)
        if first_merge is not None:
            summary['approachAndPassServiceBrakeSeconds'] = sum(row['dtSim'] for row in follower
                if .5 <= row['simTime'] < first_merge and (row.get('brake') or 0) > .05)
        summary['settledFollowingBrakeSeconds'] = settled_follow_brake
        summary['hardTrafficBrakeSecondsDuringPass'] = hard_traffic_brake
        summary['pathLimitBrakeSecondsDuringPass'] = path_limit_brake
        summary['earliestSafeFollowingRelease'] = next((row['simTime'] for row in follower
            if ((row.get('standaloneSoloPlanner') or {}).get('battle') or {}).get('releasedFollowingVehicleId')), None)
        summary['minimumSideGapM'] = min(side_gaps, default=None)
        summary['firstOverlapStation'] = first_overlap_station
        summary['cornerOverlapSeconds'] = corner_overlap_seconds
        summary['minimumPassingSpeedKph'] = min((pair[0] for pair in overlap_speeds), default=None)
        summary['minimumLeadOverlapSpeedKph'] = min((pair[1] for pair in overlap_speeds), default=None)
        summary['finishedAheadByM'] = -longitudinal_positions[-1] if longitudinal_positions else None
        if fixture == 'pass-handoff':
            owners = []
            for row in follower:
                if row['simTime'] < .5:
                    continue
                state = row.get('standaloneSoloPlanner') or {}
                sample = state.get('owner'), state.get('reason')
                if sample[0] != 'native':
                    sample = sample[0], None
                if not owners or sample != (owners[-1]['owner'], owners[-1]['reason']):
                    owners.append({'owner': sample[0], 'reason': sample[1], 'simTime': row['simTime']})
            summary['handoffOwnership'] = owners
        return summary
    if fixture.startswith('wake-'):
        return summary

    cycles = [(11, 17, 22), (22, 28, 32)]
    if fixture in ('stopped', 'spin-recovery'):
        cycles.insert(0, (0, 5, 11))
    if fixture == 'spin-recovery':
        summary['minimumSpinGapM'] = min(spin_gaps, default=None)
        summary['leadSpinHoldSeconds'] = sum(row['dtSim'] for row in lead if 23 <= row['simTime'] < 28
            and (row.get('standaloneSoloPlanner') or {}).get('reason') == 'outside_tracking_envelope')
        summary['leadRestartAt'] = next((row['simTime'] for row in lead
                                        if 28 <= row['simTime'] < 32 and row['speedMps'] > 2), None)
    for brake_at, go_at, next_brake_at in cycles:
        hold = []
        for row in follower:
            state = row.get('standaloneSoloPlanner') or {}
            if brake_at + .5 <= row['simTime'] <= go_at + .25 and row['speedMps'] < .25 \
                    and state.get('reason') == 'battle_stop_hold' and state.get('parkingBrake', 0) > 0:
                hold.append(row['simTime'])
        restart = next((row['simTime'] for row in follower
                        if go_at <= row['simTime'] < next_brake_at and row['speedMps'] > 2), None)
        # A sustained hold needs adjacent samples throughout the stopped interval.
        hold_seconds = sum(b - a for a, b in zip(hold, hold[1:]) if b - a <= .09)
        summary['stopRestart'].append({'leadBrakeAt': brake_at, 'leadGoAt': go_at,
                                       'holdSeconds': hold_seconds, 'restartAt': restart})
    return summary


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--seconds', type=float, default=45, help='Simulated seconds after green')
    p.add_argument('--continue-run', action='store_true', help='Resume the existing paused capture')
    p.add_argument('--start-station', type=float, metavar='STATION_M',
                   help='Stage a bounded solo sector test at a surveyed station')
    p.add_argument('--laps', type=int, default=0, help='Require this many observed finish-line wraps per racer')
    p.add_argument('--single', action='store_true', help='Temporarily deactivate other racers to isolate the controller')
    p.add_argument('--line-only', action='store_true', help='Test surveyed line with native force planning')
    p.add_argument('--matched-coast',action='store_true',help='Test repeated race-matched GFX coast calibration')
    p.add_argument('--baseline-coast',action='store_true',help='Disable candidate clear-air pace rule for a matched baseline')
    p.add_argument('--standalone-solo', action='store_true',
                   help='Use the surveyed trajectory pilot for a solo validation run')
    p.add_argument('--standalone-ai', action='store_true',
                   help='Enable the surveyed trajectory pilot and battle layer on every active AI car')
    p.add_argument('--paired-race', action='store_true',
                   help='Race exactly two staged AI Scintillas from their mission grid slots')
    p.add_argument('--no-battle', action='store_true',
                   help='With --standalone-ai, fall back to native AI near traffic instead of the battle layer')
    p.add_argument('--battle-path', action='store_true',
                   help='Use experimental surveyed pass and merge paths with --standalone-ai')
    p.add_argument('--battle-joint', action='store_true',
                   help='Trial a traffic speed envelope calculated for the selected path')
    p.add_argument('--block-joint-pull-out', action='store_true',
                   help='Place a third car in the requested lane of the pass-left fixture')
    p.add_argument('--battle-grip-paths', action='store_true',
                   help='Trial the surveyed tire-force budget on ordinary pass and merge paths')
    p.add_argument('--battle-corner', action='store_true',
                   help='Allow experimental late-apex and inside-braking candidates with --battle-path')
    p.add_argument('--measured-aero-preview', action='store_true',
                   help='Use measured downforce under traffic in the standalone braking forecast')
    p.add_argument('--corner-choice', choices=('late_apex', 'inside_brake'),
                   help='Compare the chosen feasible tactic in the corner fixture')
    p.add_argument('--expect-late-dive-rejection', action='store_true',
                   help='Require the inside pass to be rejected because overlap would begin after turn-in')
    p.add_argument('--corner-fixture-station', type=float, default=13703)
    p.add_argument('--corner-lead-speed', type=float, default=18)
    p.add_argument('--corner-lead-gap', type=float, default=55)
    p.add_argument('--corner-lead-offset', type=float, default=0)
    p.add_argument('--switchback-station', type=float, help='Start the switchback fixture at a surveyed station')
    p.add_argument('--switchback-gap', type=float, default=23,
                   help='Separation in metres between the defender and the initial pursuer')
    p.add_argument('--switchback-paces', nargs=2, type=float, default=(22,38), metavar=('DEFENDER','PURSUER'),
                   help='Initial role pace limits in m/s before the switchback reversal')
    p.add_argument('--wake-lead-gap', type=float,
                   help='Change the staged lead gap in a wake fixture, in metres (default: 26)')
    p.add_argument('--wake-lead-pace', type=float,
                   help='Change the straight wake leader pace cap in m/s (default: 80)')
    p.add_argument('--wake-start-station', type=float,
                   help='Stage the straight wake fixture at a surveyed station before the next braking zone')
    p.add_argument('--wake-lead-offset', type=float,
                   help='Stage the wake leader laterally off-line on Döttinger Höhe, in metres')
    p.add_argument('--held-lead-gear', action='store_true',
                   help='Hold the pass-settled leader in first gear instead of applying a low speed target')
    p.add_argument('--pass-on-approach', action='store_true',
                   help='Use a longer gap and let the chaser pass the gear-limited leader on first approach')
    p.add_argument('--release-lead-gear-on-commit', action='store_true',
                   help='With --held-lead-gear, let the leader resume normal driving the moment the chaser commits')
    p.add_argument('--galgenkopf-exit', choices=('matched', 'better-chaser', 'off-line', 'unrestricted'),
                   help='Compare equal-spec exits into Döttinger Höhe with a matched, faster, or off-line case')
    p.add_argument('--galgenkopf-exit-gap', type=float,
                   help='Change the staged gap for the Galgenkopf exit case, in metres (default: 25)')
    p.add_argument('--galgenkopf-start-station', type=float,
                   help='Choose an unrestricted start on the surveyed approach or corner (default: 17855)')
    p.add_argument('--tiergarten-overlap', action='store_true',
                   help='Replay a settled side-by-side pass upstream of the Tiergarten narrowing')
    p.add_argument('--same-side-replan', action='store_true',
                   help='Move the pass-pace leader toward the opening as the chaser pulls out')
    p.add_argument('--galgenkopf-closing-speed', type=float,
                   help='Seed up to 2.5 m/s of closing speed for an unrestricted rolling approach')
    p.add_argument('--galgenkopf-driver-profiles', nargs=2, choices=DRIVER_PROFILES, metavar=('CHASER', 'LEADER'),
                   help='Use two calibrated driver profiles in an unrestricted Galgenkopf race')
    p.add_argument('--section-roll-speed', type=float,
                   help='Seed the base rolling speed in m/s for unrestricted Galgenkopf or its solo control')
    p.add_argument('--battle-fixture', choices=('stopped', 'rolling', 'spin-recovery', 'retired-leader', 'pass-left', 'pass-right', 'pass-narrow', 'pass-traffic', 'pass-corner', 'pass-pace', 'pass-settled', 'pass-handoff', 'defense', 'defense-narrow', 'blue-yield', 'switchback', 'wake-straight', 'wake-corner'),
                   help='Compare matched GT3s with scripted traffic')
    p.add_argument('--reverse-fixture-cars', action='store_true',
                   help='Swap which of the two staged Scintillas follows')
    p.add_argument('--grid-cars', type=int, choices=range(3, 7),
                   help='Verify a staged grid has the requested number of cars and record controller cost')
    p.add_argument('--grid-three-wide', action='store_true', help='Stage a measured overlap on both sides of the middle car')
    p.add_argument('--grid-three-wide-corner', action='store_true',
                   help='Stage rolling three-wide traffic on a surveyed bend instead of the straight')
    p.add_argument('--grid-full-race', action='store_true',
                   help='Drive a full official lap from a surveyed six-car grid with unrestricted pace')
    p.add_argument('--grid-unrestricted-pace', action='store_true',
                   help='Skip the scripted speed caps in a bounded two-wide grid check')
    p.add_argument('--grid-contested-pass', action='store_true', help='Stage two attackers behind the same open lane')
    p.add_argument('--grid-engine-maps', nargs=6, type=int, metavar='MAP',
                   help='Engine map per grid slot: map 2 is a real, uncapped pace handicap')
    p.add_argument('--grid-row-gap', type=float, default=12,
                   help='Metres between grid rows; the default 12 m is nose-to-tail at racing speed')
    p.add_argument('--grid-no-pace-cap', action='store_true',
                   help='Stage the grid with no pace cap: each car keeps its real clear-air pace')
    p.add_argument('--grid-tire-temps', nargs=6, type=float, metavar='C',
                   help='Tyre preheat per grid slot: a real grip handicap, no pace cap')
    p.add_argument('--grid-corner-forecast', choices=('on', 'off'), default='on',
                   help='Corner pass forecast for the grid cars; off keeps the straight gate')
    p.add_argument('--kallenhard-exit-line', action='store_true',
                   help='Test the surveyed standalone line adjustment at Kallenhard exit')
    p.add_argument('--eiskurve-line', action='store_true',
                   help='Test the surveyed standalone line adjustment through Eiskurve')
    p.add_argument('--eschbach-line', action='store_true',
                   help='Test the surveyed standalone line adjustment through Eschbach')
    p.add_argument('--hatzenbach-line', action='store_true',
                   help='Test the surveyed standalone line adjustment through Hatzenbach S')
    p.add_argument('--solo-pace-calibration', action='store_true',
                   help='Apply the verified Nordschleife Scintilla solo pace calibration')
    p.add_argument('--solo-grip-reserve', type=float,
                   help='Set the standalone tire-budget multiplier for a matched pace test')
    p.add_argument('--mutkurve-exit-line', action='store_true',
                   help='Test the surveyed standalone line adjustment through Mutkurve exit')
    p.add_argument('--solo-risk-window', action='append', type=float, nargs=3,
                   metavar=('START_M', 'END_M', 'DELTA'),
                   help='Increase standalone planner Risk over a surveyed station range (repeatable)')
    p.add_argument('--solo-brake-lead-window', action='append', type=float, nargs=3,
                   metavar=('START_M', 'END_M', 'SECONDS'),
                   help='Reduce brake application preview on a supported standalone approach')
    p.add_argument('--solo-lateral-damping-window', action='append', type=float, nargs=3,
                   metavar=('START_M', 'END_M', 'GAIN'),
                   help='Increase standalone damping against outward drift near the edge')
    p.add_argument('--solo-yaw-damping-window', action='append', type=float, nargs=3,
                   metavar=('START_M', 'END_M', 'GAIN'),
                   help='Increase standalone damping against yaw beyond the line preview')
    p.add_argument('--solo-brake-reserve-window', action='append', type=float, nargs=3,
                   metavar=('START_M', 'END_M', 'FRACTION'),
                   help='Reserve longitudinal grip in the standalone braking envelope')
    p.add_argument('--settled-exit-power', action='store_true',
                   help='Test faster power recovery once body slip is unwinding and rear tires are loaded')
    p.add_argument('--progressive-brake-preview', action='store_true',
                   help='Test the measured brake pedal rise model in a full-course solo run')
    p.add_argument('--solo-force-plan', action='store_true',
                   help='Test continuous line geometry and combined-force braking through a solo lap')
    p.add_argument('--power-pace',action='store_true',help='Test native power retention in clear air')
    p.add_argument('--late-approach',action='store_true',help='Test later clear-air brake engagement; can be paired with --power-pace')
    p.add_argument('--brake-response',action='store_true',help='Test measured clear-air brake pedal response')
    p.add_argument('--brake-torque',action='store_true',help='Test configured wheel-torque brake pedal conversion')
    p.add_argument('--physical-approach',action='store_true',help='Test force-budget approach inside the raw planned speed envelope')
    p.add_argument('--force-reserve',type=float,help='Test nominal force-model reserve between0.85 and1.0')
    p.add_argument('--surface-corners',action='store_true',help='Test surveyed corner force budget with mandatory raw vertical crest caps')
    p.add_argument('--front-velocity-connection',action='store_true',help='Match the near-field connection tangent to actual front-reference motion')
    p.add_argument('--ego-anchored-connection',action='store_true',help='Build the joined near-field trajectory from the actual current front position')
    p.add_argument('--tire-peak-budget',action='store_true',help='Test supported KTS peak-base forecast without native slip compensation')
    p.add_argument('--line-tracking',action='store_true',help='Test bounded road-relative steering feedback with the native plan anchor')
    p.add_argument('--corridor',action='store_true',help='Test final road-corridor enforcement after preferred-line placement')
    p.add_argument('--opening-repair',action='store_true',help='Test local surveyed opening-barrier line repair')
    p.add_argument('--validation-engine-map', type=int, choices=(1, 2),
                   help='Hold a measured cockpit engine map for a fresh standalone solo section')
    p.add_argument('--heading-transport', type=float, nargs=2, metavar=('START_M', 'END_M'),
                   help='Try road-relative join heading on a bounded solo interval')
    p.add_argument('--brake-slew',action='store_true',help='Test native progressive brake slew')
    p.add_argument('--brake-torque-scaling',action='store_true',help='Test caliper torque normalization for moderate brake requests')
    p.add_argument('--brake-trail-fade',action='store_true',help='Test trail-braking fade with steering angle')
    p.add_argument('--damage-limit',type=float,default=5,help='Maximum cumulative same-channel damage increase (default:5)')
    p.add_argument('--flatout-aggression', action='store_true',
                   help='Test risk 2.0 in four telemetry-backed flat-out windows')
    p.add_argument('--validation-abs', type=int, choices=range(13), help='Set the ABS level for a solo section')
    p.add_argument('--validation-tc', type=int, choices=range(11), help='Set the traction control level for a solo section')
    p.add_argument('--validation-driver-profile', choices=DRIVER_PROFILES,
                   help='Calibrate one experimental driver profile in a standalone solo run')
    p.add_argument('--grid-driver-profiles', nargs=6, choices=DRIVER_PROFILES,
                   help='Assign an experimental driver profile to each full-race grid slot in order')
    p.add_argument('--roster-driver-profiles', action='store_true',
                   help='Validate the race mission’s normal driver profile assignment on a staged grid')
    p.add_argument('--validation-tire-temp', type=float,
                   help='Set the soaked starting tire temperature in a standalone solo section (°C)')
    a = p.parse_args()
    if a.solo_grip_reserve is not None and (
            not (a.standalone_solo or a.standalone_ai) or not .85 <= a.solo_grip_reserve <= 1.04):
        p.error('--solo-grip-reserve requires a standalone controller and a value from 0.85 to 1.04')
    validation_aids = {key: value for key, value in (('engineMap', a.validation_engine_map),
                       ('abs', a.validation_abs), ('tractionControl', a.validation_tc)) if value is not None}
    pass_fixture = bool(a.battle_fixture and a.battle_fixture.startswith('pass-'))
    control_fixture = a.battle_fixture in ('defense', 'defense-narrow', 'blue-yield', 'switchback')
    settled_fixture = a.battle_fixture == 'pass-settled'
    retired_fixture = a.battle_fixture == 'retired-leader'
    wake_fixture = a.battle_fixture in ('wake-straight', 'wake-corner')
    fixture_size = 3 if a.battle_fixture == 'pass-traffic' or a.block_joint_pull_out else 2
    if a.solo_pace_calibration:
        if not (a.standalone_solo or a.standalone_ai):
            p.error('--solo-pace-calibration requires --standalone-solo or --standalone-ai')
        surface = json.loads(SURFACE.read_bytes())
        calibration = json.loads(SURFACE.with_name('solo_pace_calibration.json').read_bytes())
        if calibration['schemaVersion'] != 1 or calibration['baseLineSha256'] != surface['sourceHashes']['line_candidate.json']:
            p.error('solo pace calibration does not match the active surveyed line')
        for option, key in (('solo_risk_window', 'soloRiskWindows'),
                            ('solo_brake_reserve_window', 'soloBrakeReserveWindows'),
                            ('solo_lateral_damping_window', 'soloLateralDampingWindows'),
                            ('solo_yaw_damping_window', 'soloYawDampingWindows')):
            setattr(a, option, calibration[key] + (getattr(a, option) or []))
        a.kallenhard_exit_line = a.kallenhard_exit_line or calibration['kallenhardExitLine']
        a.eiskurve_line = a.eiskurve_line or calibration['eiskurveLine']
        a.eschbach_line = a.eschbach_line or calibration['eschbachLine']
    if a.kallenhard_exit_line and not (a.standalone_solo or a.standalone_ai):
        p.error('--kallenhard-exit-line requires --standalone-solo or --standalone-ai')
    if a.eiskurve_line and not (a.standalone_solo or a.standalone_ai):
        p.error('--eiskurve-line requires --standalone-solo or --standalone-ai')
    if a.eschbach_line and not (a.standalone_solo or a.standalone_ai):
        p.error('--eschbach-line requires --standalone-solo or --standalone-ai')
    if a.hatzenbach_line and not (a.standalone_solo or a.standalone_ai):
        p.error('--hatzenbach-line requires --standalone-solo or --standalone-ai')
    if a.mutkurve_exit_line and not (a.standalone_solo or a.standalone_ai):
        p.error('--mutkurve-exit-line requires --standalone-solo or --standalone-ai')
    risk_windows = sorted(a.solo_risk_window or [])
    brake_lead_windows = sorted(a.solo_brake_lead_window or [])
    lateral_damping_windows = sorted(a.solo_lateral_damping_window or [])
    yaw_damping_windows = sorted(a.solo_yaw_damping_window or [])
    brake_reserve_windows = sorted(a.solo_brake_reserve_window or [])
    if any((risk_windows, brake_lead_windows, lateral_damping_windows, yaw_damping_windows, brake_reserve_windows)):
        if not (a.standalone_solo or a.standalone_ai):
            p.error('planner windows require --standalone-solo or --standalone-ai')
        track_length = json.loads(SURFACE.read_bytes())['lengthM']
        for name, windows, limit in (('solo-risk-window', risk_windows, .80),
                                     ('solo-brake-lead-window', brake_lead_windows, .045),
                                     ('solo-lateral-damping-window', lateral_damping_windows, .45),
                                     ('solo-yaw-damping-window', yaw_damping_windows, .12),
                                     ('solo-brake-reserve-window', brake_reserve_windows, .12)):
            previous_end = 0
            for start, end, delta in windows:
                if not previous_end <= start < end <= track_length or not 0 < delta <= limit:
                    p.error(f'--{name} requires nonoverlapping in-track ranges and a value in (0, {limit}]')
                previous_end = end
    if a.flatout_aggression and (not a.single or a.continue_run or a.standalone_solo):
        p.error('--flatout-aggression requires a fresh solo run with the native controller')
    if a.standalone_solo and (not a.single or a.continue_run or a.line_only or a.solo_force_plan
                              or a.progressive_brake_preview or a.settled_exit_power):
        p.error('--standalone-solo requires a fresh solo run with the surveyed surface')
    if a.standalone_ai and (a.single or a.continue_run or a.standalone_solo or a.line_only
                            or a.start_station is not None):
        p.error('--standalone-ai requires a fresh multi-car run without --single, --standalone-solo, --line-only or --start-station')
    if a.paired_race and (not a.standalone_ai or a.battle_fixture or a.grid_cars):
        p.error('--paired-race requires --standalone-ai, without a scripted fixture or --grid-cars')
    if a.no_battle and not a.standalone_ai:
        p.error('--no-battle requires --standalone-ai')
    if a.battle_path and (not a.standalone_ai or a.no_battle or (a.battle_fixture and not (pass_fixture or control_fixture))):
        p.error('--battle-path requires standalone battle outside the follow-only fixture')
    if a.battle_grip_paths and not a.battle_path:
        p.error('--battle-grip-paths requires --battle-path')
    if a.battle_joint and not a.battle_path:
        p.error('--battle-joint requires --battle-path')
    if a.block_joint_pull_out and not (a.battle_joint and a.battle_fixture == 'pass-left'):
        p.error('--block-joint-pull-out requires --battle-joint --battle-fixture pass-left')
    if a.battle_corner and not a.battle_path:
        p.error('--battle-corner requires --battle-path')
    if a.measured_aero_preview and (not a.standalone_ai or a.no_battle):
        p.error('--measured-aero-preview requires standalone battle')
    if a.corner_choice and (not a.battle_corner or a.battle_fixture != 'pass-corner'):
        p.error('--corner-choice requires --battle-corner and --battle-fixture pass-corner')
    if a.expect_late_dive_rejection and a.corner_choice != 'inside_brake':
        p.error('--expect-late-dive-rejection requires --corner-choice inside_brake')
    if a.battle_fixture == 'pass-corner' and (not math.isfinite(a.corner_fixture_station) or a.corner_fixture_station<0
                                              or not 8<=a.corner_lead_speed<=40 or not 10<=a.corner_lead_gap<=90
                                              or not -2.5<=a.corner_lead_offset<=2.5):
        p.error('corner fixture requires a valid station, leader speed 8–40 m/s, gap 10–90 m, and offset within 2.5 m')
    if a.switchback_station is not None and (a.battle_fixture != 'switchback'
                                              or not math.isfinite(a.switchback_station) or a.switchback_station < 23):
        p.error('--switchback-station requires --battle-fixture switchback and an in-track starting station of at least 23 m')
    if a.battle_fixture=='switchback':
        defender_pace,pursuer_pace=a.switchback_paces
        if not 12<=a.switchback_gap<=40 or not 15<=defender_pace<=30 or not defender_pace+5<=pursuer_pace<=45:
            p.error('switchback needs a 12–40 m gap, 15–30 m/s defender and a pursuer at least 5 m/s faster')
        if (a.switchback_station or 14422)<a.switchback_gap:
            p.error('switchback pursuer must start on the surveyed course')
    elif a.switchback_gap!=23 or tuple(a.switchback_paces)!=(22,38):
        p.error('--switchback-gap and --switchback-paces require the switchback fixture')
    if a.held_lead_gear and not settled_fixture:
        p.error('--held-lead-gear requires --battle-fixture pass-settled')
    if a.pass_on_approach and not a.held_lead_gear:
        p.error('--pass-on-approach requires --held-lead-gear')
    if a.release_lead_gear_on_commit and not a.held_lead_gear:
        p.error('--release-lead-gear-on-commit requires --held-lead-gear')
    if a.galgenkopf_exit and a.battle_fixture != 'pass-pace':
        p.error('--galgenkopf-exit requires --battle-fixture pass-pace')
    if a.tiergarten_overlap and (a.battle_fixture != 'pass-pace' or not a.battle_joint or a.galgenkopf_exit):
        p.error('--tiergarten-overlap requires --battle-fixture pass-pace --battle-joint')
    if a.same_side_replan and (a.battle_fixture != 'pass-pace' or a.galgenkopf_exit or a.tiergarten_overlap):
        p.error('--same-side-replan requires the ordinary pass-pace fixture')
    if a.galgenkopf_exit == 'unrestricted' and a.corner_choice:
        p.error('Unrestricted Galgenkopf runs choose their own corner tactics')
    if a.galgenkopf_driver_profiles and a.galgenkopf_exit != 'unrestricted':
        p.error('--galgenkopf-driver-profiles requires an unrestricted Galgenkopf race')
    if a.galgenkopf_start_station is not None and (
        a.galgenkopf_exit != 'unrestricted' or not 17500 <= a.galgenkopf_start_station <= 17855
    ):
        p.error('--galgenkopf-start-station requires an unrestricted Galgenkopf race and station 17500–17855')
    if a.galgenkopf_closing_speed is not None and (
        a.galgenkopf_exit != 'unrestricted' or a.section_roll_speed is None
        or not 0 < a.galgenkopf_closing_speed <= 2.5
        or a.section_roll_speed+a.galgenkopf_closing_speed>40
    ):
        p.error('--galgenkopf-closing-speed requires an unrestricted rolling start and positive closing speed up to 2.5 m/s')
    if a.section_roll_speed is not None and (not 15<=a.section_roll_speed<=40 or not (
        a.galgenkopf_exit=='unrestricted' or a.single and a.standalone_solo and a.start_station is not None
    )):
        p.error('--section-roll-speed requires an unrestricted Galgenkopf race or solo section and 15–40 m/s')
    minimum_galgenkopf_gap = 10 if a.galgenkopf_exit == 'unrestricted' else 15
    if a.galgenkopf_exit_gap is not None and (not a.galgenkopf_exit or not minimum_galgenkopf_gap<=a.galgenkopf_exit_gap<=50):
        p.error(f'--galgenkopf-exit-gap requires --galgenkopf-exit and a gap of {minimum_galgenkopf_gap}–50 m')
    if a.wake_lead_gap is not None and (not wake_fixture or not 10<=a.wake_lead_gap<=70):
        p.error('--wake-lead-gap requires a wake fixture and 10–70 m of separation')
    if a.wake_lead_pace is not None and (a.battle_fixture!='wake-straight' or not 55<=a.wake_lead_pace<=80):
        p.error('--wake-lead-pace requires wake-straight and a lead pace from 55 to 80 m/s')
    if a.wake_lead_offset is not None and (a.battle_fixture!='wake-straight' or not -2<=a.wake_lead_offset<=2):
        p.error('--wake-lead-offset requires wake-straight and an offset between -2 and 2 m')
    if a.wake_start_station is not None and (a.battle_fixture!='wake-straight'
                                               or not 18125<=a.wake_start_station<=20100):
        p.error('--wake-start-station requires wake-straight and a station from 18125 to 20100 m')
    if a.battle_fixture == 'switchback' and not a.battle_corner:
        p.error('the switchback fixture requires --battle-corner')
    minimum_fixture_seconds = 16 if pass_fixture or control_fixture or wake_fixture or retired_fixture else 32
    if a.battle_fixture and (a.single or a.continue_run or a.laps or a.start_station is not None or a.seconds < minimum_fixture_seconds):
        p.error(f'--battle-fixture requires a fresh multi-car check of at least {minimum_fixture_seconds} simulated seconds')
    if pass_fixture and not a.battle_path:
        p.error('pass fixtures require --standalone-ai --battle-path')
    if control_fixture and not a.battle_path:
        p.error('race-control fixtures require --standalone-ai --battle-path')
    if a.reverse_fixture_cars and not a.battle_fixture:
        p.error('--reverse-fixture-cars requires --battle-fixture')
    if a.grid_cars and (not a.battle_path or a.battle_fixture or a.no_battle or a.laps and not a.grid_full_race):
        p.error('--grid-cars requires a fresh bounded --standalone-ai --battle-path run')
    if a.grid_full_race and (a.grid_cars != 6 or not a.laps or a.grid_three_wide or a.grid_contested_pass):
        p.error('--grid-full-race requires --grid-cars 6, --laps and the two-wide grid')
    if a.grid_unrestricted_pace and (
        not a.grid_cars or a.grid_full_race or a.grid_three_wide or a.grid_contested_pass
    ):
        p.error('--grid-unrestricted-pace requires a bounded two-wide grid')
    if a.validation_driver_profile and not a.standalone_solo:
        p.error('--validation-driver-profile requires standalone solo')
    if a.grid_driver_profiles and not a.grid_full_race:
        p.error('--grid-driver-profiles requires --grid-full-race')
    if a.roster_driver_profiles and (not a.grid_cars or a.grid_driver_profiles):
        p.error('--roster-driver-profiles requires a grid without explicit driver assignments')
    if a.grid_three_wide and a.grid_cars not in (3, 6):
        p.error('--grid-three-wide requires --grid-cars 3 or 6')
    if a.grid_three_wide_corner and not (a.grid_three_wide and a.grid_cars == 3 and a.battle_joint):
        p.error('--grid-three-wide-corner requires --grid-three-wide --grid-cars 3 --battle-joint')
    if a.grid_contested_pass and (a.grid_cars != 4 or a.grid_three_wide):
        p.error('--grid-contested-pass requires --grid-cars 4')
    if a.settled_exit_power and (not a.single or a.continue_run or a.start_station is not None
                                 or a.solo_force_plan or a.progressive_brake_preview):
        p.error('--settled-exit-power requires a fresh solo run with the reference controller')
    if a.progressive_brake_preview and (not a.single or a.continue_run or a.start_station is not None or a.solo_force_plan):
        p.error('--progressive-brake-preview requires a fresh solo run with the reference line planner')
    if a.solo_force_plan and (not a.single or a.continue_run or a.line_only or a.start_station is not None):
        p.error('--solo-force-plan requires a fresh solo start with the surveyed force model')
    if a.heading_transport:
        heading_begin, heading_end = a.heading_transport
        if not a.single or a.continue_run or not math.isfinite(heading_end) or not 0 <= heading_begin < heading_end:
            p.error('--heading-transport requires an ordered station range and a fresh --single run')
    if validation_aids and (not a.standalone_solo or a.start_station is None):
        p.error('driver-aid validation requires --standalone-solo and --start-station')
    if len(validation_aids)>1:
        p.error('validate one driver-aid setting at a time')
    if a.validation_tire_temp is not None and (not a.standalone_solo or a.start_station is None
                                               or not 35 <= a.validation_tire_temp <= 110):
        p.error('--validation-tire-temp requires a standalone solo section and 35–110 °C')
    if a.start_station is not None:
        if not a.single or a.continue_run or a.laps or not math.isfinite(a.start_station) or a.start_station < 0:
            p.error('--start-station requires a fresh bounded --single run with a nonnegative station')
    if a.damage_limit<=0:
        p.error('--damage-limit must be positive')
    if a.line_tracking and a.ego_anchored_connection:
        p.error('--line-tracking must be tested independently of --ego-anchored-connection')
    if a.brake_response and a.brake_torque:
        p.error('--brake-response and --brake-torque are alternative actuator experiments')
    if a.physical_approach and not a.brake_torque:
        p.error('--physical-approach requires --brake-torque')
    if a.force_reserve is not None and not .85<=a.force_reserve<=1:
        p.error('--force-reserve must be within0.85..1.0')
    if a.baseline_coast and a.late_approach:
        p.error('--baseline-coast and --late-approach are mutually exclusive')
    if shutil.disk_usage(USER).free < 2*1024**3:
        raise RuntimeError('Less than2GB free; leave space for telemetry and simulator memory paging')
    compiler=LuaRuntime()
    sources=list((ROOT/'lua').rglob('*.lua'))+[ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua']
    sources+=list((ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla').glob('*calibration.json'))
    sources.append(SURFACE)
    sources.append(ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')
    sources.append(ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/racers.vehGroup.json')
    sources.append(ROOT/'vehicles/scintilla/sro_gt3_sequential.pc')
    if validation_aids:
        sources.append(ROOT/'vehicles/scintilla/lua/controller/gt3DriverAids.lua')
    source_hashes={}
    for source in sources:
        content=source.read_bytes()
        if source.suffix=='.lua':
            compiler.execute('assert(loadstring(...))',content.decode('utf-8-sig'))
        else:
            json.loads(content)
        source_hashes[source.relative_to(ROOT).as_posix()]=hashlib.sha256(content).hexdigest()
    inspect_runtime = (ROOT / 'tools/inspect_gt3_surface_runtime.lua').read_text()
    for _ in range(120):
        try:
            state = lua(inspect_runtime)
        except TimeoutError:
            continue
        staged_ids = set(state.get('aiVehicles') or [])
        fixture_ready = not (a.battle_fixture or a.paired_race) or sum(
            v.get('model') == 'scintilla' and v['id'] in staged_ids
            and (not a.paired_race or v['id'] != state.get('player'))
            for v in state.get('vehicles', [])
        ) >= fixture_size
        grid_ready = not a.grid_cars or len(state.get('aiVehicles') or []) == a.grid_cars
        if fixture_ready and grid_ready and state.get('aiVehicles') and ((a.continue_run and state.get('raceActive') and state.get('run')) or (state.get('buttons') and not state.get('raceActive'))):
            break
        time.sleep(.5)
    else:
        raise RuntimeError('No staged production grid')
    if (a.standalone_ai or a.standalone_solo) and (a.grid_cars or a.battle_fixture or a.paired_race or a.single):
        expected_config = json.loads(SURFACE.read_bytes())['vehicleConfig']
        mismatches = {v['id']: v.get('config') for v in state['vehicles'] if v['id'] in staged_ids
                      and Path((v.get('config') or '').replace('\\', '/')).stem != expected_config}
        if mismatches:
            raise RuntimeError(f'Expected matched {expected_config} configurations for the staged cars: {mismatches}')
    mounted_race = None
    if a.paired_race:
        mounted_path = Path(lua('''local id=gameplay_missions_missionManager.getForegroundMissionId()
            local mission=assert(gameplay_missions_missions.getMissionById(id))
            return FS:getFileRealPath(mission.missionTypeData.raceFile)'''))
        mounted_race = {'path': str(mounted_path),
                        'sha256': hashlib.sha256(mounted_path.read_bytes()).hexdigest()}
    if a.flatout_aggression:
        lua("""local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        assert(not s.raceActive and s.gt3FlatOutAggressionTrial == false, 'Load the updated mission at a fresh grid')
        return true""")
    # multiSpawn needs simulation time to finish its spawn delay/callbacks.
    # Pausing before the start screen can strand a partially positioned grid.
    call('pause_physics')
    # The production mission enables the standalone battle configuration by
    # default. Validation runs opt in through their own flags, so keep the
    # native and uncalibrated controls available from the same staged grid.
    lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
    local launch=s.startRaceLaunch
    s.startRaceLaunch=function(self,transition)
      self.productionStandaloneDefaults=%s
      self.fullTelemetryRequested=true
      launch(self,transition)
    end
    return true""" % ('true' if a.roster_driver_profiles else 'false'))
    ids = list(state['aiVehicles'])
    player = state.get('player')
    if a.battle_fixture or a.paired_race:
        scintillas = {v['id'] for v in state['vehicles'] if v.get('model') == 'scintilla'}
        eligible = scintillas.intersection(ids)
        if a.paired_race:
            eligible.discard(player)
        ids = sorted(eligible)[:fixture_size]
        if a.reverse_fixture_cars:
            ids[0], ids[1] = ids[1], ids[0]
        excluded = sorted(scintillas.difference(ids))
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local collect=s.updateVehicleIds
        local roster={%s}
        local enrolled={}
        for _,id in ipairs(roster) do enrolled[id]=true end
        s.updateVehicleIds=function(self,transition)
          collect(self,transition)
          self.aiVehIds=roster
          self.playerVehicleId=roster[1]
          for index=0,be:getObjectCount()-1 do
            local car=be:getObject(index)
            local id=car:getID()
            if car:getJBeamFilename()=='scintilla' and not enrolled[id] then car:setActive(0) end
          end
        end
        s:updateVehicleIds()
        local follower=assert(be:getObjectByID(roster[1]));follower:setActive(1);be:enterVehicle(0,follower)
        return true''' % ','.join(map(str, ids)))
    elif a.single:
        if player in ids:
            ids = [player]
            excluded = [x for x in state['aiVehicles'] if x != player]
        else:
            excluded = ids[1:]
            ids = ids[:1]
        for v in state.get('vehicles', []):
            vid = v.get('id')
            if vid and vid != ids[0] and v.get('model') == 'scintilla' and vid not in excluded:
                excluded.append(vid)
    else:
        excluded = []
    assigned_profiles = a.grid_driver_profiles or a.galgenkopf_driver_profiles
    driver_profiles = dict(zip(ids, assigned_profiles)) if assigned_profiles else (
        {ids[0]: a.validation_driver_profile} if a.validation_driver_profile else {})
    if a.roster_driver_profiles:
        profiles = lua('''local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
          local byId={}
          for _,id in ipairs(s.aiVehIds) do
            byId[tostring(id)]=s:getStandaloneDriverProfile(s.vehicleRosterMap[id])
          end
          return jsonEncode(byId)''')
        driver_profiles = {int(vehicle): profile for vehicle, profile in profiles.items()}
        if set(driver_profiles) != set(ids) or len(set(driver_profiles.values())) < 2:
            raise RuntimeError('Staged roster does not have distinct named driver profiles for every car')
    if not a.continue_run:
        call('step_physics', {'steps': 40})  # Spawn velocity is undefined until the first physics update.
        ids_str = ','.join(str(x) for x in ids)
        # Solo checks temporarily move the view and isolate one car. A
        # multi-car check needs the actual player and opponent enrollment.
        if a.single:
            lua("""
        local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local watched=%d
        local observed=assert(be:getObjectByID(watched))
        s.playerVehicleId=watched
        local collect=s.updateVehicleIds
        s.updateVehicleIds=function(self,trans)
          collect(self,trans)
          self.aiVehIds={watched}
          self.playerVehicleId=watched
          -- The start screen can appear before every opponent is spawned.
          -- Recheck world vehicles on final enrollment as well as staging.
          self.gt3ValidationExcluded=self.gt3ValidationExcluded or {}
          for index=0,be:getObjectCount()-1 do
            local car=be:getObject(index)
            local id=car and car:getID()
            if id and id~=watched and car:getJBeamFilename()=='scintilla' then
              car:setActive(0)
              self.gt3ValidationExcluded[id]=true
            end
          end
        end
        s:updateVehicleIds()
        observed:setActive(1)
        be:enterVehicle(0,observed)
        return true
            """ % ids[0])
        lua("for _,id in ipairs("+'{'+ids_str+'}'+") do local v=be:getObjectByID(id);if v then v:setActive(1) end end;return true")
        if excluded:
            lua("for _,id in ipairs("+'{'+','.join(map(str,excluded))+'}'+") do local v=be:getObjectByID(id);if v then v:setActive(0) end end;return true")
        if a.line_only:
            lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
            local old=s.startRaceLaunch
            s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
              local v=be:getObjectByID(id);if v then v:queueLuaCommand('if ai and ai.setParameters then ai.setParameters({gt3SurfaceForceEnabled=false}) end') end
            end end;return true""")
    if a.baseline_coast and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3ClearAirPaceEnabled=false})') end
        end end;return true""")
    if a.power_pace and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3NativePowerPaceEnabled=true})') end
        end end;return true""")
    if a.late_approach and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3ClearAirPaceEnabled=true})') end
        end end;return true""")
    if a.brake_response and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3BrakeResponsePaceEnabled=true})') end
        end end;return true""")
    if a.corridor and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3EnforceFinalCorridor=true})') end
        end end;return true""")
    if a.brake_torque and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3BrakeTorquePaceEnabled=true})') end
        end end;return true""")
    if a.opening_repair and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3OpeningLineRepairEnabled=true})') end
        end end;return true""")
    if a.physical_approach and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3PhysicalApproachPaceEnabled=true})') end
        end end;return true""")
    if a.force_reserve is not None and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3SurfaceGripReserveOverride="""+str(a.force_reserve)+"""})') end
        end end;return true""")
    if a.surface_corners and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3SurfaceCornerBudgetEnabled=true})') end
        end end;return true""")
    if a.front_velocity_connection and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3FrontVelocityConnectionEnabled=true})') end
        end end;return true""")
    if a.ego_anchored_connection and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3EgoAnchoredConnectionEnabled=true})') end
        end end;return true""")
    if a.line_tracking and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3LineTrackingEnabled=true})') end
        end end;return true""")
    if a.tire_peak_budget and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3TirePeakBudgetEnabled=true})') end
        end end;return true""")
    if a.matched_coast and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand([[assert(ai.setGt3CoastCalibration(jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/matched_coast_calibration.json'),'scintilla','sro_gt3_sequential'))]]) end
        end end;return true""")
    if a.brake_slew and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3BrakeSlewEnabled=true})') end
        end end;return true""")
    if a.brake_torque_scaling and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3BrakeTorqueScalingEnabled=true})') end
        end end;return true""")
    if a.brake_trail_fade and not a.continue_run:
        lua("""local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans) old(self,trans);for _,id in ipairs(self.aiVehIds or {}) do
          local v=be:getObjectByID(id);if v then v:queueLuaCommand('ai.setParameters({gt3BrakeTrailFadeEnabled=true})') end
        end end;return true""")
    if a.heading_transport:
        begin, end = a.heading_transport
        lua('''local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local old=s.startRaceLaunch
        s.startRaceLaunch=function(self,trans)
          old(self,trans)
          for _,id in ipairs(self.aiVehIds or {}) do
            local v=be:getObjectByID(id)
            if v then v:queueLuaCommand('ai.setParameters({gt3HeadingTransportZone={%.3f,%.3f}})') end
          end
        end
        return true''' % (begin, end))
    def controller_settings(parameter):
        settings = parameter + '=true'
        if parameter == 'gt3StandaloneSoloEnabled':
            if a.solo_grip_reserve is not None:
                settings += f',gt3SoloGripReserve={a.solo_grip_reserve:.9g}'
            for name, windows in (('gt3SoloRiskWindows', risk_windows),
                                  ('gt3SoloBrakeLeadWindows', brake_lead_windows),
                                  ('gt3SoloLateralDampingWindows', lateral_damping_windows),
                                  ('gt3SoloYawDampingWindows', yaw_damping_windows),
                                  ('gt3SoloBrakeReserveWindows', brake_reserve_windows)):
                if windows:
                    encoded = ','.join('{%.9g,%.9g,%.9g}' % tuple(window) for window in windows)
                    settings += ',' + name + '={' + encoded + '}'
            if a.kallenhard_exit_line:
                settings += ',gt3KallenhardExitLineEnabled=true'
            if a.eiskurve_line:
                settings += ',gt3EiskurveLineEnabled=true'
            if a.eschbach_line:
                settings += ',gt3EschbachLineEnabled=true'
            if a.hatzenbach_line:
                settings += ',gt3HatzenbachLineEnabled=true'
            if a.mutkurve_exit_line:
                settings += ',gt3MutkurveExitLineEnabled=true'
            if a.grid_cars or a.paired_race:
                settings += ',gt3MeasureStandaloneCost=true'
            if a.grid_full_race or a.galgenkopf_exit == 'unrestricted' or a.tiergarten_overlap:
                settings += ',gt3ValidationPaceBias=0'
            if a.standalone_ai and not a.no_battle:
                settings += ',gt3SoloBattleEnabled=true'
                if a.measured_aero_preview:
                    settings += ',gt3MeasuredAeroPreview=true'
                if a.battle_path:
                    settings += ',gt3SoloBattlePathEnabled=true'
                if a.battle_joint:
                    settings += ',gt3SoloBattleJointEnabled=true'
                if a.tiergarten_overlap:
                    settings += ',gt3SoloBattleFollowOnly=true'
                if a.battle_grip_paths:
                    settings += ',gt3SoloBattleGripPathsEnabled=true'
                if a.battle_corner:
                    settings += ',gt3SoloBattleCornerEnabled=true'
                if a.corner_choice:
                    settings += f',gt3ValidationCornerChoice="{a.corner_choice}"'
                if pass_fixture:
                    if a.block_joint_pull_out or (fixture_size == 2 and a.battle_fixture not in (
                        'pass-corner', 'pass-pace', 'pass-settled', 'pass-handoff'
                    )):
                        settings += ',gt3ValidationPassSide=' + ('1' if a.battle_fixture == 'pass-left' else '-1')
                elif a.battle_fixture and not control_fixture:
                    settings += ',gt3SoloBattleFollowOnly=true'
        return settings

    def apply_controller_parameter(settings, every_car):
        ids = 'self.aiVehIds or {}' if every_car else '{self.aiVehIds[1]}'
        lua('''local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
        local launch=s.startRaceLaunch
        s.startRaceLaunch=function(self,transition)
          launch(self,transition)
          for _,id in ipairs(%s) do
            local car=be:getObjectByID(id)
            if car then car:queueLuaCommand('ai.setParameters({%s})') end
          end
        end
        return true''' % (ids, settings))

    controller_trials = (
        ((a.standalone_solo or a.standalone_ai), 'gt3StandaloneSoloEnabled'),
        (a.solo_force_plan, 'gt3SoloForcePlanEnabled'),
        (a.progressive_brake_preview, 'gt3ProgressiveBrakePreviewEnabled'),
        (a.settled_exit_power, 'gt3SettledExitPowerEnabled'),
    )
    for enabled, parameter in controller_trials:
        if not enabled:
            continue
        apply_controller_parameter(controller_settings(parameter),
                                   parameter == 'gt3StandaloneSoloEnabled' and a.standalone_ai)
    if driver_profiles and not a.roster_driver_profiles:
        assignments = ','.join(f'[{vehicle}]={json.dumps(profile)}' for vehicle,profile in driver_profiles.items())
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local launch=s.startRaceLaunch
        local assignments={%s}
        s.startRaceLaunch=function(self,transition)
          local live=self.raceActive
          launch(self,transition)
          if not live and self.raceActive and not self.launchError then
            for id, profile in pairs(assignments) do
              assert(be:getObjectByID(id)):queueLuaCommand('ai.setParameters({gt3ValidationDriverProfile='..serialize(profile)..'})')
            end
          end
        end
        return true''' % assignments)
    section_start = None
    if a.start_station is not None or a.battle_fixture or a.grid_cars:
        section_helper = ROOT / 'tools/arm_gt3_section_start.lua'
        source_hashes[section_helper.relative_to(ROOT).as_posix()] = hashlib.sha256(section_helper.read_bytes()).hexdigest()
        source = section_helper.read_text(encoding='utf-8-sig')
        if a.grid_cars:
            three_wide = 'true' if a.grid_three_wide else 'false'
            contest = 'true' if a.grid_contested_pass else 'false'
            section_args = (f'18400,{{cars={a.grid_cars},threeWide={three_wide},contest={contest},'
                            f'gapM={a.grid_row_gap:.1f}}}')
            if a.grid_three_wide_corner:
                section_args = '17261,{cars=3,threeWide=true,threeWideCorner=true},nil,nil,16'
        elif control_fixture:
            section_args = {'blue-yield': '18400,-23', 'defense': '14422,-23',
                            'defense-narrow': '11925,-17',
                            'switchback': f'{a.switchback_station or 14422:.3f},{-a.switchback_gap:.3f}'}[a.battle_fixture]
        elif a.battle_fixture == 'pass-narrow':
            section_args = '20050,55'
        elif a.battle_fixture == 'pass-corner':
            section_args = f'{a.corner_fixture_station:.3f},{a.corner_lead_gap:.3f},nil,{a.corner_lead_offset:.3f}'
        elif a.galgenkopf_exit:
            section_args = f'{a.galgenkopf_start_station or 17855:.3f},{a.galgenkopf_exit_gap or 25:.3f}'
            if a.section_roll_speed is not None:
                section_args += f',nil,nil,{a.section_roll_speed:.3f}'
                if a.galgenkopf_closing_speed is not None:
                    section_args += f',{a.galgenkopf_closing_speed:.3f}'
        elif a.tiergarten_overlap:
            section_args = '18400,45'
        elif a.battle_fixture in ('pass-pace', 'pass-handoff'):
            section_args = '18200,30,nil,-.85' if a.same_side_replan else '18200,30'
        elif settled_fixture:
            section_args = '18400,85' if a.pass_on_approach else '18400,30'
        elif wake_fixture:
            wake_station = a.wake_start_station or (18400 if a.battle_fixture == 'wake-straight' else 13703)
            section_args = f'{wake_station},{a.wake_lead_gap or 26:.3f},nil,{a.wake_lead_offset or 0:.3f}'
        elif fixture_size == 3:
            section_args = '18400,55,2.95'
        else:
            section_args = '18400,55' if pass_fixture else ('550,12' if a.battle_fixture else f'{a.start_station:.3f}')
            if a.section_roll_speed is not None:
                section_args += f',nil,nil,nil,{a.section_roll_speed:.3f}'
        section_start = lua(f'return (function(...)\n{source}\nend)({section_args})')
        print(json.dumps({'sectionStart': section_start}), flush=True)
    if a.validation_tire_temp is not None:
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local launch=s.startRaceLaunch
        s.startRaceLaunch=function(self,transition)
          local live=self.raceActive
          launch(self,transition)
          if not live and self.raceActive and not self.launchError then
            assert(be:getObjectByID(%d)):queueLuaCommand([[
              local tire=assert(rawget(extensions,'luukstyrethermalsandwear'))
              assert(tire.preheatTyres)('soaked',%.6g)
            ]])
          end
        end
        return true''' % (ids[0],a.validation_tire_temp))
    if validation_aids:
        aid_settings = ','.join(f'{key}={value}' for key, value in validation_aids.items())
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local launch=s.startRaceLaunch
        s.startRaceLaunch=function(self,transition)
          local live=self.raceActive
          launch(self,transition)
          if not live and self.raceActive and not self.launchError then
            local car=assert(be:getObjectByID(%d))
            car:queueLuaCommand([[
              local aids=controller.getControllerSafe('gt3DriverAids')
              assert(aids and aids.updateGFX,'GT3 driver aids are unavailable')
              local requested={%s}
              aids.updateGFX(0)
              local function adjust(target,current,up,down)
                if target==nil then return end
                local delta=target-assert(current,'Missing driver-aid value')
                local step=delta>0 and up or down
                for _=1,math.abs(delta) do step() end
              end
              if requested.engineMap and electrics.values.gt3EngineMap~=requested.engineMap then aids.nextEngineMap() end
              adjust(requested.abs,electrics.values.gt3ABSLevel,aids.absUp,aids.absDown)
              adjust(requested.tractionControl,electrics.values.gt3TCLevel,aids.tcUp,aids.tcDown)
            ]])
          end
        end
        return true''' % (ids[0],aid_settings))
    grid_pace_caps = None
    if a.grid_cars or control_fixture:
        if a.grid_cars and (a.grid_engine_maps or a.grid_tire_temps or a.grid_no_pace_cap):
            # The engine maps are the handicap, so no pace cap is written and
            # the battle model sees each car's real pace.
            pace_caps = ''
        elif a.grid_cars and not (a.grid_full_race or a.grid_unrestricted_pace):
            grid_pace_caps = [20, 20, 34, 36] if a.grid_contested_pass else list(range(42, 42 + a.grid_cars))
            pace_caps = ','.join(map(str, grid_pace_caps))
        elif a.grid_cars:
            pace_caps = ''
        else:
            pace_caps = (','.join(f'{pace:.3f}' for pace in a.switchback_paces) if a.battle_fixture=='switchback'
                         else '32,47' if a.battle_fixture=='defense-narrow' else '24,34')
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local launch=s.startRaceLaunch
        local caps={%s}
        local maps={%s}
        local temps={%s}
        local forecastOn=%s
        local contest=%s
        local initialOffsets={0,3.65,-1.70,1}
        local update=s.onUpdate
        local contestReleased=false
        s.startRaceLaunch=function(self,transition)
          launch(self,transition)
          for index,id in ipairs(self.aiVehIds) do
            local car=assert(be:getObjectByID(id))
            if contest then
              car:queueLuaCommand(string.format('ai.setParameters({gt3ValidationLeadSpeedMps=%%g,gt3ValidationLeadOffsetM=%%g})',
                caps[index],initialOffsets[index]))
            end
            if caps[index] then
              car:queueLuaCommand(string.format('ai.setParameters({gt3ValidationPaceLimitMps=%%g})',caps[index]))
            end
            car:queueLuaCommand(string.format('ai.setParameters({gt3CornerPassForecastEnabled=%%s})',
              forecastOn and 'true' or 'false'))
            if temps[index] then
              car:queueLuaCommand(string.format([[
                local tire=assert(rawget(extensions,'luukstyrethermalsandwear'))
                assert(tire.preheatTyres)('soaked',%%g)
              ]],temps[index]))
            end
            if maps[index] then
              car:queueLuaCommand(string.format([[
                local target=%%d
                local aids=controller.getControllerSafe('gt3DriverAids')
                if aids then
                  local guard=0
                  while electrics.values.gt3EngineMap~=target and guard<4 do
                    aids.updateGFX(0);aids.nextEngineMap();guard=guard+1
                  end
                end]],maps[index]))
            end
          end
        end
        if contest then
          s.onUpdate=function(self,dtReal,dtSim,dtRaw)
            update(self,dtReal,dtSim,dtRaw)
            if not self.raceActive or contestReleased or (self.raceClock or 0)<3 then return end
            local one,two=be:getObjectByID(self.aiVehIds[3]),be:getObjectByID(self.aiVehIds[4])
            if one:getVelocity():length()<16 or two:getVelocity():length()<16 then return end
            for _,car in ipairs({one,two}) do
              car:queueLuaCommand('ai.setParameters({gt3ValidationLeadSpeedMps=false,gt3ValidationLeadOffsetM=false})')
            end
            contestReleased=true
          end
        end
        return true''' % (pace_caps, ','.join(str(m) for m in a.grid_engine_maps) if a.grid_engine_maps else '',
                          ','.join(str(t) for t in a.grid_tire_temps) if a.grid_tire_temps else '',
                          'true' if a.grid_corner_forecast=='on' else 'false',
                          'true' if a.grid_contested_pass else 'false'))
    if control_fixture or settled_fixture:
        approach_cap = (a.switchback_paces[1] if a.battle_fixture=='switchback' else
                        {'defense': 34, 'defense-narrow': 47}.get(a.battle_fixture, 0))
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local launch,update=s.startRaceLaunch,s.onUpdate
        local pursuer,leader=%d,%d
        local settled=%s
        local holdGear=%s
        local passOnApproach=%s
        local switchback=%s
        local approachCap=%.6g
        local released,gearCommanded
        s.startRaceLaunch=function(self,transition)
          local live=self.raceActive
          launch(self,transition)
          if not live and self.raceActive and not self.launchError then
            local follower=assert(be:getObjectByID(pursuer))
            if approachCap>0 then
              follower:queueLuaCommand('ai.setParameters({gt3ValidationLeadSpeedMps='..approachCap..'})')
            elseif not passOnApproach then
              follower:queueLuaCommand('ai.setParameters({gt3SoloBattleFollowOnly=true})')
            end
          end
        end
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if not self.raceActive or released then return end
          local follower=assert(be:getObjectByID(pursuer))
          if holdGear and not gearCommanded and self.raceClock>=1 then
            -- Apply after launch switches the AI gearbox to arcade mode.
            assert(be:getObjectByID(leader)):queueLuaCommand([[
              local main=assert(controller.mainController)
              ai.setParameters({gt3ValidationHoldLeadGear=true})
              main.setGearboxMode('realistic')
              main.shiftToGearIndex(1)
            ]])
            gearCommanded=true
            if passOnApproach then released=true;return end
          end
          if approachCap>0 then
            local front=assert(be:getObjectByID(leader))
            local gap=front:getDirectionVector():dot(front:getPosition()-follower:getPosition())
            local closing=follower:getVelocity():length()-front:getVelocity():length()
            if gap>18 and self.raceClock<7 and (switchback or gap>30 or closing<1.5) then return end
            follower:queueLuaCommand('ai.setParameters({gt3ValidationLeadSpeedMps=false})')
          elseif self.raceClock<(settled and 10 or 6) then
            return
          elseif settled then
            local leadSpeed=assert(be:getObjectByID(leader)):getVelocity():length()
            if leadSpeed<27 or math.abs(leadSpeed-follower:getVelocity():length())>.55 then return end
          end
          follower:queueLuaCommand('ai.setParameters({gt3SoloBattleFollowOnly=false})')
          released=true
        end
        return true''' % (ids[0] if settled_fixture else ids[1], ids[0] if approach_cap else ids[1],
                          'true' if settled_fixture else 'false',
                          'true' if a.held_lead_gear else 'false',
                          'true' if a.pass_on_approach else 'false',
                          'true' if a.battle_fixture == 'switchback' else 'false', approach_cap))
    if a.battle_fixture == 'switchback':
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local update=s.onUpdate
        local swapped=false
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if swapped or not self.raceActive or self.raceClock<6 then return end
          local defender=assert(be:getObjectByID(self.aiVehIds[1]))
          local attacker=assert(be:getObjectByID(self.aiVehIds[2]))
          local direction=defender:getDirectionVector()
          local displacement=attacker:getPosition()-defender:getPosition()
          local lead=direction:dot(displacement)
          if lead<12 or lead>30 or displacement:length()>32 or direction:dot(attacker:getDirectionVector())<.75 then return end
          attacker:queueLuaCommand('ai.setParameters({gt3ValidationPaceLimitMps=21})')
          defender:queueLuaCommand('ai.setParameters({gt3ValidationPaceLimitMps=38})')
          self.gt3ValidationSwitchbackSwapAt=self.raceClock
          swapped=true
        end
        return true''')
    if a.battle_fixture == 'blue-yield':
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local updateRacecraft=s.updateRacecraft
        local lappingCar=%d
        s.updateRacecraft=function(self)
          local tracker=self.progressTracker
          if not tracker or not self.raceActive then return updateRacecraft(self) end
          local observe,timing,clock=tracker.update,self.recordTiming,self.raceClock
          tracker.update=function(track,id,pos)
            local distance=observe(track,id,pos)
            local lap=id==lappingCar and 3 or 2
            return distance+(lap-1)*track.length,lap
          end
          self.recordTiming=function() end
          self.raceClock=(clock or 0)+121
          local ok,failure=pcall(updateRacecraft,self)
          tracker.update,self.recordTiming,self.raceClock=observe,timing,clock
          if not ok then error(failure) end
        end
        return true''' % ids[1])
    if a.galgenkopf_exit and a.galgenkopf_exit != 'unrestricted':
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local launch,update=s.startRaceLaunch,s.onUpdate
        local chaser,leader=%d,%d
        local scenario=%s
        local chaserReleased,leaderReleased
        local function pace(id,speed,offset)
          assert(be:getObjectByID(id)):queueLuaCommand(string.format(
            'ai.setParameters({gt3ValidationLeadSpeedMps=%%s,gt3ValidationLeadOffsetM=%%s})',tostring(speed),tostring(offset)))
        end
        s.startRaceLaunch=function(self,transition)
          local live=self.raceActive
          launch(self,transition)
          if not live and self.raceActive and not self.launchError then
            pace(chaser,33,0)
            pace(leader,33,0)
          end
        end
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if not self.raceActive then return end
          local clock=self.raceClock
          if not leaderReleased and clock>=(scenario=='better-chaser' and 13.5 or 11.5) then
            if scenario=='off-line' then pace(leader,80,1.20) else pace(leader,false,false) end
            leaderReleased=true
          end
          if not chaserReleased and clock>=(scenario=='better-chaser' and 7.5 or 11.5) then
            pace(chaser,false,false)
            chaserReleased=true
          end
        end
        return true''' % (ids[0],ids[1],json.dumps(a.galgenkopf_exit)))
    if a.tiergarten_overlap:
        lua("""local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local update=s.onUpdate
        local model=assert(jsonReadFile(m.missionFolder..'/surface_model.json'))
        local frame
        for _,row in ipairs(model.stations) do
          if not frame or math.abs(row.s-19790)<math.abs(frame.s-19790) then frame=row end
        end
        assert(frame and not frame.junction)
        local offsets={-2.43,1.66}
        local settledAt
        local armed
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if not self.raceActive then return end
          if not settledAt and self.raceClock>=24 then
            local direction=vec3(frame.preferredTangent)
            local rotation=quatFromDir(direction,vec3(frame.up))
            local speeds={}
            for index,id in ipairs(self.aiVehIds) do
              speeds[index]=assert(be:getObjectByID(id)):getVelocity():length()
            end
            if #speeds~=2 or math.min(speeds[1],speeds[2])<68 or math.abs(speeds[1]-speeds[2])>3 then return end
            for index,id in ipairs(self.aiVehIds) do
              local car=assert(be:getObjectByID(id))
              local p=vec3(frame.preferred)+vec3(frame.left)*offsets[index]
              map.safeTeleport(id,p.x,p.y,p.z+.08,rotation.x,rotation.y,rotation.z,rotation.w,true,nil,false,true,false)
              local velocity=direction*speeds[index]
              car:applyClusterVelocityScaleAdd(car:getRefNodeId(),0,velocity.x,velocity.y,velocity.z)
              car:queueLuaCommand("require('gt3/raceSoloBattle').reset(); ai.setParameters({gt3SoloBattleFollowOnly=false})")
            end
            settledAt=self.raceClock+.16
          end
          if armed or not settledAt or self.raceClock<settledAt then return end
          local chaser,leader=self.aiVehIds[1],self.aiVehIds[2]
          assert(be:getObjectByID(chaser)):queueLuaCommand(string.format([[
            local battle=require('gt3/raceSoloBattle')
            local surface=require('gt3/nativeSurface650')
            local reference=assert(surface.projectPreferred(obj:getFrontPosition()))
            local lane={station=reference.s-120,trackLength=surface.profile.lengthM,initial=-2.43,
              target=-2.43,slope=0,transition=90,commitment=%d,joint=true,gripLimited=true}
            battle.pass={id=%d,path=lane,phase='pass'}
            battle.pathCheckIn=0
          ]],leader,leader))
          armed=true
        end
        return true""")
    if a.battle_fixture and not control_fixture and not a.galgenkopf_exit and not a.tiergarten_overlap:
        if a.battle_fixture == 'pass-corner':
            start_speed = a.corner_lead_speed
        elif a.battle_fixture in ('pass-pace', 'pass-handoff'):
            start_speed = 55
        elif settled_fixture:
            start_speed = 80 if a.held_lead_gear else 28
        elif wake_fixture:
            start_speed = a.wake_lead_pace or 80
        else:
            start_speed = 18 if pass_fixture else (0 if a.battle_fixture in ('stopped', 'spin-recovery', 'retired-leader') else 12)
        lead_offset = a.corner_lead_offset if a.battle_fixture == 'pass-corner' else a.wake_lead_offset or 0
        if a.same_side_replan:
            lead_offset = -.85
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local update=s.onUpdate
        local launch=s.startRaceLaunch
        local spinRecovery=%s
        local spinCar=%d
        local originalForward,originalUp,spinRestored
        local lastSpeed
        local function turnStoppedCar(car,forward,up)
          local p=car:getPosition()
          local q=quatFromDir(forward,up)
          map.safeTeleport(spinCar,p.x,p.y,p.z+.08,q.x,q.y,q.z,q.w,true,nil,false,true,false)
        end
        local function setLeadSpeed(speed)
          for index,id in ipairs({%s}) do
            local lead=assert(be:getObjectByID(id))
            local offset=index==2 and 2.95 or %.6g
            lead:queueLuaCommand(string.format('ai.setParameters({gt3StandaloneSoloEnabled=true,gt3ValidationLeadSpeedMps=%%g,gt3ValidationLeadOffsetM=%%g})',speed,offset))
          end
          lastSpeed=speed
        end
        s.startRaceLaunch=function(self,transition)
          local live=self.raceActive
          launch(self,transition)
          if not live and self.raceActive and not self.launchError then
            setLeadSpeed(%.6g)
            if %s then
              assert(be:getObjectByID(spinCar)):queueLuaCommand([[
                local engines=powertrain.getDevicesByCategory('engine')
                assert(next(engines),'No engine for retirement fixture')
                for _,engine in pairs(engines) do engine.isBroken=true end
              ]])
            end
          end
        end
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if not self.raceActive or %s then return end
          local t=self.raceClock or 0
          if spinRecovery and t>=24 and not spinRestored then
            local car=assert(be:getObjectByID(spinCar))
            if not originalForward and t<26 and car:getVelocity():length()<.35 then
              originalForward,originalUp=car:getDirectionVector(),car:getDirectionVectorUp()
              turnStoppedCar(car,originalUp:cross(originalForward),originalUp)
            elseif originalForward and t>=27 then
              turnStoppedCar(car,originalForward,originalUp)
              spinRestored=true
            end
          end
          local speed=%.6g
          if t>=28 then speed=12
          elseif t>=22 then speed=0
          elseif t>=17 then speed=12
          elseif t>=11 then speed=0
          elseif t>=5 then speed=12 end
          if speed~=lastSpeed then setLeadSpeed(speed) end
        end
        return true''' % ('true' if a.battle_fixture == 'spin-recovery' else 'false', ids[1],
                          ','.join(map(str, ids[1:])), lead_offset, start_speed,
                          'true' if retired_fixture else 'false',
                          'true' if pass_fixture or wake_fixture or retired_fixture else 'false', start_speed))
    if a.same_side_replan:
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local update=s.onUpdate
        local shifted
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if self.raceActive and not shifted and self.raceClock>=10.8 then
            assert(be:getObjectByID(%d)):queueLuaCommand('ai.setParameters({gt3ValidationLeadOffsetM=-.18})')
            shifted=true
          end
        end
        return true''' % ids[1])
    if a.battle_fixture == 'pass-handoff':
        lua('''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
        local s=assert(m.script)
        local update=s.onUpdate
        local disabledAt,released
        s.onUpdate=function(self,dtReal,dtSim,dtRaw)
          update(self,dtReal,dtSim,dtRaw)
          if not self.raceActive or released then return end
          local follower=assert(be:getObjectByID(self.aiVehIds[1]))
          if disabledAt then
            if self.raceClock-disabledAt>=.36 then
              follower:queueLuaCommand('ai.setParameters({gt3StandaloneSoloEnabled=true})')
              released=true
            end
            return
          end
          local leader=assert(be:getObjectByID(self.aiVehIds[2]))
          local delta=leader:getPosition()-follower:getPosition()
          local front=follower:getDirectionVector()
          local forward=front:dot(delta)
          local sideways=front:cross(follower:getDirectionVectorUp()):dot(delta)
          if self.raceClock>=4 and math.abs(forward)<2.5 and math.abs(sideways)>2.65 and delta:length()<5
            and front:dot(leader:getDirectionVector())>.96 then
            follower:queueLuaCommand('ai.setParameters({gt3StandaloneSoloEnabled=false})')
            disabledAt=self.raceClock
          end
        end
        return true''')
    baseline = {i: None for i in ids}  # Same telemetry channel at baseline and observation.
    if not a.continue_run:
        start_grid = (ROOT / 'tools/start_observed_gt3_grid.lua').read_text()
        if a.flatout_aggression:
            start_grid = '''local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
local s=assert(m.script)
s.gt3FlatOutAggressionTrial=true
''' + start_grid
        lua(start_grid)
    result = {'ids': ids, 'excludedIds': excluded, 'lineOnly': a.line_only, 'sourceHashes': source_hashes, 'outcome': 'timeout', 'samples': {}}
    result['baselineEngineDamage']=baseline
    result['baselineCoast']=a.baseline_coast
    result['powerPace']=a.power_pace
    result['lateApproach']=a.late_approach
    result['brakeResponse']=a.brake_response
    result['brakeTorque']=a.brake_torque
    result['physicalApproach']=a.physical_approach
    result['forceReserve']=a.force_reserve
    result['surfaceCorners']=a.surface_corners
    result['frontVelocityConnection']=a.front_velocity_connection
    result['egoAnchoredConnection']=a.ego_anchored_connection
    result['lineTracking']=a.line_tracking
    result['headingTransport']=a.heading_transport
    result['sectionStart']=section_start
    result['validationEngineMap']=a.validation_engine_map
    if validation_aids:
        result['validationDriverAids']=validation_aids
    if a.validation_tire_temp is not None:
        result['validationTireTempC']=a.validation_tire_temp
    result['battleFixture']=a.battle_fixture
    if a.tiergarten_overlap:
        result['tiergartenOverlapReplay']=True
    if a.galgenkopf_exit:
        result['galgenkopfExit']=a.galgenkopf_exit
    if a.expect_late_dive_rejection:
        result['expectLateDiveRejection']=True
    if a.held_lead_gear:
        result['heldLeadGear']=1
        result['passOnApproach']=a.pass_on_approach
        result['releaseLeadGearOnCommit']=a.release_lead_gear_on_commit
    if mounted_race:
        result['mountedRaceFile'] = mounted_race
    result['pairedRace']=a.paired_race
    result['gridCars']=a.grid_cars
    if a.grid_cars:
        result['gridUnrestrictedPace']=grid_pace_caps is None
        result['gridValidationPaceCapsMps']=grid_pace_caps
    if a.grid_full_race:
        result['gridFullRace']=True
    if a.measured_aero_preview:
        result['measuredAeroPreview']=True
    result['gridThreeWide']=a.grid_three_wide
    result['gridThreeWideCorner']=a.grid_three_wide_corner
    result['gridContestedPass']=a.grid_contested_pass
    if driver_profiles:
        result['validationDriverProfiles']=driver_profiles
        result['driverProfileSource']='mission_roster' if a.roster_driver_profiles else 'explicit_validation'
    if a.battle_fixture or a.grid_cars or a.paired_race or validation_aids or a.validation_tire_temp is not None or driver_profiles:
        result['command'] = [sys.executable, *sys.argv]
        source_hashes['tools/run_gt3_recovery_check.py'] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    result['soloForcePlan']=a.solo_force_plan
    result['progressiveBrakePreview']=a.progressive_brake_preview
    result['settledExitPower']=a.settled_exit_power
    result['standaloneSolo']=a.standalone_solo
    result['standaloneAi']=a.standalone_ai
    result['standaloneBattle']=a.standalone_ai and not a.no_battle
    result['standaloneBattlePath']=a.battle_path
    result['standaloneBattleJoint']=a.battle_joint
    result['blockedJointPullOut']=a.block_joint_pull_out
    result['standaloneBattleGripPaths']=a.battle_grip_paths
    result['standaloneBattleCorner']=a.battle_corner
    result['soloPaceCalibration']=a.solo_pace_calibration
    result['soloGripReserve']=a.solo_grip_reserve
    result['soloRiskWindows']=risk_windows
    result['soloBrakeLeadWindows']=brake_lead_windows
    result['soloBrakeLeadMaxReductionSeconds']=[0.0 for _ in brake_lead_windows]
    result['soloLateralDampingWindows']=lateral_damping_windows
    result['soloYawDampingWindows']=yaw_damping_windows
    result['soloBrakeReserveWindows']=brake_reserve_windows
    result['soloBrakeReserveObservedMax']=[0.0 for _ in brake_reserve_windows]
    result['kallenhardExitLine']=a.kallenhard_exit_line
    result['eiskurveLine']=a.eiskurve_line
    result['eschbachLine']=a.eschbach_line
    result['hatzenbachLine']=a.hatzenbach_line
    result['mutkurveExitLine']=a.mutkurve_exit_line
    result['soloRiskObservedMaxDelta']=[0.0 for _ in risk_windows]
    result['soloRiskObservedMaxRequest']=[0.0 for _ in risk_windows]
    result['flatOutAggressionTrial']=a.flatout_aggression
    result['flatOutAggressionObserved']=False
    result['tirePeakBudget']=a.tire_peak_budget
    result['matchedCoast']=a.matched_coast
    result['corridor']=a.corridor
    result['openingRepair']=a.opening_repair
    result['brakeSlew']=a.brake_slew
    result['brakeTorqueScaling']=a.brake_torque_scaling
    result['brakeTrailFade']=a.brake_trail_fade
    result['damageLimit']=a.damage_limit
    started = last_print = time.monotonic()
    last_progress = {i: started for i in ids}
    old_time = {i: None for i in ids}
    run = None
    wraps = {i: [] for i in ids}
    result['officialLaps'] = {i: {} for i in ids}
    last_node = {i: None for i in ids}
    try:
        call('resume_physics')
        wall_budget_ratio = 1.55 * a.grid_cars / 2 if a.grid_cars else None
        observation_limit = max(90, a.seconds * max(4, (wall_budget_ratio or 0) * 1.5))
        while time.monotonic() - started < observation_limit:
            if shutil.disk_usage(USER).free < 2*1024**3:
                result['outcome']='disk_space_stop';break
            if not run:
                try:
                    active = lua("""
                        if simTimeAuthority and simTimeAuthority.getPause() then
                          simTimeAuthority.pause(false);simTimeAuthority.set(1)
                        end
                        local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script
                        return jsonEncode({run=s.fullTelemetryRunId,error=s.launchError,captured=s.fullTelemetryIds,excluded=s.gt3ValidationExcluded})
                        """)
                except TimeoutError:
                    result['launchReadTimeouts'] = result.get('launchReadTimeouts', 0) + 1
                    time.sleep(.5)
                    continue
                if active.get('error'):
                    result['outcome'] = 'launch_error';result['error'] = active['error'];break
                run = active.get('run')
                if not run:
                    time.sleep(.5);continue
                # Preserve the full observation budget after the mission starts.
                started = last_print = time.monotonic()
                result['run'] = run
                if a.single:
                    result['excludedIds'] = sorted(set(excluded) | {int(v) for v in (active.get('excluded') or {})})
                if a.single and not a.continue_run and active.get('captured') != ids:
                    result['outcome'] = 'solo_roster_mismatch'
                    result['capturedIds'] = active.get('captured')
                    break
                if a.battle_fixture and active.get('captured') != ids:
                    result['outcome'] = 'battle_fixture_roster_mismatch'
                    result['capturedIds'] = active.get('captured')
                    break
                if a.grid_cars and set(active.get('captured') or []) != set(ids):
                    result['outcome'] = 'grid_roster_mismatch'
                    result['capturedIds'] = active.get('captured')
                    break
                last_progress = {i: time.monotonic() for i in ids}
            failure = None
            for i in ids:
                row = tail_sample(USER / f'gt3_fulltelemetry_{run}_veh_{i}.jsonl')
                if row:
                    result['samples'][i] = row
                    if (a.release_lead_gear_on_commit and i == ids[0]
                            and not result.get('leadGearReleased')):
                        battle = (row.get('standaloneSoloPlanner') or {}).get('battle') or {}
                        if battle.get('passPhase') == 'pass':
                            # The chaser has committed. Drop the scripted gear
                            # hold so the leader resumes normal driving mid-pass.
                            try:
                                lua("""local car=be:getObjectByID(%d)
                                    if car then car:queueLuaCommand('ai.setParameters({gt3ValidationHoldLeadGear=false})') end
                                    return true""" % ids[1])
                            except Exception as error:
                                result['leadGearReleaseError'] = str(error)
                            else:
                                result['leadGearReleased'] = True
                                result['leadGearReleasedAtSim'] = row['simTime']
                    if a.flatout_aggression and row.get('govAgg') == 2 and row.get('aggression') == 2:
                        result['flatOutAggressionObserved'] = True
                    if row['simTime'] != old_time[i]:
                        old_time[i] = row['simTime'];last_progress[i] = time.monotonic()
                        node = row.get('nearestNodeId')
                        if node is not None and last_node[i] is not None and last_node[i] > 1000 and node < 15 and row['simTime'] > 200:
                            wraps[i].append(row['simTime'])
                        last_node[i] = node
                    if row['simTime'] > 1 and not (row.get('surfaceLineEnabled') and row.get('surfaceForceEnabled')== (not a.line_only)):
                        failure = 'surface_not_active'
                    if a.standalone_solo and row['simTime']>3:
                        planner=row.get('standaloneSoloPlanner') or {}
                        if not planner.get('active'):
                            failure='standalone_solo_unavailable'
                        elif planner.get('reason')=='outside_tracking_envelope':
                            failure='standalone_solo_left_tracking_envelope'
                        elif a.kallenhard_exit_line and not row.get('kallenhardExitLineActive'):
                            failure='kallenhard_exit_line_not_active'
                        elif a.eiskurve_line and not row.get('eiskurveLineActive'):
                            failure='eiskurve_line_not_active'
                        elif a.eschbach_line and not row.get('eschbachLineActive'):
                            failure='eschbach_line_not_active'
                        elif a.hatzenbach_line and not row.get('hatzenbachLineActive'):
                            failure='hatzenbach_line_not_active'
                        elif a.mutkurve_exit_line and not row.get('mutkurveExitLineActive'):
                            failure='mutkurve_exit_line_not_active'
                        if risk_windows and planner.get('soloRisk') is not None:
                            for index, (start, end, _) in enumerate(risk_windows):
                                if start < planner['station'] < end:
                                    delta = planner['soloRisk'] - planner['soloRiskBase']
                                    observed = result['soloRiskObservedMaxDelta']
                                    observed[index] = max(observed[index], delta)
                                    requested = result['soloRiskObservedMaxRequest']
                                    requested[index] = max(requested[index], planner['soloRiskRequested'])
                        reduction = planner.get('brakeLeadReductionSeconds') or 0
                        if reduction > 0:
                            for index, (start, end, _) in enumerate(brake_lead_windows):
                                if start < planner['station'] < end:
                                    observed = result['soloBrakeLeadMaxReductionSeconds']
                                    observed[index] = max(observed[index], reduction)
                        reserve_reduction = planner.get('plannedBrakeReserveReduction') or 0
                        if reserve_reduction > 0:
                            observed = result['soloBrakeReserveObservedMax']
                            for index, (start, end, _) in enumerate(brake_reserve_windows):
                                if start < planner['station'] < end:
                                    observed[index] = max(observed[index], reserve_reduction)
                    if a.settled_exit_power and row['simTime']>3 and not row.get('settledExitPowerEnabled'):
                        failure='settled_exit_power_not_active'
                    if a.progressive_brake_preview and row['simTime']>3 and not row.get('progressiveBrakePreviewEnabled'):
                        failure='progressive_brake_preview_not_active'
                    if a.solo_force_plan and row['simTime']>3 and not row.get('soloForcePlanEnabled'):
                        failure='solo_force_plan_not_active'
                    if a.matched_coast and row['simTime']>3 and row.get('coastCalibrationKind')!='gfx_kts_repeated_coast':
                        failure='matched_coast_not_active'
                    if a.tire_peak_budget and row['simTime']>3 and not (row.get('tirePeakBudgetEnabled') and (row.get('tirePeakBudget') or {}).get('available')):
                        failure='tire_peak_budget_unavailable'
                    if row['speedMps'] > 10 and abs(row.get('bodySlipAngleDeg') or 0) > 30:
                        failure = 'large_slip'
                    damage=row.get('engineDamageSum')
                    if isinstance(damage,(int,float)) and baseline[i] is None:baseline[i]=damage
                    if isinstance(damage,(int,float)) and baseline[i] is not None and damage > baseline[i] + a.damage_limit:
                        failure = 'damage_increase'
                # The recorder flushes in batches, which can take much
                # longer in wall time while a six-car grid runs slowly.
                if time.monotonic() - last_progress[i] > (90 if a.grid_cars else 25):
                    failure = 'stale_telemetry'
            if failure:
                result['outcome'] = failure;break
            if a.laps > 1 and any(len(wraps[i]) > len(result['officialLaps'][i]) for i in ids):
                try:
                    record_official_laps(result, read_race_timing(ids), run)
                except Exception as error:
                    result['raceTimingError'] = str(error)
            if a.laps and all(len(v) >= a.laps for v in wraps.values()):
                result['outcome'] = 'laps_complete';break
            if len(result['samples']) == len(ids) and all(r['simTime'] >= a.seconds for r in result['samples'].values()):
                result['outcome'] = 'bounded_check_complete';break
            if time.monotonic() - last_print >= 10:
                print(json.dumps({'run': run, 'vehicles': [{k: r.get(k) for k in ('vehicleId','simTime','nearestNodeId','speedKph','bodySlipAngleDeg','aggression','govAgg','turnForceCoef','govTf')} for r in result['samples'].values()]}), flush=True)
                last_print = time.monotonic()
            time.sleep(1)
    except Exception as error:
        result['outcome']='observation_error'
        result['error']=str(error)
        result['traceback']=traceback.format_exc()
    finally:
        if a.battle_fixture or a.grid_cars:
            result['observationWallSeconds'] = time.monotonic() - started
        try:
            call('pause_physics')
            result['pauseConfirmed']=True
        except Exception as error:
            result['pauseConfirmed']=False
            result['pauseError']=str(error)
        if run:
            try:
                timing = read_race_timing(ids)
                if timing.get('run') == run:
                    result['raceTiming'] = timing
                    record_official_laps(result, timing, run)
            except Exception as error:
                result['raceTimingError'] = str(error)
            rolling_speed = (section_start or {}).get('rollingSpeedMps')
            if rolling_speed is not None:
                chaser_speed = rolling_speed+(section_start.get('chaserClosingSpeedMps') or 0)
                initial_speeds = {
                    vehicle: next((row['speedMps'] for row in telemetry_samples(run, vehicle)
                                   if 0 < row['simTime'] <= .20), None)
                    for vehicle in ids
                }
                result['rollingStartSpeedMps'] = initial_speeds
                if result['outcome'] == 'bounded_check_complete' and any(
                    speed is None or abs(speed-(chaser_speed if vehicle==ids[0] else rolling_speed))>2
                    for vehicle, speed in initial_speeds.items()
                ):
                    result['outcome'] = 'rolling_start_readback_failed'
            if a.grid_cars:
                geometry = defaultdict(list) if a.grid_three_wide or a.grid_contested_pass else None
                race_samples = defaultdict(dict) if a.grid_full_race else None
                grid=summarize_grid(run,ids,geometry,race_samples)
                result['gridSummary']=grid
                if a.grid_full_race:
                    model = json.loads(SURFACE.read_bytes())
                    result.update(summarize_grid_racing(race_samples, model['lengthM'], grid, model['vehicle']['lengthM']))
                    if result['outcome'] in ('bounded_check_complete','laps_complete') and any(
                        len(result['officialLaps'][vehicle])<a.laps for vehicle in ids
                    ):
                        result['outcome']='grid_timing_gate_failed'
                if a.grid_three_wide:
                    double_overlap = 0
                    corner_overlap = 0
                    min_offset = 2.532 if a.grid_three_wide_corner else 2.24
                    for cars in geometry.values():
                        for _, state in cars:
                            neighbors = [other['offset'] - state['offset'] for _, other in cars
                                         if abs(other['station'] - state['station']) < 4.71]
                            if any(-5 < delta < -min_offset for delta in neighbors) and any(min_offset < delta < 5 for delta in neighbors):
                                double_overlap += 1
                                if 17264 <= state['station'] <= 17296 and abs(state.get('lateralCurvature') or 0) >= .0028:
                                    corner_overlap += 1
                                break
                    result['doubleOverlapSamples']=double_overlap
                    if a.grid_three_wide_corner:
                        result['cornerDoubleOverlapSamples']=corner_overlap
                    if result['outcome']=='bounded_check_complete' and (
                        double_overlap<5 or a.grid_three_wide_corner and corner_overlap<5
                    ):
                        result['outcome']='grid_overlap_gate_failed'
                if a.grid_contested_pass:
                    contest_samples = 0
                    for cars in geometry.values():
                        attackers = [(vehicle, state) for vehicle, state in cars if vehicle in ids[2:]]
                        if len(attackers) != 2 or abs(attackers[0][1]['station'] - attackers[1][1]['station']) > 28:
                            continue
                        for (vehicle, active), (_, candidate) in (attackers, reversed(attackers)):
                            committed = active.get('battle') or {}
                            considering = candidate.get('battle') or {}
                            target = (committed.get('path') or {}).get('target')
                            if (committed.get('passPhase') == 'pass' and target is not None
                                and abs(considering.get('pathCandidateStation', -100) - candidate['station']) < 12
                                and any(row.get('blockingVehicleId') == vehicle
                                        and abs(row['targetM'] - target) < 2.24
                                        for row in considering.get('pathCandidates', [])
                                        if row.get('targetM') is not None)):
                                contest_samples += 1
                                break
                    result['contestedOpeningSamples']=contest_samples
                    if result['outcome']=='bounded_check_complete' and contest_samples<1:
                        result['outcome']='grid_contest_gate_failed'
                elapsed=min(row['elapsedSimSeconds'] for row in grid.values())
                if elapsed>0:
                    result['gridWallSecondsPerSimSecond']=result['observationWallSeconds']/elapsed
                result['gridWallBudgetPerSimSecond']=wall_budget_ratio
                if result['outcome'] in ('bounded_check_complete', 'laps_complete') and any(
                    set(row['ownerSamples'])!={'standalone'} or row['minimumRoadBodyMarginM'] is None
                    or row['minimumRoadBodyMarginM']<0 or row['contactSamples'] or row['damageIncrease']!=0
                    or row['otherFollowingCapViolations']
                    or row['controllerP95Ms'] is None for row in grid.values()
                ):
                    result['outcome']='grid_gate_failed'
                if result['outcome'] in ('bounded_check_complete', 'laps_complete') and result['gridWallSecondsPerSimSecond']>result['gridWallBudgetPerSimSecond']:
                    result['outcome']='grid_performance_gate_failed'
                if result['gridUnrestrictedPace'] and any(row['validationPaceLimitsMps'] for row in grid.values()):
                    result['outcome']='grid_unrestricted_pace_readback_failed'
            if validation_aids:
                aid, expected_level = next(iter(validation_aids.items()))
                levels = Counter((row.get('driverAids') or {}).get(aid, 'missing')
                                 for row in telemetry_samples(run, ids[0]) if row['simTime'] >= .5)
                result['validationDriverAidSamples'] = {aid: dict(levels)}
                if aid == 'engineMap':
                    result['validationEngineMapSamples'] = dict(levels)
                if result['outcome'] == 'bounded_check_complete' and set(levels) != {expected_level}:
                    result['outcome'] = 'driver_aid_readback_failed'
            if driver_profiles:
                readback = {}
                for vehicle, expected in driver_profiles.items():
                    states = [(row.get('standaloneSoloPlanner') or {}) for row in telemetry_samples(run, vehicle)
                              if row['simTime'] >= .5]
                    observed = Counter(state.get('driverProfile','missing') for state in states)
                    readback[vehicle] = {'profileSamples': dict(observed),
                        'additionalBrakePreviewSamples':sum((state.get('driverBrakePreviewExtraSeconds') or 0)>0 for state in states),
                        'exitThrottleCapSamples':sum(state.get('driverExitThrottleCap') is not None for state in states),
                        'fastCornerReserveSamples':sum(state.get('driverFastCornerGrip') is not None for state in states)}
                    if result['outcome'] in ('bounded_check_complete','laps_complete') and set(observed)!={expected}:
                        result['outcome']='driver_profile_readback_failed'
                result['driverProfileReadback']=readback
            if a.validation_tire_temp is not None:
                tire_rows = [wheel for row in telemetry_samples(run, ids[0]) if 1 <= row['simTime'] < 2
                             for wheel in row.get('wheels', []) if wheel.get('tyreThermalLayersC')]
                temps = [wheel['tyreThermalLayersC'][-1] for wheel in tire_rows]
                grips = [wheel['appliedGripMultiplier'] for wheel in tire_rows
                         if wheel.get('appliedGripMultiplier') is not None]
                profiles = Counter(wheel.get('name') or str(wheel.get('wheelId')) for wheel in tire_rows)
                result['validationTireReadback'] = {'samplesByWheel': dict(profiles),
                    'medianInnerLayerC': median(temps) if temps else None,
                    'medianAppliedGrip': median(grips) if grips else None}
                if result['outcome'] == 'bounded_check_complete' and (len(profiles)!=4 or not grips
                    or abs(median(temps)-a.validation_tire_temp)>3):
                    result['outcome'] = 'tire_temperature_readback_failed'
            if a.paired_race:
                pair = summarize_grid(run, ids)
                result['pairedRaceSummary'] = pair
                if result['outcome'] in ('laps_complete', 'bounded_check_complete'):
                    if a.laps and any(len(result['officialLaps'][vehicle]) < a.laps for vehicle in ids):
                        result['outcome'] = 'paired_race_timing_gate_failed'
                    elif not a.no_battle and any(
                        set(row['ownerSamples']) != {'standalone'} or row['contactSamples']
                        or row['damageIncrease'] != 0 or row['minimumRoadBodyMarginM'] is None
                        or row['negativeRoadBodyMarginSamples'] for row in pair.values()
                    ):
                        result['outcome'] = 'paired_race_safety_gate_failed'
            if a.battle_fixture:
                try:
                    summary = summarize_battle_fixture(run, ids, a.battle_fixture)
                    if a.tiergarten_overlap:
                        adjusted = None
                        braking = Counter()
                        for row in telemetry_samples(run, ids[0]):
                            state = row.get('standaloneSoloPlanner') or {}
                            path = (state.get('battle') or {}).get('path') or {}
                            station = state.get('station') or 0
                            if adjusted is None and path.get('passLaneAdjustment') == 'narrowing':
                                adjusted = {'stationM': station, 'speedKph': row['speedKph'],
                                            'offsetM': path['target']}
                            if 19795 <= station <= 20240 and (row.get('brake') or 0) > .05:
                                braking[state.get('trafficBrakeSource') or 'trajectory'] += row['dtSim']
                        summary['tiergartenFirstAdjustment'] = adjusted
                        summary['tiergartenApproachBrakeSeconds'] = dict(braking)
                    if a.galgenkopf_exit:
                        exit_rows = {}
                        exit_traces = {}
                        for vehicle in ids:
                            rows = [row for row in telemetry_samples(run, vehicle)
                                    if (row.get('standaloneSoloPlanner') or {}).get('station') is not None]
                            exit_traces[vehicle] = rows
                            if rows:
                                row = min(rows, key=lambda row: abs(row['standaloneSoloPlanner']['station']-18125))
                                planner = row['standaloneSoloPlanner']
                                if abs(planner['station']-18125)<=4:
                                    exit_rows[vehicle] = {'speedKph': row['speedKph'], 'simTime': row['simTime'],
                                                          'stationM': planner['station'], 'offsetM': planner.get('offset')}
                        summary['galgenkopfExitSamples'] = exit_rows
                        if a.galgenkopf_exit == 'unrestricted':
                            chaser, leader = ids
                            lead_rows = exit_traces[leader]
                            threatened = [row for row in lead_rows
                                          if (row['standaloneSoloPlanner'].get('battle') or {}).get('rearThreatDistanceM') is not None]
                            cover = [row for row in lead_rows
                                     if (row['standaloneSoloPlanner'].get('battle') or {}).get('coverPhase') == 'defend']
                            summary['leaderRearThreatSeconds'] = sum(row['dtSim'] for row in threatened)
                            summary['leaderCoverSeconds'] = sum(row['dtSim'] for row in cover)
                            summary['leaderMaximumCoverOffsetM'] = max(
                                (abs(row['standaloneSoloPlanner'].get('offset') or 0) for row in cover), default=0)
                            if chaser in exit_rows and lead_rows:
                                timestamp = exit_rows[chaser]['simTime']
                                lead = min(lead_rows, key=lambda row: abs(row['simTime']-timestamp))
                                if abs(lead['simTime']-timestamp)<=.07:
                                    summary['closingSpeedAtChaserExitMps'] = exit_rows[chaser]['speedKph']/3.6-lead['speedMps']
                        if a.galgenkopf_exit=='off-line':
                            offsets = [abs(state.get('offset') or 0) for row in telemetry_samples(run, ids[1])
                                       if (state := row.get('standaloneSoloPlanner'))
                                       and 18200 <= (state.get('station') or 0) < 18700]
                            summary['offLineLeaderSamples'] = sum(offset>=.75 for offset in offsets)
                    if a.held_lead_gear:
                        release_sim = result.get('leadGearReleasedAtSim') if a.release_lead_gear_on_commit else None
                        lead_rows = list(telemetry_samples(run, ids[1]))
                        if release_sim is not None:
                            lead_before = [row for row in lead_rows if row['simTime'] <= release_sim]
                            lead_after = [row for row in lead_rows if row['simTime'] > release_sim]
                        else:
                            lead_before, lead_after = lead_rows, []
                        lead_at_pace = [row for row in lead_before
                                        if row['speedMps'] >= 27 and row['simTime'] >= 2]
                        summary['leadGearsAtPace'] = dict(Counter(row.get('gear') for row in lead_at_pace))
                        summary['leadGearboxModesAtPace'] = dict(Counter(row.get('gearboxMode') for row in lead_at_pace))
                        summary['leadPeakRpm'] = max((row.get('rpm') or 0 for row in lead_at_pace), default=0)
                        summary['leadGearReleaseAtSim'] = release_sim
                        if release_sim is not None:
                            summary['leadGearsAfterRelease'] = dict(Counter(row.get('gear') for row in lead_after))
                            summary['leadGearboxModesAfterRelease'] = dict(Counter(row.get('gearboxMode') for row in lead_after))
                    result['battleFixtureSummary'] = summary
                    if a.standalone_ai and not a.no_battle and result['outcome'] == 'bounded_check_complete':
                        if control_fixture:
                            tested=summary.get('cars', {}).get(ids[0], {})
                            expected='blue_yield' if a.battle_fixture=='blue-yield' else 'defend'
                            maneuver_failed=tested.get('modeSamples', {}).get(expected, 0)<5
                            if a.battle_fixture=='defense-narrow':
                                maneuver_failed |= ((summary.get('minimumDefenseApproachSpeedMps') or 0)<15
                                                    or summary.get('minimumDefenseApproachSamples', 0)<10)
                            if a.battle_fixture=='switchback':
                                maneuver_failed |= (summary.get('switchbackMergeCompleteAt') is None
                                                    or (summary.get('defenderFinalLeadM') or 0)<7.7
                                                    or (summary.get('minimumSideGapM') or 0)<.3)
                            if a.battle_fixture=='blue-yield':
                                maneuver_failed |= (tested.get('flagSamples', {}).get('blue', 0)<5
                                                    or (summary.get('pursuerMaximumLeadM') or 0)<7.7)
                        elif retired_fixture:
                            maneuver_failed = ((summary.get('engineRetirementSeconds') or 0)<1
                                               or (summary.get('stationaryFollowerSeconds') or 0)<1
                                               or (summary.get('minimumBumperGapM') or 0)<=.5)
                        elif a.tiergarten_overlap:
                            adjustment=summary.get('tiergartenFirstAdjustment') or {}
                            maneuver_failed = (adjustment.get('speedKph', 0)<240
                                               or any(source != 'trajectory' for source in
                                                      summary.get('tiergartenApproachBrakeSeconds', {})))
                        elif a.block_joint_pull_out:
                            maneuver_failed = (any(row['phase'] for row in summary.get('passPhases', []))
                                               or (summary.get('minimumBumperGapM') or 0) < .5
                                               or not summary.get('jointTrafficBrakeSamples', {}).get('following_gap'))
                        elif a.battle_fixture == 'pass-narrow':
                            maneuver_failed = (any(row['phase'] for row in summary.get('passPhases', []))
                                               or summary.get('pathRejectionSamples', {}).get('road_clearance', 0) < 1
                                               or (summary.get('minimumBumperGapM') or 0) < .5)
                        elif a.battle_fixture == 'pass-handoff':
                            sequence = [(row['owner'],row['reason']) for row in summary.get('handoffOwnership', [])]
                            maneuver_failed = (sequence != [('standalone',None),('native','standalone_disabled'),
                                                            ('native','standalone_reacquiring'),('standalone',None)]
                                               or (summary.get('minimumSideGapM') or 0)<.30)
                        elif a.expect_late_dive_rejection:
                            maneuver_failed = (any(row['phase'] for row in summary.get('passPhases', []))
                                               or not summary.get('cornerCandidateRejections', {}).get('overlap_after_turn_in')
                                               or (summary.get('minimumBumperGapM') or 0)<.50)
                        elif a.galgenkopf_exit and a.galgenkopf_exit!='better-chaser':
                            phase_rows = [row['phase'] for row in summary.get('passPhases', [])]
                            overlap = summary.get('minimumSideGapM')
                            maneuver_failed = (len(summary['galgenkopfExitSamples'])!=2 or phase_rows[-1:] != [None]
                                               or overlap is not None and overlap<.30)
                            if a.galgenkopf_exit=='unrestricted':
                                maneuver_failed |= any('validation_lead' in car['modeSamples'] for car in summary['cars'].values())
                            if a.galgenkopf_exit=='off-line':
                                maneuver_failed |= summary.get('offLineLeaderSamples',0)<5
                        elif pass_fixture:
                            phase_rows = summary.get('passPhases', [])
                            pass_phases = [row['phase'] for row in phase_rows]
                            requested_side = 1 if a.battle_fixture == 'pass-left' else -1
                            wrong_side = (a.battle_fixture not in ('pass-corner', 'pass-pace', 'pass-settled', 'pass-handoff') and len(phase_rows) > 1
                                          and requested_side * (phase_rows[1]['targetOffsetM'] or 0) <= 0)
                            wrong_tactic = a.corner_choice and len(phase_rows) > 1 and phase_rows[1]['tactic'] != a.corner_choice
                            late_overlap = (a.corner_choice == 'inside_brake' and len(phase_rows) > 1
                                            and (summary.get('firstOverlapStation') or math.inf)
                                            >= (phase_rows[1]['entryStation'] or -math.inf))
                            maneuver_failed = (pass_phases != [None, 'pass', 'merge', None]
                                               or wrong_side or wrong_tactic or late_overlap
                                               or (summary.get('minimumSideGapM') or 0) < .3
                                               or (summary.get('finishedAheadByM') or 0) < 12)
                            if a.battle_joint and a.battle_fixture == 'pass-left':
                                maneuver_failed |= (summary.get('firstPulloutSeconds') is None
                                                    or bool(summary.get('pulloutTrafficBrakeSecondsBySource')))
                            if a.galgenkopf_exit:
                                exits = summary['galgenkopfExitSamples']
                                maneuver_failed |= (len(exits)!=2 or exits[ids[0]]['speedKph']<exits[ids[1]]['speedKph']+5
                                                    or not any(row['leaderId']==ids[0] for row in summary['establishedOrder']))
                            if settled_fixture:
                                delta = summary.get('firstCommitRelativeSpeedMps')
                                if a.pass_on_approach:
                                    maneuver_failed |= (delta is None or delta < 3
                                                        or summary.get('approachAndPassServiceBrakeSeconds') != 0)
                                else:
                                    maneuver_failed |= delta is None or not -.65 <= delta < 1
                                if a.held_lead_gear:
                                    maneuver_failed |= (set(summary['leadGearsAtPace']) != {1}
                                                        or set(summary['leadGearboxModesAtPace']) != {'realistic'}
                                                        or summary['leadPeakRpm'] < 8100)
                                    if a.release_lead_gear_on_commit:
                                        maneuver_failed |= (summary.get('leadGearReleaseAtSim') is None
                                                            or not any(gear != 1 for gear in summary.get('leadGearsAfterRelease', {}))
                                                            or 'arcade' not in summary.get('leadGearboxModesAfterRelease', {}))
                            if a.battle_fixture == 'pass-pace' and not a.galgenkopf_exit:
                                maneuver_failed |= ((summary.get('minimumPassingSpeedKph') or 0)<200
                                                    or (summary.get('minimumLeadOverlapSpeedKph') or 0)<195)
                            if a.same_side_replan:
                                initial = next((row for row in phase_rows if row['phase'] == 'pass'), {})
                                side = initial.get('passSide')
                                maneuver_failed |= not side or not any(
                                    row['fromVehicle'] == row['opponent'] == initial.get('opponent')
                                    and row['passSide'] == side
                                    and side * (row['offsetM'] - initial['targetOffsetM']) >= .25
                                    for row in summary['passReplans'])
                        else:
                            maneuver_failed = (summary.get('minimumBumperGapM') or 0) <= .5 or any(
                                cycle['holdSeconds'] < .5 or cycle['restartAt'] is None
                                for cycle in summary.get('stopRestart', []))
                            if a.battle_fixture == 'spin-recovery':
                                maneuver_failed |= ((summary.get('minimumSpinGapM') or 0) <= .5
                                                    or summary['leadSpinHoldSeconds'] < .8
                                                    or summary['leadRestartAt'] is None)
                        def unsafe_car(car):
                            report = summary.get('cars', {}).get(car, {})
                            owners = set(report.get('ownerSamples', {}))
                            expected = {'standalone', 'native'} if a.battle_fixture == 'pass-handoff' and car == ids[0] else {'standalone'}
                            if retired_fixture and car == ids[1]:
                                intentionally_retired = 'retirement_hold' in owners and owners <= {'standalone', 'retirement_hold'}
                                return not intentionally_retired or report['damageIncrease'] != 0
                            return (owners != expected or report['damageIncrease'] != 0
                                    or report['minimumRoadBodyMarginM'] is None
                                    or report['contactSamples'] or report['offTrackSamples'])

                        if maneuver_failed or any(unsafe_car(car) for car in ids):
                            result['outcome'] = 'battle_fixture_gate_failed'
                except Exception as error:
                    result['battleFixtureAnalysisError'] = str(error)
                    if result['outcome'] == 'bounded_check_complete':
                        result['outcome'] = 'battle_fixture_analysis_failed'
        if result['outcome'] not in ('bounded_check_complete','laps_complete'):
            try:
                lua("local id=gameplay_missions_missionManager.getForegroundMissionId();local m=id and gameplay_missions_missions.getMissionById(id);if m and m.script then m.script:stopFullTelemetry('validation_stopped') end;return true")
            except Exception as error:
                result['telemetryStopError']=str(error)
        out = ROOT / 'reports/pace_stability_recovery' / (run or 'no_capture')
        out.mkdir(parents=True, exist_ok=True)
        result['finishWrapTimesSim'] = wraps
        status=out / ('continued_status.json' if a.continue_run else 'status.json')
        temporary=status.with_suffix('.json.tmp')
        temporary.write_text(json.dumps(result, indent=2), encoding='utf-8')
        temporary.replace(status)
    print(json.dumps({'run': run, 'outcome': result['outcome'],
                      'flatOutAggressionObserved': result['flatOutAggressionObserved']}), flush=True)
    if result['outcome'] not in ('bounded_check_complete','laps_complete'):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
