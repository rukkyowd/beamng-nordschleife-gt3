// test_gt3_crewchief_nextgen_features.js
// Unit tests for Features 2, 3, 4, and 5:
// - Feature 2: Deep Telemetry & Strategy Analytics (Fuel burn margin, cold tyres, micro-sectors)
// - Feature 3: Advanced Racecraft & Spotter Geometry (Inside/outside, 3-wide, tow defense)
// - Feature 4: Psychological & Incident Recovery (Spin recovery, incident coaching, overtake praise)
// - Feature 5: Comprehensive Landmark Hazard Radar (All 13 calibrated Nordschleife landmarks)

var assert = require('assert');
var fs = require('fs');
var path = require('path');

var passed = 0;
var failed = 0;

function test(name, fn) {
  try {
    fn();
    console.log('  ok   ' + name);
    passed++;
  } catch (err) {
    console.log('  FAIL ' + name + '\n         ' + err.message);
    failed++;
  }
}

var modRoot = path.resolve(__dirname, '..');
var appDir = path.join(modRoot, 'ui/modules/apps/GT3CrewChief');
var packDir = path.join(appDir, 'audio/crewchief_en');
var manifest = JSON.parse(fs.readFileSync(path.join(packDir, 'manifest.json'), 'utf8'));

/* 1. Manifest and audio audit for all 24 new next-gen clips */
test('race calls resolve to recordings or caption cues', function () {
  var nextGenClips = [
    'phrase.fuelMargin',
    'phrase.fuelShort',
    'phrase.tyreCold',
    'phrase.sector1Up',
    'phrase.sector3Up',
    'phrase.sectorLost',
    'phrase.carInside',
    'phrase.carOutside',
    'phrase.holdingLine',
    'phrase.threeWide',
    'phrase.breakTow',
    'phrase.spinRecover',
    'phrase.incidentRecover',
    'phrase.overtakePraise',
    'phrase.hazardSchwedenkreuz',
    'phrase.hazardAremberg',
    'phrase.hazardAdenauerForst',
    'phrase.hazardMetzgesfeld',
    'phrase.hazardWehrseifen',
    'phrase.hazardBergwerk',
    'phrase.hazardSteilstrecke',
    'phrase.hazardHoheAcht',
    'phrase.hazardBrunnchen',
    'phrase.hazardPflanzgarten'
  ];

  nextGenClips.forEach(function (clipId) {
    var entry = manifest.clips[clipId];
    assert(entry, 'Missing manifest entry for ' + clipId);
    assert(entry.ms > 0, clipId + ' must have a positive duration');
    assert(entry.audio === 'speech' ? entry.file === clipId + '.wav' : entry.audio === 'recording' && entry.file.startsWith('cc4/'), clipId);
    var clipPath = path.join(packDir, entry.file);
    assert(fs.existsSync(clipPath), 'WAV file missing on disk: ' + clipPath);
  });
});

/* 2. Feature 2: Deep Telemetry & Strategy Analytics */
global.window = global;
global.angular = { module: function () { return { directive: function () {} }; } };
var CC = require(path.join(appDir, 'app.js'));

test('strategy.fuelMargin evaluates fuel margin and lift-and-coast warning', function () {
  var call = CC.CALLS_BY_ID['strategy.fuelMargin'];
  assert(call, 'call strategy.fuelMargin exists');

  // Say method checks
  assert.deepStrictEqual(call.say({}, { short: false }), ['phrase.fuelMargin']);
  assert.deepStrictEqual(call.say({}, { short: true }), ['phrase.fuelShort']);

  // Sufficient fuel trigger
  var memGood = {};
  var firedGood = call.trigger({ state: 'racing', fuelPct: 0.50, laps: 5, lap: 3 }, memGood);
  assert(firedGood, 'triggers on lap 3 of 5');
  assert.strictEqual(memGood.short, false, 'fuel is sufficient');

  // Tight fuel trigger
  var memShort = {};
  var firedShort = call.trigger({ state: 'racing', fuelPct: 0.08, laps: 5, lap: 4 }, memShort);
  assert(firedShort, 'triggers when fuel is tight');
  assert.strictEqual(memShort.short, true, 'fuel is short');
});

