"""
build_neural_crewchief.py
--------------------------------------------------------------------------
Next-Gen GT3 Race-Engineer, Spotter & Race-Control Neural Voice Generator
with Microsoft Edge Neural TTS and broadcast-grade motorsport intercom DSP.

Features:
  1. 3 Distinct Roles:
     - Race Engineer: en-GB-RyanNeural (calm, analytical, authoritative)
     - Spotter: en-US-ChristopherNeural (crisp, punchy, urgent combat radar)
     - Race Control: en-GB-SoniaNeural (formal track-wide safety & flag marshal)
  2. Whole-Phrase Fluidity:
     - 100+ natural sentence combinations for gaps, positions, deltas, and queries
     - Multi-variant phrasing for zero robotic repetition
  3. Authentic Motorsport Intercom DSP Chain:
     - 260 Hz - 3600 Hz RF bandpass
     - Helmet mic nasal resonance EQ (+2.5 dB @ 750 Hz)
     - Intercom presence lift (+4.0 dB @ 2800 Hz) to cut through twin-turbo engine roar
     - Analog radio transceiver soft saturation (odd/even harmonics)
     - Speech-RMS loudness matching (-15.0 dBFS) & peak limiting (-1.0 dBFS)
     - Spatial stereo cues for spotter side calls

Usage:
  python tools/build_neural_crewchief.py
  python tools/build_neural_crewchief.py --force
  python tools/build_neural_crewchief.py --only phrase.greenV2,phrase.spotterDivebombInside
"""

import argparse
import asyncio
import json
import os
import uuid

import edge_tts
import numpy as np
import pygame
import pygame.sndarray
import scipy.io.wavfile
import scipy.signal

# --------------------------------------------------------------------------
# Voices & Roles
# --------------------------------------------------------------------------
VOICE_ENGINEER = "en-GB-RyanNeural"
VOICE_SPOTTER = "en-US-ChristopherNeural"
VOICE_MARSHAL = "en-GB-SoniaNeural"

RATE_ENGINEER = "+5%"
RATE_SPOTTER = "+12%"
RATE_MARSHAL = "+4%"

PITCH_ENGINEER = "-1Hz"
PITCH_SPOTTER = "+1Hz"
PITCH_MARSHAL = "+0Hz"

SAMPLE_RATE = 44100
TARGET_RMS_DB = -15.0
PEAK_CEILING_DB = -1.0

PACK_DIR = os.path.join(
    os.path.dirname(__file__), "..", "ui", "modules", "apps",
    "GT3CrewChief", "audio", "crewchief_en",
)
LINES_FILE = os.path.join(PACK_DIR, "lines.json")
MANIFEST_FILE = os.path.join(PACK_DIR, "manifest.json")

SPOTTER_CLIPS = {
    "phrase.carLeft",
    "phrase.carRight",
    "phrase.carInside",
    "phrase.carOutside",
    "phrase.holdingLine",
    "phrase.threeWide",
    "phrase.breakTow",
    "phrase.doorToDoor",
    "phrase.stillThere",
    "phrase.clear",
    "phrase.cleanPass",
    "phrase.doorShut",
    "phrase.oppPassed",
    "phrase.slipstreamAttack",
    "phrase.spotterDivebombInside",
    "phrase.spotterDivebombOutside",
    "phrase.spotterBumperInside",
    "phrase.spotterBumperOutside",
    "phrase.spotterClearMargin",
    "phrase.spotterClearAhead",
}

MARSHAL_CLIPS = {
    "phrase.blueFlag",
    "phrase.trackClear",
    "phrase.hazardAhead",
    "phrase.hazardFlugplatz",
    "phrase.hazardSchwedenkreuz",
    "phrase.hazardAremberg",
    "phrase.hazardFuchsrohre",
    "phrase.hazardAdenauerForst",
    "phrase.hazardMetzgesfeld",
    "phrase.hazardWehrseifen",
    "phrase.hazardBergwerk",
    "phrase.hazardSteilstrecke",
    "phrase.hazardKarussell",
    "phrase.hazardHoheAcht",
    "phrase.hazardBrunnchen",
    "phrase.hazardPflanzgarten",
}

