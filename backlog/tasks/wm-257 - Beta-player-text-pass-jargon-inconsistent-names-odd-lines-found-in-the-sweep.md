---
id: WM-257
title: >-
  Beta: player text pass (jargon, inconsistent names, odd lines found in the
  sweep)
status: To Do
assignee: []
created_date: '2026-12-06 21:00'
labels:
  - beta
  - text
dependencies: []
priority: low
ordinal: 269000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found reading every player string (WM-235). Spec first where hud.md or menus.md fixes the text.
- OCS never explained: results title 'FINISHED, SCORED OCS' and 'Return within 1:00 or you score OCS'. Say 'OCS (over the line early)' once.
- Class names follow no pattern: 'Windmark Classic 21' vs 'Windmark 9 Classic', 'Windmark Cat' with no number. Suggest 'Windmark 21 Classic'.
- Briefing headers repeat themselves: 'Fremantle · Fremantle Doctor', 'Practice Waters · Practice' (venue sources, then venuegen).
- Course names: 'Off Cowes windward-leeward…' vs 'Riva windward-leeward…'; mark label 'Offset' (jargon; 'Offset mark').
- Two compass systems: setup says 'from the SSW' (16 points), briefing and results 'from the SW' (8). Use one.
- Custom weather summary '… · Stable · No gusts': 'Stable shifts'.
- 'Ranking' (table title, hud.gd:836) vs 'Rankings' (action name).
- HUD gap line after finishing: 'Leader Nora +0 m +1:45 @ Finish'; '~+0:15' for an estimate; feed 'Kestrel penalised, rule 10 (You)'.
- Banner 'OVER: I flag: round an end' has two colons (race_hud_events.gd:27).
- Settings help lines: 'Other rules colours in the HUD.' (colour-blind mode) and 'On: she luffs up as she heels' (weather helm) read as jargon; 'For let fly, fine helm, rankings and camera boost.' does not say what Toggle does.
- 'Chat' is listed in the key bindings offline though it does nothing (add to ONLINE_ONLY with controls.md 2).
- Free camera note hard-codes 'R' (sail_test.gd:219) though recentre can be rebound.
- 'proj.' after times and the 'Code' column header are unexplained.
Recommendation: one wording commit per screen, owner reads the before/after list once.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every item above changed or consciously kept, specs updated first
<!-- AC:END -->