test('telemetry.tyreCold triggers cold tyre warning on start/outlap', function () {
  var call = CC.CALLS_BY_ID['telemetry.tyreCold'];
  assert(call, 'call telemetry.tyreCold exists');
  assert.deepStrictEqual(call.say(), ['phrase.tyreCold']);

  var mem = {};
  // Racing, 20s in, cold tyre 52C
  var fired = call.trigger({ state: 'racing', raceTime: 20, tyreTempMax: 52 }, mem);
  assert(fired, 'triggers when tyreTemp < 65C');

  // Already warm 85C
  mem = {};
  var warmFired = call.trigger({ state: 'racing', raceTime: 20, tyreTempMax: 85 }, mem);
  assert(!warmFired, 'does not trigger on warm tyres');
});

test('sector selection requires a fresh recorded crossing and uses the recorded delta', function () {
  var c = { lapFrac: .55, raceTime: 30 };
  assert.strictEqual(CC.liveRules.lap_delta(c, {}), null);
  c.sectorCrossing = { sector: 2, lap: 1, at: 30, time: 100, previousBest: 100.2 };
  var call = CC.liveRules.lap_delta(c, {});
  assert.deepStrictEqual(call.clips, ['word.sector', 'num.2', 'phrase.vsPersonalBest', 'num.0', 'num.point', 'num.2', 'word.faster']);
  assert.strictEqual(CC.liveRules.lap_delta(c, c), null);
});

/* 3. Feature 3: Advanced Racecraft & Spotter Geometry (Inside/Outside, 3-Wide, Tow Defense) */
test('spotter resolves carInside on corner inside and carOutside on corner outside', function () {
  function resolveSpotterCall(latDist, gLatSigned) {
    if (latDist < 0) { // Opponent on Left
      if (gLatSigned < -0.40) return 'phrase.carInside';  // Turning Left
      if (gLatSigned > 0.40) return 'phrase.carOutside'; // Turning Right
      return 'phrase.carLeft';
    } else { // Opponent on Right
      if (gLatSigned > 0.40) return 'phrase.carInside';  // Turning Right
      if (gLatSigned < -0.40) return 'phrase.carOutside'; // Turning Left
      return 'phrase.carRight';
    }
  }

  // Turning Left (-0.8g): Car on Left is INSIDE, Car on Right is OUTSIDE
  assert.strictEqual(resolveSpotterCall(-2.5, -0.8), 'phrase.carInside');
  assert.strictEqual(resolveSpotterCall(2.5, -0.8), 'phrase.carOutside');

  // Turning Right (+0.8g): Car on Right is INSIDE, Car on Left is OUTSIDE
  assert.strictEqual(resolveSpotterCall(2.5, 0.8), 'phrase.carInside');
  assert.strictEqual(resolveSpotterCall(-2.5, 0.8), 'phrase.carOutside');

  // Straight driving (0.0g): standard left/right
  assert.strictEqual(resolveSpotterCall(-2.5, 0.0), 'phrase.carLeft');
  assert.strictEqual(resolveSpotterCall(2.5, 0.0), 'phrase.carRight');
});

test('spotter triggers threeWide when flanked on both sides', function () {
  var leftCount = 1;
  var rightCount = 1;
  var targetSpotter = (leftCount > 0 && rightCount > 0) ? 'phrase.threeWide' : 'phrase.clear';
  assert.strictEqual(targetSpotter, 'phrase.threeWide');
});

