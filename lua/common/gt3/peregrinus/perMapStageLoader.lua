-- perMapStageLoader.lua
-- Peregrinus Racing. Per-driver, per-map stage data loader
--
-- This work is free to use, modify, and redistribute, provided that:
--   * attribution is given to the original author;
--   * this notice is retained in full;
--   * any redistribution follows the licensing terms of the game (BeamNG.drive)
--     and of any BeamNG content it depends on.
--
-- The software is provided "as is", without warranty of any kind.

local driverUtils = require("gt3/peregrinus/driverUtils")

local driverCache = {}
local dnaOnlyCache = {}

local driverToSponsor = nil

local function loadAllSponsorManifests()
    local merged = {}

    local manifestDir = "lua/vehicle/pereTables/sponsorManifests/"
    local files = FS:findFiles(manifestDir, "*.lua", -1, false, false) or {}

    local loadedCount = 0
    for _, filePath in ipairs(files) do
        local key = filePath:match("([^/]+)%.lua$")
        if key then
            local ok, manifest = pcall(require, "vehicle.pereTables.sponsorManifests." .. key)
            if ok and type(manifest) == "table" and type(manifest.drivers) == "table" then
                local sponsorKey = manifest.sponsorKey or key
                for driverKey, _ in pairs(manifest.drivers) do
                    merged[driverKey] = sponsorKey
                    merged[driverKey:lower()] = sponsorKey
                end
                loadedCount = loadedCount + 1
            else
                log('W', 'perMapStageLoader',
                    'Invalid sponsor manifest at ' .. tostring(filePath))
            end
        end
    end

    local driverCount = 0
    for _ in pairs(merged) do driverCount = driverCount + 1 end

    log('I', 'perMapStageLoader',
        'Loaded ' .. loadedCount .. ' sponsor manifest(s), covering ' ..
        driverCount .. ' driver key(s)')

    return merged
end

local function getSponsorDirForDriver(driverKey)
    if not driverToSponsor then
        driverToSponsor = loadAllSponsorManifests()
    end
    return driverToSponsor[driverKey] or driverToSponsor[(driverKey or ""):lower()]
end

local function _validateSponsor(data, key, sponsorDir)
    if data and data.sponsor then
        local declared = data.sponsor:lower():gsub(" (%l)", function(c) return c:upper() end)
        if declared ~= sponsorDir then
            log('W', 'perMapStageLoader',
                'Sponsor mismatch for ' .. key ..
                ': manifest says "' .. sponsorDir ..
                '" but file says "' .. tostring(data.sponsor) .. '"')
        end
    end
end

local function _resolveDriverKey(driver_name)
    if not driver_name or driver_name == "" or driver_name == "Unknown" or driver_name == "Default Driver" then
        return nil
    end
    local key = driverUtils.getModuleKey(driver_name)
    if not key or key == "" or key == "unknown" then
        return nil
    end
    return key
end

