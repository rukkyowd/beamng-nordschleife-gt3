"""Run the staged production mission with a parked human car and bounded observation."""
import argparse
import json
import time
import shutil
import hashlib
import traceback
from lupa.luajit21 import LuaRuntime
from pathlib import Path
from beamng_native_mcp import call
from watch_gt3_surface_check import tail_sample

ROOT = Path(__file__).resolve().parents[1]
USER = Path.home() / 'AppData/Local/BeamNG/BeamNG.drive/current'


def lua(code):
    return call('run_lua', {'code': code})


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--seconds', type=float, default=45, help='Simulated seconds after green')
    p.add_argument('--continue-run', action='store_true', help='Resume the existing paused capture')
    p.add_argument('--laps', type=int, default=0, help='Require this many observed finish-line wraps per racer')
    p.add_argument('--single', action='store_true', help='Temporarily deactivate other racers to isolate the controller')
    p.add_argument('--line-only', action='store_true', help='Test surveyed line with native force planning')
    p.add_argument('--matched-coast',action='store_true',help='Test repeated race-matched GFX coast calibration')
    p.add_argument('--baseline-coast',action='store_true',help='Disable candidate clear-air pace rule for a matched baseline')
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
    p.add_argument('--brake-slew',action='store_true',help='Test native progressive brake slew')
    p.add_argument('--brake-torque-scaling',action='store_true',help='Test caliper torque normalization for moderate brake requests')
    p.add_argument('--brake-trail-fade',action='store_true',help='Test trail-braking fade with steering angle')
    p.add_argument('--damage-limit',type=float,default=5,help='Maximum cumulative same-channel damage increase (default:5)')
    a = p.parse_args()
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
    sources.append(ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json')
    sources.append(ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')
    sources.append(ROOT/'vehicles/scintilla/sro_gt3_sequential.pc')
    source_hashes={}
    for source in sources:
        content=source.read_bytes()
        if source.suffix=='.lua':
            compiler.execute('assert(loadstring(...))',content.decode('utf-8-sig'))
        else:
            json.loads(content)
        source_hashes[source.relative_to(ROOT).as_posix()]=hashlib.sha256(content).hexdigest()
    for _ in range(60):
        state = lua((ROOT / 'tools/inspect_gt3_surface_runtime.lua').read_text())
        if state.get('aiVehicles') and ((a.continue_run and state.get('raceActive') and state.get('run')) or (state.get('buttons') and not state.get('raceActive'))):
            break
        time.sleep(.5)
    else:
        raise RuntimeError('No staged production grid')
    # multiSpawn needs simulation time to finish its spawn delay/callbacks.
    # Pausing before the start screen can strand a partially positioned grid.
    call('pause_physics')
    ids = list(state['aiVehicles'])
    player = state.get('player')
    if a.single:
        if player in ids:
            ids = [player]
            excluded = [x for x in state['aiVehicles'] if x != player]
        else:
            excluded = ids[1:]
            ids = ids[:1]
    else:
        excluded = []
    if not a.continue_run:
        call('step_physics', {'steps': 40})  # Spawn velocity is undefined until the first physics update.
        ids_str = ','.join(str(x) for x in ids)
        lua("local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId())); local s=assert(m.script); s.aiVehIds = {%s}; s.playerVehicleId = %s; local targetVeh = be:getObjectByID(%s); if targetVeh then be:enterVehicle(0, targetVeh) end; return true" % (ids_str, ids[0], ids[0]))
        lua("""
    local m=assert(gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()))
    local s=assert(m.script)
    local function park(self)
      local v=be:getObjectByID(self.playerVehicleId)
      local playerIsRacer=false
      for _,id in ipairs(self.aiVehIds or {}) do if id==self.playerVehicleId then playerIsRacer=true end end
      if v and not playerIsRacer then v:queueLuaCommand([[ai.setMode('disabled');controller.setFreeze(1);input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai');input.event('brake',1,'FILTER_AI',nil,nil,nil,'ai')]]) end
      if self.raceActive and v then
        local observed=be:getObjectByID(self.aiVehIds[1])
        if observed and observed:getID()~=v:getID() then
          be:enterVehicle(0,observed)
          if not playerIsRacer then v:setActive(0) end
        end
      end
    end
    park(s)
    local old=s.startRaceLaunch
    s.startRaceLaunch=function(self,trans) old(self,trans);park(self) end
    return true
        """)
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
    baseline = {i: None for i in ids}  # Same telemetry channel at baseline and observation.
    if not a.continue_run:
        lua((ROOT / 'tools/start_observed_gt3_grid.lua').read_text())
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
    last_node = {i: None for i in ids}
    try:
        call('resume_physics')
        lua("if simTimeAuthority and simTimeAuthority.getPause() then simTimeAuthority.pause(false); simTimeAuthority.set(1) end; return true")
        while time.monotonic() - started < max(90, a.seconds * 4):
            if shutil.disk_usage(USER).free < 2*1024**3:
                result['outcome']='disk_space_stop';break
            if not run:
                lua("if simTimeAuthority and simTimeAuthority.getPause() then simTimeAuthority.pause(false); simTimeAuthority.set(1) end; return true")
                active = lua("local s=gameplay_missions_missions.getMissionById(gameplay_missions_missionManager.getForegroundMissionId()).script;return jsonEncode({run=s.fullTelemetryRunId,error=s.launchError})")
                if active.get('error'):
                    result['outcome'] = 'launch_error';result['error'] = active['error'];break
                run = active.get('run')
                if not run:
                    time.sleep(.5);continue
                result['run'] = run
                last_progress = {i: time.monotonic() for i in ids}
            failure = None
            for i in ids:
                row = tail_sample(USER / f'gt3_fulltelemetry_{run}_veh_{i}.jsonl')
                if row:
                    result['samples'][i] = row
                    if row['simTime'] != old_time[i]:
                        old_time[i] = row['simTime'];last_progress[i] = time.monotonic()
                        node = row.get('nearestNodeId')
                        if node is not None and last_node[i] is not None and last_node[i] > 1000 and node < 15 and row['simTime'] > 200:
                            wraps[i].append(row['simTime'])
                        last_node[i] = node
                    if row['simTime'] > 1 and not (row.get('surfaceLineEnabled') and row.get('surfaceForceEnabled')== (not a.line_only)):
                        failure = 'surface_not_active'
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
                if time.monotonic() - last_progress[i] > 25:
                    failure = 'stale_telemetry'
            if failure:
                result['outcome'] = failure;break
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
        try:
            call('pause_physics')
            result['pauseConfirmed']=True
        except Exception as error:
            result['pauseConfirmed']=False
            result['pauseError']=str(error)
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
    print(json.dumps({'run': run, 'outcome': result['outcome']}), flush=True)


if __name__ == '__main__':
    main()
