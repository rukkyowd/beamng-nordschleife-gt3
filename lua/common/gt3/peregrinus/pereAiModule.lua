-- pereAiModule.lua
-- Peregrinus Racing. AI hooks: DNA features and racing strategy.
--
-- This work is free to use, modify, and redistribute, provided that:
--   * attribution is given to the original author;
--   * this notice is retained in full;
--   * any redistribution follows the licensing terms of the game (BeamNG.drive)
--     and of any BeamNG content it depends on.
--
-- The software is provided "as is", without warranty of any kind.

local pereCommon = require("gt3/peregrinus/pereCommon")
local csvlib
pcall(function() csvlib = require('csvlib') end)
local socket = require("socket")

local max  = math.max
local min  = math.min
local abs  = math.abs
local sqrt = math.sqrt

local M = {}

local function _countLines(path)
    local f = io.open(path, "r")
    if not f then return 0 end
    local n = 0
    for line in f:lines() do
        if line ~= "" then n = n + 1 end
    end
    f:close()
    return n
end

M.currentLogFile = nil

M.safetyDistance     = 0.5
M.lateralOffsetRange = 0.4
M.lateralOffsetScale = 0.3
M.shortestPathBias   = 0.7

M.state = {
    currentLateralOffset = 0,
    targetLateralOffset  = 0,
    prevTargetLength     = 20,
    csvFile = nil,
    aiEnhancementChecked = false,   
}

M.state.raceMode = 'off'

local function planEgoXnorm(plan) return plan.egoXnormOnSeg or plan.aiXnormOnSeg or 0 end

function M.getSlipMultiplier(driveStyle, stageClass)
    local slipMultiplier = 1
    if driveStyle == 'offRoad' then
        slipMultiplier = 0.25
        if stageClass then
            if stageClass == 1 then slipMultiplier = 0.90
            elseif stageClass == 2 or stageClass == 3 then slipMultiplier = 0.50
            elseif stageClass == 4 then slipMultiplier = 0.25
            end
        end
    end
    return slipMultiplier
end

local function calculateCurvature(pos1, pos2, pos3)
    local vec1  = pos2 - pos1
    local vec2  = pos3 - pos2
    local cross = vec1:cross(vec2)
    return cross:length() / (vec1:length() * vec2:length() + 1e-30)
end

local function getCurvatureFactor(curvature)
    local straightThreshold = 0.05
    local moderateThreshold = 0.2
    local factor
    if curvature < straightThreshold then factor = 1.0
    elseif curvature < moderateThreshold then factor = 1 / (1 + curvature * 5)
    else factor = 1 / (1 + curvature * 20)
    end
    return max(0.5, min(1, factor))
end

function M.calculateDynamicTargetLength(baseTargetLength, plan, trafficTable, ai, dt, parameters)
    local trafficDensity = #trafficTable
    local speedFactor    = max(1.0, min(ai.speed / 30, 2))
    local trafficFactor  = 1 - (max(0, min(trafficDensity, 5)) * 0.1)

    local targetLength = baseTargetLength * speedFactor * trafficFactor
    targetLength = max(0.5, min(targetLength, 80))

    if M.state.raceMode == 'on' then
        targetLength = max(targetLength, 5)
    end

    if plan.planCount >= 3 then
        local xnorm = max(0, min(planEgoXnorm(plan), 1))
        local remainingDistanceCurrentSeg = plan[1].length * (1 - xnorm)
        local weightedNextSegLength       = plan[2].length * xnorm

        local curvatureCurrent = calculateCurvature(plan[1].pos, plan[2].pos, plan[3].pos)
        local nextPos          = plan[4] and plan[4].pos or plan[3].pos
        local curvatureNext    = calculateCurvature(plan[2].pos, plan[3].pos, nextPos)

        local effectiveCurvature = max(curvatureCurrent, curvatureNext)

        if effectiveCurvature > 0.038 then
            local visionFactor  = parameters.lookAheadKv or 0.5
            local maxCornerDist = sqrt((288 * visionFactor) / effectiveCurvature)
            targetLength = min(targetLength, maxCornerDist)
        end

        remainingDistanceCurrentSeg = remainingDistanceCurrentSeg * getCurvatureFactor(curvatureCurrent)
        weightedNextSegLength       = weightedNextSegLength       * getCurvatureFactor(curvatureNext)

        local segmentScale     = max(0, min(1, ai.speed / 6))
        local segmentLookahead = max(remainingDistanceCurrentSeg, weightedNextSegLength) * segmentScale

        targetLength = max(targetLength, segmentLookahead) + 1.0

        M.state.prevTargetLength = M.state.prevTargetLength or targetLength
        local maxChange = 30 * dt
        if targetLength < M.state.prevTargetLength then
            targetLength = max(targetLength, M.state.prevTargetLength - maxChange)
        elseif targetLength > M.state.prevTargetLength then
            targetLength = min(targetLength, M.state.prevTargetLength + (maxChange * 2))
        end
        M.state.prevTargetLength = targetLength
    end

    return targetLength
