/* GT3 Race Control publisher - payload and local-yellow contract tests.
 *
 * The mission script is not touched by the overhaul: gt3RaceControl.lua owns
 * the session finish fields, the AI-mode hint, the local yellow flag and the
 * focused pilot polling budget. These are source-level guardrails, not a Lua
 * interpreter, plus a small readable mirror of the yellow state machine so the
 * 3 s / 5 s hysteresis and the grid/finish exclusions are actually exercised.
 *
 * No BeamNG and no browser required.
 */
'use strict';

var fs = require('fs');
var path = require('path');

var LUA = path.join(__dirname, '..', 'lua', 'ge', 'extensions', 'gt3RaceControl.lua');
var src = fs.readFileSync(LUA, 'utf8');

var passed = 0;
var failed = 0;
var failures = [];

function test(name, fn) {
  try {
    fn();
    passed++;
    console.log('  ok   ' + name);
  } catch (e) {
    failed++;
    failures.push({ name: name, error: e });
    console.log('  FAIL ' + name + '\n         ' + (e && e.message ? e.message : e));
  }
}

function assert(cond, msg) {
  if (!cond) throw new Error(msg || 'assertion failed');
}

function assertMatch(re, msg) {
  if (!re.test(src)) throw new Error(msg + ' (missing ' + re + ')');
}

function assertNoMatch(re, msg) {
  if (re.test(src)) throw new Error(msg + ' (unexpected ' + re + ')');
}

/* ------------------------------------------------------- yellow mirror model */

var YELLOW_STOP_KPH = 8;
var YELLOW_CLEAR_KPH = 15;
var YELLOW_STOP_HOLD_S = 3;
var YELLOW_CLEAR_HOLD_S = 5;
var YELLOW_MIN_RACE_TIME_S = 15;
var YELLOW_MAX_S = 45;

// Mirrors updateYellow() in gt3RaceControl.lua: only the decisions, no Lua.
function makeYellow() {
  return { active: false, stoppedSince: {}, watch: {}, clearSince: null, startedAt: null, events: [] };
}

function stepYellow(y, cars, stateName, t) {
  var canFlag = stateName === 'racing' && t > YELLOW_MIN_RACE_TIME_S;
  var stopped = {};

  if (canFlag) {
    cars.forEach(function (c) {
      if (!c.finished && c.speed < YELLOW_STOP_KPH) stopped[c.id] = true;
    });
  }

  Object.keys(stopped).forEach(function (id) {
    if (y.stoppedSince[id] == null) y.stoppedSince[id] = t;
  });
  Object.keys(y.stoppedSince).forEach(function (id) {
    if (!stopped[id]) delete y.stoppedSince[id];
  });

  var triggered = !y.active && Object.keys(stopped).some(function (id) {
    return t - y.stoppedSince[id] >= YELLOW_STOP_HOLD_S;
  });

  if (triggered) {
    y.active = true;
    y.clearSince = null;
    y.startedAt = t;
    y.watch = {};
    Object.keys(stopped).forEach(function (id) { y.watch[id] = true; });
    y.events.push('yellow');
  }

  if (!y.active) return y;

  if (!canFlag) {
    y.active = false;
    y.watch = {};
    y.clearSince = null;
    return y;
  }

  var finished = {};
  cars.forEach(function (c) { if (c.finished) finished[c.id] = true; });
  Object.keys(stopped).forEach(function (id) { y.watch[id] = true; });

  var stillSlow = false;
  Object.keys(y.watch).forEach(function (id) {
    var car = cars.filter(function (c) { return String(c.id) === String(id); })[0];
    if (!car || car.speed > YELLOW_CLEAR_KPH || finished[car.id]) delete y.watch[id];
    else stillSlow = true;
  });

  if (stillSlow && t - (y.startedAt == null ? t : y.startedAt) < YELLOW_MAX_S) {
    y.clearSince = null;
  } else if (stillSlow) {
    y.active = false;
    y.watch = {};
    y.clearSince = null;
    y.startedAt = null;
    y.events.push('green');
  } else {
    if (y.clearSince == null) y.clearSince = t;
    if (t - y.clearSince >= YELLOW_CLEAR_HOLD_S) {
      y.active = false;
      y.watch = {};
      y.clearSince = null;
      y.events.push('green');
    }
  }
  return y;
}

