---
id: WM-236
title: 'AI: simpler, faster, more reliable code, and three levels (Easy, Medium, Hard)'
status: Done
assignee:
  - '@ai-rework'
created_date: '2026-12-06 17:37'
updated_date: '2026-12-11 17:50'
labels:
  - beta
  - ai
dependencies: []
priority: high
ordinal: 251000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: AI boats that get stuck need improvement; the AI can likely be coded simpler and nicer and perform better; only three difficulty settings: Easy, Medium, Hard (now Easy, Intermediate, Expert, Pro).

Spec first (ai.md 13 levels, menus.md, networking.md AI fill mapping, race.md where levels appear), then code. Map out the current AI, find what can be removed or merged without worse racing, fix the stuck and pinned cases at their root (WM-228, WM-130 AC2, WM-091 reach loop, WM-111 tide, WM-158 penalty turn after a tangle). Measure before and after over many seeds: finished, DNF, pinned > 30 s, contacts, penalties, AI us/tick. Boat physics unchanged here (see the gybe cost task).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 ai.md and the menus spec describe three levels; old saves and settings with level 2 or 3 map cleanly
- [ ] #2 AI code smaller or simpler with the measured cost per tick no worse
- [ ] #3 No boat pinned over 30 s in the measured seed sweep, every class, ai_long green
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Branch worktree-agent-ab8f4b2c7569c640f. Levels: Easy, Medium (old Intermediate), Hard (old Pro); old 0..3 / names map 0,1,2,2 (Expert -> Hard), in core (ai_level_from), C API, saved settings, history, scenarios. Fixes: gybe arcs and speed-scaled object clearance (catamaran gate pins), no let fly with the mark to leeward (WM-228), reach past layline tacks (WM-091), penalty turns by own turn time, turn track, either way, break off under 21.2, not from rest or beside a mark. Removed: reading the water, bad-air anticipation + per-tick shadow snapshot, fleet cover, gate bonus (A/B 150 races: no gain). 3000-race sweep before -> after in ai.md 15.1: finished up everywhere (wm21 61.7 -> 77.0 %, wm16 87.8 -> 91.5 %), DSQ down 20-60 %, races with a boat pinned > 30 s 73 -> 72 (catamaran 29 -> 17; wm12, wm16 and tide venues up). AI cost per tick about the same (12-13 us, PERFORMANCE.md). AC2: code smaller (3914 -> about 3840 lines in core/src/ai) but cost only level, not lower. AC3 not met: remaining pins are physical traps (boat stopped against a buoy pressed on by wind or stream; contact friction) - owner question on buoy friction. ctest incl. ai_long green; Godot core_sim, course_land, scenario, free_sail, menus tests green.

2026-12-11 owner: close.
<!-- SECTION:NOTES:END -->
