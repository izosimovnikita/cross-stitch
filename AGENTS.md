# AGENTS.md — Project Brief

> This file is the agent's memory. Read it first. Project: a cross-stitch app for iPhone.

## What the project is
Cross-platform by design, but **iPhone is the priority** (personal use).
A mobile analog of Cross Stitch Saga / Cross Stitch Paradise: view cross-stitch
charts and mark stitches cell-by-cell with progress tracking.

## Key decisions (made earlier — DO NOT revisit without asking)
- **Platform**: iOS, Swift/SwiftUI. User is on Windows, has no Mac →
  build/sideload without Mac via **SideStore** (decided 2026-12-25).
- **Pattern formats**: `.pdf` (priority 1), `.saga`, `.dize`.
  For .saga/.dize open parsers/libraries exist — take them as dependencies,
  don't write from scratch. For PDF — render via **PDFKit** (native iOS;
  PDFium is NOT needed on iOS) + grid detection by color/coordinates.
- **Reference pattern**: Gальшат (321×428, A4, ~50+ DMC colors);
  files are available to the user locally.
- **Import**: local files only (via iOS Files app) for now; cloud import later.
- UI: dark theme by default, one-tap cell marking, DMC-numbered palette,
  color isolation, progress bar, thread/fabric calculator.

## Agent working rules
- **Reply to the user in Russian.** (This file may be in English.)
- Before large code changes — propose a short plan first.
- Keep the "Open questions" list at the bottom of this file up to date.
- Don't invent APIs: verify against real docs (web search) before writing code.
- Update `docs/decisions.md` when a new durable decision is made.
- Prefer small, testable commits; keep files in the structure below.

## Project structure (planned)
```
AGENTS.md                  # this file — agent memory, read first
docs/
  decisions.md             # decision log (what & why)
  references.md            # UI research: Cross Stitch Saga, Cross Stitch Paradise, Pattern Keeper
  ui-plan.md               # screens, gestures, style guide for our app
StitchApp/
  StitchApp.xcodeproj/     # Xcode project (built in CI, see below)
  StitchApp/               # SwiftUI app target
    App/                   # entry point, DI, app-level state
    Features/
      SchemesList/         # pattern list screen
      StitchGrid/          # main stitching screen (the core)
      Palette/             # DMC palette, color isolation
      Stats/               # progress, calendar, calculator
    Core/
      PatternKit/          # pattern model + stitch logic (Swift Package, unit-tested)
      PDFPattern/          # PDF import: render + grid detection
      SagaDize/            # .saga/.dize parsing via external deps
  .github/workflows/build.yml   # CI build on macOS runner → unsigned IPA for SideStore
```

## How the build works (no Mac needed)
1. Code lives locally (this folder), pushed to GitHub.
2. GitHub Actions macOS runner builds the IPA with xcodebuild.
3. User installs the IPA on iPhone via SideStore (free Apple ID, 7-day resign).
- Note: this workflow hasn't been confirmed by the user yet (open question).

## Status (as of 2026-12-25)
- [x] Studied Cross Stitch Saga source code (Android/Java — logic reference).
- [x] Interactive mockup recreated — `mockup.html` (root), reflects `docs/ui-plan.md`.
- [x] UI references studied (Cross Stitch Saga, Cross Stitch Paradise, Pattern Keeper) —
      see `docs/references.md` and `docs/ui-plan.md`.
- [x] SwiftUI project scaffolded under `StitchApp/` (project.yml for XcodeGen):
      PatternKit (model + progress), PDFPattern (PDFKit import), StitchGrid (canvas +
      gestures), Palette, Stats, SchemesList; dark theme; demo heart pattern.
- [x] Fixed API mismatches (Pattern Codable, public `marked`, `cell(atRow:col:)`,
      PDFPattern → PatternKit dependency); demo pattern has fixed UUID (progress persists).
- [x] CI workflow added: `.github/workflows/build.yml` → macOS runner, xcodegen +
      xcodebuild, unsigned IPA artifact for SideStore.
- [ ] Next: `git init` + push to GitHub (repo to be created), run CI, install IPA via SideStore,
      then test PDF import on a real Гальшат chart.

## Open questions
- (resolved 2026-12-25) Sideload path: **SideStore**.
- (resolved 2026-12-25) Pattern import: **local files only** for now; cloud later.
- (resolved 2026-12-25) GitHub Actions (macOS runners) for building the IPA: **user agreed**.
- (resolved 2026-12-25) Next step: **recreate the mockup first**, then SwiftUI scaffold.
- (resolved 2026-12-25) Toolbar position: **bottom floating bar** for v1 (can change later).
- ? UI details from docs/ui-plan.md (isolation style, auto-center on reopen) — still open,
      will be refined with mockup feedback.
