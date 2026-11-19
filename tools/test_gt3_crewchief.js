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
var memStore = {};
global.localStorage = {
  getItem: function (k) { return Object.prototype.hasOwnProperty.call(memStore, k) ? memStore[k] : null; },
  setItem: function (k, v) { memStore[k] = String(v); },
  removeItem: function (k) { delete memStore[k]; },
  clear: function () { memStore = {}; }
};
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

test('Sector delta call announces purple or green pace via CC4', function () {
  var call = CC.CALLS_BY_ID['pace.sectorDelta'];
  ok(call, 'call exists');
  var memPurple = { type: 'purple' };
  var purpleClips = call.say({}, memPurple);
  ok(/cc4\.sector\.s1Purple/.test(purpleClips[0]), 'purple sector clip: ' + purpleClips[0]);
  var memUp = { type: 'up' };
  var upClips = call.say({}, memUp);
  ok(/cc4\.sector\.s1Fast/.test(upClips[0]), 'fast sector clip: ' + upClips[0]);
});

/* -------------------------------------------------- broadcast & exact numbers */

test('broadcast detection reads session, player, standings and vehicles', function () {
  global.localStorage.clear();
  var cDefault = ctxAt(makeState({}), 10);
  eq(cDefault.broadcast, false, 'default is driver mode');
  eq(cDefault.modeOverride, 'auto', 'default override is auto');

  var s1 = makeState({});
  s1.session.aiMode = true;
  eq(ctxAt(s1, 10).broadcast, true, 'session.aiMode triggers broadcast');

  var s2 = makeState({});
  s2.player.aiControlled = true;
  eq(ctxAt(s2, 10).broadcast, true, 'player.aiControlled triggers broadcast');

  var s3 = makeState({});
  for (var i = 0; i < s3.standings.length; i++) {
    if (s3.standings[i].id === s3.playerId) s3.standings[i].aiControlled = true;
  }
  eq(ctxAt(s3, 10).broadcast, true, 'standings row aiControlled triggers broadcast');

  var s4 = makeState({});
  s4.vehicles = [{ id: s4.playerId, aiControlled: true }];
  eq(ctxAt(s4, 10).broadcast, true, 'vehicle row aiControlled triggers broadcast');
});

test('mode override in localStorage persists and controls broadcast', function () {
  global.localStorage.setItem('gt3.crewchief.mode', 'driver');
  var sAi = makeState({});
  sAi.session.aiMode = true;
  var cDriver = ctxAt(sAi, 10);
  eq(cDriver.modeOverride, 'driver', 'override is driver');
  eq(cDriver.broadcast, false, 'driver override suppresses broadcast even with aiMode=true');

  global.localStorage.setItem('gt3.crewchief.mode', 'broadcast');
  var sHuman = makeState({});
  var cBroadcast = ctxAt(sHuman, 10);
  eq(cBroadcast.modeOverride, 'broadcast', 'override is broadcast');
  eq(cBroadcast.broadcast, true, 'broadcast override forces broadcast even with aiMode=false');

  global.localStorage.clear();
});

test('broadcast mode filters driver coaching calls and purges queue', function () {
  global.localStorage.clear();
  var d = new CC.Director();

  var ctxBroadcast = ctxAt(makeState({}), 10);
  ctxBroadcast.broadcast = true;
  ctxBroadcast.fuelPct = 0.12;
  ctxBroadcast.blueFlag = true;

  d.scan(ctxBroadcast);
  var driverCalls = d.queue.filter(function (u) { return u.mode === 'driver'; });
  eq(driverCalls.length, 0, 'no driver calls queued during broadcast');

  var ctxNormal = ctxAt(makeState({}), 20);
  ctxNormal.broadcast = false;
  ctxNormal.fuelPct = 0.12;
  d.scan(ctxNormal);

  var beforePrune = d.queue.filter(function (u) { return u.mode === 'driver'; });
  ok(beforePrune.length > 0, 'driver call queued in normal mode');

  d.prune(ctxBroadcast);
  var afterPrune = d.queue.filter(function (u) { return u.mode === 'driver'; });
  eq(afterPrune.length, 0, 'driver calls pruned on broadcast flip');
});

