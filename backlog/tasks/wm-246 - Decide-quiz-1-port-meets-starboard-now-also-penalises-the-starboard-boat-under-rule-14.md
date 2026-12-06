---
id: WM-246
title: >-
  Decide: quiz 1 (port meets starboard) now also penalises the starboard boat
  under rule 14
status: Done
assignee:
  - '@buoys'
created_date: '2026-12-06 19:18'
updated_date: '2026-12-06 21:04'
labels:
  - beta
  - decide-later
  - marketing
dependencies: []
priority: medium
ordinal: 258000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
After WM-157 the engine correctly gives Kestrel rule 14 for holding course into a hard collision. Options: re-set the scenario so the boats only brush (recommended, keeps one clear answer), cut the clip before contact, or a two-part answer.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Owner picks; quiz_scenarios.md and the scenario follow
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 owner: re-set so the boats only brush.

Done (commit 251abea). Sirocco's at 2 m further along her course and her bear-away at 16.5 s to TWA 135: rule 10 at 18.40 s, a brush of Kestrel's stern at 19.95 s (closing 0.00 m/s, half a second), no rule 14; her 360 from the broad reach from 24 s, served 40.25 s; after 42 -> 27 (clip 47 s). scenario_test.gd checks the brush (< 0.5 m/s) and no second penalty; quiz_scenarios.md, data_format.md example and both shot files re-timed. The other three quiz scenarios did not move with the buoy change. Note: the brush window is narrow (about 15 cm of set-up), so any later contact or turn physics change may need another re-set.

Full ctest (incl. ai_long) and every game/tests/run_*.sh green.
<!-- SECTION:NOTES:END -->
