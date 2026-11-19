-- pereCommon.lua
-- Peregrinus Racing. Vehicle-side entry point
--
-- This work is free to use, modify, and redistribute, provided that:
--   * attribution is given to the original author;
--   * this notice is retained in full;
--   * any redistribution follows the licensing terms of the game (BeamNG.drive)
--     and of any BeamNG content it depends on.
--
-- The software is provided "as is", without warranty of any kind.

local perMapStageLoader = require("gt3/peregrinus/perMapStageLoader")
local trackMetadata = require("gt3/peregrinus/trackMetadataLoader")
local waypointData  = require("gt3/peregrinus/waypointsLoader")
local guihooks = require('guihooks')
local driverUtils = require("gt3/peregrinus/driverUtils")
local socket = require("socket")

local pereCommon = {}

local _dnaFailureWarned = {}

local function getDriverFromSceneTree(trackName, startPosName)
    return driverUtils.getDriverKeyFromSlot(trackName, startPosName or "soloStart")
end

local function pereTrigger(data, raw_map_name, map_name)
    if not data or data.event ~= "enter" or not data.triggerName then
        return nil
    end

    local lap_track_name = data.triggerName:match("^(.+)_lapTrigger$")
    if lap_track_name then
        if extensions.peregrinusRacing_pereRacingManager and extensions.peregrinusRacing_pereRacingManager.incrementLap then
            extensions.peregrinusRacing_pereRacingManager.incrementLap(data.subjectID)
        end
        return nil
    end

    local track_name, checkpoint_str = data.triggerName:match("^(.+)_trigger(%d+)$")
    local checkpoint = tonumber(checkpoint_str)

    if not track_name or not checkpoint then
        return nil
    end

    local veh = be and be:getObjectByID(data.subjectID)
    local vehData = core_vehicle_manager and core_vehicle_manager.getVehicleData(data.subjectID)

    if not veh or not vehData or not vehData.config then
        return nil
    end

    local startPosName = driverUtils.getVehicleStartPos(data.subjectID)
    local driver_key
    if startPosName and startPosName ~= "" and startPosName ~= "soloStart" then
        driver_key = getDriverFromSceneTree(track_name, startPosName)
    end

    if not driver_key or driver_key == "" or driver_key == "Unknown" then
        driver_key = driverUtils.getDriverForVehicle(data.subjectID)
    end

    if not driver_key or driver_key == "" or driver_key == "Unknown" then
        log('E', 'pereCommon', 'No driver name on SceneTree object for trigger. Aborting trigger.')
        return nil
    end

    local driver_name = driverUtils.getDisplayName(driver_key)

    local raw_driver_path = vehData.config.partConfigFilename or ""
    local vehicle_model = vehData.config.model or "unknown"

    local vehicle_config, vehicle_model_config = driverUtils.cleanVehicleConfig(
        raw_driver_path, vehicle_model, driver_key
    )

    local activeWeatherCategory = "optimal"
    if extensions.peregrinusRacing_pereRacingManager and extensions.peregrinusRacing_pereRacingManager.getWeatherCategoryGE then
        activeWeatherCategory = extensions.peregrinusRacing_pereRacingManager.getWeatherCategoryGE()
    end

    local checkpointData = perMapStageLoader.getDriverData(
        driver_key, raw_map_name, track_name,
        vehicle_model_config, activeWeatherCategory, checkpoint
    )

    if not checkpointData then
        local dnaData = perMapStageLoader.getStartData(
            driver_key, raw_map_name, track_name,
            vehicle_model_config, activeWeatherCategory
        )

        if not dnaData then
            if not _dnaFailureWarned[driver_key] then
                _dnaFailureWarned[driver_key] = true
                log('W', 'pereCommon',
                    'No DNA for ' .. tostring(driver_name) ..
                    '. Using core profile. This warning fires once per session.')
            end
            dnaData = {}
        end

        local trackMaxCp = nil
        if trackMetadata and trackMetadata[raw_map_name] then
            local meta = trackMetadata[raw_map_name][track_name]
            if type(meta) == "table" then
                trackMaxCp = meta.maxCheckpoint
            elseif type(meta) == "number" then
                trackMaxCp = meta
            end
        end
        if not trackMaxCp then
            log('E', 'pereCommon',
                'No track metadata entry for ' .. tostring(raw_map_name) ..
                '/' .. tostring(track_name) .. '. Race will not auto-finish')
            trackMaxCp = 999
        end

        local variance = perMapStageLoader.getDriverVariance(driver_name) or {}
        local bounds, weatherBounds = perMapStageLoader.getDriverBounds(driver_name)
        local _wkey = tostring(activeWeatherCategory or "optimal"):lower()

        local function drawSigma(name, base_val, default_lo, default_hi)
            local sigma = variance[name] or 0.0
            local noise = (math.random() + math.random() + math.random()
                           + math.random() - 2) * 0.5
            local v = base_val + noise * sigma
            local b = bounds and bounds[name]
            local lo = b and b.low  or default_lo
            local hi = b and b.high or default_hi
            local wm = 1.0
            if weatherBounds and weatherBounds[_wkey] then
                wm = weatherBounds[_wkey][name] or 1.0
            end
            lo, hi = lo * wm, hi * wm
            if v < lo then v = lo end
            if v > hi then v = hi end
            return math.floor(v * 10000 + 0.5) / 10000
        end

        checkpointData = {
            config = vehicle_model_config,
            driverType = "racer",
            run = 0,
            driveStyle = dnaData.driveStyle or "default",
            safety        = drawSigma('safety_distance',                 (dnaData.safety or dnaData.safety_distance or 0.5), 0.0, 2.0),
            lateralOffset = drawSigma('lateral_offset_range',            (dnaData.lateralOffset or dnaData.lateral_offset_range or 0.4), 0.0, 1.0),
            lateralScale  = drawSigma('lateral_offset_scale',            (dnaData.lateralScale or dnaData.lateral_offset_scale or 0.5), 0.0, 1.0),
            shortestPath  = drawSigma('shortest_path_bias',              (dnaData.shortestPath or dnaData.shortest_path_bias or 0.6), 0.0, 1.0),
            risk          = drawSigma('risk',                            (dnaData.risk or 0.8), 0.0, 1.5),
            vision        = drawSigma('vision',                          (dnaData.vision or 0.6), 0.0, 1.0),
            awareness     = drawSigma('awareness',                       (dnaData.awareness or 0.1), 0.0, 1.0),
            springForce   = drawSigma('spring_force_integrator_disp_lim', (dnaData.springForce or dnaData.spring_force_integrator_disp_lim or 0.05), 0.0, 1.0),
            turnForce     = drawSigma('turn_force_coef',                 (dnaData.turnForce or dnaData.turn_force_coef or 1.5), 0.3, 2.5),
            throttleSkill = drawSigma('throttle_skill',                  (dnaData.throttleSkill or 1.0), 0.0, 1.0),
            brakeSkill    = drawSigma('brake_skill',                     (dnaData.brakeSkill or 1.0), 0.0, 1.0),
            throttleKp    = drawSigma('throttle_kp',                     (dnaData.throttleKp or 0.5), 0.0, 1.0),
            sponsor = dnaData.sponsor or "Unsponsored",
            awarenessForce = 0.25,
            maxCheckpoint = trackMaxCp,
            isTraining = true
        }
    end

    local risk, vision, awareness                = checkpointData.risk, checkpointData.vision, checkpointData.awareness
    local safetyDistance, shortestPathBias       = checkpointData.safety, checkpointData.shortestPath
    local lateralOffsetRange, lateralOffsetScale = checkpointData.lateralOffset, checkpointData.lateralScale
    local springForce, turnForce, awarenessForce = checkpointData.springForce, checkpointData.turnForce, checkpointData.awarenessForce or 0.25
    local throttleSkill, brakeSkill              = checkpointData.throttleSkill or 1.0, checkpointData.brakeSkill or 1.0
    local throttleKp                             = checkpointData.throttleKp or 0.5
    local maxCheckpoint                          = checkpointData.maxCheckpoint or 999
    if trackMetadata and trackMetadata[raw_map_name] then
        local meta = trackMetadata[raw_map_name][track_name]
        if type(meta) == "table" and meta.maxCheckpoint then
            if maxCheckpoint > meta.maxCheckpoint then
                maxCheckpoint = meta.maxCheckpoint
            end
        end
    end
    local driveStyle                             = checkpointData.driveStyle or "default"
    local sponsorName                            = (checkpointData.sponsor and checkpointData.sponsor ~= "") and checkpointData.sponsor or "Unsponsored"

    local boost = extensions.peregrinusRacing_pereRacingManager
                  and extensions.peregrinusRacing_pereRacingManager.getDriverBoost(data.subjectID)

    if boost == "drafting" then
        risk = math.min(1.5, risk * 1.15)
        safetyDistance = math.max(0.1, safetyDistance * 0.90)
    elseif boost == "side_by_side" then
        risk = math.min(1.5, risk * 1.25) 
        safetyDistance = math.max(0.1, safetyDistance * 0.80)
    elseif boost == "defending" then
        shortestPathBias = math.min(1.0, shortestPathBias * 1.10)
        lateralOffsetScale = math.min(1.0, lateralOffsetScale * 1.10)
        lateralOffsetRange = math.min(1.0, lateralOffsetRange * 1.20)
    end

    local _erExt = extensions.peregrinusRacing_pereExplorationRunner
    if _erExt and _erExt.applyJitter then
        local _erParams = {
            risk               = risk,
            vision             = vision,
            awareness          = awareness,
            safetyDistance     = safetyDistance,
            lateralOffsetRange = lateralOffsetRange,
            lateralOffsetScale = lateralOffsetScale,
            shortestPathBias   = shortestPathBias,
            turnForce          = turnForce,
            springForce        = springForce,
            throttleSkill      = throttleSkill,
            brakeSkill         = brakeSkill,
            throttleKp         = throttleKp,
        }
        pcall(_erExt.applyJitter, checkpoint, _erParams, driver_name, activeWeatherCategory)
        risk               = _erParams.risk               or risk
        vision             = _erParams.vision             or vision
        awareness          = _erParams.awareness          or awareness
        safetyDistance     = _erParams.safetyDistance     or safetyDistance
        lateralOffsetRange = _erParams.lateralOffsetRange or lateralOffsetRange
        lateralOffsetScale = _erParams.lateralOffsetScale or lateralOffsetScale
        shortestPathBias   = _erParams.shortestPathBias   or shortestPathBias
        turnForce          = _erParams.turnForce          or turnForce
        springForce        = _erParams.springForce        or springForce
        throttleSkill      = _erParams.throttleSkill      or throttleSkill
        brakeSkill         = _erParams.brakeSkill         or brakeSkill
        throttleKp         = _erParams.throttleKp         or throttleKp
    end

    veh:queueLuaCommand(string.format('ai.setAggression(%f); ai.driveInLane("off"); ai.setAvoidCars("on")', risk))
    veh:queueLuaCommand(string.format('ai.setSafetyDistance(%f); ai.setShortestPathBias(%f)', safetyDistance, shortestPathBias))
    veh:queueLuaCommand(string.format('ai.setLateralOffsetRange(%f); ai.setLateralOffsetScale(%f)', lateralOffsetRange, lateralOffsetScale))
    veh:queueLuaCommand(string.format('ai.setParameters({lookAheadKv = %f, planErrorSmoothing = false})', vision))
    veh:queueLuaCommand(string.format('ai.setParameters({awarenessForceCoef = %f, awareness = %f})', awarenessForce, awareness))
    veh:queueLuaCommand(string.format('ai.setParameters({driveStyle = "%s", turnForceCoef = %f, planErrorSmoothing = false, springForceIntegratorDispLim = %f, throttleSkill = %f, brakeSkill = %f, throttleKp = %f})', driveStyle, turnForce, springForce, throttleSkill, brakeSkill, throttleKp))

    local csvEnabled = extensions.peregrinusRacing_pereRacingManager
                    and extensions.peregrinusRacing_pereRacingManager.isCsvLoggingEnabled
                    and extensions.peregrinusRacing_pereRacingManager.isCsvLoggingEnabled()

    local isHumanDriver = driverUtils.isVehiclePlayer(data.subjectID)

    local _vehRaceState = extensions.peregrinusRacing_pereRacingManager
                       and extensions.peregrinusRacing_pereRacingManager.getVehicleRaceState
                       and extensions.peregrinusRacing_pereRacingManager.getVehicleRaceState(data.subjectID)
    local _vehDone = _vehRaceState and (_vehRaceState.finished or _vehRaceState.isDNF)

    if csvEnabled and not isHumanDriver and not _vehDone then
        local raw_type = checkpointData.driverType or "racer"
        local driver_type_str = (raw_type == "driver") and "racer" or raw_type
        local raceElapsed = 0
        local mgr = extensions and extensions.peregrinusRacing_pereRacingManager
        if mgr and mgr.getRaceElapsed then
            raceElapsed = mgr.getRaceElapsed() or 0
        end
        local wallNow = math.floor(socket.gettime())
        
        local currentLap = 1
        if mgr and mgr.getVehicleRaceState then
            local state = mgr.getVehicleRaceState(data.subjectID)
            if state and state.currentLap then currentLap = state.currentLap end
        end

        veh:queueLuaCommand(string.format('ai.logDriverDataToCsv("%.3f","%s","%s","%s","%s","%s","%s","%s",%d,%f,"%s",%f,%f,%f,%f,%f,%f,%f,%f,%f,%f,%f,%f,"%s",%d,%d)',
            raceElapsed, driver_name, driver_type_str, vehicle_config, vehicle_model, raw_map_name, track_name, sponsorName, checkpoint, 1.0, driveStyle, risk, vision, awareness, safetyDistance, lateralOffsetRange, lateralOffsetScale, shortestPathBias, turnForce, springForce, throttleSkill, brakeSkill, throttleKp, activeWeatherCategory, wallNow, currentLap))
    end

    local updatedVehicleParams = {
        driverName          = driver_name,
        config              = vehicle_model_config,
        model               = vehicle_model,
        checkpoint          = checkpoint,
        maxCheckpoint       = maxCheckpoint,
        runNumber           = checkpointData.run or 1,
        driveStyle          = driveStyle,
        risk                = risk,
        vision              = vision,
        awareness           = awareness,
        safetyDistance      = safetyDistance,
        lateralOffsetRange  = lateralOffsetRange,
        lateralOffsetScale  = lateralOffsetScale,
        shortestPathBias    = shortestPathBias,
        sponsorName         = sponsorName,
        isTraining          = checkpointData.isTraining,
        weatherCategory     = activeWeatherCategory
    }

    if extensions.peregrinusRacing_pereRacingManager then
        local ok, err = pcall(function()
            extensions.peregrinusRacing_pereRacingManager.recordVehicleProgress(
                data.subjectID,
                driver_name,
                checkpoint,
                maxCheckpoint,
                time
            )
        end)
        if not ok then
            log('E', 'pereCommon', 'recordVehicleProgress failed: ' .. tostring(err))
        end

        local ok2, err2 = pcall(function()
            extensions.peregrinusRacing_pereRacingManager.processCheckpoint(checkpoint, maxCheckpoint, updatedVehicleParams, data.subjectID)
        end)
        if not ok2 then
            log('E', 'pereCommon', 'processCheckpoint failed: ' .. tostring(err2))
        end
    end

    if tonumber(checkpoint) == tonumber(maxCheckpoint) then
        local m = extensions.peregrinusRacing_pereRacingManager
        
        local isCircuitTrack = false
        if m and m.getRaceType then
            local rt = m.getRaceType()
            if type(rt) == "string" then
                isCircuitTrack = (rt:lower() == "circuit")
            end
        end

        if not isCircuitTrack then
            local pathArg = nil
            if m and m.getActiveLogFile then
                pathArg = m.getActiveLogFile(data.subjectID)
            end

            local ts = os.date("%Y%m%d_%H%M%S")
            if m and m.get_log_ts then
                ts = m.get_log_ts()
            end
            if pathArg then
                veh:queueLuaCommand(string.format(
                    'if pereStatsLogger then pereStatsLogger.stopLogging("%s") end; '
                    .. 'ai.finalizeLogFile("%s", "%s")', ts, ts, pathArg))
            else
                veh:queueLuaCommand(string.format(
                    'if pereStatsLogger then pereStatsLogger.stopLogging("%s") end; '
                    .. 'ai.finalizeLogFile("%s")', ts, ts))
            end
            if pathArg and m and m.clearActiveLogFile then
                m.clearActiveLogFile(data.subjectID)
            end

            local isHuman = driverUtils.isVehiclePlayer(data.subjectID)
            if not isHuman then
                if m and m.scheduleStop then
                    m.scheduleStop(data.subjectID, 3.0)
                else
                    veh:queueLuaCommand('ai.setMode("stop")')
                end
            end
        end
    end

    return checkpointData
