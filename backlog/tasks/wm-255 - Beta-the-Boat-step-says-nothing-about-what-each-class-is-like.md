---
id: WM-255
title: 'Beta: the Boat step says nothing about what each class is like'
status: Done
assignee:
  - '@ui-polish'
created_date: '2026-12-06 20:59'
updated_date: '2026-12-06 21:44'
labels:
  - beta
  - menus
dependencies: []
priority: low
ordinal: 267000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The Boat step shows name, the size lineup, length, sail area, crew and kite; nothing tells a stranger that wm7 is the easy, quick sportsboat, that wm16 and wm21 are heavy and slow to tack and turn (penalties take long, WM-247), or that wmc is a catamaran that sails differently. Seven classes with numbers only is a hard first choice. Recommendation: one plain line per class in the class file (character and who it suits, e.g. 'Light planing sportsboat: quick, forgiving, the one to start with'), shown under the facts; mark wm7 as the suggested first boat.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Each class shows a one-line character on the Boat step
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ui-polish: one muted line under the class picker from the string table (class.character.<id>); wm7's says it is the one to start with. This reverses the 2026-11-10 'no sentence describing the class' line of menus.md §1.1 (owner to confirm).
<!-- SECTION:NOTES:END -->