# Master Lines Dictionary (Preserving existing IDs + Adding full-sentence combos)
LINES = {
    # Session Flags & Starts (Multi-variant)
    "phrase.green": "Green, green, green.",
    "phrase.greenV2": "Green flag, eyes forward, let's go!",
    "phrase.greenV3": "Lights out, good luck, push hard!",
    "phrase.tyresTemp": "Tyres are up to temperature.",
    "phrase.finalLap": "Final lap, push now.",
    "phrase.finalLapV2": "Last lap, bring it home!",
    "phrase.finalLapV3": "White flag, final lap, give it everything!",
    "phrase.fastestLap": "Fastest lap of the race.",
    "phrase.fastestLapV2": "Purple lap, you're the fastest car on track.",
    "phrase.fastestLapV3": "Fastest lap overall, superb pace.",
    "phrase.chequered": "Chequered flag, good drive.",
    "phrase.chequeredV2": "Chequered flag, brilliant drive mate, brought it home!",
    "phrase.chequeredV3": "That's the chequered flag, fantastic effort today.",
    "phrase.blueFlag": "Blue flag, let him through.",
    "phrase.defending": "Car ahead is defending.",
    "phrase.slipstream": "You have a run.",
    "phrase.engineHot": "Water temp high, watch cooling.",
    "phrase.puncture": "Puncture, take it easy.",
    "phrase.damage": "You have damage, check steering.",
    "phrase.fuelGood": "Fuel is good to the end.",
    "phrase.fuelTight": "Fuel is tight, lift and coast.",

    # Positions (Multi-variant for podium)
    "phrase.p1": "P1, you are leading.",
    "phrase.p1V2": "P1, great work, now control the race.",
    "phrase.p1V3": "Leader of the race, manage your tyres.",
    "phrase.p2": "P2, great position.",
    "phrase.p2V2": "P2, hunt down the leader.",
    "phrase.p2V3": "You're in P2, solid pace.",
    "phrase.p3": "P3, on the podium.",
    "phrase.p3V2": "P3, keep the pressure on.",
    "phrase.p4": "P4, solid pace.",
    "phrase.p5": "P5, good drive.",
    "phrase.p6": "P6.",
    "phrase.p7": "P7.",
    "phrase.p8": "P8.",
    "phrase.p9": "P9.",
    "phrase.p10": "P10.",

    # Full Natural Gap Deltas Ahead (No robot stitching)
    "phrase.gapAhead0Pt2": "Two tenths to the car ahead.",
    "phrase.gapAhead0Pt3": "Three tenths ahead, you're right on him.",
    "phrase.gapAhead0Pt5": "Gap ahead is half a second.",
    "phrase.gapAhead0Pt7": "Seven tenths to the car ahead.",
    "phrase.gapAhead1Pt0": "Gap ahead is one second flat.",
    "phrase.gapAhead1Pt2": "One point two seconds ahead.",
    "phrase.gapAhead1Pt5": "Gap ahead is one and a half seconds.",
    "phrase.gapAhead1Pt8": "One point eight to the car ahead.",
    "phrase.gapAhead2Pt0": "Gap ahead is two seconds.",
    "phrase.gapAhead2Pt5": "Two and a half seconds to the car ahead.",
    "phrase.gapAhead3Pt0": "Three seconds to the car ahead.",
    "phrase.gapAhead3Pt5": "Three and a half seconds ahead.",
    "phrase.gapAhead4Pt0": "Gap ahead is four seconds.",
    "phrase.gapAhead5Pt0": "Gap ahead is five seconds.",

    # Legacy & General Gap Ahead Phrases
    "phrase.gapAheadClose": "Car ahead is within a second.",
    "phrase.gapAhead1to2": "One and a half seconds ahead.",
    "phrase.gapAhead3s": "Three seconds to the car ahead.",
    "phrase.gapAhead5s": "Gap ahead is five seconds.",
    "phrase.gapAheadBig": "Leader is over six seconds ahead.",
    "phrase.catchingLeader": "Catching the leader, keep pushing.",
    "phrase.catchingCarAhead": "Closing on the car ahead.",
    "phrase.cleanAir": "Clean air, settle in.",

    # Full Natural Gap Deltas Behind (No robot stitching)
    "phrase.gapBehind0Pt2": "Car behind is right on your bumper, two tenths.",
    "phrase.gapBehind0Pt3": "Three tenths back, watch your mirrors.",
    "phrase.gapBehind0Pt5": "Car behind is half a second back.",
    "phrase.gapBehind0Pt7": "Seven tenths behind you.",
    "phrase.gapBehind1Pt0": "Car behind is one second back.",
    "phrase.gapBehind1Pt2": "One point two seconds behind.",
    "phrase.gapBehind1Pt5": "Gap behind is one and a half seconds.",
    "phrase.gapBehind2Pt0": "Two seconds back to the car behind.",
    "phrase.gapBehind2Pt5": "Two and a half seconds margin behind.",
    "phrase.gapBehind3Pt0": "Three seconds back, comfortable gap.",
    "phrase.gapBehind4Pt0": "Four seconds behind, clean air.",
    "phrase.gapBehind5Pt0": "Gap behind is over five seconds, manage the pace.",

    # Legacy & General Gap Behind Phrases
    "phrase.gapBehindClose": "Car behind is on your gearbox.",
    "phrase.gapBehind2s": "Two seconds back.",
    "phrase.carBehindPushing": "Car behind is pushing hard.",

    # Pit Board & Opponent Intel
    "phrase.pitboardP1": "P1, manage the gap.",
    "phrase.pitboardP2": "P2, chasing the leader.",
    "phrase.pitboardP3": "P3, keep pushing.",
    "phrase.intelStraightSpeed": "Faster car behind on the straight.",
    "phrase.intelGripStruggle": "Car ahead is struggling for grip.",
    "phrase.intelLeaderMistake": "Leader ran wide.",
    "phrase.intelOppDamage": "Car ahead has aero damage.",

    # Telemetry & Vehicle Dynamics Coaching
    "phrase.tyresHot": "Tyres overheating, watch the kerbs.",
    "phrase.tyresFrontHot": "Front tyres are overheating, smooth out your turn-in.",
    "phrase.tyresRearHot": "Rear tyres getting too hot, easy on the throttle.",
    "phrase.tyresOptimum": "Tyres are in the optimal window, maximum grip.",
    "phrase.tyreCold": "Tyres are cold, build them up.",
    "phrase.brakesHot": "Brakes hot, move bias rearward.",
    "phrase.brakeFade": "The brakes are fading. Manage the temperatures.",
    "phrase.brakeTempHigh": "Brake temperatures rising, manage your cooling.",
    "phrase.brakeBiasLockFront": "Front locking, move brake bias rear.",
    "phrase.brakeBiasLockRear": "Rear stepped out on entry, shift brake bias forward.",
    "phrase.aeroDamage": "Front aero damage, expect understeer.",

    # Laps & Lap Times
    "phrase.lap2": "Lap two.",
    "phrase.lapPb": "That is your personal best.",
    "phrase.lapPbV2": "Personal best, finding great rhythm.",
    "phrase.lapPbV3": "New best lap for you, keep it smooth.",
    "phrase.lapFastest": "Fastest lap of the race.",
    "phrase.lapSolid": "Lap complete, consistent pace.",
    "phrase.lapTime": "Lap time.",
    "phrase.yourBest": "That is your best.",

    # Nordschleife Corner Guides
    "phrase.hatzenbach": "Smooth through Hatzenbach.",
    "phrase.flugplatz": "Flugplatz, stay flat.",
    "phrase.fuchsrohre": "Fuchsrohre, commit.",
    "phrase.bergwerk": "Bergwerk, late apex.",
    "phrase.halfDistance": "Halfway, strong pace.",
    "phrase.karussell": "Karussell, hook the banking.",
    "phrase.pflanzgarten": "Pflanzgarten, settle the car.",
    "phrase.dottinger": "Dottinger Hohe, full throttle.",
    "phrase.hohenrain": "Hohenrain, nail the braking.",

    # Strategy & Sectors
    "phrase.fuelMargin": "Fuel is safe, one lap margin.",
    "phrase.fuelShort": "Fuel is tight, lift and coast.",
    "phrase.sector1Up": "Sector one green, two tenths up.",
    "phrase.sector3Up": "Sector three purple, great pace.",
    "phrase.sectorLost": "Lost two tenths in the climb.",
    "phrase.sectorPurple": "Purple sector, great pace.",
    "phrase.sectorUp": "Up two tenths in sector one.",
    "phrase.sectorDown": "Lost time in the mid-sector.",
    "phrase.bergwerkExitGood": "Strong exit out of Bergwerk.",
    "phrase.bergwerkExitBad": "Exit speed down off Bergwerk.",

    "phrase.yellow": "Yellow flag. Caution.",
    "phrase.backingOut": "He's backing out.",
    "phrase.commitPass": "Commit, commit, commit.",
    "word.sector": "sector",
    "phrase.vsPersonalBest": "versus your best",
    "phrase.vsLeader": "versus the leader",
    "word.faster": "faster",
    "word.slower": "slower",

    # Spotter 2.0 (Urgent combat & predictive radar)
    "phrase.carLeft": "Car left.",
    "phrase.carRight": "Car right.",
    "phrase.carInside": "Car inside.",
    "phrase.carOutside": "Car outside, leave room.",
    "phrase.holdingLine": "Holding his line, stay clean.",
    "phrase.threeWide": "Three wide, hold the middle.",
    "phrase.breakTow": "He is in your draft.",
    "phrase.doorToDoor": "Door to door, hold your line.",
    "phrase.stillThere": "Still there.",
    "phrase.clear": "Clear.",
    "phrase.cleanPass": "Clean pass, nice move.",
    "phrase.doorShut": "Door shut, you are clear.",
    "phrase.oppPassed": "He got by, stay on him.",
    "phrase.slipstreamAttack": "Car behind has a run.",
    "phrase.spotterDivebombInside": "Divebomb inside! Leave room!",
    "phrase.spotterDivebombOutside": "Divebomb outside, watch out!",
    "phrase.spotterBumperInside": "Bumper inside, nose in.",
    "phrase.spotterBumperOutside": "Bumper right, alongside.",
    "phrase.spotterClearMargin": "Clear by half a car.",
    "phrase.spotterClearAhead": "Clear ahead, shut the door.",

    # Hazards (Marshal voice)
    "phrase.hazardAhead": "Caution, slow car ahead.",
    "phrase.hazardFlugplatz": "Caution, stopped car at Flugplatz.",
    "phrase.hazardSchwedenkreuz": "Yellow flag, incident at Schwedenkreuz.",
    "phrase.hazardAremberg": "Caution, car stopped at Aremberg.",
    "phrase.hazardFuchsrohre": "Yellow flag, incident in Fuchsrohre.",
    "phrase.hazardAdenauerForst": "Incident at Adenauer Forst.",
    "phrase.hazardMetzgesfeld": "Caution at Metzgesfeld.",
    "phrase.hazardWehrseifen": "Yellow flag, incident at Wehrseifen.",
    "phrase.hazardBergwerk": "Caution, stopped car at Bergwerk.",
    "phrase.hazardSteilstrecke": "Caution, incident at Steilstrecke.",
    "phrase.hazardKarussell": "Incident in the Karussell.",
    "phrase.hazardHoheAcht": "Yellow flag, incident at Hohe Acht.",
    "phrase.hazardBrunnchen": "Caution, car off at Brunnchen.",
    "phrase.hazardPflanzgarten": "Incident in Pflanzgarten.",
    "phrase.trackClear": "Track is clear, push now.",

    # Recovery & Incidents
    "phrase.spinRecover": "Good recovery, back into rhythm.",
    "phrase.incidentRecover": "Car is rolling, head down.",
    "phrase.overtakePraise": "Great move, break away now.",

    # Radio & Health
    "phrase.radioCheck": "Loud and clear, radio is solid.",
    "phrase.radioSolid": "Loud and clear, radio is solid.",
    "phrase.radioCheck1": "Loud and clear mate, telemetry link is solid.",
    "phrase.radioCheck2": "Five by five, hearing you loud and clear.",
    "phrase.radioCheck3": "Radio check confirmed, you're five by five.",
    "phrase.healthNominal": "Temperatures nominal, car is healthy.",
    "phrase.vitalsNominal": "Temperatures nominal, car is healthy.",
    "phrase.healthWarning": "Watch tyre wear and engine temps.",
    "phrase.paceMatching": "Pace is solid, matching the leader.",
    "phrase.paceLosing": "Losing time in the climb.",

    # In-Cockpit Setup Acknowledgment
    "phrase.setupTcUp": "Rear wheelspin on exit, TC up one click.",
    "phrase.setupBrakeBiasRear": "Front locking, brake bias one click rear.",
    "phrase.setupBrakeBiasFront": "Rear stepping out, brake bias forward.",
    "phrase.ackTc": "Copy, TC adjusted.",
    "phrase.ackAbs": "Copy, ABS confirmed.",
    "phrase.ackMap": "Copy, engine map updated.",
    "phrase.ackBrakeBias": "Brake bias adjusted.",

    # Incident Diagnosis
    "phrase.diagCurbOversteer": "Too much throttle on the kerb, snap oversteer.",
    "phrase.diagRearLockup": "Rear locked on entry, too much trail brake.",
    "phrase.diagContactRear": "Contact from behind, check the steering.",
    "phrase.diagColdTires": "Tyres still cold, no rear grip on entry.",
    "phrase.diagCarriedTooMuch": "Too much speed into the apex, ran wide.",

    # Live Corner Deltas (Micro-Gains)
    "phrase.deltaSchwedenkreuzGain": "Good speed through Schwedenkreuz, two tenths gained.",
    "phrase.deltaSchwedenkreuzLoss": "Braked early for Schwedenkreuz, carry more speed.",
    "phrase.deltaWehrseifenLoss": "Braking early into Wehrseifen, go deeper.",
    "phrase.deltaExMuhleGain": "Great exit out of Ex-Muhle, two tenths gained.",
    "phrase.deltaKarussellHesitate": "Hesitated out of the Karussell, commit earlier.",
    "phrase.deltaKarussellPraise": "Perfect through the Karussell, that is how.",
    "phrase.deltaHatzenbachGain": "Good commitment through Hatzenbach, up a tenth.",
    "phrase.deltaHatzenbachLoss": "Hesitated into Hatzenbach, lost a tenth.",
    "phrase.deltaFlugplatzGain": "Carried great speed through Flugplatz, excellent.",
    "phrase.deltaFlugplatzLoss": "Early lift before Flugplatz, commit more speed.",
    "phrase.deltaFuchsrohreGain": "Flat through the Fuchsrohre, gained two tenths.",
    "phrase.deltaFuchsrohreLoss": "Lost momentum through the Fuchsrohre compression.",
    "phrase.deltaBergwerkGain": "Nailed the Bergwerk late apex, two tenths gained on the climb.",
    "phrase.deltaBergwerkLoss": "Missed the Bergwerk apex, bleeding time up the hill.",
    "phrase.deltaHohenrainGain": "Superb braking into Hohenrain chicane.",
    "phrase.deltaHohenrainLoss": "Overshot the Hohenrain entry, lost time.",

    # Interactive 2-Way Push-To-Talk Radio Queries
    "phrase.radioQueryGapP1": "You're leading the race, gap behind is one point five.",
    "phrase.radioQueryGapChasing": "P2, chasing the leader, one point two seconds ahead.",
    "phrase.radioQueryGapBattle": "Running in the pack, car ahead is within a second.",
    "phrase.radioQueryGapClear": "Clean air front and back, two seconds either way.",
    "phrase.radioQueryHealthGood": "All vitals nominal: water 90, brakes and tyres in the green.",
    "phrase.radioQueryHealthWarm": "Water temp is climbing, try to catch some clean air.",
    "phrase.radioQueryHealthDamage": "Telemetry shows aero damage and steering offset, take care.",
    "phrase.radioQueryPaceLeader": "You are setting the pace, fastest car on track.",
    "phrase.radioQueryPaceStrong": "Pace is strong, matching the leaders tenth for tenth.",
    "phrase.radioQueryPaceCatching": "You're taking three tenths a lap out of the car ahead, keep pushing.",
    "phrase.radioQueryPaceLosing": "We're losing two tenths a lap in the middle sector, focus on exits.",
    "phrase.radioQueryFuelGood": "Fuel is safe to the chequered flag, run full map.",
    "phrase.radioQueryFuelTight": "Fuel is tight, need two laps of lift and coast to make it.",

    # Word Atoms (Fallback for arbitrary compound numbers)
    "word.lap": "lap",
    "word.of": "of",
    "word.position": "position",
    "word.gap": "gap",
    "word.ahead": "ahead",
    "word.behind": "behind",
    "word.tc": "T C",
    "word.abs": "A B S",
    "word.map": "map",
    "word.fuel": "fuel",
    "word.down": "down",
    "word.to": "to",
    "word.percent": "percent",

    # Number Atoms
    "num.0": "zero",
    "num.1": "one",
    "num.2": "two",
    "num.3": "three",
    "num.4": "four",
    "num.5": "five",
    "num.6": "six",
    "num.7": "seven",
    "num.8": "eight",
    "num.9": "nine",
    "num.10": "ten",
    "num.11": "eleven",
    "num.12": "twelve",
    "num.13": "thirteen",
    "num.14": "fourteen",
    "num.15": "fifteen",
    "num.16": "sixteen",
    "num.17": "seventeen",
    "num.18": "eighteen",
    "num.19": "nineteen",
    "num.20": "twenty",
    "num.30": "thirty",
    "num.40": "forty",
    "num.50": "fifty",
    "num.60": "sixty",
    "num.70": "seventy",
    "num.80": "eighty",
    "num.90": "ninety",
    "num.hundred": "hundred",
    "num.point": "point",
}


