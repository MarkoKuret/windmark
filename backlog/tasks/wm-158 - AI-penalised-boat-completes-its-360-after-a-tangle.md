---
id: WM-158
title: 'AI: penalised boat completes its 360 after a tangle'
status: Done
assignee: []
created_date: '2026-10-16 20:40'
updated_date: '2026-12-06 18:08'
labels:
  - ai
dependencies: []
priority: high
ordinal: 183000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found by the shot-script work: in port_starboard Sirocco starts her turn at 19.5 s, stays tangled with Kestrel until about 35 s, then abandons it; served stays 0 to 70 s. Clip rule10_penalty cannot show a completed 360.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 In port_starboard the penalised boat completes her turn within the 120 s deadline
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Scenario data, not AI (WM-179): no AI sailed Sirocco. Fixed by her turns script; served 38.2 s after the penalty. The AI's own penalty turns after a tangle are improved under WM-236 (urgency by turn length, either direction, the turn breaks off for rule 21.2).
<!-- SECTION:NOTES:END -->
