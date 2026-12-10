-- Read-only: fit the pit doorway edge by edge around the GP pit spawn.
local spawn = assert(scenetree.findObject('SpawnSphere_Pits'), 'no SpawnSphere_Pits')
local origin = spawn:getPosition()
local f = vec3(0.708531141, -0.705679536, 0)
local r = vec3(-0.705679536, -0.708531141, 0)
local out = { spawn = { origin.x, origin.y, origin.z }, rows = {}, columns = {}, floor = 0 }
local function shapeOf(hit)
  local ok, shape = pcall(function() return hit.obj and hit.obj:getField('shapeName', 0) end)
  return ok and shape or nil
end
local function scan(latFrom, latTo, step)
  local row = { points = {} }
  for lat = latFrom, latTo, step do
    local from = origin + f * 0.4 + r * lat + vec3(0, 0, 1.4)
    local hit = castRay(from, from + f * 8, true, false)
    row.points[#row.points + 1] = { lat = lat, d = hit and hit.dist or 0,
      z = hit and hit.pt.z or 0, shape = hit and shapeOf(hit) or nil }
  end
  out.rows[#out.rows + 1] = row
end
scan(-4.4, -2.6, 0.1)
scan(1.6, 3.9, 0.1)
for _, ahead in ipairs({ 2.4, 2.7, 3.0, 3.3, 3.6 }) do
  for _, lat in ipairs({ -1.5, -0.5, 0.5, 1.5 }) do
    local from = origin + f * ahead + r * lat + vec3(0, 0, 0.2)
    local hit = castRay(from, from + vec3(0, 0, 8), true, false)
    out.columns[#out.columns + 1] = { ahead = ahead, lat = lat,
      z = hit and hit.pt.z or 0, shape = hit and shapeOf(hit) or nil }
  end
end
local down = castRay(origin + vec3(0, 0, 1), origin - vec3(0, 0, 2), true, false)
out.floor = down and down.pt.z or 0
return jsonEncode(out)
