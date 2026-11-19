#!/usr/bin/env node
/*
 * test_gt3_crewchief.js
 * --------------------------------------------------------------------------
 * Pure-logic tests for the GT3 Crew Chief director and phrasebook, plus an
 * asset audit that every clip id referenced in app.js exists in the shipped
 * pack manifest. No BeamNG and no browser required.
 *
 *   node tools/test_gt3_crewchief.js
 *   node tools/test_gt3_crewchief.js --verbose
 */
'use strict';

var fs = require('fs');
var path = require('path');

var MOD_ROOT = path.resolve(__dirname, '..');
var APP_DIR = path.join(MOD_ROOT, 'ui/modules/apps/GT3CrewChief');
var PACK_DIR = path.join(APP_DIR, 'audio/crewchief_en');

/* app.js expects a browser-ish global and registers an Angular directive. */
global.window = global;
global.angular = { module: function () { return { directive: function () {} }; } };

var CC = require(path.join(APP_DIR, 'app.js'));

var failures = 0, passed = 0;
function test(name, fn) {
  try { fn(); passed++; console.log('  ok   ' + name); }
  catch (e) { failures++; console.log('  FAIL ' + name + '\n         ' + e.message); }
}
function eq(actual, expected, what) {
  if (actual !== expected) {
    throw new Error((what || 'value') + ': expected ' + JSON.stringify(expected) +
                    ', got ' + JSON.stringify(actual));
  }
}
function deepEq(actual, expected, what) {
  eq(JSON.stringify(actual), JSON.stringify(expected), what);
}
function ok(cond, what) { if (!cond) throw new Error(what || 'expected truthy'); }

function makeState(o) {
  o = o || {};
  var pos = o.pos !== undefined ? o.pos : 3;
  var interval = o.interval !== undefined ? o.interval : 4.0;
  return {
    version: 4,
    session: {
      state: o.state || 'racing',
      lap: o.lap !== undefined ? o.lap : 1,
      laps: o.laps !== undefined ? o.laps : 3,
      sessionTime: o.raceTime !== undefined ? o.raceTime : 6,
      sectorCount: 3
    },
    playerId: 1,
    standings: [
      { id: 2, pos: 1, interval: 0 },
      { id: 3, pos: 2, interval: 2.0 },
      { id: 1, pos: pos, interval: interval, blueFlag: !!o.blueFlag, isPlayer: true,
        // In a normal race the leader's lap and the player's lap agree; tests
        // that care about a lap-down driver pass playerLap explicitly.
        lap: o.playerLap !== undefined ? o.playerLap : (o.lap !== undefined ? o.lap : 1),
        lastLap: o.lastLap !== undefined ? o.lastLap : null,
        bestLap: o.bestLap !== undefined ? o.bestLap : null },
      { id: 4, pos: 4, interval: o.behindInterval !== undefined ? o.behindInterval : 6.0 }
    ],
    vehicles: [
      { id: 2, pos: 1, status: o.statusAhead || null },
      { id: 3, pos: 2, status: o.statusAhead || null }
    ],
    fastestLap: o.fastestLap || { id: 2, time: 100 },
    player: { draft: { state: o.draft || 'clean air', gap: 5, level: 0 } },
    flags: { session: o.state === 'finished' ? 'cheq' : 'green' }
  };
}

function ctxAt(st, t, electrics, damage) {
  return CC.buildContext(st, electrics || {}, damage || null, t);
}

console.log('\nGT3 Crew Chief - director / phrasebook tests\n');

/* ------------------------------------------------------------ phrasebook */

test('number atoms compose tens and units', function () {
  deepEq(CC.Phrasebook.num(7), ['num.7']);
  deepEq(CC.Phrasebook.num(45), ['num.40', 'num.5']);
  deepEq(CC.Phrasebook.num(90), ['num.90']);
  deepEq(CC.Phrasebook.num(103), ['num.1', 'num.hundred', 'num.3']);
});

test('decimals speak digit by digit', function () {
  deepEq(CC.Phrasebook.oneDecimal(1.24), ['num.1', 'num.point', 'num.2']);
  deepEq(CC.Phrasebook.oneDecimal(12), ['num.1', 'num.2', 'num.point', 'num.0']);
});

/* ---------------------------------------------------------------- context */

test('buildContext tolerates an empty payload', function () {
  var c = CC.buildContext(null, null, null, 123);
  eq(c.state, 'grid');
  eq(c.pos, null);
  eq(c.now, 123);
});

