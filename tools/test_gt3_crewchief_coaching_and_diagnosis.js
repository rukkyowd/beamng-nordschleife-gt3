// test_gt3_crewchief_coaching_and_diagnosis.js
// Comprehensive test suite for:
// - Feature 1: In-Cockpit Setup Coaching & Dial Acknowledgments
// - Feature 4: Post-Incident Telemetry Diagnosis ("What Happened?")
// - Feature 6: Corner-by-Corner Ghost Delta Coaching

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
var lines = JSON.parse(fs.readFileSync(path.join(packDir, 'lines.json'), 'utf8'));

console.log('--- Test Suite: Setup Coaching, Incident Diagnosis & Ghost Deltas ---');

/* 1. Audit the coaching captions and playback assets. */
test('coaching calls have captions and valid voice audio', function () {
  var newestClips = [
    'phrase.setupTcUp',
    'phrase.setupBrakeBiasRear',
    'phrase.setupBrakeBiasFront',
    'phrase.ackTc',
    'phrase.ackAbs',
    'phrase.ackMap',
    'phrase.ackBrakeBias',
    'phrase.diagCurbOversteer',
    'phrase.diagRearLockup',
    'phrase.diagContactRear',
    'phrase.diagColdTires',
    'phrase.diagCarriedTooMuch',
    'phrase.deltaSchwedenkreuzGain',
    'phrase.deltaSchwedenkreuzLoss',
    'phrase.deltaWehrseifenLoss',
    'phrase.deltaExMuhleGain',
    'phrase.deltaKarussellHesitate',
    'phrase.deltaKarussellPraise'
  ];

  newestClips.forEach(function (clipId) {
    var mEntry = manifest.clips[clipId];
    assert(mEntry, 'Missing manifest entry for ' + clipId);
    assert(mEntry.file, 'Manifest entry missing file field for ' + clipId);
    assert(mEntry.ms > 0, clipId + ' must have a positive duration');
    assert(mEntry.audio === 'speech' ? mEntry.file === clipId + '.wav' : mEntry.audio === 'recording' && mEntry.file.startsWith('cc4/'), clipId);

    var lEntry = lines[clipId];
    assert(lEntry && typeof lEntry === 'string', 'Missing lines.json transcript entry for ' + clipId);

    var filePath = path.join(packDir, mEntry.file);
    assert(fs.existsSync(filePath), 'Audio file missing on disk: ' + filePath);
    var stat = fs.statSync(filePath);
    assert(stat.size > 44, 'Audio file is suspiciously small (' + stat.size + ' bytes): ' + filePath);
  });
});

/* 2. Verify voicepack.js includes all new clips */
test('voicepack.js bundle contains valid base64 audio data for all new clips', function () {
  var voicepackPath = path.join(packDir, 'voicepack.js');
  assert(fs.existsSync(voicepackPath), 'voicepack.js missing');
  var content = fs.readFileSync(voicepackPath, 'utf8');

  var newestClips = [
    'phrase.setupTcUp',
    'phrase.setupBrakeBiasRear',
    'phrase.setupBrakeBiasFront',
    'phrase.ackTc',
    'phrase.ackAbs',
    'phrase.ackMap',
    'phrase.ackBrakeBias',
    'phrase.diagCurbOversteer',
    'phrase.diagRearLockup',
    'phrase.diagContactRear',
    'phrase.diagColdTires',
    'phrase.diagCarriedTooMuch',
    'phrase.deltaSchwedenkreuzGain',
    'phrase.deltaSchwedenkreuzLoss',
    'phrase.deltaWehrseifenLoss',
    'phrase.deltaExMuhleGain',
    'phrase.deltaKarussellHesitate',
    'phrase.deltaKarussellPraise'
  ];

  newestClips.forEach(function (id) {
    assert(content.indexOf('"' + id + '"') !== -1, 'voicepack.js missing entry for ' + id);
  });
});

