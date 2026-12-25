# UI Plan (draft for user review)

Style: dark theme by default, chart-first minimalism, floating bottom toolbar,
large touch targets, haptic feedback on stitch marking.

## Screens

### 1. Pattern List
- Cards with thumbnail preview + progress (%).
- Search/sort; "+" import button (Files app picker: .pdf, .saga, .dize).

### 2. Stitching (main screen)
- Full-screen interactive grid; gestures: pinch-zoom, one-finger pan,
  double-tap = reset zoom, long-press cell = info popover (symbol, DMC, count).
- Top bar: pattern name, progress bar, "..." menu.
- Floating bottom toolbar (collapsible to a side strip):
  current color swatch (DMC number) | isolation toggle | eraser | undo |
  palette | tools (zoom, rotate, mask, restrict area).
- One-tap mark; drag = paint multiple stitches; haptic on mark.

### 3. Palette (bottom sheet)
- Per color: swatch, DMC number, stitch count, progress; tap = select,
  "Isolate" button, search by number, sort options.

### 4. Stats / Progress
- Overall progress (ring or bar), activity calendar (GitHub-style heatmap),
  stitches today / this week, stitches remaining.

### 5. Calculator
- Fabric (count + size), floss skeins needed, beads (if present in pattern).

## Not in scope for v1
Cloud sync, iCloud backup, AirDrop sharing, split-screen/iPad layout,
sprint timing, stitch-type layers, custom appearance settings, light theme.

## Open UI questions for the user
- Toolbar position: bottom (default) vs side strip?
- Isolation style: dim others vs hide others?
- Should the grid auto-center on the last marked cell when reopened?