end

local function flipTrajectory(data, targetTrajectory)
    if not data or data.event ~= "enter" or not data.triggerName then
        return
    end

    local track_name = data.triggerName:match("^(.+)_moveTrigger%d+$")
    if not track_name then return end

    local ok, tables = pcall(require,
        "vehicle.pereTables.trackMetadata.trackTrajectories." .. track_name)
    if not ok or type(tables) ~= "table"
       or not tables.positions or not tables.flipCheckpoint then
        log('W', 'pereCommon',
            'flipTrajectory: no trajectory table for ' .. tostring(track_name))
        return
    end

    rawset(_G, "trajectory", targetTrajectory)

    local moved = 0
    for objName, baseZ in pairs(tables.positions) do
        local cpNum = tonumber(objName:match("_trigger(%d+)$"))
        if cpNum then
            local nativeDir = (cpNum <= tables.flipCheckpoint) and "outbound" or "inbound"
            local obj = scenetree.findObject(objName)
            if obj then
                local pos = obj:getPosition()
                pos.z = (nativeDir ~= targetTrajectory) and (baseZ + 50) or baseZ
                obj:setPosition(pos)
                moved = moved + 1
            end
        end
    end

    log('I', 'pereCommon',
        'flipTrajectory: ' .. track_name .. ' -> ' .. targetTrajectory ..
        ' (' .. tostring(moved) .. ' moved)')
