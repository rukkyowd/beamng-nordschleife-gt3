"""Per-frame cost of the parts of a GT3 race that the racing does not use.

The user runs this mod on a laptop that drops frames. This harness loads the
real mission script, the real vehicle telemetry extension and the real race
control publisher with stubbed engine APIs and reports milliseconds per call
for each per-frame path, so a cut can be measured instead of assumed.

    python tools/bench_gt3_frame_cost.py              # median ms per call
    python tools/bench_gt3_frame_cost.py --repeat 5   # more repeats

It is a stub harness: it measures Lua work (table building, string formatting,
serialization), not engine calls, rendering or disk latency. Treat the numbers
as relative, and use them to compare a change against the code before it.
"""
import argparse
import json
import statistics
import subprocess
import time
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
TELEMETRY = ROOT / 'lua/vehicle/extensions/gt3FullTelemetry.lua'
RACECONTROL = ROOT / 'lua/ge/extensions/gt3RaceControl.lua'

VEHICLES = 6
NODES = 3117  # race.race.json pathnodes
SECTORS = 3


def lua_env(*, load_nodes=True):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path = {ROOT.as_posix()!r} .. '/lua/common/?.lua;' .. package.path")
    lua.execute(r'''
BENCH_ERRORS = {}
function log(level, tag, msg)
  if level == 'E' then BENCH_ERRORS[#BENCH_ERRORS+1] = tostring(tag) .. ': ' .. tostring(msg) end
end
function jsonEncode(v)
  local t = type(v)
  if t == 'nil' then return 'null' end
  if t == 'boolean' or t == 'number' then return tostring(v) end
  if t == 'string' then return '"' .. v:gsub('"','\\"') .. '"' end
  if t == 'table' then
    local parts = {}
    for k, x in pairs(v) do parts[#parts+1] = 'null' end
    return '{' .. table.concat(parts, ',') .. '}'
  end
  return '"?"'
end
function jsonReadFile() return nil end
function serialize(v) return string.format('%q', tostring(v)) end
function ui_message() end
function deepcopy(v) return v end
''')
    lua.globals().VEHICLES = VEHICLES
    lua.globals().NODES = NODES
    lua.globals().SECTORS = SECTORS
    lua.execute(r'''
-- Engine stubs shared by the three subjects.
local vehicles = {}
function vec3(x, y, z)
  if type(x) == 'table' then return vec3(x.x, x.y, x.z) end
  return {x = x or 0, y = y or 0, z = z or 0}
end
local meta = {__index = {}}
meta.__add = function(a, b) return vec3(a.x+b.x, a.y+b.y, a.z+b.z) end
meta.__sub = function(a, b) return vec3(a.x-b.x, a.y-b.y, a.z-b.z) end
meta.__mul = function(a, k) return vec3(a.x*k, a.y*k, a.z*k) end
meta.__div = function(a, k) return vec3(a.x/k, a.y/k, a.z/k) end
meta.__unm = function(a) return vec3(-a.x, -a.y, -a.z) end
meta.__index.dot = function(a, b) return a.x*b.x + a.y*b.y + a.z*b.z end
meta.__index.cross = function(a, b)
  return vec3(a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x)
end
meta.__index.length = function(a) return math.sqrt(a:dot(a)) end
meta.__index.normalized = function(a) local l = a:length(); return vec3(a.x/l, a.y/l, a.z/l) end
meta.__index.squaredDistance = function(a, b)
  local dx, dy, dz = a.x-b.x, a.y-b.y, a.z-b.z
  return dx*dx + dy*dy + dz*dz
end
setmetatable({}, meta)
function vec3(x, y, z)
  if type(x) == 'table' then return setmetatable({x=x.x, y=x.y, z=x.z}, meta) end
  return setmetatable({x=x or 0, y=y or 0, z=z or 0}, meta)
end

function makeCar(id)
  local car = {}
  car.getID = function() return id end
  car.getPosition = function() return vec3(100 + id, 200, 5) end
  car.getVelocity = function() return vec3(0, 62, 0) end
  car.getDirectionVector = function() return vec3(0, 1, 0) end
  car.getDirectionVectorUp = function() return vec3(0, 0, 1) end
  car.getRollPitchYaw = function() return 0, 0, 0 end
  car.getYawAngularVelocity = function() return 0.01 end
  car.getFrontPosition = function() return vec3(100 + id, 202, 5) end
  car.calcCenterOfGravity = function() return vec3(100 + id, 201, 4.6) end
  car.calcCenterOfGravityRel = function() return vec3(0, -1, -0.4) end
  car.calcTotalAeroForces = function() return vec3(0, -80, -2400) end
  car.getNodePosition = function(_, node) return vec3(100 + (node or 0), 200, 4.8) end
  car.getNodeVelocityVector = function() return vec3(0, 60, 0) end
  car.getWheelAvgTemperature = function() return 378.15 end
  car.getInitialWidth = function() return 2.02 end
  car.getInitialLength = function() return 4.71 end
  car.getJBeamFilename = function() return 'scintilla' end
  car.getField = function() return 'vehicles/scintilla/sro_gt3_sequential.pc' end
  car.queueLuaCommand = function() end
  vehicles[id] = car
  return car
end
for id = 5, 5 + VEHICLES do makeCar(id) end
obj = vehicles[5]
be = {getObjectByID = function(_, id) return vehicles[id] end,
      getPlayerVehicle = function() return vehicles[5] end}
wheels = {wheels = {}}
for i = 1, 4 do
  wheels.wheels['w' .. i] = {name = 'w' .. i, wheelID = i, node1 = i, node2 = i + 10,
    radius = 0.34, dynamicRadius = 0.335, tireWidth = 0.31, wheelDir = 1,
    angularVelocity = 180, downForceRaw = 5200, peakForce = 9000, contactDepth = 0.002,
    contactMaterialID1 = 3, contactMaterialID2 = 0, lastSlip = 0.02, lastSideSlip = 0.01,
    slipEnergy = 4}
end
electrics = {values = {throttle = 0.72, brake = 0.1, steering_input = 0.04, gearIndex = 4,
  rpm = 7000, parkingbrake = 0, gt3EngineMap = 1, gt3TCLevel = 4, gt3ABSLevel = 4}}
beamstate = {damage = 1200}
function enablePhysicsStepHook() end
local aiState = {mode = 'ai', speedMode = 'off', raceMode = true, aggression = 1.2,
  turnForceCoef = 1.9, lookAheadKv = 0.56, staticFrictionCoefMult = 1.0,
  targetSpeed = 62, targetYawRate = 0.01, roadWidth = 9, nearestNodeId = 120,
  routeSpeed = 62, measuredGrip = 1.1, curvatureDemand = 0.002}
ai = {mode = 'ai', speedMode = 'off', raceMode = true, routeSpeed = 62,
  getFullTelemetryState = function() return aiState end}
extensions = {luukstyrethermalsandwear = {_gripRefresh = {applied = {1, 0.99, 0.98, 0.97},
  targets = {1, 1, 1, 1}}, forzaRewindCaptureState = function()
    return {tyreData = {[1] = {condition = 97, working_temp = 105,
      tyre_profile = 'soft', temp = {378.15, 378.6}}}}
  end}}
local file = {write = function() return true end, flush = function() return true end,
  close = function() return true end}
io = {open = function() return file end}
os = {time = function() return 1791600000 end, clock = os.clock, date = function() return '2026-12-03T00:00:00Z' end}
''')
    if load_nodes:
        lua.execute(r'''
local nodes = {}
for i = 1, NODES do
  nodes[i] = {pos = vec3(i * 6.7, 200 + math.sin(i * 0.05) * 90, 380 + math.cos(i * 0.03) * 12),
    id = i - 1}
end
function missionNodes() return nodes end
''')
    return lua


