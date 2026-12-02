---
id: WM-227
title: 'Running attitude: the hull sinks and trims with its speed (trial on wm7)'
status: In Progress
assignee: []
created_date: '2026-11-10 12:10'
updated_date: '2026-12-02 08:11'
labels:
  - physics
dependencies: []
ordinal: 243000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-11-10: the boat looks disconnected from the water, the stern often in the air downwind; a real hull digs a hole for itself. boat.md §5.6: optional speed_rise and speed_trim tables, written by the VPP for a class with hull.running_attitude. Trial on wm7 only.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Core reads speed_rise and speed_trim (optional, absent 0); spec and tests
- [x] #2 VPP writes them for a class with hull.running_attitude; wm7 opted in and regenerated
- [x] #3 Downwind the wm7 stern stays in the water (probe: never more than 0.1 m clear)
- [ ] #4 Owner checks wm7 in motion and decides: all classes, retune, or drop
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Owner 2026-11-10 on the first setting: too low and too deep, bow up downwind unnatural without a feeling of speed, sea in the cockpit. Retuned to half; on 2026-12-02 the owner chose not to keep it on main. Not merged: the retuned trial is on branch wm7-running-trim (commit 8a0d1d9, with the WM-222 work under it).
<!-- SECTION:NOTES:END -->
