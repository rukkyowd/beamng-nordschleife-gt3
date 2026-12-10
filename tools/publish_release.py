#!/usr/bin/env python3
"""Publish the built mod, and the tyre simulation it needs, as a GitHub release.

A git push cannot carry the package: GitHub rejects any file over 100 MB and the
built zip is about 532 MB. This builds it, creates (or reuses) the release for
the tag, and uploads both zips as release assets:

* ``scintillagt3races.zip`` - the mod, built by ``tools/build_release.py``;
* ``Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip`` - Kagoni's tyre simulation
  (AGPL-3.0, credit in the notes). The pace layer loads its
  ``lua/vehicle/extensions/auto/luukstyrethermalsandwear.lua``; without it the
  grip multiplier is 1 and the tyre channels are null, so the race runs at the
  wrong pace and cannot be measured.

    python tools/publish_release.py                     # build, then publish
    python tools/publish_release.py --skip-build        # reuse dist/*.zip
    python tools/publish_release.py --dry-run           # show the plan only
    python tools/publish_release.py --replace           # overwrite changed assets

An asset that already exists with different content is left alone unless
``--replace`` is given, so a re-run cannot quietly swap the file under a
published release. ``--dry-run`` writes nothing, not even the notes.

The token comes from ``GITHUB_TOKEN`` or ``GH_TOKEN``; if neither is set, the
stored git credential for github.com is used (``git credential fill``), which is
what this machine has. Nothing secret is printed.
"""

from __future__ import annotations

import argparse
import hashlib
import http.client
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import quote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
MOD_ZIP = DIST / "scintillagt3races.zip"
NOTES = ROOT / "docs" / "RELEASE_NOTES.md"

REPO = "rukkyowd/beamng-nordschleife-gt3"
API = "https://api.github.com"
UPLOADS = "https://uploads.github.com"
DEFAULT_TAG = "v3.1-20261210"
DEFAULT_NAME = "Scintilla GT3 Nordschleife - 2026-12-10 build"
USER_AGENT = "scintillagt3races-release"

# Where Kagoni's zip is normally installed, newest copy first.
TYRE_DIRS = (
    Path(os.environ.get("LOCALAPPDATA", "")) / "BeamNG" / "BeamNG.drive" / "current" / "mods",
    Path.home() / "Downloads",
)
TYRE_GLOB = "*Kagoni*Tyre*Simulation*.zip"


def fail(message: str) -> None:
    raise SystemExit(message)


def token() -> str:
    for name in ("GITHUB_TOKEN", "GH_TOKEN"):
        value = os.environ.get(name, "").strip()
        if value:
            return value
    query = "protocol=https\nhost=github.com\n\n"
    try:
        out = subprocess.run(
            ["git", "credential", "fill"], input=query, text=True, capture_output=True,
            cwd=ROOT, env={**os.environ, "GIT_TERMINAL_PROMPT": "0"}, check=True,
        ).stdout
    except (subprocess.CalledProcessError, OSError):
        fail("no GITHUB_TOKEN/GH_TOKEN and no stored git credential for github.com")
    for line in out.splitlines():
        if line.startswith("password=") and len(line) > len("password="):
            return line[len("password="):]
    fail("git credential fill returned no password for github.com")


def api(method: str, url: str, auth: str, body: dict | None = None) -> tuple[int, dict]:
    data = None
    headers = {
        "Authorization": f"Bearer {auth}",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": USER_AGENT,
    }
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request) as response:
            return response.status, json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        payload = error.read()
        try:
            return error.code, json.loads(payload or b"{}")
        except json.JSONDecodeError:
            return error.code, {"message": payload.decode("utf-8", "replace")[:300]}
    except (urllib.error.URLError, OSError) as error:
        fail(f"{method} {url} failed: {error}")


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 22), b""):
            digest.update(chunk)
    return f"sha256:{digest.hexdigest()}"


def ensure_release(tag: str, name: str, notes: str, auth: str, dry: bool) -> dict | None:
    """The release for ``tag``, created or updated unless ``dry``. None in a dry run."""
    status, release = api("GET", f"{API}/repos/{REPO}/releases/tags/{tag}", auth)
    if status == 200:
        print(f"release {tag} exists ({release['html_url']})")
        if release.get("body") == notes:
            return release
        if dry:
            print("release notes differ from docs/RELEASE_NOTES.md; a real run would update them")
            return release
        status, updated = api("PATCH", f"{API}/repos/{REPO}/releases/{release['id']}",
                              auth, {"body": notes})
        if status != 200:
            fail(f"could not update the release notes: {status} {updated.get('message')}")
        print("release notes updated")
        return updated
    if status != 404:
        fail(f"release lookup for {tag} failed: {status} {release.get('message')}")
    if dry:
        print(f"a real run would create release {tag} ({name})")
        return None
    print(f"creating release {tag}")
    status, release = api("POST", f"{API}/repos/{REPO}/releases", auth, {
        "tag_name": tag,
        "target_commitish": "main",
        "name": name,
        "body": notes,
    })
    if status not in (200, 201):
        fail(f"could not create the release: {status} {release.get('message')}")
    print(f"release created: {release['html_url']}")
    return release


