#!/usr/bin/env python3
"""
build_crewchief_cc4_bridge.py
Copy CC4 voice clips → GT3CrewChief audio pack with broadcast-radio DSP.

Usage:
  python tools/build_crewchief_cc4_bridge.py [--dry-run] [--only id1,id2,...] [--cc4-root PATH]
"""

import argparse
import csv
import glob
import json
import os
import sys

import numpy as np
import scipy.io.wavfile
import scipy.signal

# ---------------------------------------------------------------------------
SAMPLE_RATE = 44100
TARGET_RMS_DB = -18.0
PEAK_CEILING_DB = -1.0

DEFAULT_CC4_ROOT = r"C:\Users\Paul\AppData\Local\CrewChiefV4\Sounds\voice"
PACK_DIR_REL = r"ui\modules\apps\GT3CrewChief\audio\crewchief_en"

# base_id -> (cc4_subfolder, max_variants)
CC4_MAPPINGS = {
    'cc4.spotter.carLeft':        ('spotter/car_left',                        5),
    'cc4.spotter.carRight':       ('spotter/car_right',                       5),
    'cc4.spotter.clear':          ('spotter/clear',                           5),
    'cc4.spotter.clearLeft':      ('spotter/clear_left',                      4),
    'cc4.spotter.clearRight':     ('spotter/clear_right',                     4),
    'cc4.spotter.stillThere':     ('spotter/still_there',                     6),
    'cc4.spotter.holdYourLine':   ('spotter/hold_your_line',                  5),
    'cc4.spotter.threeWideLeft':  ('spotter/three_wide_on_left',              4),
    'cc4.spotter.threeWideRight': ('spotter/three_wide_on_right',             4),
    'cc4.lap.goodLap':            ('lap_times/good_lap',                      4),
    'cc4.lap.matching':           ('lap_times/matching_race_pace',            3),
    'cc4.lap.improving':          ('lap_times/improving',                     3),
    'cc4.lap.consistent':         ('lap_times/consistent',                    3),
    'cc4.lap.worsening':          ('lap_times/worsening',                     4),
    'cc4.lap.needSecond':         ('lap_times/need_to_find_a_second',         3),
    'cc4.lap.needMoreSecond':     ('lap_times/need_to_find_more_than_a_second', 3),
    'cc4.lap.needTenth':          ('lap_times/need_to_find_one_more_tenth',   3),
    'cc4.lap.lessTenthSelf':      ('lap_times/less_than_a_tenth_off_self_pace', 3),
    'cc4.lap.lessTenthPace':      ('lap_times/less_than_a_tenth_off_the_pace', 3),
    'cc4.lap.settingPace':        ('lap_times/setting_current_race_pace',     3),
    'cc4.pos.goodStart':          ('position/good_start',                     5),
    'cc4.pos.badStart':           ('position/bad_start',                      5),
    'cc4.wisdom.keepItUp':        ('pearls_of_wisdom/keep_it_up',             5),
    'cc4.wisdom.mustDoBetter':    ('pearls_of_wisdom/must_do_better',         5),
    'cc4.wisdom.neutral':         ('pearls_of_wisdom/neutral',                5),
    'cc4.dmg.lfPuncture':         ('damage_reporting/left_front_puncture',    3),
    'cc4.dmg.lrPuncture':         ('damage_reporting/left_rear_puncture',     3),
    'cc4.dmg.rfPuncture':         ('damage_reporting/right_front_puncture',   3),
    'cc4.dmg.rrPuncture':         ('damage_reporting/right_rear_puncture',    3),
    'cc4.dmg.minorAero':          ('damage_reporting/minor_aero_damage',      3),
    'cc4.dmg.severeAero':         ('damage_reporting/severe_aero_damage',     3),
    'cc4.dmg.minorSusp':          ('damage_reporting/minor_suspension_damage_general', 3),
    'cc4.dmg.severeSusp':         ('damage_reporting/severe_suspension_damage', 3),
    'cc4.dmg.bustedBrakes':       ('damage_reporting/busted_brakes',          3),
    'cc4.dmg.noDamage':           ('damage_reporting/no_damage',              3),
    'cc4.flag.blueFlag':          ('flags/blue_flag',                         4),
    'cc4.sector.s1Fast':          ('lap_times/sector1_fast',                  3),
    'cc4.sector.s1Purple':        ('lap_times/sector1_fastest',               3),
    'cc4.sector.s1Slow':          ('lap_times/sector1_two_tenths_off_pace',   3),
    'cc4.sector.s2Fast':          ('lap_times/sector2_fast',                  3),
    'cc4.sector.s2Purple':        ('lap_times/sector2_fastest',               3),
    'cc4.sector.s2Slow':          ('lap_times/sector2_two_tenths_off_pace',   3),
    'cc4.sector.s3Fast':          ('lap_times/sector3_fast',                  3),
    'cc4.sector.s3Purple':        ('lap_times/sector3_fastest',               3),
    'cc4.sector.s3Slow':          ('lap_times/sector3_two_tenths_off_pace',   3),
    'cc4.sector.s12Purple':       ('lap_times/sector1_and_2_fastest',         3),
    'cc4.sector.allPurple':       ('lap_times/sector_all_fastest',            3),
    'cc4.lap.paceGood':           ('lap_times/pace_good',                     4),
    'cc4.lap.paceBad':            ('lap_times/pace_bad',                      3),
}