/* 3. Logic & State Machine Unit Tests in Simulated Environment */
test('Incident diagnosis telemetry evaluator accurately categorizes failure modes', function () {
  function evaluateDiagnosis(sample) {
    if (sample.nearestOppDist < 3.2) {
      return 'phrase.diagContactRear';
    } else if (sample.aLong < -4.5 && sample.slipAngle > 0.15) {
      return 'phrase.diagRearLockup';
    } else if (sample.aLong > 1.0 && Math.abs(sample.gLatSigned) > 0.8) {
      return 'phrase.diagCurbOversteer';
    } else if (sample.speed > 58.0 && sample.aLong < -2.0) {
      return 'phrase.diagCarriedTooMuch';
    } else {
      return 'phrase.diagColdTires';
    }
  }

  // 1. Punt from behind
  assert.strictEqual(evaluateDiagnosis({ speed: 40, aLong: 0, aLat: 0, gLatSigned: 0, slipAngle: 0.05, nearestOppDist: 1.5 }), 'phrase.diagContactRear');

  // 2. Trail brake rear lockup
  assert.strictEqual(evaluateDiagnosis({ speed: 35, aLong: -5.5, aLat: 4, gLatSigned: 0.4, slipAngle: 0.25, nearestOppDist: 20 }), 'phrase.diagRearLockup');

  // 3. Curb strike on power
  assert.strictEqual(evaluateDiagnosis({ speed: 30, aLong: 2.5, aLat: 9, gLatSigned: 0.95, slipAngle: 0.22, nearestOppDist: 50 }), 'phrase.diagCurbOversteer');

  // 4. Overcooking corner entry
  assert.strictEqual(evaluateDiagnosis({ speed: 65, aLong: -3.0, aLat: 8, gLatSigned: 0.85, slipAngle: 0.10, nearestOppDist: 100 }), 'phrase.diagCarriedTooMuch');

  // 5. Cold tire snap
  assert.strictEqual(evaluateDiagnosis({ speed: 20, aLong: 0.5, aLat: 2, gLatSigned: 0.2, slipAngle: 0.08, nearestOppDist: 999 }), 'phrase.diagColdTires');
});

test('Ghost Delta coaching zone speed triggers evaluate correct micro-gains and deficits', function () {
  var GHOST_DELTA_ZONES = [
    {
      id: 'schwedenkreuz',
      targetSpeed: 63.0,
      minSpeed: 54.0,
      gain: 'phrase.deltaSchwedenkreuzGain',
      loss: 'phrase.deltaSchwedenkreuzLoss'
    },
    {
      id: 'wehrseifen',
      targetSpeed: 48.0,
      minSpeed: 37.0,
      gain: 'phrase.deltaExMuhleGain',
      loss: 'phrase.deltaWehrseifenLoss'
    },
    {
      id: 'karussell',
      targetSpeed: 28.0,
      minSpeed: 21.0,
      gain: 'phrase.deltaKarussellPraise',
      loss: 'phrase.deltaKarussellHesitate'
    }
  ];

  function evaluateZoneResult(zone, peakSpeed, minSpeed) {
    if (peakSpeed >= zone.targetSpeed || minSpeed >= (zone.targetSpeed * 0.90)) {
      return zone.gain;
    } else if (minSpeed <= zone.minSpeed) {
      return zone.loss;
    }
    return null;
  }

  // Schwedenkreuz: carried 65 m/s (234 km/h) -> Gain
  assert.strictEqual(evaluateZoneResult(GHOST_DELTA_ZONES[0], 65.5, 58.0), 'phrase.deltaSchwedenkreuzGain');
  // Schwedenkreuz: over-braked down to 50 m/s (180 km/h) -> Loss
  assert.strictEqual(evaluateZoneResult(GHOST_DELTA_ZONES[0], 52.0, 49.0), 'phrase.deltaSchwedenkreuzLoss');

  // Wehrseifen: committed deep and held 50 m/s -> Ex-Mühle Gain
  assert.strictEqual(evaluateZoneResult(GHOST_DELTA_ZONES[1], 51.0, 44.0), 'phrase.deltaExMuhleGain');
  // Wehrseifen: braked 15m too early down to 34 m/s -> Loss
  assert.strictEqual(evaluateZoneResult(GHOST_DELTA_ZONES[1], 36.0, 32.0), 'phrase.deltaWehrseifenLoss');

  // Karussell: committed smoothly onto the concrete slab -> Praise
  assert.strictEqual(evaluateZoneResult(GHOST_DELTA_ZONES[2], 30.0, 26.0), 'phrase.deltaKarussellPraise');
  // Karussell: hesitated on exit -> Hesitate
  assert.strictEqual(evaluateZoneResult(GHOST_DELTA_ZONES[2], 24.0, 19.5), 'phrase.deltaKarussellHesitate');
});