def upload(release: dict, path: Path, auth: str, dry: bool, replace: bool) -> None:
    name = path.name
    local = sha256_of(path)
    size = path.stat().st_size
    assets_url = f"{API}/repos/{REPO}/releases/{release['id']}/assets"
    status, assets = api("GET", assets_url, auth)
    if status != 200:
        fail(f"could not list the release assets: {status} {assets.get('message')}")
    existing = next((asset for asset in assets if asset["name"] == name), None)
    if existing is not None:
        same = (existing.get("digest") == local if existing.get("digest")
                else existing["size"] == size)
        if same:
            print(f"{name}: already uploaded with this content, nothing to do")
            return
        if not replace:
            if dry:
                print(f"{name}: published content differs; a real run would stop here")
                print("        and ask for --replace to swap it")
                return
            fail(f"{name} is already published with different content "
                 f"({existing['size'] / 1e6:.1f} MB, "
                 f"{existing.get('digest') or 'no digest'}); pass --replace to swap it")
        print(f"{name}: replacing the published {existing['size'] / 1e6:.1f} MB copy")
        if not dry:
            status, _ = api("DELETE", f"{API}/repos/{REPO}/releases/assets/{existing['id']}", auth)
            if status not in (200, 204):
                fail(f"could not delete the old {name}: {status}")

    if dry:
        print(f"{name}: would upload {size / 1e6:.1f} MB ({local})")
        return

    parts = urlsplit(f"{UPLOADS}/repos/{REPO}/releases/{release['id']}/assets")
    target = f"{parts.path}?name={quote(name)}"
    attempt = 0
    while True:
        attempt += 1
        print(f"{name}: uploading {size / 1e6:.1f} MB" + (" (retry)" if attempt > 1 else ""))
        connection = http.client.HTTPSConnection(parts.hostname, parts.port, timeout=900)
        try:
            with path.open("rb") as handle:
                connection.request("POST", target, body=handle, headers={
                    "Authorization": f"Bearer {auth}",
                    "Accept": "application/vnd.github+json",
                    "Content-Type": "application/zip",
                    "Content-Length": str(size),
                    "User-Agent": USER_AGENT,
                })
            response = connection.getresponse()
            payload = response.read()
        except OSError as error:
            if attempt >= 2:
                fail(f"upload of {name} failed twice, last error: {error}")
            time.sleep(3)
            continue
        finally:
            connection.close()
        if response.status in (200, 201):
            break
        if attempt >= 2:
            fail(f"upload of {name} failed: {response.status} {payload[:300]!r}")
        time.sleep(3)

    asset = json.loads(payload)
    if asset.get("digest") and asset["digest"] != local:
        fail(f"{name} uploaded but its digest {asset['digest']} does not match {local}")
    print(f"{name}: uploaded, {asset['size']} bytes, state {asset['state']}"
          + ("" if asset.get("digest") else ", digest not returned by the API"))
    print(f"  {asset['browser_download_url']}")


def find_tyre_mod(explicit: Path | None) -> Path:
    if explicit is not None:
        if not explicit.is_file():
            fail(f"tyre simulation zip not found: {explicit}")
        return explicit
    for folder in TYRE_DIRS:
        if not folder.is_dir():
            continue
        found = sorted(folder.glob(TYRE_GLOB), key=lambda p: p.stat().st_mtime, reverse=True)
        if found:
            return found[0]
    fail("could not find Kagoni's tyre simulation zip; pass --tyre-mod <path>")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--tag", default=DEFAULT_TAG)
    parser.add_argument("--name", default=DEFAULT_NAME)
    parser.add_argument("--notes", type=Path, default=NOTES)
    parser.add_argument("--tyre-mod", type=Path, default=None,
                        help="Kagoni tyre simulation zip (default: newest in the mods folder)")
    parser.add_argument("--skip-build", action="store_true",
                        help="publish the existing dist/scintillagt3races.zip")
    parser.add_argument("--replace", action="store_true",
                        help="overwrite published assets whose content changed")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    if not args.skip_build:
        subprocess.run([sys.executable, str(ROOT / "tools" / "build_release.py")],
                       cwd=ROOT, check=True)
    if not MOD_ZIP.is_file():
        fail(f"{MOD_ZIP} is missing; run without --skip-build")
    if not args.notes.is_file():
        fail(f"release notes not found: {args.notes}")

    tyre = find_tyre_mod(args.tyre_mod)
    notes = args.notes.read_text(encoding="utf-8").strip()
    print(f"mod:   {MOD_ZIP.name} ({MOD_ZIP.stat().st_size / 1e6:.1f} MB)")
    print(f"tyre:  {tyre.name} ({tyre.stat().st_size / 1e6:.1f} MB)")

    auth = token()
    release = ensure_release(args.tag, args.name, notes, auth, args.dry_run)
    if release is None:
        print(f"dry run: nothing written; no release {args.tag} exists yet")
        return 0
    if not args.dry_run:
        (DIST / "release.json").write_text(json.dumps(release, indent=2) + "\n",
                                           encoding="utf-8")
    upload(release, MOD_ZIP, auth, args.dry_run, args.replace)
    upload(release, tyre, auth, args.dry_run, args.replace)
    print(("dry run: nothing written; " if args.dry_run else "") + f"release: {release['html_url']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