test('buildContext reads player row and car ahead', function () {
  var c = CC.buildContext(makeState({ pos: 2, interval: 1.1, statusAhead: 'DEFENDING' }), {}, null, 0);
  eq(c.playerId, 1);
  eq(c.pos, 2);
  eq(c.interval, 1.1);
  eq(c.statusAhead, 'DEFENDING');
});

test('buildContext derives fuel, water temp and aids', function () {
  var c = CC.buildContext(makeState(), {
    gt3TCLevel: 4, gt3ABSLevel: 7, gt3EngineMap: 1,
    fuelVolume: 12, fuelCapacity: 100, watertemp: 111
  }, null, 0);
  eq(c.tc, 4); eq(c.abs, 7); eq(c.map, 1);
  ok(Math.abs(c.fuelPct - 0.12) < 1e-9, 'fuelPct');
  eq(c.waterTemp, 111);
});

test('buildContext accepts the camelCase water-temp fallback', function () {
  var c = CC.buildContext(makeState(), { waterTemperature: 99 }, null, 0);
  eq(c.waterTemp, 99);
});

test('worstDamage picks the worst named part', function () {
  var d = CC.worstDamage({ wheels: { frontLeft: { tire: 0.91 }, rearRight: { tire: 0.2 } } });
  eq(d.key, 'wheels.frontLeft.tire');
  ok(Math.abs(d.value - 0.91) < 1e-9, 'value');
});

test('damage call maps tyres to the puncture line', function () {
  var c = CC.buildContext(makeState(), {}, { wheels: { frontLeft: { tire: 0.9 } } }, 0);
  deepEq(CC.CALLS_BY_ID['safety.damage'].say(c), ['phrase.puncture']);
});

/* --------------------------------------------------------------- director */

test('green fires once and never repeats', function () {
  var d = new CC.Director();
  var st = makeState({ raceTime: 6 });
  var a = d.tick(ctxAt(st, 1000), false);
  eq(a && a.play.id, 'start.green');
  d.finished();

  var seen = 0;
  for (var t = 2000; t <= 6000; t += 200) {
    var b = d.tick(ctxAt(st, t), false);
    if (b && b.play.id === 'start.green') seen++;
    if (b) d.finished();
  }
  eq(seen, 0, 'repeat count');
});

test('position change is announced after it settles', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t), false);   // baseline + green
  d.finished();

  t += 2000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 2 }), t), false);   // sees the change
  var a = d.tick(ctxAt(makeState({ raceTime: 6, pos: 2 }), t + 1600), false); // holds
  eq(a && a.play.id, 'pace.position');
  deepEq(a.play.clips, ['word.position', 'num.2']);
});

test('a position that flickers back is never announced', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t), false);
  d.finished();
  t += 2000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 2 }), t), false);      // flicker to P2
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t + 400), false); // back to P3
  var a = d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t + 2400), false);
  eq(a, null, 'no call for the flicker');
});

test('gap needs a baseline, then speaks tenths', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, interval: 4.0 }), t), false);
  d.finished();

  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, interval: 4.7 }), t), false);
  eq(a && a.play.id, 'pace.gapAhead');
  deepEq(a.play.clips, ['word.gap', 'word.ahead', 'num.4', 'num.point', 'num.7']);
});

test('gap call respects its cooldown', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, interval: 4.0 }), t), false);
  d.finished();

  t += 2000;
  d.tick(ctxAt(makeState({ raceTime: 6, interval: 4.7 }), t), false);
  d.finished();

  t += 1000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, interval: 5.6 }), t), false);
  eq(a, null);
});

test('global spacing blocks back-to-back low priority calls', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3, interval: 4.0 }), t), false);
  d.finished();

  t += 2000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 2, interval: 4.0 }), t), false);
  var a = d.tick(ctxAt(makeState({ raceTime: 6, pos: 2, interval: 4.0 }), t + 1600), false);
  eq(a && a.play.id, 'pace.position');
  d.finished();

  // 300 ms later the gap moves ~1 s: inside minSpacingMs, so it must stay quiet.
  var b = d.tick(ctxAt(makeState({ raceTime: 6, pos: 2, interval: 5.0 }), t + 1900), false);
  eq(b, null);
});

test('blue flag interrupts a lower-priority transmission', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t), false); // green, priority 90

  t += 200;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, pos: 3, blueFlag: true }), t), true);
  eq(a && a.play.id, 'safety.blueFlag');
  eq(a.interrupt, true);
});

test('equal-priority safety does not interrupt itself', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6 }), t), false);
  d.finished();
  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, blueFlag: true }), t), false);
  eq(a && a.play.id, 'safety.blueFlag');

  t += 100;
  var b = d.tick(ctxAt(makeState({ raceTime: 6, blueFlag: true }),
    t, {}, { wheels: { frontLeft: { tire: 0.9 } } }), true);
  eq(b, null);
});

