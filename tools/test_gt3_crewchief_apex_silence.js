// test_gt3_crewchief_apex_silence.js
// Tests the G-Force Apex Silence Gate logic

var assert = require('assert');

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

// Mock simulation of gt3CrewChief Apex Silence Gate
function createMockGate() {
  var isHighG = false;
  var deferredTactical = null;
  var straightSince = -1e9;
  var gLatFiltered = 0;
  var gLongFiltered = 0;
  var clockMs = 0;
  var played = [];

  function isUrgentSafetyOrSpotter(id) {
    return /^phrase\.(car|door|stillThere|clear|cleanPass|doorShut|oppPassed|slipstreamAttack|hazard|blueFlag|puncture|damage|green|trackClear)/.test(id);
  }

  function play(idsCsv, bypassGCheck) {
    var ids = idsCsv.split(',').map(function (s) { return s.trim(); });
    var isUrgent = ids.some(isUrgentSafetyOrSpotter);

    if (isHighG && !bypassGCheck && !isUrgent) {
      deferredTactical = { idsCsv: idsCsv, queuedAt: clockMs };
      return 0;
    }

    played.push({ idsCsv: idsCsv, at: clockMs });
    return 1200;
  }

  function updateGForce(gLat, gLong, dt) {
    clockMs += (dt * 1000);
    var alpha = Math.min(1.0, dt * 5.0);
    gLatFiltered += (gLat - gLatFiltered) * alpha;
    gLongFiltered += (gLong - gLongFiltered) * alpha;

    if (gLatFiltered > 1.05 || gLongFiltered < -0.90) {
      isHighG = true;
      straightSince = -1e9;
    } else if (gLatFiltered < 0.70 && gLongFiltered > -0.30) {
      if (straightSince < 0) {
        straightSince = clockMs;
      } else if ((clockMs - straightSince) >= 350) {
        isHighG = false;
      }
    }

    if (!isHighG && deferredTactical) {
      var def = deferredTactical;
      deferredTactical = null;
      if ((clockMs - def.queuedAt) < 8000) {
        play(def.idsCsv, true);
      }
    }
  }

  return {
    play: play,
    updateGForce: updateGForce,
    getHighG: function () { return isHighG; },
    getDeferred: function () { return deferredTactical; },
    getPlayed: function () { return played; },
    getClock: function () { return clockMs; }
  };
}

console.log('GT3 Crew Chief - Apex Silence Gate tests\n');

test('tactical messages play immediately in straight-line driving (low G)', function () {
  var gate = createMockGate();
  gate.updateGForce(0.1, 0.2, 0.5);
  gate.play('phrase.gapAhead3s');
  assert.equal(gate.getPlayed().length, 1);
  assert.equal(gate.getPlayed()[0].idsCsv, 'phrase.gapAhead3s');
});

test('tactical messages are deferred under high lateral G cornering (> 1.05g)', function () {
  var gate = createMockGate();
  // Simulate corner entry
  gate.updateGForce(1.4, 0.0, 0.5);
  gate.updateGForce(1.4, 0.0, 0.5);
  assert.equal(gate.getHighG(), true, 'should be marked high G');

  gate.play('phrase.gapAhead3s');
  assert.equal(gate.getPlayed().length, 0, 'tactical message must not play mid-apex');
  assert.ok(gate.getDeferred() !== null, 'tactical message must be buffered in deferred queue');
});

test('proximity spotter calls bypass the high G gate immediately', function () {
  var gate = createMockGate();
  gate.updateGForce(1.5, 0.0, 0.5);
  gate.updateGForce(1.5, 0.0, 0.5);
  assert.equal(gate.getHighG(), true);

  gate.play('phrase.carLeft');
  assert.equal(gate.getPlayed().length, 1, 'spotter call must play immediately');
  assert.equal(gate.getPlayed()[0].idsCsv, 'phrase.carLeft');
});

test('hazard alerts bypass the high G gate immediately', function () {
  var gate = createMockGate();
  gate.updateGForce(1.4, 0.0, 0.5);
  gate.updateGForce(1.4, 0.0, 0.5);

  gate.play('phrase.hazardFlugplatz');
  assert.equal(gate.getPlayed().length, 1, 'hazard call must play immediately');
  assert.equal(gate.getPlayed()[0].idsCsv, 'phrase.hazardFlugplatz');
});

test('deferred tactical call releases when car straightens out on exit', function () {
  var gate = createMockGate();
  // High G corner
  gate.updateGForce(1.4, 0.0, 0.5);
  gate.updateGForce(1.4, 0.0, 0.5);
  gate.play('phrase.pitboardP2');
  assert.equal(gate.getPlayed().length, 0);

  // Corner exit: G drops to 0.2
  gate.updateGForce(0.2, 0.1, 0.2); // 200ms
  assert.equal(gate.getPlayed().length, 0, 'must not release before 350ms settle window');

  gate.updateGForce(0.2, 0.1, 0.4); // 400ms dt (total straight > 350ms)
  assert.equal(gate.getHighG(), false, 'car is now settled straight');
  assert.equal(gate.getPlayed().length, 1, 'deferred call released cleanly on exit');
  assert.equal(gate.getPlayed()[0].idsCsv, 'phrase.pitboardP2');
});

test('stale deferred tactical calls (> 8s) are discarded', function () {
  var gate = createMockGate();
  gate.updateGForce(1.4, 0.0, 0.5);
  gate.updateGForce(1.4, 0.0, 0.5);
  gate.play('phrase.gapAheadClose');

  // Remain in long continuous complex (e.g. Hatzenbach or Carousel) for 9s
  for (var i = 0; i < 18; i++) {
    gate.updateGForce(1.3, 0.0, 0.5);
  }

  // Straighten out after 9 seconds
  gate.updateGForce(0.1, 0.0, 0.5);
  gate.updateGForce(0.1, 0.0, 0.5);
  assert.equal(gate.getPlayed().length, 0, 'stale gap call older than 8s must be discarded');
});

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
process.exit(failed ? 1 : 0);
