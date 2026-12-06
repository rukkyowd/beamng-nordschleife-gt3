#!/usr/bin/env python3
"""Report or delete old GT3 full-telemetry captures in the BeamNG user folder.

Every recorded lap writes roughly 140 MB of JSONL plus its manifest into the
game's user folder (``%LOCALAPPDATA%/BeamNG/BeamNG.drive/current``) and nothing
has ever removed them. This tool only ever touches files whose names match
``gt3_fulltelemetry_<runId>_veh_<id>.jsonl`` or
``gt3_fulltelemetry_<runId>_manifest.json`` and that sit directly in that
folder.

Two independent rules keep evidence that is still cited:

* **newest runs** - the ``--keep`` most recently written run ids (default 6),
  both files of each run kept together;
* **cited runs** - every run id that appears in ``reports/**/attempt.json``,
  ``reports/**/result.json``, ``reports/**/laps.json`` or ``docs/STATE.md``.

The default is a dry run: it prints what would go, the protected ids and the
space that would be reclaimed. ``--apply`` is the only way anything is unlinked.

Usage:
    python tools/prune_gt3_captures.py                  # dry run
    python tools/prune_gt3_captures.py --keep 3
    python tools/prune_gt3_captures.py --apply          # delete
"""

from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path

CAPTURE_RE = re.compile(
    r'^gt3_fulltelemetry_(?P<run>\d{8}T\d{6}Z_\d+)_(?:veh_\d+\.jsonl|manifest\.json)$')
RUN_ID_RE = re.compile(r'\d{8}T\d{6}Z_\d+')
EVIDENCE_NAMES = ('attempt.json', 'result.json', 'laps.json')


def default_user_root() -> Path:
    local = os.environ.get('LOCALAPPDATA')
    if local:
        return Path(local) / 'BeamNG' / 'BeamNG.drive' / 'current'
    return Path.home() / 'BeamNG' / 'BeamNG.drive' / 'current'


def default_repo_root() -> Path:
    return Path(__file__).resolve().parents[1]


def captures(user_root: Path) -> dict[str, list[Path]]:
    """Group capture files by run id. Only regular files directly in the folder."""
    root = user_root.resolve()
    runs: dict[str, list[Path]] = {}
    for entry in user_root.iterdir():
        hit = CAPTURE_RE.match(entry.name)
        if not hit or not entry.is_file():
            continue
        # Belt and braces: a symlink or junction must not lead outside the folder.
        if entry.resolve().parent != root:
            continue
        runs.setdefault(hit.group('run'), []).append(entry)
    return runs


def cited_runs(repo_root: Path) -> dict[str, set[str]]:
    """Run ids referenced by saved evidence, mapped to where each was found."""
    sources = sorted(repo_root.glob('reports/**/*.json'))
    sources = [path for path in sources if path.name in EVIDENCE_NAMES]
    state = repo_root / 'docs/STATE.md'
    if state.is_file():
        sources.append(state)
    found: dict[str, set[str]] = {}
    for path in sources:
        try:
            text = path.read_text(encoding='utf-8', errors='replace')
        except OSError:
            continue
        for run in RUN_ID_RE.findall(text):
            found.setdefault(run, set()).add(path.relative_to(repo_root).as_posix())
    return found


def newest(run: str, files: list[Path]) -> float:
    return max(path.stat().st_mtime for path in files)


def human(size: int) -> str:
    value = float(size)
    for unit in ('B', 'KiB', 'MiB', 'GiB', 'TiB'):
        if value < 1024 or unit == 'TiB':
            return f'{value:.1f} {unit}' if unit != 'B' else f'{int(value)} B'
        value /= 1024
    return f'{size} B'


