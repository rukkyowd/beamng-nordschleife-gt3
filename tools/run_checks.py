"""Run every offline check for the mod in one command.

Covers Lua structure, the mission/garage state machine, the HUD payload
contracts, the UI apps' JavaScript syntax, the layout stacking invariant and
the flowgraph sequence matrix. One PASS/FAIL line per check, a summary at the
end, exit code 1 if anything failed.

Usage: python tools/run_checks.py [-q]
"""
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MISSION_SCRIPT = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua'


def rel(path):
    try:
        return path.relative_to(ROOT).as_posix()
    except ValueError:
        return str(path)


def collect():
    """Build the ordered list of (name, argv) checks."""
    checks = []

    lua_files = sorted((ROOT / 'lua/ge/extensions').rglob('*.lua'))
    if MISSION_SCRIPT.is_file():
        lua_files.append(MISSION_SCRIPT)
    if lua_files:
        checks.append(('lua syntax (%d files)' % len(lua_files),
                       ['node', 'tools/check_lua_syntax.js'] + [rel(p) for p in lua_files]))

    # Glob every Python suite so the gate cannot fall behind suites added later.
    # The race_solo planner and battle suites drive the same Lua modules the AI
    # races with; they used to be outside the gate, so the battle layer could
    # regress while the gate stayed green.
    python_checks = sorted({p.name for pattern in ('test_gt3_*.py', 'test_race_solo_*.py')
                            for p in (ROOT / 'tools').glob(pattern)})
    python_checks.append('layout_check.py')
    for name in python_checks:
        path = ROOT / 'tools' / name
        if path.is_file():
            checks.append((name, [sys.executable, 'tools/' + name]))

    # A recorded lap proves which planner drove it only if the revision string
    # changed with the file, so a stale stamp fails the gate.
    checks.append(('planner revision stamp',
                   [sys.executable, 'tools/check_planner_revision.py']))

    # The corner-pass forecast's head-start arithmetic is easy to get wrong by
    # a sign, and a wrong sign turns a refusal into a dive; it runs every time.
    checks.append(('corner forecast arithmetic',
                   [sys.executable, 'tools/verify_corner_forecast.py']))

    for name in sorted(p.name for p in (ROOT / 'tools').glob('test_gt3_*.js')):
        checks.append((name, ['node', 'tools/' + name]))

    for app in sorted((ROOT / 'ui/modules/apps').glob('*/app.js')):
        checks.append(('node --check %s' % rel(app), ['node', '--check', rel(app)]))

    # A stale ?v= stamp hides changed CSS in game: the UI keeps the old copy.
    checks.append(('ui asset stamps', [sys.executable, 'tools/check_ui_stamps.py']))

    return checks


def run(name, argv):
    started = time.time()
    try:
        result = subprocess.run(argv, cwd=str(ROOT), capture_output=True, text=True,
                                timeout=600)
        code = result.returncode
        output = (result.stdout or '') + (result.stderr or '')
    except FileNotFoundError as exc:
        code, output = 127, 'missing executable: %s' % exc
    except subprocess.TimeoutExpired:
        code, output = 124, 'timed out after 600 s'
    elapsed = time.time() - started
    status = 'PASS' if code == 0 else 'FAIL'
    print('%s %-38s %5.1fs' % (status, name, elapsed))
    if code != 0:
        lines = [line for line in output.strip().splitlines() if line.strip()]
        for line in lines[-12:]:
            print('     | ' + line)
        if not lines:
            print('     | (no output, exit %d)' % code)
    return code == 0


def main():
    quiet = '-q' in sys.argv[1:]
    checks = collect()
    if not checks:
        print('FAIL no checks discovered')
        return 1
    failures = []
    for name, argv in checks:
        ok = run(name, argv)
        if not ok:
            failures.append(name)
    print('\n%d checks, %d failed' % (len(checks), len(failures)))
    if failures:
        for name in failures:
            print('  FAILED %s' % name)
        return 1
    if not quiet:
        print('  all checks passed')
    return 0


if __name__ == '__main__':
    sys.exit(main())
