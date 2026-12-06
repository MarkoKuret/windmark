---
id: WM-259
title: >-
  Beta: AI starts late in the big boats (wm16 and wm21 cross the line 30 to 45 s
  after the gun)
status: To Do
assignee: []
created_date: '2026-12-06 21:00'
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
