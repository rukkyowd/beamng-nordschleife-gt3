-- Incident recorder for the GT3 race AI.
-- Keeps the last 10 s of driver state at 4 Hz in a ring buffer. When damage
-- arrives, the car retires, or the ground grip drops at speed (the car has
-- left the paved surface), update returns the GT3-Incident lines to log: one
-- header and one line per sample, oldest first. Pure Lua, no engine calls.
local M = {}
local SAMPLES = 40
local SAMPLE_STEP = .25
local DAMAGE_RISE = 25
local RISE_WINDOW = 1
local DUMP_GAP = .9
local SURFACE_DROP = .72
local SURFACE_COOLDOWN = 3
local SURFACE_MIN_KMH = 50
local function clear(inc)
  inc.clock = 0
  inc.ring = {}
  inc.count = 0
  inc.elapsed = 0
  inc.damage = nil
  inc.rise = 0
  inc.riseClock = nil
  inc.damageState = nil
  inc.dumpClock = nil
  inc.retiredLogged = nil
  inc.grip = nil
  inc.surfaceDrop = nil
  inc.surfaceClock = nil
end
M.reset = clear
-- s fields: id, kmh, target (m/s), throttle, brake, steering, offset (m),
-- mode, reason, grip (ground friction), up (body up z), yaw (rad/s), damage,
-- damageState, retired. Returns an array of lines when a dump is due.
function M.update(inc, dt, s)
  if not inc.ring then clear(inc) end
  inc.clock = inc.clock + dt
  inc.elapsed = inc.elapsed + dt
  if inc.elapsed >= SAMPLE_STEP then
    inc.elapsed = inc.elapsed - SAMPLE_STEP
    local sample = {t = inc.clock, kmh = s.kmh or 0, target = (s.target or 0) * 3.6,
      throttle = s.throttle or 0, brake = s.brake or 0, steering = s.steering or 0,
      offset = s.offset or 0, mode = tostring(s.mode or '-'),
      reason = tostring(s.reason or '-'), grip = s.grip or 0, up = s.up or 0,
      yaw = s.yaw or 0, damage = tonumber(s.damage) or 0}
    inc.count = inc.count + 1
    inc.ring[((inc.count - 1) % SAMPLES) + 1] = sample
    -- A sudden drop in the ground friction at speed is the first sign of a
    -- run-off, the event before most solo crashes.
    local lastGrip = inc.grip
    inc.grip = sample.grip
    if lastGrip and sample.grip > 0 and lastGrip > 0
      and sample.grip < lastGrip * SURFACE_DROP and sample.kmh > SURFACE_MIN_KMH then
      inc.surfaceDrop = true
    end
  end
  local damage = tonumber(s.damage) or 0
  local base = inc.damage
  local rise = base and math.max(0, damage - base) or 0
  inc.damage = damage
  -- Damage can arrive over several health ticks. Hold the sum until 1 s
  -- passes with no new damage, so a scrape is reported like a single hit.
  if inc.riseClock and inc.clock - inc.riseClock > RISE_WINDOW then inc.rise = 0 end
  inc.rise = inc.rise + rise
  if rise > 0 then inc.riseClock = inc.clock end
  local trigger, shownRise = nil, rise
  if s.retired then
    if not inc.retiredLogged then
      inc.retiredLogged = true
      trigger = 'retire:' .. tostring(s.retired)
      shownRise = inc.rise
    end
  elseif s.damageState and s.damageState ~= inc.damageState then
    trigger = 'damage:' .. tostring(s.damageState)
  elseif inc.rise >= DAMAGE_RISE and (not inc.dumpClock or inc.clock - inc.dumpClock >= DUMP_GAP) then
    shownRise = inc.rise
    trigger = string.format('impact+%.0f', inc.rise)
  elseif inc.surfaceDrop and (not inc.surfaceClock or inc.clock - inc.surfaceClock >= SURFACE_COOLDOWN) then
    inc.surfaceClock = inc.clock
    trigger = 'surface_drop'
  end
  inc.surfaceDrop = nil
  inc.damageState = s.damageState
  if not trigger then return nil end
  inc.dumpClock = inc.clock
  inc.rise = 0
  local ring = inc.ring
  local len = math.min(inc.count, #ring)
  local first = len > 0 and ring[((inc.count - len) % #ring) + 1] or nil
  local lines = {string.format('car %d %s at %.0f km/h; damage %.0f (%+.0f); %d samples in %.1f s',
    s.id or 0, trigger, s.kmh or 0, damage, shownRise, len, first and (inc.clock - first.t) or 0)}
  for k = inc.count - len + 1, inc.count do
    local p = ring[((k - 1) % #ring) + 1]
    if p then
      lines[#lines + 1] = string.format('car %d t=%+.2f kmh=%.0f tgt=%.0f thr=%.2f brk=%.2f str=%+.2f off=%+.1f up=%.2f yaw=%+.2f grip=%.2f dmg=%.0f mode=%s reason=%s',
        s.id or 0, p.t - inc.clock, p.kmh, p.target, p.throttle, p.brake, p.steering,
        p.offset, p.up, p.yaw, p.grip, p.damage, p.mode, p.reason)
    end
  end
  return lines
end
return M
