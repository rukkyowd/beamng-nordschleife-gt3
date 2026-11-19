/* global angular, bngApi */
/*
 * GT3 Race Events - split out of GT3 Race Control v3.
 * Full-screen overlay: one-shot wipes (position / fastest lap / final lap / flags),
 * finish card and broadcast intro. Invisible unless an event fires.
 * Data in: guihooks.trigger('GT3RaceState', payload)
 */
angular.module('beamng.apps').directive('gt3RaceEvents', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3RaceEvents/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var NODE_COUNT = 1039;
      var WIPE_MS = 2800;

      var hud = scope.hud = {
        feed: false, live: false,
        trackName: 'NORDSCHLEIFE', series: 'GT3', raceName: 'RACE 01',
        lap: null, laps: null, flag: 'green',
        total: 0, me: null,
        wipes: [], finish: null, intro: null,
        frame: {}
      };

      /* formatting */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return '--:--.---';
        var m = Math.floor(sec / 60), s = sec - m * 60;
        return m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
      }
      function carTag(c) { return c ? (c.no != null ? '#' + c.no + ' ' : '') + (c.name || ('CAR ' + (c.no != null ? c.no : c.id))) : ''; }

      /* frame scaling (design = 1080p) */
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || window.innerHeight || 1080;
        var w = el.clientWidth || window.innerWidth || 1920;
        var s = Math.max(0.55, Math.min(2.2, h / 1080));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* wipes / finish / intro */
      var wipeSeq = 0, wipeQueue = [], wipeBusy = false;
      function nextWipe() {
        if (wipeBusy || !wipeQueue.length) return;
        wipeBusy = true;
        var w = wipeQueue.shift();
        w.seq = ++wipeSeq;
        hud.wipes = [w];
        $timeout(function () {
          hud.wipes = [];
          $timeout(function () { wipeBusy = false; nextWipe(); }, 120);
        }, WIPE_MS);
      }
      function wipe(w) {
        if (wipeQueue.length >= 3) wipeQueue.shift();
        wipeQueue.push(w);
        nextWipe();
      }
      var finishTimer = null;
      function showFinish(data) {
        hud.finish = data;
        $timeout.cancel(finishTimer);
        finishTimer = $timeout(function () { hud.finish = null; }, 20000);
      }
      scope.dismissFinish = function () { $timeout.cancel(finishTimer); hud.finish = null; };
      var introTimer = null;
      function playIntro() {
        hud.intro = {
          kicker: 'RACE CONTROL \u00B7 LIVE',
          title: hud.trackName,
          sub: [hud.series, hud.raceName, isNum(hud.laps) ? hud.laps + ' LAPS' : null, hud.total > 1 ? hud.total + ' CARS' : null]
            .filter(Boolean).join(' \u00B7 '),
          num: pad(String(hud.raceName).replace(/\D+/g, '') || '1', 2)
        };
        $timeout.cancel(introTimer);
        introTimer = $timeout(function () { hud.intro = null; }, 3400);
      }
      scope.replayIntro = function () { playIntro(); };

      /* payload handling */
      var prev = {pos: null, order: null, lap: null, flag: null, flTime: null, finished: false, state: null,
                  finishShown: false, lastPosWipe: 0, hadFeed: false, blueLap: null};

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on shallow copies of the rows, never on the payload itself.
      function normField(list) {
        var arr = Array.isArray(list) ? list : Object.keys(list || {}).map(function (k) { return list[k]; });
        var out = [];
        for (var i = 0; i < arr.length; i++) {
          var c = arr[i];
          if (!c || c.id == null) continue;
          var copy = {};
          for (var k in c) { if (Object.prototype.hasOwnProperty.call(c, k)) copy[k] = c[k]; }
          out.push(copy);
        }
        out.sort(function (a, b) { return (isNum(a.pos) ? a.pos : 1e9) - (isNum(b.pos) ? b.pos : 1e9); });
        return out;
      }

      function detectPosition(field, live) {
        hud.total = hud.sessionCars || hud.total;
        var meIdx = -1;
        field.forEach(function (c, i) { if (c.isMe && meIdx < 0) meIdx = i; });
        hud.me = meIdx >= 0 ? field[meIdx] : null;
        if (!hud.me) { prev.pos = null; prev.order = field.map(function (c) { return c.id; }); return; }
        var pos = meIdx + 1;
        var order = field.map(function (c) { return c.id; });
        if (prev.pos != null && pos !== prev.pos && prev.order) {
          var gain = pos < prev.pos, oldIdx = prev.pos - 1, newIdx = pos - 1;
          var crossed = gain ? prev.order.slice(newIdx, oldIdx) : prev.order.slice(oldIdx + 1, newIdx + 1);
          var other = null;
          field.forEach(function (c) { if (!other && crossed.indexOf(c.id) >= 0) other = c; });
          var now = Date.now();
          if (live && now - prev.lastPosWipe > 2500) {
            prev.lastPosWipe = now;
            wipe({kind: 'pos', oldPos: prev.pos, newPos: pos, gain: gain,
                  verdict: gain ? 'GAINED' : 'LOST',
                  sub: other ? carTag(other).toUpperCase() + (gain ? ' PASSED' : ' PASSED YOU') : ''});
          }
        }
        prev.pos = pos;
        prev.order = order;

        // blue flag: the player is about to be lapped by the leader
        // The leader (P1) never gets a blue flag; it needs a real position > 1.
        var leaderLap = field[0] && isNum(field[0].lap) ? field[0].lap : null;
        var isBlue = (hud.me.blueFlag === true) || (pos > 1 && isNum(hud.me.lap) && hud.me.lap > 1 && leaderLap != null && leaderLap - hud.me.lap >= 1);
        if (live && pos > 1 && isBlue && prev.blueLap !== hud.me.lap) {
          prev.blueLap = hud.me.lap;
          wipe({kind: 'flag', color: 'blue', tag: 'BLUE FLAG', main: 'LET THE LEADER THROUGH', sub: 'LAPPED TRAFFIC \u00B7 HOLD YOUR LINE'});
        }
      }

      function applyFastestLap(data, field, live) {
        var fl = null;
        if (data.fastestLap && isNum(data.fastestLap.time)) {
          var who = null;
          field.forEach(function (c) { if (c.id === data.fastestLap.id) who = c; });
          fl = {id: data.fastestLap.id, time: data.fastestLap.time, who: data.fastestLap.name ? ((data.fastestLap.no != null ? '#' + data.fastestLap.no + ' ' : '') + data.fastestLap.name) : carTag(who),
                lap: data.fastestLap.lap};
        } else {
          var best = null;
          field.forEach(function (c) { if (isNum(c.bestLap) && c.bestLap > 0 && (!best || c.bestLap < best.bestLap)) best = c; });
          if (best) fl = {id: best.id, time: best.bestLap, who: carTag(best), lap: best.bestLapNo};
        }
        if (fl) {
          fl.who = String(fl.who || '').toUpperCase();
          if (prev.flTime != null && fl.time < prev.flTime - 0.0005 && live) {
            wipe({kind: 'fl', time: fmtLap(fl.time), who: fl.who, sub: 'SESSION BEST' + (isNum(fl.lap) ? ' \u00B7 LAP ' + fl.lap : '')});
          }
          prev.flTime = fl.time;
        }
        hud.fl = fl;
      }

      // Explicit null checks: 0 is a valid published time and must not fall through.
      function finishTimeOf(data, s, me) {
        if (s.finishTime != null) return s.finishTime;
        if (data.player && data.player.totalTime != null) return data.player.totalTime;
        if (s.sessionTime != null) return s.sessionTime;
        if (me && me.totalTime != null) return me.totalTime;
        return null;
      }

      function applySession(data, field) {
        var s = data.session || {};
        if (s.track) hud.trackName = String(s.track).toUpperCase();
        if (s.series) hud.series = String(s.series).toUpperCase();
        if (s.name) hud.raceName = String(s.name).toUpperCase();
        hud.sessionCars = isNum(s.cars) ? s.cars : null;
        var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
        var state = s.state || (finished ? 'finished' : (s.green === false ? 'grid' : 'racing'));
        var live = state === 'racing';
        var lap = isNum(s.lap) ? s.lap : null, laps = isNum(s.laps) ? s.laps : null;
        hud.laps = laps; hud.lap = lap;
        hud.live = live;

        // intro: grid -> racing, or first sight of a young race
        if (!prev.hadFeed ? (live && isNum(s.sessionTime) && s.sessionTime < 15) : (prev.state === 'grid' && live)) playIntro(s);

        // final lap wipe
        if (live && laps && lap === laps && prev.lap != null && lap > prev.lap && laps > 1) {
          wipe({kind: 'final', tag: 'LAP ' + laps + ' / ' + laps});
        }
        prev.lap = lap;

        // flags: green only wipes when leaving an existing non-green flag,
        // never on the first payload of a session.
        var flag = (data.flags && data.flags.session) || (finished ? 'cheq' : (live ? 'green' : null));
        if (flag && flag !== prev.flag) {
          var f = data.flags || {};
          if (flag === 'yellow') wipe({kind: 'flag', color: 'yellow', tag: 'YELLOW FLAG', main: f.sector != null ? 'SECTOR ' + f.sector : 'CAUTION', sub: String(f.text || 'INCIDENT ON TRACK').toUpperCase()});
          else if (flag === 'red') wipe({kind: 'flag', color: 'red', tag: 'RED FLAG', main: 'SESSION STOPPED', sub: String(f.text || 'RETURN TO PITS').toUpperCase()});
          else if (flag === 'green' && prev.flag != null && prev.flag !== 'green' && prev.flag !== 'cheq') {
            wipe({kind: 'flag', color: 'green', tag: 'GREEN FLAG', main: 'TRACK CLEAR', sub: 'RACING RESUMES'});
          }
          prev.flag = flag;
        }
        hud.flag = flag || 'green';

        // finish card: once per session, cleared when the session restarts
        if (finished && !prev.finishShown) {
          var me = null;
          for (var fi = 0; fi < field.length; fi++) if (field[fi].isMe) { me = field[fi]; break; }
          if (!me) me = hud.me;
          showFinish({
            pos: me ? (me.index != null ? me.index + 1 : me.pos) : null, total: hud.sessionCars || hud.total || null,
            driver: me ? carTag(me).toUpperCase() : '',
            best: me && isNum(me.bestLap) ? fmtLap(me.bestLap) : (hud.fl ? fmtLap(hud.fl.time) : fmtLap(null)),
            last: me && isNum(me.lastLap) ? fmtLap(me.lastLap) : fmtLap(null),
            totalTime: fmtLap(finishTimeOf(data, s, me)),
            laps: laps != null ? laps : (lap != null ? lap : DASH),
            sub: hud.trackName + ' \u00B7 ' + hud.raceName + ' \u00B7 ' + hud.series
          });
          prev.finishShown = true;
        }
        if (!finished && (prev.finished || state === 'grid' || state === 'racing')) {
          hud.finish = null;
          prev.finishShown = false;
        }
        prev.finished = finished;
        prev.state = state;
        return live;
      }

      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            var field = normField(data.standings);
            field.forEach(function (c) { c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId); });
            field.forEach(function (c, i) { c.index = i; });
            hud.total = field.length;
            var live = applySession(data, field);
            detectPosition(field, live);
            applyFastestLap(data, field, live);
            prev.hadFeed = true;
          } catch (e) {
            // never let a malformed payload kill the overlay
            if (window.console) console.warn('[GT3RaceEvents] payload error', e);
          }
        });
      });

      /* feed watchdog + lifecycle */
      var lastMessage = 0;
      function wake() {
        bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
      }
      wake();
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false;
          prev.hadFeed = false; prev.pos = null; prev.order = null; prev.lap = null; prev.flag = null; prev.state = null;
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
      });
    }
  };
}]);
