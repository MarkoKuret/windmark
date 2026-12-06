---
id: WM-221
title: 'Wind shadow: a luffing sail plan casts a weaker wake'
status: To Do
assignee: []
created_date: '2026-11-08 17:25'
updated_date: '2026-12-06 17:28'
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