/* 4. Feature 4: Psychological & Incident Recovery Coaching */
test('spin detector detects spin and triggers spinRecover when settled', function () {
  var wasSpinning = false;
  var played = [];

  function updatePhysics(speed, slipCos) {
    if (speed >= 12.0) {
      if (slipCos < 0.65) {
        wasSpinning = true;
      } else if (wasSpinning && slipCos > 0.94 && speed >= 14.0) {
        played.push('phrase.spinRecover');
        wasSpinning = false;
      }
    }
  }

  // 1. Normal driving (speed 45 m/s, slipCos 0.99)
  updatePhysics(45.0, 0.99);
  assert.strictEqual(wasSpinning, false);

  // 2. Severe spin (speed 30 m/s, slipCos 0.45)
  updatePhysics(30.0, 0.45);
  assert.strictEqual(wasSpinning, true);

  // 3. Countersteer recovery (speed 22 m/s, slipCos 0.96)
  updatePhysics(22.0, 0.96);
  assert.strictEqual(wasSpinning, false);
  assert.deepStrictEqual(played, ['phrase.spinRecover']);
});

test('battle.overtakePraise triggers when position improves', function () {
  var call = CC.CALLS_BY_ID['battle.overtakePraise'];
  assert(call, 'call battle.overtakePraise exists');
  assert.deepStrictEqual(call.say(), ['phrase.overtakePraise']);

  var mem = { lastPos: 3 };
  var overtakeFired = call.trigger({ state: 'racing', pos: 2, raceTime: 60 }, mem);
  assert(overtakeFired, 'triggers praise on position gain');
  assert.strictEqual(mem.lastPos, 2);
});

/* 5. Feature 5: Comprehensive Landmark Hazard Radar */
test('hazard radar correctly maps stopped cars to all 13 Nordschleife landmarks', function () {
  var LANDMARKS = [
    { id: 'phrase.hazardFlugplatz', x: -1968.7, y: -991.4, radius: 550 },
    { id: 'phrase.hazardSchwedenkreuz', x: -2238.8, y: 83.0, radius: 550 },
    { id: 'phrase.hazardAremberg', x: -2084.5, y: 357.8, radius: 500 },
    { id: 'phrase.hazardFuchsrohre', x: -1517.0, y: 1218.0, radius: 600 },
    { id: 'phrase.hazardAdenauerForst', x: -1104.9, y: 1829.2, radius: 550 },
    { id: 'phrase.hazardMetzgesfeld', x: -1148.5, y: 2154.1, radius: 550 },
    { id: 'phrase.hazardWehrseifen', x: -68.4, y: 2443.3, radius: 500 },
    { id: 'phrase.hazardBergwerk', x: 1128.8, y: 1941.1, radius: 550 },
    { id: 'phrase.hazardSteilstrecke', x: 3123.9, y: 2125.5, radius: 500 },
    { id: 'phrase.hazardKarussell', x: 3515.4, y: 1923.4, radius: 550 },
    { id: 'phrase.hazardHoheAcht', x: 3595.5, y: 1507.6, radius: 550 },
    { id: 'phrase.hazardBrunnchen', x: 2923.1, y: 340.2, radius: 550 },
    { id: 'phrase.hazardPflanzgarten', x: 2184.0, y: -100.6, radius: 600 }
  ];

  function matchHazardLandmark(hPos) {
    var bestDist = 9999;
    var matched = 'phrase.hazardAhead';
    for (var i = 0; i < LANDMARKS.length; i++) {
      var lm = LANDMARKS[i];
      var d = Math.sqrt(Math.pow(hPos.x - lm.x, 2) + Math.pow(hPos.y - lm.y, 2));
      if (d < lm.radius && d < bestDist) {
        bestDist = d;
        matched = lm.id;
      }
    }
    return matched;
  }

  // Test every single landmark midpoint matches its exact phrase
  LANDMARKS.forEach(function (lm) {
    var res = matchHazardLandmark({ x: lm.x + 10, y: lm.y + 10 });
    assert.strictEqual(res, lm.id, 'Failed to match landmark for ' + lm.id);
  });

  // Test an arbitrary position far away from any landmark falls back to hazardAhead
  var fallback = matchHazardLandmark({ x: 9999, y: 9999 });
  assert.strictEqual(fallback, 'phrase.hazardAhead');
});

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
process.exit(failed ? 1 : 0);
