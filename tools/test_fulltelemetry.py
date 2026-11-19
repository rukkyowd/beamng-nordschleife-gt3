import math
"""Execute the production Lua sampler with controlled physics and filesystem IO."""
import json
import os
import tempfile
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().jsonEncode = lambda value: json.dumps(value, allow_nan=False)
    lua.execute('''
    function log() end
    function enablePhysicsStepHook() hookEnabled=true end
    local V={}; V.__index=V
    function vec3(x,y,z)
      if type(x)=='table' then return vec3(x.x or x[1],x.y or x[2],x.z or x[3]) end
      return setmetatable({x=x or 0,y=y or 0,z=z or 0},V)
    end
    function V.__add(a,b) return vec3(a.x+b.x,a.y+b.y,a.z+b.z) end
    function V.__sub(a,b) return vec3(a.x-b.x,a.y-b.y,a.z-b.z) end
    function V.__unm(a) return vec3(-a.x,-a.y,-a.z) end
    function V.__mul(a,b) if type(a)=='number' then a,b=b,a end; return vec3(a.x*b,a.y*b,a.z*b) end
    function V.__div(a,b) return a*(1/b) end
    function V:dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
    function V:cross(b) return vec3(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
    function V:length() return math.sqrt(self:dot(self)) end
    function V:normalized() local n=self:length(); return n>0 and self/n or vec3() end
    velocity=vec3(10,0,0)
    obj={getID=function() return 42 end,getPosition=function() return vec3(5,1,0) end,
      getDirectionVector=function() return vec3(1,0,0) end,getDirectionVectorUp=function() return vec3(0,0,1) end,
      getVelocity=function() return velocity end,getRollPitchYaw=function() return 0,0,0 end,
      getYawAngularVelocity=function() return -0.2 end,
      getFrontPosition=function() return vec3(7,1,0) end,
      calcCenterOfGravity=function() return vec3(5,1,.4) end,
      calcCenterOfGravityRel=function() return vec3(0,0,.4) end,
      calcTotalAeroForces=function() return vec3(-100,-20,-300) end,
      getNodePosition=function(_,id) return vec3(-math.sin(.2)*id,math.cos(.2)*id,0) end,
      getNodeVelocityVector=function() return velocity end,
      getWheelAvgTemperature=function() return 353.15 end}
    wheels={wheels={[0]={name='FL',wheelID=0,node1=1,node2=2,radius=0.3,wheelDir=1,angularVelocity=100/3*math.cos(.2),
      lastSlip=0,lastSideSlip=0,slipEnergy=0,downForceRaw=3000,peakForce=4000,contactDepth=0,contactMaterialID1=1,contactMaterialID2=1,
      obj={getSlipVelEnergyDownPeakForceDepthMats=function() error('Telemetry called destructive wheel getter') end}}}}
    electrics={values={throttle=0.5,brake=0,steering_input=0.1,gearIndex=3,rpm=5000,parkingbrake=0}}
    ai={mode='manual',getFullTelemetryState=function() return {targetSpeed=12,trafficTargetSpeed=math.huge,roadWidth=8,targetYawRate=0.1} end}
    snapshots=0
    extensions={luukstyrethermalsandwear={_gripRefresh={applied={[0]=.944},targets={[0]=.95}},
      forzaRewindCaptureState=function() snapshots=snapshots+1;return {tyreData={[0]={condition=98,working_temp=85,temp={80,81,82},tyre_profile='race'}}} end}}
    ''')
    lua.globals().logger = lua.execute((ROOT / 'lua/vehicle/extensions/gt3FullTelemetry.lua').read_text())
    before = Path.cwd()
    with tempfile.TemporaryDirectory() as tmp:
        try:
            os.chdir(tmp)
            lua.execute('''
            assert(logger.start({runId='test',outputRoot='unused/',sampleHz=25,nodes={{0,0,0},{100,0,0}},sectors={{from=0,to=1,name='test'}}}))
            assert(hookEnabled)
            logger.setContext({govAgg=1.3})
            ai.speedMode='set'; ai.routeSpeed=40
            logger.updateGFX(.05)
            for i=1,2000 do logger.onPhysicsStep(0.0005) end
            for i=1,20 do logger.onPhysicsStep(0) end
            logger.onReset()
            obj.calcCenterOfGravity=nil;obj.calcTotalAeroForces=nil
            logger.onPhysicsStep(0.12) -- report missed intervals, no fake catch-up rows
            logger.stop('test_end')
            logger.onPhysicsStep(1)
            ''')
            rows = [json.loads(line) for line in Path('gt3_fulltelemetry_test_veh_42.jsonl').read_text().splitlines()]
        finally:
            os.chdir(before)
    samples = [r for r in rows if r['type'] == 'sample']
    assert rows[0]['type'] == 'meta' and rows[-1]['type'] == 'end'
    assert rows[0]['schemaVersion']==2 and rows[0]['wheelReadMode']=='published_gfx_snapshot'
    assert len(samples) == 26, len(samples)
    assert abs(samples[24]['simTime']-1) < 1e-8
    assert all(abs(r['dtSim']-0.04) < 1e-8 for r in samples[:25])
    assert samples[-1]['droppedIntervals'] == 2
    first = samples[0]
    assert first['loadFrame']['phase']=='after_wheels_gfx_cached_force'
    assert first['loadFrame']['wheelLoadsN']['FL']==3000
    assert first['loadFrame']['originClosureErrorM']==0
    assert first['loadFrame']['cgBodyOffset']==[0,0,.4]
    assert first['loadFrameAgeSim']==first['simTime']
    assert first['wheels'][0]['appliedGripMultiplier']==.944
    assert first['wheels'][0]['targetGripMultiplier']==.95
    assert first['wheels'][0]['tyreConditionPercent']==98
    assert first['wheels'][0]['tyreWorkingTempC']==85
    assert first['wheels'][0]['tyreThermalLayersC']==[80,81,82]
    assert first['wheels'][0]['tyreProfile']=='race'
    assert lua.globals().snapshots<=3, 'thermal snapshots must be cached instead of copied at25Hz'
    assert first['accelX'] is None and first['trafficTargetSpeed'] is None
    assert first['bridgeApply'] is None and first['govAgg'] == 1.3
    assert first['frontPosXYZ']==[7,1,0] and first['cgPosXYZ']==[5,1,.4]
    assert first['aeroForceXYZ']==[-100,-20,-300] and first['aeroForceBodyXYZ']==[-100,-20,-300]
    assert samples[-1]['cgPosXYZ'] is None and samples[-1]['aeroForceXYZ'] is None
    assert 'aeroForceXYZ' in samples[-1]['unavailableChannels']
    assert first['speedControlActive'] and first['routeSpeedKph'] == 144
    assert any(r.get('event') == 'speedControlChanged' and r.get('routeSpeedKph') == 144 for r in rows)
    assert first['racingLineOffsetM'] == 1 and first['racingLineOffsetNorm'] == 0.25
    assert abs(first['yawRateError']-0.1) < 1e-8
    wheel = first['wheels'][0]
    assert len(wheel['hubPosXYZ']) == 3
    assert abs(wheel['wheelHeadingAngleDeg']-math.degrees(.2))<1e-8
    assert abs(wheel['slipRatio']) < 1e-8 and wheel['tireTemp'] == 80
    assert wheel['suspensionTravel'] is None and wheel['downForce'] == 3000
    assert wheel['dataSource']=='published_wheels_gfx_snapshot'
    assert any(r.get('event') == 'vehicleReset' for r in rows)
    print('PASS: real Lua sampler, 25 Hz physics cadence, pause, dropped intervals, reset/flush, finite JSON, explicit nulls, wheel data and line projection')


if __name__ == '__main__':
    main()
