---
id: WM-168
title: 'Cat: wake and bow wave per hull'
status: Done
assignee:
  - '@claude'
created_date: '2026-10-17 10:47'
updated_date: '2026-11-08 17:13'
labels:
  - boats
  - wmc
dependencies: []
priority: high
ordinal: 192000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Wake and bow wave come from one centreline point, so on wmc they appear between the hulls. Needs water_render.md 5 update, native and reference code (about half a day).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Spec updated; each hull has its own wake and bow wave; monohulls unchanged
<!-- AC:END -->
