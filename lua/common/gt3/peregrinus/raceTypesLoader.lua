-- raceTypesLoader.lua
-- Peregrinus Racing. Merges every lua/vehicle/pereTables/raceTypes/<creator>.lua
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

local raceTypes = {}
local manifestDir = "lua/vehicle/pereTables/raceTypes/"
local files = FS:findFiles(manifestDir, "*.lua", -1, false, false) or {}

local loaded = 0
for _, filePath in ipairs(files) do
    local key = filePath:match("([^/]+)%.lua$")
    if key then
        local ok, data = pcall(require, "vehicle.pereTables.raceTypes." .. key)
        if ok and type(data) == "table" then
            for map_name, tracks in pairs(data) do
                raceTypes[map_name] = raceTypes[map_name] or {}
                for track_name, entry in pairs(tracks) do
                    raceTypes[map_name][track_name] = entry
                end
            end
            loaded = loaded + 1
        else
            log('W', 'raceTypesLoader', 'Invalid partial: ' .. tostring(filePath))
        end
    end
end

log('I', 'raceTypesLoader', 'Merged ' .. loaded .. ' raceTypes partial(s)')

function M.getEntry(mapName, trackName)
    if raceTypes[mapName] and raceTypes[mapName][trackName] then
        return raceTypes[mapName][trackName]
    end
    return nil
end

function M.getTypes(mapName, trackName)
    local entry = M.getEntry(mapName, trackName)
    return entry and entry.raceTypes or nil
end

return M