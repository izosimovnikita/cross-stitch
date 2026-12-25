# Decision Log

Format: **Date — Decision — Why.**

- **2026-12-25 — SideStore as the sideload path.** Free, works without a Mac;
  AltStore/AltStore-PAL rejected as requiring the PC on the same Wi-Fi more often.
- **2026-12-25 — Local files only for pattern import.** Cloud (iCloud/links) postponed
  to reduce scope; can be added later behind a feature flag.
- **2026-12-25 — PDFKit for PDF rendering on iOS** (instead of PDFium from the
  original brief). PDFium is for desktop/Android; iOS has a native renderer.
- **2026-12-25 — CI build via GitHub Actions macOS runners.** The user has no Mac;
  xcodebuild runs in the cloud, IPA is signed for SideStore on-device.
  (Pending user confirmation.)
- **2026-12-25 — UI direction: Cross Stitch Saga-style.** Full-screen chart with a
  floating bottom toolbar, dark theme by default. Details in `docs/ui-plan.md`.
- **2026-12-25 — GitHub Actions confirmed by user** as the IPA build path (no Mac locally).
- **2026-12-25 — Mockup before code.** Recreate the HTML mockup, get feedback, then scaffold SwiftUI.
- **2026-12-25 — Bottom floating toolbar for v1.** Side strip possible later; isolation style
  (dim vs hide) and auto-center-on-reopen still open — decide with mockup feedback.
