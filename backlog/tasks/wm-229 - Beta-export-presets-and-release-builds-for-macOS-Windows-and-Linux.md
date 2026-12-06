---
id: WM-229
title: 'Beta: export presets and release builds for macOS, Windows and Linux'
status: To Do
assignee: []
created_date: '2026-12-06 17:28'
updated_date: '2026-12-06 17:37'
labels:
  - beta
  - release
  - release-last
dependencies: []
priority: low
ordinal: 244000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
No export_presets.cfg exists and the GDExtension is built for macOS arm64 only (WM-016.20). The beta needs downloadable builds: macOS universal or arm64 + x86_64, Windows x86_64, Linux x86_64 (Steam Deck). Includes the core library per platform, generated boats in the pack, a version string, and a repeatable build script (CI or local).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 export_presets.cfg for the three platforms in the repo
- [ ] #2 One script builds all three packages from a clean checkout
- [ ] #3 Each package starts and finishes a headless quick race on its platform (or a VM)
<!-- AC:END -->
