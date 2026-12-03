/* GT3 Crew Chief - Lua radio engine source contracts.
 *
 * The radio engine runs inside BeamNG, so this guardrail checks the source
 * rather than executing it. It pins the contracts that are easy to regress:
 * the 4-argument play signature, the priority queue, lossless number handling,
 * the driving mode, and safe audio ducking.
 *
 * No BeamNG required.
 */
'use strict';

var fs = require('fs');
var path = require('path');

var SOURCE_PATH = path.join(__dirname, '..', 'lua', 'ge', 'extensions', 'gt3CrewChief.lua');
var source = fs.readFileSync(SOURCE_PATH, 'utf8');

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

function mustMatch(re, haystack, msg) {
  assert(re.test(haystack), msg + ' (pattern ' + re + ')');
}

function mustNotMatch(re, haystack, msg) {
  assert(!re.test(haystack), msg + ' (pattern ' + re + ')');
}

// Slice one Lua function/block by its opening marker and the next top-level
// declaration. Enough for source contracts without pretending to parse Lua.
function section(startMarker, endMarker) {
  var start = source.indexOf(startMarker);
  assert(start !== -1, 'missing section marker: ' + startMarker);
  var end = source.indexOf(endMarker, start + startMarker.length);
  assert(end !== -1, 'missing section end: ' + endMarker);
  return source.slice(start, end);
}

var playBody = section('function M.play(idsCsv, gapMs, priority, bypassGate)', 'function M.stop()');
var normalizeBody = section('local function normalizeClips(ids)', 'function M.onExtensionUnloaded()');
var duckingBody = section('local function readChannelVolume(ch)', 'local function stopPlaying()');
var statusBody = section('local function emitStatus()', 'function M.getDrivingMode()');
var spotterBody = section('local function updateSpotter(dtReal)', 'local function updateGForce(dtReal)');
var updateBody = section('function M.onUpdate(dtReal)', 'return M');
var priorityBody = section('M.PRIORITY = {', '-- state');

/* --------------------------------------------------------------------- tests */