def folder_bytes(folder: Path) -> tuple[int, int]:
    """Total bytes and file count of everything under the folder (metadata only)."""
    total = count = 0
    for root, _dirs, files in os.walk(folder):
        for name in files:
            try:
                total += (Path(root) / name).stat().st_size
                count += 1
            except OSError:
                continue
    return total, count


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--user-root', type=Path, default=default_user_root(),
                        help='BeamNG user folder holding the captures')
    parser.add_argument('--repo-root', type=Path, default=default_repo_root(),
                        help='mod repository whose reports and STATE.md protect runs')
    parser.add_argument('--keep', type=int, default=6,
                        help='newest run ids to keep regardless of citations (default 6)')
    parser.add_argument('--apply', action='store_true',
                        help='actually unlink the prunable files')
    parser.add_argument('--list-prunable', action='store_true',
                        help='print every prunable run id, not only the first few')
    args = parser.parse_args()

    if args.keep < 0:
        parser.error('--keep cannot be negative')
    user_root: Path = args.user_root
    if not user_root.is_dir():
        print(f'not a BeamNG user folder: {user_root}')
        return 2
    repo_root: Path = args.repo_root

    runs = captures(user_root)
    if not runs:
        print(f'no gt3_fulltelemetry_* files in {user_root}')
        return 0

    cited = cited_runs(repo_root)
    by_age = sorted(runs, key=lambda run: newest(run, runs[run]), reverse=True)
    kept_newest = by_age[:args.keep]
    protected = {run for run in runs if run in cited}
    keep = protected | set(kept_newest)
    prunable = sorted((run for run in runs if run not in keep),
                      key=lambda run: newest(run, runs[run]), reverse=True)

    scope_files = [path for files in runs.values() for path in files]
    scope_bytes = sum(path.stat().st_size for path in scope_files)
    prune_files = [path for run in prunable for path in runs[run]]
    prune_bytes = sum(path.stat().st_size for path in prune_files)

    print(f'user folder: {user_root}')
    print(f'repo root:   {repo_root}')
    print(f'capture files: {len(scope_files)} in {len(runs)} runs, {human(scope_bytes)}')
    print(f'rule: keep the newest {args.keep} runs and every run cited by saved evidence')

    print(f'\ncited runs kept ({len(protected)}):')
    for run in sorted(protected):
        files = ', '.join(sorted(path.name for path in runs[run]))
        print(f'  {run}  <- {", ".join(sorted(cited[run]))}')
        print(f'      {files}')
    uncited_newest = [run for run in kept_newest if run not in protected]
    print(f'\nnewest runs kept without a citation ({len(uncited_newest)}):')
    for run in uncited_newest:
        print(f'  {run}')

    oldest_kept_note = ''
    if prunable:
        oldest_kept_note = (f'\noldest run kept: {by_age[min(args.keep, len(by_age)) - 1]}'
                            if len(by_age) > 1 else '')

    print(f'\nprunable runs: {len(prunable)} ({len(prune_files)} files, {human(prune_bytes)})')
    show = prunable if args.list_prunable else prunable[:5]
    for run in show:
        files = ', '.join(f'{path.name} ({human(path.stat().st_size)})' for path in runs[run])
        print(f'  {run}: {files}')
    if not args.list_prunable and len(prunable) > len(show):
        print(f'  ... {len(prunable) - len(show)} more (use --list-prunable)')
    if oldest_kept_note:
        print(oldest_kept_note)

    after_total = folder_bytes(user_root)
    after_scope = scope_bytes - prune_bytes
    print(f'\nscope bytes after prune: {human(after_scope)} '
          f'(from {human(scope_bytes)}, -{human(prune_bytes)})')
    print(f'folder bytes after prune: {human(after_total[0] - prune_bytes)} '
          f'(from {human(after_total[0])}, {after_total[1]} files)')

    if not args.apply:
        print(f'\ndry run: nothing deleted. Re-run with --apply to remove '
              f'{len(prune_files)} files ({human(prune_bytes)}).')
        return 0

    removed = 0
    for path in prune_files:
        try:
            path.unlink()
            removed += 1
        except OSError as error:
            print(f'  could not delete {path.name}: {error}')
    print(f'\ndeleted {removed} of {len(prune_files)} files ({human(prune_bytes)})')
    return 0 if removed == len(prune_files) else 1


if __name__ == '__main__':
    sys.exit(main())
