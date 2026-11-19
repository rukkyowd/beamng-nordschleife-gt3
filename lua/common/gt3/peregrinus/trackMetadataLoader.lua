-- trackMetadataLoader.lua
-- Peregrinus Racing. Merges every lua/vehicle/pereTables/trackMetadata/<creator>.lua
-- partial into one table keyed by map_name -> track_name.
--
-- This work is free to use, modify, and redistribute, provided that:
--   * attribution is given to the original author;
--   * this notice is retained in full;
--   * any redistribution follows the licensing terms of the game (BeamNG.drive)
--     and of any BeamNG content it depends on.
--
-- The software is provided "as is", without warranty of any kind.

local M = {}

local manifestDir = "lua/vehicle/pereTables/trackMetadata/"
local files = FS:findFiles(manifestDir, "*.lua", -1, false, false) or {}

local loaded = 0
for _, filePath in ipairs(files) do
    if not filePath:find("trackTrajectories/") then
        local key = filePath:match("([^/]+)%.lua$")
        if key then
            local ok, data = pcall(require, "vehicle.pereTables.trackMetadata." .. key)
            if ok and type(data) == "table" then
                for map_name, tracks in pairs(data) do
                    M[map_name] = M[map_name] or {}
                    for track_name, entry in pairs(tracks) do

                        local existing = M[map_name][track_name]
                        if type(existing) == "table" then
                            for k, v in pairs(entry) do
                                existing[k] = v
                            end
                        else
                            M[map_name][track_name] = entry
                        end
                    end
                end
                loaded = loaded + 1
            else
                log('W', 'trackMetadataLoader', 'Invalid partial: ' .. tostring(filePath))
            end
        end
    end
end

log('I', 'trackMetadataLoader', 'Merged ' .. loaded .. ' trackMetadata partial(s)')

return M