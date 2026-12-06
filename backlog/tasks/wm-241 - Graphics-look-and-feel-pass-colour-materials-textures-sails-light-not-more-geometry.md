---
id: WM-241
title: >-
  Graphics: look and feel pass (colour, materials, textures, sails, light), not
  more geometry
status: To Do
assignee: []
created_date: '2026-12-06 17:37'
labels:
  - beta
  - graphics
dependencies: []
priority: high
ordinal: 256000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: the models lack detail, but more winches and lines will not fix it; it is the whole feel: colouring, texture files, sails, materials. Older sailing games on much older hardware look more realistic. Study what makes a sailing scene read as real (sea colour and reflection, hull paint and gloss, worn sailcloth with panels and seams, deck materials, light and haze, camera), write a short art direction with reference frames, then change materials and textures one step at a time with before/after previews. Cheap techniques (good textures, baked AO, roughness maps) over expensive passes; do it with the perf task.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Art direction note with before/after frames per step; owner approves each step
<!-- AC:END -->