/* --------------------------------------------------------------------- tests */

test('session carries finish time, state booleans and the AI-mode hint', function () {
  assertMatch(/local sessionFinished = stateName == 'finished'/, 'finished state is derived once');
  assertMatch(/sessionFinished/, 'session.finished uses the derived state');
  assertMatch(/finishTime = finishTime/, 'session.finishTime is published');
  assertMatch(/finishTime = playerV and playerV\.totalTime/, 'finish time prefers the player total');
  assertMatch(/finishTime == nil and sessionFinished/, 'finished player without a total falls back to race time');
  assertMatch(/green = stateName == 'racing'/, 'session.green only while racing');
  assertMatch(/aiMode = playerV ~= nil and playerV\.aiControlled == true/, 'session.aiMode comes from the player row');
});

test('player and standings rows expose aiControlled / finished / totalTime', function () {
  assertMatch(/aiControlled = v\.aiControlled == true/, 'standings aiControlled');
  assertMatch(/finished = v\.finished == true/, 'standings finished');
  assertMatch(/totalTime = v\.totalTime/, 'standings totalTime');
  assertMatch(/aiControlled = playerV\.aiControlled == true/, 'player aiControlled');
  assertMatch(/finished = playerV\.finished == true/, 'player finished');
  assertMatch(/totalTime = playerV\.totalTime/, 'player totalTime');
});

test('yellow flags publish local/sector/text and preserve green/cheq', function () {
  assertMatch(/session = 'yellow'/, 'yellow session flag');
  assertMatch(/(\['local'\]|local)\s*=\s*true/, 'local yellow marker');
  assertMatch(/sector = localYellow\.sector/, 'yellow sector');
  assertMatch(/text = localYellow\.text/, 'yellow text');
  assertMatch(/session = 'cheq'/, 'chequered flag preserved');
  assertMatch(/session = 'green'/, 'green flag preserved');
  assertMatch(/localYellow and localYellow\.active/, 'yellow only overrides a racing green');
});

