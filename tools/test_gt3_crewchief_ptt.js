// test_gt3_crewchief_ptt.js
// Tests the Multi-Tap Driver Push-to-Talk Dispatcher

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

function createMockPTT() {
  var clockMs = 0;
  var lastQueryTapAt = -1e9;
  var queryTapCount = 0;
  var pendingQueryAt = null;
  var dispatches = [];

  function queryRadio(intent) {
    dispatches.push({ intent: intent, at: clockMs });
  }

  function onRadioQueryInput(down) {
    if (!down) {
      var duration = clockMs - lastQueryTapAt;
      if (duration >= 700) {
        queryRadio('hold');
        queryTapCount = 0;
        pendingQueryAt = null;
      } else {
        queryTapCount++;
        if (queryTapCount === 1) {
          pendingQueryAt = clockMs + 320;
        } else if (queryTapCount === 2) {
          pendingQueryAt = clockMs + 280;
        } else if (queryTapCount >= 3) {
          queryRadio('triple');
          queryTapCount = 0;
          pendingQueryAt = null;
        }
      }
    } else {
      lastQueryTapAt = clockMs;
    }
  }

  function tick(dtMs) {
    clockMs += dtMs;
    if (pendingQueryAt && clockMs >= pendingQueryAt) {
      var count = queryTapCount;
      pendingQueryAt = null;
      queryTapCount = 0;
      if (count === 1) {
        queryRadio('tap');
      } else if (count === 2) {
        queryRadio('double');
      }
    }
  }

  return {
    input: onRadioQueryInput,
    tick: tick,
    getDispatches: function () { return dispatches; }
  };
}

console.log('GT3 Crew Chief - Multi-Tap PTT Dispatcher tests\n');

test('single tap dispatches status query', function () {
  var ptt = createMockPTT();
  ptt.input(true);  // Press
  ptt.tick(120);    // Hold 120ms
  ptt.input(false); // Release

  // Before timeout, nothing should dispatch yet
  ptt.tick(200);
  assert.equal(ptt.getDispatches().length, 0);

  // Past settle window (320ms)
  ptt.tick(150);
  assert.equal(ptt.getDispatches().length, 1);
  assert.equal(ptt.getDispatches()[0].intent, 'tap');
});

test('double tap dispatches health & vitals query', function () {
  var ptt = createMockPTT();
  // Tap 1
  ptt.input(true);
  ptt.tick(100);
  ptt.input(false);

  // Wait 150ms and tap 2
  ptt.tick(150);
  ptt.input(true);
  ptt.tick(100);
  ptt.input(false);

  // Past double tap window (280ms)
  ptt.tick(300);
  assert.equal(ptt.getDispatches().length, 1);
  assert.equal(ptt.getDispatches()[0].intent, 'double');
});

test('triple tap dispatches pace delta query immediately', function () {
  var ptt = createMockPTT();
  // Tap 1
  ptt.input(true);
  ptt.tick(80);
  ptt.input(false);

  // Tap 2
  ptt.tick(100);
  ptt.input(true);
  ptt.tick(80);
  ptt.input(false);

  // Tap 3
  ptt.tick(100);
  ptt.input(true);
  ptt.tick(80);
  ptt.input(false);

  // Triple tap fires immediately on 3rd release without timeout
  assert.equal(ptt.getDispatches().length, 1);
  assert.equal(ptt.getDispatches()[0].intent, 'triple');
});

test('holding button (> 700ms) dispatches radio check', function () {
  var ptt = createMockPTT();
  ptt.input(true); // Press and hold
  ptt.tick(800);   // Hold for 800ms
  ptt.input(false);// Release

  assert.equal(ptt.getDispatches().length, 1);
  assert.equal(ptt.getDispatches()[0].intent, 'hold');
});

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
process.exit(failed ? 1 : 0);
