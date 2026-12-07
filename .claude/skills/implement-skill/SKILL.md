---
name: implement-skill
description: Mandatory process for implementing anything in PixelVault (Rust engine or Flutter app), from a one-line fix to the whole app. Sizes the change (XS, S, M, L, XL) and sets the matching bar for tests, coverage, E2E, quality and docs. Use it before writing code: features, fixes, refactors, new screens, new engine operations.
---

# Implement skill · PixelVault

Every change follows one cycle. Only how deep you go changes, and the size decides that.

```
1 Size → 2 Read the spec → 3 Test first → 4 Code → 5 Test → 6 Coverage → 7 E2E for the size → 8 Spec and docs → 9 Commit
```

## 1 · Size the change

| Size | What it is | Examples |
|---|---|---|
| **XS** | Tiny fix, ≤ 20 lines, one file, no new behaviour | typo, colour, off-by-one, copy |
| **S** | Small fix or tweak inside one feature | a validation, a new error message, a widget adjustment |
| **M** | A small feature or a change spanning layers in one feature | new lock option in the UI, a new screen state, a new engine field |
| **L** | A large feature: new screen, new engine operation, new carrier | Connect screen, audio carrier, persistent vault |
| **XL** | Cross-cutting or the whole app | architecture change, new format version, a milestone in `spec/08-roadmap.md` |

If in doubt, take the next size up. Breaking an L or XL into independently verifiable M steps is better.

## 2 · Read before you write
- **XS–S:** the spec section for the screen or module you touch (`spec/06-screens.md` or `spec/03-engine.md`).
- **M:** also `spec/02-architecture.md` (allowed dependencies) and `spec/04-app.md`.
- **L–XL:** all of `spec/`, plus a new ADR in `spec/adr/` if you decide something hard to undo.

## 3–5 · Test → code → test (always)
- Write or update the test **that fails first** for the behaviour you want. For an XS, the test that reproduces the bug.
- Put the logic in the **pure** layer: Rust `pv_core`, or Dart `domain/`. Widgets and controllers stay thin.
- Where each test goes:

| What changed | Required test |
|---|---|
| `pv_core` | `#[cfg(test)]` in the module; if it affects robustness, `pv_core/tests/` |
| `pv_bridge` | Error/type translation test in `api/engine.rs` |
| `domain/` (Dart) | Unit test in `test/features/` |
| `application/` | `ProviderContainer` test with `FakeEngine` |
| `presentation/` or flow | Widget test in `test/app/flows_test.dart` (or a sibling file) using `pumpPixelVault` |
| `core/design` | Widget test in `test/core/` |
| New bridge function | Method in `EngineGateway`, `RustEngine`, **and** `FakeEngine`, plus a mapping test |

- **E2E-friendly from the first line:** every interactive widget gets a key in `PvKeys`; motion is driven by `PvMotion` (respects `PV_FAST_MOTION`); no hardcoded durations or colours.

## 6 · Coverage
`tool/check.sh` enforces it: `pv_core` ≥ 90 %, Dart ≥ 85 % in total and ≥ 70 % per file. A change never lowers coverage of the files it touches.

## 7 · E2E for the size

| Size | Local | E2E |
|---|---|---|
| **XS** | `tool/check.sh rust` or `dart` (whichever half you touched) | None, unless it touches a flow → `tool/e2e.sh smoke` |
| **S** | `tool/check.sh <half>` | `tool/e2e.sh smoke` if it touches UI |
| **M** | `tool/check.sh` | `tool/e2e.sh full "<affected test>"`; if the flow is new, add a step to the robot |
| **L** | `tool/check.sh` | New E2E test for the feature (robot + 5–10 line test) + `tool/e2e.sh full` |
| **XL** | `tool/check.sh` | `tool/e2e.sh full` + review all of `integration_test/` + CI green |

E2E runs in this environment with no emulator: Linux desktop + Xvfb + real Rust engine (`spec/07-testing.md#e2e`). The first build takes about 40 s; later runs are faster.

### Token efficiency (mandatory)
- Use the `tool/` scripts: they print one line per step and, on failure, only the relevant lines. **Do not** run `flutter test` or `cargo test` bare with verbose output into the context.
- Read the full log (`.logs/*.log`) only if the summary is not enough, and then with `grep` or `tail`, never whole.
- To iterate on one test: `tool/e2e.sh full "name"` or `flutter test path/to/file_test.dart --plain-name "name"`.
- A timed-out E2E already prints `screen: …` with the visible texts: use that before you add traces.
- Remove any temporary trace (`print`) before you finish.

## 8 · Spec and docs
- **XS:** nothing, unless the spec was wrong.
- **S–M:** update the screen's or module's acceptance criteria and keys if they changed.
- **L:** spec section + status in `spec/08-roadmap.md` + README if users see it.
- **XL:** all of the above + an ADR.

## 9 · Definition of done
- [ ] `tool/check.sh` (or its half for XS/S) all ✓
- [ ] E2E for the size ✓
- [ ] New behaviour has a test that would fail without the change
- [ ] Keys in `PvKeys` for every new interactive element
- [ ] No literal colours, sizes or durations; no `print`, `unwrap()` outside tests, or dead code
- [ ] Spec updated for the size
- [ ] Small commit in Spanish or English, imperative: `feat(hide): …`, `fix(engine): …`, `test(e2e): …`, `docs(spec): …`

## Hard rules
- Business logic, crypto and signal processing go **only** in Rust (`pv_core`).
- Only `lib/engine/rust_engine.dart` imports `lib/src/rust/`. Never edit generated code by hand: regenerate with `flutter_rust_bridge_codegen generate`.
- Never skip, delete or weaken a test to go green. If a test is wrong, fix it and say why.
- The app never shows the mascot's name.
- No servers, telemetry or accounts (`spec/01-vision.md`).
- No subagents (blocked in `.claude/settings.json`).
