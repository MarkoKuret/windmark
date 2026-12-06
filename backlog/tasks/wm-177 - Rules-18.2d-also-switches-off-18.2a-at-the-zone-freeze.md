---
id: WM-177
title: 'Rules: 18.2(d) also switches off 18.2(a) at the zone freeze'
status: Done
assignee:
  - '@rules-fix'
created_date: '2026-10-17 14:33'
updated_date: '2026-12-06 19:05'
labels:
  - beta
dependencies: []
priority: medium
ordinal: 201000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The 'also' of WM-156: when the mark-room status is frozen at the zone, the same exemption test as the (c) branch applies to (d). Core rules.cpp with a test like the 18.2(b) one.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A core test shows 18.2(a) ends at the zone freeze when (d) applies
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
rules.md 7.3.4: the 18.2(d) exemption (inside overlap from clear astern or by tacking to windward, outside boat unable since it began) is judged from the tick the overlap begins, before the zone too, followed each tick while the outside boat stays unable (PairState d_unable, d_mark, in the snapshot); while it holds neither the status at the zone nor 18.2(c) gives a duty; when it ends the inside boat is entitled from then. Core test: rules 18.2(d) at the zone (both from-astern cases).
<!-- SECTION:NOTES:END -->
