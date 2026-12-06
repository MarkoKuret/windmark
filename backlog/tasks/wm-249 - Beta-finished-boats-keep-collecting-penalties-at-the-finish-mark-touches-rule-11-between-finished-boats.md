---
id: WM-249
title: >-
  Beta: finished boats keep collecting penalties at the finish (mark touches,
  rule 11 between finished boats)
status: To Do
assignee:
  - '@ai-quality'
created_date: '2026-12-06 20:58'
updated_date: '2026-12-06 22:53'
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ai-quality, not in this batch (left for follow-up). Tried and reverted: rules engine does not judge a pair when both boats have finished, and the finished-boat autopilot runs avoid_objects and the rules overlay until cleared: post-finish penalties 26 -> 6 in 168 races; the 6 left are with boats still racing (rule 10/11 within 10 s of the finish), legit. A finished boat's pending penalty never disqualifies (deadline only checked while racing), so it only shows in the feed.
<!-- SECTION:NOTES:END -->