test('exact gap, lap and fuel clips remain exact without canned substitutions', function () {
  var gapCall = CC.CALLS_BY_ID['pace.gapAhead'];
  ok(gapCall, 'gapAhead exists');
  var gapClips = gapCall.say({ interval: 3.4 }, { lastTenths: 34 });
  deepEq(gapClips, ['word.gap', 'word.ahead', 'num.3', 'num.point', 'num.4']);

  var lapCall = CC.CALLS_BY_ID['pace.lap'];
  ok(lapCall, 'lap exists');
  var lapClips = lapCall.say({ lap: 2, laps: 5 });
  deepEq(lapClips, ['word.lap', 'num.2', 'word.of', 'num.5']);

  var timeCall = CC.CALLS_BY_ID['pace.lapTime'];
  ok(timeCall, 'lapTime exists');
  var timeClips = timeCall.say({ lastLap: 102.4, lapIsBest: false }, {});
  deepEq(timeClips, ['phrase.lapTime', 'num.1', 'num.40', 'num.2', 'num.point', 'num.4']);

  var fuelCall = CC.CALLS_BY_ID['strategy.fuelLow'];
  ok(fuelCall, 'fuelLow exists');
  var fuelClips = fuelCall.say({ fuelPct: 0.15 });
  deepEq(fuelClips, ['word.fuel', 'word.down', 'word.to', 'num.15', 'word.percent']);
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
    var maxMs;
    if (id.startsWith('phrase.diag') || id.startsWith('phrase.setup') || id.startsWith('phrase.delta') || id.startsWith('phrase.chequered') || id.startsWith('phrase.radioQuery')) {
      maxMs = 4200;
    } else if (id.startsWith('cc4.lap.') || id.startsWith('cc4.wisdom.') || id.startsWith('cc4.pos.') || id.startsWith('cc4.dmg.') || id.startsWith('cc4.sector.')) {
      maxMs = 4200;  // CC4 coaching clips are naturally longer
    } else {
      maxMs = 2200;
    }
    return manifest.clips[id].ms > maxMs;
  });
  deepEq(long, [], 'clips over allowable threshold');
});

/* --------------------------------------------------------- CC4 integration tests */

test('cc4 spotter, lap, damage, start, wisdom, flag clips exist in CLIPS_CATALOG', function () {
  var catalog = CC.CLIPS_CATALOG;
  ok(catalog.indexOf('cc4.spotter.carLeft.1') >= 0, 'carLeft.1 in catalog');
  ok(catalog.indexOf('cc4.spotter.carRight.1') >= 0, 'carRight.1 in catalog');
  ok(catalog.indexOf('cc4.spotter.clear.1') >= 0, 'clear.1 in catalog');
  ok(catalog.indexOf('cc4.spotter.clearLeft.1') >= 0, 'clearLeft.1 in catalog');
  ok(catalog.indexOf('cc4.spotter.clearRight.1') >= 0, 'clearRight.1 in catalog');
  ok(catalog.indexOf('cc4.spotter.stillThere.1') >= 0, 'stillThere.1 in catalog');
  ok(catalog.indexOf('cc4.spotter.holdYourLine.1') >= 0, 'holdYourLine.1 in catalog');
  ok(catalog.indexOf('cc4.lap.goodLap.1') >= 0, 'goodLap.1 in catalog');
  ok(catalog.indexOf('cc4.lap.needSecond.1') >= 0, 'needSecond.1 in catalog');
  ok(catalog.indexOf('cc4.pos.goodStart.1') >= 0, 'goodStart.1 in catalog');
  ok(catalog.indexOf('cc4.pos.badStart.1') >= 0, 'badStart.1 in catalog');
  ok(catalog.indexOf('cc4.wisdom.keepItUp.1') >= 0, 'keepItUp.1 in catalog');
  ok(catalog.indexOf('cc4.dmg.lfPuncture.1') >= 0, 'lfPuncture.1 in catalog');
  ok(catalog.indexOf('cc4.flag.blueFlag.1') >= 0, 'blueFlag.1 in catalog');
  ok(catalog.indexOf('cc4.sector.s1Fast.1') >= 0, 's1Fast.1 in catalog');
  ok(catalog.indexOf('cc4.sector.s1Purple.1') >= 0, 's1Purple.1 in catalog');
});

test('lapQuality fires on lap edge, good lap bucket (dSelf near zero)', function () {
  var call = CC.CALLS_BY_ID['pace.lapQuality'];
  ok(call, 'pace.lapQuality exists');
  var mem = {};
  var c = { state: 'racing', playerLapCount: 1, lastLap: 102.0, bestLap: 101.95 };
  var fired = call.trigger(c, mem);
  ok(fired, 'fires on first lap edge');
  var clips = call.say(c);
  ok(clips.length === 1, 'returns one clip');
  // dSelf = 0.05 < 0.08 -> lessTenthSelf pool
  ok(/cc4\.lap\.(lessTenthSelf|matching|goodLap)/.test(clips[0]), 'clip from good-lap pool: ' + clips[0]);
});