test('yellow and green transitions push keyed events', function () {
  assertMatch(/pushEvent\(events,\s*string\.format\('yellow:%s:%d'/, 'yellow event keyed by car + stop episode');
  assertMatch(/'yellow',\s*playerLap\)/, 'yellow event carries the player lap');
  assertMatch(/pushEvent\(events,\s*string\.format\('green:yellow:%d'/, 'green clear event keyed by yellow episode');
  assertMatch(/'green',\s*playerLap\)/, 'green event carries the player lap');
  assertMatch(/y\.stoppedEp\[id\] = \(y\.stoppedEp\[id\] or 0\) \+ 1/, 'a repeat yellow needs a new stop episode');
});

test('every event carries a stable key and the relevant lap', function () {
  assertMatch(/list\[#list \+ 1\] = \{ t = eventSeq, type = kind or 'race', text = text, key = key, lap = lap \}/,
    'pushEvent writes t/type/text/key/lap');
  assertMatch(/'CHEQUERED FLAG[^\n]*'finish', lap\)/, 'chequered event has a lap');
  assertMatch(/'BLUE FLAG[^\n]*'flag', playerV\.lap\)/, 'blue event has the player lap');
});

test('yellow constants encode 8/15 km/h and the 3 s / 5 s hysteresis', function () {
  assertMatch(/YELLOW_STOP_KPH = 8\b/, 'stop threshold');
  assertMatch(/YELLOW_CLEAR_KPH = 15\b/, 'clear threshold');
  assertMatch(/YELLOW_STOP_HOLD_S = 3\b/, '3 s stopped before yellow');
  assertMatch(/YELLOW_CLEAR_HOLD_S = 5\b/, '5 s clear hold');
  assertMatch(/YELLOW_MIN_RACE_TIME_S = 15\b/, 'no yellow in the first 15 s');
  assertMatch(/stateName == 'racing' and raceTime > YELLOW_MIN_RACE_TIME_S/, 'race must be running');
  assertMatch(/not c\.dnf and not c\.finished and not y\.served\[c\.id\] and speed < YELLOW_STOP_KPH/,
    'retired, finished and already flagged cars cannot start a yellow');
});

test('pilot polling is focused car + immediate neighbours, at most three', function () {
  var start = src.indexOf('local function focusedPilotIds');
  assert(start !== -1, 'focusedPilotIds exists');
  var end = src.indexOf('\nend', start);
  var body = src.slice(start, end);
  var calls = body.match(/\badd\(/g) || [];
  assert(calls.length === 4, 'one add() declaration + exactly three ids, got ' + calls.length);
  assertMatch(/add\(focus\)/, 'focused car requested');
  assertMatch(/add\(byPos\[pos\s*-\s*1\]\)/, 'car ahead requested');
  assertMatch(/add\(byPos\[pos\s*\+\s*1\]\)/, 'car behind requested');
  assertMatch(/state\.focusedVehicleId/, 'focus comes from focusedVehicleId');
  assertMatch(/if not focus or not byId\[focus\] then[\s\S]*?v\.isPlayer/, 'fallback to the player vehicle');
  assertMatch(/focus\s*=\s*vehicles\[1\] and vehicles\[1\]\.id/, 'final fallback is the first vehicle');
});

test('pilot polling skips inactive/finished sessions and guards queueLuaCommand', function () {
  assertMatch(/if not state\.raceActive or state\.state\s*==\s*'finished' then return end/, 'skip parked sessions');
  assertMatch(/pcall\(vehicle\.queueLuaCommand,\s*vehicle,/, 'queueLuaCommand is wrapped in pcall');
  assertNoMatch(/for _,v in ipairs\(state\.vehicles or \{\}\) do[\s\S]{0,200}queueLuaCommand/, 'no every-car request loop');
});

test('there is exactly one bridgePrev state table', function () {
  var decls = src.match(/\blocal\s+bridgePrev\b/g) || [];
  assert(decls.length === 1, 'expected one bridgePrev declaration, got ' + decls.length);
  assertNoMatch(/\beventKey\b/, 'stale eventKey field removed');
  assertNoMatch(/\bticker\s*=/, 'stale ticker field removed');
});

test('yellow mirror: 3 s stopped, not before start, finished cars excluded', function () {
  // A car stopped from t=16 needs until t=19 to trigger.
  var y = makeYellow();
  var cars = [{ id: 7, speed: 1 }];
  stepYellow(y, cars, 'racing', 16);
  stepYellow(y, cars, 'racing', 18.9);
  assertEqualFalse(y.active, 'no yellow after 2.9 s');
  stepYellow(y, cars, 'racing', 19);
  assertEqualTrue(y.active, 'yellow after 3 s');
  if (y.events.join(',') !== 'yellow') throw new Error('expected one yellow event, got ' + y.events);

  // Grid and finished cars are never stopped cars.
  var grid = makeYellow();
  for (var t = 0; t <= 20; t += 1) stepYellow(grid, [{ id: 7, speed: 0 }], 'grid', t);
  assertEqualFalse(grid.active, 'grid car does not trigger yellow');

  var done = makeYellow();
  for (var d = 0; d <= 20; d += 1) stepYellow(done, [{ id: 7, speed: 0, finished: true }], 'racing', d);
  assertEqualFalse(done.active, 'finished car does not trigger yellow');
});

test('yellow mirror: 5 s clear after every watched car is above 15 km/h or gone', function () {
  var y = makeYellow();
  stepYellow(y, [{ id: 7, speed: 0 }], 'racing', 20);
  stepYellow(y, [{ id: 7, speed: 0 }], 'racing', 23);
  assertEqualTrue(y.active, 'yellow active');

  // 10 km/h is above the 8 km/h stop threshold but below the 15 km/h clear one.
  stepYellow(y, [{ id: 7, speed: 10 }], 'racing', 24);
  stepYellow(y, [{ id: 7, speed: 10 }], 'racing', 30);
  assertEqualTrue(y.active, 'slow car below 15 km/h holds the yellow');

  stepYellow(y, [{ id: 7, speed: 20 }], 'racing', 30.5);
  stepYellow(y, [{ id: 7, speed: 20 }], 'racing', 35.4);
  assertEqualTrue(y.active, 'still yellow before the 5 s clear hold');
  stepYellow(y, [{ id: 7, speed: 20 }], 'racing', 35.5);
  assertEqualFalse(y.active, 'yellow clears after 5 s');
  if (y.events.join(',') !== 'yellow,green') throw new Error('expected yellow then green, got ' + y.events);

  // A car that disappears also starts the clear clock.
  var gone = makeYellow();
  stepYellow(gone, [{ id: 7, speed: 0 }], 'racing', 20);
  stepYellow(gone, [{ id: 7, speed: 0 }], 'racing', 23);
  stepYellow(gone, [], 'racing', 24);
  stepYellow(gone, [], 'racing', 28.9);
  assertEqualTrue(gone.active, 'gone car still holds for 5 s');
  stepYellow(gone, [], 'racing', 29);
  assertEqualFalse(gone.active, 'gone car clears after 5 s');
});

test('yellow mirror: a finish drops the local yellow instead of calling green', function () {
  var y = makeYellow();
  stepYellow(y, [{ id: 7, speed: 0 }], 'racing', 20);
  stepYellow(y, [{ id: 7, speed: 0 }], 'racing', 23);
  assertEqualTrue(y.active, 'yellow active before the flag');
  stepYellow(y, [{ id: 7, speed: 0 }], 'finished', 24);
  assertEqualFalse(y.active, 'finish drops the yellow');
  if (y.events.join(',') !== 'yellow') throw new Error('no green event after the finish, got ' + y.events);
});

test('yellow mirror: a wreck that never moves again clears on the 45 s cap', function () {
  var y = makeYellow();
  var cars = [{ id: 7, speed: 0 }];
  stepYellow(y, cars, 'racing', 20);
  stepYellow(y, cars, 'racing', 23);
  assertEqualTrue(y.active, 'yellow after 3 s stopped');

  stepYellow(y, cars, 'racing', 67.9);
  assertEqualTrue(y.active, 'a car stuck at 0 km/h holds the flag below the cap');

  stepYellow(y, cars, 'racing', 68);
  assertEqualFalse(y.active, 'the cap ends a yellow nobody can clear');
  if (y.events.join(',') !== 'yellow,green') throw new Error('expected yellow then green, got ' + y.events);

  // The saved car keeps racing: no stale watch entry holds a new yellow.
  stepYellow(y, [{ id: 7, speed: 40 }], 'racing', 70);
  assertEqualTrue(y.watch === undefined || Object.keys(y.watch).length === 0, 'watch list emptied');
});

test('yellow mirror: a finished car cannot hold the local yellow', function () {
  var y = makeYellow();
  stepYellow(y, [{ id: 7, speed: 0 }], 'racing', 20);
  stepYellow(y, [{ id: 7, speed: 0 }], 'racing', 23);
  assertEqualTrue(y.active, 'yellow active');

  // The wreck is recovered; a finisher is parked in the pits at walking pace.
  var field = [{ id: 7, speed: 40 }, { id: 9, speed: 6, finished: true }];
  stepYellow(y, field, 'racing', 30);
  stepYellow(y, field, 'racing', 34.9);
  assertEqualTrue(y.active, 'still clearing during the 5 s hold');
  stepYellow(y, field, 'racing', 35);
  assertEqualFalse(y.active, 'a car that took the flag does not hold the yellow');
});

test('yellow source: wreck cap, finished exclusion and one green path', function () {
  assertMatch(/YELLOW_MAX_S = 45\b/, '45 s cap on a local yellow');
  assertMatch(/y\.startedAt = raceTime/, 'the cap counts from the yellow coming out');
  assertMatch(/if not speed or finished\[id\] then/, 'finished cars cannot hold the flag');
  assertMatch(/local function endYellow\(events, text, playerLap\)/, 'one exit path sets the flag state');
  assertMatch(/endYellow\(events, 'GREEN FLAG/, 'both clears go through endYellow');
  assertMatch(/YELLOW TIME LIMIT/, 'the time-limit clear is distinguishable');
});

function assertEqualTrue(v, msg) { if (v !== true) throw new Error(msg + ': expected true'); }
function assertEqualFalse(v, msg) { if (v !== false) throw new Error(msg + ': expected false'); }

/* -------------------------------------------------------------------- report */

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
if (failed) {
  failures.forEach(function (f) {
    console.log('FAILED: ' + f.name);
    if (f.error && f.error.stack) console.log(f.error.stack);
  });
  process.exit(1);
}
