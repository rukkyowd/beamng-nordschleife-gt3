-- GT3 Crew Chief - engine-side radio playback.
--
-- Why this file exists
-- -------------------
-- BeamNG's CEF (the UI layer) has no audio output path. No file under the
-- game's own ui/ directory uses AudioContext or new Audio(); the game itself
-- plays every UI sound through Lua with Engine.Audio.playOnce('AudioGui', ...).
-- So a WebAudio player inside an app is scheduled, decoded, "running" - and
-- completely silent in game.
--
-- The rally co-driver solves the same problem (spoken callouts, radio voice)
-- by handing a file to the intercom channel:
--     Engine.Audio.intercomPlayPacenote({ filename = path })
-- That is the only supported way to play an arbitrary voice clip in-game, and
-- it is routed through AudioChannelIntercom, i.e. the car radio.
--
-- The UI keeps ownership of *what* to say (priority, conditions, timing).
-- This extension owns *how* it is said: clip resolution, queueing, spacing,
-- interruption and channel cleanup.

local M = {}

local logTag = 'GT3-CrewChief'

-- Audio roots, first existing wins. Mods mount at '/' in the Lua VFS, so the
-- first entry is the normal case; the second is a belt-and-braces fallback for
-- a profile whose mod mount differs.
local ROOTS = {
  '/ui/modules/apps/GT3CrewChief/audio/crewchief_en/',
  '/mods/unpacked/scintillagt3races/ui/modules/apps/GT3CrewChief/audio/crewchief_en/',
  '/ui/modules/apps/GT3CrewChief/audio/',
  '/mods/unpacked/scintillagt3races/ui/modules/apps/GT3CrewChief/audio/',
}

local EXTS = { '.wav', '.ogg', '.flac', '.mp3' }

local DEFAULT_CLIP_MS = 1100   -- used only when the manifest is unreadable
local TAIL_MS = 15             -- small tail to prevent phoneme truncation
local MAX_QUEUE = 24           -- refuse runaway queues instead of talking forever
local DEDUPE_MS = 350          -- identical sequences closer than this are one call
local PREEMPT_MARGIN = 15      -- a call must beat the playing one by this much
local MAX_DEFERRED = 4         -- calls parked behind the high-G gate
local DEFERRED_TTL_MS = 2500   -- ...which are replayed after this, gate or not

-- Gate entry/release with hysteresis. The old 1.05 g threshold muted nearly
-- all tactical radio on the Nordschleife; these values only silence genuine
-- cornering/braking load and release once the car is straight and settled.
local GATE_LAT_ENTER = 1.45
local GATE_LONG_ENTER = -1.15
local GATE_LAT_RELEASE = 0.95
local GATE_LONG_RELEASE = -0.45
local GATE_RELEASE_MS = 300

-- Contractual priority bands. Internal radars and the UI share these numbers,
-- so a spotter call outranks strategy without any special-case in the queue.
M.PRIORITY = {
  traffic = 30,
  battle = 40,
  pace = 50,
  strategy = 60,
  telemetry = 70,
  reliability = 80,
  start = 90,
  finish = 95,
  safety = 100,
}

-- state
local rootDir = nil
local manifest = nil           -- id -> { file = 'x.wav', ms = 1234 }
local manifestError = nil
local resolved = {}            -- id -> { path = '/...', ms = 1234 } | false
local missingLogged = {}

local queue = {}               -- flat array of { id, path, ms, priority, seq }
local queueSeq = 0             -- arrival order, keeps equal priorities stable
local playing = nil            -- { id, channelId, endsAt, priority }
local gapUntil = 0
local clockMs = 0

local enabled = true
local mutedUntil = 0
local lastKey = nil
local lastKeyAt = -1e9
local lastCall = nil
local playCount = 0
local dropCount = 0
local errorCount = 0

-- G-Force Apex Silence Gate
local lastVel = nil
local gLatFiltered = 0
local gLongFiltered = 0
local gLatSignedFiltered = 0
local straightSince = -1e9
local isHighG = false
local deferredCalls = {}       -- gated calls, replayed oldest-first

-- Driving mode: 'auto' resolves from the UI's payload hint, the explicit
-- values let the driver override pace testing manually.
local drivingMode = 'auto'
local autoModeHint = 'driver'

-- Incident & Spin Recovery Tracker
local wasSpinning = false
local spinStartTime = -1e9
local lastRecoveryAt = -1e9

-- Comprehensive Nordschleife Landmark Radar Table (13 calibrated points)
local LANDMARKS = {
  { id = 'phrase.hazardFlugplatz', x = -1968.7, y = -991.4, radius = 550 },
  { id = 'phrase.hazardSchwedenkreuz', x = -2238.8, y = 83.0, radius = 550 },
  { id = 'phrase.hazardAremberg', x = -2084.5, y = 357.8, radius = 500 },
  { id = 'phrase.hazardFuchsrohre', x = -1517.0, y = 1218.0, radius = 600 },
  { id = 'phrase.hazardAdenauerForst', x = -1104.9, y = 1829.2, radius = 550 },
  { id = 'phrase.hazardMetzgesfeld', x = -1148.5, y = 2154.1, radius = 550 },
  { id = 'phrase.hazardWehrseifen', x = -68.4, y = 2443.3, radius = 500 },
  { id = 'phrase.hazardBergwerk', x = 1128.8, y = 1941.1, radius = 550 },
  { id = 'phrase.hazardSteilstrecke', x = 3123.9, y = 2125.5, radius = 500 },
  { id = 'phrase.hazardKarussell', x = 3515.4, y = 1923.4, radius = 550 },
  { id = 'phrase.hazardHoheAcht', x = 3595.5, y = 1507.6, radius = 550 },
  { id = 'phrase.hazardBrunnchen', x = 2923.1, y = 340.2, radius = 550 },
  { id = 'phrase.hazardPflanzgarten', x = 2184.0, y = -100.6, radius = 600 },
}

local function isUrgentSafetyOrSpotter(ids)
  for _, id in ipairs(ids) do
    if id:find('^phrase%.car') or id:find('^phrase%.door') or id:find('^phrase%.spotter') or id == 'phrase.stillThere'
       or id == 'phrase.holdingLine' or id == 'phrase.threeWide' or id == 'phrase.breakTow'
       or id == 'phrase.clear' or id == 'phrase.cleanPass' or id == 'phrase.doorShut'
       or id == 'phrase.oppPassed' or id == 'phrase.slipstreamAttack'
       or id:find('^phrase%.hazard') or id == 'phrase.blueFlag' or id == 'phrase.puncture'
       or id == 'phrase.damage' or id == 'phrase.green' or id == 'phrase.trackClear'
       or id == 'phrase.spinRecover' or id == 'phrase.incidentRecover' or id == 'phrase.overtakePraise' then
      return true
    end
  end
  return false
end

-- helpers -------------------------------------------------------------------