end

function M.getDynamicTurnForce(baseForce, raceMode, aggression, speed)
    local mode = raceMode or M.state.raceMode
    if mode ~= 'on' then return baseForce end
    local dynamicTurnForce = baseForce * (1 + (aggression * 0.1))
    return min(dynamicTurnForce, 1.2 + (speed * 0.05))
end

function M.applyNodeLateralOffset(n, planPrevNodePos, dt)
    local offsetRate = 3.0 * dt
    local diff = M.state.targetLateralOffset - M.state.currentLateralOffset
    if abs(diff) > 0.01 then
        M.state.currentLateralOffset = M.state.currentLateralOffset
            + (diff > 0 and 1 or -1) * min(abs(diff), offsetRate)
    end

    if abs(M.state.currentLateralOffset) < 0.001 then return end

    local halfWidth = n.halfWidth or (n.radiusOrig * (n.chordLength or 1))
    local desired   = (n.lateralXnorm or 0) + M.state.currentLateralOffset
    desired = max(-halfWidth, min(halfWidth, desired))
    n.lateralXnorm = desired
    n.pos:setAddScaled(n.posOrig, n.normal, desired)

    n.vec:setSub2(planPrevNodePos, n.pos); n.vec.z = 0
    n.dirVec:setScaled2(n.vec, 1 / n.vec:lengthGuarded())
end

function M.applySkillCoefficients(parameters,
                                  throttleTcs, throttleOver, throttleUnder,
                                  brakeABS, brakeUnder)
    local ts = parameters.throttleSkill
    local bs = parameters.brakeSkill

    local throttleOut, brakeOut

    if ts then
        local t_tcs = (parameters.throttleTcs ~= 'off') and (1 - ts + ts * throttleTcs) or 1
        local t_over = (parameters.oversteerThrottleControl ~= 'off') and (1 - ts + ts * throttleOver) or 1
        local t_under = (parameters.understeerThrottleControl ~= 'off') and (1 - ts + ts * throttleUnder) or 1
        throttleOut = min(t_tcs, t_over, t_under)
    else
        throttleOut = 1
        if parameters.throttleTcs ~= 'off' then
            throttleOut = min(throttleOut, throttleTcs)
        end
        if parameters.oversteerThrottleControl ~= 'off' then
            throttleOut = min(throttleOut, throttleOver)
        end
        if parameters.understeerThrottleControl ~= 'off' then
            throttleOut = min(throttleOut, throttleUnder)
        end
    end

    if bs then
        local b_abs = (parameters.abBrakeControl ~= 'off') and (1 - bs + bs * brakeABS) or 1
        local b_under = (parameters.underSteerBrakeControl ~= 'off') and (1 - bs + bs * brakeUnder) or 1
        brakeOut = min(b_abs, b_under)
    else
        brakeOut = 1
        if parameters.abBrakeControl ~= 'off' then
            brakeOut = min(brakeOut, brakeABS)
        end
        if parameters.underSteerBrakeControl ~= 'off' then
            brakeOut = min(brakeOut, brakeUnder)
        end
    end

    return throttleOut, brakeOut
end

function M.getAccelCoef(speedDif, distT, decelerationCoef)
    if M.state.raceMode ~= 'on' then
        if speedDif > 0 then
            if distT <= 0 then return 0 end
            return speedDif / distT
        end
        return decelerationCoef * speedDif
    end

    if speedDif > 0 then
        if distT <= 0 then return 0 end
        return speedDif / distT
    end

    local brakeDemand = -speedDif
    local window      = max(distT, 0.5)
    local normDemand  = min(1.0, brakeDemand / window)
    local committed   = 1.0 - (1.0 - normDemand) * (1.0 - normDemand)
    return -decelerationCoef * committed * window
end

function M.getAvoidanceScale(parameters)
    if M.state.raceMode ~= 'on' then return 1.0 end
    local a = (parameters and parameters.awareness) or 0.15
    local baseScale = 0.4 + a * 1.2
    
    local boost = nil
    local racingManager=extensions and rawget(extensions,'peregrinusRacing_pereRacingManager')
    if racingManager and racingManager.getDriverBoost and obj then
        boost = racingManager.getDriverBoost(obj:getId())
    end
    
    if boost == 'side_by_side' then
        return baseScale * 0.3 
    end
    return baseScale
