-- gt3HudDemo.lua  (TEST ONLY - not loaded by modScript.lua)
-- Publishes a simulated field on GT3RaceState at 10 Hz so the new HUD can be checked in-game
-- before the real Phase A/B publisher exists. NOT verified in-game: written against the documented
-- GE hooks (onUpdate) and guihooks.trigger. Drop into lua/ge/extensions/, then in the GE console:
--   extensions.load('gt3HudDemo'); gt3HudDemo.start()      -- show the HUD
--   gt3HudDemo.stop()                                      -- feed stops, HUD falls back to "awaiting feed"
local M = {}
local running, t, acc = false, 0, 0
local lap, laps = 2, 4
local names = {
  {'M. JAGER',9,'DE'},{'L. MORETTI',5,'IT'},{'T. CARTER',11,'GB'},{'R. VOSS',48,'DE'},
  {'K. BURTON',22,'GB'},{'A. MILLER',24,'US'},{'J. DAY',20,'AU'},{'R. SIEG',12,'DE'}
}
local cars = {}
for i, n in ipairs(names) do
  cars[i] = {id = 1000 + i, name = n[1], no = n[2], cc = n[3], prog = 0.5 - i * 0.012, pace = 1 - i * 0.0012, best = 492 + i * 0.7}
end

local function payload()
  local order = {}
  for i, c in ipairs(cars) do order[i] = c end
  table.sort(order, function(a, b) return a.prog > b.prog end)
  local standings = {}
  for i, c in ipairs(order) do
    standings[i] = {id = c.id, pos = i, no = c.no, name = c.name, cc = c.cc,
      lapFrac = c.prog % 1, gap = (order[1].prog - c.prog) * 520, bestLap = c.best}
  end
  return {
    session = {track = 'Nordschleife', series = 'GT3', name = 'Race 01', lap = lap, laps = laps,
      sessionTime = t, state = 'racing', cars = #cars, nodeCount = 1039},
    flags = {session = 'green'},
    playerId = cars[4].id,
    standings = standings,
    vehicles = {},
    events = {{t = 1, text = 'GREEN FLAG - GT3 FIELD UNLEASHED'}},
  }
end

function M.start() running = true; t = 1008 end
function M.stop() running = false end

function M.onUpdate(dtReal, dtSim, dtRaw)
  if not running then return end
  t = t + dtReal
  for _, c in ipairs(cars) do c.prog = c.prog + 0.00022 * c.pace * (dtReal * 10) end
  acc = acc + dtReal
  if acc >= 0.1 then
    acc = 0
    guihooks.trigger('GT3RaceState', payload())
  end
end

return M
