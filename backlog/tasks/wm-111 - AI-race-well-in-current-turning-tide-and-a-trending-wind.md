---
id: WM-111
title: 'AI: race well in current, turning tide and a trending wind'
status: In Progress
assignee:
  - '@ai-current'
created_date: '2026-10-06 08:27'
updated_date: '2026-12-06 17:28'
labels:
  - venues
  - ai
  - beta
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
Owner 2026-10-06: the AI may know everything (tidal stream everywhere, the briefing trend) in every weather mode, Random included. No separate Stream tag.
<!-- SECTION:NOTES:END -->
