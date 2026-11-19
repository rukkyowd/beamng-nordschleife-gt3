/* global angular, StreamsManager */
/*
 * GT3 Crew Chief - a priority-driven race-engineer radio for the Scintilla GT3
 * single-class races. No safety car, no multi-class, no pit window: the call
 * set is cut down to what this series actually does.
 *
 * Data in:
 *   guihooks.trigger('GT3RaceState', payload)      v4 contract, 10 Hz
 *   streams.electrics                              TC / ABS / map / fuel / temps
 *   streams.damage                                 part damage
 *   guihooks.trigger('GT3CrewChief', {cmd})        keybind commands ('mute')
 *
 * Layers:
 *   buildContext  payload + streams -> one flat decision context
 *   CALLS         declarative triggers (edge + hold) and clip-id phrases
 *   Director      priority queue, cooldowns, re-validation, preemption
 *   Player        WebAudio: radio band-pass, squelch, sequential clip playback
 *
 * Everything below the directive is pure and Node-testable; see
 * tools/test_gt3_crewchief.js.
 */
(function (root) {
  'use strict';

  var VERSION = '0.4.0';

  /* Priority classes. "Clear, no coaching" mutes everything below reliability. */
  var PRIORITY = {
    safety: 100,      // blue flag, damage, puncture
    reliability: 80,  // water temp, engine
    strategy: 60,     // fuel
    pace: 50,         // position, laps, fastest lap, target
    traffic: 30       // defending, slipstream
  };

  /* ---------------------------------------------------------------- helpers */

  function numOrNull(v) {
    return (typeof v === 'number' && isFinite(v)) ? v : null;
  }

  function pickVariant(arr) {
    if (!arr || !arr.length) return '';
    return arr[Math.floor(Math.random() * arr.length)];
  }

  /* Driving mode. `auto` trusts the race-state payload; `driver` and
   * `broadcast` are explicit overrides from the HUD MODE chip. */
  var MODE_KEY = 'gt3.crewchief.mode';
  var MODES = ['auto', 'driver', 'broadcast'];

  function normalizeMode(v) {
    v = String(v || '').toLowerCase();
    return MODES.indexOf(v) >= 0 ? v : 'auto';
  }

  function modeOverride() {
    var v = null;
    try {
      var store = root.localStorage;
      if (store && store.getItem) v = store.getItem(MODE_KEY);
    } catch (e) { v = null; }
    return normalizeMode(v);
  }

  function nextModeOverride(v) {
    v = normalizeMode(v);
    if (v === 'auto') return 'driver';
    if (v === 'driver') return 'broadcast';
    return 'auto';
  }

  function saveModeOverride(v) {
    v = normalizeMode(v);
    try {
      var store = root.localStorage;
      if (store && store.setItem) store.setItem(MODE_KEY, v);
    } catch (e) { /* private mode / storage disabled */ }
    return v;
  }

  /* HUD chip label: the override, not the live effective mode. */
  function modeLabel(v) {
    v = normalizeMode(v);
    if (v === 'driver') return 'DRIVER';
    if (v === 'broadcast') return 'PACE';
    return 'AUTO';
  }

  /* -------------------------------------------------------------- phrasebook */

  var Phrasebook = {
    num: function (n) {
      n = Math.round(Math.abs(numOrNull(n) || 0));
      if (n < 20) return ['num.' + n];
      if (n < 100) {
        var out = ['num.' + (Math.floor(n / 10) * 10)];
        if (n % 10) out.push('num.' + (n % 10));
        return out;
      }
      if (n < 1000) {
        var head = ['num.' + Math.floor(n / 100), 'num.hundred'];
        var rest = n % 100;
        return rest ? head.concat(Phrasebook.num(rest)) : head;
      }
      return Phrasebook.digits(String(n));
    },

    /* "1.2" -> one point two, "104.3" -> one zero four point three */
    digits: function (s) {
      var out = [];
      s = String(s);
      for (var i = 0; i < s.length; i++) {
        var ch = s.charAt(i);
        if (ch === '.') out.push('num.point');
        else if (ch >= '0' && ch <= '9') out.push('num.' + ch);
      }
      return out;
    },

    oneDecimal: function (v) {
      var n = numOrNull(v);
      if (n === null) return [];
      return Phrasebook.digits((Math.round(n * 10) / 10).toFixed(1));
    },

    time: function (sec) {
      var n = numOrNull(sec);
      if (n === null) return [];
      return Phrasebook.digits((Math.round(n * 10) / 10).toFixed(1));
    },

    /* 452.1 s -> "seven thirty-two point one". Minutes are only spoken when
     * the lap is longer than a minute, so short laps stay natural. */
    lapTime: function (sec) {
      var n = numOrNull(sec);
      if (n === null || n <= 0) return [];
      var mins = Math.floor(n / 60);
      var whole = Math.floor(n - mins * 60);
      var tenth = Math.round((n - Math.floor(n)) * 10) % 10;
      var out = mins > 0 ? Phrasebook.num(mins) : [];
      out = out.concat(Phrasebook.num(whole));
      if (tenth > 0) out = out.concat(['num.point', 'num.' + tenth]);
      return out;
    }
  };

  /* ------------------------------------------------------------- call table */

  /*
   * Every call is:
   *   id           stable id, also the manifest key for fixed phrases
   *   priority     PRIORITY class (higher wins)
   *   cooldownMs   minimum gap before this call may repeat
   *   arm(ctx,mem) optional; true resets mem.fired/mem.since
   *   trigger(ctx,mem) edge-triggered; must keep mem in sync every tick
   *   hold(ctx)    optional re-validation for queued calls
   *   say(ctx)     -> array of clip ids
   *   text         debug line, never spoken
   */
  var CALLS = [
    /* ---- safety ------------------------------------------------------- */
    {
      id: 'safety.blueFlag', priority: PRIORITY.safety, cooldownMs: 15000, mode: 'driver',
      trigger: function (c, m) {
        if (!c.blueFlag) { m.fired = false; return false; }
        if (m.fired) return false;
        m.fired = true; return true;
      },
      say: function () {
        return [pickVariant(['cc4.flag.blueFlag.1', 'cc4.flag.blueFlag.2', 'cc4.flag.blueFlag.3', 'cc4.flag.blueFlag.4'])];
      },
      text: 'blue flag, let him through'
    },
    {
      id: 'safety.damage', priority: PRIORITY.safety, cooldownMs: 30000, mode: 'driver',
      trigger: function (c, m) {
        var d = c.damageWorst;
        if (!d || d.value < 0.65) { if (!d) m.fired = false; return false; }        if (m.fired && m.key === d.key) return false;
        m.fired = true; m.key = d.key; return true;
      },
      say: function (c) {
        var d = c.damageWorst;
        if (!d) return ['phrase.damage'];
        var k = d.key || '';
        var v = d.value || 0;
        if (/\.FL\b|wheels?FL|tyre[sS]*FL|tire[sS]*FL/i.test(k)) return [pickVariant(['cc4.dmg.lfPuncture.1', 'cc4.dmg.lfPuncture.2', 'cc4.dmg.lfPuncture.3'])];
        if (/\.RL\b|wheels?RL|tyre[sS]*RL|tire[sS]*RL/i.test(k)) return [pickVariant(['cc4.dmg.lrPuncture.1', 'cc4.dmg.lrPuncture.2', 'cc4.dmg.lrPuncture.3'])];
        if (/\.FR\b|wheels?FR|tyre[sS]*FR|tire[sS]*FR/i.test(k)) return [pickVariant(['cc4.dmg.rfPuncture.1', 'cc4.dmg.rfPuncture.2', 'cc4.dmg.rfPuncture.3'])];
        if (/\.RR\b|wheels?RR|tyre[sS]*RR|tire[sS]*RR/i.test(k)) return [pickVariant(['cc4.dmg.rrPuncture.1', 'cc4.dmg.rrPuncture.2', 'cc4.dmg.rrPuncture.3'])];
        if (/tire|tyre|wheel/i.test(k)) return ['phrase.puncture'];
        if (/aero|splitter|bumper|hood|wing/i.test(k)) return [v > 0.6 ? pickVariant(['cc4.dmg.severeAero.1', 'cc4.dmg.severeAero.2', 'cc4.dmg.severeAero.3']) : pickVariant(['cc4.dmg.minorAero.1', 'cc4.dmg.minorAero.2', 'cc4.dmg.minorAero.3'])];
        if (/suspension|susp/i.test(k)) return [v > 0.6 ? pickVariant(['cc4.dmg.severeSusp.1', 'cc4.dmg.severeSusp.2', 'cc4.dmg.severeSusp.3']) : pickVariant(['cc4.dmg.minorSusp.1', 'cc4.dmg.minorSusp.2', 'cc4.dmg.minorSusp.3'])];
        if (/brake/i.test(k)) return [pickVariant(['cc4.dmg.bustedBrakes.1', 'cc4.dmg.bustedBrakes.2', 'cc4.dmg.bustedBrakes.3'])];
        return ['phrase.damage'];
      },
      text: 'damage'
    },

    /* ---- flags / session ---------------------------------------------- */
    {
      id: 'start.green', priority: 90, cooldownMs: 4000,
      trigger: function (c, m) {
        if (c.state !== 'racing') { m.fired = false; return false; }
        if (m.fired) return false;
        m.fired = true; return true;
      },
      say: function () { return [pickVariant(['phrase.green', 'phrase.greenV2', 'phrase.greenV3'])]; },
      text: 'green green green'
    },
    {
      id: 'start.tyres', priority: 65, cooldownMs: 120000, mode: 'driver',
      trigger: function () {
        // Canned timer purged - real thermals monitored dynamically via telemetry.tyresHot
        return false;
      },
      say: function () { return ['phrase.tyresTemp']; },
      text: 'tyres at temperature'
    },
    {
      id: 'finish.chequered', priority: 95, cooldownMs: 6000,
      trigger: function (c, m) {
        if (c.state !== 'finished') { m.fired = false; return false; }
        if (m.fired) return false;
        m.fired = true; return true;
      },
      say: function () { return [pickVariant(['phrase.chequered', 'phrase.chequeredV2', 'phrase.chequeredV3'])]; },
      text: 'chequered flag'
    },

    /* ---- reliability --------------------------------------------------- */
    {
      id: 'reliability.engine', priority: PRIORITY.reliability, cooldownMs: 45000, mode: 'driver',
      trigger: function (c, m) {
        if (c.waterTemp === null) return false;
        if (c.waterTemp < 105) { m.since = null; m.fired = false; return false; }
        if (m.since === null || m.since === undefined) m.since = c.now;
        if (m.fired) return false;
        if (c.now - m.since < 3000) return false;
        m.fired = true; return true;
      },
      hold: function (c) { return c.waterTemp !== null && c.waterTemp >= 105; },
      say: function () { return ['phrase.engineHot']; },
      text: 'water temp high'
    },

    /* ---- strategy ------------------------------------------------------ */
    {
      id: 'strategy.fuelLow', priority: PRIORITY.strategy, cooldownMs: 60000, mode: 'driver',
      arm: function (c) { return c.fuelPct !== null && c.fuelPct > 0.25; },
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.fuelPct === null || c.fuelPct > 0.15) return false;
        if (m.fired) return false;
        m.fired = true; return true;
      },
      hold: function (c) { return c.fuelPct !== null && c.fuelPct <= 0.18; },
      say: function (c) {
        return ['word.fuel', 'word.down', 'word.to']
          .concat(Phrasebook.num(Math.round((c.fuelPct || 0) * 100)))
          .concat(['word.percent']);
      },
      text: 'fuel low'
    },
    {
      /* One fuel brief once the race is 60 % done: enough, or save. */
      id: 'strategy.fuelToEnd', priority: PRIORITY.strategy, cooldownMs: 120000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.fuelPct === null || !c.laps || !c.lap) return false;
        if (m.fired || c.lap / c.laps < 0.6) return false;
        m.fired = true;
        return true;
      },
      say: function (c) { return [c.fuelTight ? 'phrase.fuelTight' : 'phrase.fuelGood']; },
      text: 'fuel to the end'
    },

    /* ---- pace ---------------------------------------------------------- */
    {
      id: 'pace.position', priority: PRIORITY.pace, cooldownMs: 2500,
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.pos) { m.pos = c.pos || null; m.pending = null; return false; }
        // First sight of the position is a baseline, never an announcement.
        if (m.pos === null || m.pos === undefined) { m.pos = c.pos; m.announced = c.pos; return false; }
        // Announce a new position only once it has held for 1.5 s: in a six-car
        // pack the order jitters under braking and raw changes would chatter.
        // A flicker that settles back where it started is never spoken.
        if (m.pos === c.pos) {
          if (m.pending !== null && m.pending !== undefined &&
              m.pending !== m.announced && c.now - m.since >= 1500) {
            m.announced = m.pending;
            m.pending = null;
            return true;
          }
          return false;
        }
        m.pos = c.pos;
        m.pending = c.pos;
        m.since = c.now;
        return false;
      },
      say: function (c) { return ['word.position'].concat(Phrasebook.num(c.pos)); },
      text: 'position change'
    },
    {
      id: 'pace.lapTime', priority: PRIORITY.pace, cooldownMs: 1000,
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.playerLapCount === null) { m.lap = null; return false; }
        var prev = m.lap;
        m.lap = c.playerLapCount;
        if (prev === null || prev === undefined || c.playerLapCount === prev) return false;
        return c.lastLap !== null;
      },
      say: function (c) {
        var clips = ['phrase.lapTime'].concat(Phrasebook.lapTime(c.lastLap));
        if (c.lapIsBest) clips.push('phrase.yourBest');
        return clips;
      },
      text: 'lap time'
    },
    {
      id: 'pace.fastest', priority: PRIORITY.pace, cooldownMs: 12000,
      trigger: function (c, m) {
        var f = c.fastestLap;
        if (!f || f.id !== c.playerId || numOrNull(f.time) === null) return false;
        if (m.time !== null && m.time !== undefined && f.time >= m.time - 0.001) return false;
        m.time = f.time;
        return true;
      },
      say: function () { return [pickVariant(['phrase.fastestLap', 'phrase.fastestLapV2', 'phrase.fastestLapV3'])]; },
      text: 'fastest lap'
    },
    {
      id: 'pace.lap', priority: 45, cooldownMs: 1500,
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.lap || !c.laps) return false;
        var prev = m.lap;
        m.lap = c.lap;
        if (prev === null || prev === undefined || prev === c.lap) return false;
        return c.lap >= 2 && c.lap < c.laps;
      },
      say: function (c) {
        return ['word.lap'].concat(Phrasebook.num(c.lap))
          .concat(['word.of']).concat(Phrasebook.num(c.laps));
      },
      text: 'lap count'
    },
    {
      id: 'pace.finalLap', priority: 70, cooldownMs: 12000,
      arm: function (c) { return c.lap !== null && c.laps !== null && c.lap < c.laps; },
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.lap || !c.laps || c.lap < c.laps) return false;
        if (m.fired) return false;
        m.fired = true; return true;
      },
      say: function () { return [pickVariant(['phrase.finalLap', 'phrase.finalLapV2', 'phrase.finalLapV3'])]; },
      text: 'final lap'
    },
    {
      id: 'pace.gapAhead', priority: PRIORITY.traffic, cooldownMs: 45000,
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.pos || c.pos <= 1 || c.interval === null) return false;
        if (c.lapFrac !== null && c.lapFrac < 0.04) return false;
        if (m.gap === null || m.gap === undefined) { m.gap = c.interval; m.lap = c.lap; return false; }
        var changed = Math.abs(c.interval - m.gap) >= 0.5;
        var due = m.lap !== null && c.lap !== null && c.lap - m.lap >= 2;
        if (!changed && !due) return false;
        m.gap = c.interval; m.lap = c.lap;
        return c.interval <= 10;
      },
      hold: function (c) {
        return c.state === 'racing' && c.pos > 1 && c.interval !== null && c.interval <= 10;
      },
      say: function (c) {
        return ['word.gap', 'word.ahead'].concat(Phrasebook.oneDecimal(c.interval));
      },
      text: 'gap ahead'
    },
    {
      id: 'traffic.gapBehind', priority: PRIORITY.traffic, cooldownMs: 25000,
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.gapBehind === null) return false;
        if (m.gap === null || m.gap === undefined) { m.gap = c.gapBehind; return false; }
        var changed = Math.abs(c.gapBehind - m.gap) >= 0.5;
        m.gap = c.gapBehind;
        return changed && c.gapBehind <= 2.0;
      },
      hold: function (c) {
        return c.state === 'racing' && c.gapBehind !== null && c.gapBehind <= 2.5;
      },
      say: function (c) {
        return ['word.gap', 'word.behind'].concat(Phrasebook.oneDecimal(c.gapBehind));
      },
      text: 'gap behind'
    },

    /* ---- driver aids (confirmations, not instructions) ------------------ */
    {
      id: 'aids.tc', priority: PRIORITY.traffic, cooldownMs: 1500, mode: 'driver',
      trigger: function () { return false; },
      say: function (c) { return ['word.tc'].concat(Phrasebook.num(c.tc)); },
      text: 'TC'
    },
    {
      id: 'aids.abs', priority: PRIORITY.traffic, cooldownMs: 1500, mode: 'driver',
      trigger: function () { return false; },
      say: function (c) { return ['word.abs'].concat(Phrasebook.num(c.abs)); },
      text: 'ABS'
    },
    {
      id: 'aids.map', priority: PRIORITY.traffic, cooldownMs: 1500, mode: 'driver',
      trigger: function () { return false; },
      say: function (c) { return ['word.map'].concat(Phrasebook.num(c.map)); },
      text: 'map'
    },

    /* ---- traffic (single class) ---------------------------------------- */
    {
      id: 'traffic.defending', priority: PRIORITY.traffic, cooldownMs: 35000, mode: 'driver',
      trigger: function (c, m) {
        if (c.lapFrac !== null && c.lapFrac < 0.04) return false;
        var on = c.state === 'racing' && c.statusAhead === 'DEFENDING' &&
                 c.interval !== null && c.interval < 1.5;
        var edge = on && !m.on;
        m.on = on;
        return !!edge;
      },
      hold: function (c) { return c.state === 'racing' && c.statusAhead === 'DEFENDING'; },
      say: function () { return ['phrase.defending']; },
      text: 'car ahead defending'
    },
    {
      id: 'traffic.slipstream', priority: PRIORITY.traffic, cooldownMs: 40000, mode: 'driver',
      trigger: function (c, m) {
        if (c.raceTime < 25) return false;
        var on = c.state === 'racing' && c.draft === 'slipstream';
        if (!on) { m.fired = false; m.since = null; return false; }
        if (m.fired) return false;
        if (m.since === null || m.since === undefined) m.since = c.now;
        if (c.now - m.since < 2500) return false;
        m.fired = true; return true;
      },
      hold: function (c) { return c.draft === 'slipstream'; },
      say: function () { return ['phrase.slipstream']; },
      text: 'you have a run'
    },

    /* ---- Nordschleife Landmarks & 1-Lap Coaching ----------------------- */
    {
      id: 'pace.sprintFinal', priority: 65, cooldownMs: 30000,
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.laps !== 1 || c.raceTime < 7 || c.raceTime > 16) return false;
        if (m.fired) return false;
        m.fired = true; return true;
      },
      say: function () { return [pickVariant(['phrase.finalLap', 'phrase.finalLapV2', 'phrase.finalLapV3'])]; },
      text: 'sprint 1-lap push'
    },
    /* ---- Authentic GT3 Pit-Wall Briefings & Battle Trends -------------- */
    {
      id: 'pitboard.lapCrossing', priority: 68, cooldownMs: 45000,
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.lap || !c.pos) return false;
        var isLapCross = (c.lap >= 2 && c.lapFrac !== null && c.lapFrac < 0.05);
        var isDottinger = (c.lapFrac !== null && c.lapFrac >= 0.84 && c.lapFrac <= 0.87);
        if (!isLapCross && !isDottinger) return false;
        var key = c.lap + '_' + (isLapCross ? 'sf' : 'dot');
        if (m.lastBrief === key) return false;
        m.lastBrief = key;
        return true;
      },
      say: function (c) {
        if (c.pos === 1) return ['phrase.pitboardP1'];
        if (c.pos === 2) return ['phrase.pitboardP2'];
        if (c.pos === 3) return ['phrase.pitboardP3'];
        var pId = 'phrase.' + 'p' + c.pos;
        return [pId];
      },
      text: 'Pit-board lap briefing'
    },
    {
      id: 'battle.gapTrend', priority: 58, cooldownMs: 35000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.pos) return false;
        if (c.interval === null && c.gapBehind === null) return false;

        // Check if catching car ahead
        if (c.pos > 1 && c.interval !== null && m.lastInterval !== undefined && m.lastInterval !== null) {
          var delta = c.interval - m.lastInterval;
          m.lastInterval = c.interval;
          if (delta <= -0.35 && c.interval <= 3.5) {
            m.mode = (c.pos === 2) ? 'catchingLeader' : 'catchingAhead';
            return true;
          }
        } else if (c.interval !== null) {
          m.lastInterval = c.interval;
        }

        // Check if under heavy attack from behind
        if (c.gapBehind !== null && m.lastGapBehind !== undefined && m.lastGapBehind !== null) {
          var deltaBehind = c.gapBehind - m.lastGapBehind;
          m.lastGapBehind = c.gapBehind;
          if (deltaBehind <= -0.35 && c.gapBehind <= 1.2) {
            m.mode = 'carBehindPushing';
            return true;
          }
        } else if (c.gapBehind !== null) {
          m.lastGapBehind = c.gapBehind;
        }
        return false;
      },
      say: function (c, m) {
        if (m && m.mode === 'catchingLeader') return ['phrase.catchingLeader'];
        if (m && m.mode === 'catchingAhead') return ['phrase.catchingCarAhead'];
        if (m && m.mode === 'carBehindPushing') return ['phrase.carBehindPushing'];
        return ['phrase.defending'];
      },
      text: 'Battle gap trend'
    },
    {
      id: 'battle.cleanAir', priority: 40, cooldownMs: 120000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.raceTime < 45) return false;
        if (m.fired) return false;
        var aheadClean = (c.pos === 1 || (c.interval !== null && c.interval >= 5.0));
        var behindClean = (c.gapBehind === null || c.gapBehind >= 4.5);
        if (aheadClean && behindClean) {
          m.fired = true;
          return true;
        }
        return false;
      },
      say: function () { return ['phrase.cleanAir']; },
      text: 'Clean air ahead and behind'
    },
    {
      id: 'telemetry.tyresHot', priority: 75, cooldownMs: 60000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.tyreTempMax === null) return false;
        if (c.tyreTempMax > 108) {
          if (m.fired) return false;
          m.fired = true; return true;
        }
        m.fired = false;
        return false;
      },
      say: function () { return ['phrase.tyresHot']; },
      text: 'Tyres overheating'
    },
    {
      id: 'telemetry.brakesHot', priority: 72, cooldownMs: 60000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.brakeTempMax === null) return false;
        if (c.brakeTempMax > 750) {
          if (m.fired) return false;
          m.fired = true; return true;
        }
        m.fired = false;
        return false;
      },
      say: function () { return ['phrase.brakesHot']; },
      text: 'Brakes overheating'
    },
    {
      id: 'telemetry.aeroDamage', priority: 78, cooldownMs: 90000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.damageWorst) return false;
        var k = c.damageWorst.key || '';
        if (/aero|splitter|bumper|hood|wing/i.test(k) && c.damageWorst.value > 0.4) {
          if (m.fired) return false;
          m.fired = true; return true;
        }
        return false;
      },
      say: function () { return ['phrase.aeroDamage']; },
      text: 'Aero damage'
    },
    {
      id: 'track.bergwerkExit', priority: 54, cooldownMs: 60000,
      trigger: function () {
        // Backseat corner coaching purged - pit wall focuses strictly on racecraft and competitor deltas
        return false;
      },
      say: function (c, m) {
        return [m && m.exitGood ? 'phrase.bergwerkExitGood' : 'phrase.bergwerkExitBad'];
      },
      text: 'Bergwerk exit drive'
    },
    {
      id: 'pace.sectorDelta', priority: 55, cooldownMs: 30000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.lapFrac === null) return false;
        if (!m.sectors) m.sectors = {};
        if (c.lapFrac >= 0.245 && c.lapFrac <= 0.275 && !m.sectors[c.lap + '_s1']) {
          m.sectors[c.lap + '_s1'] = true;
          if (c.lastLap !== null && c.bestLap !== null && c.lastLap <= c.bestLap + 0.5) {
            m.type = 's1Fast'; return true;
          } else if (c.lastLap !== null && c.bestLap !== null && c.lastLap > c.bestLap + 1.2) {
            m.type = 's1Slow'; return true;
          }
        }
        if (c.lapFrac >= 0.545 && c.lapFrac <= 0.575 && !m.sectors[c.lap + '_s2']) {
          m.sectors[c.lap + '_s2'] = true;
          if (c.pos && c.pos <= 2) {
            m.type = 's2Purple'; return true;
          } else if (c.lastLap !== null && c.bestLap !== null && c.lastLap <= c.bestLap + 0.5) {
            m.type = 's2Fast'; return true;
          }
        }
        if (c.lapFrac >= 0.845 && c.lapFrac <= 0.875 && !m.sectors[c.lap + '_s3']) {
          m.sectors[c.lap + '_s3'] = true;
          if (c.pos === 1) {
            m.type = 's3Purple'; return true;
          } else {
            m.type = 's3Fast'; return true;
          }
        }
        return false;
      },
      say: function (c, m) {
        if (m && (m.type === 'purple' || m.type === 's1Purple')) return [pickVariant(['cc4.sector.s1Purple.1', 'cc4.sector.s1Purple.2', 'cc4.sector.s1Purple.3'])];
        if (m && m.type === 's2Purple') return [pickVariant(['cc4.sector.s2Purple.1', 'cc4.sector.s2Purple.2', 'cc4.sector.s2Purple.3'])];
        if (m && m.type === 's3Purple') return [pickVariant(['cc4.sector.s3Purple.1', 'cc4.sector.s3Purple.2', 'cc4.sector.s3Purple.3'])];
        if (m && (m.type === 'up' || m.type === 's1Fast')) return [pickVariant(['cc4.sector.s1Fast.1', 'cc4.sector.s1Fast.2', 'cc4.sector.s1Fast.3'])];
        if (m && m.type === 's2Fast') return [pickVariant(['cc4.sector.s2Fast.1', 'cc4.sector.s2Fast.2', 'cc4.sector.s2Fast.3'])];
        if (m && m.type === 's3Fast') return [pickVariant(['cc4.sector.s3Fast.1', 'cc4.sector.s3Fast.2', 'cc4.sector.s3Fast.3'])];
        if (m && (m.type === 'lost' || m.type === 's1Slow')) return [pickVariant(['cc4.sector.s1Slow.1', 'cc4.sector.s1Slow.2', 'cc4.sector.s1Slow.3'])];
        if (m && m.type === 's2Slow') return [pickVariant(['cc4.sector.s2Slow.1', 'cc4.sector.s2Slow.2', 'cc4.sector.s2Slow.3'])];
        return [pickVariant(['cc4.sector.s1Fast.1', 'cc4.sector.s2Fast.1'])];
      },
      text: 'Sector delta (CC4)'
    },
    {
      id: 'strategy.fuelMargin', priority: PRIORITY.strategy, cooldownMs: 90000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.fuelPct === null || !c.laps || !c.lap || c.lap < 2) return false;
        if (m.fired) return false;
        if (c.lap >= Math.ceil(c.laps * 0.5)) {
          var lapsRemaining = c.laps - c.lap;
          var lapsOfFuel = c.fuelPct * (c.laps / Math.max(0.1, (1 - c.fuelPct)));
          var margin = lapsOfFuel - lapsRemaining;
          m.short = (margin < -0.2);
          m.fired = true;
          return true;
        }
        return false;
      },
      say: function (c, m) {
        return [(m && m.short) ? 'phrase.fuelShort' : 'phrase.fuelMargin'];
      },
      text: 'fuel burn margin'
    },
    {
      id: 'telemetry.tyreCold', priority: 66, cooldownMs: 90000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.raceTime < 8 || c.raceTime > 45) return false;
        if (c.tyreTempMax === null) return false;
        if (c.tyreTempMax < 65) {
          if (m.fired) return false;
          m.fired = true; return true;
        }
        return false;
      },
      say: function () { return ['phrase.tyreCold']; },
      text: 'cold tyres warning'
    },
    {
      id: 'battle.overtakePraise', priority: 62, cooldownMs: 25000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || !c.pos || c.raceTime < 10) return false;
        if (m.lastPos === undefined || m.lastPos === null) { m.lastPos = c.pos; return false; }
        if (c.pos < m.lastPos) {
          m.lastPos = c.pos;
          return true;
        }
        m.lastPos = c.pos;
        return false;
      },
      say: function () { return ['phrase.overtakePraise']; },
      text: 'Overtake praise'
    },

    /* ---- lap quality assessment (CC4 voice) -------------------------------- */
    {
      id: 'pace.lapQuality', priority: 44, cooldownMs: 1200, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.playerLapCount === null || c.lastLap === null) return false;
        if (m.lap === c.playerLapCount) return false;
        m.lap = c.playerLapCount;
        return true;
      },
      say: function (c) {
        var dSelf = (c.lastLap !== null && c.bestLap !== null) ? (c.lastLap - c.bestLap) : null;
        if (dSelf === null) return [pickVariant(['cc4.lap.goodLap.1', 'cc4.lap.goodLap.2', 'cc4.lap.goodLap.3'])];
        if (dSelf < 0.08) return [pickVariant(['cc4.lap.lessTenthSelf.1', 'cc4.lap.lessTenthSelf.2', 'cc4.lap.matching.1', 'cc4.lap.goodLap.1', 'cc4.lap.goodLap.2'])];
        if (dSelf < 0.4)  return [pickVariant(['cc4.lap.goodLap.1', 'cc4.lap.goodLap.2', 'cc4.lap.matching.1', 'cc4.lap.improving.1'])];
        if (dSelf < 1.0)  return [pickVariant(['cc4.lap.needTenth.1', 'cc4.lap.needTenth.2', 'cc4.lap.needSecond.1'])];
        if (dSelf < 2.5)  return [pickVariant(['cc4.lap.needSecond.1', 'cc4.lap.needSecond.2', 'cc4.lap.worsening.1'])];
        return [pickVariant(['cc4.lap.needMoreSecond.1', 'cc4.lap.needMoreSecond.2', 'cc4.lap.worsening.1'])];
      },
      text: 'lap quality assessment (CC4)'
    },

    /* ---- race start reaction (CC4 good/bad start) -------------------------- */
    {
      id: 'pace.startCall', priority: 72, cooldownMs: 300000,
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.raceTime > 22 || c.raceTime < 3) return false;
        if (m.fired) return false;
        if (m.startPos === undefined || m.startPos === null) { m.startPos = c.pos; return false; }
        if (c.raceTime < 12) return false;
        m.fired = true;
        m.goodStart = c.pos !== null && m.startPos !== null && c.pos <= m.startPos;
        return true;
      },
      say: function (c, m) {
        if (m && m.goodStart) return [pickVariant(['cc4.pos.goodStart.1', 'cc4.pos.goodStart.2', 'cc4.pos.goodStart.3'])];
        return [pickVariant(['cc4.pos.badStart.1', 'cc4.pos.badStart.2', 'cc4.pos.badStart.3'])];
      },
      text: 'race start reaction (CC4)'
    },

    /* ---- mid-race wisdom (CC4 encouragement / pressure) -------------------- */
    {
      id: 'battle.wisdom', priority: 42, cooldownMs: 90000, mode: 'driver',
      trigger: function (c, m) {
        if (c.state !== 'racing' || c.lap === null || c.laps === null) return false;
        if (c.lap < 2 || c.lap >= c.laps) return false;
        var midRace = c.lap >= Math.floor(c.laps * 0.4);
        if (!midRace || m.firedLap === c.lap) return false;
        m.firedLap = c.lap;
        m.isLeader = (c.pos === 1);
        if (c.lastLap !== null && c.bestLap !== null) {
          m.worseningCount = (c.lastLap - c.bestLap > 1.0) ? ((m.worseningCount || 0) + 1) : 0;
        }
        m.worsening = (m.worseningCount || 0) >= 2;
        return true;
      },
      hold: function (c) {
        return c.state === 'racing' && c.lap !== null && c.laps !== null && c.lap >= 2 && c.lap < c.laps;
      },
      say: function (c, m) {
        if (m && m.isLeader) return [pickVariant(['cc4.wisdom.keepItUp.1', 'cc4.wisdom.keepItUp.2', 'cc4.wisdom.keepItUp.3'])];
        if (m && m.worsening) return [pickVariant(['cc4.wisdom.mustDoBetter.1', 'cc4.wisdom.mustDoBetter.2', 'cc4.wisdom.mustDoBetter.3'])];
        return [pickVariant(['cc4.wisdom.neutral.1', 'cc4.wisdom.neutral.2', 'cc4.wisdom.neutral.3'])];
      },
      text: 'mid-race wisdom (CC4)'
    }
  ];

  /* Active catalog registry linking engine-side spotter, hazard, and recovery phrases */
  var CLIPS_CATALOG = [
    'phrase.carInside', 'phrase.carOutside', 'phrase.holdingLine', 'phrase.threeWide', 'phrase.breakTow',
    'phrase.spinRecover', 'phrase.incidentRecover',
    'phrase.hazardSchwedenkreuz', 'phrase.hazardAremberg', 'phrase.hazardAdenauerForst',
    'phrase.hazardMetzgesfeld', 'phrase.hazardWehrseifen', 'phrase.hazardBergwerk',
    'phrase.hazardSteilstrecke', 'phrase.hazardHoheAcht', 'phrase.hazardBrunnchen', 'phrase.hazardPflanzgarten',
    // CC4 spotter
    'cc4.spotter.carLeft.1', 'cc4.spotter.carLeft.2', 'cc4.spotter.carLeft.3', 'cc4.spotter.carLeft.4', 'cc4.spotter.carLeft.5',
    'cc4.spotter.carRight.1', 'cc4.spotter.carRight.2', 'cc4.spotter.carRight.3', 'cc4.spotter.carRight.4', 'cc4.spotter.carRight.5',
    'cc4.spotter.clear.1', 'cc4.spotter.clear.2', 'cc4.spotter.clear.3', 'cc4.spotter.clear.4', 'cc4.spotter.clear.5',
    'cc4.spotter.clearLeft.1', 'cc4.spotter.clearLeft.2', 'cc4.spotter.clearLeft.3', 'cc4.spotter.clearLeft.4',
    'cc4.spotter.clearRight.1', 'cc4.spotter.clearRight.2', 'cc4.spotter.clearRight.3', 'cc4.spotter.clearRight.4',
    'cc4.spotter.stillThere.1', 'cc4.spotter.stillThere.2', 'cc4.spotter.stillThere.3', 'cc4.spotter.stillThere.4', 'cc4.spotter.stillThere.5', 'cc4.spotter.stillThere.6',
    'cc4.spotter.holdYourLine.1', 'cc4.spotter.holdYourLine.2', 'cc4.spotter.holdYourLine.3', 'cc4.spotter.holdYourLine.4', 'cc4.spotter.holdYourLine.5',
    'cc4.spotter.threeWideLeft.1', 'cc4.spotter.threeWideLeft.2', 'cc4.spotter.threeWideLeft.3', 'cc4.spotter.threeWideLeft.4',
    'cc4.spotter.threeWideRight.1', 'cc4.spotter.threeWideRight.2', 'cc4.spotter.threeWideRight.3', 'cc4.spotter.threeWideRight.4',
    // CC4 lap quality
    'cc4.lap.goodLap.1', 'cc4.lap.goodLap.2', 'cc4.lap.goodLap.3', 'cc4.lap.goodLap.4',
    'cc4.lap.matching.1', 'cc4.lap.matching.2', 'cc4.lap.matching.3',
    'cc4.lap.improving.1', 'cc4.lap.improving.2', 'cc4.lap.improving.3',
    'cc4.lap.consistent.1', 'cc4.lap.consistent.2', 'cc4.lap.consistent.3',
    'cc4.lap.worsening.1', 'cc4.lap.worsening.2', 'cc4.lap.worsening.3', 'cc4.lap.worsening.4',
    'cc4.lap.needSecond.1', 'cc4.lap.needSecond.2', 'cc4.lap.needSecond.3',
    'cc4.lap.needMoreSecond.1', 'cc4.lap.needMoreSecond.2', 'cc4.lap.needMoreSecond.3',
    'cc4.lap.needTenth.1', 'cc4.lap.needTenth.2', 'cc4.lap.needTenth.3',
    'cc4.lap.lessTenthSelf.1', 'cc4.lap.lessTenthSelf.2', 'cc4.lap.lessTenthSelf.3',
    'cc4.lap.lessTenthPace.1', 'cc4.lap.lessTenthPace.2', 'cc4.lap.lessTenthPace.3',
    'cc4.lap.settingPace.1', 'cc4.lap.settingPace.2', 'cc4.lap.settingPace.3',
    // CC4 position
    'cc4.pos.goodStart.1', 'cc4.pos.goodStart.2', 'cc4.pos.goodStart.3', 'cc4.pos.goodStart.4', 'cc4.pos.goodStart.5',
    'cc4.pos.badStart.1', 'cc4.pos.badStart.2', 'cc4.pos.badStart.3', 'cc4.pos.badStart.4', 'cc4.pos.badStart.5',
    // CC4 wisdom
    'cc4.wisdom.keepItUp.1', 'cc4.wisdom.keepItUp.2', 'cc4.wisdom.keepItUp.3', 'cc4.wisdom.keepItUp.4', 'cc4.wisdom.keepItUp.5',
    'cc4.wisdom.mustDoBetter.1', 'cc4.wisdom.mustDoBetter.2', 'cc4.wisdom.mustDoBetter.3', 'cc4.wisdom.mustDoBetter.4', 'cc4.wisdom.mustDoBetter.5',
    'cc4.wisdom.neutral.1', 'cc4.wisdom.neutral.2', 'cc4.wisdom.neutral.3', 'cc4.wisdom.neutral.4', 'cc4.wisdom.neutral.5',
    // CC4 damage
    'cc4.dmg.lfPuncture.1', 'cc4.dmg.lfPuncture.2', 'cc4.dmg.lfPuncture.3',
    'cc4.dmg.lrPuncture.1', 'cc4.dmg.lrPuncture.2', 'cc4.dmg.lrPuncture.3',
    'cc4.dmg.rfPuncture.1', 'cc4.dmg.rfPuncture.2', 'cc4.dmg.rfPuncture.3',
    'cc4.dmg.rrPuncture.1', 'cc4.dmg.rrPuncture.2', 'cc4.dmg.rrPuncture.3',
    'cc4.dmg.minorAero.1', 'cc4.dmg.minorAero.2', 'cc4.dmg.minorAero.3',
    'cc4.dmg.severeAero.1', 'cc4.dmg.severeAero.2', 'cc4.dmg.severeAero.3',
    'cc4.dmg.minorSusp.1', 'cc4.dmg.minorSusp.2', 'cc4.dmg.minorSusp.3',
    'cc4.dmg.severeSusp.1', 'cc4.dmg.severeSusp.2', 'cc4.dmg.severeSusp.3',
    'cc4.dmg.bustedBrakes.1', 'cc4.dmg.bustedBrakes.2', 'cc4.dmg.bustedBrakes.3',
    'cc4.dmg.noDamage.1', 'cc4.dmg.noDamage.2', 'cc4.dmg.noDamage.3',
    // CC4 flags
    'cc4.flag.blueFlag.1', 'cc4.flag.blueFlag.2', 'cc4.flag.blueFlag.3', 'cc4.flag.blueFlag.4',
    // CC4 sectors & pace
    'cc4.sector.s1Fast.1', 'cc4.sector.s1Fast.2', 'cc4.sector.s1Fast.3',
    'cc4.sector.s1Purple.1', 'cc4.sector.s1Purple.2', 'cc4.sector.s1Purple.3',
    'cc4.sector.s1Slow.1', 'cc4.sector.s1Slow.2', 'cc4.sector.s1Slow.3',
    'cc4.sector.s2Fast.1', 'cc4.sector.s2Fast.2', 'cc4.sector.s2Fast.3',
    'cc4.sector.s2Purple.1', 'cc4.sector.s2Purple.2', 'cc4.sector.s2Purple.3',
    'cc4.sector.s2Slow.1', 'cc4.sector.s2Slow.2', 'cc4.sector.s2Slow.3',
    'cc4.sector.s3Fast.1', 'cc4.sector.s3Fast.2', 'cc4.sector.s3Fast.3',
    'cc4.sector.s3Purple.1', 'cc4.sector.s3Purple.2', 'cc4.sector.s3Purple.3',
    'cc4.sector.s3Slow.1', 'cc4.sector.s3Slow.2', 'cc4.sector.s3Slow.3',
    'cc4.sector.s12Purple.1', 'cc4.sector.s12Purple.2', 'cc4.sector.s12Purple.3',
    'cc4.sector.allPurple.1', 'cc4.sector.allPurple.2', 'cc4.sector.allPurple.3',
    'cc4.lap.paceGood.1', 'cc4.lap.paceGood.2', 'cc4.lap.paceGood.3', 'cc4.lap.paceGood.4',
    'cc4.lap.paceBad.1', 'cc4.lap.paceBad.2', 'cc4.lap.paceBad.3'
  ];

  var CALLS_BY_ID = {};
  for (var ci = 0; ci < CALLS.length; ci++) CALLS_BY_ID[CALLS[ci].id] = CALLS[ci];

  /* ---------------------------------------------------------------- context */

  function worstDamage(damage) {
    if (!damage || typeof damage !== 'object') return null;
    var best = null;
    (function walk(obj, prefix, depth) {
      if (!obj || typeof obj !== 'object' || depth > 2) return;
      for (var k in obj) {
        if (!Object.prototype.hasOwnProperty.call(obj, k)) continue;
        var v = obj[k];
        var key = prefix ? prefix + '.' + k : k;
        if (typeof v === 'number' && isFinite(v)) {
          if (/tire|tyre|wheel|engine|suspension|damage|body/i.test(key) &&
              v > 0.5 && v <= 1.001 && (!best || v > best.value)) {
            best = { key: key, value: v };
          }
        } else if (v && typeof v === 'object') {
          walk(v, key, depth + 1);
        }
      }
    })(damage, '', 0);
    return best;
  }

  function buildContext(state, electrics, damage, now) {
    var override = modeOverride();
    var c = {
      now: now || 0,
      state: 'grid',
      lap: null, laps: null, raceTime: 0, lapsRemaining: null, leaderLap: null,
      playerId: null, pos: null, interval: null, blueFlag: false,
      playerLapCount: null, lastLap: null, bestLap: null, lapIsBest: false,
      gapBehind: null,
      draft: null, fastestLap: null, statusAhead: null,
      tc: null, abs: null, map: null, speed: null,
      fuelPct: null, fuelTight: false, waterTemp: null, limiter: false,
      damageWorst: null,
      // 'auto' trusts the payload; 'driver' / 'broadcast' are explicit HUD
      // overrides and win over everything the race state says.
      modeOverride: override,
      broadcast: override === 'broadcast'
    };
    if (!state || typeof state !== 'object') return c;

    var s = state.session || {};
    var flag = state.flags && state.flags.session;
    c.state = s.state || (flag === 'cheq' ? 'finished' : 'grid');
    // `session.lap` follows the LEADER, so speaking it to a driver who is a lap
    // down says "final lap" a lap early. The player's own lap lives in their
    // standings row; `c.lap` below is re-pointed at it once the row is found,
    // and `c.leaderLap` is kept only for diagnostics.
    c.leaderLap = numOrNull(s.lap);
    c.lap = c.leaderLap;
    c.laps = numOrNull(s.laps);
    c.raceTime = numOrNull(s.sessionTime) || 0;
    c.playerId = state.playerId !== undefined ? state.playerId : null;

    var standings = state.standings || [];
    var p = null;
    for (var i = 0; i < standings.length; i++) {
      if (standings[i].id === c.playerId) { p = standings[i]; break; }
    }
    if (p) {
      c.pos = numOrNull(p.pos);
      c.interval = numOrNull(p.interval);
      c.blueFlag = !!p.blueFlag;
      c.lapFrac = numOrNull(p.lapFrac);
      // Timing for the player's own laps (the session lap above follows the leader).
      c.playerLapCount = numOrNull(p.lap);
      c.lastLap = numOrNull(p.lastLap);
      c.bestLap = numOrNull(p.bestLap);
      c.lapIsBest = c.lastLap !== null && c.bestLap !== null && Math.abs(c.lastLap - c.bestLap) <= 0.002;
    }
    if (c.playerLapCount !== null) c.lap = c.playerLapCount;

    // AI-controlled player detection, most trusted source first. The override
    // above wins; only `auto` reaches this block.
    if (override === 'auto') {
      var aiControlled = s.aiMode === true;
      if (!aiControlled && state.player && state.player.aiControlled === true) aiControlled = true;
      if (!aiControlled && p && p.aiControlled === true) aiControlled = true;
      if (!aiControlled) {
        var rows = state.vehicles || [];
        for (var v = 0; v < rows.length; v++) {
          var row = rows[v];
          if ((row.id === c.playerId || row.playerId === c.playerId) && row.aiControlled === true) {
            aiControlled = true;
            break;
          }
        }
      }
      c.broadcast = aiControlled;
    }
    if (c.laps !== null && c.lap !== null) c.lapsRemaining = Math.max(0, c.laps - c.lap);

    // The car directly behind reports its own interval to me, which is the gap behind.
    if (c.pos) {
      for (var b = 0; b < standings.length; b++) {
        if (numOrNull(standings[b].pos) === c.pos + 1) { c.gapBehind = numOrNull(standings[b].interval); break; }
      }
    }

    if (state.player && state.player.draft) c.draft = state.player.draft.state || null;
    c.fastestLap = state.fastestLap || null;

    if (c.pos) {
      var vehicles = state.vehicles || [];
      for (var j = 0; j < vehicles.length; j++) {
        if (numOrNull(vehicles[j].pos) === c.pos - 1) {
          c.statusAhead = vehicles[j].status || null;
          break;
        }
      }
    }

    if (electrics && typeof electrics === 'object') {
      c.tc = numOrNull(electrics.gt3TCLevel);
      c.abs = numOrNull(electrics.gt3ABSLevel);
      c.map = numOrNull(electrics.gt3EngineMap);
      var vol = numOrNull(electrics.fuelVolume);
      var cap = numOrNull(electrics.fuelCapacity);
      if (vol !== null && cap !== null && cap > 0) {
        c.fuelPct = Math.max(0, Math.min(1, vol / cap));
        c.fuelTight = c.fuelPct < 0.25;
      }
      c.waterTemp = numOrNull(electrics.watertemp);
      if (c.waterTemp === null) c.waterTemp = numOrNull(electrics.waterTemperature);
      var lim = electrics.gt3PitLimiter;
      c.limiter = lim === true || (numOrNull(lim) || 0) > 0;
      c.speed = numOrNull(electrics.wheelspeed) || numOrNull(electrics.airspeed);
      c.tyreTempMax = numOrNull(electrics.tyreTempMax) || numOrNull(electrics.tireTempMax);
      c.brakeTempMax = numOrNull(electrics.brakeTempMax) || numOrNull(electrics.brakeCoreTemperature);
    }

    c.damageWorst = worstDamage(damage);
    return c;
  }

  /* --------------------------------------------------------------- director */

  function queueOrder(a, b) {
    if (b.priority !== a.priority) return b.priority - a.priority;
    return a.seq - b.seq;
  }

  function Director(cfg) {
    cfg = cfg || {};
    this.cfg = {
      minSpacingMs: cfg.minSpacingMs !== undefined ? cfg.minSpacingMs : 900,
      interruptMargin: cfg.interruptMargin !== undefined ? cfg.interruptMargin : 20,
      maxPer10s: cfg.maxPer10s !== undefined ? cfg.maxPer10s : 8,
      queueTtlMs: cfg.queueTtlMs !== undefined ? cfg.queueTtlMs : 4000,
      queueMax: cfg.queueMax !== undefined ? cfg.queueMax : 12,
      mutePriority: cfg.mutePriority !== undefined ? cfg.mutePriority : PRIORITY.reliability
    };
    this.calls = cfg.calls || CALLS;
    this.queue = [];
    this.mem = {};
    this.lastAt = {};
    this.recent = [];
    this.now = 0;
    this.lastEndAt = 0;
    this.currentPriority = 0;
    this.muteUntil = 0;
    this.seq = 0;
    this.log = [];
    this.onLog = cfg.onLog || null;
    this.spokenCount = 0;
  }

  Director.prototype.logPush = function (type, data) {
    var entry = {
      t: this.now, type: type,
      id: data && data.id, priority: data && data.priority,
      text: (data && data.text) || ''
    };
    this.log.push(entry);
    if (this.log.length > 300) this.log.shift();
    if (this.onLog) { try { this.onLog(entry); } catch (e) { /* never break the tick */ } }
  };

  Director.prototype.cooldownOk = function (call) {
    if (call.priority >= PRIORITY.safety) return true;
    var last = this.lastAt[call.id];
    var cd = call.cooldownMs !== undefined ? call.cooldownMs : 5000;
    return last === undefined || this.now - last >= cd;
  };

  Director.prototype.isQueued = function (id) {
    for (var i = 0; i < this.queue.length; i++) if (this.queue[i].id === id) return true;
    return false;
  };

  Director.prototype.dropQueued = function (id) {
    var out = [];
    for (var i = 0; i < this.queue.length; i++) {
      if (this.queue[i].id !== id) out.push(this.queue[i]);
    }
    this.queue = out;
  };

  Director.prototype.enqueue = function (call, ctx) {
    var clips;
    try { clips = call.say ? call.say(ctx) : null; }
    catch (e) { this.logPush('error', { id: call.id, text: 'say: ' + e }); return; }
    if (!clips || !clips.length) return;

    this.seq++;
    this.queue.push({
      id: call.id,
      priority: call.priority,
      mode: call.mode || 'both',
      clips: clips,
      text: call.text || '',
      bornAt: this.now,
      seq: this.seq,
      hold: call.hold || null
    });
    if (this.queue.length > this.cfg.queueMax) {
      this.queue.sort(queueOrder);
      this.queue = this.queue.slice(0, this.cfg.queueMax);
    }
    this.logPush('queue', { id: call.id, text: call.text, priority: call.priority });
  };

  Director.prototype.scan = function (ctx) {
    var broadcast = !!(ctx && ctx.broadcast);
    for (var i = 0; i < this.calls.length; i++) {
      var call = this.calls[i];
      // In broadcast (player is AI-driven, pace testing) the radio is a
      // race-control feed: autonomous driver coaching never fires.
      if (broadcast && call.mode === 'driver') continue;
      var mem = this.mem[call.id] || (this.mem[call.id] = {});
      if (call.arm) {
        var rearm = false;
        try { rearm = !!call.arm(ctx, mem); }
        catch (e) { this.logPush('error', { id: call.id, text: 'arm: ' + e }); }
        if (rearm) { mem.fired = false; mem.since = null; }
      }
      var fire = false;
      try { fire = !!call.trigger(ctx, mem); }
      catch (e) { this.logPush('error', { id: call.id, text: 'trigger: ' + e }); }
      if (!fire) continue;
      if (!this.cooldownOk(call)) {
        this.logPush('cooldown', { id: call.id, text: call.text, priority: call.priority });
        continue;
      }
      if (this.isQueued(call.id)) this.dropQueued(call.id);
      this.enqueue(call, ctx);
    }
  };

  Director.prototype.prune = function (ctx) {
    var now = this.now;
    var muted = now < this.muteUntil;
    var broadcast = !!(ctx && ctx.broadcast);
    var out = [];
    for (var i = 0; i < this.queue.length; i++) {
      var u = this.queue[i];
      // A mode flip to broadcast also clears driver-only calls already queued.
      if (broadcast && u.mode === 'driver') { this.logPush('mode', u); continue; }
      if (muted && u.priority < this.cfg.mutePriority) { this.logPush('mute', u); continue; }
      if (u.priority < PRIORITY.safety && now - u.bornAt > this.cfg.queueTtlMs) {
        this.logPush('stale', u); continue;
      }
      if (u.hold) {
        var ok = false;
        try { ok = !!u.hold(ctx); } catch (e) { ok = false; }
        if (!ok) { this.logPush('stale', u); continue; }
      }
      out.push(u);
    }
    this.queue = out;
  };

  Director.prototype.trimRecent = function () {
    var cutoff = this.now - 10000;
    while (this.recent.length && this.recent[0] < cutoff) this.recent.shift();
  };

  Director.prototype.rateOk = function (priority) {
    if (priority >= PRIORITY.reliability) return true;
    return this.recent.length < this.cfg.maxPer10s;
  };

  Director.prototype.tick = function (ctx, speaking) {
    this.now = (ctx && ctx.now) || this.now;
    this.scan(ctx || {});
    this.prune(ctx || {});
    if (!this.queue.length) return null;

    var q = this.queue.slice().sort(queueOrder);
    var cand = q[0];
    if (!cand) return null;

    var interrupt = false;
    if (speaking) {
      // Safety always cuts in; everything else needs a clear class jump so
      // adjacent calls (pace vs traffic) do not trample each other.
      var diff = cand.priority - this.currentPriority;
      if (diff <= 0) return null;
      if (cand.priority < PRIORITY.safety && diff < this.cfg.interruptMargin) return null;
      interrupt = true;
    } else {
      if (!this.rateOk(cand.priority)) return null;
      if (this.now - this.lastEndAt < this.cfg.minSpacingMs &&
          cand.priority < PRIORITY.safety) return null;
    }

    var at = this.queue.indexOf(cand);
    if (at >= 0) this.queue.splice(at, 1);
    this.lastAt[cand.id] = this.now;
    this.recent.push(this.now);
    this.trimRecent();
    this.currentPriority = cand.priority;
    this.spokenCount++;
    this.logPush('play', cand);
    return { play: cand, interrupt: interrupt };
  };

  Director.prototype.finished = function () {
    this.lastEndAt = this.now;
    this.currentPriority = 0;
  };

  Director.prototype.mute = function (seconds) {
    var s = numOrNull(seconds);
    this.muteUntil = this.now + Math.max(1, s === null ? 20 : s) * 1000;
    this.dropBelow(this.cfg.mutePriority);
    this.logPush('mute', { text: 'coaching muted for ' + Math.round(this.muteUntil - this.now) + 'ms' });
  };

  Director.prototype.unmute = function () {
    this.muteUntil = 0;
    this.logPush('unmute', {});
  };

  Director.prototype.dropBelow = function (priority) {
    var out = [];
    for (var i = 0; i < this.queue.length; i++) {
      if (this.queue[i].priority >= priority) out.push(this.queue[i]);
    }
    this.queue = out;
  };

  Director.prototype.isMuted = function () {
    return this.now < this.muteUntil;
  };

  Director.prototype.reset = function () {
    this.queue = [];
    this.mem = {};
    this.lastAt = {};
    this.recent = [];
    this.lastEndAt = 0;
    this.currentPriority = 0;
    this.muteUntil = 0;
    this.logPush('reset', {});
  };

  /* ----------------------------------------------------------------- player */

  function makeCurve(amount) {
    var n = 1024, curve = new Float32Array(n), k = amount || 1.6;
    for (var i = 0; i < n; i++) {
      var x = (i / (n - 1)) * 2 - 1;
      curve[i] = Math.tanh(k * x) / Math.tanh(k);
    }
    return curve;
  }

  function Player(opts) {
    opts = opts || {};
    this.baseUrl = opts.baseUrl || '/ui/modules/apps/GT3CrewChief/audio/';
    this.enabled = opts.enabled !== false;
    this.manifest = null;
    this.pack = null;
    this.base = null;
    this.buffers = {};
    this.ready = false;
    this.error = null;
    this.ctx = null;
    this.chain = null;
    this.noise = null;
    this.current = null;
    this.missing = {};
    this._init();
  }

  Player.prototype._init = function () {
    var AC = root.AudioContext || root.webkitAudioContext;
    if (!AC) { this.error = 'AudioContext unavailable'; return; }
    try { this.ctx = new AC(); }
    catch (e) { this.error = 'AudioContext: ' + e; return; }

    var c = this.ctx;
    var hp = c.createBiquadFilter();
    hp.type = 'highpass'; hp.frequency.value = 320; hp.Q.value = 0.7;

    var lp = c.createBiquadFilter();
    lp.type = 'lowpass'; lp.frequency.value = 3400; lp.Q.value = 0.7;

    var shaper = c.createWaveShaper();
    shaper.curve = makeCurve(1.6);
    shaper.oversample = '2x';

    var comp = c.createDynamicsCompressor();
    comp.threshold.value = -18; comp.knee.value = 12;
    comp.ratio.value = 4; comp.attack.value = 0.003; comp.release.value = 0.15;

    var out = c.createGain();
    out.gain.value = 0.9;

    hp.connect(lp); lp.connect(shaper); shaper.connect(comp); comp.connect(out);
    out.connect(c.destination);
    this.chain = { input: hp, out: out };

    try {
      var len = Math.floor(c.sampleRate * 0.5);
      this.noise = c.createBuffer(1, len, c.sampleRate);
      var d = this.noise.getChannelData(0);
      for (var i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    } catch (e) { this.noise = null; }

    var self = this;
    this._resume = function () {
      if (self.ctx && self.ctx.state === 'suspended') {
        try { self.ctx.resume(); } catch (e) { /* ignore */ }
      }
    };
    if (root.document && root.document.addEventListener) {
      root.document.addEventListener('click', this._resume);
      root.document.addEventListener('keydown', this._resume);
      root.document.addEventListener('pointerdown', this._resume);
      root.document.addEventListener('touchstart', this._resume);
    }
  };

  Player.prototype.resume = function (cb) {
    if (this.ctx && this.ctx.state === 'suspended') {
      try {
        var p = this.ctx.resume();
        if (p && p.then) {
          p.then(function () { if (cb) cb(null); }, function (err) { if (cb) cb(err); });
          return;
        }
      } catch (e) {
        if (cb) cb(e);
        return;
      }
    }
    if (cb) cb(null);
  };

  function base64ToArrayBuffer(base64) {
    var raw = root.atob(base64);
    var len = raw.length;
    var bytes = new Uint8Array(len);
    for (var i = 0; i < len; i++) bytes[i] = raw.charCodeAt(i);
    return bytes.buffer;
  }

  Player.prototype.preloadBundle = function (clips, cb) {
    var self = this;
    var ids = Object.keys(clips);
    if (!ids.length) {
      self.ready = true;
      if (cb) cb(null, { loaded: 0, failed: 0 });
      return;
    }
    var remaining = ids.length;
    var failed = 0;
    function checkDone() {
      remaining--;
      if (remaining === 0) {
        self.ready = true;
        if (cb) cb(null, { loaded: ids.length - failed, failed: failed });
      }
    }
    for (var i = 0; i < ids.length; i++) {
      (function (cur) {
        var b64 = clips[cur];
        if (!b64) { failed++; self.missing[cur] = true; checkDone(); return; }
        try {
          var ab = base64ToArrayBuffer(b64);
          self.ctx.decodeAudioData(ab, function (buf) {
            self.buffers[cur] = buf;
            checkDone();
          }, function () {
            failed++; self.missing[cur] = true;
            checkDone();
          });
        } catch (e) {
          failed++; self.missing[cur] = true;
          checkDone();
        }
      })(ids[i]);
    }
  };

  Player.prototype.loadXhr = function (pack, cb) {
    var self = this;
    var xhr = new XMLHttpRequest();
    xhr.open('GET', this.base + '/manifest.json', true);
    xhr.onload = function () {
      if (xhr.status && xhr.status !== 200) { self.error = 'manifest HTTP ' + xhr.status; if (cb) cb(new Error(self.error)); return; }
      var m;
      try { m = JSON.parse(xhr.responseText); }
      catch (e) { self.error = 'manifest parse: ' + e; if (cb) cb(new Error(self.error)); return; }
      if (!m || !m.clips) { self.error = 'manifest has no clips'; if (cb) cb(new Error(self.error)); return; }
      self.manifest = m;
      self.preload(cb);
    };
    xhr.onerror = function () { self.error = 'manifest request failed'; if (cb) cb(new Error(self.error)); };
    try { xhr.send(); } catch (e) { self.error = 'manifest send: ' + e; if (cb) cb(new Error(self.error)); }
  };

  Player.prototype.load = function (pack, cb) {
    var self = this;
    this.pack = pack;
    this.base = this.baseUrl + pack;
    if (!this.ctx) { if (cb) cb(new Error(this.error || 'no audio context')); return; }

    // 1. If pre-bundled via voicepack.js (zero network/CORS dependencies), use it directly:
    if (root.GT3VoicePacks && root.GT3VoicePacks[pack]) {
      var bundle = root.GT3VoicePacks[pack];
      self.manifest = bundle.manifest;
      self.preloadBundle(bundle.clips, cb);
      return;
    }

    // 2. Try loading voicepack.js dynamically if running in DOM (CEF / browser)
    if (root.document && root.document.createElement) {
      var script = root.document.createElement('script');
      script.src = this.base + '/voicepack.js';
      script.onload = function () {
        if (root.GT3VoicePacks && root.GT3VoicePacks[pack]) {
          var bundle = root.GT3VoicePacks[pack];
          self.manifest = bundle.manifest;
          self.preloadBundle(bundle.clips, cb);
        } else {
          self.loadXhr(pack, cb);
        }
      };
      script.onerror = function () {
        self.loadXhr(pack, cb);
      };
      try {
        (root.document.head || root.document.body || root.document.documentElement).appendChild(script);
        return;
      } catch (e) {
        // Fall back to XHR
      }
    }

    // 3. Fall back to XHR (manifest.json + individual WAVs)
    this.loadXhr(pack, cb);
  };

  Player.prototype.preload = function (cb) {
    var self = this;
    var ids = [], id;
    for (id in this.manifest.clips) {
      if (Object.prototype.hasOwnProperty.call(this.manifest.clips, id)) ids.push(id);
    }
    var i = 0, failed = 0;
    function next() {
      if (i >= ids.length) {
        self.ready = true;
        if (cb) cb(null, { loaded: ids.length - failed, failed: failed });
        return;
      }
      var cur = ids[i++];
      self._buffer(cur, function (err) {
        if (err) { failed++; self.missing[cur] = true; }
        next();
      });
    }
    next();
  };

  Player.prototype._buffer = function (id, cb) {
    var self = this;
    if (this.buffers[id]) { if (cb) cb(null, this.buffers[id]); return; }
    var meta = this.manifest && this.manifest.clips && this.manifest.clips[id];
    if (!meta) { if (cb) cb(new Error('no clip ' + id)); return; }

    var xhr = new XMLHttpRequest();
    xhr.open('GET', this.base + '/' + meta.file, true);
    xhr.responseType = 'arraybuffer';
    xhr.onload = function () {
      if (xhr.status && xhr.status !== 200) { if (cb) cb(new Error('clip HTTP ' + xhr.status)); return; }
      var ab = xhr.response;
      if (!ab || !ab.byteLength) { if (cb) cb(new Error('empty clip ' + id)); return; }
      try {
        self.ctx.decodeAudioData(ab, function (buf) {
          self.buffers[id] = buf;
          if (cb) cb(null, buf);
        }, function (e) { if (cb) cb(e || new Error('decode ' + id)); });
      } catch (e) { if (cb) cb(e); }
    };
    xhr.onerror = function () { if (cb) cb(new Error('clip request failed ' + id)); };
    try { xhr.send(); } catch (e) { if (cb) cb(e); }
  };

  Player.prototype._squelch = function (at, level) {
    if (!this.noise || !this.ctx) return;
    try {
      var s = this.ctx.createBufferSource();
      s.buffer = this.noise;
      var g = this.ctx.createGain();
      g.gain.value = level || 0.08;
      s.connect(g); g.connect(this.chain.input);
      s.start(at, 0, 0.035);
    } catch (e) { /* squelch is cosmetic */ }
  };

  Player.prototype.play = function (u) {
    if (!this.enabled || !this.ctx || !u) return 0;
    var c = this.ctx;
    if (c.state === 'suspended') this._resume();

    var clips = [];
    for (var i = 0; i < u.clips.length; i++) {
      var b = this.buffers[u.clips[i]];
      if (b) clips.push(b);
    }
    if (!clips.length) return 0;

    var t = c.currentTime + 0.02;
    var gain = c.createGain();
    gain.gain.value = 1;
    gain.connect(this.chain.input);

    var sources = [];
    this._squelch(t, 0.08);
    for (var j = 0; j < clips.length; j++) {
      var s = c.createBufferSource();
      s.buffer = clips[j];
      s.connect(gain);
      s.start(t);
      t += clips[j].duration + 0.02;
      sources.push(s);
    }
    this._squelch(t, 0.08);

    var endAt = t + 0.06;
    this.current = { gain: gain, sources: sources, endAt: endAt };
    if (sources.length) {
      sources[sources.length - 1].onended = function () {
        try { gain.disconnect(); } catch (e) { /* ignore */ }
      };
    }
    return Math.max(0, (endAt - c.currentTime) * 1000);
  };

  Player.prototype.stop = function (fadeMs) {
    if (!this.ctx || !this.current) return;
    var c = this.ctx, cur = this.current, now = c.currentTime;
    var f = Math.max(0.01, (fadeMs || 60) / 1000);
    try {
      cur.gain.gain.cancelScheduledValues(now);
      cur.gain.gain.setValueAtTime(cur.gain.gain.value, now);
      cur.gain.gain.linearRampToValueAtTime(0, now + f);
    } catch (e) { /* ignore */ }
    for (var i = 0; i < cur.sources.length; i++) {
      try { cur.sources[i].stop(now + f + 0.01); } catch (e) { /* already stopped */ }
    }
    this.current = null;
  };

  Player.prototype.isSpeaking = function () {
    return !!(this.current && this.ctx && this.ctx.currentTime < this.current.endAt);
  };

  Player.prototype.setEnabled = function (on) { this.enabled = !!on; };

  Player.prototype.dispose = function () {
    this.stop(0);
    if (root.document && root.document.removeEventListener && this._resume) {
      root.document.removeEventListener('click', this._resume);
      root.document.removeEventListener('keydown', this._resume);
    }
    try { if (this.ctx) this.ctx.close(); } catch (e) { /* ignore */ }
    this.ctx = null; this.chain = null;
  };

  /* ------------------------------------------------- intercom player (in-game)
   *
   * BeamNG's CEF has no audio output. No file in the game's own ui/ tree uses
   * AudioContext or new Audio(); BeamNG plays its UI sounds from Lua through
   * Engine.Audio. A WebAudio player here therefore schedules, decodes and
   * reports "running" while producing no sound at all.
   *
   * The rally co-driver does exactly what we need and it is the reference
   * implementation: hand the file to the intercom channel.
   *     Engine.Audio.intercomPlayPacenote({ filename = path })
   *
   * This player keeps the Player interface (load/play/stop/isSpeaking) so the
   * director, phrasebook and tick loop are untouched, but it speaks through
   * lua/ge/extensions/gt3CrewChief.lua instead of the CEF audio graph.
   */

  var INTERCOM_GAP_MS = 70;
  var INTERCOM_DEFAULT_CLIP_MS = 1100;

  function IntercomPlayer(opts) {
    opts = opts || {};
    this.baseUrl = opts.baseUrl || '/ui/modules/apps/GT3CrewChief/audio/';
    this.enabled = opts.enabled !== false;
    this.manifest = null;
    this.pack = null;
    this.base = null;
    this.buffers = {};          // unused, kept because diagnostics/tests read it
    this.ready = false;
    this.error = null;
    this.ctx = null;            // no AudioContext in this mode
    this.mode = 'intercom';
    this.current = null;
    this._endAt = 0;
    this._luaMissing = false;
  }

  IntercomPlayer.prototype._lua = function (code) {
    var api = root.bngApi;
    if (!api || !api.engineLua) { this._luaMissing = true; return false; }
    try { api.engineLua(code); return true; }
    catch (e) { this._luaMissing = true; return false; }
  };

  /* Make sure the engine extension exists before the first call. Extensions are
   * loaded on demand, so a fresh session has nothing registered until this runs. */
  IntercomPlayer.prototype._ensureExt = function () {
    return this._lua("if extensions.gt3CrewChief then extensions.reload('gt3CrewChief') else extensions.load('gt3CrewChief') end");
  };

  IntercomPlayer.prototype.load = function (pack, cb) {
    var self = this;
    this.pack = pack;
    this.base = this.baseUrl + pack;
    this._ensureExt();

    var done = function (err) {
      // Never leave the director gated on a failed metadata fetch: the engine
      // resolves clips by filename convention if the manifest is unavailable.
      self.ready = true;
      if (cb) cb(err || null, { loaded: self.count(), failed: 0, mode: 'intercom' });
    };

    var xhr = new XMLHttpRequest();
    xhr.open('GET', this.base + '/manifest.json', true);
    xhr.onload = function () {
      if (xhr.status && xhr.status !== 200) {
        self.error = 'manifest HTTP ' + xhr.status;
        done(new Error(self.error));
        return;
      }
      try { self.manifest = JSON.parse(xhr.responseText); }
      catch (e) { self.error = 'manifest parse: ' + e.message; done(e); return; }
      if (!self.manifest || !self.manifest.clips) {
        self.error = 'manifest has no clips';
        done(new Error(self.error));
        return;
      }
      self.error = null;
      done(null);
    };
    xhr.onerror = function () {
      self.error = 'manifest request failed';
      done(new Error(self.error));
    };
    try { xhr.send(); } catch (e) { this.error = String(e); done(e); }
  };

  IntercomPlayer.prototype.count = function () {
    return this.manifest && this.manifest.clips ? Object.keys(this.manifest.clips).length : 0;
  };

  IntercomPlayer.prototype._clipMs = function (id) {
    var meta = this.manifest && this.manifest.clips && this.manifest.clips[id];
    var ms = meta && meta.ms;
    return (typeof ms === 'number' && ms > 0) ? ms : INTERCOM_DEFAULT_CLIP_MS;
  };

  /* Returns the transmission length in ms, matching Player.play's contract. */
  IntercomPlayer.prototype.play = function (u) {
    if (!this.enabled || !u || !u.clips || !u.clips.length) return 0;

    var ms = 0;
    var ids = [];
    for (var i = 0; i < u.clips.length; i++) {
      var id = u.clips[i];
      if (!id) continue;
      ids.push(id);
      ms += this._clipMs(id) + INTERCOM_GAP_MS;
    }
    if (!ids.length) return 0;

    var csv = ids.join(',');
    // Priority only joins the call when the caller supplied one, so direct
    // console commands and older callers keep the exact 2-argument shape.
    var args = ', ' + INTERCOM_GAP_MS;
    if (typeof u.priority === 'number' && isFinite(u.priority)) {
      args += ', ' + u.priority;
      if (u.bypassGate === true) args += ', true';
    }
    this._ensureExt();
    this._lua("if extensions.gt3CrewChief then extensions.gt3CrewChief.play('" + csv + "'" + args + ") end");

    this.current = { clips: ids };
    this._endAt = Date.now() + ms;
    return ms;
  };

  IntercomPlayer.prototype.resume = function (cb) { if (cb) cb(null); };

  IntercomPlayer.prototype.isSpeaking = function () {
    return !!this.current && Date.now() < this._endAt;
  };

  IntercomPlayer.prototype.stop = function () {
    this.current = null;
    this._endAt = 0;
    this._lua("if extensions.gt3CrewChief then extensions.gt3CrewChief.stop() end");
  };

  IntercomPlayer.prototype.setEnabled = function (on) {
    this.enabled = !!on;
    if (!this.enabled) this.stop();
  };

  IntercomPlayer.prototype.dispose = function () {
    this.stop();
    this.current = null;
  };

  /* Pick the playback path that can actually be heard. In game that is always
   * the engine intercom; in the browser harness there is no bngApi, so the
   * WebAudio player is used and the whole suite stays testable offline. */
  function createPlayer(opts) {
    var api = root.bngApi;
    if (api && api.engineLua) return new IntercomPlayer(opts);
    return new Player(opts);
  }

  /* -------------------------------------------------------------- directive */

  var linkSeq = 0;

  /* Live directive instances, keyed by their link token.
   *
   * A single `GT3CrewChiefOwner` token is not enough: the layout is re-applied
   * during mission load, so instances are created and destroyed at random, and
   * if the *newest* copy happened to be the one destroyed the token became
   * null and every survivor went silent for the rest of the session - the very
   * failure the token was meant to prevent, inverted.
   *
   * Keeping the set of live tokens and electing the highest one is stable
   * under any teardown order: destroying a stale copy changes nothing, and
   * destroying the newest copy simply hands ownership to the next survivor.
   */
  function liveTokens() {
    if (!root.GT3CrewChiefTokens || typeof root.GT3CrewChiefTokens !== 'object') {
      root.GT3CrewChiefTokens = {};
    }
    return root.GT3CrewChiefTokens;
  }

  function newestLiveToken(tokens) {
    var best = 0;
    for (var key in tokens) {
      if (!Object.prototype.hasOwnProperty.call(tokens, key)) continue;
      var n = Number(key);
      if (n > best) best = n;
    }
    return best;
  }

  function registerDirective(angular) {
    angular.module('beamng.apps').directive('gt3CrewChief', ['$interval', function ($interval) {
      return {
        templateUrl: '/ui/modules/apps/GT3CrewChief/app.html',
        restrict: 'EA',
        replace: true,
        scope: true,
        link: function (scope, element) {
          // The layout can be re-applied while the mission is loading, which
          // used to leave two or three live copies of this directive behind -
          // every callout then played twice, a few milliseconds apart.
          var token = ++linkSeq;
          liveTokens()[token] = true;
          function isOwner() {
            var tokens = liveTokens();
            if (!tokens[token]) return false;      // this copy was destroyed
            return newestLiveToken(tokens) === token;
          }

          var PACK_KEY = 'gt3.crewchief.pack';
          var pack = 'crewchief_en';
          try { pack = root.localStorage.getItem(PACK_KEY) || pack; } catch (e) { /* ignore */ }

          var director = new Director({ calls: CALLS, onLog: logEntry });
          var player = createPlayer({ baseUrl: '/ui/modules/apps/GT3CrewChief/audio/' });

          var DESIGN_W = 260;
          var DESIGN_H = 68;

          var CLIP_TEXTS = {
            'phrase.green': 'Green, green, green.',
            'phrase.tyresTemp': 'Tyres at temperature.',
            'phrase.finalLap': 'Final lap. Push now.',
            'phrase.fastestLap': 'That is the fastest lap.',
            'phrase.chequered': 'Chequered flag.',
            'phrase.blueFlag': 'Blue flag. Let him through.',
            'phrase.defending': 'Car ahead is defending.',
            'phrase.slipstream': 'You have a run.',
            'phrase.engineHot': 'Water temp high.',
            'phrase.puncture': 'Puncture. Take it easy.',
            'phrase.damage': 'You have damage.',
            'phrase.lapTime': 'Lap time.',
            'phrase.yourBest': 'That is your best.',
            'phrase.fuelGood': 'Fuel is good to the end.',
            'phrase.fuelTight': 'Fuel is tight.',
            'phrase.hatzenbach': 'Hatzenbach. Smooth.',
            'phrase.flugplatz': 'Flugplatz. Flat.',
            'phrase.fuchsrohre': 'Fuchsr\u00f6hre. Commit.',
            'phrase.bergwerk': 'Bergwerk. Good exit.',
            'phrase.halfDistance': 'Halfway. Strong pace.',
            'phrase.karussell': 'Karussell. Watch banking.',
            'phrase.pflanzgarten': 'Pflanzgarten. Straight.',
            'phrase.dottinger': 'D\u00f6ttinger H\u00f6he. Full throttle.',
            'phrase.hohenrain': 'Hohenrain. Bring it home.',
            'phrase.carLeft': 'Car left.',
            'phrase.carRight': 'Car right.',
            'phrase.doorToDoor': 'Door to door.',
            'phrase.clear': 'Clear.',
            'phrase.stillThere': 'Still there.',
            'phrase.cleanPass': 'Clear. Clean pass.',
            'phrase.doorShut': 'Clear. Door is shut.',
            'phrase.oppPassed': 'He got by. Tuck in.',
            'phrase.slipstreamAttack': 'Car behind has a run.',
            'phrase.sectorPurple': 'Purple sector. Great pace.',
            'phrase.sectorUp': 'Up two tenths.',
            'phrase.sectorDown': 'Lost three tenths.',
            'phrase.sector1Up': 'Sector one green, up two tenths.',
            'phrase.sector3Up': 'Sector three purple, fastest through Kesselchen.',
            'phrase.sectorLost': 'Lost two tenths in the climb.',
            'phrase.fuelMargin': 'Fuel is safe, plus one lap margin.',
            'phrase.fuelShort': 'Fuel is tight, lift and coast into Tiergarten.',
            'phrase.tyreCold': 'Tires are cold, bring them in gradually.',
            'phrase.carInside': 'Car inside.',
            'phrase.carOutside': 'Car outside, leave room.',
            'phrase.holdingLine': 'Holding his line, stay clean.',
            'phrase.threeWide': 'Three wide! Hold the middle!',
            'phrase.breakTow': 'He is in your draft, break the tow.',
            'phrase.spinRecover': 'Good recovery, get back into rhythm.',
            'phrase.incidentRecover': 'Car is rolling, head down.',
            'phrase.overtakePraise': 'Great move! Close the door and break away.',
            'phrase.bergwerkExitGood': 'Great drive off Bergwerk.',
            'phrase.bergwerkExitBad': 'Exit speed down off Bergwerk.',
            'phrase.hazardAhead': 'Caution ahead. Incident on track.',
            'phrase.hazardFlugplatz': 'Caution! Car stopped at Flugplatz.',
            'phrase.hazardSchwedenkreuz': 'Yellow flag, incident at Schwedenkreuz.',
            'phrase.hazardAremberg': 'Caution, car stopped at Aremberg.',
            'phrase.hazardFuchsrohre': 'Yellow flag. Car spun in Fuchsr\u00f6hre.',
            'phrase.hazardAdenauerForst': 'Incident in Adenauer Forst.',
            'phrase.hazardMetzgesfeld': 'Caution at Metzgesfeld, debris on track.',
            'phrase.hazardWehrseifen': 'Yellow flag, incident at Wehrseifen.',
            'phrase.hazardBergwerk': 'Caution, stopped car at Bergwerk.',
            'phrase.hazardSteilstrecke': 'Caution, incident at Steilstrecke.',
            'phrase.hazardKarussell': 'Incident in the Karussell.',
            'phrase.hazardHoheAcht': 'Yellow flag, incident at Hohe Acht.',
            'phrase.hazardBrunnchen': 'Caution, car off at Br\u00fcnnchen.',
            'phrase.hazardPflanzgarten': 'Caution, incident in Pflanzgarten.',
            'phrase.trackClear': 'Track is clear. Push now.',
            'phrase.radioCheck': 'Loud and clear. Radio is solid.',
            'phrase.healthNominal': 'All temperatures nominal. Car intact.',
            'phrase.healthWarning': 'Watch your temps and tyre wear.',
            'phrase.p1': 'P1, leading the race.',
            'phrase.p2': 'P2, great position.',
            'phrase.p3': 'P3, on the podium.',
            'phrase.p4': 'P4, solid pace.',
            'phrase.p5': 'P5, good drive.',
            'phrase.p6': 'P6.',
            'phrase.p7': 'P7.',
            'phrase.p8': 'P8.',
            'phrase.p9': 'P9.',
            'phrase.p10': 'P10.',
            'phrase.gapAheadClose': 'Car ahead is within a second.',
            'phrase.gapAhead1to2': 'Gap ahead is one and a half seconds.',
            'phrase.gapAhead3s': 'Three seconds to the car ahead.',
            'phrase.gapAhead5s': 'Gap ahead is five seconds.',
            'phrase.gapAheadBig': 'Leader is over six seconds ahead.',
            'phrase.gapBehindClose': 'Car behind is right on your gearbox.',
            'phrase.gapBehind2s': 'Two seconds back to the car behind.',
            'phrase.lap2': 'Starting lap two. Halfway mark.',
            'phrase.lapPb': 'That is your personal best lap time.',
            'phrase.lapFastest': 'Purple lap, fastest of the race!',
            'phrase.lapSolid': 'Lap complete, consistent pace.',
            'word.lap': 'lap',
            'word.of': 'of',
            'word.position': 'position',
            'word.gap': 'gap',
            'word.ahead': 'ahead',
            'word.behind': 'behind',
            'word.tc': 'TC',
            'word.abs': 'ABS',
            'word.map': 'map',
            'word.fuel': 'fuel',
            'word.down': 'down',
            'word.to': 'to',
            'word.percent': 'percent'
          };

          function clipsToText(clips) {
            if (!clips || !clips.length) return '';
            var out = [];
            for (var i = 0; i < clips.length; i++) {
              var c = clips[i];
              if (CLIP_TEXTS[c]) {
                out.push(CLIP_TEXTS[c]);
              } else if (c.indexOf('num.') === 0) {
                var n = c.slice(4);
                if (n === 'point') out.push('.');
                else if (n === 'hundred') out.push('00');
                else out.push(n);
              } else {
                out.push(c);
              }
            }
            var s = out.join(' ').replace(/\s+\.\s+/g, '.').replace(/\s+/g, ' ').trim();
            return s.charAt(0).toUpperCase() + s.slice(1);
          }

          var hud = scope.hud = {
            feed: false,
            speaking: false,
            muted: false,
            lastText: 'RADIO STANDBY \u00B7 MONITORING CH 1',
            category: 'RADIO',
            clipsCount: 89,
            channelLabel: 'PACENOTE BUS',
            mode: modeLabel(modeOverride()),
            broadcast: modeOverride() === 'broadcast',
            frame: {}
          };

          /* ---- driving mode --------------------------------------------
           * The Lua extension needs one hint per effective mode change so its
           * autonomous chatter follows the HUD override. Sent from the tick
           * (where the payload has been read) and once after load. */
          var lastModeSent = null;
          function syncDrivingMode(mode, force) {
            mode = mode === 'broadcast' ? 'broadcast' : 'driver';
            if (!force && mode === lastModeSent) return;
            lastModeSent = mode;
            if (root.bngApi && root.bngApi.engineLua) {
              try {
                root.bngApi.engineLua("if extensions.gt3CrewChief and extensions.gt3CrewChief.setDrivingMode then extensions.gt3CrewChief.setDrivingMode('" + mode + "') end");
              } catch (e) { /* engine bridge unavailable */ }
            }
          }

          function refreshModeState(ctx) {
            var override = normalizeMode(ctx ? ctx.modeOverride : modeOverride());
            var broadcast = ctx ? !!ctx.broadcast : override === 'broadcast';
            hud.mode = modeLabel(override);
            hud.broadcast = broadcast;
            syncDrivingMode(broadcast ? 'broadcast' : 'driver');
          }

          function updateFrame() {
            var el = element && element[0];
            var h = (el && el.clientHeight) || DESIGN_H;
            var w = (el && el.clientWidth) || DESIGN_W;
            var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
            hud.frame = { width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')' };
          }
          updateFrame();
          if (root.addEventListener) {
            var onResize = function () { if (scope.$evalAsync) scope.$evalAsync(updateFrame); };
            root.addEventListener('resize', onResize);
            scope.$on('$destroy', function () { if (root.removeEventListener) root.removeEventListener('resize', onResize); });
          }

          scope.toggleMute = function () {
            if (director.isMuted()) {
              director.unmute();
              hud.muted = false;
              hud.lastText = 'COACHING UNMUTED';
              if (root.bngApi && root.bngApi.engineLua) {
                root.bngApi.engineLua("if extensions.gt3CrewChief then extensions.gt3CrewChief.mute(0) end");
              }
            } else {
              director.mute(60);
              player.stop(60);
              speakingUntil = 0;
              hud.muted = true;
              hud.speaking = false;
              hud.lastText = 'MUTED FOR 1 MINUTE';
              if (root.bngApi && root.bngApi.engineLua) {
                root.bngApi.engineLua("if extensions.gt3CrewChief then extensions.gt3CrewChief.mute(60) end");
              }
            }
            setStatus();
          };

          /* MODE chip: auto -> driver -> broadcast. The override is persisted
           * and the next tick re-reads it into the director context. */
          scope.cycleMode = function () {
            var next = saveModeOverride(nextModeOverride(modeOverride()));
            var live = !!(API.lastContext && API.lastContext.broadcast);
            var broadcast = next === 'broadcast' ? true : (next === 'driver' ? false : live);
            hud.mode = modeLabel(next);
            hud.broadcast = broadcast;
            hud.lastText = 'RADIO MODE ' + hud.mode;
            syncDrivingMode(broadcast ? 'broadcast' : 'driver');
            setStatus();
          };

          scope.talkRadio = function () {
            if (root.bngApi && root.bngApi.engineLua) {
              root.bngApi.engineLua("if extensions.gt3CrewChief then extensions.gt3CrewChief.queryRadio('tap') end");
            }
          };

          scope.testRadio = function () {
            if (root.bngApi && root.bngApi.engineLua) {
              root.bngApi.engineLua("if not extensions.gt3CrewChief then extensions.load('gt3CrewChief') end " +
                "if extensions.gt3CrewChief and extensions.gt3CrewChief.selftest then extensions.gt3CrewChief.selftest() end");
            }
            hud.category = 'TEST';
            hud.lastText = 'Green, green, green. Radio check.';
            hud.speaking = true;
            var ms = player.play({ clips: ['phrase.green'] });
            speakingUntil = Date.now() + (ms || 1400);
            root.setTimeout(function () {
              if (scope.$evalAsync) scope.$evalAsync(function () { hud.speaking = false; });
            }, ms || 1400);
          };

          var latest = null, latestAt = 0, speakingUntil = 0, speechToken = 0;
          var linkAt = Date.now(), lastStatusAt = 0;
          var electrics = {}, damage = null;

          API.director = director;
          API.player = player;
          API.lastContext = null;
          API.audioError = null;

          function bngLog(level, msg) {
            try { console.log('[CrewChief]', level, msg); } catch (e) {}
            if (root.bngApi && root.bngApi.engineLua) {
              try {
                root.bngApi.engineLua("log('" + (level || 'I') + "', 'GT3-CrewChief', '" + String(msg).replace(/'/g, "\\'") + "')");
              } catch (e) {}
            }
          }

          function logEntry(entry) {
            if (!API.verbose) return;
            try { console.log('[CrewChief]', entry.type, entry.id || '', entry.text || ''); }
            catch (e) { /* ignore */ }
          }

          bngLog('I', 'GT3CrewChief directive linked (instance ' + token + ', mode ' + (player.mode || 'webaudio') + ')');

          function wake() {
            if (root.bngApi && root.bngApi.engineLua) {
              root.bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
                "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
            }
          }
          wake();

          player.load(pack, function (err, stats) {
            if (err) {
              API.audioError = String(err);
              // A failed manifest is not fatal in intercom mode: the engine
              // still resolves clips by filename, so log and keep going.
              bngLog('W', 'audio manifest: ' + err);
            } else {
              bngLog('I', 'audio ready: ' + (stats && stats.loaded) + ' clips (' +
                (player.mode === 'intercom' ? 'engine intercom' : 'ctx ' + (player.ctx ? player.ctx.state : 'none')) + ')');
            }
            if (root.bngApi && root.bngApi.engineLua) {
              root.bngApi.engineLua("if extensions.gt3CrewChief and extensions.gt3CrewChief.selftest then extensions.gt3CrewChief.selftest() end");
            }
            // The extension was just (re)loaded, so its mode hint starts from
            // scratch: re-send the effective mode once the player is ready.
            if (API.lastContext) {
              refreshModeState(API.lastContext);
            } else {
              var bootMode = modeOverride();
              hud.mode = modeLabel(bootMode);
              hud.broadcast = bootMode === 'broadcast';
              syncDrivingMode(bootMode === 'broadcast' ? 'broadcast' : 'driver');
            }
            setStatus();
          });

          if (root.StreamsManager && root.StreamsManager.add) {
            try { root.StreamsManager.add(['electrics']); } catch (e) { /* ignore */ }
            try { root.StreamsManager.add(['damage']); } catch (e) { /* ignore */ }
          }

          /* ---- diagnostics -------------------------------------------------
           * The app is mounted 1x1 px so it never covers the HUD. A broken
           * audio path must still be visible, so the panel is position:fixed
           * and escapes the app box; it stays hidden until asked for. */
          var panel = null;
          try { panel = element && element[0] ? element[0].querySelector('.cc-panel') : null; } catch (e) { panel = null; }
          var engineStatus = null;
          var lastTelemetryPushAt = 0;

          function setStatus() {
            if (hud) {
              hud.clipsCount = (player && player.count ? player.count() : (engineStatus && engineStatus.clips ? engineStatus.clips : 58)) || 58;
              hud.muted = director ? director.isMuted() : false;
            }
            if (!panel) return;
            var lines = [];
            lines.push('crew chief - ' + (player.mode === 'intercom' ? 'engine intercom' : 'cef webaudio'));
            lines.push('clips ' + (player.count ? player.count() : Object.keys(player.buffers || {}).length) +
              '  ready ' + (player.ready ? 'yes' : 'no') +
              '  last ' + (API.lastUtterance ? API.lastUtterance.id : '-'));
            if (engineStatus) {
              lines.push('engine ' + (engineStatus.root || 'ROOT MISSING') +
                '  queued ' + (engineStatus.queued || 0) +
                '  played ' + (engineStatus.count || 0) +
                '  dropped ' + (engineStatus.dropped || 0) +
                '  errors ' + (engineStatus.errors || 0));
              if (engineStatus.manifestError) lines.push('manifest ' + engineStatus.manifestError);
            }
            if (player.error) lines.push('error ' + player.error);
            panel.textContent = lines.join('\n');
          }

          function setDebug(on) {
            API.debug = !!on;
            if (panel) panel.style.display = API.debug ? 'block' : 'none';
            setStatus();
          }
          API.setDebug = setDebug;
          setDebug(!!root.GT3CrewChiefDebug);

          scope.$on('GT3CrewChiefStatus', function (_, st) {
            engineStatus = st || null;
            setStatus();
          });

          scope.$on('GT3RaceState', function (_, data) {
            if (!data || typeof data !== 'object') return;
            if (!latest) bngLog('I', 'Received first GT3RaceState packet');
            latest = data;
            latestAt = Date.now();
            if (player && player.resume) player.resume();
          });

          /* Streams are delivered as events. There is no global `streams`
           * object in the BeamNG UI, so relying on one silently starved every
           * electrics-driven call (TC/ABS/map, fuel, water temp). */
          scope.$on('streamsUpdate', function (_, streams) {
            if (!streams || typeof streams !== 'object') return;
            if (streams.electrics && typeof streams.electrics === 'object') electrics = streams.electrics;
            if (streams.damage) damage = streams.damage;
          });

          /* Keybind bridge: vehicles/scintilla/input_actions_gt3.json */
          scope.$on('GT3CrewChief', function (_, msg) {
            if (!msg || typeof msg !== 'object') return;
            // guihooks broadcasts to every live scope, so a duplicate directive
            // would answer the same keypress and play the line two or three times.
            if (!isOwner()) return;
            if (player && player.resume) player.resume();
            bngLog('I', 'Received command: ' + (msg.cmd || 'unknown'));
            if (msg.cmd === 'mute') {
              director.mute(msg.seconds);
              player.stop(60);
              speakingUntil = 0;
            } else if (msg.cmd === 'unmute') {
              director.unmute();
            } else if (msg.cmd === 'reset') {
              director.reset();
            } else if (msg.cmd === 'debug') {
              setDebug(!API.debug);
            } else if (msg.cmd === 'test') {
              // One audible line plus a pack self-test: the fastest way to
              // prove the radio path works after a mod update. Playback goes
              // through the same player as every other call.
              if (root.bngApi && root.bngApi.engineLua) {
                root.bngApi.engineLua("if not extensions.gt3CrewChief then extensions.load('gt3CrewChief') end " +
                  "if extensions.gt3CrewChief and extensions.gt3CrewChief.selftest then extensions.gt3CrewChief.selftest() end");
              }
              player.play({ clips: ['phrase.green', 'phrase.tyresTemp'] });
              setDebug(true);
            } else if (msg.cmd === 'status') {
              if (root.bngApi && root.bngApi.engineLua) {
                root.bngApi.engineLua("if not extensions.gt3CrewChief then extensions.load('gt3CrewChief') end; " +
                  "if extensions.gt3CrewChief and extensions.gt3CrewChief.status then extensions.gt3CrewChief.status() end");
              }
              setStatus();
            } else if (msg.cmd === 'say' && typeof msg.id === 'string') {
              player.play({ clips: [msg.id] });
            }
          });

          scope.$on('GT3RadioQueryStatus', function () {
            if (!isOwner()) return;
            var ctx = API.lastContext;
            if (ctx && ctx.pos) {
              var pId = 'phrase.' + 'p' + ctx.pos;
              var clips = [pId];
              if (ctx.pos > 1 && ctx.interval !== null && isFinite(ctx.interval) && ctx.interval > 0) {
                clips = clips.concat(['word.gap', 'word.ahead']).concat(Phrasebook.oneDecimal(ctx.interval));
              } else if (ctx.pos === 1 && ctx.gapBehind !== null && isFinite(ctx.gapBehind) && ctx.gapBehind > 0) {
                clips = clips.concat(['word.gap', 'word.behind']).concat(Phrasebook.oneDecimal(ctx.gapBehind));
              }
              player.play({ clips: clips });
            } else {
              player.play({ clips: ['phrase.radioSolid'] });
            }
          });

          scope.$on('GT3RadioQueryHealth', function () {
            if (!isOwner()) return;
            var ctx = API.lastContext;
            var hot = ctx && ctx.waterTemp !== null && ctx.waterTemp >= 104;
            var tyreHot = ctx && ctx.tyreTempMax !== null && ctx.tyreTempMax > 108;
            var brakeHot = ctx && ctx.brakeTempMax !== null && ctx.brakeTempMax > 750;
            var damaged = ctx && ctx.damageWorst && ctx.damageWorst.value > 0.45;
            if (damaged) {
              var d = ctx.damageWorst;
              var k = (d && d.key) || '';
              if (/\.FL\b|wheels?FL|tyre[sS]*FL|tire[sS]*FL/i.test(k)) player.play({ clips: [pickVariant(['cc4.dmg.lfPuncture.1', 'cc4.dmg.lfPuncture.2', 'cc4.dmg.lfPuncture.3'])] });
              else if (/\.RL\b|wheels?RL|tyre[sS]*RL|tire[sS]*RL/i.test(k)) player.play({ clips: [pickVariant(['cc4.dmg.lrPuncture.1', 'cc4.dmg.lrPuncture.2', 'cc4.dmg.lrPuncture.3'])] });
              else if (/\.FR\b|wheels?FR|tyre[sS]*FR|tire[sS]*FR/i.test(k)) player.play({ clips: [pickVariant(['cc4.dmg.rfPuncture.1', 'cc4.dmg.rfPuncture.2', 'cc4.dmg.rfPuncture.3'])] });
              else if (/\.RR\b|wheels?RR|tyre[sS]*RR|tire[sS]*RR/i.test(k)) player.play({ clips: [pickVariant(['cc4.dmg.rrPuncture.1', 'cc4.dmg.rrPuncture.2', 'cc4.dmg.rrPuncture.3'])] });
              else if (/aero|splitter|bumper|hood|wing/i.test(k)) player.play({ clips: [d.value > 0.6 ? pickVariant(['cc4.dmg.severeAero.1', 'cc4.dmg.severeAero.2']) : pickVariant(['cc4.dmg.minorAero.1', 'cc4.dmg.minorAero.2', 'cc4.dmg.minorAero.3'])] });
              else if (/suspension|susp/i.test(k)) player.play({ clips: [d.value > 0.6 ? pickVariant(['cc4.dmg.severeSusp.1', 'cc4.dmg.severeSusp.2', 'cc4.dmg.severeSusp.3']) : pickVariant(['cc4.dmg.minorSusp.1', 'cc4.dmg.minorSusp.2', 'cc4.dmg.minorSusp.3'])] });
              else if (/brake/i.test(k)) player.play({ clips: [pickVariant(['cc4.dmg.bustedBrakes.1', 'cc4.dmg.bustedBrakes.2'])] });
              else player.play({ clips: ['phrase.damage'] });
            }
            else if (tyreHot) player.play({ clips: ['phrase.tyresHot'] });
            else if (brakeHot) player.play({ clips: [pickVariant(['cc4.dmg.bustedBrakes.1', 'cc4.dmg.bustedBrakes.2'])] });
            else if (hot) player.play({ clips: ['phrase.engineHot'] });
            else player.play({ clips: [pickVariant(['cc4.dmg.noDamage.1', 'cc4.dmg.noDamage.2', 'cc4.dmg.noDamage.3'])] });
          });

          scope.$on('GT3RadioQueryPace', function () {
            if (!isOwner()) return;
            var ctx = API.lastContext;
            if (ctx && ctx.pos === 1) {
              player.play({ clips: [pickVariant(['cc4.lap.settingPace.1', 'cc4.lap.settingPace.2', 'cc4.lap.paceGood.1', 'cc4.lap.paceGood.2'])] });
            } else if (ctx && ctx.lastLap !== null && ctx.bestLap !== null) {
              var dSelf = ctx.lastLap - ctx.bestLap;
              if (dSelf < 0.1) player.play({ clips: [pickVariant(['cc4.lap.matching.1', 'cc4.lap.goodLap.1', 'cc4.lap.improving.1', 'cc4.lap.paceGood.2'])] });
              else if (dSelf < 1.0) player.play({ clips: [pickVariant(['cc4.lap.needTenth.1', 'cc4.lap.needTenth.2', 'cc4.sector.s1Fast.1'])] });
              else player.play({ clips: [pickVariant(['cc4.lap.needSecond.1', 'cc4.lap.paceBad.1'])] });
            } else {
              player.play({ clips: [pickVariant(['cc4.lap.paceGood.1', 'cc4.lap.matching.1'])] });
            }
          });

          scope.$on('GT3RadioQueryGap', function () {
            if (!isOwner()) return;
            var ctx = API.lastContext;
            if (ctx && ctx.pos === 1 && ctx.gapBehind !== null && isFinite(ctx.gapBehind) && ctx.gapBehind > 0) {
              player.play({ clips: ['phrase.p1', 'word.gap', 'word.behind'].concat(Phrasebook.oneDecimal(ctx.gapBehind)) });
            } else if (ctx && ctx.pos && ctx.interval !== null && isFinite(ctx.interval) && ctx.interval > 0) {
              player.play({ clips: [('phrase.' + 'p' + ctx.pos), 'word.gap', 'word.ahead'].concat(Phrasebook.oneDecimal(ctx.interval)) });
            } else if (ctx && ctx.pos) {
              player.play({ clips: ['phrase.' + 'p' + ctx.pos] });
            } else {
              player.play({ clips: ['phrase.radioSolid'] });
            }
          });

          scope.$on('GT3RadioQueryFuel', function () {
            if (!isOwner()) return;
            var ctx = API.lastContext;
            if (ctx && ctx.fuelPct !== null && isFinite(ctx.fuelPct)) {
              var pct = Math.round(ctx.fuelPct * 100);
              var clips = ['word.fuel'].concat(Phrasebook.num(pct)).concat(['word.percent']);
              player.play({ clips: clips });
            } else {
              player.play({ clips: ['phrase.radioSolid'] });
            }
          });

          function readStreams() {
            var s = root.streams;
            if (!s) return;
            if (s.electrics && typeof s.electrics === 'object') electrics = s.electrics;
            if (s.damage) damage = s.damage;
          }

          var timer = $interval(function () {
            // Only the newest directive instance may speak or tick. The layout
            // is re-applied during mission load, which used to leave two or
            // three live copies all playing the same callout milliseconds apart.
            if (!isOwner()) return;

            // Ownership can move to a survivor after the newest copy is torn
            // down, so re-point the debug handles at whichever instance is
            // actually driving playback.
            if (API.director !== director) {
              API.director = director;
              API.player = player;
            }

            var now = Date.now();
            readStreams();

            // Previously every call was gated on `player.ready`, so one stalled
            // decode silenced the whole app with no visible symptom. Readiness
            // now always settles; this only guards the very first moments.
            if (!player.ready && now - linkAt < 8000) return;
            if (now - latestAt > 3000) { latest = null; }

            if (now - lastStatusAt > 600) { lastStatusAt = now; setStatus(); }

            var ctx = buildContext(latest, electrics, damage, now);
            API.lastContext = ctx;

            if (root.bngApi && root.bngApi.engineLua && (now - lastTelemetryPushAt > 1000)) {
              lastTelemetryPushAt = now;
              var wT = ctx && ctx.waterTemp !== null ? ctx.waterTemp : 90;
              var tM = ctx && ctx.tyreTempMax !== null ? ctx.tyreTempMax : 85;
              var fP = ctx && ctx.fuelPct !== null ? ctx.fuelPct : 0.8;
              root.bngApi.engineLua('if extensions.gt3CrewChief and extensions.gt3CrewChief.updateTelemetry then extensions.gt3CrewChief.updateTelemetry({waterTemp=' + wT + ',tyreTempMax=' + tM + ',fuelPct=' + fP + '}) end');
            }

            var action = director.tick(ctx, now < speakingUntil);
            if (!action) {
              if (hud.speaking && now >= speakingUntil) {
                if (scope.$evalAsync) {
                  scope.$evalAsync(function () {
                    hud.speaking = false;
                    hud.muted = director.isMuted();
                  });
                }
              }
              return;
            }

            bngLog('I', 'Playing callout: ' + action.play.id + ' [' + action.play.clips.join(', ') + ']');
            if (action.interrupt) {
              player.stop(60);
              speakingUntil = 0;
            }
            var ms = player.play(action.play);
            API.lastUtterance = action.play;
            API.lastActionAt = now;
            speakingUntil = ms > 0 ? now + ms : now;

            var isSpotter = false;
            if (action.play && action.play.clips) {
              for (var sc = 0; sc < action.play.clips.length; sc++) {
                var cid = action.play.clips[sc];
                if (/carLeft|carRight|doorToDoor|stillThere|clear|cleanPass|doorShut|oppPassed|slipstreamAttack/i.test(cid)) {
                  isSpotter = true; break;
                }
              }
            }
            var spokenText = clipsToText(action.play.clips);
            if (scope.$evalAsync) {
              scope.$evalAsync(function () {
                hud.lastText = spokenText || action.play.id;
                hud.category = isSpotter ? 'SPOTTER' : ((action.play.id || 'RADIO').split('.')[0].toUpperCase());
                hud.speakerRole = isSpotter ? 'SPOTTER' : 'ENG';
                hud.speaking = true;
                hud.muted = director.isMuted();
              });
            }

            if (ms > 0) {
              // Director spacing uses the real end of the transmission. The token
              // stops a stale timer from ending a newer, interrupting call.
              speechToken++;
              var speakToken = speechToken;
              root.setTimeout(function () {
                if (speakToken === speechToken) {
                  director.finished();
                  if (scope.$evalAsync) {
                    scope.$evalAsync(function () { hud.speaking = false; });
                  }
                }
              }, ms);
            } else {
              director.finished();
              if (scope.$evalAsync) {
                scope.$evalAsync(function () { hud.speaking = false; });
              }
            }
          }, 100);

          scope.$on('$destroy', function () {
            $interval.cancel(timer);
            // De-register this copy first, then decide: a stale instance being
            // torn down must not disarm the live one, and a destroyed copy must
            // never act again even if it was the newest.
            var wasOwner = isOwner();
            var tokens = liveTokens();
            delete tokens[token];
            if (!wasOwner) return;

            // Another copy survived us: it takes over within one tick, so the
            // shared stream registration and the debug handles must stay put.
            var survivors = newestLiveToken(tokens) > 0;
            if (survivors) return;

            if (root.StreamsManager && root.StreamsManager.remove) {
              try { root.StreamsManager.remove(['electrics']); } catch (e) { /* ignore */ }
              try { root.StreamsManager.remove(['damage']); } catch (e) { /* ignore */ }
            }
            API.director = null;
            API.player = null;
            player.dispose();
          });
        }
      };
    }]);
  }

  /* ----------------------------------------------------------------- exports */

  var API = {
    version: VERSION,
    verbose: true,
    PRIORITY: PRIORITY,
    Phrasebook: Phrasebook,
    CALLS: CALLS,
    CALLS_BY_ID: CALLS_BY_ID,
    CLIPS_CATALOG: CLIPS_CATALOG,
    Director: Director,
    Player: Player,
    IntercomPlayer: IntercomPlayer,
    createPlayer: createPlayer,
    buildContext: buildContext,
    worstDamage: worstDamage,
    numOrNull: numOrNull,
    lastUtterance: null,
    lastActionAt: 0
  };

  root.GT3CrewChief = API;

  if (root.angular && root.angular.module) {
    try { registerDirective(root.angular); }
    catch (e) { if (root.console) root.console.error('[CrewChief] directive registration failed', e); }
  }

  if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : this);
