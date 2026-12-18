-- The garage bay door. One owner for the shutter's pose and its state: the
-- start cover, the cockpit and the launch do not know the door exists.
--
-- The door is fitted to the map's own pit doorway (a 5.4 m opening, 3.84 m to
-- the canopy, no header above it), so the shutter rolls up instead of rising
-- as one panel: every slat climbs to the top slat's rest height and stacks
-- there, inside the canopy edge. Nothing stands above the map roof.
--
-- The slats use their own shape (art/shapes/gt3/bay_slat.dae) so the module
-- can find them by shape; a prefab does not save object names.
--
-- setAll keeps each slat's rest x and y and moves z only, so the rest poses
-- must not be coplanar. deco_bay_v2.prefab steps every slat 5 mm
-- further back along the door's normal than the slat below it, which makes the
-- open stack a shallow wedge and stops the slats z-fighting. Keep that step.
--
-- Invariant: the doorway plane must be at or behind launchSteerAt minus the
-- car's rear overhang (6.5 - 2.355 = 4.145 m). The map doorway is 2.85 m
-- ahead, the rear face crosses at 5.20 m, 1.30 m before the turn. Keep this
-- budget beside launchSteerAt: moving either the turn or the bay must move the
-- other.
local M = {}

local DOOR_SHAPE = 'bay_slat.dae'
local OPEN_TIME = 0.75    -- seconds for the roll-up

-- The props' material file must be loaded before the shapes are imported.
-- The base game already owns /art/shapes/gt3/main.materials.json (bay_white),
-- so the bay uses a unique file name and loads it here. A shape imported
-- without its material keeps the fallback for the whole session.
local MATERIAL_FILE = '/art/shapes/gt3/scintillagt3races_bay.materials.json'
local function loadMaterials()
  if type(loadJsonMaterialsFile) == 'function' then
    pcall(loadJsonMaterialsFile, MATERIAL_FILE)
  end
end

local doors, rests = {}, {}
local t, state, missLogged = 0, 'closed', false
local group, groupPath
local topZ, panelHeight

-- A handle from a deleted prefab must not count as bound: after a mission
-- restart the old TSStatic is gone and its setPosition silently does nothing.
local function alive(obj)
  if not obj then return false end
  local ok, id = pcall(obj.getID, obj)
  if not ok or id == nil then return true end
  if scenetree and scenetree.findObjectById then
    local ok2, found = pcall(scenetree.findObjectById, id)
    return ok2 and found ~= nil
  end
  return true
end