# --------------------------------------------------------------------------
# Motorsport Intercom DSP Chain
# --------------------------------------------------------------------------

def _butter_band(x, sr, low_hz=260.0, high_hz=3600.0):
    nyq = sr * 0.5
    sos = scipy.signal.butter(
        4, [low_hz / nyq, min(0.45, high_hz / nyq)], btype="bandpass", output="sos"
    )
    return scipy.signal.sosfiltfilt(sos, x)


def _nasal_eq(x, sr, gain_db=2.5, freq=750.0, q=1.4):
    """Simulates helmet microphone acoustic proximity & nasal chamber resonance."""
    w0 = 2.0 * np.pi * freq / sr
    alpha = np.sin(w0) / (2.0 * q)
    a = 10.0 ** (gain_db / 40.0)
    b0 = 1.0 + alpha * a
    b1 = -2.0 * np.cos(w0)
    b2 = 1.0 - alpha * a
    a0 = 1.0 + alpha / a
    a1 = -2.0 * np.cos(w0)
    a2 = 1.0 - alpha / a
    return scipy.signal.lfilter(
        [b0 / a0, b1 / a0, b2 / a0], [1.0, a1 / a0, a2 / a0], x
    )


def _presence(x, sr, gain_db=4.0, freq=2800.0, q=1.2):
    """Presence lift to cut through high-RPM engine audio."""
    w0 = 2.0 * np.pi * freq / sr
    alpha = np.sin(w0) / (2.0 * q)
    a = 10.0 ** (gain_db / 40.0)
    b0 = 1.0 + alpha * a
    b1 = -2.0 * np.cos(w0)
    b2 = 1.0 - alpha * a
    a0 = 1.0 + alpha / a
    a1 = -2.0 * np.cos(w0)
    a2 = 1.0 - alpha / a
    return scipy.signal.lfilter(
        [b0 / a0, b1 / a0, b2 / a0], [1.0, a1 / a0, a2 / a0], x
    )


