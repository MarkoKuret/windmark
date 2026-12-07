---
id: WM-042
title: 'Decide: collision feel along shore and marks'
status: Done
assignee: []
created_date: '2026-09-25 16:14'
updated_date: '2026-12-07 21:47'
labels:
  - decide-later
dependencies:
  - WM-016.08
priority: low
ordinal: 38000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
From WM-008, with the spec constants: a boat held on course 45 deg into the shore slides along it at only about 0.3 m/s (10.8 m in about 38 s) and never goes more than 3 cm in; a mark graze with friction 0.5 costs about 0.75 m/s of forward speed. Keep, or tune FRICTION constants in collisions.md 4? Owner question, set aside on 2026-09-25: answer once the game runs (after WM-016.08, sail one boat).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner decided; spec and code updated to match
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-08 recommendation: keep the current friction constants; sliding along the shore and a small speed loss on a mark graze feel right and are physical.

2026-12-07 owner: keep as is (buoys give since WM-245).
<!-- SECTION:NOTES:END -->
