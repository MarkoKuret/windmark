---
id: WM-240
title: 'Graphics: find why the game is heavy on an M5 MacBook Pro and cut the cost'
status: Done
assignee:
  - '@gfx-cost'
created_date: '2026-12-06 17:37'
updated_date: '2026-12-06 20:22'
labels:
  - beta
  - perf
  - graphics
dependencies: []
priority: high
ordinal: 255000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: the game pushes the M5 MacBook Pro hard while the graphics are not that good; current games (even in a browser) look more realistic and load the laptop less. Measure GPU and CPU frame time per pass and per feature on each tier (water, wakes, spray, shadows, SSAO, DOF, volumetric or cloud passes, sail cloth, post), find the big costs and what they buy on screen, cut or cheapen what does not pay, and set defaults so a MacBook runs cool. Headless measurement only; ask the owner before any windowed run.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Per-feature cost table per tier in PERFORMANCE.md, before and after
- [x] #2 Default tier on the M5 costs clearly less GPU time with no visible loss the owner objects to
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 (@gfx-cost): the owner's settings were tier H, render scale 100 % (every Retina pixel, a value from an older build's row) and no frame limit at 120 Hz ProMotion; the sea also ran the whitecap sums with the caps off (about as much again as its own shading). Fixed without a look change: 60 fps limit by default on Apple, integrated and Deck (version 1 files with the limit off take it once), 30 fps without focus, the sea skips the caps step when off (pixel-identical, 1.6 to 0.9 ms proxy on M at 1930x1206). Render scale back to Auto for version 1 files: a small look change, preview game/tests/previews/wm240_render_scale_crop.jpg. Cost table, before/after estimates, the windowed commands and the look options in PERFORMANCE.md 'Graphics cost on the M5'. Open: AC2 needs the owner's windowed check (python3 game/tests/perf_matrix.py --window --driver vulkan --resolution 3024x1964 --tiers M,H --reps 2) and his verdict on the render scale and on H vs M.

2026-12-06 owner: render scale Auto OK; High is fine on the M5, players can change settings; no windowed matrix needed.
<!-- SECTION:NOTES:END -->
