# Notes for AI assistants

- Write all code, comments, commit messages and documentation in English.
- All player-facing text must be localized (en + pt_BR); follow docs/LOCALIZATION.md.
- Art, audio, names and characters must be original. Only movement physics is
  modeled on classic 16-bit platformers (values in docs/PHYSICS.md).
- Movement code works in subpixels/frame at a fixed 60 Hz physics tick; keep it
  that way so values stay comparable with the research data.
- Run `tools/dev/run_checks.sh` (gdlint + headless tests) before opening a PR.
- Skills in `.claude/skills/`: `capivara-dev` (code map, cheap workflow) and
  `rom-lookup` (verify values in the reference ROM). Load the matching one
  before working.
