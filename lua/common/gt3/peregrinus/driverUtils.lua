-- driverUtils.lua
-- Peregrinus Racing. Driver identity, vehicle tracking, config parsing
--
-- This work is free to use, modify, and redistribute, provided that:
--   * attribution is given to the original author;
--   * this notice is retained in full;
--   * any redistribution follows the licensing terms of the game (BeamNG.drive)
--     and of any BeamNG content it depends on.
--
-- The software is provided "as is", without warranty of any kind.

local M = {}

local keyToDisplay = {
    ["daisyOBrien"]   = "Daisy O'Brien",
    ["daisy_obrien"]  = "Daisy O'Brien",
    ["daisyobrien"]   = "Daisy O'Brien",
}

local displayToKey = {
    ["Daisy O Brien"] = "daisyOBrien",
    ["Daisy O'Brien"] = "daisyOBrien",
    ["DaisyObrien"]   = "daisyOBrien",
    ["Daisy Obrien"]  = "daisyOBrien",
    ["Daisy_OBrien"]  = "daisyOBrien",
    ["daisy_obrien"]  = "daisyOBrien",
    ["daisyobrien"]   = "daisyOBrien",
    ["daisyOBrien"]   = "daisyOBrien"
}

function M.getModuleKey(name)
    if not name or name == "" then return nil end

    if displayToKey[name] then
        return displayToKey[name]
    end

    local cleaned = name:gsub("['’]", ""):gsub("[^%w%s_]", "")
    if cleaned == "" then
        cleaned = name:gsub("%s+", ""):gsub("['’]", "")
    end

    cleaned = cleaned:gsub("_", " ")

    local words = {}
    for w in cleaned:gmatch("%S+") do
        table.insert(words, w)
    end
    if #words == 0 then
        return name:gsub("%s+", "")
    end

    local parts = {}
    for i, w in ipairs(words) do
        if i == 1 then
            table.insert(parts, w:lower())
        else
            table.insert(parts, w:sub(1,1):upper() .. w:sub(2):lower())
        end
    end
    return table.concat(parts)
end

function M.getDisplayName(moduleKey)
    if not moduleKey or moduleKey == "" then return "Default Driver" end

    if keyToDisplay[moduleKey] then
        return keyToDisplay[moduleKey]
    end

    local normKey = M.getModuleKey(moduleKey)
    if normKey and keyToDisplay[normKey] then
        return keyToDisplay[normKey]
    end

    local clean = moduleKey:gsub("_", " ")
    local spaced = clean:gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2")

    local words = {}
    for w in spaced:gmatch("%S+") do
        table.insert(words, w:sub(1,1):upper() .. w:sub(2):lower())
    end
    return table.concat(words, " ")
end

function M.getFirstName(moduleKey)
    local displayName = M.getDisplayName(moduleKey)
    if not displayName or displayName == "" then return "" end

    local firstName = displayName:match("^(%S+)")
    return firstName or displayName
end

local vehicleDriverMap = {}
local vehicleStartPosMap = {}
local vehicleIdentityMap = {}   
local vehicleOdometerMap = {}   

local function computeVehicleIdentity(vehID)
    local vehData = core_vehicle_manager and core_vehicle_manager.getVehicleData(vehID)
    if vehData then
        if vehData.spawnHash    and vehData.spawnHash    ~= "" then
            return "sh:"  .. tostring(vehData.spawnHash)
        end
        if vehData.persistentId and vehData.persistentId ~= "" then
            return "pid:" .. tostring(vehData.persistentId)
        end
        if vehData.config then
            local m = vehData.config.model or ""
            local c = vehData.config.partConfigFilename or ""
            return "cfg:" .. m .. "|" .. c
        end
    end
    return nil
end

local function readOdometer(vehID)
    if not be or not be.getObjectByID then return nil end
    local veh = be:getObjectByID(vehID)
    if not veh then return nil end
    local ok, val = pcall(function() return veh:getOdometer() end)
    if ok and type(val) == "number" then return val end
    if type(veh.odometer) == "number" then return veh.odometer end
    return nil
