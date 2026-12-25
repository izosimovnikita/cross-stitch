# UI References Research (2026-12-25)

Sources: App Store (Cross Stitch Saga), xstitch-patterns.net guide, cs-paradise.com,
dzen review of Cross Stitch Paradise, patternkeeper.app, thestitcherycorner.com.

## Cross Stitch Saga (iOS, $15, by Irina Kopylova) — main reference
Formats: .saga (native), .xsd, .xsp, .pat, .oxs, .dize, .css. No PDF support.
Stitch types: cross, half-cross, quarter-cross, petit, oblong, backstitch,
longstitch, french knot, decorative, beads.
Key UX features to copy:
- Mark stitches by tap or finger-drag; color "up" or erase.
- Multi-color isolation (dim everything except selected color(s)).
- Auto-jump to the next color after finishing the current one.
- "Link strands" (скрепка) for blended floss.
- Mark mask (hide already-stitched area), restrict areas (lasso/rectangle).
- Gesture zoom/pan without quality loss; rotate/mirror the pattern.
- Customizable appearance: symbol colors, fill, grid, background, rulers,
  borders of the restricted area. Toggle layers by stitch type.
- Info on tap for any element: type, color, thread count, blend.
- Floss legend: sort + search by DMC number.
- Stitch calendar, sprint timing, goals on marks.
- Built-in calculator: fabric, floss, beads.
- Portrait + landscape, Split View, dark & light themes.
- Customizable toolbars: position and button visibility; long-press icon = extra settings.
- Progress saved to iCloud/Files; share via AirDrop.

## Cross Stitch Paradise (Android/iOS) — secondary reference
- Formats: .xsd, .xsp, .saga, .css, .dize (+ free tier: basic marking).
- Side toolbar: color picker, eraser, undo, stats, grid/scale settings.
- Toolbar can be made compact / translucent — key for small screens.
- Built-in pattern browser with previews.

## Pattern Keeper (Android) — PDF reference
- Reads PDF charts directly: detects grid and symbols automatically.
- Confirms our approach for the PDF module: rasterize → detect grid lines by
  color/coordinates → build cell model. We use iOS PDFKit for rasterization.

## Implications for our app
1. PDF is our priority input (Saga can't do it) → PDFKit + custom grid detection.
2. Core loop = mark by tap/drag + isolation + auto-next-color. Everything else
   is secondary polish.
3. iPhone-first: floating toolbar, large touch targets, haptics on mark.