local function findRoot()
  for _, dir in ipairs(ROOTS) do
    if FS and FS.fileExists and FS:fileExists(dir .. 'manifest.json') then
      return dir
    end
  end
  for _, dir in ipairs(ROOTS) do
    local sub = dir .. 'crewchief_en/'
    if FS and FS.fileExists and FS:fileExists(sub .. 'manifest.json') then
      return sub
    end
  end
  for _, dir in ipairs(ROOTS) do
    if FS and FS.directoryExists and FS:directoryExists(dir) then
      return dir
    end
  end
  return nil
end

local function notify(msg)
  -- guihooks.message renders in-game regardless of app size, so a hard failure
  -- is never silent even if the diagnostics panel cannot draw.
  if guihooks and guihooks.message then pcall(function() guihooks.message(msg, 6) end) end
end

local function readManifest(dir)
  manifestError = nil
  local fname = dir .. 'manifest.json'
  if not (FS and FS.fileExists and FS:fileExists(fname)) then
    local subFname = dir .. 'crewchief_en/manifest.json'
    if FS and FS.fileExists and FS:fileExists(subFname) then
      fname = subFname
      rootDir = dir .. 'crewchief_en/'
    else
      manifestError = 'manifest.json not found at ' .. fname
      return {}
    end
  end
  local ok, data = pcall(jsonReadFile, fname)
  if not ok or type(data) ~= 'table' or type(data.clips) ~= 'table' then
    manifestError = 'manifest.json unreadable'
    return {}
  end
  return data.clips
end

-- Resolve a clip id to a real file. The manifest's "file" field is used when
-- present so a renamed pack keeps working; otherwise the id is tried with each
-- supported extension. Results are cached, including misses.
local function resolveClip(id)
  local hit = resolved[id]
  if hit ~= nil then return hit or nil end
  if not rootDir or type(id) ~= 'string' or id == '' or id:find('[^%w%._%-]') then
    resolved[id] = false
    return nil
  end

  local entry = manifest and manifest[id] or nil
  local candidates = {}
  if type(entry) == 'table' and type(entry.file) == 'string' and entry.file ~= '' then
    table.insert(candidates, rootDir .. entry.file)
    table.insert(candidates, rootDir .. 'crewchief_en/' .. entry.file)
  end
  for _, ext in ipairs(EXTS) do
    table.insert(candidates, rootDir .. id .. ext)
    table.insert(candidates, rootDir .. 'crewchief_en/' .. id .. ext)
  end

  for _, path in ipairs(candidates) do
    if FS:fileExists(path) then
      local ms = type(entry) == 'table' and tonumber(entry.ms) or nil
      local clip = { path = path, ms = math.max(120, ms or DEFAULT_CLIP_MS) }
      resolved[id] = clip
      return clip
    end
  end

  resolved[id] = false
  if not missingLogged[id] then
    missingLogged[id] = true
    errorCount = errorCount + 1
    log('E', logTag, 'missing clip "' .. id .. '" under ' .. rootDir)
    notify('Crew Chief: missing radio clip "' .. id .. '"')
  end
  return nil
end

-- Dynamic Cockpit Audio Ducking (Powertrain, Transmission & Surface attenuation)
local isDucked = false
local originalVolumes = {}
local duckChannels = {
  'AudioChannelPower',
  'AudioChannelForcedInduction',
  'AudioChannelTransmission',
  'AudioChannelSurface',
}

-- A channel volume we cannot read is a channel we must not touch: restoring a
-- guessed 1.0 would permanently alter the player's mix.
local function readChannelVolume(ch)
  if VariableRegistry and VariableRegistry.get then
    local ok, val = pcall(VariableRegistry.get, '$pref::SFX::' .. ch)
    if ok and tonumber(val) then return tonumber(val) end
  end
  if Engine and Engine.Audio and Engine.Audio.getChannelVolume then
    local ok, val = pcall(Engine.Audio.getChannelVolume, ch)
    if ok and tonumber(val) then return tonumber(val) end
  end
  return nil
end

local function applyAudioDucking()
  if isDucked then return end
  if not Engine or not Engine.Audio or not Engine.Audio.setChannelVolume then return end
  local ducked = 0
  for _, ch in ipairs(duckChannels) do
    local baseVol = readChannelVolume(ch)
    if baseVol ~= nil then
      originalVolumes[ch] = baseVol
      pcall(function()
        Engine.Audio.setChannelVolume(ch, baseVol * 0.55) -- -5 dB for radio clarity
      end)
      ducked = ducked + 1
    end
  end
  isDucked = ducked > 0
end

local function restoreDuckedAudio()
  if not isDucked then return end
  if not Engine or not Engine.Audio or not Engine.Audio.setChannelVolume then return end
  for ch, orig in pairs(originalVolumes) do
    pcall(function()
      Engine.Audio.setChannelVolume(ch, orig)
    end)
    originalVolumes[ch] = nil
  end
  isDucked = false
end

local function stopPlaying()
  if type(playing) == 'table' and playing.channelId ~= nil then
    pcall(function() Engine.Audio.intercomStopPacenote(playing.channelId) end)
  end
  playing = nil
  restoreDuckedAudio()
  if guihooks and guihooks.trigger then
    guihooks.trigger('GT3RadioTransmission', { active = false })
  end
end

local function clearQueue()
  queue = {}
  deferredCalls = {}
  gapUntil = 0
end

local function resolveDrivingMode()
  if drivingMode == 'auto' then return autoModeHint end
  return drivingMode
end

local function isBroadcastMode()
  return resolveDrivingMode() == 'broadcast'
end

local function emitStatus()
  if not guihooks or not guihooks.trigger then return end
  local ok, err = pcall(function()
    guihooks.trigger('GT3CrewChiefStatus', {
      root = rootDir,
      mode = resolveDrivingMode(),
      manifestError = manifestError,
      clips = manifest and (function()
        local n = 0
        for _ in pairs(manifest) do n = n + 1 end
        return n
      end)() or 0,
      queued = #queue,
      playing = (type(playing) == 'table' and playing.id) or nil,
      count = playCount,
      dropped = dropCount,
      errors = errorCount,
      enabled = enabled,
    })
  end)
  if not ok then log('D', logTag, 'status emit failed: '..tostring(err)) end
end

function M.getDrivingMode()
  return resolveDrivingMode()
end

-- 'auto' keeps the payload-driven hint; 'driver'/'broadcast' are explicit
-- overrides. Returns the mode that is actually in force.
function M.setDrivingMode(mode)
  local wanted = tostring(mode or ''):lower()
  if wanted ~= 'auto' and wanted ~= 'driver' and wanted ~= 'broadcast' then
    return resolveDrivingMode()
  end
  if wanted == 'auto' then
    drivingMode = 'auto'
  else
    drivingMode = wanted
    autoModeHint = wanted
  end
  log('I', logTag, 'driving mode: ' .. resolveDrivingMode())
  emitStatus()
  return resolveDrivingMode()
end

