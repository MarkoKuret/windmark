---
id: WM-248
title: >-
  Beta: rule 21.2 penalty cascades disqualify boats ("too many penalties")
  minutes into a race
status: To Do
assignee:
  - '@ai-quality'
created_date: '2026-12-06 20:58'
updated_date: '2026-12-07 21:57'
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ai-quality, paused. Key finding: of 172 rule 21.2 penalties in a 168-race sweep only 4 came while the AI was in its penalty turn. The engine sets turning_for_penalty for ANY turn of 2 deg/s held 0.5 s while a penalty is pending (a tack, a rounding, an avoidance turn), so a boat with a penalty pending loses her rights the moment she tacks or rounds (players too). Tried (not committed): rules.cpp taking_penalty() = turning_for_penalty && turn_tacks >= 1 && turn_gybes >= 1 (21.2 only once the turn has made its tack and gybe, which only a penalty turn does); 21.2 fell 78 -> 26 and DSQ for three pending 24 -> 7 (84 races), but rules 10/11/13 rose and two test_rules cases (rule 22 a boat doing a penalty turn hits another; 21.2 keep-clear pause) assume the old meaning. Needs an owner decision and a rules.md §9.3/§4 change first. Also WIP: a turn broken off for 21.2 resumes the same way (pen_broken, reusing the unused pen_seen_turning field), and keep-clear candidates that turn back >15 deg cost 15.

2026-12-07: owner approved the tightened form; done in rules.md §9.3/§4 and the engine: taking a penalty (21.2) only once the turn has gone 90° past its first tack or gybe (snapshot version 7, new t_cross). Small set: 21.2 penalties 78 -> 20, DSQ for three pending 27 -> 18 of 672 boats. Penalties under 10/11/13 rose (the same incidents judged under the ordinary rules). The banner text part of the recommendation was not done.
<!-- SECTION:NOTES:END -->
