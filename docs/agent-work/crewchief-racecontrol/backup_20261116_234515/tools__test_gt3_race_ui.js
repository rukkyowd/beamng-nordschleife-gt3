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
const interval = () => 1; interval.cancel = () => {};
const timeout = (f, delay) => { if (!delay) f(); return f; }; timeout.cancel = () => {};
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
console.log('PASS combined HUD payload: race/grid state, speed, lap, pit and blue flag fields');
