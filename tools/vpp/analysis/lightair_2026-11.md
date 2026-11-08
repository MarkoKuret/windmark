# Light-air speed deficit against ORC (2026-11, WM-139)

Question: why does the VPP make boats 5 to 15 % slower than ORC under about 10 kn TWS (and 10 to 19 % on the beat
at every wind)? Result: two errors in how published models were used (the Delft residuary's constant term, and
Hazen's induced-drag heights with ORC's sail coefficients); both fixed, the planing stretch refitted. The spec is
`tools/vpp/README.md` ("Hydrodynamics", "Aerodynamics", "Calibration against ORC").

Script (run from `tools/vpp`): `analysis/orc_reference.py [variant ...] [--boats a,b] [--tws 6,8]`. It solves
every config, flat and reef of a class file at the ORC rows (beat VMG, 52 to 150°, run VMG; TWS 6 to 20 kn),
takes the best valid cell and prints it against the certificate. `before` is the model before this change, `base`
the shipped one; variants can be joined with `+`, and `s<x>`, `f<x>`, `g<x>` set the planing stretch, its start
and the gate's far end (e.g. `base+s0.6`). About 25 s per boat.

## Method: model the reference boats themselves

The 2026-10 downwind check compared wm7 and wm12 with their nearest real boats, which mixes model error with design
differences (wm12 has 10 % less sail area than the Farr 40). Here the VPP runs on class files of the reference
boats (`analysis/reference/`), built from published dimensions and their ORC certificates:

| model | sailing length (LSM0) | displacement + crew | main / jib / kite (m²) | beam, draft | estimated |
| --- | --- | --- | --- | --- | --- |
| J/70 | 6.18 m | 811 + 347 kg | 16.3 / 9.2 / 45.6 asym | 2.25, 1.45 m | lines, keel, rig heights; main/jib split of ORC's 25.5 m² |
| Melges 24 | 6.75 m | 821 + 393 kg | 22.33 / 12.13 / 56.18 asym | 2.49, 1.52 m | lines, keel, rig heights |
| Farr 40 | 10.89 m | 5270 + 777 kg | 64.6 / 41.8 / 162 sym | 3.96, 2.59 m | lines, keel, rig heights; 300 kg of gear (ORC's sailing displacement over the measured one in the 2026 Farr 40 certificates) |

Their wetted areas (canoe body plus appendages, at sailing displacement: 10.2, 11.3 and 31.0 m²) and waterplanes
are close to the certificates' (WSS, sink). References: the 2019 one-design certificates
(`https://data.orc.org/public/od/2019/<j70|melg24|farr40>.od.pdf`), the same as in `downwind_2026-10.md`. The J/70
certificate is for Dacron sails, which ORC rates a little slower.

## What the old model gave

All three models showed the game classes' pattern, so it was the model, not the designs: mean of the ten rows at
6 / 8 kn −5.6 / −4.5 % (Melges 24), −5.5 / −5.4 % (J/70), −10.3 / −9.7 % (Farr 40); beat VMG −8 to −17 % at every
wind; downwind from 12 kn within a few %.

## Search (Melges 24 and Farr 40, 6 to 8 kn, mean of the rows, % off ORC; old model −5.1 and −10.0)

| variant | Melges 24 | Farr 40 | note |
| --- | --- | --- | --- |
| ORC's effective rig height and KPP (eqs. 5.41 to 5.46) | −5.1 (beat −5 / −8) | −9.3 (beat −9 / −12) | beat +4 to 6 %, others little |
| effective height only | −4.3 | −8.6 | |
| KPP only (0.005 to ORC's 0.014 to 0.026) | −5.9 | −10.8 | more drag alone |
| ORC friction (Hughes × 1.05 on 0.85 L) | −3.4 | −8.5 | |
| crew on the rail from upright | −4.5 | −9.9 | |
| no wind gradient | −1.1 | −9.6 | not a cause: ORC has a stronger one |
| Delft `a0` added as published | −2.0 | −7.9 | but 12 to 20 kn reaching and running +8 to +24 % |
| `a0` + ORC rig | −1.9 | −7.2 | same over-shoot in a breeze |
| `a0` + ORC rig, planing stretch 1.0 (none) / 0.7 / 0.55, 12 to 20 kn reaching and running | | | M24 −3.3 / −0.4 / +2.5, F40 −1.5 / +1.7 / +4.5, J/70 −5.8 / −3.3 / −0.3 (mean, 14 to 20 kn) |

A force balance at the Farr 40's ORC speeds shows the size of the gap: running in 6 kn (150°, 5.13 kn, apparent
wind on the beam) the best sail plan drives 355 N against 467 N of resistance (friction 231, appendage friction
126, residuary 102), and on a beam reach in 6 kn (7.16 kn, Fn 0.36) 956 N against 1361 N, with a residuary of 629 N.
The drive at the apparent wind abeam is set by ORC's own lift coefficients, so the gap had to be in the
resistance near Fn 0.25 to 0.4.

## Causes

1. **The Delft residuary's constant term.** Keuning and Katgert (2008) give
   `Rr/(ρ g ∇) = a0 + (a1 LCBfpp/LWL + ... + a7 Cm) ∇^(1/3)/LWL`; `hydro.dsyhs_coefficient` multiplied `a0` by
   `∇^(1/3)/LWL` with the rest. `a0` is negative from Fn 0.15 to 0.6 (−0.0005 at 0.15, −0.0026 at 0.35, −0.0388
   at 0.5), so the residuary was too high by `0.84 |a0|` of the weight: nearly all of it at Fn 0.15, a fifth to a
   quarter at Fn 0.3 to 0.4, a third at 0.5. The published form is the only one that keeps the curve physical at
   the top of the range (scaled, it falls to −0.004 at Fn 0.75; added, it levels at 0.08 to 0.09). Open-source
   implementations of the same coefficient table add it too. The planing
   stretch of 2026-10 had been fitted on top of the error: with the correct curve 0.4 over-shoots ORC by 10 to 20 %
   in a breeze, and it was refitted to 0.7 (0.6 and 0.8 bracket it, mean bias +1 and −2 % over the three models).
2. **Induced drag.** The sail coefficients are ORC's (2023 tables), but the induced drag used Hazen's (1980)
   effective heights (`1.1 mast_height` close-hauled, `1.1 (mast_height − freeboard)` off the wind) and a fixed
   0.005 for the lift-dependent parasitic drag. ORC charges `Cl² (KPP + Aref / (π heff²))` with
   `heff = eff_span_corr · kheff(AWA) · b`, kheff 1.45 at 20° AWA (headsail sealed to the deck), 0.80 from 80°: with
   the same coefficients Windmark charged 20 to 35 % more induced drag close-hauled, and less on a reach.

## Result (shipped: `a0` as published, ORC induced drag, stretch 0.7)

Each cell: % off ORC before → after. Rows beat VMG, 60°, 90°, 120°, 150°, run VMG, and the mean of all ten rows.
wm7 is compared with the Melges 24, wm12 with the Farr 40.

melges24: % off ORC, before → after
| row | 6 kn | 8 kn | 10 kn | 12 kn | 14 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- | --- |
| beat | -10 → -4 | -12 → -6 | -15 → -8 | -13 → -8 | -12 → -8 | -10 → -7 | -11 → -8 |
| 60 | -8 → -4 | -7 → -4 | -5 → -2 | -3 → -3 | -2 → -2 | -1 → -1 | -2 → -2 |
| 90 | -5 → -6 | -5 → -3 | +4 → +3 | +6 → +4 | +1 → -2 | -1 → -4 | +1 → -1 |
| 120 | -4 → -3 | +1 → +1 | +3 → +3 | +0 → -1 | +1 → -0 | +1 → +2 | +5 → +4 |
| 150 | -4 → -3 | -4 → -1 | -3 → +1 | +3 → +4 | +3 → +4 | +2 → +3 | -8 → -3 |
| run | -1 → +1 | -4 → -1 | -2 → +1 | +4 → +5 | +4 → +5 | +4 → +5 | -3 → +1 |
| mean, 10 rows | -5.6 → **-3.1** | -4.5 → **-1.9** | -1.9 → **-0.2** | -0.5 → **+0.0** | -0.5 → **-0.3** | +0.1 → **+0.4** | -1.8 → **-1.2** |

farr40: % off ORC, before → after
| row | 6 kn | 8 kn | 10 kn | 12 kn | 14 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- | --- |
| beat | -15 → -8 | -17 → -10 | -16 → -10 | -14 → -8 | -13 → -7 | -13 → -8 | -11 → -8 |
| 60 | -13 → -9 | -10 → -7 | -9 → -5 | -7 → -2 | -3 → -0 | -1 → +1 | +1 → +1 |
| 90 | -11 → -9 | -8 → -6 | -1 → -1 | +2 → +0 | +3 → +1 | +4 → +2 | +8 → +6 |
| 120 | -7 → -7 | -8 → -6 | -2 → -2 | +1 → +1 | +4 → +4 | +5 → +4 | +8 → +7 |
| 150 | -9 → -8 | -8 → -6 | -7 → -5 | -5 → -2 | -0 → +0 | +1 → +2 | +1 → +1 |
| run | -6 → -5 | -8 → -6 | -6 → -4 | -6 → -3 | -0 → +0 | +2 → +3 | +1 → +1 |
| mean, 10 rows | -10.3 → **-7.7** | -9.7 → **-6.6** | -6.3 → **-3.8** | -3.6 → **-1.8** | -1.0 → **+0.0** | +0.5 → **+1.1** | +2.4 → **+2.4** |

j70: % off ORC, before → after
| row | 6 kn | 8 kn | 10 kn | 12 kn | 14 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- | --- |
| beat | -8 → -4 | -9 → -4 | -12 → -7 | -15 → -10 | -14 → -11 | -14 → -11 | -14 → -12 |
| 60 | -7 → -4 | -7 → -4 | -5 → -2 | -5 → -3 | -5 → -5 | -4 → -5 | -3 → -4 |
| 90 | -6 → -6 | -6 → -5 | -3 → -5 | +3 → +1 | +6 → +2 | +2 → -1 | -4 → -8 |
| 120 | -5 → -3 | -3 → -0 | +3 → +3 | +4 → +2 | -0 → -2 | -1 → -3 | -3 → -1 |
| 150 | -4 → -3 | -4 → -2 | -5 → -2 | +2 → +3 | +3 → +3 | +2 → +1 | -10 → -10 |
| run | -3 → -1 | -4 → -2 | -5 → -1 | +3 → +3 | +6 → +6 | +7 → +6 | -1 → +3 |
| mean, 10 rows | -5.5 → **-3.6** | -5.4 → **-2.9** | -3.1 → **-1.6** | -1.1 → **-0.9** | -1.0 → **-1.5** | -1.5 → **-2.2** | -4.5 → **-4.4** |

wm7: % off ORC, before → after
| row | 6 kn | 8 kn | 10 kn | 12 kn | 14 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- | --- |
| beat | -11 → -4 | -13 → -6 | -15 → -9 | -14 → -9 | -12 → -8 | -11 → -8 | -12 → -9 |
| 60 | -8 → -4 | -8 → -4 | -6 → -3 | -4 → -4 | -3 → -3 | -2 → -2 | -3 → -3 |
| 90 | -6 → -6 | -5 → -4 | +4 → +2 | +5 → +2 | +0 → -3 | -1 → -5 | +1 → -2 |
| 120 | -6 → -4 | -2 → -1 | +1 → +1 | -0 → -2 | -0 → -1 | +1 → +1 | +4 → +4 |
| 150 | -6 → -5 | -6 → -4 | -5 → -2 | +1 → +2 | +0 → +1 | -1 → -1 | -13 → -8 |
| run | -4 → -2 | -6 → -4 | -5 → -2 | +1 → +2 | +1 → +2 | +1 → +2 | -6 → -3 |
| mean, 10 rows | -6.7 → **-4.1** | -5.7 → **-3.2** | -3.3 → **-1.8** | -2.0 → **-1.6** | -2.0 → **-2.0** | -1.4 → **-1.4** | -3.0 → **-2.5** |

wm12: % off ORC, before → after
| row | 6 kn | 8 kn | 10 kn | 12 kn | 14 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- | --- |
| beat | -17 → -11 | -18 → -12 | -17 → -12 | -15 → -10 | -14 → -9 | -13 → -9 | -12 → -9 |
| 60 | -11 → -5 | -10 → -7 | -9 → -6 | -7 → -3 | -4 → -1 | -1 → -0 | +0 → +0 |
| 90 | -5 → -2 | -4 → -2 | +3 → +1 | +2 → -0 | +3 → +1 | +5 → +2 | +9 → +6 |
| 120 | -7 → -7 | -7 → -6 | -0 → -1 | +3 → +2 | +7 → +5 | +8 → +6 | +13 → +10 |
| 150 | -11 → -10 | -9 → -8 | -8 → -6 | -7 → -4 | -2 → -1 | -1 → -1 | -4 → -3 |
| run | -7 → -7 | -9 → -7 | -8 → -5 | -8 → -5 | -3 → -2 | -1 → -0 | -1 → +0 |
| mean, 10 rows | -9.3 → **-6.3** | -9.4 → **-6.4** | -5.9 → **-4.1** | -3.5 → **-2.3** | -0.7 → **-0.3** | +0.6 → **+0.5** | +2.4 → **+2.4** |

Light air (6 to 8 kn), mean of the rows: Melges 24 model −3.1 / −1.9 %, J/70 −3.6 / −2.9 %, Farr 40 −7.7 / −6.6 %,
wm7 −4.1 / −3.2 %, wm12 −6.3 / −6.4 %. The Melges 24 and J/70 models are within 6 % of ORC in every light-air row.

Not within 5 %: the Farr 40 model (5 to 10 % per row at 6 to 8 kn) and so wm12 against it. Recorded reasons:

- ORC's friction is lower than the ITTC-57 line on 0.7 LWL that the Delft residuary is defined with (ORC: Hughes
  × 1.05 on 0.85 L, and a transitional line for the appendages, 10 to 20 % lower at these Reynolds numbers).
  Windmark keeps the Delft convention; ORC's line would make the Farr 40 model 2 % faster in light air (Melges 24
  3 %), `fric_orc`.