def bench(fn, repeat=3):
    """Median seconds per call over `repeat` timed batches."""
    samples = []
    for _ in range(repeat):
        start = time.perf_counter()
        calls = fn()
        samples.append((time.perf_counter() - start) / max(1, calls))
    return statistics.median(samples)


def bench_mission():
    lua = lua_env()
    lua.globals().mission_nodes = lua.execute('return missionNodes()')
    lua.execute(r'''
local factory = dofile(MISSION_SCRIPT)
local c = factory({mission = {missionTypeData = {lapCount = 5}}})
c.cachedNodes = mission_nodes
c.playerStartIndex = 6
c.aiVehIds = {6, 7, 8, 9, 10}
c.playerVehicleId = 5
c.fullTelemetrySuppressed = true
c.raceActive = true
c.raceClock = 100
c.lastNode = {}
c.activeAggression, c.activeTurnForce, c.activeKv = {}, {}, {}
c.activeFrictionMult, c.activeSafety = {}, {}
for _, id in ipairs(c.aiVehIds) do
  c.lastNode[id] = 120; c.activeAggression[id] = 1.2; c.activeTurnForce[id] = 1.9
  c.activeKv[id] = 0.56; c.activeFrictionMult[id] = 1.0; c.activeSafety[id] = 0.5
end
c.timing = {}
local states = {}
for i = 1, 8 do states[i] = {name = 'Race', active = false} end
states[8].active = true
c.mission = {mgr = {states = {states = states},
  variables = {get = function(_, name) if name == 'playerId' then return 5 end end}}}
c.roster = {[1] = {driverName = 'A. Rossi', carNumber = '1'},
            [2] = {driverName = 'L. Weber', carNumber = '2'}}
BENCH_MISSION = c
function benchRoster(n)
  for i = 1, n do BENCH_MISSION:updateVehicleIds() end
  return n
end
'''.replace('MISSION_SCRIPT', repr(str(MISSION / 'script.lua'))))
    roster = bench(lambda: lua.globals().benchRoster(2000), 5)
    print(f"mission   roster+identity rebuild  {roster * 1e3:7.4f} ms/call   (2 Hz now: {roster * 2 * 1e3:6.2f} ms/s, was 60 Hz: {roster * 60 * 1e3:6.2f})")
    lua.execute(r'''
local calls = 0
function benchDiagLine(n)
  local name = 'Hatzenbach S-Curves'
  for i = 1, n do
    local line = string.format('[Node %03d] AI %d -> %s | Spd: %5.1f km/h | Agg: %.2f | TF: %.2f | Fric: %.2f | Kv: %.2f',
      i % 1039, 6, name, 210.4, 1.2, 1.9, 0.97, 0.56)
    calls = calls + #line
  end
  return n
end
''')
    line = bench(lambda: lua.globals().benchDiagLine(20000), 3)
    lap_lines = 1039 * 6
    print(f"mission   governor node log line  {line * 1e3:7.4f} ms/line   (1 lap, 6 cars: {line * lap_lines * 1e3:6.1f} ms, now 0)")
    return roster


