---
id: WM-247
title: >-
  Beta: light-air penalty turns miss the 120 s deadline (1 in 5 AI boats
  disqualified at 6 kn)
status: To Do
assignee:
  - '@ai-quality'
created_date: '2026-12-06 20:58'
updated_date: '2026-12-07 21:57'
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ai-quality, paused (branch worktree-agent-a63991d9c333a312c, WIP commit 77556ae, spec not updated). Findings: wm21 at 6 kn turned at helm 0.6 from ~0.8 m/s, ~100 s per 360; the engine tracker also resets a turn slower than 2 deg/s for 3 s, which big slow boats hit. Done in WIP: AiPolar measures each class's 360 at load (beam reach, helms 0.6/0.8/1.0, fastest kept, also from half and a fifth of the entry speed, tracker stall emulated): wm21 6 kn 40 s from full speed, 62 s from half, 86 s from a fifth; wm7 19 s. AI uses that helm, builds speed on a reach only when that is quicker (build_time from the accel tables; in light air it rarely pays: wm21 needs ~26 s to gain 0.6 m/s), urgency from the measured time and every pending penalty's deadline, pre-start prep reach on the present tack. Measured: late DSQ barely moves (6 kn, 4 big classes, 64 races: base 127, WIP 101 of 512 boats). Time with a pending penalty at 6 kn: 53 % turning, 13 % rounding, 11 % keeping clear; serve takes 50 to 90 s median. Main cause left: penalties come when boats are slow and in crowds, then turns at 1 m/s are slow and get interrupted. Next: reduce light-air penalties (most are rule 11/10 while KeepClear against a Rounding boat), keep way on with a penalty pending (no let-fly brake), then re-measure; AC 5 % is far off.

2026-12-07: merged in its spec form (ai.md §3.1, §7.6). Small set (84 races): late DSQ 45 -> 40, at 6 kn 36 -> 31 of 224 boats (14 %); AC (5 % per class) not met; AC#2 (player 360 at 6 kn) holds from full speed (wm21 40 s, wm16 29 s measured).
<!-- SECTION:NOTES:END -->
