---
id: WM-250
title: >-
  Beta: wm16 and wm21 AI fleets collide and get penalised four to five times as
  often as wm7
status: To Do
assignee: []
created_date: '2026-12-06 20:59'
labels:
  - beta
  - ai
dependencies: []
priority: medium
ordinal: 262000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-235 sweep (8 AI boats, 15 races per class over 5 courses and 3 winds): contacts per race wm16 7.5, wm21 5.3, wmc 4.5, wm12 3.7, wm10 3.1, wm9 1.6, wm7 1.3; penalties per race wm16 7.2, wm21 6.7 against wm7 1.4; boats not finishing wm16 18 %, wm21 18 %, others 2 to 7 %. The big boats turn and stop slowly, and the AI keeps the same clearances it uses in a 7 m sportsboat. A stranger picking the 52 footer or the 12 Metre sees a messy, penalty-heavy race. Recommendation: scale the AI's keep-clear look-ahead and clearance by the class's stopping distance and turn time (as WM-236 did for the penalty turn), check with the same sweep; wmc stays in WM-171.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 wm16 and wm21 contacts per race within 2x of wm12 in the same sweep
<!-- AC:END -->