-- public API ----------------------------------------------------------------

function M.onExtensionLoaded()
  clockMs = 0
  rootDir = findRoot()
  if not rootDir then
    errorCount = errorCount + 1
    log('E', logTag, 'no audio root found; tried: ' .. table.concat(ROOTS, ', '))
    notify('Crew Chief: audio pack not found in the mod')
    return
  end
  manifest = readManifest(rootDir)
  local n = 0
  for _ in pairs(manifest) do n = n + 1 end
  log('I', logTag, string.format('radio ready: %d clips via %s', n, rootDir))
  if manifestError then log('W', logTag, manifestError) end
  emitStatus()
end

-- Conservative normalisation. Past versions fused exact numbers into bucket
-- phrases ("three seconds", "lap solid") and then dropped every leftover
-- word./num. atom, which lost the real gap, lap time, lap count, fuel % and
-- position. The manifest carries every atom, so the safe transformation is to
-- keep the sequence exactly as spoken. Only position has a lossless fused form.
local function normalizeClips(ids)
  if type(ids) ~= 'table' or #ids == 0 then return ids or {} end

  if #ids == 2 and ids[1] == 'word.position' then
    local n = tostring(ids[2]):match('^num%.(%d+)$')
    if n then
      local v = tonumber(n)
      if v >= 1 and v <= 10 then
        local fusedId = 'phrase.p' .. v
        if resolveClip(fusedId) then return { fusedId } end
      end
    end
  end

  -- Everything else stays atomic: gap ahead/behind (num.point), phrase.lapTime
  -- (+ optional phrase.yourBest), word.lap num.X word.of num.Y, word.fuel
  -- word.down word.to ... word.percent, and any position above 10.
  return ids
end

function M.onExtensionUnloaded()
  M.stop()
end

local function enqueueClip(id, clip, priority)
  queueSeq = queueSeq + 1
  local entry = { id = id, path = clip.path, ms = clip.ms, priority = priority, seq = queueSeq }
  -- Stable insert: after every equal-priority entry, before the first lower one.
  local at = #queue + 1
  for i, q in ipairs(queue) do
    if (q.priority or 0) < priority then
      at = i
      break
    end
  end
  table.insert(queue, at, entry)
end

-- Make room for n clips without evicting anything more important than the
-- incoming call. Equal priority loses the tail (oldest arrival is kept).
local function makeQueueRoom(n, priority)
  while #queue > 0 and #queue + n > MAX_QUEUE do
    local worst = 1
    for i = 2, #queue do
      local qp = queue[i].priority or 0
      local wp = queue[worst].priority or 0
      if qp < wp or (qp == wp and (queue[i].seq or 0) >= (queue[worst].seq or 0)) then
        worst = i
      end
    end
    if (queue[worst].priority or 0) > priority then return false end
    table.remove(queue, worst)
    dropCount = dropCount + 1
  end
  return #queue + n <= MAX_QUEUE
end

local function purgeQueueBelow(priority)
  local kept = {}
  for _, q in ipairs(queue) do
    if (q.priority or 0) >= priority then
      table.insert(kept, q)
    else
      dropCount = dropCount + 1
    end
  end
  queue = kept
end

local function deferCall(idsCsv, gapMs, priority)
  -- A repeated tactical call inside the normal dedupe window must not occupy
  -- two of the four deferred slots.
  for _, d in ipairs(deferredCalls) do
    if d.idsCsv == idsCsv and (clockMs - d.queuedAt) < DEDUPE_MS then return end
  end
  if #deferredCalls >= MAX_DEFERRED then
    local worst = 1
    for i = 2, #deferredCalls do
      if (deferredCalls[i].priority or 0) < (deferredCalls[worst].priority or 0) then
        worst = i
      end
    end
    if (deferredCalls[worst].priority or 0) > priority then
      dropCount = dropCount + 1
      return
    end
    table.remove(deferredCalls, worst)
    dropCount = dropCount + 1
  end
  table.insert(deferredCalls, {
    idsCsv = idsCsv, gapMs = gapMs, priority = priority, queuedAt = clockMs,
  })
end

-- Replay gated calls when the car is settled again, or once their short TTL
-- expires so a long corner cannot silently swallow them.
local function releaseDeferredCalls()
  if #deferredCalls == 0 then return end
  local ready = {}
  local keep = {}
  for _, d in ipairs(deferredCalls) do
    if not isHighG or (clockMs - d.queuedAt) >= DEFERRED_TTL_MS then
      table.insert(ready, d)
    else
      table.insert(keep, d)
    end
  end
  deferredCalls = keep
  for _, d in ipairs(ready) do
    M.play(d.idsCsv, d.gapMs, d.priority, true)
  end
end

