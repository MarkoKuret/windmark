---
id: WM-111
title: 'AI: race well in current, turning tide and a trending wind'
status: In Progress
assignee:
  - '@ai-current'
created_date: '2026-10-06 08:27'
updated_date: '2026-12-06 19:06'
labels:
  - venues
  - ai
dependencies:
  - WM-107
  - WM-108
priority: medium
ordinal: 148000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The AI has never raced in current or a steady wind rotation. Check and fix laylines with current, tide turn mid-race, and a veering sea breeze.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Full AI fleet races finish at the Solent and Fremantle with no boats stuck or overstanding by large margins
- [x] #2 ai_long tests cover one current venue
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
WM-236 sweep, 200 races each, three levels: Solent flood 99.5 % finished, 5 races with a boat pinned > 30 s; ebb 98.8 %, 12; slack 99.2 %, 3; Fremantle 99.2 %, 4 (before 1, 10, 2, 2). Remaining pins are boats held on a buoy by the stream; AC1 still open.
<!-- SECTION:NOTES:END -->