# Map base_id prefix → manifest role tag
ROLE_MAP = {
    'cc4.spotter':  'spotter',
    'cc4.lap':      'pace',
    'cc4.pos':      'pace',
    'cc4.wisdom':   'traffic',
    'cc4.dmg':      'safety',
    'cc4.flag':     'safety',
    'cc4.sector':   'pace',
}


def _role(base_id):
    for prefix, role in ROLE_MAP.items():
        if base_id.startswith(prefix):
            return role
    return 'misc'


# ---------------------------------------------------------------------------
# DSP chain (identical to build_neural_crewchief.py)
# ---------------------------------------------------------------------------

def _butter_band(x, sr):
    b, a = scipy.signal.butter(2, [300 / (sr / 2), 7000 / (sr / 2)], btype='band')
    return scipy.signal.lfilter(b, a, x).astype(np.float32)


def _nasal_eq(x, sr):
    b, a = scipy.signal.iirpeak(2000 / (sr / 2), Q=0.8)
    return scipy.signal.lfilter(b, a, x).astype(np.float32)


def _presence(x, sr):
    b, a = scipy.signal.iirpeak(3500 / (sr / 2), Q=1.2)
    gain = 10 ** (3.5 / 20)
    return scipy.signal.lfilter(b * gain, a, x).astype(np.float32)


def _saturate(x):
    drive = 1.8
    x = np.tanh(x * drive) / np.tanh(np.array(drive, dtype=np.float32))
    return x.astype(np.float32)


def _compress(x, sr, threshold=-18.0, ratio=4.0, attack_ms=5.0, release_ms=80.0):
    thresh_lin = 10 ** (threshold / 20.0)
    attack  = np.exp(-1.0 / (sr * attack_ms  / 1000.0))
    release = np.exp(-1.0 / (sr * release_ms / 1000.0))
    env = 0.0
    out = np.empty_like(x)
    for i, s in enumerate(x):
        level = abs(s)
        if level > env:
            env = attack  * env + (1 - attack)  * level
        else:
            env = release * env + (1 - release) * level
        gain = 1.0
        if env > thresh_lin:
            gain = thresh_lin * (env / thresh_lin) ** (1.0 / ratio) / env
        out[i] = s * gain
    return out.astype(np.float32)


def _trim(x, sr, silence_db=-50.0):
    threshold = 10 ** (silence_db / 20.0)
    mask = np.abs(x) > threshold
    if not mask.any():
        return x
    first = int(np.argmax(mask))
    last  = int(len(mask) - 1 - np.argmax(mask[::-1]))
    pad   = int(sr * 0.015)
    return x[max(0, first - pad): min(len(x), last + pad + 1)]


