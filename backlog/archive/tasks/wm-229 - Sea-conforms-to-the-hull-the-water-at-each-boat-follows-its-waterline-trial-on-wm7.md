---
id: WM-229
title: >-
  Sea conforms to the hull: the water at each boat follows its waterline (trial
  on wm7)
status: To Do
assignee: []
created_date: '2026-11-16 12:40'
updated_date: '2026-12-01 19:28'
labels:
  - water
dependencies: []
ordinal: 244000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-11-10/16: water sticks to a boat and the hull digs a hole for itself; the boat looks disconnected, stern in the air or sea in the cockpit (boat.md §5.6: the stern swings ±0.2 m against the short waves, no fixed attitude ends both). Near each boat the drawn sea's height blends toward the hull's own waterline; foam and detail stay in the water (nothing travels with the boat: the hull collar was rejected, water_render.md §5).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Spec first: water_render.md section for the conforming sea (formula, tiers, cost)
- [ ] #2 Sea shader, wake drape and CPU sea height share one conform function; nearest boats only
- [ ] #3 Probe: wm7 running in 16 and 22 kn, stern never clear by more than 0.1 m and cockpit floor under the sea under 1 % of the time
- [ ] #4 Offline before/after renders (quarter, chase, aerial) and headless tests pass; sea cost measured
- [ ] #5 Owner checks it in motion
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Owner, 2026-12-01, after an A/B in motion (wm7, 22 kn, same seed, with the conform then without): the run without it was better; with it the sea was in the cockpit and nothing else was visibly better. Verdict: not worth it. Built on branch sea-conform (commit b424e71), not merged.
<!-- SECTION:NOTES:END -->
