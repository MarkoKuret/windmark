---
id: WM-261
title: 'AI: penalty-turn clear-water test predicts the turn''s speed loss'
status: To Do
assignee:
  - '@ai-quality'
created_date: '2026-12-06 21:27'
updated_date: '2026-12-06 22:53'
labels:
  - ai
  - beta
dependencies: []
priority: medium
ordinal: 260000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-244 made a 360 lose more speed (the hull's own laws). Over 63 AI_DEV races rule 21.2 penalties (a boat taking a penalty fouls another) rose 95 to 134 and disqualifications 65 to 82 of 630 boats, mostly pile-ups at marks; the clear-water test of ai.md 7.6 predicts the turn at constant speed over 6 s. Predict it with the speed it loses (or the measured turn time of AiPolar) and check 21.2 and DSQ counts against the WM-244 numbers in ai.md 3.1.
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 @ai-quality, paused. WIP: penalty_turn_blocked now predicts the own hull on AiPolar's measured 360 track, stretched in time by the measured turn time from her present speed, over the whole turn up to 15 s (others: present motion, turn held 3 s then straight). No clear effect on 21.2 counts measurable: almost all 21.2 come from the tracker counting ordinary turns (see WM-248).
<!-- SECTION:NOTES:END -->
