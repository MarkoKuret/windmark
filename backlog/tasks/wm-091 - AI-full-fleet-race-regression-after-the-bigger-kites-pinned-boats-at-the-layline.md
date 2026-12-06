---
id: WM-091
title: >-
  AI: full fleet race regression after the bigger kites, pinned boats at the
  layline
status: Done
assignee: []
created_date: '2026-10-04 23:09'
updated_date: '2026-12-06 19:06'
labels:
  - core
  - ai
dependencies: []
priority: medium
ordinal: 120000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
After the sails merge (WM-090: kites 13 % larger, data/perf regenerated) the long test 'full AI race: a fleet with collisions and rules races to the close' (seed 33, 10 boats, wm7 and wm12) finishes 6 of 10 (needs 8). Find the cause with evidence (old vs new perf, same seed and a seed sweep), fix the root cause in the AI or the data, spec first; keep determinism and the float rules; do not weaken the test or change its seed.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Cause found with evidence (telemetry of the race, old vs new perf, seed sweep)
- [x] #2 Root cause fixed, spec updated first (ai.md)
- [x] #3 Full AI race test passes (8 or more of 10 finish), bit-identical twice
- [x] #4 Quick and long core tests and the ai_long fleet runs pass; ai.md 15 measurements recorded before and after
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Reach past the layline: a racing boat with way on tacks instead of looping (ai.md 4.2), WM-236.
<!-- SECTION:NOTES:END -->
