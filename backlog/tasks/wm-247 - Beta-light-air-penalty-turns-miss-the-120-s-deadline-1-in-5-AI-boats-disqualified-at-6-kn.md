---
id: WM-247
title: >-
  Beta: light-air penalty turns miss the 120 s deadline (1 in 5 AI boats
  disqualified at 6 kn)
status: To Do
assignee: []
created_date: '2026-12-06 20:58'
labels:
  - beta
  - ai
dependencies: []
priority: high
ordinal: 259000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep (race_trace, 8 AI boats of mixed levels, every class on every course, 6/12/20 kn, seed 1): at 6 kn 58 of 296 AI boats (20 %) do not finish, against 8 (3 %) at 12 kn and 6 (2 %) at 20 kn. 41 of the 6 kn DSQs are 'penalty not taken within 2 minutes' (44.2-late), 16 are three penalties pending. By class at 6 kn: wm16 19 of 40 boats, wm21 13, wm10 9, wmc 6, wm12 6, wm7 2, wm9 2. Pattern in the telemetry: the boat starts its 360 slowly from a reach or beat, stalls head to wind at 0 to 0.5 m/s for 20 to 40 s (wait reasons 3/4/6 in pen_wait), then runs out of time. 9 boats penalised before the gun are disqualified 20 to 60 s after it. A player in a heavy boat in light air meets the same clock. Recommendation: AI bears away to build speed and turns at once (WM-172 option a, for every class, light air first); then check a human can finish a wm16 and wm21 360 at 6 kn inside 120 s, and if not take WM-172 option b (deadline from the class turn time).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 6 kn sweep: AI DSQ for late penalties under 5 % of boats in every class
- [ ] #2 A scripted player 360 in wm16 and wm21 at 6 kn completes inside the deadline, or the deadline follows the class
<!-- AC:END -->
