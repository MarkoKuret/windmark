---
id: WM-228
title: >-
  AI: boat pinned on a mark on her lee bow never gets off (ai_races seed 1,
  stuck 670 s)
status: Done
assignee: []
created_date: '2026-11-10 12:24'
updated_date: '2026-12-06 19:06'
labels:
  - ai
dependencies: []
priority: high
ordinal: 242000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
With the performance tables of WM-223 the ai_races fleet test (label ai_long) fails stuck_max <= 60: seed 1, boat 2 (Intermediate, wm7) crawls into the windward mark at 0.3 m/s in a rounding (touch at t 243.8 s), stops with the mark on her port (lee) bow at TWA about 50 on starboard, and stays there to the end (DNF). The escape of ai.md 6.5 cycles: let fly with the helm to luff turns her up to TWA 40 and stalls (no way on), the helm the other way does nothing, sails drawing lets her fall off 2 deg/s to TWA 60 where the bow presses on the mark and the drive from rest does not beat the contact friction; then the cycle repeats. The low-speed tables changed by 3 to 6 % only (drift, accel_rest, decel), so the state is the AI's, reached by chance on this seed. Tried and not enough: progress from 5 deg of turn in the sails-drawing mode. Ideas: hold the luff until head to wind for the sternway, or back off under a backed jib. Trace: AI_DEV=1 AI_SEED=1 AI_TRACE=file windmark_ai_race_tests -tc='ai dev: one race of 10 Intermediate boats'.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 ai_races passes with the WM-223 tables (stuck_max <= 60 on seeds 1 to 5)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Root cause: the pinch-and-let-fly fallback held her at 0.5 m/s beside the mark until the drift put her on it head to wind, a state no control leaves (probed every fixed control 60 s). No let fly with the mark to leeward (ai.md 6.4). ai_races passes: stuck max 15 s on seeds 1-5 (was 670). WM-236.
<!-- SECTION:NOTES:END -->