test('mute drops coaching but keeps safety and reliability', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t), false);
  d.finished();

  d.mute(20);
  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, pos: 2 }), t), false);
  eq(a, null, 'coaching position call');

  t += 2000;
  var b = d.tick(ctxAt(makeState({ raceTime: 6, pos: 2, blueFlag: true }), t), false);
  eq(b && b.play.id, 'safety.blueFlag', 'safety call while muted');
});

test('a queued call is dropped when its condition expires', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, interval: 4.0 }), t), false); // green, speaking

  t += 100;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, interval: 4.8 }), t), true);
  eq(a, null);
  ok(d.queue.some(function (u) { return u.id === 'pace.gapAhead'; }), 'gap queued');

  t += 100;
  d.tick(ctxAt(makeState({ raceTime: 6, interval: 12 }), t), true);
  ok(!d.queue.some(function (u) { return u.id === 'pace.gapAhead'; }), 'gap dropped');
});

test('final lap fires once when the leader reaches the distance', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, lap: 2, playerLap: 2, pos: 3 }), t), false);
  d.finished();

  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 3, pos: 3 }), t), false);
  eq(a && a.play.id, 'pace.finalLap');

  t += 2000;
  var b = d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 3, pos: 3 }), t), false);
  eq(b, null);
});

test('a lap-down driver is not told it is the final lap', function () {
  // The leader is on lap 3 while the player is still on lap 2. session.lap is
  // the leader's lap, so keying the call off it would say "final lap" early.
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 2, pos: 5 }), t), false);
  d.finished();

  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 2, pos: 5 }), t), false);
  ok(!a || a.play.id !== 'pace.finalLap', 'no final-lap call while still on lap 2');

  t += 2000;
  var b = d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 3, pos: 5 }), t), false);
  eq(b && b.play.id, 'pace.finalLap', 'fires when the player actually starts lap 3');
});

test('the lap count spoken is the player lap, not the leader lap', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 1, pos: 5 }), t), false);
  d.finished();
  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 6, lap: 3, playerLap: 2, pos: 5 }), t), false);
  eq(a && a.play.id, 'pace.lap');
  deepEq(a.play.clips, ['word.lap', 'num.2', 'word.of', 'num.3']);
});

test('fuel call composes the percentage', function () {
  var call = CC.CALLS_BY_ID['strategy.fuelLow'];
  deepEq(call.say({ fuelPct: 0.12 }),
    ['word.fuel', 'word.down', 'word.to', 'num.12', 'word.percent']);
});

test('mute expires on its own', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 3 }), t), false);
  d.finished();
  d.mute(5);
  t += 6000;
  d.tick(ctxAt(makeState({ raceTime: 6, pos: 2 }), t), false);
  var a = d.tick(ctxAt(makeState({ raceTime: 6, pos: 2 }), t + 1600), false);
  eq(a && a.play.id, 'pace.position');
});

test('lap time speaks minutes, seconds and tenths', function () {
  deepEq(CC.Phrasebook.lapTime(452.1),
    ['num.7', 'num.30', 'num.2', 'num.point', 'num.1']);
  deepEq(CC.Phrasebook.lapTime(58.04), ['num.50', 'num.8']);
});

test('lap time call speaks the completed lap once and flags a personal best', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 300, playerLap: 1 }), t), false); // green
  d.finished();

  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 300, playerLap: 2, lastLap: 452.1, bestLap: 452.1 }), t), false);
  eq(a && a.play.id, 'pace.lapTime');
  deepEq(a.play.clips, ['phrase.lapTime', 'num.7', 'num.30', 'num.2', 'num.point', 'num.1', 'phrase.yourBest']);
  d.finished();

  t += 3000;
  var b = d.tick(ctxAt(makeState({ raceTime: 300, playerLap: 2, lastLap: 452.1, bestLap: 452.1 }), t), false);
  // The lap-count call for the same rollover may follow; the lap TIME must not
  // be spoken twice for one lap.
  ok(!b || b.play.id !== 'pace.lapTime', 'no repeat lap-time call for the same lap');
});

test('a lap that is not a personal best omits the best line', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 300, playerLap: 1 }), t), false);
  d.finished();
  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 300, playerLap: 2, lastLap: 455.2, bestLap: 452.1 }), t), false);
  eq(a && a.play.id, 'pace.lapTime');
  eq(a.play.clips.indexOf('phrase.yourBest'), -1, 'no best line');
});

