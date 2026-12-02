---
id: WM-222
title: >-
  Wakes: foam that grows with the speed, aerated lane, Kelvin waves in the wake
  buffer
status: Done
assignee: []
created_date: '2026-11-10 11:04'
updated_date: '2026-12-02 08:11'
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
- [x] #5 Owner checks the look and the frame time in the game
- [x] #6 Bow ribbon drawn along the hull while beside it (no detached bow wave in a turn); hull collar tried and dropped
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Owner sailed it in motion on 2026-11-10, 11-16 and 12-01, and chose on 2026-12-02 to keep the wake changes and the bow foam riding with the hull. Frame time: the session of 11-10 held the display rate on tier H at 3024 x 1898 (vsync on, wakes 0.25 ms of CPU a frame for 4 boats); GPU time was never measured. A hull collar was tried and dropped the same day (water_render.md §5).
<!-- SECTION:NOTES:END -->
