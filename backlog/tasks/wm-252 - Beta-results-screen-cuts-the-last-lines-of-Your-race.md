---
id: WM-252
title: 'Beta: results screen cuts the last lines of "Your race"'
status: To Do
assignee: []
created_date: '2026-12-06 20:59'
labels:
  - beta
  - menus
dependencies: []
priority: medium
ordinal: 264000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Menu preview race_end.jpg (1280 x 800, 8 boats): the Your race list (start, mark splits, places, penalties, top speed) runs under the buttons; the TOP SPEED line shows only its top half and nothing says the list scrolls. With two penalties and a 2-lap course it already overflows; a longer race or more penalties hides more. Also the PLACES line reads '-2 since the first mark'. Recommendation: put the splits in a compact two-column block or make the list scroll with a visible fade; write places as 'Lost 2 places since the first mark' / 'Gained 2 ...'.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 No Your race line is clipped at 1280 x 800 and in portrait with 3 penalties on the island course
<!-- AC:END -->
