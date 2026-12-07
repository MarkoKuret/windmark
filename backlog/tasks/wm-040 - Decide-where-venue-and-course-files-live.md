---
id: WM-040
title: 'Decide: where venue and course files live'
status: Done
assignee: []
created_date: '2026-09-25 15:52'
updated_date: '2026-12-07 21:47'
labels:
  - decide-later
dependencies:
  - WM-016.08
priority: low
ordinal: 36000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Venue physics files are in data/venues/, course files in game/data/courses/<venue>/. Keep them split or put them together? Owner question from WM-026, set aside on 2026-09-25: answer once the game runs (after WM-016.08, sail one boat).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner decided; spec and code updated to match
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-08 recommendation: keep split: physics in data/venues (core reads it), courses in game/data/courses (front end).

2026-12-07 owner: keep split.
<!-- SECTION:NOTES:END -->
