"""Build dist/gt3-airace-diagnostic.zip, a few-KB mod that only reports why the
mission is or is not offered by the gameplay selector.

A player who already has the full mod does not need to re-download the ~530 MB
release to run the report: this package carries the diagnostic extension alone
and can sit next to the release zip in their mods folder.
"""

from __future__ import annotations

import json
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "dist" / "gt3-airace-diagnostic.zip"
TAG = "GT3DIAG01"

FILES = {
    "lua/ge/extensions/gt3RaceDiag.lua": (ROOT / "lua/ge/extensions/gt3RaceDiag.lua").read_bytes(),
    f"mod_info/{TAG}/info.json": json.dumps(
        {
            "tagid": TAG,
            "title": "GT3 AI Race listing diagnostic",
            "version_string": "1.0",
            "tag_line": "Reports the gate that hides the Scintilla GT3 aiRace mission.",
        },
        indent=2,
    ).encode("utf-8"),
}


def build() -> int:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, payload in sorted(FILES.items()):
            archive.writestr(name, payload)
    with zipfile.ZipFile(OUT) as archive:
        names = archive.namelist()
    missing = [name for name in FILES if name not in names]
    if missing:
        raise SystemExit("packaging failed, missing: " + ", ".join(missing))
    print(f"wrote {OUT.relative_to(ROOT)} ({OUT.stat().st_size} bytes, {len(names)} files)")
    print("drop it in mods/ beside scintillagt3races.zip, start the game, open Play once,")
    print("then read the lines tagged GT3-Diag in beamng.log")
    return 0


if __name__ == "__main__":
    raise SystemExit(build())
