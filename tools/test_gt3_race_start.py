"""The race start is prepared during the rolling countdown, green only releases.

A GT3 session runs the stock race start while the field is rolling, so the race
clock and every car's start state have to be put back where `startRace` leaves
them. Green then only releases the cars, and official timing still begins at the
start line.
"""
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
lua = LuaRuntime()

# race.lua builds its module-level vectors when it loads, so the harness comes
# first.
lua.execute(r'''
if not table.clear then
  function table.clear(t) for key in pairs(t) do t[key]=nil end end
end
local vector={}
vector.__index=vector
function vec3(x,y,z)
  if type(x)=='table' then return vec3(x.x or x[1],x.y or x[2],x.z or x[3]) end
  return setmetatable({x=x or 0,y=y or 0,z=z or 0},vector)
end
function vector.__add(a,b) return vec3(a.x+b.x,a.y+b.y,a.z+b.z) end
function vector.__sub(a,b) return vec3(a.x-b.x,a.y-b.y,a.z-b.z) end
function vector.__mul(a,k) return vec3(a.x*k,a.y*k,a.z*k) end
function vector:dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
local quatMT={__mul=function(_,v) return v end}
function quat() return setmetatable({x=0,y=0,z=0,w=1},quatMT) end
function quatFromDir() return setmetatable({},quatMT) end
function deepcopy(value)
  if type(value)~='table' then return value end
  local copy={}
  for key,item in pairs(value) do copy[key]=deepcopy(item) end
  return copy
end
loadedExtensions={}
extensions={load=function(name) loadedExtensions[#loadedExtensions+1]=name end}
''')

lua.globals()['raceFactory'] = lua.execute((ROOT / 'lua/ge/extensions/gameplay/race/race.lua').read_text())
lua.execute(r'''
local nodes={}
for index=1,3 do
  nodes[index]={pos=vec3(index*10,0,0),sortOrder=index,visible=true,recovery='start'}
end
local path={
  branching=false,
  config={
    closed=true, rollingStart=true, reverse=false,
    linearPathnodes={1,2,3,1},
    startSegments={10},
    graph={[10]={nextVisibleSegments={},overNextVisibleSegments={},successors={},targetNode=1}},
  },
  pathnodes={objects=nodes},
  segments={objects={[10]={getFrom=function() return nodes[1] end}}},
  startPositions={objects={}},
}
-- A GT3 timing path never loads the stock Lap Times app, even here.
path.gt3TimingOwned=true

local cars={}
for id=1,3 do
  cars[id]={
    getWheelCount=function() return 5 end,
    getPosition=function() return vec3(0,0,0) end,
    getDirectionVector=function() return vec3(1,0,0) end,
    getDirectionVectorUp=function() return vec3(0,0,1) end,
    getWheelAxisNodes=function(_,index) return {index+1} end,
    getNodePosition=function(_,node) return vec3(node,0,0) end,
    isPlayerControlled=function() return false end,
  }
end
function getObjectByID(id) return cars[id] end

local race=raceFactory()
race.path=path
race.lapCount=5
race:setVehicleIds({1,2,3})
race:startRace()

assert(race.started and race.time==0)
assert(#loadedExtensions==0,'a GT3 timing path must not load the Lap Times app')
local state=race.states[1]
assert(state.waitingForRollingStart==true and #state.wheelOffsets==5)
assert(state.events.raceStarted==true)

-- Everything the race would have absorbed between the rolling start and green.
race.time=4.5
race.finishCount=2
state.waitingForRollingStart=false
state.currentLap=1
state.startTime=3.25
state.endTime=4.0
state.placement=2
state.isDNF=true
state.complete=true
state.historicTimes={{lap=0,duration=90}}
state.currentTimes={{segment=10,duration=1}}
state.events.rollingStarted=true
state.events.pathnodeReachedId=7

race:prepareForGreen()

assert(race.time==0,'the race clock starts at the green flag')
assert(race.finishCount==0)
assert(state.waitingForRollingStart==true,'every car waits for the start line again')
assert(state.active==true)
assert(state.currentLap==0 and state.startTime==0 and state.endTime==0)
assert(state.placement==0 and state.isDNF==nil and state.complete==nil)
assert(#state.historicTimes==0 and #state.currentTimes==0)
assert(#state.currentSegments==0)
assert(state.events.raceStarted==true,'the start event is still digested at green')
assert(state.events.rollingStarted==nil and state.events.pathnodeReachedId==nil)
assert(#state.nextPathnodes==1 and state.nextPathnodes[1][2]=='start')
print('PASS green starts the prepared race at the line')
''')
