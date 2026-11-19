/* GT3 Crew Chief - intercom player contract tests.
 *
 * BeamNG's CEF has no audio output, so in game every callout goes through
 * lua/ge/extensions/gt3CrewChief.lua via Engine.Audio.intercomPlayPacenote.
 * These tests pin the JS side of that contract: what command is emitted, what
 * duration is reported, and that a failed manifest never silences the app.
 *
 * No BeamNG and no browser required.
 */
'use strict';

var path = require('path');

var APP_DIR = path.join(__dirname, '..', 'ui', 'modules', 'apps', 'GT3CrewChief');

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

function assertEqual(actual, expected, msg) {
  if (actual !== expected) {
    throw new Error((msg || 'value') + ': expected ' + JSON.stringify(expected) +
      ' but got ' + JSON.stringify(actual));
  }
}

/* ------------------------------------------------------------------ fixtures */

// app.js resolves `root` at require time, so the fake host window must exist
// before the module is loaded. This is exactly what BeamNG provides in game.
var commands = [];
var stubManifest = {
  pack: 'crewchief_en',
  clips: {
    'phrase.green': { file: 'phrase.green.wav', ms: 100 },
    'num.1': { file: 'num.1.wav', ms: 200 }
  }
};
var manifestFails = false;
var lastRequestUrl = null;

function FakeXHR() {
  this.status = 200;
  this.responseText = '';
}
FakeXHR.prototype.open = function (method, url) { lastRequestUrl = url; };
FakeXHR.prototype.send = function () {
  var self = this;
  // Async like the real thing, but flushed synchronously by the test helper.
  pending = function () {
    if (manifestFails) { self.status = 404; self.responseText = ''; if (self.onerror) self.onerror(); return; }
    self.status = 200;
    self.responseText = JSON.stringify(stubManifest);
    if (self.onload) self.onload();
  };
};
var pending = null;

function flush() {
  var fn = pending;
  pending = null;
  if (fn) fn();
}

global.window = {
  bngApi: {
    engineLua: function (cmd) { commands.push(cmd); }
  }
};
global.XMLHttpRequest = FakeXHR;
global.localStorage = {
  _v: {},
  getItem: function (k) { return this._v[k] === undefined ? null : this._v[k]; },
  setItem: function (k, v) { this._v[k] = String(v); }
};

var CC = require(path.join(APP_DIR, 'app.js'));

/* --------------------------------------------------------------------- tests */

test('in-game player selection prefers the engine intercom', function () {
  var p = CC.createPlayer({});
  assert(p instanceof CC.IntercomPlayer, 'expected IntercomPlayer when bngApi exists');
  assertEqual(p.mode, 'intercom', 'mode');
});

test('load asks the engine to load the extension before any call', function () {
  commands.length = 0;
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  assert(commands.length >= 1, 'expected an engineLua call');
  assert(/extensions\.load\('gt3CrewChief'\)/.test(commands[0]), 'expected extension load, got: ' + commands[0]);
  assert(/\/GT3CrewChief\/audio\/crewchief_en\/manifest\.json$/.test(lastRequestUrl || ''),
    'manifest url: ' + lastRequestUrl);
});

test('manifest failure still marks the player ready', function () {
  manifestFails = true;
  var p = CC.createPlayer({});
  var result = null;
  p.load('crewchief_en', function (err, stats) { result = { err: err, stats: stats }; });
  flush();
  manifestFails = false;
  assert(result, 'callback must fire');
  assert(result.err, 'error is reported');
  assertEqual(p.ready, true, 'ready must not stay false, or every call is silenced');
});

test('manifest success reports the clip count', function () {
  var p = CC.createPlayer({});
  var result = null;
  p.load('crewchief_en', function (err, stats) { result = { err: err, stats: stats }; });
  flush();
  assertEqual(result.err, null, 'no error');
  assertEqual(p.ready, true, 'ready');
  assertEqual(p.count(), 2, 'clip count');
});

test('play emits a clip sequence and returns the spoken duration', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  commands.length = 0;

  var ms = p.play({ clips: ['phrase.green', 'num.1'] });
  // (100 + 70) + (200 + 70)
  assertEqual(ms, 440, 'duration');

  var call = commands.filter(function (c) { return /gt3CrewChief\.play/.test(c); })[0];
  assert(call, 'expected a play command, got: ' + JSON.stringify(commands));
  assert(call.indexOf("gt3CrewChief.play('phrase.green,num.1', 70)") !== -1, 'command shape: ' + call);
  assert(p.isSpeaking(), 'reports speaking while the transmission is live');
});

test('stop emits an engine stop so the radio actually goes quiet', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  p.play({ clips: ['phrase.green'] });
  commands.length = 0;
  p.stop();
  var call = commands.filter(function (c) { return /gt3CrewChief\.stop/.test(c); })[0];
  assert(call, 'expected a stop command');
  assertEqual(p.isSpeaking(), false, 'no longer speaking');
});

test('a disabled player never reaches the engine', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  p.setEnabled(false);
  commands.length = 0;
  assertEqual(p.play({ clips: ['phrase.green'] }), 0, 'returns 0 when disabled');
  assertEqual(commands.length, 0, 'no engine traffic');
});

test('unknown clip ids are still forwarded and timed, not dropped', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  var ms = p.play({ clips: ['phrase.notInManifest'] });
  assert(ms > 0, 'unknown ids fall back to a default duration');
});

test('priority is forwarded as third argument when supplied', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  commands.length = 0;

  p.play({ clips: ['phrase.green'], priority: 50 });
  var call = commands.filter(function (c) { return /gt3CrewChief\.play/.test(c); })[0];
  assert(call, 'expected play command');
  assert(call.indexOf("gt3CrewChief.play('phrase.green', 70, 50)") !== -1,
         'expected priority forwarded: ' + call);
});

test('bypassGate is forwarded as fourth argument when true', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  commands.length = 0;

  p.play({ clips: ['phrase.green'], priority: 100, bypassGate: true });
  var call = commands.filter(function (c) { return /gt3CrewChief\.play/.test(c); })[0];
  assert(call, 'expected play command');
  assert(call.indexOf("gt3CrewChief.play('phrase.green', 70, 100, true)") !== -1,
         'expected bypassGate forwarded: ' + call);
});

test('legacy 2-arg shape is preserved when priority is omitted', function () {
  var p = CC.createPlayer({});
  p.load('crewchief_en');
  flush();
  commands.length = 0;

  p.play({ clips: ['phrase.green'] });
  var call = commands.filter(function (c) { return /gt3CrewChief\.play/.test(c); })[0];
  assert(call, 'expected play command');
  assert(call.indexOf("gt3CrewChief.play('phrase.green', 70)") !== -1,
         'expected 2 args: ' + call);
  assert(call.indexOf(', 70,') === -1, 'no extra arguments');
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
