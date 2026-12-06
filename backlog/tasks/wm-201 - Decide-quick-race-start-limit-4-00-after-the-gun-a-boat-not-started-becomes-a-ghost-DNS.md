---
id: WM-201
title: >-
  Decide: quick race start limit (4:00 after the gun a boat not started becomes
  a ghost, DNS)
status: Done
assignee: []
created_date: '2026-11-07 18:05'
updated_date: '2026-12-06 20:22'
labels:
  - playability
  - decide-later
  - beta
dependencies: []
priority: medium
ordinal: 218000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
race.md §4.4: a boat that has not started 4:00 after the start signal scores DNS and becomes a ghost, which ends the player's race with the results screen. Online this stops a boat hiding behind the line; offline, in a first race, a player fumbling the start for four minutes loses the race without warning. Options: (a) keep 4:00 and warn her at 1:00 and 0:30 before it ('Start within 1:00 or score DNS'); (b) a longer limit in a quick race (10 min, like finish_window off and the P flag); (c) no limit offline. An OCS boat is released onto the course at the limit either way (race.md §4.3).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Owner decides; race.md §4.4 and menus.md §1 updated
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-08 recommendation: option (a): keep 4:00 and warn at 1:00 and 0:30 before the limit.

2026-12-06 owner: option (a), keep 4:00 with warnings at 1:00 and 0:30 (WM-205 built the warnings).
<!-- SECTION:NOTES:END -->
