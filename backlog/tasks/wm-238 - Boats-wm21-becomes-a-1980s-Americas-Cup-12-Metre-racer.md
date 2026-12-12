---
id: WM-238
title: 'Boats: wm21 becomes a 1980s America''s Cup 12 Metre racer'
status: Done
assignee:
  - '@claude'
created_date: '2026-12-06 17:37'
updated_date: '2026-12-12 12:00'
labels:
  - boats
  - after-beta
dependencies: []
priority: high
ordinal: 253000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: the 12 Metre class should be a racing America's Cup boat of the 1980s, not a classic yacht. Period racing look: aluminium or painted deck, coffee grinders, period mast and sails (cloth colours and panels of that era), modern-for-1987 deck layout. Replaces the look goal of WM-165. Show before/after renders before changing the model; one change, one preview.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Class file and boatgen updated; previews from the chase camera and astern; owner approves
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-07 owner: the 3D result (both the repaint and the Australia II style reshape) was 'really bad'; all of it discarded, branches deleted. wm21 stays as on main. Lessons: boatgen's hull families can't make the deep wineglass sections, reverse transom or separate crew pits; a convincing 1980s Twelve needs the real lines plan traced and those generator features, or a hand-made model (WM-066).

2026-12-11 owner: after the beta.

2026-12-08: second attempt, shape approved by the owner step by step from boatgen renders (reference: the published Australia II profile drawing, photos and the owner's sail plan picture). Hull 19.35 m on the same 13.8 m LWL: bow overhang 2.25 m with a shallow stem and a rounded stemhead, straight sheer 1.27 / 0.99 / 0.74 m, stern overhang 3.3 m with a 45 deg reverse transom, BWL 3.30 m. Winged keel with an inverted taper, rudder 2.15 m. Flush deck, no toe rail, helm pit with twin wheels and crew pit with two grinders either side of a bridge deck, traveller on the aft deck. Mast 8 m aft of the stemhead, boom 8.5 m drooping 6.3 deg, main 118 m2, genoa 108 m2, kite 242.5 m2 hoisted at the hounds (owner decision, replaces the masthead hoist of 2026-11-07). Livery white with green and gold stripes, laminate sails with gold panels. New boatgen keys in tools/boatgen/README.md (transom_rake, stem_knuckle, cockpit.bridges, keel.wings, boom_droop, rig.spinnaker_hoist). Perf table regenerated: at 12 kn beat 36 deg 7.46 kn (was 7.01), run with the kite 155 deg 7.81 kn (was 7.76). Not run: core and game simulations (the owner runs them). To check in the game: drooping boom with the mainsheet and the main's foot, the kite at the hounds against the forestay rule, the stowed pole on the new deck, AI numbers measured on the old wm21 in docs/specs/ai.md and boat.md.

2026-12-11: performance checked against F. H. Clauser, The Boat That Almost Was, Caltech Engineering and Science, Nov 1986 (calteches.library.caltech.edu/601/2/Clauser.pdf): a conventional Twelve of 57,000 lb with 40,000 lb of lead has about 160,000 ft lb of righting moment at 30 deg and is reefed from there; Liberty's towing tank curve (upright, about 600 lb at 8 kn, 1150 lb at 9 kn). The VPP's resistance matched within a few percent; its righting moment was 22 percent low, so hull_mass_z is set to -1.38 m (a calibration to the published moment: the VPP's lofted hull has less form stability than the real one; the physical centre of gravity is nearer -1.1 m), rig_mass 800 kg (estimate), vpp.max_heel 0.52.

2026-12-12 owner: played it in the game, "very good"; the symmetric kite now gybes by swapping corners with the pole moving to the new tack. One open check: test 28 (forestay) reported wm21's flogging kite at AWA 90 up to 0.38 m behind the stay; the owner looked in the game and it is not visible, so left as is. The new pole gybe tests (32 and pole gybes in sail_visuals_test.gd) were written but not run. Merged to main.
<!-- SECTION:NOTES:END -->