def _fade(x, sr, fade_ms=8.0):
    n = int(sr * fade_ms / 1000.0)
    if len(x) < 2 * n:
        return x
    ramp = np.linspace(0.0, 1.0, n, dtype=np.float32)
    x[:n]  *= ramp
    x[-n:] *= ramp[::-1]
    return x


def _speech_rms(x):
    frames = x[:len(x) // 512 * 512].reshape(-1, 512)
    rms = np.sqrt(np.mean(frames * frames, axis=1) + 1e-12)
    voiced = rms[rms > 10.0 ** (-40.0 / 20.0)]
    if not len(voiced):
        return float(np.sqrt(np.mean(x * x) + 1e-12))
    return float(np.sqrt(np.mean(voiced * voiced)))


def process_audio(raw_samples, sample_rate=SAMPLE_RATE):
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


# ---------------------------------------------------------------------------

def load_subtitles(folder_path):
    """Return dict of filename_stem -> subtitle text from subtitles.csv."""
    csv_path = os.path.join(folder_path, 'subtitles.csv')
    result = {}
    if not os.path.isfile(csv_path):
        return result
    try:
        with open(csv_path, newline='', encoding='utf-8-sig') as f:
            reader = csv.reader(f)
            for row in reader:
                if len(row) >= 2:
                    stem = os.path.splitext(row[0].strip())[0]
                    result[stem] = row[1].strip()
    except Exception:
        pass
    return result


def wav_duration_ms(path):
    try:
        sr, data = scipy.io.wavfile.read(path)
        samples = data.shape[0]
        return int(samples / sr * 1000)
    except Exception:
        return 0


def find_source_wavs(cc4_root, subfolder, max_variants):
    """Return sorted list of non-sweary WAV paths, capped at max_variants."""
    folder = os.path.join(cc4_root, subfolder.replace('/', os.sep))
    if not os.path.isdir(folder):
        return [], folder
    wavs = sorted(glob.glob(os.path.join(folder, '*.wav')))
    wavs = [w for w in wavs if 'sweary' not in os.path.basename(w).lower()]
    return wavs[:max_variants], folder


def process_mapping(base_id, subfolder, max_variants, cc4_root, pack_dir, dry_run):
    """Process one mapping entry. Returns list of (variant_id, rel_wav_path, duration_ms, subtitle)."""
    wavs, folder = find_source_wavs(cc4_root, subfolder, max_variants)
    if not wavs:
        print(f'  SKIP {base_id}: no WAVs found in {folder}')
        return []

    subtitles = load_subtitles(folder)

    # Destination: cc4/<category>/<subcategory>/<n>.wav
    # e.g. cc4/spotter/car_left/1.wav
    # Derive dest subdir from base_id: replace dots with slashes, strip 'cc4.'
    id_parts = base_id.split('.')  # ['cc4', 'spotter', 'carLeft']
    # Map camelCase back to snake_case for dir name matching
    # Actually just use the cc4 subfolder path's last component
    dest_subdir = subfolder.replace('/', os.sep)  # e.g. spotter\car_left
    dest_folder = os.path.join(pack_dir, 'cc4', dest_subdir)

    results = []
    for i, src_path in enumerate(wavs, start=1):
        variant_id = f'{base_id}.{i}'
        dest_name = f'{i}.wav'
        dest_path = os.path.join(dest_folder, dest_name)
        rel_wav = 'cc4/' + subfolder + f'/{i}.wav'

        stem = os.path.splitext(os.path.basename(src_path))[0]
        subtitle = subtitles.get(stem, '') or subtitles.get(str(i), '') or base_id.split('.')[-1]

        if dry_run:
            print(f'  [DRY] {variant_id} <- {src_path}')
            results.append((variant_id, rel_wav, 0, subtitle))
            continue

        os.makedirs(dest_folder, exist_ok=True)
        try:
            sr, data = scipy.io.wavfile.read(src_path)
            processed = process_audio(data, sample_rate=sr)
            if sr != SAMPLE_RATE:
                # Resample to 44100
                num_samples = int(len(processed) * SAMPLE_RATE / sr)
                processed = scipy.signal.resample(processed, num_samples).astype(np.float32)
            # Write as mono float32
            scipy.io.wavfile.write(dest_path, SAMPLE_RATE,
                                   np.column_stack((processed, processed)).astype(np.float32))
            dur_ms = int(len(processed) / SAMPLE_RATE * 1000)
            print(f'  OK  {variant_id} ({dur_ms}ms)')
            results.append((variant_id, rel_wav, dur_ms, subtitle))
        except Exception as e:
            print(f'  ERR {variant_id}: {e}')

    return results


def update_manifest(pack_dir, entries, role_fn):
    """Merge new entries into manifest.json."""
    manifest_path = os.path.join(pack_dir, 'manifest.json')
    with open(manifest_path, 'r', encoding='utf-8') as f:
        manifest = json.load(f)
    clips = manifest.setdefault('clips', {})
    added = 0
    for variant_id, rel_wav, dur_ms, _subtitle in entries:
        if variant_id not in clips:
            clips[variant_id] = {
                'file': rel_wav,
                'ms': dur_ms,
                'role': role_fn(variant_id),
            }
            added += 1
        else:
            # Update ms if we have a real value
            if dur_ms > 0:
                clips[variant_id]['ms'] = dur_ms
    with open(manifest_path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)
    return added


def update_lines(pack_dir, entries):
    """Merge new entries into lines.json."""
    lines_path = os.path.join(pack_dir, 'lines.json')
    with open(lines_path, 'r', encoding='utf-8') as f:
        lines = json.load(f)
    added = 0
    for variant_id, _rel_wav, _dur_ms, subtitle in entries:
        if variant_id not in lines:
            lines[variant_id] = subtitle or variant_id
            added += 1
    with open(lines_path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(lines, f, indent=2, ensure_ascii=False)
    return added


def _role_for_variant(variant_id):
    for prefix, role in ROLE_MAP.items():
        if variant_id.startswith(prefix):
            return role
    return 'misc'


def main():
    parser = argparse.ArgumentParser(description='Bridge CC4 voice clips into GT3CrewChief pack')
    parser.add_argument('--dry-run', action='store_true', help='Print actions without writing files')
    parser.add_argument('--only', metavar='IDS', help='Comma-separated base_ids to process')
    parser.add_argument('--cc4-root', default=DEFAULT_CC4_ROOT, help='CC4 Sounds/voice root dir')
    args = parser.parse_args()

    # Resolve pack dir relative to this script's repo root
    script_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.dirname(script_dir)
    pack_dir = os.path.join(repo_root, PACK_DIR_REL)

    if not os.path.isdir(pack_dir):
        print(f'ERROR: pack dir not found: {pack_dir}')
        sys.exit(1)

    cc4_root = args.cc4_root
    if not os.path.isdir(cc4_root):
        print(f'ERROR: CC4 voice root not found: {cc4_root}')
        sys.exit(1)

    # Filter mappings if --only
    mappings = CC4_MAPPINGS
    if args.only:
        only_ids = set(args.only.split(','))
        mappings = {k: v for k, v in mappings.items() if k in only_ids}
        if not mappings:
            print('ERROR: none of the --only ids match CC4_MAPPINGS')
            sys.exit(1)

    total_entries = []
    for base_id, (subfolder, max_variants) in mappings.items():
        print(f'Processing {base_id} ...')
        entries = process_mapping(base_id, subfolder, max_variants,
                                  cc4_root, pack_dir, args.dry_run)
        total_entries.extend(entries)

    if args.dry_run:
        print(f'\n[DRY RUN] Would add {len(total_entries)} clip variants.')
        return

    if total_entries:
        m_added = update_manifest(pack_dir, total_entries, _role_for_variant)
        l_added = update_lines(pack_dir, total_entries)
        print(f'\nDone: {len(total_entries)} variants processed, {m_added} new manifest entries, {l_added} new line entries.')
    else:
        print('\nNo entries processed.')


if __name__ == '__main__':
    main()
