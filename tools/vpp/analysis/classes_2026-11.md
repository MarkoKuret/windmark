# Every class against real boats (2026-11, WM-223, WM-224, WM-225)

Question (owner, 2026-11-10): the boats look slow at times, the code zero seems to do nothing, and on some boats
the kite makes little difference downwind. Are the tables right against real boats?

Scripts (run from `tools/vpp`): `analysis/orc_reference.py [variant ...] [--boats a,b] [--tws 6,8]`. Boats: the
reference models `j70`, `melges24`, `farr40`, `tp52`, `sunfast3300`, `etchells`, `twelve`, and the game classes
against their nearest real boat (`wm7`, `wm9`, `wm10`, `wm12`, `wm16`, `wm21`). Variants `windage_hazen` and
`z0_old` give the windage and wind profile before this change.

## References

2026 ORC certificates from the public feed
(`https://data.orc.org/public/WPub.dll?action=DownRMS&CountryId=<ISO>&ext=json`, speed = 3600 / allowance), and
the 2019 one-design certificates already used (J/70, Melges 24, Farr 40).

| class | nearest real boat (certificate) | sailing mass, upwind sail, kite | the class |
| --- | --- | --- | --- |
| wm7 | Melges 24 OD (2019) | 1214 kg, 34.5 m², 56.2 m² | 1240 kg, 37.0, 53.5 |
| wm9 | Etchells (03510004IA9) | 1963 kg, 35.6, 39.8 sym | 1805 kg, 33.5, 44.5 sym |
| wm10 | Sun Fast 3300 (04560005196) | 4017 kg, 62.8, 97.9 | 3270 kg, 64.0, 100.5 |
| wm12 | Farr 40 OD (2019) | 6047 kg, 106.4, 162 sym | 5680 kg, 96.0, 155.5 asym |
| wm16 | TP52 (03510004VO2) | 8790 kg, 166.7, 271.9 | 8590 kg, 166.0, 268.5 |
| wm21 | 12 Metre of 1938 (03520004I16) | 27473 kg, 199.5, 213.9 sym | 25935 kg, 180.0, 294.0 sym |
| wmc | none (ORC rates no beach catamarans) | | not compared |

## Before

Best sail per cell against the certificates, 6 to 24 kn: beat VMG 4 to 15 % slow on wm7, wm10, wm12 and wm16, with
the beat 3 to 5° wider than the real boats'; wm16 6 to 14 % slow at every angle; wm12 5 to 9 % slow under 12 kn;
wm9 and wm21 within a few %; wm10 and wm12 5 to 17 % fast reaching from 16 kn.

## Cause and change

The VPP run on models of seven real boats was slow on all of them (README, "Calibration against ORC"). Four parts
of the model now follow the ORC VPP documentation (2023): the windage per element at its own height (Table 5.10),
the wind profile (eq. 7.1), the friction lines (§6.1), and a sailing length for hulls with overhangs (§6.3.1).
One class changed with it: wm16's keel fin is slimmer (chord 0.80 to 0.60 m, was 1.10 to 0.78 m), the proportions
of a grand-prix fin; the old one carried 2.5 m² more wetted area than a TP52's.

## After: the game classes, % off the nearest real boat

TWS 6 / 8 / 10 / 12 / 16 / 20 kn.

