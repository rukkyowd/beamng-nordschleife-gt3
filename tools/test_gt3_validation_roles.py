"""Exercise the validation harness's actual Lua solo roster override."""

import ast
from pathlib import Path

from lupa.luajit21 import LuaRuntime
from run_gt3_recovery_check import GridSample, summarize_grid_racing

source = (Path(__file__).resolve().parent / 'run_gt3_recovery_check.py').read_text()
tree = ast.parse(source)
isolation = next(
    node.value for node in ast.walk(tree)
    if isinstance(node, ast.Constant) and isinstance(node.value, str)
    and 'self.aiVehIds={watched}' in node.value
)
lua = LuaRuntime()
lua.execute('''
local function collect(self, transition)
  self.aiVehIds=transition and transition.aiVehIds or {10,20}
end

function fixture()
  local s={playerVehicleId=10,aiVehIds={10,20},updateVehicleIds=collect}
  local cars={}
  local function add(id,model)
    cars[#cars+1]={id=id,active=1,getID=function() return id end,
      getJBeamFilename=function() return model end,setActive=function(self,value) self.active=value end}
  end
  add(10,'scintilla');add(20,'scintilla');add(30,'vivace')
  be={
    getObjectByID=function(_,id) for _,car in ipairs(cars) do if car.id==id then return car end end end,
    getObjectCount=function() return #cars end,
    getObject=function(_,index) return cars[index+1] end,
    enterVehicle=function(self,seat,car) self.focus=car.id end,
    add=add
  }
  gameplay_missions_missionManager={getForegroundMissionId=function() return 'race' end}
  gameplay_missions_missions={getMissionById=function() return {script=s} end}
  return s
end
''')

for watched in (10, 20):
    mission = lua.globals().fixture()
    assert lua.execute(isolation % watched)
    lua.globals().mission = mission
    lua.globals().watched = watched
    lua.execute('''
assert(be.focus==watched and mission.playerVehicleId==watched)
assert(#mission.aiVehIds==1 and mission.aiVehIds[1]==watched)
local transition={aiVehIds={10,20}}
be.add(50,'scintilla')
mission:updateVehicleIds(transition)
assert(be:getObjectByID(50).active==0 and mission.gt3ValidationExcluded[50],
  'a late-spawned opponent cannot affect a solo run')
assert(be:getObjectByID(30).active==1,'leave other vehicle models alone')
assert(#mission.aiVehIds==1 and mission.aiVehIds[1]==watched,
  'native launch enrollment cannot re-add the excluded car')
assert(#transition.aiVehIds==2, 'isolation must not mutate the ordinary race roster')
''')

print('PASS solo validation pins roster through launch for either driver')

def grid_sample(station, *, speed=30, unsafe=False, damage=0):
    return GridSample(station, speed, .04, damage, unsafe)


frames = {25: {10: grid_sample(995), 20: grid_sample(999)},
          26: {10: grid_sample(1), 20: grid_sample(9)},
          27: {10: grid_sample(2), 20: grid_sample(10)},
          28: {10: grid_sample(9), 20: grid_sample(10, speed=25)},
          29: {10: grid_sample(17), 20: grid_sample(11)}}
driver = {'passPhases': [{'phase': 'pass', 'simTime': 25/25}, {'phase': 'pass', 'simTime': 27/25}], 'completedPasses': [
    {'opponent': 20, 'startedAt': 27/25, 'completedAt': 29/25}]}
cars = {10: driver, 20: {'passPhases': [], 'completedPasses': []}}
report = summarize_grid_racing(frames, 1000, cars, 4.71)
assert report['cleanTimedPasses']==1 and report['cleanTimedPassers']==[10]
assert report['passAttempts']==2 and report['timedLapPassAttempts']==1
maneuver = driver['completedPasses'][0]
assert maneuver['leadAtCommitM']==-8 and maneuver['leadAfterMergeM']==6
assert maneuver['minimumOverlapSpeedKph']==108 and maneuver['minimumOpponentOverlapSpeedKph']==90
assert report['timedLapWithinOneSecondByCar'][10]<report['timeWithinOneSecondByCar'][10]
frames[28][20]=grid_sample(10, unsafe=True)
assert summarize_grid_racing(frames, 1000, cars, 4.71)['cleanTimedPasses']==0
print('PASS full-grid metrics preserve the finish seam and reject unsafe passes')

lua.execute('''
function point(x)
  return {x=x,y=0,z=0,squaredDistance=function(self,other) return (self.x-other.x)^2 end}
end
vec3=function(value) return point(value[1]) end
quatFromDir=function() return {x=0,y=0,z=0,w=1} end
local stockPath={'a','b','c','a'}
local car={getID=function() return 10 end}
section={aiVehIds={10},lastNode={},cachedNodes={{id=0,pos=point(0)},{id=10,pos=point(100)}}}
function section:getRaceAiPath() return stockPath end
function section:loadSurfaceModelContext() return {mapVerified=true,sourceHash='fixture'} end
function section:startRaceLaunch()
  assert(not teleported,'normal launch must run before section placement')
  assert(table.concat(self:getRaceAiPath(),',')=='b,c,a,b')
  self.raceActive=true
end
map={getMap=function() return {nodes={a={pos=point(0)},b={pos=point(100)},c={pos=point(200)}}} end,
  safeTeleport=function(id,x) assert(id==10 and x==100);teleported=true end}
be={getObjectByID=function(_,id) if id==10 then return car end end}
gameplay_missions_missions={getMissionById=function() return {missionFolder='fixture',script=section} end}
jsonEncode=function(x) return x end
jsonReadFile=function() return {lengthM=300,sourceHashes={['line_candidate.json']='fixture'},stations={
  {s=0,preferred={0,0,0}},{s=100,preferred={100,0,0},preferredTangent={1,0,0},up={0,0,1}}
}} end
''')
section_source = Path(__file__).with_name('arm_gt3_section_start.lua').read_text(encoding='utf-8-sig')
stage = lua.execute(section_source, 100)
assert stage['governorCheckpoint'] == 10 and stage['waypoint'] == 'b'
lua.execute('section:startRaceLaunch(); assert(section.lastNode[10]==9 and teleported)')
print('PASS section placement retains the closed native route and seeds the local governor')
