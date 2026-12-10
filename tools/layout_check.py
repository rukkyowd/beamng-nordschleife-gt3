"""Guard the mission UI layouts against click-swallowing app stacking.

BeamNG stacks every layout app as its own DOM element, in layout order. The full-screen ``gt3RaceEvents`` overlay hosts the interactive garage controls
(the cockpit screens, the right-hand card drawer, the Garage/View bay toggle and
the camera/preview column). If any
other app is appended after it, that app's element sits above ours and eats
the clicks: the button never receives the event. That exact failure already
shipped once (``gt3Timing`` covered the camera buttons, ``gt3CrewChief`` and
``damageApp`` covered Native tuning), so it is checked here instead of being
rediscovered in game.

Invariant: ``gt3RaceEvents`` must be the LAST entry of ``apps`` in every
mission layout, and therefore no app that overlaps the garage interaction
regions may come after it.

Usage: python tools/layout_check.py
Exit: 0 clean, 1 ordering violation or unreadable layout.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LAYOUT_DIR = ROOT / 'settings/ui_apps/layouts/mission'

# file, design frame the layout was authored against (1920x1080 / 720p compact)
LAYOUTS = (
    ('aiRace.uilayout.json', 1920, 1080),
    ('aiRaceMission.uilayout.json', 1920, 1080),
    ('aiRaceMissionCompact.uilayout.json', 1280, 720),
    ('aiRaceMissionDriver.uilayout.json', 1280, 720),
)

OVERLAY = 'gt3RaceEvents'
def regions(width, height):
    """Interaction regions of the overlay for one design frame (x0,y0,x1,y1).

    The card and rail are sized in CSS: the card is 690 px at 1080p and 636 px
    in the compact/short layout, both pinned to the same right margin. Fixed
    1920 numbers missed the 1280 card and rail, so the guard was blind on the
    compact layouts the garage also runs on.
    """
    right = max(14, min(width * .03, 54))
    compact = width <= 1500 or height <= 800
    card_w = 636 if compact else 690
    card_h = min(height - 32, 688)
    card_top = max(0, (height - card_h) / 2)
    return (
        ('garage card', (width - right - card_w - 10, card_top,
                         width - right + 10, height - 8)),
        ('garage toggle', (max(14, width * .03), 10, 300, 130)),
        ('camera/preview', (width - right - 430, 10, width - right + 10, 450)),
    )


def length(value, frame):
    """CSS length -> pixels against one frame axis, or None when unresolved."""
    if value is None:
        return None
    if isinstance(value, (int, float)):
        return float(value)
    text = str(value).strip().lower()
    if text in ('', 'auto'):
        return None
    try:
        if text.endswith('px'):
            return float(text[:-2])
        if text.endswith('%'):
            return float(text[:-1]) / 100.0 * frame
        if text.endswith('rem'):
            return float(text[:-3]) * 16.0
        if text.endswith('em'):
            return float(text[:-2]) * 16.0
        return float(text)
    except ValueError:
        return None


def rect(app, width, height):
    """Resolve a layout placement to (x0, y0, x1, y1), or None if unsized."""
    placement = app.get('placement') or {}
    w = length(placement.get('width'), width)
    h = length(placement.get('height'), height)
    if w is None or h is None:
        return None
    left = length(placement.get('left'), width)
    right = length(placement.get('right'), width)
    top = length(placement.get('top'), height)
    bottom = length(placement.get('bottom'), height)
    auto = str(placement.get('margin', '')).strip().lower() == 'auto'
    if left is not None and right is not None:
        x = (width - w) / 2.0
    elif left is not None:
        x = left
    elif right is not None:
        x = width - right - w
    elif auto:
        x = (width - w) / 2.0
    else:
        x = 0.0
    if top is not None and bottom is not None:
        y = (height - h) / 2.0
    elif top is not None:
        y = top
    elif bottom is not None:
        y = height - bottom - h
    elif auto:
        y = (height - h) / 2.0
    else:
        y = 0.0
    return (x, y, x + w, y + h)


def overlap(a, b):
    if not a or not b:
        return 0.0
    w = min(a[2], b[2]) - max(a[0], b[0])
    h = min(a[3], b[3]) - max(a[1], b[1])
    return w * h if w > 0 and h > 0 else 0.0


def check(path, width, height):
    problems = []
    if not path.is_file():
        problems.append('%s: layout file is missing' % path.name)
        return problems, []
    try:
        data = json.loads(path.read_bytes())
    except ValueError as exc:
        problems.append('%s: unparsable JSON (%s)' % (path.name, exc))
        return problems, []
    apps = data.get('apps')
    if not isinstance(apps, list) or not apps:
        problems.append('%s: no apps array' % path.name)
        return problems, []

    names = [str(app.get('appName')) for app in apps]
    boxes = [rect(app, width, height) for app in apps]
    if OVERLAY not in names:
        problems.append('%s: %s is not in the layout' % (path.name, OVERLAY))
        return problems, []

    order = names.index(OVERLAY)
    if order != len(names) - 1:
        after = ', '.join(names[order + 1:])
        problems.append(
            '%s: %s is entry %d of %d; it must be last (currently after it: %s)'
            % (path.name, OVERLAY, order + 1, len(names), after))
        for index in range(order + 1, len(names)):
            for label, region in regions(width, height):
                if overlap(boxes[index], region) > 0:
                    problems.append(
                        '%s: %s (entry %d) overlaps the %s region and is stacked above %s'
                        % (path.name, names[index], index + 1, label, OVERLAY))

    pairs = []
    for i in range(len(names)):
        for j in range(i + 1, len(names)):
            area = overlap(boxes[i], boxes[j])
            if area <= 0:
                continue
            upper = names[i] if i > j else names[j]
            lower = names[j] if i > j else names[i]
            pairs.append((lower, upper, area))
    return problems, pairs


def registration(path, seen):
    """BeamNG registers a layout by its ``type``, not by its file name.

    ``ui_appLayouts.setUsedLayout('aiRaceMissionDriver')`` only logs
    "layout not found" when the file declares another type, which leaves the
    HUD with no apps at all. That shipped once: the driver layout was copied
    from the compact one and kept ``"type": "aiRaceMissionCompact"``, so the
    garage card never appeared on a driver-profile run.
    """
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except Exception as exc:
        return ['%s: unreadable (%s)' % (path.name, exc)]
    expected = path.name[:-len('.uilayout.json')]
    problems = []
    kind = data.get('type')
    if kind != expected:
        problems.append('%s: type is %r; BeamNG looks it up as %r'
                        % (path.name, kind, expected))
    if kind in seen:
        problems.append('%s: type %r is also declared by %s'
                        % (path.name, kind, seen[kind]))
    else:
        seen[kind] = path.name
    return problems


def main():
    failed = False
    seen = {}
    for filename, width, height in LAYOUTS:
        path = LAYOUT_DIR / filename
        problems, pairs = check(path, width, height)
        problems.extend(registration(path, seen))
        print('== %s (%dx%d)' % (filename, width, height))
        if pairs:
            print('   overlapping pairs (painted in listed order, later = on top):')
            for lower, upper, area in pairs:
                print('     %-16s under %-16s %8.0f px^2' % (lower, upper, area))
        else:
            print('   no overlapping app rectangles')
        for problem in problems:
            print('   FAIL %s' % problem)
        if problems:
            failed = True
        else:
            print('   PASS %s is the topmost app' % OVERLAY)
    if failed:
        print('\nFAIL layout stacking invariant')
        return 1
    print('\nPASS every mission layout stacks %s last' % OVERLAY)
    return 0


if __name__ == '__main__':
    sys.exit(main())
