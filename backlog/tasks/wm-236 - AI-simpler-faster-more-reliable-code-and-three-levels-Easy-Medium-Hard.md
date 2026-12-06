---
id: WM-236
title: 'AI: simpler, faster, more reliable code, and three levels (Easy, Medium, Hard)'
status: In Progress
assignee:
  - '@ai-rework'
created_date: '2026-12-06 17:37'
updated_date: '2026-12-06 17:37'
labels:
  - beta
  - ai
dependencies: []
priority: high
ordinal: 251000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: AI boats that get stuck need improvement; the AI can likely be coded simpler and nicer and perform better; only three difficulty settings: Easy, Medium, Hard (now Easy, Intermediate, Expert, Pro).

Spec first (ai.md 13 levels, menus.md, networking.md AI fill mapping, race.md where levels appear), then code. Map out the current AI, find what can be removed or merged without worse racing, fix the stuck and pinned cases at their root (WM-228, WM-130 AC2, WM-091 reach loop, WM-111 tide, WM-158 penalty turn after a tangle). Measure before and after over many seeds: finished, DNF, pinned > 30 s, contacts, penalties, AI us/tick. Boat physics unchanged here (see the gybe cost task).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 ai.md and the menus spec describe three levels; old saves and settings with level 2 or 3 map cleanly
- [ ] #2 AI code smaller or simpler with the measured cost per tick no worse
- [ ] #3 No boat pinned over 30 s in the measured seed sweep, every class, ai_long green
<!-- AC:END -->
