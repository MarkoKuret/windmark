---
id: WM-256
title: >-
  Beta: round-the-island race lasts 50 minutes in light air, and nothing says
  how long a race will take
status: Done
assignee:
  - '@ui-polish'
created_date: '2026-12-06 20:59'
updated_date: '2026-12-06 21:44'
labels:
  - beta
  - courses
  - menus
dependencies: []
priority: low
ordinal: 268000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep: practice_waters/island_port (wm10, wm12) takes the leader 21 to 28 min at 12 to 20 kn (target 30) but 42 to 49 min at 6 kn, the last boat 51 to 53 min; the island course has no wind-scaled legs. The windward-leeward courses at 6 kn run 14 to 18 min for the leader against 10 to 16 min targets (the 0.5 to 2.0 scale clamps). Light air comes up in Surprise weather and Custom. The setup never shows an expected race time. Recommendation: show 'about N min' on the Start step from the course and the wind (the core's t_est), and for the island course drop to one lap or a shorter loop under 8 kn.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The Start step shows an expected race time within 20 % of the sweep's leader time
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ui-polish: Start step 'Duration  about N min' (or 'about A to B min' over the venue's wind range) from RaceEstimate: the course legs at the class's vpp.vmg speeds, scaled as courses.md §6.3; fitted to windmark_race_trace ai --course (every class and course at 6/9/12/16/20 kn): within 18 % on scaled courses, 10 % on the island. The island light-air course length is filed as WM-262 (Decide).
<!-- SECTION:NOTES:END -->