end

function M.getTrafficCorridorFactor(parameters)
    if M.state.raceMode ~= 'on' then return 1.0 end
    local safety = M.safetyDistance or 0.5
    local baseCorridor = max(0.25, min(0.9, 0.55 + (safety - 0.5) * 0.6))
    
    local boost = nil
    local racingManager=extensions and rawget(extensions,'peregrinusRacing_pereRacingManager')
    if racingManager and racingManager.getDriverBoost and obj then
        boost = racingManager.getDriverBoost(obj:getId())
    end
    
    if boost == 'side_by_side' then
        return baseCorridor * 0.5
    end
    return baseCorridor
end

function M.getOvertakeWidthMultiplier(parameters)
    if M.state.raceMode ~= 'on' then return 1.2 end
    local risk  = (parameters and parameters.risk) or 0.5
    local range = (parameters and parameters.lateralOffsetRange) or 0.5
    local mult = 1.2 - (risk * 0.3) - (range * 0.2)
    return max(0.9, min(1.2, mult))
end

function M.getOBBWidthMultiplier(parameters)
    if M.state.raceMode ~= 'on' then return 1.0 end
    
    local boost = nil
    local racingManager=extensions and rawget(extensions,'peregrinusRacing_pereRacingManager')
    if racingManager and racingManager.getDriverBoost and obj then
        boost = racingManager.getDriverBoost(obj:getId())
    end
    
    if boost == 'drafting' then
        return 0.90
    elseif boost == 'side_by_side' then
        return 0.75
    elseif boost == 'defending' then
        return 0.95
    end
    
    local risk = (parameters and parameters.risk) or 0.5
    return max(0.85, 1.0 - (risk * 0.1))
end

function M.getRoadWidthMarginFactor(parameters)
    if M.state.raceMode ~= 'on' then return 1.0 end
    local safety = M.safetyDistance or 0.5
    return max(0.3, min(1.0, 0.5 + (safety - 0.5) * 0.5))
end

function M.getPressureFactor(parameters, aggression)
    if M.state.raceMode ~= 'on' then return 0 end
    local safety = M.safetyDistance or 0.5
    local aw     = (parameters and parameters.awareness) or 0.15
    local pres   = aggression * (1 - safety) * (0.9 + aw * 2.0)
    return max(0, min(1, pres))
end

function M.getDecelerationCoef(parameters, aggression)
    if M.state.raceMode ~= 'on' then return 0.25 end
    local safety = M.safetyDistance or 0.5
    return max(0.15, min(0.55, 0.25 + (aggression - 0.6) * 0.5 + (0.5 - safety) * 0.3))
end

function M.getRaceMinPlanLen(speed, speedSq, g, raceMode)
    if raceMode ~= 'on' then return 0 end
    local stoppingDist    = 0.5 * speedSq / (0.10 * g)
    local awarenessRadius = max(60, min(200, (speed + 10) * 3))
    return min(300, max(40, stoppingDist, awarenessRadius))
end

function M.getTrafficBuffer(parameters, aggression)
    if M.state.raceMode ~= 'on' then return 0.3 end
    local safety = M.safetyDistance or 0.5
    local floor = 0.12 + max(0, aggression - 1.0) * 0.30
    return max(floor, min(0.55, 0.24 + (safety - 0.5) * 0.5 - (aggression - 0.6) * 0.3))
end

function M.getTTCThreshold(parameters, aggression)
    if M.state.raceMode ~= 'on' then return 3.0 end
    local safety = M.safetyDistance or 0.5
    local floor = 1.2 + max(0, aggression - 1.0) * 0.80
    return max(floor, min(4.0, 2.2 + (safety - 0.5) * 2.5 - (aggression - 0.6) * 1.8))
end

local function signalGo()
    M.state.goSignalTime = socket.gettime()
end
M.signalGo = signalGo

function M.relaxStandstillTrafficLimit(plan, trafficTable, ego, dt)
    if not M.state.goSignalTime then return end
    local elapsed = socket.gettime() - M.state.goSignalTime
    if elapsed > 25.0 then
        M.state.goSignalTime = nil
        return
    end

    if ego.speed > 1.0 then return end
    if not trafficTable or #trafficTable == 0 then return end

    for _, v in ipairs(trafficTable) do
        if v.vel and v.vel:squaredLength() > 1.0 then return end
    end

    local launchSpeed = 4.0
    local reach = math.min(plan.planCount, 4)
    for i = 1, reach do
        if plan[i] then
            plan[i].trafficSqVel = launchSpeed * launchSpeed
        end
    end
