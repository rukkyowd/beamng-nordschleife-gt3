-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

-- all credits go to Agent_Y
local M = {}
M.type = "auxiliary"
M.relevantDevice = nil

local htmlTexture = require("htmlTexture")

local gaugesScreenName = nil
local htmlPath = nil
local jbeamNumber = nil
local powered = nil -- last state sent to the display

-- the display is only lit while the ignition is on (ignitionLevel > 0); with the ignition off it is dark
local function send()
  local data = {}
  data.scintillaLumirankNumber = jbeamNumber
  data.powered = powered
  htmlTexture.call(gaugesScreenName, "updateData", data)
end

local function updateGFX(dt)
  local on = (electrics.values.ignitionLevel or 2) > 0
  if on ~= powered then
    powered = on
    send()
  end
end

local function reset()
  powered = (electrics.values.ignitionLevel or 2) > 0
  send()
end

local function init(jbeamData)
    gaugesScreenName = jbeamData.materialName
    htmlPath = jbeamData.htmlPath
    local width = jbeamData.textureWidth
    local height = jbeamData.textureHeight
    local updateFPS = 4 -- often enough that switching the ignition shows without a noticeable delay
    jbeamNumber = jbeamData.number

    htmlTexture.create(gaugesScreenName, htmlPath, width, height, updateFPS, "automatic")
    reset()
end

M.init = init
M.reset = reset
M.updateGFX = updateGFX

return M
