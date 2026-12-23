# HUX app — Claude Code notes

- Start here: read `docs/HANDOFF_GNM.md` (current state, next steps, rules),
  then `docs/plans/README.md` (all plans + state; plan docs in `docs/plans/`)
  and `docs/ROADMAP.md`.
- Flutter 3.50 / Dart 3.14, package `hux_app`; most files import
  `package:material_ui/material_ui.dart`.
- Work one step at a time; Mohan runs `flutter analyze` and tests and pastes output.
- Never print secrets or tokens. Never delete files (move to `_to_delete/`).
- Health data stays on device, encrypted, with consent. No diagnosis. Camera frames
  never saved or sent. No GPL/AGPL code. No real-person face data in the repo.
