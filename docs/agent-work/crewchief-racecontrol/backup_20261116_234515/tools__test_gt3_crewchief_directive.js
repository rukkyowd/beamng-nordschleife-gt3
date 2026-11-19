/* GT3 Crew Chief - directive lifecycle tests.
 *
 * The layout is re-applied while a mission loads, which leaves two or three
 * live copies of this directive. Before the owner token existed, every callout
 * played two or three times a few milliseconds apart, and a stale instance
 * being destroyed could disarm the live one.
 *
 * This mounts the real directive definition against a fake AngularJS host and
 * checks the ownership rules. No game, no browser, no Angular download.
 */
'use strict';

var path = require('path');

var APP_DIR = path.join(__dirname, '..', 'ui', 'modules', 'apps', 'GT3CrewChief');

var passed = 0;
var failed = 0;

function test(name, fn) {
  try { fn(); passed++; console.log('  ok   ' + name); }
  catch (e) { failed++; console.log('  FAIL ' + name + '\n         ' + (e && e.message ? e.message : e)); }
}
function assert(cond, msg) { if (!cond) throw new Error(msg || 'assertion failed'); }

/* --------------------------------------------------------------- fake host */

var luaCalls = [];
var capturedDirective = null;

global.XMLHttpRequest = function () {};
global.XMLHttpRequest.prototype.open = function () {};
global.XMLHttpRequest.prototype.send = function () {
  this.status = 200;
  this.responseText = JSON.stringify({ pack: 'crewchief_en', clips: { 'phrase.green': { file: 'phrase.green.wav', ms: 100 } } });
  if (this.onload) this.onload();
};
global.localStorage = { getItem: function () { return null; }, setItem: function () {} };

global.window = {
  bngApi: { engineLua: function (cmd) { luaCalls.push(cmd); } },
  StreamsManager: { add: function () {}, remove: function () {} },
  angular: {
    module: function () {
      return {
        directive: function (name, def) {
          if (name === 'gt3CrewChief') capturedDirective = def;
          return this;
        }
      };
    }
  },
  setTimeout: function (fn) { return 0; },  // do not actually wait
  console: console
};

require(path.join(APP_DIR, 'app.js'));

/* ------------------------------------------------------------- fake angular */

function makeScope() {
  var handlers = {};
  return {
    $on: function (name, cb) { (handlers[name] = handlers[name] || []).push(cb); },
    $emit: function (name, payload) {
      (handlers[name] || []).forEach(function (cb) { cb({}, payload); });
    },
    handlers: handlers
  };
}

function makeElement() {
  var panel = {
    style: {},
    textContent: ''
  };
  var el = [{ querySelector: function (sel) { return sel === '.cc-panel' ? panel : null; } }];
  el._panel = panel;
  return el;
}

var intervalCallbacks = [];
function fakeInterval(fn) { intervalCallbacks.push(fn); return { cancel: function () {} }; }
fakeInterval.cancel = function () {};

var def = null;
function getDirective() {
  if (def) return def;
  assert(capturedDirective, 'directive was not registered');
  // Angular invokes the array with the injected services.
  var factory = capturedDirective[capturedDirective.length - 1];
  var deps = capturedDirective.slice(0, -1).map(function (name) {
    if (name === '$interval') return fakeInterval;
    return undefined;
  });
  def = factory.apply(null, deps);
  return def;
}

function mount() {
  var scope = makeScope();
  var element = makeElement();
  getDirective().link(scope, element);
  return { scope: scope, element: element };
}

/* -------------------------------------------------------------------- tests */

test('directive registers and links without throwing', function () {
  var a = mount();
  assert(a.scope.handlers.GT3RaceState, 'listens for the state broadcast');
  assert(a.scope.handlers.GT3CrewChief, 'listens for keybind commands');
  assert(a.element._panel, 'wires the diagnostics panel');
});

test('linking asks the engine to load the radio extension', function () {
  luaCalls.length = 0;
  mount();
  var loads = luaCalls.filter(function (c) { return /extensions\.load\('gt3CrewChief'\)/.test(c); });
  assert(loads.length >= 1, 'expected extension load, got: ' + JSON.stringify(luaCalls));
});