def _saturate(x, drive=1.6):
    """Analog radio transceiver saturation with soft even/odd harmonic warmth."""
    return np.tanh(x * drive + 0.05 * (x**2)) / (np.tanh(drive) * 0.95)


def _compress(x, sr, threshold_db=-18.0, ratio=2.8):
    win = max(1, int(sr * 0.010))
    env = np.sqrt(
        np.convolve(x * x, np.ones(win, dtype=np.float32) / win, mode="same")
    )
    th = 10.0 ** (threshold_db / 20.0)
    gain = np.ones_like(env)
    mask = env > th
    gain[mask] = (env[mask] / th) ** (1.0 / ratio - 1.0)
    smooth = max(1, int(sr * 0.008))
    gain = np.convolve(gain, np.ones(smooth, dtype=np.float32) / smooth, mode="same")
    return x * gain


def _trim(x, sr):
    peak = float(np.max(np.abs(x))) if len(x) else 0.0
    if peak <= 0.0:
        return x
    thr = max(0.005, peak * 0.02)
    idx = np.where(np.abs(x) > thr)[0]
    if not len(idx):
        return x
    lead = int(sr * 0.008)
    tail = int(sr * 0.015)
    first = max(0, int(idx[0]) - lead)
    last = min(len(x), int(idx[-1]) + tail)
    return x[first:last]