-- Every slat of the shutter shares one shape. A partial set (a slat deleted
-- by an edit) still binds; the group moves as far as it exists.
local function findDoors()
  local found = {}
  if not (scenetree and scenetree.findClassObjects) then return found end
  for _, entry in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
    local obj = entry
    if type(entry) == 'string' then
      obj = scenetree.findObject and scenetree.findObject(entry)
    end
    if obj then
      local ok, shape = pcall(obj.getField, obj, 'shapeName', 0)
      if ok and type(shape) == 'string' and shape:find(DOOR_SHAPE, 1, true) then
        found[#found + 1] = obj
      end
    end
  end
  return found
end

-- The top slat's rest height is the roll-up target: all slats stack there, so
-- the shutter never stands above the doorway head.
local function measure()
  local low, high = math.huge, -math.huge
  for _, rest in ipairs(rests) do
    low = math.min(low, rest.z)
    high = math.max(high, rest.z)
  end
  topZ = high
  panelHeight = high - low
end

-- k is 0 (closed, every slat at its rest) to 1 (open, every slat at the top).
local function setAll(k)
  local moved = true
  for index, obj in ipairs(doors) do
    local rest = rests[index]
    local target = rest.z + (topZ - rest.z) * k
    local ok, refused = pcall(obj.setPosition, obj, vec3(rest.x, rest.y, target))
    if not ok or refused == false then
      -- TSStatic instances authored as non-dynamic reject setPosition. The
      -- prefab marks the shutter slats dynamic; keep a transform fallback for
      -- builds that expose setTransform but not the convenience setter.
      local transformed = false
      if obj.setTransform then
        transformed = pcall(function()
          obj:setTransform(vec3(rest.x, rest.y, target), obj:getRotation())
        end)
      end
      if not transformed then moved = false end
    end
  end
  return moved
end

-- Called on every GARAGE_WARMUP tick: the prefab spawn is not guaranteed to be
-- in the scene on the first tick, so a miss is retried until the object is
-- found or the phase leaves the garage. A shutter left open by an earlier run
-- is closed to the captured rest pose here, before the card shows the car.
function M.bind()
  if #doors > 0 then
    local allAlive = true
    for _, obj in ipairs(doors) do
      if not alive(obj) then allAlive = false; break end
    end
    if allAlive then
      if state ~= 'closed' then
        t, state = 0, 'closed'
        setAll(0)
      end
      return true
    end
  end
  doors, rests = {}, {}
  for _, obj in ipairs(findDoors()) do
    local ok, position = pcall(obj.getPosition, obj)
    if ok and position then
      doors[#doors + 1] = obj
      rests[#rests + 1] = position
    end
  end
  measure()
  if #doors == 0 then
    if not missLogged then
      missLogged = true
      log('W', '', 'gt3 bay door not found (bay prefab missing or not loaded)')
    end
    return false
  end
  state, t = 'closed', 0
  return true
end

function M.lift()
  if not M.bind() then return false end
  state, t = 'opening', 0
  return true
end

function M.update(dt)
  if state ~= 'opening' then return end
  t = math.min(OPEN_TIME, t + (dt or 0))
  local k = t / OPEN_TIME
  if not setAll(k) then
    -- The build refuses a move: no animation, but never a stuck state.
    state, t = 'open', OPEN_TIME
    log('W', '', 'gt3 bay door: setPosition refused, shutter not animated')
    return
  end
  if t >= OPEN_TIME then state = 'open' end
end

function M.lower()
  if #doors == 0 then M.bind() end
  if #doors == 0 then return end
  setAll(0)
  state, t = 'closed', 0
end

function M.status()
  return { found = #doors > 0, state = state, t = t, open = state == 'open',
    rest = rests[1], count = #doors, top = topZ, span = panelHeight }
end

-- The bay is spawned by the garage, not by the aiRace mission flow: the flow's
-- prefab node does not run before the garage in this mission (checked live on
-- a real mission start), so the session owns the prefab. One group, reused if
-- it is still in the scene, deleted when the mission stops. The authored rest
-- pose is captured at spawn, before any lift.
function M.ensure(path)
  loadMaterials()
  if group and alive(group) then
    if groupPath == path then
      if M.bind() then M.lower() end
      return true
    end
    -- A live group from another prefab path can hold the old shapes and their
    -- fallback materials. Delete it so this path imports with the loaded set.
    M.despawn()
  end
  group = nil
  if not (spawnPrefab and path) then return false end
  -- The loader refuses a name that a deleted prefab still holds, so every
  -- spawn gets a fresh name; the module keeps the group handle.
  M.spawnSerial = (M.spawnSerial or 0) + 1
  local name = 'gt3_bay_' .. tostring(os.time()) .. '_' .. tostring(M.spawnSerial)
  local ok, g = pcall(spawnPrefab, name, path, '0 0 0', '0 0 1 0', '1 1 1', true)
  if ok and g then
    group, groupPath = g, path
    doors, rests, t, state, missLogged = {}, {}, 0, 'closed', false
    M.bind()
    return true
  end
  if not missLogged then
    missLogged = true
    log('W', '', 'gt3 bay prefab could not be spawned: ' .. tostring(path))
  end
  return false
end

function M.despawn()
  for _, obj in ipairs(doors) do pcall(function() obj:delete() end) end
  if group then pcall(function() group:delete() end) end
  group, groupPath, doors, rests, t, state, topZ, panelHeight = nil, nil, {}, {}, 0, 'closed', nil, nil
end

-- For a garage reload and for the tests. The rest pose is captured again at
-- the next spawn, before any lift.
function M.reset()
  doors, rests, t, state, missLogged, topZ, panelHeight = {}, {}, 0, 'closed', false, nil, nil
end

return M
