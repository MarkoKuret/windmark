---
id: WM-248
title: >-
  Beta: rule 21.2 penalty cascades disqualify boats ("too many penalties")
  minutes into a race
status: To Do
assignee: []
created_date: '2026-12-06 20:58'
labels:
  - beta
  - ai
  - rules
dependencies: []
priority: high
ordinal: 260000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep: 86 of 487 penalties in 111 AI races are rule 21.2 (a boat taking a penalty keeps clear), the third most common after rules 11 and 10. A boat starts its 360 among other boats, fouls one, then a second, and reaches three pending penalties: 26 boats disqualified at once ('X disqualified, too many penalties' in the feed), 16 of them at 6 kn. In a game run (wm7, example_wl, Hard) Larus took rule 31, then two 21.2 within 14 s and was out at 7:30. The player sees AI boats vanish as ghosts for no visible reason, and a penalised player turning in traffic gets the same. Recommendation: AI waits for clear water before it turns (it has the 120 s; the turn-time-aware start of WM-236 already exists, add 'no boat within about 3 lengths ahead or to leeward'); then show the 21.2 reason in the penalty banner so a player understands why a second penalty came.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Sweep of 111 races: 21.2 under 5 % of penalties and no 'too many penalties' DSQ from 21.2 alone
<!-- AC:END -->
