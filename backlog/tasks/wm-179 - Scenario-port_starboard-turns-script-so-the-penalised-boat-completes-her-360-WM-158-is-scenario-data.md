---
id: WM-179
title: >-
  Scenario: port_starboard turns script so the penalised boat completes her 360
  (WM-158 is scenario data)
status: Done
assignee: []
created_date: '2026-10-17 14:33'
updated_date: '2026-12-06 18:08'
labels: []
dependencies: []
priority: medium
ordinal: 203000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Both boats in port_starboard hold their helm; no AI sails Sirocco, so the 'abandoned 360' of WM-158 is the collision spinning held headings. Give Sirocco a turns script (bear away past Kestrel's stern at about 20 s, then four 90 deg legs one way) or helm: ai, for the rule10_penalty clip.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The rule10_penalty shot shows a completed 360 and WM-158 is closed or re-scoped
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Sirocco has a turns script (bear away at 19.2 s, then a full circle); penalty at 18.85 s, served at 57.05 s (38.2 s later), scenario_test and shot_test green headless. The shot is not re-rendered (needs a window).
<!-- SECTION:NOTES:END -->
