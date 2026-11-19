# Scintilla GT3 Nordschleife Racing (`beamng-nordschleife-gt3`)

A comprehensive GT3 racing intelligence, telemetry suite, and scenario mod for BeamNG.drive on the Nürburgring Nordschleife (`gheo_nordschleife_2026`).

---

## Features

- **Deterministic AI Governor & Racing Intelligence**:
  - Multi-corridor geometric racing line solver (attack, defense, recovery, side-by-side).
  - Corner-phase velocity sequencing and dynamic grip/coast planning.
  - Native AI speed governor bypassing fixed-speed native limits for authentic GT3 pace.
- **RaceControl UI App & Intercom**:
  - Live Angular telemetry app displaying pilot state, corridor offset, braking effort, and track phase.
  - Custom GT3 cluster integration and Crew Chief audio/directive notifications.
- **Surface & Barrier Awareness**:
  - Offline-generated geometric corridor and track boundary model for accurate curb handling and wall avoidance.

---

## Project Structure

```
├── gameplay/         # Race missions and scenario definitions
├── lua/              # Vehicle and GE extensions (native AI governor, telemetry, race control)
├── ui/               # Angular apps (GT3RaceControl, GT3Cluster, GT3CrewChief)
├── vehicles/         # Civetta Scintilla GT3 configs, JBeam definitions, skins, and controllers
├── levels/           # Nordschleife level configs & assets
├── tools/            # Python/Node toolchain for surface modeling, corridor generation, and tests
├── docs/             # Technical documentation, state trackers, and agent research notes
└── mod_info/         # BeamNG mod manager metadata
```

---

## Requirements

- **BeamNG.drive**
- Civetta Scintilla (base game vehicle)
- Nürburgring Nordschleife track (`gheo_nordschleife_2026` / ks_nord)

---

## Author & Credits

- **Author**: GamerRukky / Oghenerukevwe Ohworode
- Additional credits to the BeamNG racing community, modders, and contributors.
