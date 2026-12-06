---
id: WM-249
title: >-
  Beta: finished boats keep collecting penalties at the finish (mark touches,
  rule 11 between finished boats)
status: To Do
assignee: []
created_date: '2026-12-06 20:58'
labels:
  - beta
  - ai
  - rules
dependencies: []
priority: medium
ordinal: 261000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep: 18 penalties in 111 races came after the penalised boat had finished: rule 31 touches of the finish marks and rule 11 between two boats that had both finished, while the finished-boat autopilot (845f8d9) holds them near the line. They show in the feed ('Tern penalised, rule 31') after the boat's result, and parked boats crowd the boats still finishing. Effect on results not checked. Recommendation: the finished-boat autopilot sails clear of the finish marks and the line's approach before stopping (race.md 6.2), and the rules engine ignores incidents between two boats that have both finished and cleared (RRS definition of racing).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Sweep: no penalty on a boat after her finish
<!-- AC:END -->