| | wm7 (Melges 24) | wm9 (Etchells) | wm10 (Sun Fast 3300) |
| --- | --- | --- | --- |
| beat VMG | +1 / −2 / −5 / −5 / −3 / −4 | 0 / −3 / −5 / −4 / −4 / −5 | +1 / 0 / −1 / 0 / +2 / +3 |
| 60° | −2 / −3 / −1 / −2 / 0 / −2 | −1 / 0 / −1 / −1 / 0 / +1 | +7 / +4 / +4 / +5 / +7 / +10 |
| 90° | −5 / −4 / +2 / +3 / −4 / −1 | 0 / +1 / +2 / +5 / +6 / +6 | +6 / +6 / +9 / +10 / +13 / +18 |
| 120° | −4 / 0 / +1 / −2 / +1 / +3 | +2 / +2 / +3 / +6 / +6 / +8 | 0 / +2 / +8 / +12 / +13 / +18 |
| 150° | −4 / −3 / −2 / +2 / −1 / −9 | +2 / +4 / +4 / +3 / +7 / +8 | −3 / 0 / +2 / +4 / +13 / +17 |
| run VMG | −1 / −2 / −1 / +2 / +1 / −3 | +4 / +4 / +5 / +2 / +5 / +7 | 0 / +1 / +2 / +4 / +13 / +20 |

| | wm12 (Farr 40) | wm16 (TP52) | wm21 (12 Metre) |
| --- | --- | --- | --- |
| beat VMG | −6 / −7 / −7 / −5 / −4 / −4 | −4 / −7 / −8 / −7 / −7 / −8 | +4 / +4 / +4 / +4 / +6 / +6 |
| 60° | −2 / −4 / −3 / 0 / +2 / +3 | −3 / −6 / −5 / −4 / −3 / −3 | +3 / +2 / 0 / −1 / +1 / +1 |
| 90° | +1 / +1 / +3 / +2 / +4 / +8 | +3 / +4 / +1 / −1 / −2 / −2 | +3 / +2 / +1 / +1 / 0 / 0 |
| 120° | −4 / −3 / +1 / +4 / +8 / +12 | −3 / −4 / −2 / −2 / +1 / +4 | +2 / +3 / +1 / +1 / 0 / +2 |
| 150° | −7 / −5 / −3 / −2 / +2 / −1 | −6 / −6 / −5 / −4 / −5 / −7 | +3 / +5 / +5 / +3 / +2 / +4 |
| run VMG | −4 / −4 / −3 / −3 / +2 / +2 | −4 / −5 / −5 / −2 / −3 / −3 | +4 / +7 / +6 / +4 / +1 / +1 |

The classes are their own designs, so some difference is the design: wm10 is a fifth lighter than the Sun Fast 3300
on a longer waterline (it sits within 7 % of the lighter, bigger-rigged Figaro 3); wm12 is 6 % lighter than the Farr
40 with a tenth less sail; wm9 is lighter than the Etchells on a longer waterline.

## Kite and code zero

- **Kite over the jib, run VMG**: +13 to +39 % on wm7, wm10, wm12, wm16; +8 to +30 % on wm9; +7 to +24 % on wm21
  (least from 14 kn, where the heavy hull sits at hull speed under either sail). ORC sister boats with and without
  a spinnaker (14 pairs in the 2026 feed) differ by +4 to +9 % on the run: the tables do not understate the kite.
  An asymmetric kite pays at 140 to 150°; at 165° it adds 5 % and dead downwind nothing, as on the water.
- **Code zero over the jib** (wm12; wm10 and wm16 alike): +5 to +14 % from 52 to 135° in 6 kn, +2 to +10 % in
  8 kn, nothing up to 90° from 10 kn, and +5 to +9 % in a band from about 100 to 125° up to 16 kn. From 10 kn the
  boat is at full heel under the jib, so the extra area has to be flattened away. That is ORC's flying headsail on
  light, over-canvassed racers, and it is left as it is (WM-225): the sail is a light-air sail.

## Open

- Asymmetric kite at 165°: 4 to 8 % under ORC on wm12 and wm16 while 150° and 180° agree (WM-224).
- The beat's last 3 to 4 % (7 % on the TP52 model).
- The AI fleet test `ai_races` (label `ai_long`): with these tables one boat of seed 1 lies pinned on the windward
  mark, the mark on her lee bow, for the rest of the race (`stuck_max` 670 s against 60). The escape of `ai.md`
  §6.5 cycles between its modes without getting her off; a task is filed.
