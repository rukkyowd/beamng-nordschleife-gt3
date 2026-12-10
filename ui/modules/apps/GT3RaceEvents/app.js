/* global angular, bngApi */
/*
 * GT3 Race Events - split out of GT3 Race Control v3.
 * Full-screen overlay: one-shot wipes (position / fastest lap / final lap / flags),
 * finish card and broadcast intro. Invisible unless an event fires.
 * Data in: guihooks.trigger('GT3RaceState', payload)
 */
/*
 * Single build stamp. The template query and the stylesheet query in app.html
 * carry it too, so an old CEF copy of this app cannot hide behind the same URL.
 */
var GT3_EVENTS_STAMP = '2026-12-05-garage1';

/* ---- track geometry (generated from GT3TrackMap and the surveyed spline) ---- */
var GT3_TRACK = {
  name: 'N\u00dcRBURGRING NORDSCHLEIFE',
  path: "M 75.7 170.3 L 73.5 171.1 L 71.5 170.9 L 69.6 169.3 L 68.1 167.4 L 66.4 166.0 L 65.0 167.9 L 63.8 169.9 L 61.9 171.4 L 59.7 172.4 L 57.4 172.2 L 55.2 171.1 L 53.0 170.1 L 50.7 169.7 L 48.3 169.6 L 46.0 169.9 L 44.4 168.2 L 43.1 166.2 L 41.5 164.5 L 40.0 162.9 L 37.6 162.5 L 35.5 161.6 L 35.0 159.3 L 33.3 157.6 L 31.3 156.2 L 29.4 154.8 L 27.5 153.3 L 25.7 151.8 L 24.2 149.9 L 22.7 148.0 L 21.2 146.1 L 19.8 144.2 L 19.4 141.8 L 19.5 139.5 L 20.6 137.3 L 21.3 135.1 L 21.8 132.7 L 22.1 130.3 L 22.0 127.9 L 21.8 125.5 L 21.5 123.1 L 20.8 120.8 L 19.9 118.6 L 18.9 116.4 L 18.1 114.2 L 17.2 111.9 L 16.4 109.6 L 15.0 107.6 L 13.2 106.1 L 11.1 105.0 L 8.9 103.9 L 8.0 101.9 L 9.7 100.4 L 11.9 99.5 L 14.2 98.7 L 16.4 97.6 L 18.2 96.1 L 20.2 94.8 L 21.9 93.1 L 23.6 91.5 L 25.5 89.9 L 27.3 88.4 L 28.7 86.5 L 29.8 84.3 L 30.7 82.1 L 30.8 79.7 L 31.3 77.4 L 33.2 76.0 L 33.1 73.8 L 33.4 71.8 L 35.3 70.2 L 37.3 68.8 L 39.0 67.2 L 40.6 65.5 L 42.4 63.9 L 44.2 62.2 L 45.7 60.3 L 47.0 58.3 L 46.9 55.9 L 46.4 53.6 L 45.2 51.7 L 42.8 51.5 L 40.7 50.2 L 38.9 48.7 L 39.3 46.7 L 41.5 45.6 L 43.6 44.4 L 45.3 42.7 L 45.8 40.4 L 47.1 38.4 L 48.9 36.8 L 51.2 36.6 L 53.4 37.6 L 55.3 39.0 L 57.3 40.5 L 58.4 42.5 L 60.2 41.3 L 62.5 40.7 L 64.8 40.6 L 67.3 40.5 L 69.6 40.8 L 72.0 41.5 L 73.9 40.5 L 74.8 38.3 L 74.9 35.9 L 76.9 34.7 L 79.2 33.9 L 81.5 33.2 L 83.8 32.7 L 86.2 32.2 L 88.6 31.8 L 90.8 31.1 L 92.8 29.7 L 94.8 28.3 L 97.0 27.6 L 98.3 29.5 L 98.4 31.8 L 98.1 34.2 L 98.1 36.6 L 98.2 39.0 L 98.7 41.4 L 99.7 43.5 L 101.3 45.3 L 103.3 46.8 L 105.4 47.8 L 107.7 48.8 L 109.9 49.6 L 112.3 49.6 L 114.7 49.6 L 117.1 49.9 L 119.5 50.2 L 121.8 50.6 L 124.2 51.1 L 126.4 51.9 L 128.6 52.8 L 130.5 54.3 L 132.4 55.8 L 134.5 56.9 L 136.8 57.7 L 139.1 57.4 L 141.3 56.3 L 143.3 55.1 L 145.3 53.7 L 147.1 52.1 L 149.4 51.3 L 151.7 51.0 L 154.1 50.7 L 156.5 50.2 L 157.7 51.9 L 156.3 53.7 L 154.4 55.1 L 152.5 56.6 L 150.5 58.0 L 149.8 59.8 L 151.6 59.0 L 153.1 57.3 L 155.3 56.2 L 157.6 55.5 L 159.9 54.9 L 162.3 54.6 L 164.3 53.4 L 166.2 51.9 L 167.5 49.9 L 167.5 47.6 L 168.3 45.4 L 169.7 43.5 L 171.9 43.2 L 174.1 44.3 L 176.4 44.9 L 178.7 45.7 L 180.3 47.4 L 182.0 49.1 L 184.3 49.6 L 186.1 51.0 L 187.7 53.0 L 188.4 55.1 L 187.5 57.3 L 186.6 59.6 L 186.9 61.8 L 188.8 63.2 L 191.1 63.8 L 191.8 66.0 L 192.0 68.4 L 191.4 70.6 L 189.1 71.0 L 186.7 70.8 L 184.3 70.5 L 182.8 72.1 L 181.6 74.1 L 180.1 76.0 L 179.1 78.2 L 178.9 80.5 L 179.0 82.9 L 178.9 85.3 L 178.6 87.6 L 176.8 89.3 L 174.4 89.9 L 172.4 91.0 L 170.7 92.7 L 169.1 94.5 L 168.1 96.7 L 166.8 98.7 L 165.0 100.3 L 162.9 101.4 L 160.9 102.7 L 158.5 103.2 L 156.2 103.8 L 153.9 104.6 L 151.6 105.3 L 149.2 105.3 L 147.2 104.1 L 145.3 102.6 L 143.1 103.0 L 141.0 104.3 L 139.1 105.7 L 139.6 107.8 L 141.4 109.4 L 143.5 110.4 L 145.9 111.3 L 147.9 112.3 L 149.1 114.4 L 149.6 116.8 L 149.2 119.1 L 147.6 120.8 L 145.4 122.0 L 143.3 123.1 L 141.2 124.2 L 139.1 125.4 L 137.0 126.6 L 134.9 127.8 L 132.9 128.9 L 130.8 130.1 L 128.7 131.3 L 126.4 132.6 L 124.2 133.8 L 122.3 134.9 L 120.2 136.1 L 118.2 137.3 L 116.1 138.5 L 114.0 139.7 L 111.9 141.0 L 109.9 142.2 L 107.8 143.4 L 105.7 144.6 L 103.6 145.9 L 101.6 147.1 L 99.5 148.3 L 97.4 149.5 L 95.3 150.8 L 93.3 152.0 L 91.3 153.3 L 89.5 154.9 L 87.9 156.7 L 86.4 158.6 L 84.8 160.4 L 83.3 162.2 L 82.1 164.3 L 80.6 166.2 L 78.8 167.8 L 77.6 169.8 Z",
  lengthM: 20760,
  widthM: '7.0\u201311.1',
  climbM: 293,
  sections: 48,
  elevation: [388.5,399.8,389.1,364,354.6,351.9,352.6,340.7,333.6,346.7,355.2,357.2,347,332.3,326.8,313.1,293.6,270.5,240.5,225.7,242.6,251.4,243.3,239,231.9,229.5,203.2,181.3,165,148.4,131,112.9,126.9,131.3,134.8,136,151.7,164.6,176.3,187.1,209.6,233.9,256.9,279.6,295.2,311.2,325.4,329.9,332.7,356.6,388.4,384.4,371.1,353.5,341.7,315.1,322.4,333.3,317.8,311.5,319.4,306.5,308.1,306.7,314.4,322.4,322.8,336.7,327.6,327.6,323,324.1,325.4,331.5,345,355.3,360.6,354.5,371.1,386.2]
};
/* ---- end track geometry ---- */

