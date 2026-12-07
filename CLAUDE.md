# CLAUDE.md · PixelVault

Mobile app that hides encrypted messages inside images, audio and video. No server, no accounts. Rust engine + Flutter UI.

## Before any change
1. **Follow the skill `implement-skill`** (`.claude/skills/implement-skill/SKILL.md`). Size the change (XS–XL) and meet that size's bar for tests, coverage and E2E. It is mandatory, even for one-line fixes.
2. **Read the spec** (`spec/`, in Spanish). It is the source of truth: if code and spec disagree, fix one of them in the same change.
   - Product and principles → `spec/01-vision.md`
   - Layers, folders, allowed dependencies → `spec/02-architecture.md`
   - Format, crypto, carriers → `spec/03-engine.md`
   - State, navigation, conventions → `spec/04-app.md`
   - Colour, type, motion, mascot → `spec/05-design-system.md`
   - Screens, acceptance criteria, E2E keys → `spec/06-screens.md`
   - Tests, coverage, E2E in Xvfb → `spec/07-testing.md`
   - Milestones and status → `spec/08-roadmap.md`

## Layout
- `engine/crates/pv_core` — all business logic (Rust, pure). `engine/crates/pv_bridge` — FFI only.
- `app/lib/{app,core,engine,data,features/<f>/{domain,application,presentation}}` — Flutter.
- `app/lib/src/rust/` — generated, do not edit. Regenerate: `cd app && flutter_rust_bridge_codegen generate`.
- `tool/` — `check.sh`, `coverage.sh`, `e2e.sh`.

## Commands (low-noise output; use them instead of the raw tools)
```bash
export PATH=/opt/flutter/bin:$HOME/.cargo/bin:$PATH
tool/check.sh [rust|dart]      # fmt + lint + tests + coverage gates
tool/e2e.sh smoke|full ["name"] # E2E: Linux desktop + Xvfb + real Rust engine
```
Full logs go to `.logs/`: read them with `grep`/`tail`, never whole.

## Non-negotiable rules
- Business logic, crypto and signal processing only in Rust. Dart sees only `EngineGateway`.
- All code has tests; a feature is done only after it is verified working (test + E2E for its size).
- Every interactive widget has a key in `PvKeys`; motion goes through `PvMotion`; tokens via `PvColors`/`PvType`/`PvSpace`.
- UI copy in Spanish, second person, short. Nothing below 14 px.
- The mascot (internal name "Vix") is **never** named in the app.
- No servers, telemetry or accounts.
- **Subagents are prohibited** in this project (the `Agent`/`Task` tool is denied in `.claude/settings.json`). Do all work directly.
- Material comes from `package:material_ui/material_ui.dart` (not `flutter/material.dart`).