test('gap behind fires when a car closes to two seconds', function () {
  var d = new CC.Director();
  var t = 1000;
  d.tick(ctxAt(makeState({ raceTime: 300, pos: 3, behindInterval: 4.0 }), t), false);
  d.finished();
  t += 2000;
  var a = d.tick(ctxAt(makeState({ raceTime: 300, pos: 3, behindInterval: 1.4 }), t), false);
  eq(a && a.play.id, 'traffic.gapBehind');
  deepEq(a.play.clips, ['word.gap', 'word.behind', 'num.1', 'num.point', 'num.4']);
});

test('fuel brief picks the good or tight line', function () {
  var call = CC.CALLS_BY_ID['strategy.fuelToEnd'];
  deepEq(call.say({ fuelTight: false }), ['phrase.fuelGood']);
  deepEq(call.say({ fuelTight: true }), ['phrase.fuelTight']);
});

test('the fuel brief fires once past 60 percent distance', function () {
  var d = new CC.Director();
  var t = 1000;
  var early = d.tick(ctxAt(makeState({ raceTime: 300, lap: 1, laps: 5 }), t, { fuelVolume: 40, fuelCapacity: 100 }), false);
  d.finished();
  var ids = early && early.play ? early.play.id : null;
  ok(ids !== 'strategy.fuelToEnd', 'not on lap 1 of 5');

  t += 3000;
  var a = d.tick(ctxAt(makeState({ raceTime: 300, lap: 4, laps: 5 }), t, { fuelVolume: 40, fuelCapacity: 100 }), false);
  eq(a && a.play.id, 'strategy.fuelToEnd');
  deepEq(a.play.clips, ['phrase.fuelGood']);
});

test('Bergwerk exit drive evaluates exit speed', function () {
  var call = CC.CALLS_BY_ID['track.bergwerkExit'];
  ok(call, 'call exists');
  var memGood = { exitGood: true };
  deepEq(call.say({}, memGood), ['phrase.bergwerkExitGood']);
  var memBad = { exitGood: false };
  deepEq(call.say({}, memBad), ['phrase.bergwerkExitBad']);
});

test('Sector delta call announces purple or green pace', function () {
  var call = CC.CALLS_BY_ID['pace.sectorDelta'];
  ok(call, 'call exists');
  var memPurple = { type: 'purple' };
  deepEq(call.say({}, memPurple), ['phrase.sectorPurple']);
  var memUp = { type: 'up' };
  deepEq(call.say({}, memUp), ['phrase.sectorUp']);
});

/* --------------------------------------------------------- asset contract */

test('every literal clip id used by app.js exists in the manifest', function () {
  var src = fs.readFileSync(path.join(APP_DIR, 'app.js'), 'utf8');
  var manifest = JSON.parse(fs.readFileSync(path.join(PACK_DIR, 'manifest.json'), 'utf8'));
  var re = /'(phrase|word|num)\.[A-Za-z0-9]+'/g, m, missing = [];
  while ((m = re.exec(src)) !== null) {
    var id = m[0].slice(1, -1);
    if (!manifest.clips[id]) missing.push(id);
  }
  deepEq(missing, [], 'missing clips');
});

test('lines.json and manifest.json describe the same clips', function () {
  var lines = JSON.parse(fs.readFileSync(path.join(PACK_DIR, 'lines.json'), 'utf8'));
  var manifest = JSON.parse(fs.readFileSync(path.join(PACK_DIR, 'manifest.json'), 'utf8'));
  var lineIds = Object.keys(lines).filter(function (k) { return k.charAt(0) !== '_'; }).sort();
  var clipIds = Object.keys(manifest.clips).sort();
  deepEq(clipIds, lineIds, 'clip ids');

  var missingFiles = lineIds.filter(function (id) {
    return !fs.existsSync(path.join(PACK_DIR, manifest.clips[id].file));
  });
  deepEq(missingFiles, [], 'missing wav files');
});

test('every clip is short enough for radio', function () {
  var manifest = JSON.parse(fs.readFileSync(path.join(PACK_DIR, 'manifest.json'), 'utf8'));
  var long = Object.keys(manifest.clips).filter(function (id) {
    var maxMs = (id.startsWith('phrase.diag') || id.startsWith('phrase.setup') || id.startsWith('phrase.delta')) ? 4200 : 2200;
    return manifest.clips[id].ms > maxMs;
  });
  deepEq(long, [], 'clips over allowable threshold');
});

console.log('\n' + passed + ' passed, ' + failures + ' failed\n');
process.exit(failures ? 1 : 0);
