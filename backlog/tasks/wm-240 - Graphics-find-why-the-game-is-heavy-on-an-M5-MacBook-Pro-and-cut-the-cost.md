---
id: WM-240
title: 'Graphics: find why the game is heavy on an M5 MacBook Pro and cut the cost'
status: To Do
assignee: []
created_date: '2026-12-06 17:37'
labels:
  - beta
  - perf
  - graphics
dependencies: []
priority: high
ordinal: 255000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: the game pushes the M5 MacBook Pro hard while the graphics are not that good; current games (even in a browser) look more realistic and load the laptop less. Measure GPU and CPU frame time per pass and per feature on each tier (water, wakes, spray, shadows, SSAO, DOF, volumetric or cloud passes, sail cloth, post), find the big costs and what they buy on screen, cut or cheapen what does not pay, and set defaults so a MacBook runs cool. Headless measurement only; ask the owner before any windowed run.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Per-feature cost table per tier in PERFORMANCE.md, before and after
- [ ] #2 Default tier on the M5 costs clearly less GPU time with no visible loss the owner objects to
<!-- AC:END -->
