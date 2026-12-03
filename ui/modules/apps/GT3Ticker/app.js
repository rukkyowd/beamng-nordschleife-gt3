/* global angular, bngApi */
/*
 * GT3 Race Control Ticker - event queue with priority colours (v4).
 * Data in: guihooks.trigger('GT3RaceState', payload).events[] / session / flags
 */
angular.module('beamng.apps').directive('gt3Ticker', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Ticker/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var STALE_MS = 1500;
      var DESIGN_H = 32;
      var HOLD_MS = 7000;        // how long a message stays before the idle line returns
      var QUEUE_MAX = 4;

      var hud = scope.hud = {
        feed: false, live: false,
        tag: 'RACE CONTROL', msg: '', cls: '', holding: false,
        lap: null, laps: null, flag: 'green', clock: '',
        frame: {}
      };

      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      function fmtClock(sec) {
        if (!isNum(sec) || sec < 0) return '';
        sec = Math.floor(sec);
        return pad(Math.floor(sec / 60), 2) + ':' + pad(sec % 60, 2);
      }
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || DESIGN_H;
        var w = el.clientWidth || 600;
        var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* priority tags: flags shout, info whispers */
      function styleFor(type, text) {
        var t = String(type || '').toLowerCase();
        var up = String(text || '').toUpperCase();
        if (t === 'fastest' || up.indexOf('FASTEST LAP') === 0) return {tag: 'FASTEST', cls: 'fastest'};
        if (t === 'flag' || up.indexOf('BLUE FLAG') >= 0) return {tag: 'FLAG', cls: 'blue'};
        if (t === 'yellow' || up.indexOf('YELLOW') === 0 || up.indexOf('CAUTION') >= 0) return {tag: 'FLAG', cls: 'yellow'};
        if (t === 'red' || up.indexOf('RED FLAG') >= 0) return {tag: 'FLAG', cls: 'red'};
        if (t === 'green' || up.indexOf('GREEN') === 0 || up.indexOf('TRACK CLEAR') >= 0) return {tag: 'RACE CONTROL', cls: 'green'};
        if (t === 'finish' || t === 'chequered' || up.indexOf('CHEQUER') >= 0 || up.indexOf('FINISH') >= 0) return {tag: 'RESULT', cls: 'cheq'};
        if (t === 'battle' || up.indexOf('PASSED') >= 0) return {tag: 'BATTLE', cls: 'battle'};
        if (t === 'pit') return {tag: 'PIT LANE', cls: 'info'};
        return {tag: 'RACE CONTROL', cls: 'info'};
      }

      /* message importance: a flag must never wait behind an informational hold */
      function rankFor(type, text) {
        var t = String(type || '').toLowerCase();
        var up = String(text || '').toUpperCase();
        if (t === 'red' || up.indexOf('RED FLAG') >= 0) return 100;
        if (t === 'yellow' || t === 'flag' || up.indexOf('YELLOW') === 0 || up.indexOf('CAUTION') >= 0 || up.indexOf('BLUE FLAG') >= 0) return 90;
        if (t === 'green' || t === 'finish' || t === 'chequered' || up.indexOf('GREEN') === 0 ||
            up.indexOf('TRACK CLEAR') >= 0 || up.indexOf('CHEQUER') >= 0 || up.indexOf('FINISH') >= 0) return 80;
        if (t === 'fastest' || up.indexOf('FASTEST LAP') === 0) return 60;
        if (t === 'battle' || up.indexOf('PASSED') >= 0) return 40;
        return 10;
      }

      function flagOfEvent(ev) {
        var t = String((ev && ev.type) || '').toLowerCase();
        var up = String((ev && ev.text) || '').toUpperCase();
        if (t === 'red' || up.indexOf('RED FLAG') >= 0) return 'red';
        if (t === 'yellow' || up.indexOf('YELLOW') === 0 || up.indexOf('CAUTION') >= 0) return 'yellow';
        if (t === 'chequered' || t === 'finish' || up.indexOf('CHEQUER') >= 0) return 'cheq';
        if (t === 'green' || up.indexOf('GREEN FLAG') === 0) return 'green';
        return null;
      }

      function flagMessage(flag) {
        if (flag === 'cheq') return {tag: 'RESULT', cls: 'cheq', msg: 'SESSION COMPLETE \u2014 RESULTS PROVISIONAL', key: 'flag:cheq', rank: 80};
        if (flag === 'red') return {tag: 'FLAG', cls: 'red', msg: 'RED FLAG \u2014 SESSION STOPPED', key: 'flag:red', rank: 100};
        if (flag === 'yellow') return {tag: 'FLAG', cls: 'yellow', msg: 'YELLOW FLAG \u2014 CAUTION ON TRACK', key: 'flag:yellow', rank: 90};
        if (flag === 'green') return {tag: 'RACE CONTROL', cls: 'green', msg: 'GREEN FLAG \u2014 RACING', key: 'flag:green', rank: 80};
        return null;
      }

      function defaultMessage() {
        if (hud.flag === 'cheq' || hud.flag === 'red' || hud.flag === 'yellow') return flagMessage(hud.flag);
        if (!hud.live) {
          var msg = hud.phase === 'GARAGE_WARMUP' ? 'GARAGE \u2014 WARM-UP' : 'FORMATION \u2014 AWAITING GREEN FLAG';
          return {tag: 'RACE CONTROL', cls: 'info', msg: msg};
        }
        return flagMessage('green');
      }

      function show(m, key) {
        hud.tag = m.tag; hud.msg = m.msg; hud.cls = m.cls; hud.msgKey = key;
      }

      /* the player's own lap, not the leader's; session.lap is only the fallback */
      function playerLap(data, s) {
        var rows = Array.isArray(data.standings) ? data.standings : [];
        var pid = (data.playerId != null) ? String(data.playerId)
          : (data.player && data.player.id != null ? String(data.player.id) : null);
        if (pid != null) {
          for (var i = 0; i < rows.length; i++) {
            var r = rows[i];
            if (r && String(r.id) === pid && isNum(r.lap)) return r.lap;
          }
        }
        return isNum(s.lap) ? s.lap : null;
      }

      var prev = {eventKey: null, lap: null, flag: null};
      var holdTimer = null;
      var pending = [];        // messages waiting behind the one on screen
      var current = null;      // message currently holding the ticker
      var msgSeq = 0;

      /* stable identity for an event: publisher key when present, else type+text+lap */
      function eventKeyOf(ev) {
        if (ev && ev.key != null && ev.key !== '') return String(ev.key);
        return String((ev && ev.type) || '') + '|' + String((ev && ev.text) || '') + '|' + (ev && isNum(ev.lap) ? ev.lap : '');
      }

      function toMessage(ev) {
        var style = styleFor(ev.type, ev.text);
        return {
          tag: style.tag, cls: style.cls,
          msg: String(ev.text || ev.type || '').toUpperCase(),
          t: ev.t, key: eventKeyOf(ev), rank: rankFor(ev.type, ev.text)
        };
      }

      /* one message on screen at a time; the backlog drains on the same hold clock */
      function advance() {
        $timeout.cancel(holdTimer);
        holdTimer = null;
        if (!pending.length) {
          var d = defaultMessage();
          current = null;
          hud.holding = false;
          show(d, 'idle:' + d.msg);
          return;
        }
        var m = pending.shift();
        current = m;
        prev.eventKey = m.key;
        hud.holding = true;
        show(m, 'm' + (++msgSeq));
        holdTimer = $timeout(advance, HOLD_MS);
      }

      /* keep the highest-value backlog when a burst overflows the short queue */
      function trimQueue() {
        while (pending.length > QUEUE_MAX) {
          var low = 0;
          for (var i = 1; i < pending.length; i++) {
            if ((pending[i].rank || 0) < (pending[low].rank || 0)) low = i;
          }
          pending.splice(low, 1);
        }
      }

      function enqueue(m) {
        if (!m || !m.msg) return;
        if (m.key === prev.eventKey) return;
        for (var i = 0; i < pending.length; i++) if (pending[i].key === m.key) return;

        var rank = m.rank || 0;
        if (hud.holding && current && rank > (current.rank || 0)) {
          // A louder message takes the screen immediately. Drop the queued
          // messages it outranks; anything at least as important still drains
          // after this hold instead of being silently lost.
          $timeout.cancel(holdTimer);
          holdTimer = null;
          pending = pending.filter(function (q) { return (q.rank || 0) >= rank; });
          current = m;
          prev.eventKey = m.key;
          show(m, 'm' + (++msgSeq));
          holdTimer = $timeout(advance, HOLD_MS);
          return;
        }

        pending.push(m);
        trimQueue();
        if (!hud.holding) advance();
      }

      var lastMessage = 0;
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var s = data.session || {};
            var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
            hud.live = s.state ? s.state === 'racing' : !finished;
            hud.laps = isNum(s.laps) ? s.laps : null;
            hud.lap = playerLap(data, s);
            var explicitFlag = (data.flags && data.flags.session) || null;
            hud.flag = explicitFlag || (finished ? 'cheq' : hud.live ? 'green' : 'grid');
            hud.phase = s.phase;
            hud.clock = fmtClock(s.sessionTime);

            // dedicated events win over derived lap messages; a tick can carry several
            var evs = Array.isArray(data.events) ? data.events : [];
            var flagEventSeen = false;
            if (evs.length) {
              for (var i = 0; i < evs.length; i++) {
                var ev = evs[i];
                if (!ev || (!ev.text && !ev.type)) continue;
                // A published event repeats on every broadcast until it falls
                // out of the window. Classify its flag (that is session state)
                // but do not rebuild a message the ticker already holds: the
                // per-event string work was most of this panel's payload cost.
                var evFlag = flagOfEvent(ev);
                if (evFlag) {
                  flagEventSeen = true;
                  if (!explicitFlag) hud.flag = evFlag;
                }
                var evKey = eventKeyOf(ev);
                if (evKey === prev.eventKey) continue;
                var queued = false;
                for (var qi = 0; qi < pending.length; qi++) {
                  if (pending[qi].key === evKey) { queued = true; break; }
                }
                if (queued) continue;
                enqueue(toMessage(ev));
              }
            }

            // A flag change without a dedicated event still preempts normal
            // traffic: the session flag is the authoritative state.
            if (!flagEventSeen && prev.flag != null && hud.flag !== prev.flag) {
              enqueue(flagMessage(hud.flag));
            }

            if (!evs.length && hud.live && hud.lap != null && prev.lap != null && hud.lap > prev.lap) {
              var final = hud.laps && hud.lap === hud.laps;
              enqueue(final
                ? {tag: 'RACE CONTROL', cls: 'final', msg: 'FINAL LAP \u2014 PUSH TO THE LINE', t: hud.lap, key: 'final:' + hud.lap, rank: 40}
                : {tag: 'RACE CONTROL', cls: '', msg: 'LAP ' + hud.lap + (hud.laps ? ' OF ' + hud.laps : '') + ' BEGINS', t: hud.lap, key: 'lap:' + hud.lap, rank: 10});
            }

            // An idle ticker always speaks for the current session state.
            if (!hud.holding) {
              var d = defaultMessage();
              show(d, 'idle:' + d.msg);
            }
            prev.flag = hud.flag;
            prev.lap = hud.lap;
          } catch (e) {
            if (window.console) console.warn('[GT3Ticker] payload error', e);
          }
        });
      });

      function wake() {
        bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
      }
      wake();
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false; hud.msg = ''; hud.tag = 'RACE CONTROL'; hud.holding = false;
          prev.eventKey = null; prev.lap = null; prev.flag = null;
          current = null;
          pending.length = 0;
          $timeout.cancel(holdTimer);
        }
        if (!hud.feed) wake();
        updateFrame();
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      $timeout(updateFrame, 0);

      scope.$on('$destroy', function () {
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
        $timeout.cancel(holdTimer);
        pending.length = 0;
      });
    }
  };
}]);