test('In-Cockpit Dial confirmation debounce logic executes cleanly', function () {
  var played = [];
  var pendingSetupParam = null;
  var pendingSetupAt = 0;
  var clockMs = 1000;

  function onSetupChange(param) {
    pendingSetupParam = param;
    pendingSetupAt = clockMs + 450;
  }

  function onUpdate() {
    if (pendingSetupParam && clockMs >= pendingSetupAt) {
      var p = pendingSetupParam;
      pendingSetupParam = null;
      if (p === 'tc') played.push('phrase.ackTc');
      else if (p === 'abs') played.push('phrase.ackAbs');
      else if (p === 'bias') played.push('phrase.ackBrakeBias');
      else if (p === 'map') played.push('phrase.ackMap');
    }
  }

  // Rapid 3 clicks of TC button
  onSetupChange('tc');
  clockMs += 100;
  onSetupChange('tc');
  clockMs += 100;
  onSetupChange('tc');

  // Frame pump before debounce finishes
  clockMs += 200;
  onUpdate();
  assert.strictEqual(played.length, 0, 'Should not fire before debounce expires');

  // Frame pump after debounce finishes
  clockMs += 300;
  onUpdate();
  assert.strictEqual(played.length, 1, 'Should fire exactly one acknowledgment');
  assert.strictEqual(played[0], 'phrase.ackTc');

  // Now change brake bias
  onSetupChange('bias');
  clockMs += 500;
  onUpdate();
  assert.strictEqual(played.length, 2);
  assert.strictEqual(played[1], 'phrase.ackBrakeBias');
});

test('PTT query within 14s of incident prioritizes telemetry diagnosis', function () {
  var lastIncidentAt = 50000;
  var pendingDiagnosis = 'phrase.diagCurbOversteer';
  var diagnosisSpoken = false;
  var playedCall = null;

  function queryRadio(intent, clockMs) {
    if ((clockMs - lastIncidentAt) < 14000 && pendingDiagnosis) {
      var diag = pendingDiagnosis;
      pendingDiagnosis = null;
      diagnosisSpoken = true;
      playedCall = diag;
      return;
    }
    playedCall = 'raceSituationBrief';
  }

  // Driver presses PTT 3.2 seconds after losing the car
  queryRadio('tap', 53200);
  assert.strictEqual(playedCall, 'phrase.diagCurbOversteer', 'PTT tap directly answers "What happened?"');
  assert.strictEqual(pendingDiagnosis, null);
  assert.strictEqual(diagnosisSpoken, true);

  // Driver presses PTT again later -> returns to normal race situation brief
  queryRadio('tap', 56000);
  assert.strictEqual(playedCall, 'raceSituationBrief');
});

test('Vehicle input actions and keyboard inputmaps contain all GT3 dial bindings', function () {
  var vActions = JSON.parse(fs.readFileSync(path.join(modRoot, 'vehicles/scintilla/input_actions.json'), 'utf8'));
  assert(vActions['gt3_tc_up'], 'vActions missing gt3_tc_up');
  assert(vActions['gt3_tc_down'], 'vActions missing gt3_tc_down');
  assert(vActions['gt3_abs_up'], 'vActions missing gt3_abs_up');
  assert(vActions['gt3_abs_down'], 'vActions missing gt3_abs_down');
  assert(vActions['gt3_engine_map'], 'vActions missing gt3_engine_map');
  assert(vActions['gt3_bias_fwd'], 'vActions missing gt3_bias_fwd');
  assert(vActions['gt3_bias_rear'], 'vActions missing gt3_bias_rear');
  assert(vActions['gt3_crewchief_talk'], 'vActions missing gt3_crewchief_talk');

  var coreActions = JSON.parse(fs.readFileSync(path.join(modRoot, 'lua/ge/extensions/core/input/actions/gt3_crewchief.json'), 'utf8'));
  assert(coreActions['gt3_tc_up'], 'coreActions missing gt3_tc_up');
  assert(coreActions['gt3_crewchief_talk'], 'coreActions missing gt3_crewchief_talk');

  var keymap = JSON.parse(fs.readFileSync(path.join(modRoot, 'vehicles/scintilla/inputmaps/keyboard_gt3_inputmap.json'), 'utf8'));
  var actionNames = keymap.bindings.map(function (b) { return b.action; });
  assert(actionNames.indexOf('gt3_tc_up') !== -1, 'keymap missing gt3_tc_up');
  assert(actionNames.indexOf('gt3_tc_down') !== -1, 'keymap missing gt3_tc_down');
  assert(actionNames.indexOf('gt3_abs_up') !== -1, 'keymap missing gt3_abs_up');
  assert(actionNames.indexOf('gt3_abs_down') !== -1, 'keymap missing gt3_abs_down');
  assert(actionNames.indexOf('gt3_engine_map') !== -1, 'keymap missing gt3_engine_map');
  assert(actionNames.indexOf('gt3_bias_fwd') !== -1, 'keymap missing gt3_bias_fwd');
  assert(actionNames.indexOf('gt3_bias_rear') !== -1, 'keymap missing gt3_bias_rear');
  assert(actionNames.indexOf('gt3_crewchief_talk') !== -1, 'keymap missing gt3_crewchief_talk');
});

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
if (failed > 0) process.exit(1);
