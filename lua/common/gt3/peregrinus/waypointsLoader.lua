-- waypointsLoader.lua
-- Peregrinus Racing. Merges every lua/vehicle/pereTables/waypoints/<creator>.lua
-- partial into one lookup keyed by map_name -> track_name.
--
-- This work is free to use, modify, and redistribute, provided that:
--   * attribution is given to the original author;
--   * this notice is retained in full;
--   * any redistribution follows the licensing terms of the game (BeamNG.drive)
--     and of any BeamNG content it depends on.
--
-- The software is provided "as is", without warranty of any kind.

local M = {}

local waypoints = {}
local manifestDir = "lua/vehicle/pereTables/waypoints/"
local files = FS:findFiles(manifestDir, "*.lua", -1, false, false) or {}

local loaded = 0
for _, filePath in ipairs(files) do
    local key = filePath:match("([^/]+)%.lua$")
    if key then
        local ok, data = pcall(require, "vehicle.pereTables.waypoints." .. key)
        if ok and type(data) == "table" then
            for map_name, tracks in pairs(data) do
                waypoints[map_name] = waypoints[map_name] or {}
                for track_name, wp_list in pairs(tracks) do
                    waypoints[map_name][track_name] = wp_list
                end
            end
            loaded = loaded + 1
        else
            log('W', 'waypointsLoader', 'Invalid partial: ' .. tostring(filePath))
        end
    end
end

log('I', 'waypointsLoader', 'Merged ' .. loaded .. ' waypoints partial(s)')

function M.getList(mapName, trackName)
    if waypoints[mapName] and waypoints[mapName][trackName] then
        return waypoints[mapName][trackName]
    end
    return nil
end

return M