local function loadDriverForMap(driver_name, map_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil end
    if not map_name or map_name == "" then return nil end

    local perDriver = driverCache[key]
    if perDriver and perDriver[map_name] then
        return perDriver[map_name]
    end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then
        log('W', 'perMapStageLoader',
            'No sponsor manifest entry for driver key: ' .. tostring(key))
        return nil
    end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir .. "." .. map_name .. "." .. key
    local ok, data = pcall(require, modulePath)
    if ok and data then
        _validateSponsor(data, key, sponsorDir)
        driverCache[key] = driverCache[key] or {}
        driverCache[key][map_name] = data
        return data
    end

    return nil
end

local function loadDriverDna(driver_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil end

    if dnaOnlyCache[key] then return dnaOnlyCache[key] end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir .. "._DNA." .. key
    local ok, data = pcall(require, modulePath)
    if ok and data then
        _validateSponsor(data, key, sponsorDir)
        dnaOnlyCache[key] = data
        return data
    end

    return nil
end

local function getDriverData(driver_name, map_name, track_name, config, weather, checkpoint)
    local driverData = loadDriverForMap(driver_name, map_name)
    if not driverData then return nil end

    local trackData = driverData[track_name]
    if not trackData then return nil end

    local configData = config and trackData[config]

    if not configData and config then
        local cleanSuffix = config:match("[-_](.+)$") or config
        for tableKey, data in pairs(trackData) do
            if tableKey:find(cleanSuffix, 1, true) then
                configData = data
                break
            end
        end
    end

    if not configData then return nil end

    local weatherData = (weather and configData[weather])
       or configData["optimal"]
       or configData["compromised"]
       or configData["wet"]
       or configData["hazardous"]

    if not weatherData then return nil end

    local entry = weatherData[checkpoint]
    if not entry then return nil end

    if driverData.sponsor     then entry.sponsor     = driverData.sponsor end
    if driverData.countryCode then entry.countryCode = driverData.countryCode end

    return entry
end

local function getDriverCountryCode(driver_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir .. "._DNA." .. key
    local ok, data = pcall(require, modulePath)
    if ok and type(data) == "table" then
        return data.countryCode
    end
    return nil
end

local function getDriverCountryName(driver_name, map_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    if map_name and map_name ~= "" then
        local mapPath = "vehicle.pereTables.perDriver." .. sponsorDir
                        .. "." .. map_name .. "." .. key
        local ok, data = pcall(require, mapPath)
        if ok and type(data) == "table" and data.countryName then
            return data.countryName
        end
    end

    local dnaPath = "vehicle.pereTables.perDriver." .. sponsorDir .. "._DNA." .. key
    local ok, data = pcall(require, dnaPath)
    if ok and type(data) == "table" then
        return data.countryName
    end
    return nil
end

local function getDriverSunSign(driver_name, map_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    if map_name and map_name ~= "" then
        local mapPath = "vehicle.pereTables.perDriver." .. sponsorDir
                        .. "." .. map_name .. "." .. key
        local ok, data = pcall(require, mapPath)
        if ok and type(data) == "table" and data.sunSign then
            return data.sunSign
        end
    end

    local dnaPath = "vehicle.pereTables.perDriver." .. sponsorDir .. "._DNA." .. key
    local ok, data = pcall(require, dnaPath)
    if ok and type(data) == "table" then
        return data.sunSign
    end
    return nil
end

local function getDriverPreferredWeather(driver_name, map_name, track_name, config)
    local key = _resolveDriverKey(driver_name)
    if not key or not map_name or not track_name or not config then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir
                       .. "." .. map_name .. "." .. key
    local ok, data = pcall(require, modulePath)
    if not ok or type(data) ~= "table" then return nil end

    local trackData = data[track_name]
    if not trackData then return nil end

    local configData = trackData[config]
    if not configData then
        local cleanSuffix = config:match("[-_](.+)$") or config
        for tableKey, entry in pairs(trackData) do
            if type(entry) == "table" and tableKey:find(cleanSuffix, 1, true) then
                configData = entry
                break
            end
        end
    end
    if not configData or type(configData) ~= "table" then return nil end

    return configData.preferredWeather
end

local function getDriverSessionCount(driver_name, map_name, track_name, config)
    local key = _resolveDriverKey(driver_name)
    if not key or not map_name or not track_name or not config then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir
                       .. "." .. map_name .. "." .. key
    local ok, data = pcall(require, modulePath)
    if not ok or type(data) ~= "table" then return nil end

    local trackData = data[track_name]
    if not trackData then return nil end

    local configData = trackData[config]
    if not configData then
        local cleanSuffix = config:match("[-_](.+)$") or config
        for tableKey, entry in pairs(trackData) do
            if type(entry) == "table" and tableKey:find(cleanSuffix, 1, true) then
                configData = entry
                break
            end
        end
    end
    if not configData or type(configData) ~= "table" then return nil end

    return configData.sessionCount
end

local function getDriverPersonalBest(driver_name, map_name, track_name, config)
    local key = _resolveDriverKey(driver_name)
    if not key or not map_name or not track_name or not config then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir .. "." .. map_name .. "." .. key
    local ok, data = pcall(require, modulePath)
    if not ok or type(data) ~= "table" then return nil end

    local trackData = data[track_name]
    if not trackData then return nil end

    local configData = trackData[config]
    
    if not configData then
        local cleanSuffix = config:match("[-_](.+)$") or config
        for tableKey, entry in pairs(trackData) do
            if type(entry) == "table" and tableKey:find(cleanSuffix, 1, true) then
                configData = entry
                break
            end
        end
    end
    if not configData or type(configData) ~= "table" then return nil end

    return configData.personalBest
end

local function getDriverFinishedCount(driver_name, map_name, track_name, config)
    local key = _resolveDriverKey(driver_name)
    if not key or not map_name or not track_name or not config then return nil end

    local sponsorDir = getSponsorDirForDriver(key)
    if not sponsorDir then return nil end

    local modulePath = "vehicle.pereTables.perDriver." .. sponsorDir
                       .. "." .. map_name .. "." .. key
    local ok, data = pcall(require, modulePath)
    if not ok or type(data) ~= "table" then return nil end

    local trackData = data[track_name]
    if not trackData then return nil end

    local configData = trackData[config]
    if not configData then
        local cleanSuffix = config:match("[-_](.+)$") or config
        for tableKey, entry in pairs(trackData) do
            if type(entry) == "table" and tableKey:find(cleanSuffix, 1, true) then
                configData = entry
                break
            end
        end
    end
    if not configData or type(configData) ~= "table" then return nil end

    return configData.finishedCount
end

local function getStartData(driver_name, map_name, track_name, config, weather)
    
    local specificStart = getDriverData(driver_name, map_name, track_name, config, weather, 0)
    if specificStart then return specificStart end

    local dnaData = loadDriverDna(driver_name)
    if dnaData and dnaData.dna then

        local out = {}
        for k, v in pairs(dnaData.dna) do out[k] = v end
        if dnaData.sponsor     then out.sponsor     = dnaData.sponsor end
        if dnaData.countryCode then out.countryCode = dnaData.countryCode end
        return out
    end

    return nil
end

local function getDriverVariance(driver_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil end
    local dnaData = loadDriverDna(driver_name)
    if dnaData then return dnaData.variance end
    return nil
end

local function getDriverBounds(driver_name)
    local key = _resolveDriverKey(driver_name)
    if not key then return nil, nil end
    local dnaData = loadDriverDna(driver_name)
    if dnaData then return dnaData.bounds, dnaData.weatherBounds end
    return nil, nil
end

local function getTeamKeyForDriver(driverKey)
    if not driverKey or driverKey == "" then return nil end

    local manifestDir = "lua/vehicle/pereTables/teamManifests/"
    local files = FS:findFiles(manifestDir, "*.lua", -1, false, false) or {}
    for _, filePath in ipairs(files) do
        local key = filePath:match("([^/]+)%.lua$")
        if key then
            local ok, manifest = pcall(require, "vehicle.pereTables.teamManifests." .. key)
            if ok and type(manifest) == "table" and type(manifest.drivers) == "table" then
                if manifest.drivers[driverKey] then
                    return manifest.teamKey or key
                end
            end
        end
    end
    return nil
end

return {
    getDriverData = getDriverData,
    getStartData = getStartData,
    getDriverCountryCode = getDriverCountryCode,
    getDriverCountryName = getDriverCountryName,
    getDriverSunSign = getDriverSunSign,
    getDriverPreferredWeather = getDriverPreferredWeather,
    getDriverPersonalBest = getDriverPersonalBest,
    getDriverSessionCount = getDriverSessionCount,
    getDriverFinishedCount = getDriverFinishedCount,
    getSponsorDirForDriver = getSponsorDirForDriver,
    getTeamKeyForDriver = getTeamKeyForDriver,
    getDriverVariance = getDriverVariance,
    getDriverBounds = getDriverBounds,
}