- The Farr 40 model's lines, appendages and rig heights are estimates, and its displacement includes 300 kg of
  ORC's sailing allowance (without it: +0.7 %). A heavier boat at a lower Froude number is the most sensitive to
  these.
- wm12 has 10 % less sail area than the Farr 40, worth 3 to 5 % of light-air speed; against the Farr 40 model
  (rather than the certificate) it is within 2 % downwind in light air.

Higher winds: the mean error per wind fell or held for every boat from 10 to 20 kn. Single cells that moved the
wrong way by more than 2 %: 90° in 16 to 20 kn (Melges 24 model −1 → −4 % in 16 kn, J/70 model −4 → −8 % in 20 kn)
and wm12 at 135° in 20 kn (+8 → +11 %, the Farr 40 model itself +5 → +6 %).

Game classes (best sail, from the regenerated tables; beat VMG / 90° / 135° / run VMG, % change):

| class | 4 kn | 6 kn | 8 kn | 12 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- |
| wm7 | +10 / -1 / +1 / +1 | +8 / +0 / +1 / +2 | +8 / +2 / +2 / +3 | +5 / -3 / +0 / +1 | +4 / -3 / +2 / +1 | +4 / -3 / +1 / +4 |
| wm9 | +9 / -0 / +3 / +4 | +5 / +1 / +1 / +1 | +5 / +1 / +3 / +2 | +4 / -2 / +1 / +2 | +4 / -2 / -0 / +1 | +4 / -3 / +2 / +1 |
| wm10 | +10 / -0 / +2 / +3 | +8 / +1 / +1 / +1 | +8 / +1 / +2 / +2 | +6 / -2 / +1 / +3 | +5 / -2 / +1 / +1 | +4 / -3 / +3 / +2 |
| wm12 | +7 / +2 / +2 / +3 | +7 / +2 / +1 / +1 | +8 / +2 / +3 / +2 | +6 / -2 / +0 / +3 | +5 / -3 / -0 / +1 | +4 / -3 / +2 / +1 |
| wm16 | +12 / +4 / +0 / +1 | +8 / +4 / +0 / +0 | +8 / +3 / +2 / +1 | +6 / +0 / +1 / +3 | +5 / -0 / +1 / +2 | +4 / -0 / +1 / +3 |
| wm21 | +19 / +2 / +8 / +9 | +8 / +1 / +1 / +2 | +6 / +2 / +3 / +2 | +6 / +1 / +1 / +3 | +4 / +1 / +2 / +2 | +4 / +1 / +2 / +2 |