def bench_telemetry():
    lua = lua_env()
    lua.execute(f'TELEMETRY = dofile({str(TELEMETRY)!r})')
    lua.execute(r'''
local nodes = missionNodes()
local path = {}
for i = 1, #nodes do path[i] = {nodes[i].pos.x, nodes[i].pos.y, nodes[i].pos.z} end
local sectors = {}
for i = 1, SECTORS do sectors[i] = {from = (i-1)*1000, to = i*1000, name = 'S' .. i} end
assert(TELEMETRY.start({runId = 'bench', sampleHz = 25, outputRoot = 'bench',
  nodes = path, sectors = sectors}), 'telemetry start failed')
function benchSample(n)
  for i = 1, n do TELEMETRY.onPhysicsStep(1/60) end
  return n
end
function benchGfx(n)
  for i = 1, n do TELEMETRY.updateGFX(1/60) end
  return n
end
''')
    sample = bench(lambda: lua.globals().benchSample(3000), 5)
    errors = lua.globals().BENCH_ERRORS
    if errors and len(errors):
        raise SystemExit(f'telemetry sampler failed: {errors[1]}')
    gfx = bench(lambda: lua.globals().benchGfx(3000), 5)
    print(f"telemetry sample()              {sample * 1e3:7.4f} ms/call   ({VEHICLES} cars @25Hz: {sample * 25 * VEHICLES * 1e3:6.2f} ms/s, production capture off: 0.00)")
    print(f"telemetry updateGFX()           {gfx * 1e3:7.4f} ms/call   ({VEHICLES} cars @25Hz cap: {gfx * 25 * VEHICLES * 1e3:6.2f} ms/s, was 60fps: {gfx * 60 * VEHICLES * 1e3:6.2f})")
    return sample, gfx


