#!/usr/bin/env python3
"""Report what a BeamNG mods folder is missing for this race.

Run it on the PC that cannot see the race:

    python tools/check_install.py
    python tools/check_install.py "D:/SteamLibrary/steamapps/common/BeamNG.drive/current/mods"
    python tools/check_install.py --game "D:/SteamLibrary/steamapps/common/BeamNG.drive"

It only reads: unpacked folders in ``mods/unpacked`` and the zips in ``mods`` and
``mods/repo``, without extracting or changing anything. The checks follow the
game's code instead of assumptions:

* **Mission found** — ``missions.lua`` -> ``getFileBasedMissionDirs`` scans
  ``/gameplay/missions/`` for ``info.json``; the mission is the directory
  ``<level>/<missionType>/<folder>`` that holds one.
* **Mission kept** — the first path segment is the level, and a mission whose
  level has no ``levels/<level>/info.json`` is dropped with "has level '...',
  which is not a known level".
* **Mission listed** — ``gameplaySelector/tileGenerators/missionTiles.lua`` turns
  every loaded mission into a selector tile with no per-type allowlist, so a
  mission that survives those two checks is offered.
* **Mission runnable** — its ``raceFile`` and ``racers.vehGroup.json`` exist and
  the grid configuration ``.pc`` exists.
* **Tyre simulation** — the pace layer loads Kagoni's
  ``lua/vehicle/extensions/auto/luukstyrethermalsandwear.lua``. Without it
  ``nativeGripPlanner.applyTireGrip`` falls back to a grip multiplier of 1 and
  the recorder's tyre channels go null, so a green mission check would still
  describe a car that cannot be paced or measured.

Only the target mission's failures and a missing tyre simulation make the exit
code 1; other mods' problems and parts this check cannot see are reported as
notes.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import zipfile
from pathlib import Path

MISSION_RE = re.compile(r"^gameplay/missions/([^/]+)/([^/]+)/([^/]+)/info\.json$")
LEVEL_INFO_RE = re.compile(r"^levels/([^/]+)/info\.json$")
PART_KEY_RE = re.compile(r'"([A-Za-z0-9_]+)"\s*:')
VOICEPACK = "ui/modules/apps/GT3CrewChief/audio/crewchief_en/voicepack.js"
TYRE_EXTENSION = "luukstyrethermalsandwear"
TYRE_NAME_RE = re.compile(r"kagoni|luukstyre", re.I)
TARGET_MISSION = "gheo_nordschleife_2026/aiRace/001-Scintilla"

GAME_CANDIDATES = (
    Path("C:/Program Files (x86)/Steam/steamapps/common/BeamNG.drive"),
    Path("C:/Program Files/Steam/steamapps/common/BeamNG.drive"),
    Path("D:/Steam/steamapps/common/BeamNG.drive"),
    Path("D:/SteamLibrary/steamapps/common/BeamNG.drive"),
    Path("E:/SteamLibrary/steamapps/common/BeamNG.drive"),
)


class Pack:
    """One installed mod: an unpacked folder or a zip."""

    def __init__(self, path: Path, zf: zipfile.ZipFile | None, names: list[str]):
        self.path = path
        self._zf = zf
        self.names = sorted(names)
        self.name_set = set(self.names)
        self.kind = "unpacked" if zf is None else "zip"
        self._keys: set[str] | None = None

    @property
    def label(self) -> str:
        return f"{self.kind}:{self.path.name}"

    def read(self, rel: str) -> bytes | None:
        try:
            return self._zf.read(rel) if self._zf is not None else (self.path / rel).read_bytes()
        except (KeyError, OSError, RuntimeError):
            return None

    def json(self, rel: str):
        raw = self.read(rel)
        if raw is None:
            return None
        try:
            return json.loads(raw.decode("utf-8-sig", "replace"))
        except ValueError:
            return None

    def mod_id(self) -> str | None:
        for name in self.names:
            if name.startswith("mod_info/") and name.endswith("/info.json"):
                return name.split("/")[1]
        return None

    def part_keys(self) -> set[str]:
        """Part names this mod defines: jbeam file basenames plus part keys."""
        if self._keys is None:
            keys: set[str] = set()
            for name in self.names:
                if not name.endswith(".jbeam"):
                    continue
                keys.add(Path(name).stem)
                raw = self.read(name)
                if raw:
                    keys.update(PART_KEY_RE.findall(raw.decode("utf-8", "replace")))
            self._keys = keys
        return self._keys

    def close(self) -> None:
        if self._zf is not None:
            self._zf.close()


def open_pack(path: Path) -> Pack | None:
    if path.is_dir():
        names = []
        for root, _dirs, files in os.walk(path):
            rel_root = Path(root).relative_to(path).as_posix()
            for filename in files:
                names.append(filename if rel_root == "." else f"{rel_root}/{filename}")
        return Pack(path, None, names)
    if path.suffix.lower() == ".zip":
        try:
            zf = zipfile.ZipFile(path)
        except (OSError, zipfile.BadZipFile):
            return None
        return Pack(path, zf, zf.namelist())
    return None


def find_packs(mods_dir: Path) -> list[Pack]:
    candidates: list[Path] = []
    unpacked = mods_dir / "unpacked"
    if unpacked.is_dir():
        candidates += [p for p in sorted(unpacked.iterdir()) if p.is_dir()]
    candidates += sorted(mods_dir.glob("*.zip"))
    repo = mods_dir / "repo"
    if repo.is_dir():
        candidates += sorted(repo.glob("*.zip"))
    return [p for p in (open_pack(c) for c in candidates) if p]


def tyre_mods(packs: list[Pack]) -> list[dict]:
    """Packs that carry Kagoni's tyre simulation, with the version they declare.

    The vehicle extension is the only thing the pace layer actually loads, so its
    file name is the test; the pack's own ``mod_info.json`` supplies the name and
    version to print. A pack renamed by hand is still recognised by that name.
    """
    found: list[dict] = []
    for pack in packs:
        carriers = [name for name in pack.names
                    if name.startswith("lua/vehicle/extensions/")
                    and Path(name).name.startswith(TYRE_EXTENSION)]
        info = pack.json("mod_info.json") or {}
        name = str(info.get("name") or "")
        named = bool(TYRE_NAME_RE.search(name) or TYRE_NAME_RE.search(pack.path.stem))
        if not carriers and not named:
            continue
        found.append({"label": pack.label, "extension": carriers[0] if carriers else None,
                      "name": name or None, "version": info.get("version")})
    return found


def find_game(explicit: Path | None) -> Path | None:
    if explicit:
        return explicit if explicit.is_dir() else None
    env = os.environ.get("BEAMNG_GAME_DIR")
    if env and Path(env).is_dir():
        return Path(env)
    return next((c for c in GAME_CANDIDATES if c.is_dir()), None)


def base_levels(game: Path | None) -> set[str]:
    names: set[str] = set()
    if game is None:
        return names
    for folder in (game / "content" / "levels", game / "levels"):
        if folder.is_dir():
            for entry in folder.iterdir():
                names.add(entry.stem.lower() if entry.is_file() else entry.name.lower())
    return names


def base_part_keys(game: Path | None) -> set[str]:
    """Parts the base game defines, from vehicle zips: jbeam names plus their keys."""
    keys: set[str] = set()
    if game is None:
        return keys
    for folder in (game / "content" / "vehicles", game / "vehicles"):
        if not folder.is_dir():
            continue
        for entry in folder.iterdir():
            pack = open_pack(entry)
            if pack is None:
                continue
            keys |= pack.part_keys()
            pack.close()
    return keys


def default_mods_dir() -> Path:
    local = os.environ.get("LOCALAPPDATA")
    if local:
        return Path(local) / "BeamNG" / "BeamNG.drive" / "current" / "mods"
    return Path.home() / "BeamNG" / "BeamNG.drive" / "current" / "mods"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mods_dir", nargs="?", type=Path, default=default_mods_dir())
    parser.add_argument("--game", type=Path, default=None,
                        help="BeamNG install folder, to see base-game levels and parts")
    parser.add_argument("--mission", default=TARGET_MISSION,
                        help=f"mission id to judge, default {TARGET_MISSION}")
    args = parser.parse_args()
    mods_dir: Path = args.mods_dir
    if not mods_dir.is_dir():
        print(f"not a mods folder: {mods_dir}")
        return 2
    game = find_game(args.game)

    packs = find_packs(mods_dir)
    print(f"mods folder: {mods_dir}")
    print(f"game folder: {game if game else 'not found, base-game levels and parts not checked'}")
    print(f"{len(packs)} installed mod(s):")
    for pack in packs:
        mod_id = pack.mod_id()
        print(f"  {pack.label}{'  mod_info ' + mod_id if mod_id else '  (no mod_info)'}")

    mod_levels: dict[str, set[str]] = {}
    missions: dict[str, set[str]] = {}
    voicepacks: set[str] = set()
    for pack in packs:
        for name in pack.names:
            hit = LEVEL_INFO_RE.match(name)
            if hit:
                mod_levels.setdefault(hit.group(1).lower(), set()).add(pack.label)
            hit = MISSION_RE.match(name)
            if hit:
                missions.setdefault("/".join(hit.groups()), set()).add(pack.label)
        if VOICEPACK in pack.name_set:
            voicepacks.add(pack.label)

    builtin = base_levels(game)
    known = set(mod_levels) | builtin
    notes: list[str] = []
    problems: list[str] = []

    print(f"\nlevels: {len(mod_levels)} from mods, {len(builtin)} from the base game")
    for name, where in sorted(mod_levels.items()):
        print(f"  {name:32} <- {', '.join(sorted(where))}")

    dropped = {mid: where for mid, where in missions.items()
               if mid.split("/")[0].lower() not in known}
    print(f"\nmissions: {len(missions)} installed, {len(dropped)} dropped for an unknown level")
    for mid, where in sorted(dropped.items()):
        notes.append(f"{mid} is dropped by the game: level '{mid.split('/')[0]}' is not installed "
                     f"({', '.join(sorted(where))})")

    # --- the mission this race needs --------------------------------------
    print(f"\ntarget mission: {args.mission}")
    where = missions.get(args.mission)
    level_part, type_part, _folder = args.mission.split("/")
    if not where:
        print("  MISSING")
        problems.append(f"{args.mission} is not installed in any mod "
                        f"(no gameplay/missions/{args.mission}/info.json)")
    elif level_part.lower() not in known:
        print(f"  installed but DROPPED: level '{level_part}' is not installed")
        problems.append(f"level '{level_part}' has no levels/<level>/info.json in any mod "
                        f"or in the base game, so the game ignores {args.mission}")
    else:
        pack = next(p for p in packs if p.label in where)
        rel = f"gameplay/missions/{args.mission}/info.json"
        info = pack.json(rel)
        print(f"  installed by {', '.join(sorted(where))}")
        if info is None:
            print("  info.json does not parse")
            problems.append(f"{rel} is not valid JSON")
            info = {}
        print(f"  listed as {info.get('missionType', '?')}, level {level_part} is installed")
        if info.get("missionType") not in (None, type_part):
            notes.append(f"{args.mission}: info.json missionType '{info.get('missionType')}' "
                         f"differs from its directory '{type_part}'")
        type_data = info.get("missionTypeData") or {}
        race_file = str(type_data.get("raceFile") or "").lstrip("/")
        if race_file and race_file not in pack.name_set:
            problems.append(f"raceFile {type_data.get('raceFile')} is not inside the mod")
        group_rel = f"gameplay/missions/{args.mission}/racers.vehGroup.json"
        if type_data.get("vehicleGroupActive") and group_rel not in pack.name_set:
            problems.append(f"vehicleGroupActive is set but {group_rel} is missing")

        configs = [str(c.get("configPath") or "").lstrip("/")
                   for c in ((info.get("setupModules") or {}).get("vehicles") or {}).get("vehicles") or []]
        declared: set[str] = set()
        for config in filter(None, configs):
            data = pack.json(config)
            if data is None:
                problems.append(f"grid configuration {config} is not inside the mod")
                continue
            declared.update(str(v) for v in (data.get("parts") or {}).values() if v)
        if declared:
            available = set().union(*(p.part_keys() for p in packs)) if packs else set()
            available |= base_part_keys(game)
            unresolved = sorted(declared - available)
            print(f"  grid configuration parts: {len(declared) - len(unresolved)} of {len(declared)} resolved")
            if unresolved:
                notes.append(f"{len(unresolved)} part(s) of the grid configuration were not found "
                             f"by this check and may still come from the base game: "
                             + ", ".join(unresolved[:12]) + (" ..." if len(unresolved) > 12 else ""))

    # --- the tyre simulation the pace layer loads --------------------------
    tyre = tyre_mods(packs)
    print("\ntyre simulation:")
    if not tyre:
        print("  MISSING")
        problems.append(f"the Kagoni tyre simulation is not installed (no "
                        f"lua/vehicle/extensions/**/{TYRE_EXTENSION}.lua in any mod), so planner "
                        f"grip falls back to a multiplier of 1, tyre telemetry channels go "
                        f"null, and tyre session/preheat become no-ops")
    for entry in tyre:
        label = entry["name"] or "Kagoni's Tyre Simulation"
        version = entry["version"] or ""
        # The pack's own name usually carries the version already.
        if version and version not in str(label):
            version = f" v{version}"
        else:
            version = ""
        print(f"  {entry['label']}  {label}{version}")
        print(f"    extension: {entry['extension'] or 'not found in this pack'}")
        if not entry["extension"]:
            notes.append(f"{entry['label']} looks like the tyre simulation but carries no "
                         f"lua/vehicle/extensions/**/{TYRE_EXTENSION}.lua")

    if not voicepacks:
        notes.append(f"{VOICEPACK} is missing, so crew-chief audio stays silent "
                     f"(a GitHub zip of this mod never contains it)")
    if len(missions.get(args.mission, ())) > 1:
        notes.append(f"{args.mission} is installed {len(missions[args.mission])} times "
                     f"({', '.join(sorted(missions[args.mission]))}); the last mounted copy wins")

    if notes:
        print(f"\nnotes ({len(notes)}):")
        for note in notes:
            print(f"  - {note}")
    if problems:
        print(f"\nproblems ({len(problems)}):")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print(f"\n{args.mission} is installed and nothing the game checks is missing")
    return 0


if __name__ == "__main__":
    sys.exit(main())
