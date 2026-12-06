---
id: WM-245
title: >-
  Decide: buoys slide off (lower contact grip on marks), the last cause of stuck
  AI boats
status: Done
assignee:
  - '@buoys'
created_date: '2026-12-06 19:18'
updated_date: '2026-12-06 21:04'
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
- [x] #1 Owner decides; collisions.md and the core follow; pinned races measured
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 owner: do it.

Done on branch worktree-agent-a9660b5a091d5c262 (commit 0f9daba). collisions.md §4.3: a mark contact that is not a begin (the pair touched within CONTACT_GAP) is pressed and gets no impulse, only the push-out, so the hull scrapes along the buoy and off it; first touches bounce as before with FRICTION_MARK 0.2 (was 0.5). Course objects, obstacles, land and hull-to-hull unchanged; every contact still reported, so mark touches count for the rules. Core test collide §7 test 6: wm12 pressed on a 1.5 m mark by her drift (10 kn, let fly) clear in 7.8 s, by a 1 m/s stream clear in 7.2 s (before: over 58 s and 41 s). Pinned > 30 s, 40 races each (fleet7/9/10/12/16/21, match12, Solent ebb, flood): 6 -> 1 of 360; finishers 3046 -> 3046. The one left: fleet12 seed 31, a boat against a mark boat (course object, hard) at 19 kn. ai.md 15.1 has the table.

Full ctest (incl. ai_long) and every game/tests/run_*.sh green.
<!-- SECTION:NOTES:END -->
