// GT3RaceControl combined app: current mission payload contract.
const fs = require('fs'), vm = require('vm'), assert = require('assert');
let factory;
vm.runInNewContext(fs.readFileSync('ui/modules/apps/GT3RaceControl/app.js', 'utf8'), {
  angular: {module: () => ({directive: (_, f) => factory = f})},
  bngApi: {engineLua: () => {}}, Date,
  window: {addEventListener: () => {}, removeEventListener: () => {}, innerHeight: 1080, innerWidth: 1920},
  console
});
if (Array.isArray(factory)) factory = factory[factory.length - 1];
let clock = 0;
let timers = [];
const interval = () => 1; interval.cancel = () => {};
const timeout = (f, delay) => {
  const t = {f, at: clock + (delay || 0)};
  if (!delay) { f(); return t; }
  timers.push(t);
  return t;
};
timeout.cancel = t => {
  if (!t) return;
  const i = timers.indexOf(t);
  if (i >= 0) timers.splice(i, 1);
};
function advance(ms) {
  clock += ms;
  for (let guard = 0; guard < 200; guard++) {
    let idx = -1, best = Infinity;
    for (let i = 0; i < timers.length; i++) {
      if (timers[i].at <= clock && timers[i].at < best) { best = timers[i].at; idx = i; }
    }
    if (idx < 0) break;
    const t = timers.splice(idx, 1)[0];
    t.f();
  }
}
const events = {};
const scope = {$on: (n, f) => events[n] = f, $evalAsync: f => f()};
factory(interval, timeout).link(scope, [{clientHeight: 1080, clientWidth: 1920, querySelector: () => null}]);

assert.equal(scope.hud.feed, false);
events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'racing', lap: 2, laps: 4, cars: 1, sessionTime: 25},
  standings: [{id: 1, pos: 1, lap: 2, speed: 123, isPlayer: true, blueFlag: true, inPit: true}]
});
assert.equal(scope.hud.feed, true, 'race feed marks the HUD live');
assert.equal(scope.hud.live, true, 'racing session is live');
assert.equal(scope.hud.me.speed, 123, 'speed reaches the player row');
assert.equal(scope.hud.me.blueFlag, true, 'blue flag reaches the player row');
assert.equal(scope.hud.me.inPit, true, 'pit state reaches the player row');
assert.equal(scope.hud.lap, 2, 'lap number is published');
assert.equal(scope.hud.laps, 4, 'lap count is published');
assert.equal(scope.hud.total, 1, 'car count is published');

events.GT3RaceState(null, {
  session: {state: 'grid', lap: 1, laps: 4, cars: 1},
  standings: [{id: 1, pos: 1, lap: 1, speed: 0, isPlayer: true}]
});
assert.equal(scope.hud.live, false, 'grid state is not live');
assert.equal(scope.hud.lap, 1, 'grid lap is published');
assert.equal(scope.hud.me.blueFlag, undefined, 'absent flag fields do not leak between payloads');

// Ticker: newest event holds for 9 s, then falls back to the live flag.
assert.equal(scope.hud.ticker, 'GREEN FLAG \u2014 RACING');
events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'racing', lap: 2, laps: 4, cars: 1, sessionTime: 26},
  standings: [{id: 1, pos: 1, lap: 2, isPlayer: true}],
  events: [{type: 'info', text: 'PIT LANE OPEN', t: 30}]
});
assert.equal(scope.hud.ticker, 'PIT LANE OPEN', 'newest event reaches the ticker');
advance(4000);
events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'racing', lap: 2, laps: 4, cars: 1, sessionTime: 30},
  standings: [{id: 1, pos: 1, lap: 2, isPlayer: true}],
  events: [{type: 'info', text: 'PIT LANE STILL OPEN', t: 31}]
});
assert.equal(scope.hud.ticker, 'PIT LANE STILL OPEN', 'an event during the hold restarts the clock');
advance(5000);
assert.equal(scope.hud.ticker, 'PIT LANE STILL OPEN', 'the newest event keeps its full hold');
advance(4000);
assert.equal(scope.hud.ticker, 'GREEN FLAG \u2014 RACING', 'ticker falls back to the current flag');

events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'racing', lap: 2, laps: 4, cars: 1, sessionTime: 35},
  flags: {session: 'yellow'},
  standings: [{id: 1, pos: 1, lap: 2, isPlayer: true}],
  events: [{type: 'yellow', text: 'YELLOW FLAG SECTOR 2', t: 32}]
});
assert.equal(scope.hud.ticker, 'YELLOW FLAG SECTOR 2');
advance(9000);
assert.equal(scope.hud.ticker, 'YELLOW FLAG \u2014 CAUTION ON TRACK', 'ticker falls back to the current yellow flag');

// Finish card time preference: finishTime, then player.totalTime, then sessionTime.
events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'finished', lap: 3, laps: 3, cars: 1, sessionTime: 500, finishTime: 470},
  player: {id: 1, totalTime: 480},
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485}]
});
assert.equal(scope.hud.finish.totalTime, '7:50.000', 'session finishTime is preferred');

events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'racing', lap: 1, laps: 3, cars: 1, sessionTime: 5},
  standings: [{id: 1, pos: 1, lap: 1, isPlayer: true}]
});
events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'finished', lap: 3, laps: 3, cars: 1, sessionTime: 500},
  player: {id: 1, totalTime: 480},
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485}]
});
assert.equal(scope.hud.finish.totalTime, '8:00.000', 'player totalTime is the next preference');

events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'racing', lap: 1, laps: 3, cars: 1, sessionTime: 5},
  standings: [{id: 1, pos: 1, lap: 1, isPlayer: true}]
});
events.GT3RaceState(null, {
  playerId: 1,
  session: {state: 'finished', lap: 3, laps: 3, cars: 1, sessionTime: 500},
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485}]
});
assert.equal(scope.hud.finish.totalTime, '8:20.000', 'sessionTime is the final combined-HUD fallback');

console.log('PASS combined HUD payload: race/grid state, speed, lap, pit and blue flag fields, ticker hold and finish-time preference');
