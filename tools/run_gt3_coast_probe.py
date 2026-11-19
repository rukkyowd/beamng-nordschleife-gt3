"""Isolated Scintilla coast measurement; preserves native steering, stops after test.

Run only in freeroam on loaded Nordschleife, not during an active mission.
"""
import argparse
import json
import time
from pathlib import Path
from beamng_native_mcp import call

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--tire-mod',action='store_true',help='Use race-matched vehicle-local KTS session and supported soaked preheat')
    p.add_argument('--speed-kph',type=float,default=100)
    p.add_argument('--start-station',type=float,default=None)
    a=p.parse_args()
    assert 60<=a.speed_kph<=280
    assert a.speed_kph<=180 or a.start_station is not None,'High-speed probe requires an explicitly surveyed straight start'
    state=call('run_lua',{'code':"return jsonEncode({mission=gameplay_missions_missionManager.getForegroundMissionId(),level=getCurrentLevelIdentifier()})"})
    assert not state.get('mission') and state.get('level')=='gheo_nordschleife_2026',state
    start=json.loads(Path('reports/model_calibration/coast_start.json').read_text())
    pos=start['posXYZ'];direction=start['dirVecXYZ'];up=start['upVecXYZ']
    if a.start_station is not None:
        assert 18300<=a.start_station<=18700,'Probe start must stay on the surveyed Doettinger straight'
        rows=json.loads(Path('reports/surface_model/corridor.json').read_text())['stations']
        row=min(rows,key=lambda r:abs(r['stationM']-a.start_station))
        pos=row['navigationPosXYZ'];direction=row['tangentXYZ'];up=row['surfaceHit']['normal']
    run=time.strftime('coast_%Y%m%dT%H%M%SZ',time.gmtime())
    tire_setup="""local tire=assert(extensions.luukstyrethermalsandwear,'KTS unavailable');local session=require('gt3/nativeTireSession');assert(session.begin(tire,obj:getLastMailbox('ktsEnableAllSpawnedCars')));assert(tire.preheatTyres);tire.preheatTyres('soaked');ai.gt3ProbeTireSession=session;ai.gt3ProbeTireModule=tire;""" if a.tire_mod else ''
    lua=f"""
    extensions.load('core_multiSpawn')
    __gt3CoastProbeStatus=nil
    local v=be:getPlayerVehicle(0);assert(v and v:getJBeamFilename()=='scintilla')
    local pos=vec3({','.join(map(str,pos))});local dir=vec3({','.join(map(str,direction))})
    local rot=quatFromDir(dir,vec3({','.join(map(str,up))}));map.safeTeleport(v:getID(),pos.x,pos.y,pos.z,rot.x,rot.y,rot.z,rot.w,nil,nil,true,true,true)
    local path=require('/lua/ge/extensions/gameplay/race/path')('coast probe')
    path:onDeserialized(jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json'));path:autoConfig()
    local ap=path:getAiPath();local nodes=map.getMap().nodes;local best,bestDistance=1,math.huge
    for i,name in ipairs(ap) do if nodes[name] then
      local delta=nodes[name].pos-pos
      if delta:dot(dir)>15 and delta:squaredLength()<bestDistance then best,bestDistance=i,delta:squaredLength() end
    end end
    local route={{}};for i=best,math.min(#ap,best+90) do route[#route+1]=ap[i] end
    assert(#route>10,'Insufficient straight preview')
    local cfg={{runId='{run}',outputRoot=FS:getUserPath(),sampleHz=25,role='coast_probe',vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',requestedKph={a.speed_kph},coastDurationSeconds=4,tireModEnabled={str(a.tire_mod).lower()},tyrePreheat='{('soaked' if a.tire_mod else 'none')}',startStation={a.start_station or 0},settlePolicy='within 2 percent of target for 1 second'}}
    local code="extensions.unload('gt3FullTelemetry');extensions.load('gt3FullTelemetry');extensions.gt3FullTelemetry.start("..serialize(cfg)..");controller.setFreeze(0);ai.setMode('disabled');ai.driveUsingPath({{wpTargetList="..serialize(route)..",noOfLaps=1,aggression=1.2,speedMode='set',routeSpeed={a.speed_kph/3.6}}});ai.setSpeedMode('set');ai.setSpeed({a.speed_kph/3.6});"
    code=code.."{tire_setup}"
    code=code..[[
      local base=ai.updateGFX;local elapsed=0;local lastStatus=-1;local settled=0;local coastStart=nil
      ai.gt3CoastProbeCleanup=function(reason)
        ai.setMode('disabled');controller.setFreeze(1)
        input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai');input.event('brake',1,'FILTER_AI',nil,nil,nil,'ai');input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'ai')
        extensions.gt3FullTelemetry.stop(reason)
        if ai.gt3ProbeTireSession then ai.gt3ProbeTireSession.finish(ai.gt3ProbeTireModule,obj:getLastMailbox('ktsEnableAllSpawnedCars'));ai.gt3ProbeTireSession=nil;ai.gt3ProbeTireModule=nil end
        ai.updateGFX=base
      end
      ai.updateGFX=function(dt)
        elapsed=elapsed+dt
        local speed=obj:getVelocity():length()
        if not coastStart then
          settled=math.abs(speed-{a.speed_kph/3.6})<{a.speed_kph/3.6}*.02 and settled+dt or 0
          if settled>=1 then coastStart=elapsed end
        end
        local phase=not coastStart and 'settle' or elapsed<coastStart+4 and 'coast' or 'brake'
        extensions.gt3FullTelemetry.setContext({{probePhase=phase}})
        if elapsed-lastStatus>=.5 then
          lastStatus=elapsed
          obj:queueGameEngineLua('__gt3CoastProbeStatus='..serialize({{elapsed=elapsed,phase=phase,speedMps=obj:getVelocity():length(),engineDamage=beamstate.damage}}))
        end
        if coastStart and elapsed>=coastStart+4 and speed<.5 then
          ai.setMode('disabled');controller.setFreeze(1)
          input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai')
          input.event('brake',1,'FILTER_AI',nil,nil,nil,'ai')
          input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'ai')
          extensions.gt3FullTelemetry.stop('coast_probe_finished')
          obj:queueGameEngineLua('__gt3CoastProbeStatus='..serialize({{elapsed=elapsed,phase='finished',speedMps=obj:getVelocity():length()}}))
          ai.gt3CoastProbeCleanup('coast_probe_finished');return
        end
        base(dt)
        if coastStart then
          input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai')
          input.event('brake',elapsed<coastStart+4 and 0 or .65,'FILTER_AI',nil,nil,nil,'ai')

        end
      end
    ]]
    v:queueLuaCommand(code)
    return jsonEncode({{run='{run}',vehicle=v:getID(),routePoints=#route}})
    """
    call('resume_physics')
    result=call('run_lua',{'code':lua});print(json.dumps(result),flush=True)
    output=Path('reports/model_calibration')/run;output.mkdir(parents=True,exist_ok=True)
    try:
        with (output/'external.jsonl').open('w') as f:
            initial=time.monotonic();baseline_damage=None
            while time.monotonic()-initial<90:
                row=dict(state=call('get_vehicle',{'id':result['vehicle']}),damage=call('get_vehicle_damage',{'id':result['vehicle']}),
                         probe=call('run_lua',{'code':'return jsonEncode(__gt3CoastProbeStatus)'}))
                f.write(json.dumps(row)+'\n');f.flush();print(json.dumps(row),flush=True)
                probe=row.get('probe')or{}
                damage=probe.get('engineDamage')
                if isinstance(damage,(int,float)) and probe.get('elapsed',0)>=2:
                    if baseline_damage is None:baseline_damage=damage
                    if damage>baseline_damage+.05:break
                if isinstance(row['probe'],dict) and row['probe'].get('phase')=='finished':break
                time.sleep(2)
    finally:
        call('run_lua',{'code':"local v=be:getPlayerVehicle(0);if v then v:queueLuaCommand([[if ai.gt3CoastProbeCleanup then ai.gt3CoastProbeCleanup('coast_probe_stopped') end]]) end;return true"})
        call('pause_physics')

if __name__=='__main__':main()