angular.module('beamng.apps').directive('gt3RaceEvents', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3RaceEvents/app.html?v=' + GT3_EVENTS_STAMP,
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

      /* -------- build stamp, Lua-link state and diagnostics --------
         The garage footer shows which build is running and whether engine
         payloads are still arriving. Clicking it opens a drawer with the last
         payload and the last engine call, so a stale UI or a silent bridge is
         visible in game instead of only in a log. */
      scope.build = {stamp: GT3_EVENTS_STAMP, label: 'GT3 HUD v4 \u00B7 ' + GT3_EVENTS_STAMP};
      var diag = scope.diag = {calls: 0, lastCall: '', lastError: '', frame: '', elementId: '',
                               payloadSource: 'none', payloadText: '', copied: false,
                               lastSession: null, lastRace: null};
      scope.diagOpen = false;
      var lastLinkAt = 0;
      var link = scope.link = {state: 'waiting', ageMs: null, title: 'Lua link: waiting for a payload'};

      function errorText(e) {
        if (e == null) return '';
        if (typeof e === 'string') return e;
        return String(e.message || e);
      }
      function recordError(text) {
        diag.lastError = String(text || '').slice(0, 400);
      }
      /* Every engine call from this app goes through emit: it records the call
         and turns a bridge failure into one diagnosable engine log line instead
         of an uncaught CEF exception. It must never throw. */
      function emit(code) {
        var text = String(code);
        diag.calls++;
        diag.lastCall = text.length > 600 ? text.slice(0, 600) + '\u2026' : text;
        try {
          bngApi.engineLua(text);
          return true;
        } catch (e) {
          recordError(errorText(e));
          try {
            bngApi.engineLua("log('E','GT3-Garage','ui call failed: " +
              String(errorText(e)).replace(/[\\'\r\n\t]/g, ' ').slice(0, 200) + "')");
          } catch (ignored) { /* engine bridge unavailable */ }
          return false;
        }
      }
      function refreshLink() {
        var age = lastLinkAt ? Date.now() - lastLinkAt : null;
        var state = age == null ? 'waiting' : age <= STALE_MS ? 'live' : age <= 3000 ? 'waiting' : 'silent';
        link.state = state;
        link.ageMs = age;
        link.title = 'Lua link: ' + (state === 'live' ? 'payloads arriving'
          : state === 'waiting' ? (age == null ? 'waiting for the first payload' : 'waiting for the next payload')
          : 'no payload for ' + Math.round(age / 1000) + ' s');
      }
      function payloadSummary(ref, limit) {
        if (!ref) return 'no payload received yet';
        var text;
        try { text = JSON.stringify(ref); } catch (e) { return 'payload not serializable: ' + errorText(e); }
        if (text == null) text = String(text);
        if (text.length > limit) text = text.slice(0, limit) + '\u2026 (' + text.length + ' chars)';
        return text;
      }
      scope.toggleDiag = function () {
        scope.diagOpen = !scope.diagOpen;
        if (!scope.diagOpen) return;
        var el = element[0] || {};
        diag.frame = (frameSize.w || 0) + ' x ' + (frameSize.h || 0) + ' @ ' + ((hud.frame && hud.frame.transform) || 'n/a');
        diag.elementId = el.id || ('(no id)' + (el.className ? ' .' + el.className : ''));
        diag.payloadSource = diag.lastSession ? 'GT3SessionFlow' : diag.lastRace ? 'GT3RaceState' : 'none';
        diag.payloadText = payloadSummary(diag.lastSession || diag.lastRace, 4000);
        diag.copied = false;
        refreshLink();
      };
      scope.copyDiag = function () {
        var text = 'build ' + GT3_EVENTS_STAMP + '\n' +
          'lua link ' + link.state + (link.ageMs == null ? ' (no payload)' : ' (' + link.ageMs + ' ms ago)') + '\n' +
          'frame ' + diag.frame + '\nelement ' + diag.elementId + '\n' +
          'engine calls ' + diag.calls + '\nlast call ' + (diag.lastCall || '-') + '\n' +
          'last error ' + (diag.lastError || 'none') + '\npayload ' + diag.payloadSource + '\n' + diag.payloadText;
        var copied = false;
        try {
          var nav = window.navigator;
          if (nav && nav.clipboard && nav.clipboard.writeText) {
            nav.clipboard.writeText(text);
            copied = true;
          }
        } catch (e) { copied = false; }
        if (!copied) {
          try {
            var doc = window.document;
            var area = doc.createElement('textarea');
            area.value = text;
            area.setAttribute('readonly', 'readonly');
            area.style.position = 'fixed';
            area.style.top = '-1000px';
            area.style.opacity = '0';
            doc.body.appendChild(area);
            area.select();
            copied = !!(doc.execCommand && doc.execCommand('copy'));
            doc.body.removeChild(area);
          } catch (e2) { copied = false; }
        }
        diag.copied = copied ? true : 'copy failed';
        if (!copied && window.console) console.warn('[GT3RaceEvents] clipboard unavailable');
      };
      function onWindowError(event) {
        var text = (event && (event.message || (event.error && event.error.message))) || 'unknown script error';
        recordError(text);
        if (scope.$evalAsync) scope.$evalAsync(function () { /* digest the drawer */ });
      }
      function onKey(event) {
        var key = event && (event.key || event.keyCode);
        if (!scope.diagOpen || (key !== 'Escape' && key !== 'Esc' && key !== 27)) return;
        scope.diagOpen = false;
        if (scope.$applyAsync) scope.$applyAsync();
        else if (scope.$evalAsync) scope.$evalAsync();
      }
      if (window.addEventListener) {
        window.addEventListener('error', onWindowError);
        window.addEventListener('keydown', onKey);
      }
      refreshLink();

      /* formatting */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return '--:--.---';
        var m = Math.floor(sec / 60), s = sec - m * 60;
        return m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
      }
      function carTag(c) { return c ? (c.no != null ? '#' + c.no + ' ' : '') + (c.name || ('CAR ' + (c.no != null ? c.no : c.id))) : ''; }

      /* -------- track briefing and sector-map geometry --------
         The outline is the same 200x200 path the track-map app draws; the
         elevation strip is the surveyed spline's z at 80 stations. Facts are
         measured (length, width, climb) except the surface label, which is
         authored because the surface model carries width, not composition. */
      var TRACK = GT3_TRACK;
      scope.track = TRACK;
      scope.trackFacts = {
        length: (TRACK.lengthM / 1000).toFixed(2) + ' km',
        width: TRACK.widthM + ' m',
        climb: TRACK.climbM + ' m',
        range: Math.round(Math.min.apply(null, TRACK.elevation)) + '\u2013' +
          Math.round(Math.max.apply(null, TRACK.elevation)) + ' m',
        sections: TRACK.sections
      };
      function elevationProfile(values) {
        var min = Math.min.apply(null, values), max = Math.max.apply(null, values);
        var span = max - min || 1, points = [];
        for (var i = 0; i < values.length; i++) {
          var x = i * 100 / (values.length - 1);
          var y = 36 - (values[i] - min) / span * 32;
          points.push((Math.round(x * 10) / 10) + ' ' + (Math.round(y * 10) / 10));
        }
        return 'M0 40 L' + points.join(' L') + ' L100 40 Z';
      }
      scope.trackProfile = elevationProfile(TRACK.elevation);

      /* frame scaling (design = 1080p) */
      var lastCompact = null;
      function reportViewport(h) {
        var compact = h < 1000;
        if (compact === lastCompact) return;
        lastCompact = compact;
        emit("if extensions.gt3RaceControl and extensions.gt3RaceControl.setCompactLayout then extensions.gt3RaceControl.setCompactLayout(" +
          (compact ? 'true' : 'false') + ") end");
      }
      var frameSize = {w: 0, h: 0};
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || window.innerHeight || 1080;
        var w = el.clientWidth || window.innerWidth || 1920;
        // Measuring forces layout: skip the reflow unless the frame changed.
        if (w === frameSize.w && h === frameSize.h && hud.frame.width) return;
        frameSize.w = w;
        frameSize.h = h;
        var s = Math.max(0.55, Math.min(2.2, h / 1080));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
        reportViewport(h);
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
        finishTimer = $timeout(function () { scope.dismissFinish(); }, 12000);
      }
      scope.dismissFinish = function () {
        $timeout.cancel(finishTimer); hud.finish = null;
        if (scope.session && scope.session.phase === 'FINISHED') sendSession('returnToGarage', []);
      };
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
      // The overlay only reads position, identity, lap state and flags, so copy
      // just those fields. A generic clone of every row costs milliseconds per
      // broadcast on a slow machine.
      function copyRow(c) {
        return {
          id: c.id, pos: c.pos, no: c.no, name: c.name, isPlayer: c.isPlayer,
          lap: c.lap, gap: c.gap, interval: c.interval,
          lastLap: c.lastLap, bestLap: c.bestLap, bestLapNo: c.bestLapNo,
          totalTime: c.totalTime, finished: c.finished, dq: c.dq, dnf: c.dnf,
          inPit: c.inPit, blueFlag: c.blueFlag
        };
      }
      function normField(list) {
        var arr = Array.isArray(list) ? list : Object.keys(list || {}).map(function (k) { return list[k]; });
        var out = [];
        for (var i = 0; i < arr.length; i++) {
          var c = arr[i];
          if (!c || c.id == null) continue;
          out.push(copyRow(c));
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
        if (!s.rollingStart && (!prev.hadFeed ? (live && isNum(s.sessionTime) && s.sessionTime < 15) : (prev.state === 'grid' && live))) playIntro(s);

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
            title: me && me.dq ? "DISQUALIFIED" : (me && me.dnf ? "DID NOT FINISH" : "FINISH"),
            pos: me && !me.dnf ? (me.index != null ? me.index + 1 : me.pos) : null,
            total: hud.sessionCars || hud.total || null,
            driver: me ? carTag(me).toUpperCase() : '',
            best: me && isNum(me.bestLap) ? fmtLap(me.bestLap) : (hud.fl ? fmtLap(hud.fl.time) : fmtLap(null)),
            last: me && isNum(me.lastLap) ? fmtLap(me.lastLap) : fmtLap(null),
            totalTime: fmtLap(me && me.dnf ? null : finishTimeOf(data, s, me)),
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

      scope.setupGroups = [
        {name: 'Fuel & brakes', fields: [
          {key: 'fuel', label: 'Fuel', unit: ' L', min: 1, max: 120, def: 40, kind: 'volume'},
          {key: 'bias', label: 'Front brake bias', unit: '%', min: 50, max: 68, def: 60}
        ]},
        {name: 'Driver aids', fields: [
          {key: 'tc', label: 'Traction control', min: 0, max: 10, def: 7},
          {key: 'abs', label: 'ABS', min: 0, max: 12, def: 3}
        ]},
        {name: 'Cold tire pressures', fields: [
          {key: 'frontPressure', label: 'Front', unit: ' psi', min: 18, max: 36, def: 29, kind: 'pressure'},
          {key: 'rearPressure', label: 'Rear', unit: ' psi', min: 18, max: 36, def: 29, kind: 'pressure'}
        ]},
        {name: 'Aero', fields: [
          {key: 'wing', label: 'Rear wing', unit: '\u00B0', min: 2, max: 12, def: 8}
        ]}
      ];
      scope.setupFields = [];
      scope.setupGroups.forEach(function (group) {
        group.fields.forEach(function (field) { scope.setupFields.push(field); });
      });
      /* Tyres belong to Kagoni's Tyre Simulation. The garage names the compound
         and the launch preheat and the engine writes them through KTS's own
         setters; this state mirrors the payload so the card and the tyre menu
         agree. `preheatTemp === null` means the per-wheel default target. */
      scope.tyres = {
        available: false,
        compound: 'medium',
        preheatMode: 'soaked',
        preheatTemp: null,
        compounds: [
          {id: 'supersoft', short: 'SS', label: 'Super soft'},
          {id: 'soft', short: 'S', label: 'Soft'},
          {id: 'medium', short: 'M', label: 'Medium'},
          {id: 'hard', short: 'H', label: 'Hard'}
        ],
        preheats: [
          {id: 'quick', short: 'Quick', label: 'Quick preheat, surface only'},
          {id: 'soaked', short: 'Soaked', label: 'Soaked, tyre warmers'},
          {id: 'cold', short: 'Cold', label: 'Cold tyres, no preheat'}
        ]
      };
      scope.compoundLabel = function (id) {
        var list = scope.tyres.compounds;
        for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i].label;
        return id ? String(id) : '';
      };
      /* Compound colours follow the slick ladder the tyre menu uses, so the dot
         on a button and the tyre on the schematic read the same at a glance. */
      scope.compoundTone = function (id) { return 'ty-' + (id || 'none'); };
      scope.preheatLabel = function () {
        var mode = scope.tyres.preheatMode, list = scope.tyres.preheats;
        for (var i = 0; i < list.length; i++) if (list[i].id === mode) mode = list[i].short;
        var temp = scope.tyres.preheatTemp;
        return temp == null ? mode + ' \u00B7 auto' : mode + ' \u00B7 ' + temp + ' \u00B0C';
      };
      function applyTyres(tyres) {
        if (!tyres || typeof tyres !== 'object') return;
        scope.tyres.available = tyres.available === true;
        if (tyres.compound) scope.tyres.compound = String(tyres.compound);
        if (tyres.preheatMode) scope.tyres.preheatMode = String(tyres.preheatMode);
        scope.tyres.preheatTemp = tyres.preheatTemp == null ? null : Number(tyres.preheatTemp);
      }
      // One field per click. Re-sending the untouched fields would let a
      // preheat click write the compound the card has not read back yet.
      function sendPreheatTemp(value) {
        sendSession('setPreheatTemp', [value == null ? 'auto' : Math.round(Number(value))]);
      }
      scope.setTyreCompound = function (id) {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        for (var i = 0; i < scope.tyres.compounds.length; i++) {
          if (scope.tyres.compounds[i].id !== id) continue;
          scope.tyres.compound = id;
          sendSession('setCompound', [String(id)]);
          return;
        }
      };
      scope.setTyrePreheat = function (mode) {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        for (var i = 0; i < scope.tyres.preheats.length; i++) {
          if (scope.tyres.preheats[i].id !== mode) continue;
          scope.tyres.preheatMode = mode;
          sendSession('setPreheatMode', [String(mode)]);
          return;
        }
      };
      scope.clearPreheatTemp = function () {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        scope.tyres.preheatTemp = null;
        sendPreheatTemp(null);
      };
      scope.stepPreheatTemp = function (delta) {
        if (!scope.tyres.available || (scope.session && scope.session.waiting)) return;
        var base = scope.tyres.preheatTemp == null ? 105 : Number(scope.tyres.preheatTemp);
        if (!isFinite(base)) base = 105;
        scope.tyres.preheatTemp = Math.max(60, Math.min(200, Math.round(base) + delta));
        sendPreheatTemp(scope.tyres.preheatTemp);
      };
      scope.gantryLamps = [1, 2, 3, 4, 5];
      scope.garage = {setup: null, slot: null, slots: [], gridSize: 0};
      var body = element[0].ownerDocument && element[0].ownerDocument.body;
      function setHudStage(garage, formation) {
        if (!body) return;
        body.classList.toggle('gt3-garage-preview', garage);
        body.classList.toggle('gt3-formation-preview', formation);
      }
      function sendSession(method, args) {
        var token = scope.session && scope.session.token;
        if (!Number.isInteger(token)) return;
        var list = [token];
        for (var i = 0; i < args.length; i++) {
          var value = args[i];
          // Strings must arrive as Lua strings (JSON quoting), numbers and
          // booleans as literals.
          list.push(typeof value === 'string' ? JSON.stringify(value) : value);
        }
        emit('extensions.gt3SessionFlow.' + method + '(' + list.join(',') + ')');
      }
      /* Setup changes are coalesced: dragging a slider must not fire dozens of
         engine calls per second, and the 4 Hz garage payload must not steal the
         value from under the driver's finger. */
      var pendingSetup = {}, touchedAt = {}, heldKey = null, flushTimer = null;
      function flushSetup() {
        flushTimer = null;
        for (var key in pendingSetup) {
          if (!Object.prototype.hasOwnProperty.call(pendingSetup, key)) continue;
          sendSession('changeSetup', [key, pendingSetup[key]]);
        }
        pendingSetup = {};
      }
      scope.beginGarageEdit = function (key) { heldKey = key; };
      scope.endGarageEdit = function (key) {
        if (heldKey === key) heldKey = null;
        touchedAt[key] = Date.now() + 1000;
      };
      scope.updateGarageSetup = function (key) {
        var setup = scope.garage.setup || {};
        var value = Math.round(Number(setup[key]));
        if (!Number.isFinite(value)) return;
        var previous = committed[key];
        if (previous != null && previous !== value) noteEdit(key, previous);
        committed[key] = value;
        touchedAt[key] = Date.now() + 1000;
        pendingSetup[key] = value;
        if (!flushTimer) flushTimer = $timeout(flushSetup, 90);
      };

      /* Steppers, not sliders: one step per press, and a hold repeats after
         250 ms then every 90 ms. Every step goes through updateGarageSetup, so
         the coalescing, the undo stack and the payload guard above still own
         the value. */
      var stepTimer = null, stepDelay = null, stepField = null, pointerStepped = false;
      function stepOnce(field, direction) {
        var setup = scope.garage.setup;
        if (!field || !setup || (scope.session && scope.session.waiting)) return;
        var current = Number(setup[field.key]);
        if (!isFinite(current)) current = Number(fieldDefault(field));
        if (!isFinite(current)) return;
        var next = Math.max(field.min, Math.min(field.max, Math.round(current) + direction));
        if (next === current) return;
        setup[field.key] = next;
        scope.updateGarageSetup(field.key);
      }
      scope.stepClick = function (field, direction) {
        // A mouse press already stepped on mousedown; the click that follows is
        // that same press, not a second one.
        if (pointerStepped) { pointerStepped = false; return; }
        stepOnce(field, direction);
      };
      scope.stepHold = function (field, direction) {
        if (scope.session && scope.session.waiting) return;
        scope.stepRelease();
        pointerStepped = true;
        stepField = field.key;
        scope.beginGarageEdit(field.key);
        stepOnce(field, direction);
        stepDelay = $timeout(function () {
          stepTimer = $interval(function () { stepOnce(field, direction); }, 90);
        }, 250);
      };
      scope.stepRelease = function () {
        if (stepDelay) { $timeout.cancel(stepDelay); stepDelay = null; }
        if (stepTimer) { $interval.cancel(stepTimer); stepTimer = null; }
        if (stepField) { scope.endGarageEdit(stepField); stepField = null; }
      };
      scope.stepKeydown = function (event, field) {
        if (!event) return;
        if (event.key === 'ArrowRight' || event.key === 'ArrowUp') {
          event.preventDefault(); stepOnce(field, 1);
        } else if (event.key === 'ArrowLeft' || event.key === 'ArrowDown') {
          event.preventDefault(); stepOnce(field, -1);
        } else if (event.key === 'Enter') {
          event.preventDefault(); scope.resetGarageField(field);
        }
      };
      // The first payload of a session is the car's own baseline setup: it is
      // what per-field reset and the Default preset restore.
      var baseline = null, committed = {};
      function applyGarageSetup(setup) {
        if (!setup) return;
        if (!baseline) baseline = angular.copy(setup);
        if (!scope.garage.setup) {
          scope.garage.setup = angular.copy(setup);
          for (var init in setup) if (Object.prototype.hasOwnProperty.call(setup, init)) committed[init] = setup[init];
          return;
        }
        var now = Date.now();
        for (var key in setup) {
          if (!Object.prototype.hasOwnProperty.call(setup, key)) continue;
          if (setup[key] == null) continue;
          if (key === heldKey || (touchedAt[key] || 0) > now) continue;
          if (scope.garage.setup[key] !== setup[key]) {
            scope.garage.setup[key] = setup[key];
            committed[key] = setup[key];
          }
        }
      }
      /* -------- garage: units, presets, per-field reset, readiness --------
         Units are display-only: the payload and every engine call stay in the
         canonical psi / litres. */
      var UNITS_KEY = 'gt3.garage.units', PRESET_KEY = 'gt3.garage.presets';
      var PSI_TO_BAR = 0.0689476, L_TO_GAL = 0.264172;
      var memoryPresets = null;
      var lastEdit = null;

      function readStore(key, fallback) {
        try {
          var raw = window.localStorage.getItem(key);
          if (raw) return JSON.parse(raw);
        } catch (e) { /* CEF origin can block storage; presets stay in memory */ }
        return fallback;
      }
      function writeStore(key, value) {
        try {
          window.localStorage.setItem(key, JSON.stringify(value));
          return true;
        } catch (e) { return false; }
      }
      scope.units = readStore(UNITS_KEY, null) || {pressure: 'psi', volume: 'L'};
      if (scope.units.pressure !== 'bar') scope.units.pressure = 'psi';
      if (scope.units.volume !== 'gal') scope.units.volume = 'L';

      function fieldDefault(field) {
        if (baseline && baseline[field.key] != null) return baseline[field.key];
        return field.def;
      }
      function unitText(field) {
        if (field.kind === 'pressure') return scope.units.pressure === 'bar' ? ' bar' : ' psi';
        if (field.kind === 'volume') return scope.units.volume === 'gal' ? ' gal' : ' L';
        return field.unit || '';
      }
      function displayValue(field, value) {
        var number = Number(value);
        if (!isFinite(number)) return value;
        if (field.kind === 'pressure' && scope.units.pressure === 'bar') return (number * PSI_TO_BAR).toFixed(1);
        if (field.kind === 'volume' && scope.units.volume === 'gal') return (number * L_TO_GAL).toFixed(1);
        return Math.round(number * 10) / 10;
      }
      scope.fieldUnit = unitText;
      scope.fieldValue = function (field) {
        return displayValue(field, scope.garage.setup && scope.garage.setup[field.key]);
      };
      scope.fieldRange = function (field) {
        var def = fieldDefault(field);
        return field.label + ' ' + displayValue(field, field.min) + '\u2013' + displayValue(field, field.max) +
          unitText(field) + (def != null ? ' \u00B7 default ' + displayValue(field, def) + unitText(field) : '');
      };
      scope.togglePressureUnits = function () {
        scope.units.pressure = scope.units.pressure === 'bar' ? 'psi' : 'bar';
        writeStore(UNITS_KEY, scope.units);
      };
      scope.toggleVolumeUnits = function () {
        scope.units.volume = scope.units.volume === 'gal' ? 'L' : 'gal';
        writeStore(UNITS_KEY, scope.units);
      };

      function noteEdit(key, previous) {
        if (previous == null) return;
        lastEdit = {key: key, value: previous};
        scope.lastEdit = lastEdit;
      }
      function setGarageValue(key, value, keepUndo) {
        var setup = scope.garage.setup;
        if (!setup || value == null) return false;
        if (!keepUndo) noteEdit(key, setup[key]);
        setup[key] = value;
        committed[key] = value;
        touchedAt[key] = Date.now() + 1000;
        delete pendingSetup[key];
        sendSession('changeSetup', [key, value]);
        return true;
      }
      scope.undoGarageChange = function () {
        if (!lastEdit) return;
        var key = lastEdit.key, value = lastEdit.value;
        lastEdit = null;
        scope.lastEdit = null;
        setGarageValue(key, value, true);
      };
      scope.resetGarageField = function (field) {
        if (!field || !scope.garage.setup || (scope.session && scope.session.waiting)) return;
        var value = fieldDefault(field);
        if (value == null) return;
        setGarageValue(field.key, value, false);
      };
      scope.fieldKeydown = function (event, field) {
        if (event && (event.key === 'Enter')) {
          event.preventDefault();
          scope.resetGarageField(field);
        }
      };

      function defaultPresetValues() {
        var values = {};
        scope.setupFields.forEach(function (field) {
          var value = fieldDefault(field);
          if (value != null) values[field.key] = value;
        });
        return values;
      }
      function loadCustomPresets() {
        if (memoryPresets) return memoryPresets;
        var stored = readStore(PRESET_KEY, null);
        memoryPresets = Array.isArray(stored) ? stored.filter(function (p) {
          return p && typeof p.name === 'string' && p.values && typeof p.values === 'object';
        }) : [];
        return memoryPresets;
      }
      scope.presets = [];
      scope.presetSelected = 'Default';
      scope.presetSaving = false;
      scope.presetName = '';
      scope.presetCustom = false;
      scope.presetNote = '';
      function refreshPresetList(keep) {
        var list = [{name: 'Default', values: defaultPresetValues(), builtin: true}];
        loadCustomPresets().forEach(function (p) { list.push({name: p.name, values: p.values, builtin: false}); });
        scope.presets = list;
        var wanted = keep || scope.presetSelected, chosen = null;
        for (var i = 0; i < list.length; i++) if (list[i].name === wanted) chosen = list[i];
        scope.presetSelected = chosen ? wanted : 'Default';
        scope.presetCustom = !!(chosen && !chosen.builtin);
      }
      function currentPreset() {
        var list = scope.presets || [];
        for (var i = 0; i < list.length; i++) if (list[i].name === scope.presetSelected) return list[i];
        return list[0];
      }
      function presetNote(text) {
        scope.presetNote = text;
        $timeout(function () { scope.presetNote = ''; }, 2500);
      }
      scope.applyPreset = function () {
        var preset = currentPreset();
        scope.presetCustom = !!preset && preset.builtin !== true;
        if (!preset || !scope.garage.setup || (scope.session && scope.session.waiting)) return;
        loadedPreset = angular.copy(preset.values);
        var changed = 0;
        scope.setupFields.forEach(function (field) {
          var value = preset.values[field.key];
          if (value == null || scope.garage.setup[field.key] === value) return;
          if (setGarageValue(field.key, value, false)) changed++;
        });
        presetNote(changed ? changed + ' value' + (changed === 1 ? '' : 's') + ' applied' : 'Already matches ' + preset.name);
      };
      scope.beginPresetSave = function () {
        scope.presetSaving = true;
        scope.presetName = '';
      };
      scope.cancelPresetSave = function () {
        scope.presetSaving = false;
        scope.presetName = '';
      };
      scope.savePreset = function () {
        var name = String(scope.presetName || '').trim().slice(0, 24);
        if (!name || !scope.garage.setup) return;
        if (name.toLowerCase() === 'default') { presetNote('That name is reserved'); return; }
        var custom = loadCustomPresets().slice(), values = {}, existing = null;
        scope.setupFields.forEach(function (field) { values[field.key] = scope.garage.setup[field.key]; });
        for (var i = 0; i < custom.length; i++) if (custom[i].name === name) existing = custom[i];
        if (existing) existing.values = values;
        else custom.push({name: name, values: values});
        if (custom.length > 12) custom.shift();
        memoryPresets = custom;
        writeStore(PRESET_KEY, custom);
        scope.presetSaving = false;
        scope.presetName = '';
        refreshPresetList(name);
        presetNote('Saved ' + name);
      };
      scope.deletePreset = function () {
        var name = scope.presetSelected;
        if (!name || name === 'Default') return;
        var custom = loadCustomPresets().filter(function (p) { return p.name !== name; });
        memoryPresets = custom;
        writeStore(PRESET_KEY, custom);
        refreshPresetList('Default');
        presetNote('Deleted ' + name);
      };
      scope.presetKeydown = function (event) {
        if (!event) return;
        if (event.key === 'Enter') { event.preventDefault(); scope.savePreset(); }
        else if (event.key === 'Escape') { event.preventDefault(); scope.cancelPresetSave(); }
      };

      function updateReadyChecks() {
        var s = scope.session || {};
        var checks = [
          {label: 'Garage ready', state: s.ready ? 'ok' : (s.error ? 'bad' : 'wait')},
          {label: 'Setup applied', state: s.error ? 'bad' : (s.waiting ? 'wait' : (s.ready ? 'ok' : 'wait'))},
          {label: 'Route loaded', state: s.error ? 'bad' : (s.ready ? 'ok' : 'wait')}
        ];
        scope.readyChecks = checks;
        scope.readyAll = checks.every(function (c) { return c.state === 'ok'; });
      }
      refreshPresetList();
      updateReadyChecks();

      var warmupSig = '';
      var localSlot = null, localSlotAt = 0;
      scope.selectGarageSlot = function (slot) {
        scope.garage.slot = slot;
        localSlot = slot;
        localSlotAt = Date.now();
        sendSession('selectGrid', [slot]);
      };
      /* Who drives is a session choice, not a build constant: the machine this
         runs on cannot always hold a frame with a human at the wheel. */
      scope.garageDriver = 'human';
      scope.setGarageDriver = function (mode) {
        if (mode !== 'ai' && mode !== 'human') return;
        scope.garageDriver = mode;
        sendSession('setDriverMode', [String(mode)]);
      };
      // The roller door lifts in the same tick as the start request, so the
      // sound must start on the click: a later payload would lose the browser
      // gesture and CEF could refuse to play it.
      var bayDoorAudio = null;
      function playBayDoorSound() {
        if (typeof Audio === 'undefined') return;
        try {
          bayDoorAudio = bayDoorAudio || new Audio('/ui/modules/apps/GT3RaceEvents/audio/bay_door.wav');
          bayDoorAudio.volume = 0.55;
          bayDoorAudio.currentTime = 0;
          var played = bayDoorAudio.play();
          if (played && played.catch) played.catch(function () {});
        } catch (e) {}
      }
      scope.startRollingRace = function () {
        if (!scope.session || !scope.session.ready || scope.session.waiting) return;
        if (flushTimer) $timeout.cancel(flushTimer);
        flushSetup();
        playBayDoorSound();
        sendSession('startRace', [Number(scope.garage.slot)]);
      };

      function dialogOpen() {
        var dialog = resultsDialog();
        return !!(dialog && dialog.open);
      }
      scope.raceAgain = function () {
        if (dialogOpen()) scope.closeResults();
        scope.startRollingRace();
      };
      var loadedPreset = null;
      scope.previewOnly = false;
      /* The cockpit is the garage's front door: the card starts closed, and
         the two screens open it as a right-hand drawer. `garageCardFocus`
         names the pane the screen that opened it belongs to. */
      scope.garageCardOpen = false;
      scope.garageCardFocus = 'setup';
      function focusGaragePane() {
        var card = element[0] && element[0].querySelector ? element[0].querySelector('.garage-card') : null;
        if (!card) return;
        var pane = card.querySelector(scope.garageCardFocus === 'session' ? '.gc-brief' : '.gc-sheet');
        if (pane) pane.scrollTop = 0;
      }
      scope.openGarageCard = function (side) {
        if (!scope.session || scope.session.phase !== 'GARAGE_WARMUP' || scope.previewOnly) return;
        scope.garageCardFocus = side === 'session' ? 'session' : 'setup';
        scope.garageCardOpen = true;
        $timeout(focusGaragePane, 0);
        // The card is built for the wide Pit box: ease back from the cockpit
        // and keep the car clear of the drawer.
        sendSession('setCamera', ['pit']);
      };
      scope.closeGarageCard = function () { scope.garageCardOpen = false; };
      scope.togglePreview = function () {
        scope.garageCardOpen = false;
        scope.previewOnly = !scope.previewOnly;
      };
      scope.followWarmupCar = function (car) { sendSession('followCar', [car.id]); };
      function referenceFor(field) {
        return loadedPreset && loadedPreset[field.key] != null ? loadedPreset[field.key] : fieldDefault(field);
      }
      scope.fieldChanged = function (field) {
        if (!scope.garage.setup) return false;
        var current = Number(scope.garage.setup[field.key]);
        var reference = Number(referenceFor(field));
        // Fuel arrives as a float sum of two tanks; compare what the row shows.
        if (!isFinite(current) || !isFinite(reference)) return false;
        return Math.round(current) !== Math.round(reference);
      };
      scope.fieldComparison = function (field) {
        var line = 'Loaded: ' + displayValue(field, referenceFor(field)) + unitText(field);
        var run = scope.session && scope.session.lastRun;
        if (run && run.setup && run.setup[field.key] != null && run.setup[field.key] !== referenceFor(field)) {
          line += ' / Last run: ' + displayValue(field, run.setup[field.key]) + unitText(field);
        }
        return line;
      };
      scope.undoField = function (field) { setGarageValue(field.key, referenceFor(field), false); };
      scope.fieldRangeShort = function (field) {
        return displayValue(field, field.min) + '\u2013' + displayValue(field, field.max);
      };
      /* A zero sector gap is not a gap: it used to print "+0.000". */
      scope.sectorDelta = function (value) {
        var number = Number(value);
        if (!isFinite(number)) return '';
        return (number < 0 ? '\u2212' : '+') + Math.abs(number).toFixed(3);
      };
      scope.fieldDelta = function (field) {
        var setup = scope.garage.setup;
        if (!setup) return '';
        var current = Number(setup[field.key]), reference = Number(referenceFor(field));
        if (!isFinite(current) || !isFinite(reference)) return '';
        var delta = current - reference;
        if (!delta) return '';
        return (delta > 0 ? '+' : '\u2212') + displayValue(field, Math.abs(delta));
      };
      scope.fuelLaps = function () {
        var rate = scope.session && scope.session.fuelRate;
        var quantity = scope.garage.setup && scope.garage.setup.fuel;
        if (!(rate > 0) || !(quantity > 0)) return null;
        return Math.floor(quantity / rate * 10) / 10;
      };
      scope.diffSummary = function () {
        var parts = [];
        scope.setupFields.forEach(function (field) {
          if (!scope.fieldChanged(field)) return;
          parts.push(field.label + ' ' + displayValue(field, referenceFor(field)) + '\u2192' +
            scope.fieldValue(field) + unitText(field));
        });
        return parts.join(' \u00b7 ');
      };
      scope.fuelRange = function () {
        var rate = scope.session && scope.session.fuelRate;
        var quantity = scope.garage.setup && scope.garage.setup.fuel;
        return rate > 0 && quantity > 0 ? (Math.floor(quantity / rate * 10) / 10).toFixed(1) + ' laps estimated' : 'Range available after 2 measured laps';
      };
      /* The camera rail. Six authored views; the pit box and the showcase
         angles work before the car is ready, the rest wait for it. The target
         chips only appear where a target is the point of the shot. */
      scope.garageCameras = [
        {mode: 'cockpit', label: 'Cockpit', short: 'Cockpit'},
        {mode: 'pit', label: 'Pit box', short: 'Pit'},
        {mode: 'trackside', label: 'Trackside', short: 'Track'},
        {mode: 'chase', label: 'AI chase', short: 'Chase'},
        {mode: 'gantry', label: 'Gantry', short: 'Gantry'},
        {mode: 'frame', label: 'Detail', short: 'Detail'},
        {mode: 'drone', label: 'Drone', short: 'Drone'}
      ];
      scope.garageAngles = [
        {id: 1, short: 'FQ', label: 'Front three-quarter'},
        {id: 2, short: 'RQ', label: 'Rear three-quarter'},
        {id: 3, short: 'Wing', label: 'Rear wing'},
        {id: 4, short: 'Wheel', label: 'Front wheel'}
      ];
      scope.garageAngle = 1;
      var railTimer = null;
      scope.railDim = false;
      scope.wakeRail = function () {
        scope.railDim = false;
        if (railTimer) $timeout.cancel(railTimer);
        railTimer = $timeout(function () { scope.railDim = true; }, 4000);
      };
      scope.cameraReady = function (mode) {
        if (mode === 'pit' || mode === 'frame') return true;
        return !!(scope.session && scope.session.ready);
      };
      scope.cameraHint = function (camera) {
        if (scope.cameraReady(camera.mode)) return camera.label;
        return camera.label + ' \u2014 available once the car is ready';
      };
      scope.setGarageCamera = function (mode) {
        scope.wakeRail();
        sendSession('setCamera', [String(mode)]);
      };
      scope.setGarageAngle = function (angle) {
        scope.wakeRail();
        var value = Math.round(Number(angle));
        if (!Number.isFinite(value) || value < 1 || value > 4) return;
        scope.garageAngle = value;
        sendSession('setCameraAngle', [value]);
      };
      function playerCarId() {
        var field = (scope.session && scope.session.field) || [];
        for (var i = 0; i < field.length; i++) {
          if (field[i] && field[i].player) return field[i].id;
        }
        return scope.session && scope.session.playerId != null ? scope.session.playerId : null;
      }
      scope.targetIsPlayer = function () {
        var id = playerCarId();
        return id != null && Number(scope.session && scope.session.followCar) === Number(id);
      };
      scope.followMe = function () {
        var id = playerCarId();
        if (id == null) return;
        scope.wakeRail();
        sendSession('followCar', [Number(id)]);
      };
      scope.followLeaderCar = function () { scope.wakeRail(); sendSession('followLeader', []); };
      scope.followNextCar = function () { scope.wakeRail(); sendSession('followNext', []); };
      scope.dumpGarageLog = function () { emit('extensions.gt3SessionFlow.dumpLog()'); };
      scope.wakeRail();
      scope.openGarageTuning = function () { sendSession('openTuning', []); };
      scope.resetGarageSetup = function () {
        pendingSetup = {};
        touchedAt = {};
        loadedPreset = null;
        lastEdit = null;
        scope.lastEdit = null;
        scope.presetSelected = 'Default';
        sendSession('resetSetup', []);
      };
      function clearSessionOverlays() {
        $timeout.cancel(finishTimer); hud.finish = null;
        $timeout.cancel(introTimer); hud.intro = null;
        wipeQueue.length = 0; hud.wipes = [];
        prev.pos = null; prev.order = null; prev.lap = null; prev.flag = null;
        prev.flTime = null; prev.state = null; prev.finished = false;
        prev.finishShown = false; prev.blueLap = null; prev.hadFeed = false;
      }
      scope.retryRollout = function () { sendSession('retryRollout', []); };
      scope.toggleDriverProfile = function () { sendSession('toggleDriverProfile', []); };
      scope.runLap = fmtLap;
      scope.runResult = function (run) {
        if (!run) return '';
        if (run.dq) return 'Disqualified';
        if (run.dnf) return 'Did not finish';
        if (!run.finishPos) return 'Unfinished';
        return run.gridSlot ? 'P' + run.gridSlot + ' to P' + run.finishPos : 'P' + run.finishPos;
      };
      scope.resultsGap = function (row) {
        if (!isNum(row.gap)) return '\u2014';
        return row.pos === 1 ? 'Leader' : '+' + row.gap.toFixed(3) + ' s';
      };
      function titleReason(reason) {
        if (!reason) return '';
        var text = String(reason).replace(/_/g, ' ');
        return text.charAt(0).toUpperCase() + text.slice(1);
      }
      function buildClassification(run) {
        var rows = (run && run.classification) || [];
        return rows.map(function (row) {
          var out = {
            pos: row.pos, no: row.no, name: row.name, isPlayer: row.isPlayer, ai: row.ai,
            gap: row.gap, bestLap: row.bestLap, fastest: row.fastest,
            status: row.status, lap: row.lap
          };
          if (isNum(row.pos) && isNum(row.startPos)) {
            var move = row.startPos - row.pos;
            out.moveText = (move > 0 ? '\u25b2' : move < 0 ? '\u25bc' : '=') + (move ? Math.abs(move) : '');
            out.moveCls = move > 0 ? 'gain' : move < 0 ? 'loss' : 'hold';
            out.moveTitle = 'Started P' + row.startPos + ', finished P' + row.pos;
          }
          out.statusText = row.status === 'DNF' && row.reason
            ? 'DNF \u00b7 ' + titleReason(row.reason) : row.status;
          return out;
        });
      }
      scope.classification = [];
      function refreshClassification() {
        scope.classification = buildClassification(scope.session && scope.session.lastRun);
      }
      function sectorValues(sectors) {
        if (!sectors) return [];
        if (Array.isArray(sectors)) return sectors;
        var out = [];
        for (var key in sectors) {
          if (!Object.prototype.hasOwnProperty.call(sectors, key)) continue;
          var index = Number(key);
          if (index > 0) out[index - 1] = sectors[key];
        }
        return out;
      }
      function sectorClass(delta) {
        if (!isNum(delta)) return 'unknown';
        if (delta <= 0.15) return 'close';
        if (delta <= 0.4) return 'mid';
        return 'far';
      }
      scope.sectorMap = [];
      var sectorCache = null;
      function trackMeasure() {
        var svg = element[0].querySelector('.gt3-results .gt3-sector-measure');
        var path = svg && svg.querySelector('.gt3-track-measure');
        if (!path || !path.getTotalLength) return null;
        var total = path.getTotalLength();
        return total > 0 ? {path: path, total: total} : null;
      }
      function buildSectorMap(attempt) {
        var run = scope.session && scope.session.lastRun;
        var measure = trackMeasure();
        if (!measure) {
          if ((attempt || 0) < 4) $timeout(function () { buildSectorMap((attempt || 0) + 1); }, 60);
          return;
        }
        var fracs = [0, 1 / 3, 2 / 3, 1];
        var supplied = scope.session && scope.session.sectorFracs;
        if (Array.isArray(supplied) && supplied.length >= 2) {
          fracs = supplied.slice();
          if (fracs[fracs.length - 1] < 1) fracs.push(1);
        }
        var key = fracs.join(',') + '|' + Math.round(measure.total);
        if (!sectorCache || sectorCache.key !== key) {
          var paths = [];
          for (var i = 0; i < fracs.length - 1; i++) {
            var from = fracs[i] * measure.total, to = fracs[i + 1] * measure.total;
            var points = [];
            for (var step = 0; step <= 40; step++) {
              var point = measure.path.getPointAtLength(from + (to - from) * step / 40);
              points.push(point.x.toFixed(1) + ' ' + point.y.toFixed(1));
            }
            paths.push('M' + points.join(' L'));
          }
          sectorCache = {key: key, paths: paths};
        }
        var deltas = sectorValues(run && run.sectors);
        scope.sectorMap = sectorCache.paths.map(function (d, index) {
          return {
            d: d, label: 'S' + (index + 1),
            text: isNum(deltas[index]) ? '+' + deltas[index].toFixed(3) + ' s' : '\u2014',
            cls: sectorClass(deltas[index])
          };
        });
      }
      function setupChanges(runSetup, garageSetup) {
        if (!runSetup || !garageSetup) return '';
        var parts = [];
        scope.setupFields.forEach(function (field) {
          var from = runSetup[field.key], to = garageSetup[field.key];
          if (from == null || to == null || from === to) return;
          parts.push(field.label + ': ' + displayValue(field, from) + unitText(field) +
            ' \u2192 ' + displayValue(field, to) + unitText(field));
        });
        return parts.join(' \u00b7 ');
      }
      scope.runView = null;
      function refreshRunView() {
        var run = scope.session && scope.session.lastRun;
        if (!run) { scope.runView = null; return; }
        var previous = ((scope.session && scope.session.history) || [])[0] || null;
        // A lap on another compound is a different car. Comparing it would
        // credit a super-soft lap to a hard-tyre setup, or the reverse, and the
        // PB filter in Lua already refuses to cross compounds.
        var sameCompound = !run.compound || run.compound === scope.tyres.compound;
        if (!sameCompound) previous = null;
        var lapDelta = isNum(run.bestLap) && previous && isNum(previous.bestLap)
          ? run.bestLap - previous.bestLap : null;
        var fuelDelta = isNum(run.fuelUsed) && previous && isNum(previous.fuelUsed)
          ? run.fuelUsed - previous.fuelUsed : null;
        scope.runView = {
          driver: run.driver === 'ai' ? 'AI' : 'You',
          pbText: run.isPersonalBest ? 'Personal best'
            : (isNum(run.personalBest) ? 'PB ' + fmtLap(run.personalBest) : ''),
          lapDeltaText: lapDelta == null ? ''
            : (lapDelta <= 0 ? '\u2212' : '+') + Math.abs(lapDelta).toFixed(3) + ' s vs previous',
          fuelDeltaText: fuelDelta == null ? ''
            : (fuelDelta <= 0 ? '\u2212' : '+') + Math.abs(fuelDelta).toFixed(1) + ' L vs previous',
          compoundText: sameCompound ? ''
            : 'Last run on ' + (scope.compoundLabel(run.compound) || run.compound) + '; no comparison across compounds',
          changedText: setupChanges(run.setup, scope.garage.setup)
        };
      }
      scope.setupMatchesRun = function () {
        var run = scope.session && scope.session.lastRun;
        if (!run || !run.setup || !scope.garage.setup) return true;
        for (var key in run.setup) {
          if (!Object.prototype.hasOwnProperty.call(run.setup, key)) continue;
          if (run.setup[key] != null && scope.garage.setup[key] !== run.setup[key]) return false;
        }
        return true;
      };
      scope.runNote = '';
      scope.loadRunSetup = function () {
        var run = scope.session && scope.session.lastRun;
        if (!run || !run.setup || !scope.garage.setup || (scope.session && scope.session.waiting)) return;
        var changed = 0;
        scope.setupFields.forEach(function (field) {
          var value = run.setup[field.key];
          if (value == null || scope.garage.setup[field.key] === value) return;
          if (setGarageValue(field.key, value, false)) changed++;
        });
        scope.runNote = changed
          ? changed + ' value' + (changed === 1 ? '' : 's') + ' loaded from that run'
          : 'Setup already matches that run';
        $timeout(function () { scope.runNote = ''; }, 3000);
      };
      function resultsDialog() {
        return element[0].querySelector('.gt3-results');
      }
      scope.openResults = function () {
        var dialog = resultsDialog();
        if (!dialog || !scope.session || !scope.session.lastRun) return;
        refreshClassification();
        if (!dialog.open) dialog.showModal();
        buildSectorMap(0);
      };
      scope.closeResults = function () {
        var dialog = resultsDialog();
        if (dialog && dialog.open) dialog.close();
      };
      scope.fuelRequired = function () {
        var s=scope.session || {}, laps=hud.laps || 0;
        return s.fuelRate > 0 && laps > 0 ? Math.ceil(s.fuelRate * laps) : null;
      };
      scope.retryGarage = function () {
        scope.sessionError = '';
        clearSessionOverlays();
        sendSession('retry', []);
      };
      scope.$on('GT3SessionFlow', function (_, payload) {
        scope.$evalAsync(function () {
          if (!payload || typeof payload !== 'object') return;
          lastLinkAt = Date.now();
          diag.lastSession = payload;
          var fresh = !scope.session || !payload.token || payload.token !== scope.session.token;
          if (fresh || payload.phase !== 'GARAGE_WARMUP' || !payload.lastRun) scope.closeResults();
          if (fresh) {
            scope.garage.setup = null;
            scope.garage.slot = null;
            scope.garage.slots.length = 0;
            scope.garage.gridSize = 0;
            pendingSetup = {};
            touchedAt = {};
            heldKey = null;
            if (flushTimer) { $timeout.cancel(flushTimer); flushTimer = null; }
            warmupSig = '';
            localSlot = null;
            scope.garageDriver = 'human';
            baseline = null;
            loadedPreset = null;
            scope.previewOnly = false;
            scope.garageCardOpen = false;
            scope.garageCardFocus = 'setup';
            committed = {};
            lastEdit = null;
            scope.lastEdit = null;
            refreshPresetList();
            // A restart must not keep the previous attempt's finish card,
            // intro banner or queued wipes over the garage.
            clearSessionOverlays();
          }
          scope.session = payload;
          scope.garageCamera = payload.camera || (payload.trackside ? 'trackside' : 'pit');
          if (payload.cameraAngle != null) scope.garageAngle = Number(payload.cameraAngle) || 1;
          if (payload.tyres) applyTyres(payload.tyres);
          if (payload.driverChoice === 'ai' || payload.driverChoice === 'human') {
            scope.garageDriver = payload.driverChoice;
          }
          updateReadyChecks();
          var phase = payload.phase;
          var garage = phase === 'GARAGE_WARMUP';
          var staging = phase === 'STAGING_ROLLING';
          // The launch is the cockpit shot, but the broadcast apps still carry
          // the grid: keep the empty race instruments off, and let the tower,
          // leaderboard and ticker show the parked field.
          setHudStage(garage, staging || phase === 'ROLLING_COUNTDOWN' || phase === 'LAUNCH');
          scope.sessionError = String(payload.error || '').replace(/^.*?:\d+:\s*/, '');
          scope.garageStatus = payload.error ? 'Setup interrupted' :
            payload.waiting ? 'Applying setup' : payload.ready ? ((payload.field || []).some(function (car) { return !car.player && car.speed > 8; }) ? 'AI warm-up live' : 'Waiting for cars to roll') : 'Preparing garage';
          var rollout = payload.staging || {};
          var geared = Number(rollout.geared) || 0;
          var gridSize = Number(rollout.total) || 0;
          var speedText = rollout.minKmh != null && rollout.maxKmh != null
            ? 'Settling ' + Math.round(rollout.minKmh) + '\u2013' + Math.round(rollout.maxKmh) + ' km/h' : null;
          scope.gantrySeconds = payload.countdown != null ? Math.ceil(payload.countdown) : null;
          scope.gantryProgress = payload.countdown != null && payload.countdownDuration > 0
            ? Math.max(0, Math.min(100, 100 * payload.countdown / payload.countdownDuration)) : 0;
          scope.gantryStatus = payload.green ? 'Track clear' :
            (payload.blockers && payload.blockers.length) ? 'Rollout stopped' :
            payload.error ? 'Start interrupted' :
            rollout.halted ? 'Rollout stopped' :
            !rollout.prepared ? 'Placing the grid' :
            staging ? (geared + ' of ' + gridSize + ' in gear') :
            payload.formationLost ? 'Reforming the grid' :
            scope.gantrySeconds != null ? 'Hold pace' : speedText || 'Hold formation';
          scope.gantryDetail = !payload.green && rollout.prepared && staging && geared < gridSize
            ? 'Waiting on ' + (gridSize - geared) + (gridSize - geared === 1 ? ' car' : ' cars') : '';
          // The car's own baseline, not this card's first payload: Undo,
          // Revert and every changed marker compare against it.
          if (payload.baseSetup) baseline = angular.copy(payload.baseSetup);
          applyGarageSetup(payload.setup);
          refreshClassification();
          refreshRunView();
          if (payload.gridSlot != null &&
              (localSlot == null || payload.gridSlot === localSlot || Date.now() - localSlotAt > 600)) {
            scope.garage.slot = payload.gridSlot;
            localSlot = null;
          }
          var size = Number(payload.gridSize) || 0;
          if (size !== scope.garage.gridSize) {
            scope.garage.gridSize = size;
            scope.garage.slots.length = 0;
            for (var position = 1; position <= size; position++) scope.garage.slots.push(position);
          }
          var cars = [];
          var field = Array.isArray(payload.field) ? payload.field : [];
          for (var index = 0; index < field.length; index++) {
            var car = field[index];
            if (car && !car.player) cars.push(car);
          }
          scope.warmupMoving = cars.filter(function (car) { return car.state === 'moving'; }).length;
          if (garage && payload.ready && !payload.waiting && !payload.error) scope.garageStatus = 'Ready to start';
          var sig = '';
          for (var c = 0; c < cars.length; c++) sig += cars[c].id + '|' + cars[c].number + '|' + cars[c].name + '|' + cars[c].speed + ',';
          if (sig !== warmupSig) { warmupSig = sig; scope.warmupCars = cars; }
        });
      });

      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          lastLinkAt = Date.now();
          diag.lastRace = data;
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
            recordError('payload: ' + errorText(e));
            if (window.console) console.warn('[GT3RaceEvents] payload error', e);
          }
        });
      });

      /* feed watchdog + lifecycle */
      var lastMessage = 0;
      function wake() {
        emit("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end; " +
          "if extensions.gt3SessionFlow and extensions.gt3SessionFlow.publishState then extensions.gt3SessionFlow.publishState() end");
      }
      wake();
      var idleTicks = 0, frameTicks = 0;
      var timer = $interval(function () {
        refreshLink();
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false;
          prev.hadFeed = false; prev.pos = null; prev.order = null; prev.lap = null; prev.flag = null; prev.state = null;
        }
        // Re-ask the engine for the feed with a backoff instead of a 1 Hz
        // engine-Lua call for as long as the overlay sits idle.
        if (hud.feed && scope.session && scope.session.token) idleTicks = 0;
        else if (++idleTicks === 1 || idleTicks % 5 === 0) wake();
        // Re-measure the frame on a slow fallback tick; resize drives the rest.
        if (++frameTicks >= 4) { frameTicks = 0; updateFrame(); }
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      $timeout(updateFrame, 0);

      /* -------- garage keyboard navigation --------
         Arrow keys walk the card in DOM order. Sliders keep their native
         left/right value change and their up/down still moves the focus ring;
         a select keeps its native up/down while left/right moves on. Tab is
         never trapped and Escape just drops focus. */
      function garageFocusables() {
        if (!scope.garageCardOpen) return [];
        var card = element[0] && element[0].querySelector ? element[0].querySelector('.garage-card') : null;
        if (!card) return [];
        var nodes = card.querySelectorAll('button, input[type=range], select');
        var out = [];
        for (var i = 0; i < nodes.length; i++) {
          var node = nodes[i];
          if (node.disabled) continue;
          if (node.offsetParent === null) continue;
          out.push(node);
        }
        return out;
      }
      var onGarageKey = function (event) {
        if (!scope.session || scope.session.phase !== 'GARAGE_WARMUP') return;
        var dialog = resultsDialog();
        if (dialog && dialog.open) return;
        var key = event && event.key;
        if (key !== 'ArrowLeft' && key !== 'ArrowRight' && key !== 'ArrowUp' && key !== 'ArrowDown' && key !== 'Escape') return;
        var target = event.target;
        if (target && target.tagName === 'INPUT' && target.type === 'text') return;
        var controls = garageFocusables();
        if (!controls.length) return;
        if (key === 'Escape') {
          if (target && target.blur && target.tagName !== 'BODY') { target.blur(); event.preventDefault(); }
          return;
        }
        var vertical = key === 'ArrowUp' || key === 'ArrowDown';
        if (target && target.tagName === 'INPUT' && target.type === 'range' && !vertical) return;
        if (target && target.tagName === 'SELECT' && vertical) return;
        event.preventDefault();
        var index = -1;
        for (var i = 0; i < controls.length; i++) if (controls[i] === target) index = i;
        var step = (key === 'ArrowRight' || key === 'ArrowDown') ? 1 : -1;
        var next = index < 0 ? 0 : (index + step + controls.length) % controls.length;
        try { controls[next].focus(); } catch (e) { /* focus can be refused */ }
      };
      var onVisibility = function () {
        var hidden = !!(window.document && window.document.hidden);
        emit("if extensions.gt3RaceControl and extensions.gt3RaceControl.setFeedPaused then extensions.gt3RaceControl.setFeedPaused(" +
          (hidden ? 'true' : 'false') + ") end");
      };
      if (window.document && window.document.addEventListener) {
        window.document.addEventListener('keydown', onGarageKey, true);
        window.document.addEventListener('visibilitychange', onVisibility);
      }

      scope.$on('$destroy', function () {
        setHudStage(false, false);
        if (railTimer) $timeout.cancel(railTimer);
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
        if (window.removeEventListener) {
          window.removeEventListener('error', onWindowError);
          window.removeEventListener('keydown', onKey);
        }
        if (window.document && window.document.removeEventListener) {
          window.document.removeEventListener('keydown', onGarageKey, true);
          window.document.removeEventListener('visibilitychange', onVisibility);
        }
      });
    }
  };
}]);
