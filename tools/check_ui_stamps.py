"""Fail when a `?v=` cache-busting stamp does not match the file it versions.

The garage camera rail stayed invisible in game because app.html linked
session.css with a stamp that never changed, so the UI kept an old copy of the
stylesheet and none of the new rules arrived. A stamp must be the digest of the
file it versions: edit the stylesheet and this check fails until the link in
app.html points at the new digest.

Usage: python tools/check_ui_stamps.py
"""
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# (page that carries the link, file it versions, next to the page)
STAMPED = [
    ('ui/modules/apps/GT3RaceEvents/app.html', 'session.css'),
]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()[:10]


def main():
    failures = []
    for page_name, asset in STAMPED:
        page = ROOT / page_name
        asset_path = page.parent / asset
        if not page.is_file():
            failures.append('%s is missing' % page_name)
            continue
        if not asset_path.is_file():
            failures.append('%s is missing' % asset_path.relative_to(ROOT).as_posix())
            continue
        text = page.read_text(encoding='utf-8', errors='replace')
        match = re.search(r'%s\?v=([^"\'\s>]+)' % re.escape(asset), text)
        if not match:
            failures.append('%s does not link %s with a ?v= stamp' % (page_name, asset))
            continue
        want = digest(asset_path)
        if match.group(1) != want:
            line = text[:match.start()].count('\n') + 1
            failures.append('%s?v=%s is stale, want ?v=%s (%s:%d) - bump the stamp'
                            % (asset, match.group(1), want, page_name, line))
    for message in failures:
        print('FAIL ' + message)
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
