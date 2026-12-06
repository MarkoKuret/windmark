---
id: WM-242
title: >-
  Rules: mark-room path turns a stopped entitled boat's hull onto the path at
  once
status: To Do
assignee: []
created_date: '2026-12-06 18:24'
labels:
  - beta
  - rules
dependencies: []
priority: medium
ordinal: 244000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found while reading AI fleet verdicts for WM-157/177/221 (race_trace ai --seed 1, Intermediate fleet: t 621 s boat 1 and t 693 s boat 7 each penalised 18.2 towards boat 2, who lay pinned against the shore near the mark at 0 to 0.2 m/s, 6 to 7 m abeam of them). Rules::along_path (core/src/rules/rules_geom.cpp) places the entitled boat's hull on her mark-room path with the path's heading from the first sample on, and moves her at least 0.5 m/s. A boat stopped or pointing well away from her path is swung round in place, so her swept hull covers water she could never reach in 4 s, and a boat passing her clear gets Room false and an 18.2 penalty. A sailor sees a penalty for sailing past a boat stuck on the shore. Recommendation: in along_path start from the boat's own heading and turn onto the path at her turn rate (boat.md 5.9), and for a boat under about 0.5 m/s hold her pose (she is not sailing to the mark, rules.md 7.4); spec first (rules.md 7.4), a core test with a stopped entitled boat at 90 degrees to her path and a boat passing 3 m off, then re-run the seed above.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 rules.md 7.4 says how the path starts from a boat's heading and speed
- [ ] #2 A core test: a boat passing 3 m from a stopped entitled boat gets no 18.2
<!-- AC:END -->
