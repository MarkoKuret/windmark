---
id: WM-259
title: >-
  Beta: AI starts late in the big boats (wm16 and wm21 cross the line 30 to 45 s
  after the gun)
status: To Do
assignee:
  - '@ai-quality'
created_date: '2026-12-06 21:00'
updated_date: '2026-12-07 21:57'
labels:
  - beta
  - ai
dependencies: []
priority: high
ordinal: 271000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep, time from the gun to each AI boat's start (race split 0), median per class: wm7 8 s, wmc 7 s, wm10 10 s, wm9 11 s, wm12 15 s, wm16 29 s, wm21 37 s; 54 of 113 wm16 and 62 of 112 wm21 starts are more than 30 s late, worst 213 s. Levels do not order: Hard wm21 at 6 kn has a median of 110 s, Hard wm21 at 12 kn 66 s. In a game run (wm16, Practice Waters, Medium) the feed said '2 boats started' 30 s after the gun. The start is the most watched moment of a race and a stranger sees the 52 footer and the 12 Metre fleets hang back. Likely cause: the time-to-line and burn estimate uses small-boat acceleration and turn rates, so heavy boats set up too far back or bear away too late. Recommendation: build the AI's approach from the class's acceleration and turn tables (as the penalty turn already uses its own turn time), then rerun the start split check per class and level.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Sweep: median start within 10 s of the gun for every class, Hard no later than Easy
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ai-quality, paused. Causes found (wm16/wm21 late starts): (1) hover loops 'never tack' -> a wm21 gybe loop at the gentle helm takes 30 s and 100 m to leeward, twice when the -75 s spot reassignment moves S; (2) time_to_spot assumed the short turn at full helm, capped at 8 s; (3) on a pin-biased 250 m line (12 L for wm21) boats end below the starboard layline of a spot near the pin and sail past the end, then loop round. WIP: turn time the way the helm turns (port: bear away) at the gentle helm, no cap; spot out of reach on starboard -> beat up to it (go time adds two measured tacks); before the gun a hovering boat with way on may tack; after the gun in the band, take the other tack when this one meets the line beyond the end. Small set (84 races): median start wm21 54 -> 26 s, wm16 34 -> 20 s, overall 12 -> 10 s; Hard wm21 still ~30 s. Next: spec ai.md §5.4-5.7, check OCS rate (rose for wm21), Hard not later than Easy.

2026-12-07: merged (ai.md §5.4-5.7). Small set: median start wm21 54 -> 26 s, wm16 34 -> 20 s, all 12 -> 10 s; starts > 30 s late 204 -> 154. AC not met: wm21 Hard median 33 s, wm16 17 s.
<!-- SECTION:NOTES:END -->
