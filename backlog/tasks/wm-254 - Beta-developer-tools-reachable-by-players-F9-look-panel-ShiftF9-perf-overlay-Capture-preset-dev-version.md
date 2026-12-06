---
id: WM-254
title: >-
  Beta: developer tools reachable by players (F9 look panel, Shift+F9 perf
  overlay, Capture preset, 'dev' version)
status: To Do
assignee: []
created_date: '2026-12-06 20:59'
labels:
  - beta
  - menus
dependencies: []
priority: medium
ordinal: 266000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
F9 opens the look panel (scripts/dev/look_panel.gd) and Shift+F9 the frame-time overlay (perf_monitor.gd) in any build, with text like '(--aa)' and 'tier M and H'; Settings > Advanced lists 'Capture preset' (a clip capture tool) among player settings; the corner shows 'v0.1.0 dev' when a build is not stamped by tools/stamp_build.sh. Recommendation: the two panels and Capture preset only in debug builds or with --dev; the export (WM-229) stamps every build so 'dev' never ships.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A release export shows no dev panel on F9/Shift+F9, no Capture preset row and a stamped version
<!-- AC:END -->