-- idsCsv: 'phrase.green,num.0'  gapMs: spacing between clips of this phrase
-- priority: 0..100 (M.PRIORITY); bypassGate: skip the high-G deferral.
function M.play(idsCsv, gapMs, priority, bypassGate)
  if not enabled then return 0 end
  if clockMs < mutedUntil then return 0 end

  local ids = {}
  for part in tostring(idsCsv or ''):gmatch('[^,]+') do
    local id = part:gsub('%s+', '')
    if id ~= '' then table.insert(ids, id) end
  end
  if #ids == 0 then return 0 end

  -- Old callers passed a boolean third argument (bypassGCheck).
  if type(priority) == 'boolean' then
    bypassGate = priority
    priority = priority and M.PRIORITY.safety or 0
  end
  priority = math.max(0, math.min(100, tonumber(priority) or 0))
  bypassGate = bypassGate == true

  if not rootDir then rootDir = findRoot() end
  if manifest == nil and rootDir then manifest = readManifest(rootDir) end

  ids = normalizeClips(ids)

  -- Gate only tactical chatter: safety calls, reliability and explicit
  -- bypasses still cut through a corner.
  local gateExempt = bypassGate or priority >= M.PRIORITY.reliability or isUrgentSafetyOrSpotter(ids)
  if isHighG and not gateExempt then
    deferCall(table.concat(ids, ','), gapMs, priority)
    return 0
  end

  local key = table.concat(ids, ',')
  if key == lastKey and (clockMs - lastKeyAt) < DEDUPE_MS then
    dropCount = dropCount + 1
    return 0
  end
  lastKey = key
  lastKeyAt = clockMs

  gapMs = math.max(0, tonumber(gapMs) or 10)

  -- Preemption is priority-only: safety, or a clear 15-point step up.
  if type(playing) == 'table' then
    local playingPriority = tonumber(playing.priority) or 0
    if priority >= M.PRIORITY.safety or priority >= playingPriority + PREEMPT_MARGIN then
      stopPlaying()
      purgeQueueBelow(priority)
    end
  end

  if not rootDir then rootDir = findRoot() end
  if not rootDir then return 0 end
  if manifest == nil then manifest = readManifest(rootDir) end

  local clips = {}
  for _, id in ipairs(ids) do
    local clip = resolveClip(id)
    if clip then table.insert(clips, { id = id, clip = clip }) end
  end

  if #clips == 0 then
    dropCount = dropCount + 1
    return 0
  end

  if not makeQueueRoom(#clips, priority) then
    dropCount = dropCount + 1
    log('W', logTag, 'queue full, dropping call ' .. key)
    return 0
  end

  local total = 0
  for _, item in ipairs(clips) do
    enqueueClip(item.id, item.clip, priority)
    total = total + item.clip.ms + gapMs
  end

  lastCall = { ids = key, at = clockMs, clips = #clips, priority = priority }
  return total
end

function M.stop()
  clearQueue()
  stopPlaying()
end

function M.setEnabled(on)
  enabled = on ~= false
  if not enabled then M.stop() end
  emitStatus()
end

function M.mute(secs)
  mutedUntil = clockMs + math.max(0, tonumber(secs) or 0) * 1000
  M.stop()
  log('I', logTag, string.format('muted for %.0fs', tonumber(secs) or 0))
  emitStatus()
end

function M.isMuted()
  return clockMs < mutedUntil
end

function M.isPlaying()
  return playing ~= nil or #queue > 0
end

function M.status()
  local summary = string.format(
    'radio %s | mode %s | root %s | queued %d | played %d | dropped %d | errors %d | muted %s',
    enabled and 'on' or 'off', resolveDrivingMode(), tostring(rootDir), #queue,
    playCount, dropCount, errorCount, tostring(M.isMuted()))
  log(errorCount > 0 and 'W' or 'I', logTag, summary)
  if manifestError then log('W', logTag, manifestError) end
  emitStatus()
  return summary
end

function M.setPack(packName)
  if type(packName) ~= 'string' or packName == '' then return false end
  local candidates = {
    '/ui/modules/apps/GT3CrewChief/audio/' .. packName .. '/',
    '/mods/unpacked/scintillagt3races/ui/modules/apps/GT3CrewChief/audio/' .. packName .. '/',
  }
  for _, dir in ipairs(candidates) do
    if FS and FS.fileExists and FS:fileExists(dir .. 'manifest.json') then
      rootDir = dir
      manifest = readManifest(rootDir)
      resolved = {}
      missingLogged = {}
      log('I', logTag, string.format('switched pack to %s (%s)', packName, rootDir))
      emitStatus()
      return true
    end
  end
  return false
end

-- Verify the pack resolves end to end without making a sound.
function M.selftest()
  if not rootDir then rootDir = findRoot() end
  if not rootDir then
    log('E', logTag, 'selftest: no audio root')
    return 'no audio root'
  end
  if manifest == nil then manifest = readManifest(rootDir) end
  local okCount, badCount = 0, 0
  local firstBad = nil
  for id in pairs(manifest) do
    if resolveClip(id) then okCount = okCount + 1 else
      badCount = badCount + 1
      firstBad = firstBad or id
    end
  end
  local msg = string.format('selftest: %d clips resolve, %d missing%s',
    okCount, badCount, firstBad and (' (first: ' .. firstBad .. ')') or '')
  log(badCount == 0 and 'I' or 'E', logTag, msg)
  emitStatus()
  return msg
end

-- Proximity Spotter & Incident Radar
local spotterActive = nil
local spotterOpponentId = nil
local lastSpotterAt = -1e9
local lastCadenceAt = -1e9
local lastSlipstreamAt = -1e9
local lastDivebombAt = -1e9
local lastBumperAt = -1e9
local latestTelemetry = { waterTemp = nil, tyreTempMax = nil, fuelPct = nil }
local spotterWasChasing = false
local spotterAccum = 0
local overlapFrames = 0
local clearFrames = 0

-- Opponent Scouting & Behavioral Intel Radar
local lastIntelGripAt = -1e9
local lastIntelStraightAt = -1e9
local lastIntelMistakeAt = -1e9

-- Hazard Radar
local hazardActive = false
local hazardVehicleId = nil
local lastHazardAt = -1e9

-- Driver push-to-talk press tracking
local lastQueryTapAt = -1e9
local queryTapCount = 0
local isQueryKeyDown = false
local holdTriggered = false

-- In-Cockpit Setup Coaching (Live TC / ABS / Brake Bias)
local lastWheelspinAt = -1e9
local recentWheelspinCount = 0
local lastTcAdviceAt = -1e9
local lastFrontLockupAt = -1e9
local recentFrontLockupCount = 0
local lastBrakeBiasAdviceAt = -1e9
local pendingSetupParam = nil
local pendingSetupAt = -1e9

-- Post-Incident Telemetry Diagnosis ("What Happened?")
local telemetryHistory = {}
local lastIncidentAt = -1e9
local pendingDiagnosis = nil
local diagnosisSpoken = false

-- Corner-by-Corner Ghost Delta Coaching purged in favour of authentic CC4 sector timing
local minOpponentDist = 999
local lastTelemetryRecordAt = -1e9

local function recordTelemetry(pSpeed, aLong, aLat, gLatSigned, slipAngle, nearestOppDist)
  if (clockMs - lastTelemetryRecordAt) < 50 then return end
  lastTelemetryRecordAt = clockMs
  table.insert(telemetryHistory, {
    t = clockMs,
    speed = pSpeed,
    aLong = aLong,
    aLat = aLat,
    gLatSigned = gLatSigned,
    slipAngle = slipAngle,
    nearestOppDist = nearestOppDist or 999
  })
  while #telemetryHistory > 45 do
    table.remove(telemetryHistory, 1)
  end
end

local function evaluateIncidentDiagnosis()
  local targetT = clockMs - 800
  local bestSample = telemetryHistory[1] or { speed = 0, aLong = 0, aLat = 0, gLatSigned = 0, slipAngle = 0, nearestOppDist = 999 }
  local bestDiff = 99999
  for _, s in ipairs(telemetryHistory) do
    local diff = math.abs(s.t - targetT)
    if diff < bestDiff then
      bestDiff = diff
      bestSample = s
    end
  end

  if bestSample.nearestOppDist < 3.2 then
    return 'phrase.diagContactRear'
  elseif bestSample.aLong < -4.5 and bestSample.slipAngle > 0.15 then
    return 'phrase.diagRearLockup'
  elseif bestSample.aLong > 1.0 and math.abs(bestSample.gLatSigned) > 0.8 then
    return 'phrase.diagCurbOversteer'
  elseif bestSample.speed > 58.0 and bestSample.aLong < -2.0 then
    return 'phrase.diagCarriedTooMuch'
  else
    return 'phrase.diagColdTires'
  end
end

local function updateSpotter(dtReal)
  spotterAccum = spotterAccum + dtReal
  if spotterAccum < 0.1 then return end
  spotterAccum = 0

  if not enabled or clockMs < mutedUntil then return end
  -- Broadcast mode is a race-control feed: no driver coaching, spotter,
  -- hazard radar or incident recovery while the AI is driving.
  if isBroadcastMode() then return end
  if not be or not be.getPlayerVehicle then return end

  local pVeh = be:getPlayerVehicle(0)
  if not pVeh then return end

  local pId = pVeh:getID()
  local pPos = pVeh:getPosition()
  local pVel = pVeh:getVelocity() or vec3(0, 0, 0)
  local pSpeed = pVel:length()
  local pFwd = pVeh:getDirectionVector()
  local pUp = pVeh:getDirectionVectorUp()
  if not pFwd or not pUp then return end
  local pRight = pFwd:cross(pUp)

  -- Spin / Loss of control recovery check
  if pSpeed >= 12.0 then
    local pVNorm = pVel / math.max(0.1, pSpeed)
    local pSlipCos = pFwd:dot(pVNorm)
    if pSlipCos < 0.65 then
      if not wasSpinning and (clockMs - lastIncidentAt) >= 15000 then
        lastIncidentAt = clockMs
        pendingDiagnosis = evaluateIncidentDiagnosis()
        diagnosisSpoken = false
      end
      wasSpinning = true
      spinStartTime = clockMs
    elseif wasSpinning and pSlipCos > 0.94 and pSpeed >= 14.0 and (clockMs - spinStartTime) >= 1200 then
      if (clockMs - lastRecoveryAt) >= 45000 then
        if pendingDiagnosis and not diagnosisSpoken then
          M.play('phrase.spinRecover,' .. pendingDiagnosis, nil, M.PRIORITY.safety)
          diagnosisSpoken = true
          pendingDiagnosis = nil
        else
          M.play('phrase.spinRecover', nil, M.PRIORITY.safety)
        end
        lastRecoveryAt = clockMs
      end
      wasSpinning = false
    end
  elseif wasSpinning and pSpeed < 3.0 then
    if (clockMs - lastRecoveryAt) >= 45000 then
      if pendingDiagnosis and not diagnosisSpoken then
        M.play('phrase.incidentRecover,' .. pendingDiagnosis, nil, M.PRIORITY.safety)
        diagnosisSpoken = true
        pendingDiagnosis = nil
      else
        M.play('phrase.incidentRecover', nil, M.PRIORITY.safety)
      end
      lastRecoveryAt = clockMs
    end
    wasSpinning = false
  end

  local leftCount = 0
  local rightCount = 0
  local nearestOverlapLong = 0

  -- Hazard scanner vars
  local hazardAhead = nil
  local hazardDist = 9999

  local count = be:getObjectCount()
  minOpponentDist = 999
  for i = 0, count - 1 do
    local v = be:getObject(i)
    if v and v:getID() ~= pId and v.getPosition and v.getVelocity and v.getJBeamFilename and v:getJBeamFilename() then
      local vPos = v:getPosition()
      local rel = vPos - pPos
      local totalDist = rel:length()
      if totalDist < minOpponentDist then minOpponentDist = totalDist end
      local vertDist = math.abs(rel:dot(pUp))
      local longDist = rel:dot(pFwd)
      local latDist = rel:dot(pRight)
      local vVel = v:getVelocity() or vec3(0, 0, 0)
      local vSpeed = vVel:length()
      local vFwd = v.getDirectionVector and v:getDirectionVector() or nil

      if vertDist < 2.5 then
        -- 1. True Door-to-Door Overlap Radar
        -- Opponent cabin/nose alongside driver (within 2.8m along fwd vector)
        -- and strictly in an adjacent lane (1.75m to 3.75m lateral clearance).
        if math.abs(longDist) <= 2.8 and math.abs(latDist) >= 1.75 and math.abs(latDist) <= 3.75 then
          local dirAlign = (vFwd and pFwd) and vFwd:dot(pFwd) or 1.0
          if dirAlign > 0.65 then
            nearestOverlapLong = longDist
            spotterOpponentId = v:getID()
            if latDist < 0 then
              leftCount = leftCount + 1
            else
              rightCount = rightCount + 1
            end
          end
        end

        -- 1b. Predictive Divebomb Radar (Urgent collision prevention)
        -- Trailing car lunging inside or outside under heavy braking / corner entry
        if longDist >= -16.0 and longDist <= -2.5 and math.abs(latDist) >= 1.4 and math.abs(latDist) <= 4.0 then
          local relClosing = (vVel - pVel):dot(pFwd)
          if relClosing >= 3.8 and (gLongFiltered < -0.45 or pSpeed > 18.0) and (clockMs - lastDivebombAt) >= 14000 then
            lastDivebombAt = clockMs
            if latDist < 0 then
              M.play('phrase.spotterDivebombInside', nil, M.PRIORITY.safety)
            else
              M.play('phrase.spotterDivebombOutside', nil, M.PRIORITY.safety)
            end
          end
        end

        -- 1c. Bumper / Nose Proximity Overlap
        if longDist >= -3.8 and longDist <= -2.2 and math.abs(latDist) >= 1.6 and math.abs(latDist) <= 3.6 then
          local dirAlign = (vFwd and pFwd) and vFwd:dot(pFwd) or 1.0
          if dirAlign > 0.65 and (clockMs - lastBumperAt) >= 12000 then
            lastBumperAt = clockMs
            if latDist < 0 then
              M.play('phrase.spotterBumperInside', nil, M.PRIORITY.safety)
            else
              M.play('phrase.spotterBumperOutside', nil, M.PRIORITY.safety)
            end
          end
        end

        -- 2. Straightaway Speed Differential Radar (Döttinger Höhe)
        -- Strictly on high-speed straights (> 160 km/h) with opponent closing fast
        if longDist >= -60 and longDist <= -12 and math.abs(latDist) <= 3.2 and pSpeed >= 44.0 then
          local relClosing = (vVel - pVel):dot(pFwd)
          if relClosing >= 3.5 and (clockMs - lastIntelStraightAt) >= 50000 then
            M.play('phrase.intelStraightSpeed', nil, M.PRIORITY.traffic)
            lastIntelStraightAt = clockMs
          elseif relClosing >= 2.0 and (clockMs - lastSlipstreamAt) >= 25000 then
            M.play('phrase.breakTow', nil, M.PRIORITY.traffic)
            lastSlipstreamAt = clockMs
          end
        end

        -- 3. Opponent Behavioral Intel: Grip struggle vs Severe Mistake / Slide
        if longDist > 8.0 and longDist < 50.0 and math.abs(latDist) <= 4.2 and vSpeed > 10.0 and vFwd then
          local vNorm = vVel / math.max(0.1, vSpeed)
          local slipCos = vFwd:dot(vNorm)
          if slipCos < 0.76 and (clockMs - lastIntelMistakeAt) >= 60000 then
            M.play('phrase.intelLeaderMistake', nil, M.PRIORITY.traffic)
            lastIntelMistakeAt = clockMs
            lastIntelGripAt = clockMs
          elseif slipCos < 0.92 and (clockMs - lastIntelGripAt) >= 60000 then
            M.play('phrase.intelGripStruggle', nil, M.PRIORITY.traffic)
            lastIntelGripAt = clockMs
          end
        end
      end

      -- Incident / Hazard Radar (car stopped, spun, or heavily damaged / limping ahead)
      if vertDist < 4.0 and longDist > 10 and longDist < 200 and math.abs(latDist) <= 8.0 then
        local spun = vFwd and (vFwd:dot(pFwd) < -0.3)
        local stopped = (vSpeed < 4.0 and pSpeed > 14.0)
        local limping = (vSpeed < (pSpeed * 0.40) and pSpeed > 25.0 and vSpeed < 18.0)
        if (spun or stopped or limping) and longDist < hazardDist then
          hazardDist = longDist
          hazardAhead = v
        end
      end
    end
  end

  -- Hazard handling
  if hazardAhead then
    if not hazardActive and (clockMs - lastHazardAt) >= 20000 then
      hazardActive = true
      hazardVehicleId = hazardAhead:getID()
      lastHazardAt = clockMs

      -- Landmark-specific hazard identification using calibrated Nordschleife coordinates
      local hPos = hazardAhead:getPosition()
      local matchedClip = 'phrase.hazardAhead'
      local bestDist = 9999
      for _, lm in ipairs(LANDMARKS) do
        local d = math.sqrt((hPos.x - lm.x)^2 + (hPos.y - lm.y)^2)
        if d < lm.radius and d < bestDist then
          bestDist = d
          matchedClip = lm.id
        end
      end
      M.play(matchedClip, nil, M.PRIORITY.safety)
    end
  elseif hazardActive then
    -- Hazard cleared
    hazardActive = false
    hazardVehicleId = nil
    M.play('phrase.trackClear', nil, M.PRIORITY.safety)
  end

  -- Spotter state machine with 2-frame debounce
  local targetSpotter = nil
  if leftCount > 0 and rightCount > 0 then
    targetSpotter = 'door'
  elseif leftCount > 0 then
    targetSpotter = 'left'
  elseif rightCount > 0 then
    targetSpotter = 'right'
  end

  if targetSpotter ~= spotterActive then
    if targetSpotter ~= nil then
      overlapFrames = overlapFrames + 1
      clearFrames = 0
      -- Require 2 consecutive radar frames (200ms) of overlap before announcing
      if overlapFrames >= 2 and (clockMs - lastSpotterAt) >= 400 then
        if targetSpotter == 'door' then
          local side = (nearestOverlapLong < 0) and 'Left' or 'Right'
          local n = math.random(1, 4)
          M.play('cc4.spotter.threeWide' .. side .. '.' .. n, nil, M.PRIORITY.safety)
        elseif targetSpotter == 'left' then
          spotterWasChasing = (nearestOverlapLong > 0)
          local n = math.random(1, 5)
          M.play('cc4.spotter.carLeft.' .. n, nil, M.PRIORITY.safety)
        elseif targetSpotter == 'right' then
          spotterWasChasing = (nearestOverlapLong > 0)
          local n = math.random(1, 5)
          M.play('cc4.spotter.carRight.' .. n, nil, M.PRIORITY.safety)
        end
        spotterActive = targetSpotter
        lastSpotterAt = clockMs
        lastCadenceAt = clockMs
        overlapFrames = 0
      end
    elseif spotterActive ~= nil then
      clearFrames = clearFrames + 1
      overlapFrames = 0
      -- Require 3 consecutive frames (300ms) of clear space before announcing clear
      if clearFrames >= 3 and (clockMs - lastSpotterAt) >= 400 then
        local oppLong = nil
        if spotterOpponentId and be and be.getObjectByID then
          local oppVeh = be:getObjectByID(spotterOpponentId)
          if oppVeh and oppVeh.getPosition then
            local oppRel = oppVeh:getPosition() - pPos
            oppLong = oppRel:dot(pFwd)
          end
        end

        if oppLong ~= nil then
          if spotterWasChasing and oppLong < -2.2 then
            local n = math.random(1, 4)
            if spotterActive == 'left' then M.play('cc4.spotter.clearLeft.' .. n, nil, M.PRIORITY.safety)
            else M.play('cc4.spotter.clearRight.' .. n, nil, M.PRIORITY.safety) end
          elseif not spotterWasChasing and oppLong < -2.2 then
            local n = math.random(1, 4)
            if spotterActive == 'left' then M.play('cc4.spotter.clearLeft.' .. n, nil, M.PRIORITY.safety)
            else M.play('cc4.spotter.clearRight.' .. n, nil, M.PRIORITY.safety) end
          elseif oppLong > 2.2 then
            local n = math.random(1, 4)
            if spotterActive == 'left' then M.play('cc4.spotter.clearLeft.' .. n, nil, M.PRIORITY.safety)
            else M.play('cc4.spotter.clearRight.' .. n, nil, M.PRIORITY.safety) end
          else
            M.play('cc4.spotter.clear.' .. math.random(1, 5), nil, M.PRIORITY.safety)
          end
        else
          M.play('cc4.spotter.clear.' .. math.random(1, 5), nil, M.PRIORITY.safety)
        end
        lastSpotterAt = clockMs
        spotterActive = nil
        spotterOpponentId = nil
        clearFrames = 0
      end
    end
  else
    overlapFrames = 0
    clearFrames = 0
    if spotterActive ~= nil then
      -- Sustained side-by-side: remain quiet for driver concentration.
      -- Calm reminder at most once after 4.2 seconds:
      if (clockMs - lastCadenceAt) >= 4200 and (clockMs - lastSpotterAt) >= 4200 then
        if math.abs(gLatSignedFiltered) > 0.40 then
          M.play('cc4.spotter.holdYourLine.' .. math.random(1, 5), nil, M.PRIORITY.safety)
        else
          M.play('cc4.spotter.stillThere.' .. math.random(1, 6), nil, M.PRIORITY.safety)
        end
        lastCadenceAt = clockMs
      end
    end
  end

  -- Corner-by-Corner Ghost Delta Coaching purged in favour of authentic CC4 sector timing
end

-- G-Force Apex Silence Gate updater & Telemetry / Setup Coaching
local function updateGForce(dtReal)
  if dtReal <= 0.001 then return end
  if not be or not be.getPlayerVehicle then return end
  local pVeh = be:getPlayerVehicle(0)
  if not pVeh or not pVeh.getVelocity or not pVeh.getDirectionVector then return end

  local pVel = pVeh:getVelocity() or vec3(0, 0, 0)
  local pSpeed = pVel:length()
  local pFwd = pVeh:getDirectionVector()
  local pUp = pVeh:getDirectionVectorUp() or vec3(0, 0, 1)
  local pRight = pFwd:cross(pUp)

  local pVNorm = pSpeed > 0.1 and (pVel / pSpeed) or pFwd
  local pSlipCos = math.max(-1.0, math.min(1.0, pFwd:dot(pVNorm)))
  local slipAngle = math.acos(pSlipCos)

  if lastVel then
    local accel = (pVel - lastVel) / dtReal
    local aLong = accel:dot(pFwd)
    local aLat = accel:dot(pRight)

    local gLatInstant = math.abs(aLat) / 9.81
    local gLongInstant = aLong / 9.81
    local gLatSignedInstant = aLat / 9.81

    local alpha = math.min(1.0, dtReal * 5.0)
    gLatFiltered = gLatFiltered + (gLatInstant - gLatFiltered) * alpha
    gLongFiltered = gLongFiltered + (gLongInstant - gLongFiltered) * alpha
    gLatSignedFiltered = gLatSignedFiltered + (gLatSignedInstant - gLatSignedFiltered) * alpha

    if gLatFiltered > GATE_LAT_ENTER or gLongFiltered < GATE_LONG_ENTER then
      isHighG = true
      straightSince = -1e9
    elseif gLatFiltered < GATE_LAT_RELEASE and gLongFiltered > GATE_LONG_RELEASE then
      if straightSince < 0 then
        straightSince = clockMs
      elseif (clockMs - straightSince) >= GATE_RELEASE_MS then
        isHighG = false
      end
    else
      -- Hysteresis band: hold the current state and cancel a pending release.
      straightSince = -1e9
    end

    -- Continuous telemetry recording (for incident post-mortems)
    recordTelemetry(pSpeed, aLong, aLat, gLatSignedInstant, slipAngle, minOpponentDist)

    -- In-Cockpit Setup Coaching (Live TC / Brake Bias Directives)
    if not isHighG and not isBroadcastMode() and pSpeed > 16.0 then
      -- 1. Oversteer on Power -> Suggest TC Up
      if aLong > 1.2 and slipAngle > 0.20 and math.abs(gLatSignedFiltered) > 0.40 then
        if (clockMs - lastWheelspinAt) > 1500 then
          recentWheelspinCount = recentWheelspinCount + 1
          lastWheelspinAt = clockMs
          if recentWheelspinCount >= 2 and (clockMs - lastTcAdviceAt) >= 60000 then
            M.play('phrase.setupTcUp', nil, M.PRIORITY.pace)
            lastTcAdviceAt = clockMs
            recentWheelspinCount = 0
          end
        end
      end

      -- 2. Front lockup under heavy threshold braking -> Suggest Brake Bias Rearward
      if aLong < -7.5 and slipAngle > 0.18 and math.abs(gLatSignedFiltered) < 0.35 then
        if (clockMs - lastFrontLockupAt) > 2000 then
          recentFrontLockupCount = recentFrontLockupCount + 1
          lastFrontLockupAt = clockMs
          if recentFrontLockupCount >= 2 and (clockMs - lastBrakeBiasAdviceAt) >= 60000 then
            M.play('phrase.setupBrakeBiasRear', nil, M.PRIORITY.pace)
            lastBrakeBiasAdviceAt = clockMs
            recentFrontLockupCount = 0
          end
        end
      end

      -- 3. Trail-braking instability (rear stepping out on entry) -> Suggest Brake Bias Forward
      if aLong < -3.0 and math.abs(gLatSignedInstant) > 0.85 and slipAngle > 0.18 then
        if (clockMs - lastBrakeBiasAdviceAt) >= 60000 then
          M.play('phrase.setupBrakeBiasFront', nil, M.PRIORITY.pace)
          lastBrakeBiasAdviceAt = clockMs
        end
      end
    end
  end
  lastVel = pVel
end

-- Telemetry Bridge API (Called by UI context builder or vehicle streams)
function M.updateTelemetry(data)
  if type(data) ~= 'table' then return end
  if data.waterTemp ~= nil then latestTelemetry.waterTemp = tonumber(data.waterTemp) end
  if data.tyreTempMax ~= nil then latestTelemetry.tyreTempMax = tonumber(data.tyreTempMax) end
  if data.fuelPct ~= nil then latestTelemetry.fuelPct = tonumber(data.fuelPct) end
end

-- Driver Push-to-Talk / Query API
function M.queryRadio(intent)
  if not enabled then return end
  intent = intent or 'tap'

  -- Trigger UI hooks for HUD updates if active
  if guihooks and guihooks.trigger then
    if intent == 'hold' then
      guihooks.trigger('GT3RadioQueryCheck')
    elseif intent == 'pace' or intent == 'triple' then
      guihooks.trigger('GT3RadioQueryPace')
    elseif intent == 'health' or intent == 'double' then
      guihooks.trigger('GT3RadioQueryHealth')
    elseif intent == 'fuel' then
      guihooks.trigger('GT3RadioQueryFuel')
    elseif intent == 'gap' then
      guihooks.trigger('GT3RadioQueryGap')
    else
      guihooks.trigger('GT3RadioQueryStatus')
    end
  end

  local pVeh = be:getPlayerVehicle(0)
  local pVehId = pVeh and pVeh:getID()
  local mId = gameplay_missions_missionManager and gameplay_missions_missionManager.getForegroundMissionId()
  local m = mId and gameplay_missions_missions and gameplay_missions_missions.getMissionById(mId)
  local script = m and m.script

  if intent == 'hold' then
    M.play('phrase.radioSolid', nil, M.PRIORITY.pace)
    return
  end

  if intent == 'pace' or intent == 'triple' then
    local isPurple = false
    if script and script.timing and pVehId and script.timing[pVehId] then
      local t = script.timing[pVehId]
      if t.sectorBest and #t.sectorBest > 0 then
        isPurple = true
      end
    end
    if isPurple then
      local n = math.random(1, 3)
      M.play('cc4.sector.s1Purple.' .. n, nil, M.PRIORITY.pace)
    else
      local n = math.random(1, 4)
      M.play('cc4.lap.paceGood.' .. n, nil, M.PRIORITY.pace)
    end
    return
  end

  if intent == 'health' or intent == 'double' then
    local obj = pVehId and map and map.objects and map.objects[pVehId]
    local damageVal = obj and obj.damage or 0
    if damageVal > 80 then
      local n = math.random(1, 2)
      M.play('cc4.dmg.severeAero.' .. n, nil, M.PRIORITY.pace)
    elseif damageVal > 25 then
      local n = math.random(1, 3)
      M.play('cc4.dmg.minorAero.' .. n, nil, M.PRIORITY.pace)
    elseif latestTelemetry.waterTemp and latestTelemetry.waterTemp > 103 then
      M.play('phrase.engineHot', nil, M.PRIORITY.pace)
    else
      local n = math.random(1, 3)
      M.play('cc4.dmg.noDamage.' .. n, nil, M.PRIORITY.pace)
    end
    return
  end

  if intent == 'fuel' then
    if latestTelemetry.fuelPct and latestTelemetry.fuelPct < 0.20 then
      M.play('phrase.radioQueryFuelTight', nil, M.PRIORITY.pace)
    else
      M.play('phrase.radioQueryFuelGood', nil, M.PRIORITY.pace)
    end
    return
  end

  if intent == 'tyres' then
    if latestTelemetry.tyreTempMax and latestTelemetry.tyreTempMax > 105 then
      M.play('phrase.tyresHot', nil, M.PRIORITY.pace)
    elseif latestTelemetry.tyreTempMax and latestTelemetry.tyreTempMax < 68 then
      M.play('phrase.tyreCold', nil, M.PRIORITY.pace)
    else
      M.play('phrase.tyresOptimum', nil, M.PRIORITY.pace)
    end
    return
  end

  -- Default / 'tap' or 'gap':
  -- If a spin / incident occurred recently (within 14 seconds), driver is asking "What happened?"
  if (clockMs - lastIncidentAt) < 14000 and pendingDiagnosis then
    local diag = pendingDiagnosis
    pendingDiagnosis = nil
    diagnosisSpoken = true
    M.play(diag, nil, M.PRIORITY.pace)
    return
  end

  -- Race Situation Brief
  local pos = 1
  local gapAheadM = 9999
  local gapBehindM = 9999
  if script and script.progressTracker and script.progressTracker.cars and pVehId then
    local pCar = script.progressTracker.cars[pVehId]
    if pCar and pCar.station then
      local pStation = pCar.station
      local aheadStation = 999999
      local behindStation = -999999
      for vId, car in pairs(script.progressTracker.cars) do
        if vId ~= pVehId and car.station then
          if car.station > pStation then
            pos = pos + 1
            if car.station < aheadStation then
              aheadStation = car.station
              gapAheadM = car.station - pStation
            end
          else
            if car.station > behindStation then
              behindStation = car.station
              gapBehindM = pStation - car.station
            end
          end
        end
      end
    end
  end

  if pos >= 1 and pos <= 5 then
    M.play('phrase.p' .. pos, nil, M.PRIORITY.pace)
  else
    M.play('phrase.radioSolid', nil, M.PRIORITY.pace)
  end
end

-- Input binding receiver
function M.onRadioQueryInput(down)
  local isDown = (down == true or down == 1 or (type(down) == 'number' and down > 0.2))
  if isDown then
    if not isQueryKeyDown then
      isQueryKeyDown = true
      lastQueryTapAt = clockMs
      holdTriggered = false
    end
  else
    if isQueryKeyDown then
      isQueryKeyDown = false
      if holdTriggered then
        queryTapCount = 0
        M.pendingQueryAt = nil
      else
        local duration = clockMs - lastQueryTapAt
        if duration >= 650 then
          M.queryRadio('hold')
          queryTapCount = 0
          M.pendingQueryAt = nil
        else
          queryTapCount = queryTapCount + 1
          if queryTapCount == 1 then
            M.pendingQueryAt = clockMs + 320
          elseif queryTapCount == 2 then
            M.pendingQueryAt = clockMs + 280
          elseif queryTapCount >= 3 then
            M.queryRadio('triple')
            queryTapCount = 0
            M.pendingQueryAt = nil
          end
        end
      end
    end
  end
end

-- In-Cockpit Setup Change Acknowledgment (TC / ABS / Bias / Map)
function M.onSetupChange(param, value)
  if not enabled then return end
  pendingSetupParam = param
  pendingSetupAt = clockMs + 450
  if guihooks and guihooks.trigger then
    guihooks.trigger('GT3SetupChanged', { param = param, value = value })
  end
end

-- Per-frame pump. One clip at a time, so a phrase never overlaps itself.
function M.onUpdate(dtReal)
  clockMs = clockMs + math.max(0, (dtReal or 0) * 1000)
  updateGForce(dtReal or 0)
  updateSpotter(dtReal or 0)
  releaseDeferredCalls()

  -- Setup adjustment debounce processor
  if pendingSetupParam and clockMs >= pendingSetupAt then
    local p = pendingSetupParam
    pendingSetupParam = nil
    -- Broadcast is a race-control feed; control-position chatter stays out.
    if not isBroadcastMode() then
      if p == 'tc' then
        M.play('phrase.ackTc', nil, M.PRIORITY.pace)
      elseif p == 'abs' then
        M.play('phrase.ackAbs', nil, M.PRIORITY.pace)
      elseif p == 'bias' or p == 'brakeBias' then
        M.play('phrase.ackBrakeBias', nil, M.PRIORITY.pace)
      elseif p == 'map' then
        M.play('phrase.ackMap', nil, M.PRIORITY.pace)
      end
    end
  end

  if isQueryKeyDown and not holdTriggered and (clockMs - lastQueryTapAt) >= 650 then
    holdTriggered = true
    queryTapCount = 0
    M.pendingQueryAt = nil
    M.queryRadio('hold')
  end

  if M.pendingQueryAt and clockMs >= M.pendingQueryAt then
    local count = queryTapCount
    M.pendingQueryAt = nil
    queryTapCount = 0
    if count == 1 then
      M.queryRadio('tap')
    elseif count == 2 then
      M.queryRadio('double')
    end
  end

  if type(playing) == 'table' then
    if clockMs < (playing.endsAt or 0) then return end
    stopPlaying()
    gapUntil = clockMs + (#queue > 0 and 20 or 350)
    return
  elseif playing ~= nil then
    stopPlaying()
    return
  end

  if clockMs < gapUntil then return end
  if #queue == 0 then return end
  if not enabled or clockMs < mutedUntil then
    clearQueue()
    return
  end

  local clip = table.remove(queue, 1)

  -- Guarantee single-channel exclusivity
  stopPlaying()

  local channelId = nil
  local ok, err = pcall(function()
    channelId = Engine.Audio.intercomPlayPacenote({ filename = clip.path })
  end)
  if not ok then
    errorCount = errorCount + 1
    log('E', logTag, 'intercomPlayPacenote failed: ' .. tostring(err))
    return
  end
  if channelId == nil then
    errorCount = errorCount + 1
    log('E', logTag, 'intercomPlayPacenote returned no channel for ' .. clip.path)
    return
  end

  playCount = playCount + 1
  if playCount <= 12 then
    log('I', logTag, string.format('playing %s (%.0f ms, channel %s)', clip.path, clip.ms, tostring(channelId)))
  end
  local tail = (clip.id == 'radio_start' or clip.id == 'radio_end') and 0 or TAIL_MS
  applyAudioDucking()
  playing = {
    id = clip.id,
    channelId = channelId,
    endsAt = clockMs + clip.ms + tail,
    priority = clip.priority or 0,
  }
  if guihooks and guihooks.trigger and clip.id ~= 'radio_start' and clip.id ~= 'radio_end' then
    local isSpot = isUrgentSafetyOrSpotter({ clip.id })
    guihooks.trigger('GT3RadioTransmission', { active = true, id = clip.id, role = isSpot and 'SPOTTER' or 'ENG' })
  end
  emitStatus()
end

return M