def _fade(x, sr):
    n = int(sr * 0.004)
    if len(x) <= n * 2:
        return x
    x = x.copy()
    ramp = np.sin(np.linspace(0.0, np.pi * 0.5, n, dtype=np.float32))
    x[:n] *= ramp
    x[-n:] *= ramp[::-1]
    return x


def _speech_rms(x):
    frames = x[: len(x) // 512 * 512].reshape(-1, 512)
    rms = np.sqrt(np.mean(frames * frames, axis=1) + 1e-12)
    voiced = rms[rms > 10.0 ** (-40.0 / 20.0)]
    if not len(voiced):
        return float(np.sqrt(np.mean(x * x) + 1e-12))
    return float(np.sqrt(np.mean(voiced * voiced)))


def process_audio(raw_samples, sample_rate=SAMPLE_RATE):
    """Complete broadcast motorsport intercom mastering chain."""
    x = raw_samples.astype(np.float32)
    if x.ndim > 1:
        x = x.mean(axis=1)
    if np.max(np.abs(x)) > 1.5:
        x = x / 32768.0
    x = x - float(np.mean(x))

    x = _butter_band(x, sample_rate)
    x = _nasal_eq(x, sample_rate)
    x = _presence(x, sample_rate)
    x = _saturate(x)
    x = _compress(x, sample_rate)
    x = _trim(x, sample_rate)
    x = _fade(x, sample_rate)

    rms = _speech_rms(x)
    if rms > 0:
        target = 10.0 ** (TARGET_RMS_DB / 20.0)
        x = x * (target / rms)

    ceiling = 10.0 ** (PEAK_CEILING_DB / 20.0)
    peak = float(np.max(np.abs(x))) if len(x) else 0.0
    if peak > ceiling:
        x = x * (ceiling / peak)

    return np.clip(x, -1.0, 1.0)


def create_radio_sfx():
    """Authentic PTT transmit beep & squelch release burst."""
    sr = SAMPLE_RATE
    rng = np.random.default_rng(7)

    # 18ms PTT open click
    n = int(sr * 0.018)
    t = np.linspace(0.0, 0.018, n, endpoint=False)
    click = (
        rng.normal(0.0, 0.35, n) * np.exp(-t * 240.0)
        + np.sin(2.0 * np.pi * 420.0 * t) * np.exp(-t * 260.0) * 0.55
    )
    click = click / max(1e-9, np.max(np.abs(click))) * 0.35
    scipy.io.wavfile.write(
        os.path.join(PACK_DIR, "radio_start.wav"), sr,
        np.column_stack((click, click)).astype(np.float32),
    )

    # 30ms squelch release tail
    n = int(sr * 0.030)
    t = np.linspace(0.0, 0.030, n, endpoint=False)
    tail = rng.normal(0.0, 0.25, n) * np.exp(-t * 90.0)
    tail = tail / max(1e-9, np.max(np.abs(tail))) * 0.18
    scipy.io.wavfile.write(
        os.path.join(PACK_DIR, "radio_end.wav"), sr,
        np.column_stack((tail, tail)).astype(np.float32),
    )


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------

def _duration_limit(clip_id):
    if clip_id.startswith(("phrase.diag", "phrase.setup", "phrase.delta", "phrase.radioQuery")):
        return 4200
    if clip_id.startswith("phrase.chequered"):
        return 4200
    return 2200


def _decode_mp3(path):
    sound = pygame.mixer.Sound(path)
    arr = pygame.sndarray.array(sound)
    del sound
    return arr


async def render_clip(clip_id, text, voice, rate, pitch, out_wav):
    limit = _duration_limit(clip_id)
    rate_val = int(rate.replace("%", "").replace("+", ""))
    cur_rate = rate
    audio = None
    duration_ms = 0

    for attempt_rate in range(3):
        cur_rate = f"+{rate_val}%" if rate_val >= 0 else f"{rate_val}%"
        temp_mp3 = os.path.join(
            os.path.dirname(__file__), "temp_%s.mp3" % uuid.uuid4().hex[:8]
        )
        try:
            for attempt in range(4):
                try:
                    comm = edge_tts.Communicate(text, voice, rate=cur_rate, pitch=pitch)
                    await asyncio.wait_for(comm.save(temp_mp3), timeout=15.0)
                    break
                except Exception:
                    if attempt == 3:
                        raise
                    await asyncio.sleep(0.8 * (attempt + 1))
            raw = _decode_mp3(temp_mp3)
        finally:
            try:
                if os.path.exists(temp_mp3):
                    os.remove(temp_mp3)
            except OSError:
                pass

        audio = process_audio(raw)
        duration_ms = int(round(len(audio) * 1000.0 / SAMPLE_RATE))
        if duration_ms <= limit or attempt_rate == 2:
            break
        ratio = duration_ms / (limit - 60)
        rate_val = int(round((1.0 + (ratio - 1.0) * 1.5) * (100 + rate_val) - 100))
        rate_val = min(40, max(rate_val, 15))

    if duration_ms > limit:
        print(
            "  [warn] %s is %d ms at %s; shorten the line or the radio will rush"
            % (clip_id, duration_ms, cur_rate)
        )

    # Spatial Audio: spotter left/right directional cues
    if clip_id in ("phrase.carLeft", "phrase.carInside", "phrase.spotterBumperInside"):
        left, right = audio, audio * 0.40
    elif clip_id in ("phrase.carRight", "phrase.carOutside", "phrase.spotterBumperOutside"):
        left, right = audio * 0.40, audio
    else:
        left, right = audio, audio

    stereo = np.column_stack((left, right))
    scipy.io.wavfile.write(
        out_wav, SAMPLE_RATE, (stereo * 32767.0).astype(np.int16)
    )
    return int(round(len(stereo) * 1000.0 / SAMPLE_RATE))


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true", help="re-render every clip")
    ap.add_argument("--only", default="", help="comma-separated clip ids")
    args = ap.parse_args()

    os.makedirs(PACK_DIR, exist_ok=True)
    pygame.mixer.init(frequency=SAMPLE_RATE, channels=2)
    create_radio_sfx()

    ids = list(LINES)
    if args.only:
        wanted = {x.strip() for x in args.only.split(",") if x.strip()}
        ids = [x for x in ids if x in wanted]
        if not ids:
            raise SystemExit("no matching clip ids")

    manifest_path = MANIFEST_FILE
    manifest = {"clips": {}}
    if os.path.exists(manifest_path):
        try:
            with open(manifest_path, "r", encoding="utf-8") as f:
                manifest = json.load(f)
        except Exception:
            manifest = {"clips": {}}
    manifest.setdefault("clips", {})

    total = len(ids)
    for idx, clip_id in enumerate(ids, 1):
        out_wav = os.path.join(PACK_DIR, clip_id + ".wav")
        if clip_id in SPOTTER_CLIPS:
            role = "spotter"
            voice = VOICE_SPOTTER
            rate = RATE_SPOTTER
            pitch = PITCH_SPOTTER
        elif clip_id in MARSHAL_CLIPS:
            role = "marshal"
            voice = VOICE_MARSHAL
            rate = RATE_MARSHAL
            pitch = PITCH_MARSHAL
        else:
            role = "engineer"
            voice = VOICE_ENGINEER
            rate = RATE_ENGINEER
            pitch = PITCH_ENGINEER

        if not args.force and os.path.exists(out_wav):
            try:
                _, data = scipy.io.wavfile.read(out_wav)
                ms = int(round(len(data) * 1000.0 / SAMPLE_RATE))
                manifest["clips"][clip_id] = {
                    "file": clip_id + ".wav", "ms": ms, "role": role,
                }
                print("[%d/%d] cached %s (%d ms)" % (idx, total, clip_id, ms))
                continue
            except Exception:
                pass

        ms = await render_clip(clip_id, LINES[clip_id], voice, rate, pitch, out_wav)
        manifest["clips"][clip_id] = {
            "file": clip_id + ".wav", "ms": ms, "role": role,
        }
        print(
            "[%d/%d] [%s] %s: %d ms | %s"
            % (idx, total, role.upper(), clip_id, ms, LINES[clip_id])
        )
        await asyncio.sleep(0.12)

    with open(LINES_FILE, "w", encoding="utf-8") as f:
        json.dump(LINES, f, indent=2, ensure_ascii=False)

    manifest.update({
        "pack": "crewchief_en",
        "sampleRate": SAMPLE_RATE,
        "format": "wav",
        "voice": VOICE_ENGINEER,
        "voices": {
            "engineer": VOICE_ENGINEER,
            "spotter": VOICE_SPOTTER,
            "marshal": VOICE_MARSHAL,
        },
        "rate": {
            "engineer": RATE_ENGINEER,
            "spotter": RATE_SPOTTER,
            "marshal": RATE_MARSHAL,
        },
        "pitch": {
            "engineer": PITCH_ENGINEER,
            "spotter": PITCH_SPOTTER,
            "marshal": PITCH_MARSHAL,
        },
        "dsp": {
            "highpassHz": 260,
            "lowpassHz": 3600,
            "nasalHz": 750,
            "nasalDb": 2.5,
            "presenceHz": 2800,
            "presenceDb": 4.0,
            "saturation": True,
            "compressionRatio": 2.8,
            "targetRmsDb": TARGET_RMS_DB,
            "peakCeilingDb": PEAK_CEILING_DB,
            "pttPerClip": False,
        },
    })
    # A neural rebuild must preserve the separate CC4 bridge and other installed clips.
    with open(MANIFEST_FILE, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)

    print("Wrote %s (%d clips) and %s." % (MANIFEST_FILE, len(manifest["clips"]), LINES_FILE))

    # Rebuild voicepack.js for CEF / offline embedding
    import subprocess
    js_builder = os.path.join(os.path.dirname(__file__), "build_voicepack_js.js")
    if os.path.exists(js_builder):
        try:
            subprocess.run(["node", js_builder], check=True)
        except Exception as e:
            print("Warning: failed to run build_voicepack_js.js:", e)


if __name__ == "__main__":
    asyncio.run(main())