test('only the newest instance reacts to a keybind press', function () {
  var first = mount();
  var second = mount();          // layout re-applied: duplicate instance
  luaCalls.length = 0;

  first.scope.$emit('GT3CrewChief', { cmd: 'test' });
  second.scope.$emit('GT3CrewChief', { cmd: 'test' });

  var plays = luaCalls.filter(function (c) { return /\.play\(/.test(c); });
  assert(plays.length === 1,
    'expected exactly one play for one keypress, got ' + plays.length + ': ' + JSON.stringify(luaCalls));
});

test('the newest instance owns playback after a duplicate links', function () {
  var first = mount();
  var second = mount();
  luaCalls.length = 0;
  second.scope.$emit('GT3CrewChief', { cmd: 'say', id: 'phrase.green' });
  assert(luaCalls.some(function (c) { return /gt3CrewChief\.play/.test(c); }),
    'newest instance must be able to speak');
  luaCalls.length = 0;
  first.scope.$emit('GT3CrewChief', { cmd: 'say', id: 'phrase.green' });
  assert(!luaCalls.some(function (c) { return /gt3CrewChief\.play/.test(c); }),
    'stale instance must stay silent');
});

test('a stale instance being destroyed does not disarm the live one', function () {
  var first = mount();
  var second = mount();
  first.scope.$emit('$destroy');
  luaCalls.length = 0;
  second.scope.$emit('GT3CrewChief', { cmd: 'say', id: 'phrase.green' });
  assert(luaCalls.some(function (c) { return /gt3CrewChief\.play/.test(c); }),
    'live instance still speaks after the stale one is destroyed');
});

test('destroying the newest instance hands ownership to a survivor', function () {
  // The layout re-apply path destroys copies in arbitrary order. Before the
  // live-token registry, killing the newest copy nulled the single owner and
  // every survivor went silent for the rest of the session.
  var first = mount();
  var second = mount();
  second.scope.$emit('$destroy');
  luaCalls.length = 0;
  first.scope.$emit('GT3CrewChief', { cmd: 'say', id: 'phrase.green' });
  assert(luaCalls.some(function (c) { return /gt3CrewChief\.play/.test(c); }),
    'oldest surviving instance must take over playback');
});

test('a destroyed instance can never speak again', function () {
  var first = mount();
  var second = mount();
  second.scope.$emit('$destroy');
  luaCalls.length = 0;
  second.scope.$emit('GT3CrewChief', { cmd: 'say', id: 'phrase.green' });
  assert(!luaCalls.some(function (c) { return /gt3CrewChief\.play/.test(c); }),
    'destroyed instance is inert');
});

test('survivors keep the shared stream registration', function () {
  // Isolate: earlier tests leave mounted instances in the registry.
  global.window.GT3CrewChiefTokens = {};
  var removed = [];
  global.window.StreamsManager.remove = function (names) { removed.push(names); };
  var first = mount();
  var second = mount();
  second.scope.$emit('$destroy');
  assert(removed.length === 0, 'an owner teardown with a survivor must not remove streams');
  first.scope.$emit('$destroy');
  assert(removed.length > 0, 'the last instance releases the streams');
  global.window.StreamsManager.remove = function () {};
});

test('the diagnostics panel shows why radio is not working', function () {
  var a = mount();
  a.scope.$emit('GT3CrewChief', { cmd: 'debug' });
  var text = a.element._panel.textContent;
  assert(/crew chief/i.test(text), 'panel has a title: ' + text);
  assert(/clips/i.test(text), 'panel reports clip count: ' + text);
  assert(a.element._panel.style.display === 'block', 'panel becomes visible');
});

test('a failed manifest does not silence the panel or the player', function () {
  var original = global.XMLHttpRequest.prototype.send;
  global.XMLHttpRequest.prototype.send = function () {
    this.status = 404;
    if (this.onerror) this.onerror();
  };
  try {
    var a = mount();
    a.scope.$emit('GT3CrewChief', { cmd: 'debug' });
    assert(/manifest/i.test(a.element._panel.textContent),
      'panel surfaces the manifest problem: ' + a.element._panel.textContent);
  } finally {
    global.XMLHttpRequest.prototype.send = original;
  }
});

/* ------------------------------------------------------------------- report */

console.log('\n' + passed + ' passed, ' + failed + ' failed\n');
if (failed) process.exit(1);
