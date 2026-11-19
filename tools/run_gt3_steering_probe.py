"""Stationary physical steering calibration; never runs during a mission."""
import json, time
from pathlib import Path
from beamng_native_mcp import call
ROOT=Path(__file__).resolve().parents[1]

def lua(code):return call('run_lua',{'code':code})
def main():
    state=lua("return jsonEncode({level=getCurrentLevelIdentifier(),mission=gameplay_missions_missionManager.getForegroundMissionId()})")
    assert state.get('level')=='gheo_nordschleife_2026' and not state.get('mission'),state
    call('spawn',{'model':'scintilla','config':'vehicles/scintilla/sro_gt3_sequential.pc','add':False})
    call('pause_physics')
    run=time.strftime('steering_%Y%m%dT%H%M%SZ',time.gmtime())
    row=min(json.loads((ROOT/'reports/surface_model/corridor.json').read_text())['stations'],key=lambda r:abs(r['stationM']-18500))
    p=row['navigationPosXYZ'];d=row['tangentXYZ'];u=row['surfaceHit']['normal']
    code=f"local v=assert(be:getPlayerVehicle(0));assert(v:getJBeamFilename()=='scintilla');local p=vec3({','.join(map(str,p))});local q=quatFromDir(vec3({','.join(map(str,d))}),vec3({','.join(map(str,u))}));map.safeTeleport(v:getID(),p.x,p.y,p.z,q.x,q.y,q.z,q.w,nil,nil,true,true,true);v:queueLuaCommand([[ai.setMode('disabled');controller.setFreeze(1);input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai');input.event('brake',1,'FILTER_AI',nil,nil,nil,'ai');input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'ai');extensions.unload('gt3FullTelemetry');extensions.load('gt3FullTelemetry');extensions.gt3FullTelemetry.start({{runId='{run}',sampleHz=25,outputRoot='mission_supplied_user_folder',role='steering_probe',vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential'}})]]);return v:getID()"
    vehicle=lua(code);result=[]
    inputs=[0,.1,.25,.5,.75,1,.75,.5,.25,.1,0,-.1,-.25,-.5,-.75,-1,-.75,-.5,-.25,-.1,0]
    try:
        for command in inputs:
            lua(f"local v=assert(be:getObjectByID({vehicle}));v:queueLuaCommand([[input.event('steering',{command},'FILTER_AI',nil,nil,nil,'ai');extensions.gt3FullTelemetry.setContext({{probeSteeringCommand={command}}})]]);return true")
            call('step_physics',{'steps':4000})
            read="""local data={speedMps=obj:getVelocity():length(),input=electrics.values.steering_input,brake=electrics.values.brake,parkingbrake=electrics.values.parkingbrake,wheels={}};local up=obj:getDirectionVectorUp();local dir=obj:getDirectionVector();local left=up:cross(dir):normalized();for _,w in pairs(wheels.wheels) do local axle=(obj:getNodePosition(w.node2)-obj:getNodePosition(w.node1)):normalized();local forward=up:cross(axle):normalized();if forward:dot(dir)<0 then forward=-forward end;data.wheels[#data.wheels+1]={name=w.name,headingDeg=math.deg(math.atan2(forward:dot(left),forward:dot(dir))),downForce=w.downForceRaw} end;obj:queueGameEngineLua('__gt3SteeringProbe='..serialize(data))"""
            lua(f"be:getObjectByID({vehicle}):queueLuaCommand({json.dumps(read)});return true")
            call('step_physics',{'steps':20})
            observed=lua('return jsonEncode(__gt3SteeringProbe)')
            observed['command']=command;observed['damage']=call('get_vehicle_damage',{'id':vehicle})['damageSum']
            result.append(observed);print(json.dumps(observed),flush=True)
            assert observed['speedMps']<.5 and observed['damage']<1000,observed
    finally:
        lua(f"local v=be:getObjectByID({vehicle});if v then v:queueLuaCommand([[input.event('steering',0,'FILTER_AI',nil,nil,nil,'ai');input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai');controller.setFreeze(1);extensions.gt3FullTelemetry.stop('steering_probe_finished')]]) end;return true")
        call('step_physics',{'steps':20});call('pause_physics')
        (ROOT/'reports/surface_model'/f'{run}.json').write_text(json.dumps(dict(run=run,vehicle=vehicle,rows=result),indent=2))
if __name__=='__main__':main()
