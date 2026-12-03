// test_gt3_crewchief_scouting.js
// Unit tests for Option 4: Opponent Scouting & Behavioral Intel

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

// 1. Verify manifest registration and duration for scouting clips
var packDir = path.join(__dirname, '..', 'ui', 'modules', 'apps', 'GT3CrewChief', 'audio', 'crewchief_en');
var manifest = JSON.parse(fs.readFileSync(path.join(packDir, 'manifest.json'), 'utf8'));

test('scouting calls resolve to recordings or caption cues', function () {
  var scoutingClips = [
    'phrase.intelStraightSpeed',
    'phrase.intelGripStruggle',
    'phrase.intelLeaderMistake',
    'phrase.intelOppDamage'
  ];

  scoutingClips.forEach(function (clipId) {
    var entry = manifest.clips[clipId];
    assert(entry, 'Missing manifest entry for ' + clipId);
    assert(entry.ms > 0, clipId + ' must have a positive duration');
    assert(entry.audio === 'speech' ? entry.file === clipId + '.wav' : entry.audio === 'recording' && entry.file.startsWith('cc4/'), clipId);
    var clipPath = path.join(packDir, entry.file);
    assert(fs.existsSync(clipPath), 'WAV file not found on disk: ' + clipPath);
  });
});

// Mock simulation of the Scouting Radar state machine matching gt3CrewChief.lua
function createScoutingRadar() {
  var clockMs = 0;
  var lastIntelStraightAt = -1e9;
  var lastIntelGripAt = -1e9;
  var lastIntelMistakeAt = -1e9;
  var played = [];

  function play(clipId) {
    played.push({ id: clipId, at: clockMs });
  }

  function advanceTime(ms) {
    clockMs += ms;
  }

  function scanOpponents(player, opponents) {
    var pFwd = player.fwd; // assumed normalized [x, y, z]
    var pUp = [0, 0, 1];
    // pRight = pFwd x pUp = [pFwd.y, -pFwd.x, 0]
    var pRight = [pFwd[1], -pFwd[0], 0];

    for (var i = 0; i < opponents.length; i++) {
      var opp = opponents[i];
      var rel = [opp.pos[0] - player.pos[0], opp.pos[1] - player.pos[1], opp.pos[2] - player.pos[2]];
      var vertDist = Math.abs(rel[2]);
      var longDist = rel[0] * pFwd[0] + rel[1] * pFwd[1];
      var latDist = rel[0] * pRight[0] + rel[1] * pRight[1];

      var relVel = [opp.vel[0] - player.vel[0], opp.vel[1] - player.vel[1], opp.vel[2] - player.vel[2]];
      var vSpeed = Math.sqrt(opp.vel[0] * opp.vel[0] + opp.vel[1] * opp.vel[1]);
      var pSpeed = Math.sqrt(player.vel[0] * player.vel[0] + player.vel[1] * player.vel[1]);

      if (vertDist < 2.5) {
        // 1. Straightaway Speed Differential Radar (Döttinger Höhe)
        if (longDist >= -60 && longDist <= -12 && Math.abs(latDist) <= 3.2 && pSpeed >= 44.0) {
          var relClosing = relVel[0] * pFwd[0] + relVel[1] * pFwd[1];
          if (relClosing >= 3.5 && (clockMs - lastIntelStraightAt) >= 50000) {
            play('phrase.intelStraightSpeed');
            lastIntelStraightAt = clockMs;
          }
        }

        // 2. Opponent Behavioral Intel: Grip struggle vs Severe Mistake / Slide
        if (longDist > 8.0 && longDist < 50.0 && Math.abs(latDist) <= 4.2 && vSpeed > 10.0) {
          var vFwd = opp.fwd;
          var vVelNorm = [opp.vel[0] / Math.max(0.1, vSpeed), opp.vel[1] / Math.max(0.1, vSpeed)];
          var slipCos = vFwd[0] * vVelNorm[0] + vFwd[1] * vVelNorm[1];
          if (slipCos < 0.76 && (clockMs - lastIntelMistakeAt) >= 60000) {
            play('phrase.intelLeaderMistake');
            lastIntelMistakeAt = clockMs;
            lastIntelGripAt = clockMs;
          } else if (slipCos < 0.92 && (clockMs - lastIntelGripAt) >= 60000) {
            play('phrase.intelGripStruggle');
            lastIntelGripAt = clockMs;
          }
        }
      }
    }
  }

  return {
    advanceTime: advanceTime,
    scanOpponents: scanOpponents,
    getPlayed: function () { return played; },
    getClockMs: function () { return clockMs; }
  };
}

