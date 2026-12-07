---
id: WM-093
title: 'Wind shadow: stronger blanket so covering and bad air bite'
status: Done
assignee:
  - '@claude'
created_date: '2026-10-05 09:07'
updated_date: '2026-12-07 21:20'
labels:
  - core
  - wind
dependencies: []
priority: medium
ordinal: 125000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner (2026-10-05): the blanket loss is too gentle. blanket_depth is 0.22 (0.25 with a spinnaker), wind_shadow.md 1. Raise the peak loss toward about 0.30 and check length and the backwind to match, spec first. Check the AI bad-air guard and the ai.md 15 fleet measurements before and after.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 wind_shadow.md updated with the new depths and the reason
- [x] #2 Core tests and ai_long fleet runs pass; ai.md 15 measurements recorded before and after
- [x] #3 Owner sails in and out of a blanket and approves
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Spec: wind_shadow.md 1.1 (new section, the reasoning) and 2: blanket_depth 0.22 -> 0.30 (spinnaker 0.25 -> 0.34), length_coef 4.5 -> 9 (about 6 mast heights at 8 m/s apparent instead of 3), blanket_peak 0.25 -> 0.15 (peak stays about one mast height behind the sails), blanket_reach_up 0.05 -> 0.025 (same metres ahead, safe leeward unchanged), turb_length 0.4 -> 0.2 (backwind same metres), turb_depth 0.15 -> 0.20. Width and header unchanged. Loss on the axis (8 m/s apparent): 21 % at the sails, 30 % at 1 mast height, 27 % at 2, 20 % at 3, 12 % at 4, 3 % at 5, 0 at 6. A 7 m keelboat in 11 kn at the peak: about 13 % slower upwind (was 9 %).

DATA STEP STILL TO DO (not on this branch, tools/vpp and data/perf belong to the light-air work): set the constants in tools/vpp/windmark_vpp/perf.py _wind_shadow() (length_coef 9.0, blanket_depth 0.30, blanket_depth_spinnaker 0.34, blanket_peak 0.15, blanket_reach_up 0.025, turb_length 0.2, turb_depth 0.20) and regenerate data/perf. Until then the game sails the old shadow. Core tests pass with both the old perf files and the new ones.

AI (ai.md 8, 15.1): threshold 0.35 x peak kept, code unchanged. Fleet runs before -> after (new perf files): ai_races 10 Intermediate 47 -> 48 of 50 finish, 0.60 -> 0.48 penalties/boat, 3.6 -> 3.0 contacts/race, bad air 2.2 -> 3.2 triggers/boat (deficit 0.145 -> 0.042 twenty s later, after 0.202 -> 0.079). 200 Intermediate races: contacts 2.65 -> 2.85/race, start contacts 0.76 -> 0.78, start penalties 0.90 -> 0.95. Expert (100) and Pro (200): contacts 2.91 -> 3.60 and 2.96 -> 3.26, before-the-gun penalties 0.74 -> 0.92 and 0.92 -> 1.16 per race; not from the guard (0.45 threshold, no reaction or no anticipation before the gun all tested, none better). Open: a boat with sails let fly casts the full shadow; a weaker shadow while luffing would ease the pre-start crowd (follow-up).

2026-11-08: merged to main; perf generator constants applied and every class regenerated (bdf7d78). In the game now; owner feel test (#3) pending. Luffing-rig follow-up: WM-221.

2026-12-07 owner approved as is.
<!-- SECTION:NOTES:END -->
