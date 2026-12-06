-- Listing diagnostic for the Scintilla GT3 aiRace mission.
--
-- A file-based mission is listed only when the game's own filters accept it, and
-- every filter fails silently except the level gate. When a player reports "it is
-- not in the list", this extension prints one line per gate plus a verdict, so
-- their beamng.log answers the question without a second round of guessing.
--
-- It is strictly read-only: it never starts, edits, moves or unregisters
-- anything, and it logs at most three lines per game session.

local M = {}
M.dependencies = { 'core_levels', 'gameplay_missions_missions', 'gameplay_missions_unlocks' }

local TAG = 'GT3-Diag'
local MISSION_ID = 'gheo_nordschleife_2026/aiRace/001-Scintilla'
local MISSION_FOLDER = 'gheo_nordschleife_2026/aiRace/001-Scintilla'
local MISSION_LEVEL = 'gheo_nordschleife_2026'
local MISSION_INFO = '/gameplay/missions/' .. MISSION_FOLDER .. '/info.json'

-- The selector is built at menu load, but wait a little anyway so a slow
-- machine has finished registering mod levels before we ask about them.
local REPORT_AFTER_SECONDS = 20

local reported = false
local elapsed = 0

local function safely(func, ...)
  if type(func) ~= 'function' then return nil end
  local ok, value = pcall(func, ...)
  if ok then return value end
  return nil
end

local function sameId(a, b)
  return string.lower(tostring(a or '')) == string.lower(b)
end

local function findMissionLevel()
  for _, level in ipairs(safely(core_levels.getList) or {}) do
    if string.lower(tostring(level.levelName or '')) == MISSION_LEVEL then return level end
  end
  return nil
end

local function listedIn(allIds)
  for _, id in ipairs(allIds or {}) do
    if sameId(id, MISSION_ID) then return true end
  end
  return false
end

local function includedIn(dataList)
  for _, item in ipairs(dataList or {}) do
    if type(item) == 'table' and sameId(item.id, MISSION_ID) then return true end
  end
  return false
end

local function verdict(exists, listed, level, data, inTileData, visible)
  if not exists then
    return 'the mod is mounted but the game cannot see gameplay/missions/' .. MISSION_FOLDER ..
      '/info.json - the mission files are not indexed from this mod package'
  elseif not listed then
    return 'the info.json is visible but the mission never entered the mission list: ' ..
      'the game dropped it while scanning gameplay/missions/'
  elseif not level then
    return "the mission is listed but no installed level is named '" .. MISSION_LEVEL ..
      "' - install the map mod, then rescan mods"
  elseif not data then
    return 'the mission is listed but its data could not be constructed - check earlier error lines in this log'
  elseif not inTileData then
    return 'the mission data loads but the gameplay-selector tile input does not contain it'
  elseif visible == false then
    return 'the tile is generated but the mission is hidden by careerSetup/visibleCondition'
  end
  return 'the mission is listed and visible: it is the "AI Race" tile under Play > Challenges'
end

local function report()
  if reported then return end
  if not gameplay_missions_missions then return end
  reported = true

  local exists = safely(FS.fileExists, FS, MISSION_INFO) and true or false
  local allIds = safely(gameplay_missions_missions.getAllIds) or {}
  local listed = listedIn(allIds)
  local level = findMissionLevel()
  local data = listed and safely(gameplay_missions_missions.getMissionById, MISSION_ID) or nil
  local tileData = safely(gameplay_missions_missions.getFilesData, true) or {}
  local inTileData = includedIn(tileData)
  local visible, startable
  if data and gameplay_missions_unlocks then
    visible = safely(gameplay_missions_unlocks.isMissionVisible, data)
    startable = safely(gameplay_missions_unlocks.isMissionStartable, data)
  end

  log('I', TAG, string.format(
    'info.json on disk=%s, mission in list=%s (%d missions), level resolves=%s, data loads=%s, ' ..
    'tile input=%s, visible=%s, startable=%s',
    tostring(exists), tostring(listed), #allIds, tostring(level ~= nil),
    tostring(data ~= nil), tostring(inTileData), tostring(visible), tostring(startable)))

  if level then
    log('I', TAG, "installed level name='" .. tostring(level.levelName) ..
      "', mission startTrigger.level='" .. MISSION_LEVEL .. "'")
  end
  if data then
    log('I', TAG, "mission name='" .. tostring(data.name) .. "', type='" ..
      tostring(data.missionType) .. "', isAvailableAsScenario=" ..
      tostring(data.isAvailableAsScenario))
  end
  log('I', TAG, 'verdict: ' .. verdict(exists, listed, level, data, inTileData, visible))
end

function M.onUpdate(dtReal)
  if reported then return end
  elapsed = elapsed + (dtReal or 0)
  if elapsed >= REPORT_AFTER_SECONDS then report() end
end

-- The selector rebuild is the exact moment the list is produced, so report here
-- too: it is the earliest point at which every gate above has already run.
function M.onGameplaySelectorGetTiles(items, backend)
  if backend and backend.backendName and backend.backendName ~= 'gameplaySelector' then return end
  report()
end

return M
