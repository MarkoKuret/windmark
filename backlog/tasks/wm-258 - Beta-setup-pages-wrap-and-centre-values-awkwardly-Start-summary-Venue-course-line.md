---
id: WM-258
title: >-
  Beta: setup pages wrap and centre values awkwardly (Start summary, Venue
  course line)
status: Done
assignee:
  - '@ui-polish'
created_date: '2026-12-06 21:00'
updated_date: '2026-12-06 21:44'
labels:
  - beta
  - menus
dependencies: []
priority: low
ordinal: 270000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Menu previews race_start.jpg and race_venue.jpg (1280 x 800): the Start summary's value column is narrow, so 'Windmark 7 / Sportsboat' and 'Windward-leeward, 2 / laps' break over two lines while the left half of the column is empty; on the Venue step the single course name is centred under a left-aligned COURSE header. Bindings show '-' for some empty slots and nothing for others. Recommendation: widen the summary value column (labels are short), left-align the course line, one empty-slot mark.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 No summary value wraps at 1280 x 800 for any class or venue
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ui-polish: Start summary as small caps label over value (as the Boat step's key numbers), so no value wraps (menus_test checks every class on every venue at 1280 x 800); Venue step course line left-aligned under its heading, its arrow in the row padding so it does not move. Kept: the bindings' '-' shows on the focused row only (an empty slot to pick), by design.
<!-- SECTION:NOTES:END -->