end

function M.setDriverForVehicle(vehID, driverName)
    if vehID and driverName and driverName ~= "" and driverName ~= "Unknown" then
        local displayName = M.getDisplayName(driverName)
        vehicleDriverMap[vehID] = displayName
        vehicleIdentityMap[vehID] = computeVehicleIdentity(vehID)
        vehicleOdometerMap[vehID] = readOdometer(vehID) or 0
    end
end

function M.getDriverForVehicle(vehID)
    if not vehicleDriverMap[vehID] then return nil end

    local cachedId  = vehicleIdentityMap[vehID]
    local currentId = computeVehicleIdentity(vehID)
    if cachedId and currentId and cachedId ~= currentId then
        M.clearVehicle(vehID)
        return nil
    end

    local cachedOdo  = vehicleOdometerMap[vehID]
    local currentOdo = readOdometer(vehID)
    if cachedOdo and currentOdo and currentOdo < cachedOdo - 1.0 then
        M.clearVehicle(vehID)
        return nil
    end

    return vehicleDriverMap[vehID]
end

function M.setVehicleStartPos(vehID, startPosName)
    if vehID and startPosName and startPosName ~= "" then
        vehicleStartPosMap[vehID] = startPosName
    end
end

function M.getVehicleStartPos(vehID)
    return vehicleStartPosMap[vehID] or "soloStart"
end

function M.getDriverKeyFromSlot(trackName, startPosName)
    if not trackName or trackName == "" or not startPosName or startPosName == "" then
        return nil
    end
    local obj = scenetree and scenetree.findObject(trackName .. "_driverName_" .. startPosName)
    if obj and obj.internalName and obj.internalName ~= "" then
        return obj.internalName
    end
    return nil
end

function M.clearVehicle(vehID)
    if vehID then
        vehicleDriverMap[vehID] = nil
        vehicleStartPosMap[vehID] = nil
        vehicleIdentityMap[vehID] = nil
        vehicleOdometerMap[vehID] = nil
    end
end

local playerVehicles = {}

function M.setVehicleAsPlayer(vehID, isPlayer)
    if vehID then
        playerVehicles[vehID] = isPlayer
    end
end

function M.isVehiclePlayer(vehID)
    if not vehID then return false end
    return playerVehicles[vehID] == true
end

function M.cleanVehicleConfig(rawPath, modelName, driverKey)
    if not rawPath or rawPath == "" then
        local def = "default"
        return def, (modelName and (modelName .. "-" .. def) or def), def, (modelName or "unknown")
    end

    local rawBase = rawPath:match("([^/]+)%.pc$") or rawPath:gsub("%.pc$", "")
    local model = modelName or "unknown"
    local rawModelConfig = model .. "-" .. rawBase

    if driverKey and driverKey ~= "" and driverKey ~= "Unknown" and driverKey ~= "Player" then
        local cleanDriver = M.getModuleKey(driverKey) or driverKey
        local s, e = rawBase:lower():find(cleanDriver:lower(), 1, true)
        if e and e < #rawBase then
            local rest = rawBase:sub(e + 1):gsub("^[-_]+", "")
            if rest ~= "" then
                return rest, model .. "-" .. rest, rawBase, model
            end
        end
    end

    local markerEnd
    for _, marker in ipairs({ "_racer_", "_tester_" }) do
        local s = rawBase:lower():find(marker, 1, true)
        while s do
            markerEnd = s + #marker - 1
            s = rawBase:lower():find(marker, s + 1, true)
        end
    end

    if markerEnd then
        local rest = rawBase:sub(markerEnd + 1)
        local underscoreIdx = rest:find("_", 1, true)
        if underscoreIdx and underscoreIdx < #rest then
            local variant = rest:sub(underscoreIdx + 1)
            if variant ~= "" then
                return variant, model .. "-" .. variant, rawBase, model
            end
        end
    end

    return rawBase, rawModelConfig, rawBase, model
end

return M