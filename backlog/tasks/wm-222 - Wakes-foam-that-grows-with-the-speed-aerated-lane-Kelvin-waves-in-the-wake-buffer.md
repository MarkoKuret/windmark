---
id: WM-222
title: >-
  Wakes: foam that grows with the speed, aerated lane, Kelvin waves in the wake
  buffer
status: In Progress
assignee: []
created_date: '2026-11-10 11:04'
updated_date: '2026-11-10 11:49'
labels:
  - water
dependencies: []
ordinal: 238000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-11-10: the wake and the boat's waves are needed to feel the speed, without a significant performance cost. Spec: water_render.md §5 (Speed, Wake foam, Wake waves).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Foam strength and life grow with the speed ratio (native and reference alike)
- [x] #2 Aerated-water lane under the turbulent wake, fresh foam off bow and transom
- [x] #3 Wake buffer carries Kelvin's pattern from the bow ribbons only (half the buffer draws)
- [x] #4 Headless water, native wake and boat shadow tests pass; native cost per boat unchanged
- [ ] #5 Owner checks the look and the frame time in the game
- [x] #6 Bow ribbon drawn along the hull while beside it (no detached bow wave in a turn); hull collar tried and dropped
<!-- AC:END -->