def bench_racecontrol():
    lua = lua_env()
    lua.execute(f'RC = dofile({str(RACECONTROL)!r})')
    lua.execute(r'''
local trace = {}
for i = 1, 880 do trace[i] = {f = i / 880, t = 440 * i / 880} end
local function vehicle(id, pos)
  return {id = id, isPlayer = id == 5, aiControlled = id ~= 5, position = pos,
    lap = 2, lapFrac = 0.31, lastNode = 400 + id, lastLap = 441.2, bestLap = 440.9,
    bestLapNo = 2, gapToLeader = pos * 1.4, interval = 1.4, speed = 210, status = 'racing',
    sectors = {150.1, 146.2}, sectorBest = {149.8, 146.0}, lastSectors = {150.1, 146.2},
    sectorCrossing = {lap = 2, sector = 1, time = 150.1, at = 150}, lapElapsed = 139,
    totalTime = nil, carNumber = tostring(id), driverName = 'Driver ' .. id,
    referenceTrace = id == 5 and trace or nil, referenceLapTime = id == 5 and 440.9 or nil,
    referenceLapNo = id == 5 and 2 or nil}
end
local vehicles = {}
for i = 1, 6 do vehicles[i] = vehicle(4 + i, i) end
local state = {vehicles = vehicles, totalLaps = 5, raceTime = 281.4, state = 'racing',
  raceActive = true, cars = 6, sectorCount = 3, sectorFracs = {0, 1/3, 2/3},
  focusedVehicleId = 5, sectorCrossing = nil}
local script = {getRaceState = function() return state end, aiVehIds = {6,7,8,9,10}}
gameplay_missions_missionManager = {getForegroundMissionId = function()
  return 'gheo_nordschleife_2026/aiRace/001-Scintilla' end}
gameplay_missions_missions = {getMissionById = function()
  return {script = script, missionFolder = 'mission'} end}
guihooks = {trigger = function() end}
function benchPublish(n)
  for i = 1, n do RC.publish() end
  return n
end
''')
    publish = bench(lambda: lua.globals().benchPublish(400), 5)
    print(f"race control payload build      {publish * 1e3:7.4f} ms/call   (5 Hz now: {publish * 5 * 1e3:6.2f} ms/s, was 10 Hz: {publish * 10 * 1e3:6.2f})")
    return publish


def main():
    global VEHICLES
    parser = argparse.ArgumentParser()
    parser.add_argument('--repeat', type=int, default=3)
    parser.add_argument('--vehicles', type=int, default=VEHICLES,
                        help='grid size to measure (default %d)' % VEHICLES)
    args = parser.parse_args()
    VEHICLES = args.vehicles
    print(f"stub harness, {VEHICLES} cars, {NODES} pathnodes; median of {args.repeat} batches")
    bench_mission()
    bench_telemetry()
    bench_racecontrol()


if __name__ == '__main__':
    main()
