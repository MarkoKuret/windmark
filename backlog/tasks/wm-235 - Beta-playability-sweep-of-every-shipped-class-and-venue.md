---
id: WM-235
title: 'Beta: playability sweep of every shipped class and venue'
status: Done
assignee:
  - '@sweep'
created_date: '2026-12-06 17:28'
updated_date: '2026-12-06 21:01'
labels:
  - beta
  - playability
dependencies: []
priority: high
ordinal: 250000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Headless and preview sweep of every class x venue x wind band in a quick race against the AI: stuck or DNF AI boats, penalty deadlines missed, odd boat attitudes, camera clipping, HUD overlaps, wrong text. File each finding as a beta task with a ranked recommendation.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Sweep run and recorded; findings filed and ranked
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 owner: there are many more issues than the ones named; the sweep should look broadly (every class and venue, every menu and HUD state, every open task re-checked against main for staleness) and rank what it finds, not chase only the named examples.

2026-12-06 sweep (@sweep):
- Core: windmark_race_trace ai --course, 8 AI boats (levels Easy/Medium/Hard in turn), every class on every course (5 W/L + island for wm10/wm12), 6/12/20 kn at the venue's wind direction, seed 1: 111 races, all closed. No NaN/inf, no boat in land or out of venue bounds, no heel over limits, no sustained pinching. 72 of 888 boats did not finish: 58 at 6 kn (WM-247), 21.2 cascades to three pending (WM-248), penalties after finishing (WM-249), wm16/wm21 contact rates (WM-250), late big-boat starts (WM-259), 50 min island race at 6 kn (WM-256). 12 boats stopped 30 to 116 s, mostly light air (buoy pins, WM-245).
- Game: scenes/sail_test.tscn headless from a SceneTree driver, every class on every course at Typical weather plus 6 kn Custom (44 runs): no script or engine errors, results screen shown in every run, HUD banners and feed lines read.
- Previews: menu_preview_dump/menu_preview.py and race_hud_preview_dump/race_hud_preview.py, every screen and HUD state; no HUD block overlaps; venue picker trims Practice Waters (WM-251), results list clipped (WM-252), layout wraps (WM-258). The race HUD preview renderer failed on a sub-pixel bar (fixed).
- Text: no em dashes, no other game named, levels Easy/Medium/Hard everywhere; sail ids on the HUD (WM-253), dev tools reachable (WM-254), class character missing (WM-255), wording list (WM-257). Fixed: OCS-I line 'return round an end'.
- Open tasks re-checked against main; stale and done-in-code list in the sweep report.
<!-- SECTION:NOTES:END -->
