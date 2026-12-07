---
id: WM-036
title: 'Decide: furl_radius only for furling sails'
status: Done
assignee: []
created_date: '2026-09-25 15:50'
updated_date: '2026-12-07 21:47'
labels:
  - decide-later
dependencies:
  - WM-016.08
priority: low
ordinal: 32000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
boatgen writes furl_radius in the look block of every jib, genoa and code zero (sail_visuals.md section 4 table). Write it only for sails with furling: true? Owner question from WM-029, set aside on 2026-09-25: answer once the game runs (after WM-016.08, sail one boat).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner decided; spec and boatgen updated to match
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-08 recommendation: yes, write furl_radius only for sails with furling: true (cleaner data, no look change).

2026-12-07 owner: keep as is, nothing new to implement.
<!-- SECTION:NOTES:END -->
