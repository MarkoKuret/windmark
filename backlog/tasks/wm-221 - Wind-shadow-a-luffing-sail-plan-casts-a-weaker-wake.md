---
id: WM-221
title: 'Wind shadow: a luffing sail plan casts a weaker wake'
status: Done
assignee:
  - '@rules-fix'
created_date: '2026-11-08 17:25'
updated_date: '2026-12-06 20:22'
labels:
  - core
  - wind
  - ai
  - beta
dependencies: []
priority: medium
ordinal: 237000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
From WM-093: with the deeper, longer blanket, Expert and Pro AI fleets tangle more before the gun (about +0.15 contacts and +0.2 penalties per race, rule 11 and 21.2). A boat with sails let fly casts the full shadow today; a luffing rig really sheds a much weaker wake. wind_shadow.md 3 should scale depth with sail trim (drive), spec first.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 wind_shadow.md 3 scales the shadow with trim; Expert and Pro pre-start contacts back to the WM-093 before numbers; core tests green
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Done on the branch: wind_shadow.md 1.1 Trim, 2 luff_depth 0.25, 3 drive (trim_speed when the driving sail is eased past its optimum, else 1), 4 both zones scaled; Boat::shadow_drive; world and AI snapshots; tools/vpp emits luff_depth, all seven perf tables regenerated (only the new key changes); core tests (shadow 8.4, boat drive, perf validator). Measured (ai.md 15.1, levels Easy/Intermediate/Expert/Pro as on this branch): pre-gun bad air triggers halve; Pro pre-gun contacts 0.82 -> 0.64, penalties 1.05 -> 0.95 per race (200 races), back under the WM-093 before figures; Expert 0.83 -> 0.81 and 0.92 -> 0.92 (300 races), not back (its pre-start penalties are mostly rules 10 and 13, not blanket tangles). AC open for Expert: owner to decide whether to close this and take Expert pre-start tangles as an AI task.

2026-12-06 owner: close on the Pro result.
<!-- SECTION:NOTES:END -->
