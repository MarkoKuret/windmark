---
id: WM-157
title: 'Rules: rule 14 on a right-of-way boat in a hard contact'
status: Done
assignee:
  - '@rules-fix'
created_date: '2026-10-16 20:40'
updated_date: '2026-12-06 19:05'
labels:
  - rules
  - beta
dependencies: []
priority: medium
ordinal: 182000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found in WM-073. The did-she-act check reads speed history that already includes the contact tick, and the collision cuts speed by over 10 %, so a right-of-way boat holding course into a hard collision never gets rule 14 (port_starboard: Kestrel, 3.9 m/s closing). rules.md §5.1 intends otherwise.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Speed history read before contact; port_starboard gives Kestrel rule 14 per rules.md §5.1 or the spec says why not
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Rules::contacts read the holder's history up to the tick the contact is seen, which is already after the collision step's bounce (speed cut, hull turned): now it ends one sample earlier (history 42 samples). port_starboard: Kestrel (boat 0) now gets rule 14 at 19.5 s besides Sirocco's rule 10 at 18.85 s; scenario_test.gd and quiz_scenarios.md updated (owner: cut the answer clip before the contact, make it a two-part answer, or re-set the scenario to a brush). Follow-up found on the way: rule 14 also needs the other boat in Breach for 1 s before the contact (the contact itself made every contact tick a Breach, so a boat tacked into right under her bow was penalised); fixed in the same branch. Core tests: rules port and starboard subcases (bounce, bore away, too soon).
<!-- SECTION:NOTES:END -->