end

function M.processDriveUsingPathArgs(arg, AiTable)

    if not M.state.aiEnhancementChecked then
        M.state.aiEnhancementChecked = true
        if AiTable and AiTable.peregrinusAiMarker then
            log('I', 'peregrinusRacing', 'AI Enhancement detected.')
        else
            log('W', 'peregrinusRacing',
                'AI Enhancement not installed. Running vanilla AI. '
                .. 'See the Peregrinus Racing Discord for peregrinusRacingAI.zip.')
            print('[peregrinusRacing] AI Enhancement not installed. Running vanilla AI.')
        end
    end

    AiTable.raceMode = arg.raceMode or 'off'
    M.state.raceMode = AiTable.raceMode
    if AiTable.raceMode == 'on' then
        AiTable.setParameters({ minStTargetDist = arg.minStTargetDist or 2.0 })
        M.setSafetyDistance(arg.safetyDistance or 0.5)
        M.setLateralOffsetRange(arg.lateralOffsetRange or 0.4)
        M.setLateralOffsetScale(arg.lateralOffsetScale or 0.3)
        M.setShortestPathBias(arg.shortestPathBias or 0.7)
    end
end

function M.logDriverDataToCsv(...)
    if not csvlib then
        print("Warning: csvlib not available, logging skipped")
        return
    end
    local args = {...}
    local time, driver, driver_type, vehicle_config, vehicle_model, map_name, track_name,
          sponsor_name, checkpoint, multiplier, drive_style, risk, vision,
          awareness, safetyDistance, lateralOffsetRange, lateralOffsetScale,
          shortestPathBias, turnForceCoef, springForceIntegratorDispLim,
          throttleSkill, brakeSkill, throttleKp,
          weather_category, race_start_ts, lap_num = unpack(args)

    if time == nil or time == "" then
        time = "0"
    end

    if driver_type == "player" then
        return
    end

    local driver_name = driver:gsub("%s+(%a)", function(letter) return letter:upper() end)
                              :gsub("^%a", function(firstLetter) return firstLetter:lower() end)
                              :gsub("%s", "")
    local map_name_camel = map_name:lower()
                                   :gsub("_(%l)", function(c) return c:upper() end)
                                   :gsub("^%l", string.lower)

    local track_name_camel = track_name:lower()
                                       :gsub("_(%l)", function(c) return c:upper() end)

    if not M.currentLogFile then
        local baseName = "/csvData/temp/".. map_name_camel .. '_' .. track_name_camel .. "_" .. driver_name .. "_" .. vehicle_config
        M.currentLogFile = baseName .. "_temp.csv"
    end
    local fileName = M.currentLogFile

    local nextRowNumber = 1
    local file = io.open(fileName, "r")
    if file then
        local lastLine
        for line in file:lines() do lastLine = line end
        file:close()
        if lastLine then
            local lastNumber = tonumber(lastLine:match("^(%d+),"))
            if lastNumber then nextRowNumber = lastNumber + 1 end
        end
    end

    if not M.state.csvFile then
        M.state.csvFile = csvlib.newCSV(
            "number", "time", "driver", "driver_type", "vehicle_config", "vehicle_model",
            "map_name", "track_name", "sponsor_name", "checkpoint",
            "multiplier", "drive_style", "risk", "vision", "awareness",
            "safetyDistance", "lateralOffsetRange", "lateralOffsetScale",
            "shortestPathBias", "turnForceCoef", "springForceIntegratorDispLim",
            "throttleSkill", "brakeSkill", "throttleKp",
            "weather_category", "race_start_ts", "lap_num")
    end

    local w_cat = weather_category or "optimal"

    if M.state.raceStartTs == nil and race_start_ts and tonumber(race_start_ts) and tonumber(race_start_ts) > 0 then
        M.state.raceStartTs = math.floor(tonumber(race_start_ts))
    end
    if M.state.raceStartTs then
        race_start_ts = M.state.raceStartTs
    end

    M.state.csvFile:add(nextRowNumber, time, driver, driver_type, vehicle_config, vehicle_model,
                        map_name, track_name, sponsor_name, checkpoint,
                        multiplier, drive_style, risk, vision, awareness,
                        safetyDistance, lateralOffsetRange, lateralOffsetScale,
                        shortestPathBias, turnForceCoef, springForceIntegratorDispLim,
                        throttleSkill, brakeSkill, throttleKp,
                        w_cat, race_start_ts, lap_num)
    M.state.csvFile:write(fileName)