test('play keeps the documented 4-argument signature', function () {
  mustMatch(/function M\.play\(idsCsv,\s*gapMs,\s*priority,\s*bypassGate\)/,
    source, 'M.play must declare idsCsv, gapMs, priority, bypassGate');
  mustMatch(/priority\s*=\s*math\.max\(0,\s*math\.min\(100,/, playBody, 'priority is clamped 0..100');
  mustMatch(/bypassGate\s*=\s*bypassGate\s*==\s*true/, playBody, 'bypassGate is normalised to boolean');
});

test('the legacy boolean third argument becomes priority 100 + bypass', function () {
  mustMatch(/type\(priority\)\s*==\s*'boolean'/, playBody, 'boolean third argument detected');
  mustMatch(/bypassGate\s*=\s*priority/, playBody, 'boolean is forwarded as bypassGate');
  mustMatch(/priority\s*=\s*priority and M\.PRIORITY\.safety/, playBody,
    'a true bypass is treated as a safety-priority call');
});

test('M.PRIORITY exposes the documented bands, safety = 100', function () {
  mustMatch(/M\.PRIORITY\s*=\s*{/, source, 'M.PRIORITY table exists');
  var bands = {
    traffic: 30, battle: 40, pace: 50, strategy: 60,
    telemetry: 70, reliability: 80, start: 90, finish: 95, safety: 100
  };
  Object.keys(bands).forEach(function (name) {
    mustMatch(new RegExp(name + '\\s*=\\s*' + bands[name] + '\\b'), priorityBody,
      'M.PRIORITY.' + name + ' must be ' + bands[name]);
  });
});

test('queue is priority-descending and stable by arrival', function () {
  var queueBody = section('local function enqueueClip(id, clip, priority)', 'local function makeQueueRoom');
  mustMatch(/\(q\.priority or 0\) < priority/, queueBody, 'inserts before lower priority only');
  mustMatch(/table\.insert\(queue, at, entry\)/, queueBody, 'stable insert index');
  mustMatch(/seq = queueSeq/, queueBody, 'entries carry arrival order');
  mustMatch(/PREEMPT_MARGIN\s*=\s*15/, source, 'preemption margin is 15 points');
  mustMatch(/priority >= M\.PRIORITY\.safety or priority >= playingPriority \+ PREEMPT_MARGIN/,
    playBody, 'preempt only at safety or playing + 15');
  mustMatch(/purgeQueueBelow\(priority\)/, playBody, 'queued calls below the winner are dropped');
});

test('MAX_QUEUE stays 24 and the lowest-priority tail is evicted', function () {
  mustMatch(/MAX_QUEUE\s*=\s*24\b/, source, 'MAX_QUEUE is 24');
  var roomBody = section('local function makeQueueRoom(n, priority)', 'local function purgeQueueBelow');
  mustMatch(/queue\[worst\]\.priority or 0\) > priority/, roomBody, 'never evict something better than the caller');
  mustMatch(/queue\[i\]\.seq or 0\) >= \(queue\[worst\]\.seq or 0\)/, roomBody,
    'equal priorities lose the newest tail entry');
});

test('normalizeClips preserves exact numbers and never returns {}', function () {
  mustNotMatch(/return\s*\{\s*\}/, normalizeBody, 'a resolvable sequence is never emptied');
  mustNotMatch(/phrase\.gapAhead3s|phrase\.gapAhead5s|phrase\.gapAheadBig/,
    normalizeBody, 'gaps must not become bucket phrases');
  mustNotMatch(/phrase\.gapBehindClose|phrase\.gapBehind2s/,
    normalizeBody, 'gap-behind must stay exact');
  mustNotMatch(/phrase\.lapSolid|phrase\.lap2|phrase\.lapPb/,
    normalizeBody, 'lap count/time must stay exact');
  mustNotMatch(/phrase\.fuelTight/, normalizeBody, 'fuel percentage must stay exact');
  mustNotMatch(/word\.tc|word\.abs|word\.map/, normalizeBody, 'no silent TC/ABS/map suppression');
  mustNotMatch(/id:match\('\^word%\.'\)|id:match\('\^num%\.'\)/,
    normalizeBody, 'no blanket word./num. rejection');

  mustMatch(/return ids/, normalizeBody, 'unhandled sequences pass through atomically');
  mustMatch(/#ids == 2 and ids\[1\] == 'word\.position'/, normalizeBody,
    'position fusion only for exactly word.position,num.N');
  mustMatch(/\^num%\.\(%d\+\)\$/, normalizeBody, 'numeric position atom is parsed');
  mustMatch(/v >= 1 and v <= 10/, normalizeBody, 'phrase.pN only for positions 1..10');
  mustMatch(/phrase\.p' \.\. v/, normalizeBody, 'lossless position phrase');
  mustMatch(/word\.lap|num\.point|word\.fuel/, normalizeBody,
    'comment/contract names the raw num/word passthrough');
});

test('normalizeClips is wired into play and fuseClips is gone', function () {
  mustMatch(/ids = normalizeClips\(ids\)/, playBody, 'play normalises before queueing');
  mustNotMatch(/fuseClips\s*\(/, source, 'no leftover fuseClips( calls');
});

test('high-G gate uses the raised thresholds and 4 deferred slots', function () {
  mustMatch(/GATE_LAT_ENTER\s*=\s*1\.45/, source, 'lateral gate enters at 1.45');
  mustMatch(/GATE_LONG_ENTER\s*=\s*-1\.15/, source, 'braking gate enters at -1.15');
  mustMatch(/GATE_LAT_RELEASE\s*=\s*0\.95/, source, 'lateral release at 0.95');
  mustMatch(/GATE_LONG_RELEASE\s*=\s*-0\.45/, source, 'braking release at -0.45');
  mustMatch(/GATE_RELEASE_MS\s*=\s*300/, source, '300 ms release hysteresis');
  mustMatch(/MAX_DEFERRED\s*=\s*4/, source, 'up to four deferred calls');
  mustMatch(/DEFERRED_TTL_MS\s*=\s*2500/, source, '2.5 s deferred TTL');
  mustMatch(/priority >= M\.PRIORITY\.reliability or isUrgentSafetyOrSpotter\(ids\)/,
    playBody, 'only priority < 80 and non-urgent calls are gated');
  mustMatch(/releaseDeferredCalls\(\)/, updateBody, 'deferred calls are pumped every frame');
  var releaseBody = section('local function releaseDeferredCalls()', '-- idsCsv:');
  mustMatch(/not isHighG or \(clockMs - d\.queuedAt\) >= DEFERRED_TTL_MS/, releaseBody,
    'release when the gate opens or the TTL expires');
});

test('driving mode API and broadcast gating exist', function () {
  mustMatch(/function M\.setDrivingMode\(mode\)/, source, 'M.setDrivingMode exists');
  mustMatch(/function M\.getDrivingMode\(\)/, source, 'M.getDrivingMode exists');
  mustMatch(/drivingMode\s*=\s*'auto'/, source, 'auto is the default');
  mustMatch(/mode = resolveDrivingMode\(\)/, statusBody, 'emitStatus includes mode');
  mustMatch(/isBroadcastMode\(\) then return end/, spotterBody,
    'broadcast disables spotter, hazard and recovery radar');
  mustMatch(/if not directorManaged and not isBroadcastMode\(\) then/, updateBody,
    'broadcast suppresses setup-change acknowledgements');
  mustMatch(/not isHighG and not isBroadcastMode\(\)/, source,
    'broadcast suppresses live setup coaching');
});

test('ducking only restores channels whose volume was readable', function () {
  mustMatch(/Engine\.Audio\.getChannelVolume/, duckingBody,
    'getChannelVolume fallback is used');
  mustMatch(/VariableRegistry\.get/, duckingBody, 'registry override is consulted');
  mustMatch(/return nil/, duckingBody, 'unknown channel volume reports nil');
  mustNotMatch(/local\s+baseVol\s*=\s*1\.0/, duckingBody, 'no blind 1.0 base volume');
  mustNotMatch(/originalVolumes\[ch\]\s*or\s*1\.0/, duckingBody, 'no blind 1.0 restore');
  mustNotMatch(/setChannelVolume\(ch,\s*1\.0\)/, duckingBody, 'never restore a guessed 1.0');
  mustMatch(/pairs\(originalVolumes\)/, duckingBody, 'only captured channels are restored');
});

test('internal calls carry the documented priorities', function () {
  mustMatch(/M\.play\('(?:phrase|cc4\.spotter)\.carLeft[^\n]*M\.PRIORITY\.safety\)/, source,
    'spotter calls are safety priority');
  mustMatch(/M\.play\('phrase\.trackClear', nil, M\.PRIORITY\.safety\)/, source,
    'hazard clear is safety priority');
  mustMatch(/M\.play\('phrase\.spinRecover/, source, 'recovery call present');
  mustMatch(/phrase\.spinRecover[^\n]*M\.PRIORITY\.safety\)/, source,
    'recovery is safety priority');
  mustMatch(/M\.play\('phrase\.intelStraightSpeed', nil, M\.PRIORITY\.traffic\)/, source,
    'intel is traffic priority');
  mustMatch(/M\.play\('phrase\.ackTc', nil, M\.PRIORITY\.pace\)/, source,
    'setup acknowledgements are pace priority');
  mustMatch(/M\.play\('phrase\.radioSolid', nil, M\.PRIORITY\.pace\)/, source,
    'query responses are pace priority');
});

test('selftest, setPack, mute and status remain public', function () {
  ['M.selftest', 'M.setPack', 'M.mute', 'M.status', 'M.play', 'M.stop',
    'M.queryRadio', 'M.onSetupChange', 'M.onUpdate'].forEach(function (name) {
    mustMatch(new RegExp('function ' + name.replace('.', '\\.') + '\\('), source,
      name + ' must stay a public function');
  });
  mustMatch(/mode %s/, section('function M.status()', 'function M.setPack'), 'status reports the mode');
});

/* -------------------------------------------------------------------- report */

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
if (failed) {
  failures.forEach(function (f) {
    console.log('FAILED: ' + f.name);
    if (f.error && f.error.stack) console.log(f.error.stack);
  });
  process.exit(1);
}