test('straightaway speed intel triggers when car behind closes rapidly at high speed', function () {
  var radar = createScoutingRadar();
  // Player driving fast (50 m/s = 180 km/h) straight ahead [0, 1, 0]
  var player = {
    pos: [0, 100, 0],
    vel: [0, 50, 0],
    fwd: [0, 1, 0]
  };
  // Opponent 30m behind closing at 54 m/s (closing rate 4 m/s >= 3.5)
  var opp = {
    pos: [0, 70, 0],
    vel: [0, 54, 0],
    fwd: [0, 1, 0]
  };

  radar.scanOpponents(player, [opp]);
  var played = radar.getPlayed();
  assert.strictEqual(played.length, 1);
  assert.strictEqual(played[0].id, 'phrase.intelStraightSpeed');

  // Cooldown test: scanning again 10s later should NOT trigger
  radar.advanceTime(10000);
  radar.scanOpponents(player, [opp]);
  assert.strictEqual(radar.getPlayed().length, 1);

  // After 52s (> 50s cooldown), it triggers again
  radar.advanceTime(42000);
  radar.scanOpponents(player, [opp]);
  assert.strictEqual(radar.getPlayed().length, 2);
  assert.strictEqual(radar.getPlayed()[1].id, 'phrase.intelStraightSpeed');
});

test('grip struggle intel triggers when car ahead has yaw heading deviation on exit', function () {
  var radar = createScoutingRadar();
  var player = {
    pos: [0, 100, 0],
    vel: [0, 25, 0],
    fwd: [0, 1, 0]
  };
  // Opponent 20m ahead with noticeable slip/countersteer (heading [0.42, 0.90] vs vel [0, 24]) -> slipCos = 0.90 < 0.92
  var opp = {
    pos: [0, 120, 0],
    vel: [0, 24, 0],
    fwd: [0.42, 0.90, 0]
  };

  radar.scanOpponents(player, [opp]);
  var played = radar.getPlayed();
  assert.strictEqual(played.length, 1);
  assert.strictEqual(played[0].id, 'phrase.intelGripStruggle');

  // Cooldown test: within 60s cooldown
  radar.advanceTime(20000);
  radar.scanOpponents(player, [opp]);
  assert.strictEqual(radar.getPlayed().length, 1);
});

test('leader mistake intel triggers when opponent experiences severe slide / loss of control', function () {
  var radar = createScoutingRadar();
  var player = {
    pos: [0, 100, 0],
    vel: [0, 30, 0],
    fwd: [0, 1, 0]
  };
  // Leader 35m ahead, severe yaw slide (> 45 deg) heading [0.70, 0.71, 0] vs vel [0, 22] -> slipCos = 0.71 < 0.76
  var opp = {
    pos: [2.0, 135, 0],
    vel: [0, 22, 0],
    fwd: [0.70, 0.71, 0]
  };

  radar.scanOpponents(player, [opp]);
  var played = radar.getPlayed();
  assert.strictEqual(played.length, 1);
  assert.strictEqual(played[0].id, 'phrase.intelLeaderMistake');

  // Cooldown test: within 60s cooldown
  radar.advanceTime(30000);
  radar.scanOpponents(player, [opp]);
  assert.strictEqual(radar.getPlayed().length, 1);
});

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
if (failed > 0) process.exit(1);
