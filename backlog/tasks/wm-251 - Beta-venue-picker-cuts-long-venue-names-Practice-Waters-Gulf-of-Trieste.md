---
id: WM-251
title: 'Beta: venue picker cuts long venue names (Practice Waters, Gulf of Trieste)'
status: To Do
assignee: []
created_date: '2026-12-06 20:59'
updated_date: '2026-12-06 20:59'
labels:
  - beta
  - menus
dependencies: []
priority: high
ordinal: 263000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Menu preview (game/generated/menu_preview/race_venue.jpg): on the Venue step the picker shows 'PRACTICE WATE…' for the default venue, the first thing a new player sees after choosing a boat; 'GULF OF TRIESTE' has the same length and is cut too. The picker label is 234 px wide at 28 px bold caps with an ellipsis (menu_row.gd). Recommendation: shrink the picker text to fit (down to about 20 px) before trimming, and add a menus_test check that no picker value is trimmed for any venue or class.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every venue and class name shows in full on the Boat and Venue steps at 1280 x 800 and every UI scale
<!-- AC:END -->
