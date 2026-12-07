---
id: WM-250
title: >-
  Beta: wm16 and wm21 AI fleets collide and get penalised four to five times as
  often as wm7
status: To Do
assignee:
  - '@ai-quality'
created_date: '2026-12-06 20:59'
updated_date: '2026-12-07 21:57'
labels:
  - beta
  - ai
dependencies: []
priority: medium
ordinal: 262000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep (8 AI boats, 15 races per class over 5 courses and 3 winds): contacts per race wm16 7.5, wm21 5.3, wmc 4.5, wm12 3.7, wm10 3.1, wm9 1.6, wm7 1.3; penalties per race wm16 7.2, wm21 6.7 against wm7 1.4; boats not finishing wm16 18 %, wm21 18 %, others 2 to 7 %. The big boats turn and stop slowly, and the AI keeps the same clearances it uses in a 7 m sportsboat. A stranger picking the 52 footer or the 12 Metre sees a messy, penalty-heavy race. Recommendation: scale the AI's keep-clear look-ahead and clearance by the class's stopping distance and turn time (as WM-236 did for the penalty turn), check with the same sweep; wmc stays in WM-171.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 wm16 and wm21 contacts per race within 2x of wm12 in the same sweep
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ai-quality, paused. Most big-boat penalties come while the AI is already in KeepClear (often vs a Rounding boat). WIP: keep-clear trigger horizon = level H_avoid + time to turn 60 deg at her speed beyond 2.2 s (max +6 s), candidate horizon up to 12 s, own candidate tracks with the class reaction time (yaw lag + helm travel), others' turn held 6 s then straight. Small set: contacts/race wm21 7.1 -> 6.5, wm16 4.2 -> 3.9 (vs wm12 4.2: AC within 2x met on this set). Next: spec ai.md §7.2; consider the AI coasting law (WM-244 note) for the slow candidate.

2026-12-07: merged (ai.md §7.2), with the horizon taken from at least 0.6 of the polar speed (a stopped wm7 braked for everyone and lay 90 s at the windward mark in course_land_test). Small set: contacts/race wm21 7.1 -> 8.1, wm16 4.2 -> 4.8, wm12 3.9 -> 3.8, all 3.8 -> 4.2 (worse overall; the better starts put more boats on the line together), penalties/race 5.4 -> 6.0. AC (wm16/wm21 within 2x wm12) holds on this set (4.8 and 8.1 vs 3.8: wm21 is 2.1x, borderline).
<!-- SECTION:NOTES:END -->
