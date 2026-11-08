---
id: WM-139
title: 'VPP: light-air speed deficit (5-15 % slow under 8 kn)'
status: Done
assignee:
  - '@claude'
created_date: '2026-10-16 19:14'
updated_date: '2026-11-08 17:30'
labels:
  - vpp
dependencies: []
priority: medium
ordinal: 166000
---

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 cause found by running the VPP on modelled ORC reference boats
- [x] #2 light-air speeds within about 5 % of ORC, or a recorded reason why not
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Cause: the Delft residuary's a0 was scaled by V^(1/3)/LWL (published: added), residuary 20-25 % high at Fn 0.3-0.4; and Hazen's induced-drag heights used with ORC sail coefficients (20-35 % more induced drag close-hauled). Fixed both, planing stretch refitted 0.4 -> 0.7 on VPP models of J/70, Melges 24, Farr 40 (analysis/orc_reference.py, lightair_2026-11.md). Light air: Melges 24 / J/70 models within 5 % of ORC (mean), Farr 40 model 7 % slow: ORC's lower friction line and reference-model uncertainty, recorded in tools/vpp/README.md.
<!-- SECTION:NOTES:END -->
