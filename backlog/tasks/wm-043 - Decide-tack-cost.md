---
id: WM-043
title: 'Decide: tack cost'
status: Done
assignee: []
created_date: '2026-09-25 16:33'
updated_date: '2026-12-06 21:02'
labels:
  - decide-later
dependencies:
  - WM-016.08
priority: low
ordinal: 54000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
From WM-027 and WM-044: at handling 1.0 a tack at 10 kn, helm 0.5, now costs wm7 0.29 boat lengths (9.25 s back to 90 %), wm12 0.16 L (11.1 s), wm12 at 16 kn only 0.02 L; boat.md 7.2 references say about 0.5 L for S and 0.25 L for L (old wording was 1 to 2 lengths). Is that the feel you want? Owner question, set aside on 2026-09-25: answer once the game runs (after WM-016.08, sail one boat).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner decided; spec and code updated to match
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-08 recommendation: tune toward the boat.md 7.2 references (about 0.5 L small boats, 0.25 L big boats); wm12 at 16 kn (0.02 L) is clearly too cheap. Physical fix in the VPP handling block, together with WM-067.

2026-12-06: closed after the WM-235 sweep (done in code or replaced: see WM-235 notes).
<!-- SECTION:NOTES:END -->
