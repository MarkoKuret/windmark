---
id: WM-245
title: >-
  Decide: buoys slide off (lower contact grip on marks), the last cause of stuck
  AI boats
status: To Do
assignee: []
created_date: '2026-12-06 19:18'
updated_date: '2026-12-06 20:22'
labels:
  - beta
  - decide-later
  - physics
dependencies: []
priority: high
ordinal: 257000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-236 finding: the remaining pinned boats (about 1 race in 40, mostly wm12, wm16 and the Solent ebb) are held by the physics, not the AI: a boat stopped against a buoy with wind or tide pressing her onto it cannot steer (no speed) and cannot slide along it (the mark contact's grip). Every fixed helm and sail setting for 60 s failed to free her. Real buoys give and boats slide off. Recommendation: lower the mark contact grip (collisions.md first) so a pressed boat slides along the buoy; measure pins over 30 s before and after.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner decides; collisions.md and the core follow; pinned races measured
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 owner: do it.
<!-- SECTION:NOTES:END -->
