---
id: WM-260
title: >-
  Decide: catamaran turns through a tack in under 2 s; give wmc a twin-hull
  turning radius?
status: Done
assignee: []
created_date: '2026-12-06 21:27'
updated_date: '2026-12-07 21:47'
labels:
  - decide-later
  - physics
dependencies: []
ordinal: 259000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-244: wmc turns about 50 deg/s at helm 0.6, so its tack takes under 2 s against 3 to 5 s on a real sport catamaran; its turning radius uses the monohull lateral-plane formula of tools/vpp. With a 4 s turn the model's tack costs 3 to 3.7 lengths, the sailing record's figure (about 4 lengths, Rod Davis); today 2.1 to 2.5. Fix: a twin-hull yaw damping in the VPP turning radius (changes how the cat steers everywhere, not just in tacks). Recommendation: yes, as its own task with a feel check.
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-07 owner: not now; keep as a task.

2026-12-07 owner: not important, removed.
<!-- SECTION:NOTES:END -->
