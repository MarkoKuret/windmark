---
id: WM-253
title: >-
  Beta: HUD names sails by their file ids (A 2, Spin, Code 0) instead of Kite
  and Code zero
status: To Do
assignee: []
created_date: '2026-12-06 20:59'
labels:
  - beta
  - hud
dependencies: []
priority: medium
ordinal: 265000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
hud_values.gd:164 (sail strip), hud.gd:679-682 (_sail_name) and race_hud_marks.gd:235 (sail hint) show the sail id through capitalize(): the same asymmetric kite is 'A 2' on wm10/wm12/wm16, 'Kite' on wm7/wm9 and 'Spin' on wm21; code0 gives 'Code 0'. The menus and hud.md (example 'Code zero +6 %') say Kite, Code zero, Jib, Genoa. Recommendation: one display name per sail type (jib, genoa, code zero, kite) in HudFormat, or a display name per sail in the class files; the sail hint and the strip use it.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every class shows Jib/Genoa, Code zero and Kite on the strip and in the hint
<!-- AC:END -->
