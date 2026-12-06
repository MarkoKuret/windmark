---
id: WM-258
title: >-
  Beta: setup pages wrap and centre values awkwardly (Start summary, Venue
  course line)
status: To Do
assignee: []
created_date: '2026-12-06 21:00'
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
- [ ] #1 No summary value wraps at 1280 x 800 for any class or venue
<!-- AC:END -->
