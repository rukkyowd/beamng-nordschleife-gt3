-- Live check of the fitted shutter: spawn at the pit, capture the rest pose,
-- roll it up, read the slat band, then remove the test prefab.
local path = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/deco_bay_v2.prefab'
local old = scenetree.findObject('gt3_bay')
if old then pcall(function() old:deleteAllObjects(); old:delete() end) end
package.loaded['gt3/bayDoor'] = nil
local bd = require('gt3/bayDoor')
bd.reset()
local spawned = bd.ensure(path)
local function band()
  local low, high, count = math.huge, -math.huge, 0
  for _, entry in ipairs(scenetree.findClassObjects('TSStatic') or {}) do
    local obj = type(entry) == 'string' and scenetree.findObject(entry) or entry
    if obj then
      local ok, shape = pcall(obj.getField, obj, 'shapeName', 0)
      if ok and type(shape) == 'string' and shape:find('bay_slat.dae', 1, true) then
        local p = obj:getPosition()
        low, high, count = math.min(low, p.z), math.max(high, p.z), count + 1
      end
    end
  end
  return { low = low, high = high, count = count }
end
local rest = band()
local status = bd.status()
bd.lift()
bd.update(.75)
local open = band()
local openStatus = bd.status()
bd.lower()
local closed = band()
local result = { spawned = spawned, rest = rest, status = status,
  open = open, openStatus = openStatus, closed = closed }
local group = scenetree.findObject('gt3_bay')
if group then pcall(function() group:deleteAllObjects(); group:delete() end) end
return jsonEncode(result)