test('lapQuality returns needSecond bucket when lastLap > bestLap + 1', function () {
  var call = CC.CALLS_BY_ID['pace.lapQuality'];
  var mem = {};
  var c = { state: 'racing', playerLapCount: 2, lastLap: 105.0, bestLap: 102.0, lap: 2 };
  call.trigger(c, mem);  // prime mem.lap = 2
  mem.lap = 1;           // force re-fire
  var fired = call.trigger(c, mem);
  ok(fired, 'fires when lap changes');
  var clips = call.say(c);
  // dSelf = 3.0 >= 2.5 -> needMoreSecond pool
  ok(/cc4\.lap\.(needMoreSecond|worsening)/.test(clips[0]), 'clip from needMore pool: ' + clips[0]);
});

test('startCall fires once at race start, good start when pos improves', function () {
  var call = CC.CALLS_BY_ID['pace.startCall'];
  ok(call, 'pace.startCall exists');
  var mem = {};
  // First tick — store startPos
  var c = { state: 'racing', raceTime: 4, pos: 5 };
  ok(!call.trigger(c, mem), 'does not fire on first tick');
  ok(mem.startPos === 5, 'stored startPos');
  // Second tick — position improved, raceTime >= 12
  c.pos = 3; c.raceTime = 15;
  ok(call.trigger(c, mem), 'fires on second tick');
  ok(mem.goodStart === true, 'marks good start');
  var clips = call.say(c, mem);
  ok(/cc4\.pos\.goodStart/.test(clips[0]), 'good start clip: ' + clips[0]);
  // Should not fire again
  mem.pos = 2; c.raceTime = 18;
  ok(!call.trigger(c, mem), 'does not fire twice');
});

test('startCall bad start when pos worsens', function () {
  var call = CC.CALLS_BY_ID['pace.startCall'];
  var mem = {};
  var c = { state: 'racing', raceTime: 4, pos: 3 };
  call.trigger(c, mem);  // store startPos=3
  c.pos = 6; c.raceTime = 14;
  call.trigger(c, mem);  // fire
  var clips = call.say(c, mem);
  ok(/cc4\.pos\.badStart/.test(clips[0]), 'bad start clip: ' + clips[0]);
});

test('wisdom fires mid-race (lap >= 40% of laps), not lap 1, not final lap', function () {
  var call = CC.CALLS_BY_ID['battle.wisdom'];
  ok(call, 'battle.wisdom exists');
  var mem = {};
  // Lap 1: should not fire
  var c = { state: 'racing', lap: 1, laps: 10, pos: 2, lastLap: 102.0, bestLap: 101.5 };
  ok(!call.trigger(c, mem), 'does not fire lap 1');
  // Lap 4 of 10 (40%): should fire
  c.lap = 4; c.pos = 1;
  ok(call.trigger(c, mem), 'fires at lap 4/10');
  ok(mem.isLeader === true, 'detected leader');
  var clips = call.say(c, mem);
  ok(/cc4\.wisdom\.keepItUp/.test(clips[0]), 'keepItUp clip for leader: ' + clips[0]);
  // Should not fire same lap twice
  ok(!call.trigger(c, mem), 'no double fire same lap');
  // Final lap: should not fire
  c.lap = 10; mem.firedLap = 9;
  ok(!call.trigger(c, mem), 'does not fire final lap');
});

test('damage routes FL wheel to cc4.dmg.lfPuncture', function () {
  var call = CC.CALLS_BY_ID['safety.damage'];
  ok(call, 'safety.damage exists');
  var c = { damageWorst: { key: 'wheels.FL', value: 0.9 } };
  var clips = call.say(c);
  ok(/cc4\.dmg\.lfPuncture/.test(clips[0]), 'FL routes to lfPuncture: ' + clips[0]);
});

test('damage routes severe aero to cc4.dmg.severeAero', function () {
  var call = CC.CALLS_BY_ID['safety.damage'];
  var c = { damageWorst: { key: 'aero.front', value: 0.8 } };
  var clips = call.say(c);
  ok(/cc4\.dmg\.severeAero/.test(clips[0]), 'severe aero routed: ' + clips[0]);
});

test('damage falls back to phrase.damage for unknown key', function () {
  var call = CC.CALLS_BY_ID['safety.damage'];
  var c = { damageWorst: { key: 'engine.crankshaft', value: 0.9 } };
  var clips = call.say(c);
  ok(clips[0] === 'phrase.damage', 'fallback to phrase.damage: ' + clips[0]);
});

test('no sweary clips in CLIPS_CATALOG', function () {
  var catalog = CC.CLIPS_CATALOG;
  var sweary = catalog.filter(function (id) { return id.toLowerCase().indexOf('sweary') >= 0; });
  deepEq(sweary, [], 'no sweary ids in catalog');
});

console.log('\n' + passed + ' passed, ' + failures + ' failed\n');
process.exit(failures ? 1 : 0);
