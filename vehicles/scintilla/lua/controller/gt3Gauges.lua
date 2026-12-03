local M = {}
M.type = "auxiliary"

local htmlTexture = require("htmlTexture")
local floor = math.floor
local min = math.min
local max = math.max

local ABSNumber, TCNumber = nil, nil
local invPascalToPSI = 0.00014503773773 

local settings = {
	textureName = "@gauges_screen_gt3",
	height = 512,
	width = 256,
	-- Screen brightness in nits (can be overridden from jbeam, see init)
	materialNits = 2000,  -- must match emissiveIntensityNits of the screen material
	nitsLightsOff = 2000, -- headlights off (daytime)
	nitsLightsOn = 500    -- low or high beam on (also for the standby screen)
}

local function init(jbeamData)
    ABSNumber = jbeamData.ABSNumber
    TCNumber = jbeamData.TCNumber
	settings.materialNits = jbeamData.screenMaterialNits or settings.materialNits
	settings.nitsLightsOff = jbeamData.screenNitsLightsOff or settings.nitsLightsOff
	settings.nitsLightsOn = jbeamData.screenNitsLightsOn or settings.nitsLightsOn
	htmlTexture.create(settings.textureName, "local://local/vehicles/scintilla/interior/gauges/gauges_screen_gt3.html", settings.height, settings.width, 30, "automatic")
	-- make sure the GE side link to the Hotlapping app is running (also loaded by scripts/scintilla_gt3/modScript.lua)
	obj:queueGameEngineLua("extensions.load('gt3HotlapDash')")
	-- and the tyre test / suspension rig tools (console: gt3TyreTest.run(), gt3TyreTest.rig())
	obj:queueGameEngineLua("extensions.load('gt3TyreTest')")
end

local function updateGFX()
	local efficiency
	for _, wheel in pairs(wheels and wheels.wheels or {}) do
		local value = wheel.brakeThermalEfficiency
		if not wheel.isBroken and type(value) == "number" and value >= 0 and value <= 1.2 then
			efficiency = efficiency and math.min(efficiency, value) or value
		end
	end
	electrics.values.gt3BrakeEfficiency = efficiency
	-- Dim the screen while low or high beams are on
	local lightsOn = (electrics.values.lowbeam or 0) > 0 or (electrics.values.highbeam or 0) > 0
	local targetNits = lightsOn and settings.nitsLightsOn or settings.nitsLightsOff
	-- power state from the ignition: off = black screen, accessories only = standby screen, on = gauges
	local ignition = electrics.values.ignitionLevel or 2
	local power = ignition <= 0 and "off" or (ignition == 1 and "standby" or "on")
	local brightness = min(max(targetNits / max(settings.materialNits, 1), 0), 1)

	local data = {
		gear = (electrics.values.gearIndex or 0),
		rpm = floor(electrics.values.rpm or 0),
		speed = round((electrics.values.airspeed or 0) * 3.6 * 10) / 10, -- airspeed in km/h, one decimal
		oilTemp = floor(electrics.values.oiltemp or 0),
		engineTemp = floor(electrics.values.watertemp or 0),
		fuel = floor(electrics.values.fuelVolume or 0),
		absActive = (electrics.values.absActive or 0),
		tcsActive = (electrics.values.tcsActive or 0),
		-- live levels from the driver aids (steering wheel switches) when available, tuning values otherwise
		hasABS = (electrics.values.gt3ABSLevel or ABSNumber or electrics.values.hasABS or 0),
		hasTCS = (electrics.values.gt3TCLevel or TCNumber or electrics.values.hasTCS or 0), -- 0 = TC off
		brightness = brightness, -- 0..1, fraction of the material nits
		power = power,           -- "off" / "standby" / "on"
		signalL = (electrics.values.signal_L or 0), -- left turn signal lamp state, blinks with the exterior lights
		signalR = (electrics.values.signal_R or 0), -- right turn signal lamp state (both blink with hazards)
		brakesTemperature = {},
		tirePressures = {}
	}

	for _, wd in pairs(wheels.wheels) do
		-- disc surface temperature (what the IR brake sensors read)
		data.brakesTemperature[wd.name] = wd.brakeSurfaceTemperature and floor(wd.brakeSurfaceTemperature) or nil
		local pg = wd.pressureGroup and v.data.pressureGroups[wd.pressureGroup]
		data.tirePressures[wd.name] = pg and round((obj:getGroupPressure(pg) - obj:getEnvPressure()) * invPascalToPSI * 10) / 10 or nil
	end

	htmlTexture.call(settings.textureName, "update", data)
end

-- called by gt3Timer; the dash shows the Hotlapping times instead (setHotlap)
local function setLaptime(timeMs)
end

-- timing from the Hotlapping app, sent by the GE extension gt3HotlapDash: {active, lapTime, lap, delta}
local function setHotlap(data)
	htmlTexture.call(settings.textureName, "setHotlap", data)
end

-- white pop-up on the dash while a driver setting is changed: label ("TC") and value ("5")
local function showPopup(label, value)
	htmlTexture.call(settings.textureName, "showPopup", {label = label, value = value})
end

local function setPitLimiter(value)
	htmlTexture.call(settings.textureName, "setPitLimiter", value)
end

M.init    = init
M.updateGFX = updateGFX
M.setLaptime = setLaptime
M.setPitLimiter = setPitLimiter
M.showPopup = showPopup
M.setHotlap = setHotlap

return M