end

local function startCar(series, driver_name, map_name, track_name, vehicle_config, vehicle_model, driver_type, time, weatherCategoryInput, weatherModAvailable, raceElapsed, totalLaps)
    if not driver_name or driver_name == "" or driver_name == "Unknown" then
        log('E', 'pereCommon', 'startCar called with invalid driver_name: ' .. tostring(driver_name))
        return
    end

    if not track_name then
        print("[pereCommon] Error: No track name provided for startCar")
        return
    end

    if not vehicle_model or vehicle_model == "" or vehicle_model == "unknown" then
        vehicle_model = "unknown"
        local _modelVehID = (obj and obj:getId()) or objectId
        if _modelVehID and _modelVehID ~= -1
           and core_vehicle_manager and core_vehicle_manager.getVehicleData then
            local _vd = core_vehicle_manager.getVehicleData(_modelVehID)
            if _vd and _vd.config and _vd.config.model then
                vehicle_model = _vd.config.model
            end
        end
    end

    local shouldReload = false
    if not pereStatsLogger then
        shouldReload = true
    elseif type(pereStatsLogger) ~= "table" or type(pereStatsLogger.updateGFX) ~= "function" then
        shouldReload = true
        pereStatsLogger = nil
    end

    if shouldReload then
        local ok, loaded = pcall(function() return extensions.load('pereStatsLogger') end)
        
        if ok and type(loaded) == "table" then
            pereStatsLogger = loaded
            log('I', 'pereCommon', 'pereStatsLogger loaded via extensions.load (updateGFX hooked)')
        elseif ok and loaded == true then
            pereStatsLogger = rawget(_G, 'pereStatsLogger')
            if pereStatsLogger then
                log('I', 'pereCommon', 'pereStatsLogger retrieved from _G.pereStatsLogger')
            end
        end
        
        if not pereStatsLogger or type(pereStatsLogger.updateGFX) ~= "function" then
            log('E', 'pereCommon',
                'FATAL: pereStatsLogger could not be properly loaded with updateGFX hooked. ' ..
                'Expected file: lua/vehicle/extensions/pereStatsLogger.lua. ' ..
                'CSVs will NOT be generated for this vehicle.')
            pereStatsLogger = nil
        end
    end

    local csvEnabled = extensions.peregrinusRacing_pereRacingManager
                    and extensions.peregrinusRacing_pereRacingManager.isCsvLoggingEnabled
                    and extensions.peregrinusRacing_pereRacingManager.isCsvLoggingEnabled()

    log('I', 'pereCommon', string.format(
        '[StartCar Diagnostic] driver=%s | csvEnabled=%s | loggerLoaded=%s | driverType=%s',
        tostring(driver_name),
        tostring(csvEnabled),
        tostring(pereStatsLogger ~= nil),
        tostring(driver_type)
    ))

    if csvEnabled and pereStatsLogger then
        local ts = os.date("%Y%m%d_%H%M%S")
        local mgr = extensions and extensions.peregrinusRacing_pereRacingManager
        if mgr and mgr.get_log_ts then ts = mgr.get_log_ts() end
        pereStatsLogger.stopLogging(ts)
        ai.finalizeLogFile(ts)
        pereStatsLogger.applySettingsFromJSON('/mods/unpacked/peregrinusRacing/settings/peregrinus_telemetry.json')
        pereStatsLogger.startLogging(driver_name, track_name, map_name, vehicle_config, driver_type, weatherModAvailable == true, raceElapsed)
        log('I', 'pereCommon',
            'Telemetry logging started for driver=' .. tostring(driver_name) ..
            ' type=' .. tostring(driver_type) ..
            ' ts=' .. tostring(ts))
    else
        log('W', 'pereCommon',
            'Telemetry logging SKIPPED: csvEnabled=' .. tostring(csvEnabled) ..
            ' pereStatsLogger=' .. tostring(pereStatsLogger) ..
            ' driver=' .. tostring(driver_name) ..
            ' type=' .. tostring(driver_type))
    end

    local vehicleID = (core_vehicle_manager and core_vehicle_manager.getPlayerVehicleID())
                   or objectId
                   or (obj and obj:getId())

    if vehicleID then
        driverUtils.setDriverForVehicle(vehicleID, driver_name)
    end

    local vehicle_model_config = vehicle_config
    if vehicleID and core_vehicle_manager and core_vehicle_manager.getVehicleData then
        local vd = core_vehicle_manager.getVehicleData(vehicleID)
        if vd and vd.config and vd.config.model and vd.config.model ~= "" then
            vehicle_model_config = vd.config.model .. "-" .. vehicle_config
        end
    end

    local dnaData = perMapStageLoader.getStartData(
        driver_name, map_name, track_name, vehicle_model_config, weatherCategoryInput
    )

    if not dnaData then
        if not _dnaFailureWarned[driver_name] then
            _dnaFailureWarned[driver_name] = true
            log('W', 'pereCommon', 'Driver ' .. tostring(driver_name) ..
                ' has never driven on this track. Applying core profile.')
        end
    end

    local rawRisk          = (dnaData and dnaData.risk) or 0.8
    local rawVision        = (dnaData and dnaData.vision) or 0.6
    local rawAwareness     = (dnaData and dnaData.awareness) or 0.1
    local rawSafety        = (dnaData and (dnaData.safety or dnaData.safety_distance)) or 0.5
    local rawLatOffset     = (dnaData and (dnaData.lateralOffset or dnaData.lateral_offset_range)) or 0.4
    local rawLatScale      = (dnaData and (dnaData.lateralScale or dnaData.lateral_offset_scale)) or 0.5
    local rawPathBias      = (dnaData and (dnaData.shortestPath or dnaData.shortest_path_bias)) or 0.6
    local rawTurnForce     = (dnaData and (dnaData.turnForce or dnaData.turn_force_coef)) or 1.5
    local rawSpringForce   = (dnaData and (dnaData.springForce or dnaData.spring_force_integrator_disp_lim)) or 0.05
    local rawThrottleSkill = (dnaData and dnaData.throttleSkill) or 1.0
    local rawBrakeSkill    = (dnaData and dnaData.brakeSkill) or 1.0
    local rawThrottleKp    = (dnaData and dnaData.throttleKp) or 0.5

    local bounds, weatherBounds = perMapStageLoader.getDriverBounds(driver_name)
    local _wkey = tostring(weatherCategoryInput or "optimal"):lower()
    local function clampParam(name, v, default_lo, default_hi)
        local b = bounds and bounds[name]
        local lo = b and b.low  or default_lo
        local hi = b and b.high or default_hi
        local wm = 1.0
        if weatherBounds and weatherBounds[_wkey] then
            wm = weatherBounds[_wkey][name] or 1.0
        end
        lo, hi = lo * wm, hi * wm
        if v < lo then v = lo end
        if v > hi then v = hi end
        return math.floor(v * 10000 + 0.5) / 10000
    end

    local risk          = clampParam('risk',                            rawRisk,          0.0, 1.5)
    local vision        = clampParam('vision',                          rawVision,        0.0, 1.0)
    local awareness     = clampParam('awareness',                       rawAwareness,     0.0, 1.0)
    local safety        = clampParam('safety_distance',                 rawSafety,        0.0, 2.0)
    local latOffset     = clampParam('lateral_offset_range',            rawLatOffset,     0.0, 1.0)
    local latScale      = clampParam('lateral_offset_scale',            rawLatScale,      0.0, 1.0)
    local pathBias      = clampParam('shortest_path_bias',              rawPathBias,      0.0, 1.0)
    local turnForce     = clampParam('turn_force_coef',                 rawTurnForce,     0.3, 2.5)
    local springForce   = clampParam('spring_force_integrator_disp_lim', rawSpringForce,  0.0, 1.0)
    local throttleSkill = clampParam('throttle_skill',                  rawThrottleSkill, 0.0, 1.0)
    local brakeSkill    = clampParam('brake_skill',                     rawBrakeSkill,    0.0, 1.0)
    local throttleKp    = clampParam('throttle_kp',                     rawThrottleKp,    0.0, 1.0)
    local sponsor       = (dnaData and dnaData.sponsor and dnaData.sponsor ~= "") and dnaData.sponsor or "Unsponsored"
    local driveStyle    = (dnaData and dnaData.driveStyle and dnaData.driveStyle ~= "") and dnaData.driveStyle or "default"

    ai.setAvoidCars("off")
    ai.driveInLane("off")
    ai.setParameters({
        turnForceCoef                = turnForce,
        springForceIntegratorDispLim = springForce,
        throttleSkill                = throttleSkill,
        brakeSkill                   = brakeSkill,
        throttleKp                   = throttleKp,
        awareness                    = awareness,
    })

    if csvEnabled and ai.logDriverDataToCsv then

        ai.logDriverDataToCsv(
            "", driver_name, driver_type or "racer",
            vehicle_config, vehicle_model, map_name, track_name,
            sponsor, 0, 1, driveStyle, risk, vision, awareness, safety, latOffset,
            latScale, pathBias, turnForce, springForce,
            throttleSkill, brakeSkill, throttleKp,
            weatherCategoryInput, math.floor(tonumber(time) or 0), 1)
    end

    if waypointData then
        local wpKey = track_name
        if totalLaps and totalLaps > 1 then
            wpKey = track_name .. "_race"
        end
        
        local targetList = waypointData.getList(map_name, wpKey)
        if not targetList and totalLaps and totalLaps > 1 then
            targetList = waypointData.getList(map_name, track_name)
        end

        if targetList then
            if totalLaps and totalLaps > 1 then
                local loopedList = {}
                for i = 1, totalLaps do
                    for _, wp in ipairs(targetList) do
                        table.insert(loopedList, wp)
                    end
                end
                if #targetList > 0 then
                    table.insert(loopedList, targetList[1])
                end
                targetList = loopedList
                log('I', 'pereCommon', 'Looped AI waypoints for ' .. tostring(totalLaps) .. ' laps.')
            end

            ai.signalGo()
            ai.setRacing(true)
            ai.driveUsingPath({
                wpTargetList = targetList,
                raceMode = "on",
                avoidCars = "on",
                noOfLaps = 1,
                aggression = risk,
                safetyDistance = safety,
                lateralOffsetRange = latOffset,
                lateralOffsetScale = latScale,
                shortestPathBias = pathBias
            })
        else
            log('W', 'pereCommon', 'No waypoint list found for Map: ' .. tostring(map_name) .. ' Track: ' .. tostring(track_name))
        end
    end
end

return {
    pereTrigger = pereTrigger,
    flipTrajectory = flipTrajectory,
    startCar = startCar
}