end

function M.finalizeLogFile(timestampOverride, logFileOverride)
    local tempFile = logFileOverride or M.currentLogFile
    if not tempFile then
        print("No log file to finalize.")
        return false
    end

    if M.state.csvFile then
        pcall(function()
            if M.state.csvFile.close then M.state.csvFile:close() end
        end)
        M.state.csvFile = nil
    end
    local coreIdentifier = tempFile:match("/csvData/temp/(.+)_temp%.csv$")
    if not coreIdentifier then
        print("Error: Could not parse temp filename: " .. tempFile)
        M.currentLogFile = nil
        return false
    end

    local timestamp = timestampOverride or os.date("%Y%m%d_%H%M%S")
    local finalFile = "/csvData/aiPerformanceData/" .. coreIdentifier .. "_" .. timestamp .. ".csv"

    pcall(function() FS:createFolder("/csvData/aiPerformanceData") end)

    local newRows = _countLines(tempFile)
    local existingRows = _countLines(finalFile)
    if existingRows > 5 and existingRows > newRows then
        log('W', 'pereAiModule', string.format(
            'Refusing to overwrite finalized file %s (%d rows) with %s (%d rows). Preserving temp as partial.',
            finalFile, existingRows, tempFile, newRows))

        local partialDir = "/csvData/aiPerformanceData/_partials"
        pcall(function()
            if FS and FS.createFolder    then FS:createFolder(partialDir) end
            if FS and FS.directoryCreate then FS:directoryCreate(partialDir) end
        end)

        local baseName    = finalFile:match("([^/]+)$") or "unknown.csv"
        local stamp       = os.date("%Y%m%d_%H%M%S")
        local partialName = baseName:gsub("%.csv$", "_partial_" .. stamp .. ".csv")
        local partialPath = partialDir .. "/" .. partialName

        local moved = false

        if FS and FS.renameFile then
            local okR = pcall(function() FS:renameFile(tempFile, partialPath) end)
            if okR then moved = true end
        end
        if not moved then
            local okR, res = pcall(os.rename, tempFile, partialPath)
            if okR and res then moved = true end
        end
        if not moved then
            local src = io.open(tempFile, "r")
            if src then
                local dst = io.open(partialPath, "w")
                if dst then
                    for line in src:lines() do dst:write(line .. "\n") end
                    dst:close()
                    moved = true
                end
                src:close()
            end
            if moved and FS and FS.removeFile then
                pcall(function() FS:removeFile(tempFile) end)
            end
        end

        if moved then
            log('W', 'pereAiModule',
                'Preserved orphan temp as ' .. partialPath)
        else
            log('E', 'pereAiModule',
                'Could not preserve orphan temp; discarding to prevent future wipes.')
            if FS and FS.removeFile then
                pcall(function() FS:removeFile(tempFile) end)
            end
        end

        M.currentLogFile    = nil
        M.state.csvFile     = nil
        M.state.raceStartTs = nil
        return false
    end

    local src = io.open(tempFile, "r")
    if not src then
        print("Error: Temp file not found for copying: " .. tempFile)
        M.currentLogFile = nil
        return false
    end

    local dst = io.open(finalFile, "w")
    if not dst then
        src:close()
        print("Error: Could not create final file: " .. finalFile)
        M.currentLogFile = nil
        return false
    end

    for line in src:lines() do
        dst:write(line .. "\n")
    end
    src:close()
    dst:close()

    print("Log file finalized: " .. finalFile)

    if FS and FS.removeFile then
        pcall(function() FS:removeFile(tempFile) end)
    end

    M.currentLogFile    = nil
    M.state.csvFile     = nil
    M.state.raceStartTs = nil
    return true
end

function M.resetState()
    M.state.currentLateralOffset = 0
    M.state.targetLateralOffset  = 0
    M.state.prevTargetLength     = 20
    M.state.goSignalTime         = nil
    M.currentLogFile             = nil
    M.state.csvFile              = nil
    M.state.raceStartTs          = nil
end

function M.setSafetyDistance(v)
    if type(v) == "number" and v >= 0 then M.safetyDistance = v end
end

function M.setLateralOffsetRange(v)
    if type(v) == "number" and v >= 0 and v <= 1 then M.lateralOffsetRange = v end
end

function M.setLateralOffsetScale(v)
    if type(v) == "number" and v >= 0 and v <= 1 then M.lateralOffsetScale = v end
end

function M.setShortestPathBias(v)
    if type(v) == "number" and v >= 0 and v <= 1 then M.shortestPathBias = v end
end

return M
