#!/usr/bin/env python3
"""Fail when the solo planner changed without a revision stamp.

`raceSoloPlanner.revision` (and `attackRevision`) is what a recorded lap proves
it loaded: the capture carries the string and the harness reports it. A typed
string only proves something if it changes when the file does, so this check
stamps the planner's hash under each current revision name and fails when the
hash is not stamped under any of them.

    python tools/check_planner_revision.py           # verify (used by run_checks)
    python tools/check_planner_revision.py --stamp   # after bumping a revision
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PLANNER = ROOT / 'lua/common/gt3/raceSoloPlanner.lua'
LOCK = ROOT / 'tools/planner_revision.lock.json'
REVISION_RE = re.compile(r"^M\.(revision|attackRevision)\s*=\s*'([^']+)'", re.M)


def current_revisions(text):
    found = dict(REVISION_RE.findall(text))
    if 'revision' not in found:
        raise SystemExit("%s has no M.revision='...' line" % PLANNER.name)
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stamp', action='store_true',
                        help='record the current file hash under its revision names')
    args = parser.parse_args()

    text = PLANNER.read_text(encoding='utf-8')
    revisions = current_revisions(text)
    digest = hashlib.sha256(PLANNER.read_bytes()).hexdigest()
    lock = json.loads(LOCK.read_text(encoding='utf-8')) if LOCK.is_file() else {}

    if args.stamp:
        for name, value in revisions.items():
            lock.setdefault(name, {})[value] = digest
        LOCK.write_text(json.dumps(lock, indent=2, sort_keys=True) + '\n', encoding='utf-8')
        print('stamped %s under %s' % (
            digest[:12], ', '.join('%s=%s' % item for item in sorted(revisions.items()))))
        return 0

    known = ', '.join('%s=%s' % item for item in sorted(revisions.items()))
    if any(lock.get(name, {}).get(value) == digest for name, value in revisions.items()):
        print('ok   %s matches its revision stamp (%s)' % (PLANNER.name, known))
        return 0

    stamped = {value for name in revisions for value in lock.get(name, {})}
    if not stamped:
        print('FAIL %s is not stamped yet; run '
              'python tools/check_planner_revision.py --stamp' % PLANNER.name)
    else:
        print('FAIL %s changed since it was stamped; bump M.revision (currently %s) and run '
              'python tools/check_planner_revision.py --stamp' % (PLANNER.name, known))
        print('     stamped revisions: %s' % ', '.join(sorted(stamped)))
    return 1


if __name__ == '__main__':
    sys.exit(main())
