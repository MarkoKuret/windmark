# Performance audit

Audit of 2026-10-04/05 (read-only). Goal: a broad audience on cheap laptops (Intel UHD 620 / Vega 8 integrated GPU,
i3 / Ryzen 3 / Celeron CPU, 8 GB RAM, 1080p) and later regular smartphones. Targets from `PLATFORM.md`: Steam Deck
60 fps native with 16 boats; low-end PC with integrated GPU 60 fps at 1080p with reduced settings.

GPU figures are estimates from the shader code, geometry and the M1 measurements in WM-078, WM-079 and WM-086 (a
headless run has no GPU). CPU figures were measured on the dev Mac (Apple M5, Release builds) and scaled: an
i3-1115G4 or Ryzen 3 5300U has about 1/2 to 1/3 of its single-thread speed, a Celeron N4500 about 1/6. The
per-feature ablation measurements are in "Measured cost per feature" (to be filled).

## Where we stand (16 boats, 1080p)

| Item | Today | Note |
| --- | --- | --- |
| GPU, tier L, Intel UHD 620 | about 25 to 35 ms (30 to 40 fps) | 60 fps not plausible at native 1080p; plausible but marginal at 67 to 75 % render scale |
| GPU, tier L, Vega 8 | about 2x faster | tier L at native 1080p plausible |
| Default tier | Done (WM-101): integrated GPUs and the Steam Deck start on L (`Settings.device_graphics`) | was M for everyone |
| Auto render scale | Done (WM-101): 67 % on an integrated GPU at the first start, Auto (native) on the Deck | was 100 % on a non-HiDPI 1080p screen |
| Game CPU per frame | 3.6 ms on M5 (tier H), about 3 ms tier L | 7 to 11 ms on i3/Ryzen 3, about 20 ms on Celeron |
| Core tick, 16 AI boats | mean 0.59 ms, p99 4.1 ms, max 7.5 ms on M5; after WM-102 racing mean 0.12 ms, p99 0.42 ms, max 0.94 ms | 15 to 45 ms one-frame hitches on cheap CPUs at starts and roundings (before WM-102) |
| VRAM, one class, 16 boats | about 190 MB (L), 235 MB (M), 270 MB (H) | |
| Download | 115 MB of imported content for 4 classes (2026-10-17, fresh import) | liveries 25 MB per class at 2K (hull atlas, sails), boats 5.9 MB, shared tiling textures 7.5 MB, cloth 0.75 MB, audio 0.8 MB |
| Threads | Done (WM-103): the core steps on a worker thread one tick ahead | |
| Export | no build can be exported today | see A4 |

### GPU time on tier L, UHD 620, 1080p (estimate)

| Part | ms | Where |
| --- | --- | --- |
| Bandwidth floor: HDR buffer, depth prepass, tonemap with 3D LUT, SMAA 3 passes, HUD (no vignette since 2026-10-11) | 4 to 5 | `scenes/sea/look_fx.gd` |
| Water pixels (Godot Burley + GGX + sky reflection dominate; own code: 3 taps, puff loop up to 10, overlay loop up to 12) | 2 to 3 | `water_body.gdshaderinc:7`, `sea_common.gdshaderinc:167-276` |
| Sky: about 9 value-noise octaves per pixel every frame | about 1 | `sky_common.gdshaderinc:56-73` |
| Sails (baked path) | about 0.5 | |
| Shadows: 2 cascades, 2048 atlas, soft very-low filter | 0.5 to 1 | `sea_quality.gd:13-14` |
| SMAA | 1.5 to 3 | spec's 0.35 to 0.8 ms is for the Deck |
| Sea vertices (19k vertices x 22 waves) | negligible | |
| **Total** | **about 11 to 16 ms GPU**, about 25 to 35 ms scaled from M1 data | plus render-thread draw submission |

### Core tick breakdown (M5)

- Scales with the square of the fleet: 4 boats 0.063 ms, 8 boats 0.21 ms, 16 boats 0.59 ms.
- By phase: open legs 0.16 ms, pre-start 1.0 ms, first mark rounding 1.7 ms mean; 1,143 of about 19,900 ticks over 2 ms.
- By system: rules update 47 %, AI 38 % (mostly `rules_overlay` calling `tracks_gap`), per-tick checksum 12 %, boat
  physics 2 %. Hull gap geometry (`convex_gap`, `point_polygon_edge_dist`, `max_separation`) is about 60 % of the tick.

### Game main thread per frame (M5, 16 boats, tier H, about 3.6 ms)

| Section | ms |
| --- | --- |
| Wakes + drawn shadows | 1.14 (0.34 on tier L) |
| HUD redraw (outside PerfStats; `--no-hud` saves about 1 ms) | about 0.75 |
| Sails | 0.59 to 0.73 |
| Audio | 0.51 |
| Course | 0.26 |
| Sim | 0.15 mean |
| HUD logic | 0.14 |
| Boats | 0.11 |
| Camera | 0.07 |

## Improvements

Effort: S (hours), M (a day or two), L (several days). Grouped into the work packages proposed to the owner.

### Package 1: quick wins, no visible change

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| G1 | Done (WM-101). Pick tier and render scale from the GPU at first launch: integrated GPU (`RenderingServer.get_video_adapter_name()` or the RenderingDevice device type) starts on tier L at 67 to 75 % render scale | `scripts/settings.gd:56, 94-98, 347-352` | 2 to 3x on the first experience | S |
| G4 | Done 2026-10-17 on tier L: `sky_l.gdshader` draws the cumulus in Godot's half-resolution pass (a quarter of the pixels, premultiplied) over the full-resolution ramp and sun disc; M and H keep `sky.gdshader`. Gain on an integrated GPU: an estimate (no such GPU here), about 70 % of the cloud cost, 0.2 to 0.4 ms at 67 % of 1080p; the half-res pass covers the whole screen, but below the horizon the cloud code exits at once | `sky_l.gdshader`, `sky_common.gdshaderinc`, `SkyRig.apply_sky_shader` | 0.2 to 0.4 ms GPU on UHD (estimate) | S |
| C2 | Done (WM-102). Hull gap geometry: squared distances and a bounding-box cull in `vertex_edge_min` (prototyped: mean 0.595 to 0.450 ms, -24 %; max 7.5 to 5.45 ms; checksum bit-identical c574b95525e4ea39) | `core/src/course/geometry.cpp:93-140` | -24 % tick | S |
| C2b | Done (WM-102), plus samples taken nearest first with an oriented-box bound. Further: cull in the other boat's frame; precompute unit edge normals (`max_separation` takes a sqrt per edge per call); cache placed outlines per track sample instead of rebuilding them per candidate and neighbour; stop allocating a vector per call | `ai/ai_predict.cpp:67-83`, `ai_rules.cpp:440-475`, `rules/rules_geom.cpp:69-160` | another 30 to 50 % of the tick (untested) | M |
| C3 | Done (WM-102): `wm_world_step` takes no checksum, C API version 3. Checksum on demand or every N ticks instead of serialising the whole world every tick (game ignores it); check the networking spec first | `core/src/world/world.cpp:206-212, 328` | 12 % of the tick | S |
| A2 | Done (WM-100): boatgen stages one shared tiling set in `generated/boats/_tex` with `compress/mode=2` (5 files, 7.5 MB imported, about 7 MB VRAM); the 120 lossless `.import` files still in an old checkout's `generated/boats` are stale output | `tools/boatgen/boatgen/textures.py` | about 33 MB to 7 MB VRAM | S |
| C5 | Done (WM-103). Wakes and drawn shadows: build `shadow_state()` only for selected boats (built for all 16 every frame though tier H draws none and L draws one: 0.15 ms on L); no Dictionary per boat per frame in `_wake_state`; copy the about 10 shader uniforms (textures included) onto the 2 materials only when the sea changes; avoid sorting arrays of arrays in `_select` | `sail_test.gd:752-753`, `boat_view.gd:739-759`, `sea_wakes.gd:303-308` | 0.3 to 0.8 ms CPU on M5 | S |
| C6 | Done (WM-103). Sails: full-rate update by screen size or for the nearest N boats, others at 30 Hz on tier L (today every boat within `NEAR_M` 200 m, about 1,250 vertices each, every frame); move `cam.get_frustum()` out of the per-sail loop (48 Array allocations per frame) | `boat_view.gd:17-20, 684-694` | 0.3 to 0.4 ms CPU on M5 | S |
| C7 | Done (WM-103, formulas at 30 Hz). Audio: boat voice parameters at 20 to 30 Hz, reuse the scene's poses (today a Dictionary copy per voice, `render_pose(b, 1.0)` per boat and a lambda sort every frame) | `scripts/audio/game_audio.gd:546-620` | about 0.3 ms CPU on M5 | S |
| C8 | Done (WM-103). Sim bridge: one packed array of all poses per frame instead of a new object plus 9 dynamic `Object.set` calls per boat; integer cache keys instead of `"state:%d" % boat` | `core_sim_source.gd:320-321, 485-488` | 0.1 to 0.2 ms CPU on M5 | S |
| A9a | Cloth detail PNGs to VRAM-compressed (lossless today: 3 x 512² RGBA8, 0.75 MB imported, about 4 MB VRAM with mipmaps; `tools/liverybake` writes `compress/mode=0` for `_cloth/`, so the change is the livery tool's) | `liveries/_cloth` | about 3 MB VRAM | S |
| A6 | Partly done 2026-10-17 (`BakeCache`, `user://cache/`): the whitecap foam texture (207 ms of GDScript on the M5, 0 ms from the cache) and the grade LUT (31 ms per light, 0 ms), keyed by the building script's md5, the parameters and the engine version. Open: the livery texture means, the venue build (192 ms), below; the pause menu and results screens are built on first open since 2026-11-07 (WM-180, "Loading behind the fade" below). Bake load-time work to files: `BoatLivery.texture_mean` (GPU readback, CPU decompress and resize per texture at race start; boatgen can write the means to the sidecar); `SeaTextures` 256x256 noise built in GDScript loops; `LookFx.lut` 33^3 `grade()` calls per preset. `LiveryText` (16 images of 1024x512 on the CPU, about 11 MB VRAM) can stay | `scripts/livery/boat_livery.gd:782-825`, `scenes/sea/sea_textures.gd`, `scenes/sea/look_fx.gd` | shorter race load | S each |
| A8 | Done 2026-11-07 (WM-206), to be confirmed in a window: behind the navy fade the new scene draws under the opaque navy with a tiny copy of every new mesh and shader combination (`ShaderWarmup`: 18 copies in a 16-boat race, 0.7 ms to make) in front of its camera for 2 frames, and the navy holds until the renderer's mesh, surface and draw pipeline counters stop rising (3 frames to 1 s). Was: draw the boat, sail, wake, bow-wave, spray and mist materials for 1 or 2 frames off camera (Godot 4.6 ubershaders and pipeline cache are on, but each of the 14 custom shaders still compiles on first use) | `scripts/scene_fade.gd`, `scripts/shader_warmup.gd` | no first-use stutter | S |

### Package 2: texture diet

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| A1 | Bake 2K hull/deck and 1K sail liveries by default, 4K only for tier H or an optional HD set (today hull 4096x2048, deck 4096x1336/1476, sails 2048 tall, BC7 albedo, BC5 normals, the same on every tier: about 89 MB wm12, 77 MB wm7) | `tools/liverybake`, `game/generated/liveries/<class>/navy/*`, `sails/*` | about 65 MB VRAM per class; about 120 MB off the download for both classes | M |
| A1b | Liveries albedo DXT1 (`high_quality=false`) instead of BC7; check that lettering stays sharp | livery `.import` | about 20 MB more per class | S |
| A3 | One shared boat texture set: every GLB (3 classes x LOD0/1/2) embeds the same about 22 images; 207 boat .jpg imported, 86 distinct, 24 used, 53.8 MB of imported .ctex. Boatgen writes `generated/boats/_tex/` referenced by URI, with a mode 2 import preset (also fixes A2) | `tools/boatgen` | about 48 MB off the download | S/M |
| A9b | Done (WM-101). Shadow atlas 2048 instead of 4096 on tier M | `sea_quality.gd` | 24 MB VRAM | S |

### Package 3: exportable build

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| A4 | `BoatClassData.repo_path()` reads `data/classes`, `data/perf`, `data/venues` and `data/liveries/*.json` through `globalize_path("res://")/..`, outside res://, so an exported build cannot find them (16 call sites). Stage them into res:// (for example `game/generated/data/`) and use res:// paths | `game/scripts/sim/boat_class_data.gd:23` | any export works | M |
| A4b | Add `game/export_presets.cfg`. Exclude `test_sym*` (21 MB), `generated/sea/sea_render_samples.json` (2.1 MB, CORE_SAMPLES mode and tests only), `generated/*.log`, `perf_smoke.csv` (imported as csv_translation, leaves 28 junk .translation files), `data/perf/plots` | `game/` | smaller pck | S |

### Package 4: fewer draw calls and triangles

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| G3 | Boatgen emits LOD1 and LOD2 as 1 to 3 surfaces with one atlas or vertex-colour material, plus an impostor LOD3 beyond about 400 m. Today 32 to 36 surfaces at LOD0 (13 to 14 materials), 29 to 33 at LOD1 (from 30 m), 23 to 27 at LOD2 (from 100 m); Forward+ draws each in the depth prepass, colour pass and each shadow cascade: about 1,100 to 1,400 draws for 16 boats, about 5 to 10 ms render-thread CPU on a 15 W laptop | `tools/boatgen`, `generated/boats/wm*.physics.json`, `boat_view.gd:166-187` | about 60 % fewer draws | M |
| A7 | LOD distances per tier (L: LOD1 from about 12 m). Triangles: wm12 LOD0 93.7k (hardware alone 37k), LOD1 35k, LOD2 11.6k; wm7 LOD0 72.8k; 16 boats inside 30 m at a start is about 1.5M triangles plus the shadow pass | `boat_view.gd:342-360` | fewer triangles on L | S |
| A7b | Superseded by WM-100 (one model, the engine's LOD). Turn off `meshes/generate_lods` and `create_shadow_meshes` on the `_lod1`/`_lod2` GLBs (a second automatic LOD system and extra index buffers: 3.1 / 1.1 / 0.35 MB scene files); consider `visibility_range` instead of the per-boat LOD script (all three levels are instanced per boat) | boat GLB `.import`, `boat_view.gd` | less memory, simpler | S |

Already fine: meshes and materials are shared across identical boats; sails are per-boat dynamic meshes; wake and bow
meshes are written in place with `mesh_surface_update_*_region` (ribbons 80x15 vertices, two per boat; bow sheets
196 vertices); audio is small (42 ogg, 1 MB); fonts 330 KB.

### Package 5: simulation on a second core

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| C1 | Done (WM-103). Step the core on a worker thread one tick ahead; CoreSim keeps double-buffered render poses, sails and wakes so the frame never reads the world while it steps. Also spread the `_on_tick` work (HUD tick, audio tick, `_snapshot_sails`), which all lands on one frame in three | `scripts/sim/sim_runner.gd:29-53`, `native/src/core_sim.cpp:223`, `scenes/sail_test.gd:593-611` | removes the 7.5 ms (M5) / 15 to 45 ms (cheap) hitches, uses a second core | M/L |
| C6b | Later: SailShape and ribbon updates as WorkerThreadPool tasks, upload on the main thread | native | | M |
| C9 | Done (WM-102), neutral on the fleet measurements over 140 races. Stagger AI decisions by boat index (today all on even ticks, `(x.n % 2u) == 0u`): halves the AI peak. Changes behaviour: spec update and new checksum files | `core/src/ai/ai.cpp:365` | half the AI peak | S |

### Package 6: potato tier and lighter renderers (also the phone and web baseline)

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| G2 | Potato tier below L: render scale 0.5 to 0.67 with FSR, FXAA instead of SMAA, sun shadows off (keep the drawn BoatShadows on the water), no LUT grade; water `unshaded` with a hand-written sun specular and the sky-ramp Fresnel (already uniforms in `sea_common.gdshaderinc:45-48`), so no IBL fetch; 1 detail layer, no glint tap, puff loop capped at 4; sky without clouds or a baked panorama | quality tiers, shaders | 50 to 65 % of tier L GPU time | M |
| G6 | Try the Mobile renderer for tier L and potato: no depth prepass (about half the geometry and draws), no clustered-light compute. Everything tier L uses works there. Caveat: the 10-bit buffer clips highlights at exposure 0.5 / white 6 (`env_day.tres:26-28`), so the sun disc, glints and sails need a retune; renderer is chosen per export or launch, not live | `project.godot` | 15 to 30 % | M |
| G7 | Done (WM-101). Tier L shadows: hard filter (`SHADOW_QUALITY_SOFT_VERY_LOW` still takes several PCF taps), boats beyond about 30 m do not cast | `sea_quality.gd` | 0.3 to 0.6 ms GPU | S |
| G8 | Done 2026-10-11: the vignette is gone on every tier (owner decision: no vignette at all) | | about 0.3 ms GPU on iGPU | |
| G5 | Done 2026-10-18 (branch `hudcost`): an `aa` graphics setting (SMAA, FXAA; `menus.md` §3); a first start on an integrated GPU (Intel, an AMD APU, the other integrated or software classes) picks FXAA, the Steam Deck, Apple and discrete GPUs keep SMAA; a saved settings file keeps the player's choice and `--aa` wins for its run. Not measured on an iGPU (nobody has one here): the estimate stays 1.5 to 3 ms for SMAA against 0.3 to 0.5 ms for FXAA on a UHD 620 at 1080p | `settings.gd` device defaults | 1 to 2 ms GPU on iGPU | S |
| G9 | Mobile textures: `rendering/textures/vram_compression/import_etc2_astc` is unset. Enabling it on today's BC set roughly doubles the imported size (pair with A1 and A3), or use Basis Universal (mode 4, UASTC with RDO), one transcodable texture for desktop and mobile. All dimensions are multiples of 4 (ETC2/ASTC-safe) | `project.godot` | phone builds | S to set, M to check |

Renderer compatibility:
- Forward+: works on all tiers, heaviest for integrated GPUs.
- Mobile: fits tier L and phones. SSR (tier H only) and the HDR range (G6) are missing; the sail shader's custom
  `light()`, `IN_SHADOW_PASS` and `VERTEX_ID` work; mist's `hint_depth_texture` (`mist.gdshader:16`) works.
- Compatibility (web): feasible, no compute used and 32F textures read with `texelFetch` only. No SMAA (FXAA or
  MSAA), no FSR (`settings.gd:368-380` already falls back to bilinear), glow levels ignored (L has no glow), mist's
  depth texture costs a copy, no SSAO (tier H only) or DOF (clip cameras only). Unchecked: depth-mode fog
  (`sky_rig.gd:200`) and the colour-correction LUT.

### Other CPU

| # | What | Where | Gain | Effort |
| --- | --- | --- | --- | --- |
| C4 | Done 2026-10-18 (branch `hudcost`, "HUD cost pass" below): the blocks build once per frame (a primitives memo and a cached extent: the world tags and the layout used to rebuild seven blocks a frame for their extents), the page, bug, wind, start, helm, bars, gauges and tables only when what they read may have changed (a content version: tick, text refresh, command, setting, selection, camera), `items()` and `colours()` cached, no per-point lambdas in the dial and the radar. `hud` on L, 16 boats, clock-matched: 0.59 to 0.24 ms (main thread 1.21 to 0.95 ms). Left: the primitives are string-keyed Dictionaries (about 150 allocations a frame in the per-frame blocks), the radar's 16 icons every frame, the rules pair loop in the tick | `scripts/hud/hud_canvas.gd`, `hud.gd` | done | |

## Estimated VRAM: one class (wm12), 16 boats, 1080p

| Item (MB) | L | M | H |
| --- | --- | --- | --- |
| Hull/deck/keel/transom liveries | 52 | 52 | 52 |
| Sail liveries | 34 | 34 | 34 |
| Ropes and cloth detail | 6 | 6 | 6 |
| Boatgen tiles (lossless copies) | 24 to 33 | 24 to 33 | 24 to 33 |
| Livery text (16 x 0.7) | 11 | 11 | 11 |
| Meshes (shared and dynamic) | 8 | 8 | 8 |
| Shadow atlas | 8 | 32 | 32 |
| Wake buffer | 0 | 2 | 2 |
| Render targets (rough; H adds SSR) | 40 | 60 | 90 |
| **Total today** | **about 190** | **about 235** | **about 270** |
| **After A1 to A3** (L: 1K hull, compressed tiles) | about 80 | about 140 | about 200 (4K kept) |

A race with both classes adds about 80 MB.

## Download size

- Imported content 115 MB for four classes on 2026-10-17 (a fresh import; the 237 MB of the audit counted stale
  output of older generator runs in `generated/`), roughly the pck size (VRAM-compressed .ctex is stored raw; Steam's
  compression shrinks it somewhat): liveries 25 MB per class (the 2K atlas and sails `tools/liverybake` stages by
  default; 4K only with `hd`), boats 5.9 MB, the shared tiling set 7.5 MB, cloth 0.75 MB, audio 0.8 MB, fonts and
  branding 1.4 MB. Tier L loads the same 2K set as M and H; there is no 4K set in the build. The 112 MB in `native/build`, `tests/previews` and `native/third_party` are
  excluded by `.gdignore`.
- After A1, A3 and A4: about 50 to 60 MB on desktop.
- ETC2/ASTC for mobile adds about 30 to 40 MB, or nothing with Basis Universal.

## Owner decisions

1. SMAA to FXAA on tier L (G5): done per device, not per tier (2026-10-18: a first start on an integrated GPU picks
   FXAA, a Graphics row lets the player choose); the measurement on a real laptop is still wanted.
2. 4K liveries only on tier H (A1).
3. AI decisions staggered by boat (C9): done in WM-102; it changes individual races but not the fleet averages.
4. A real cheap laptop to measure on (ideally Windows, Intel UHD): `--quality=L --no-vsync --perf-log --fleet=16`
   at `--render-scale` 1.0, 0.75 and 0.67, with `--aa=fxaa` and `--shadow-splits=0` (matches WM-016.29).

## Expected outcome

Packages 1 to 5: tier L with 16 boats at 60 fps realistic on i3 / Ryzen 3 laptops; a Celeron still needs a smaller
fleet or the potato tier. Phones become realistic only after package 6.

## Static inventory (2026-10-05)

Counted from the GLBs and an in-memory boatgen rebuild per tagged part; estimates are marked.

### Boats: triangles per part (LOD0 / LOD1 / LOD2)

| Part | wm7 | wm12 |
| --- | --- | --- |
| Hardware | 22.1k / 6.9k / 0.1k | 35.9k / 12.8k / 0.8k |
| of which winches | 4.1k (2 x 2.0k) | 11.8k (8 winches) |
| mast-foot blocks | 2.4k | 3.2k |
| clutches and organisers | 2.7k | 3.5k |
| halyards and coils (4 mm rope) | 3.7k + 0.9k | 4.1k + 0.9k |
| horn cleats | 2.3k | 2.3k |
| stanchions, lifelines, pulpits | none | 3.9k |
| Deck (with coachroof) | 23.0k / 7.2k / 2.5k | 24.3k / 7.6k / 2.7k |
| Hull | 13.0k / 3.7k / 1.2k | 12.8k / 3.8k / 1.2k |
| Mast, rigging, boom | 9.2k / 3.3k / 1.2k | 12.9k / 5.0k / 1.7k |
| Keel, rudder, wheel | 5.0k / 1.8k / 0.7k | 5.6k / 1.7k / 0.7k |
| Sails (same mesh on every LOD) | 3.7k | 4.7k |
| **Total** | **76k / 27k / 9.6k** | **96k / 36k / 11.9k** |
| Surfaces (draw calls) | 32 / 29 / 23 | 36 / 33 / 26 |

- LOD1 from 30 m, LOD2 from 100 m (`tools/boatgen/boatgen/build.py:135`): the chase camera at 15 to 35 m mostly
  draws LOD0. 16 x wm12 is 454k triangles and 464 surfaces before shadows; tier M shadows have 4 cascades to 100 m,
  H to 150 m (`sea_quality.gd:18,25`), so boats in range are drawn again per cascade.
- Visibility at 1080p, about 60 deg FOV: 1 px is about 2 cm at 20 m, 3 cm at 30 m, 10 cm at 100 m. A 10 to 14 cm
  winch is 5 to 7 px at 20 m but 2,036 triangles (28-segment revolve, `hardware.py`); halyards are under half a pixel
  even at 20 m; rigging turnbuckles 256 triangles each. **The boats are too detailed; hardware is the clearest waste.**
- Proposed budget: LOD0 (closer than about 15 m) 20 to 25k triangles, 12 surfaces or fewer; LOD1 (15 to 80 m, the
  chase model) 6 to 8k; LOD2 (80 to 250 m) 1.5 to 2k with the sail grids halved; LOD3 (beyond 250 m) under 500.
- Cuts (B1 to B6):
  - B1 winches to about 250 triangles;
  - B2 blocks, cleats and clutches to 40 to 80 each;
  - B3 halyards, coils and screws dropped from LOD0;
  - B4 deck stations 23k to about 10k;
  - B5 static parts merged by material;
  - B6 a reduced sail mesh on LOD2, where sails are 40 % of the boat.
- Runtime meshes per boat:
  - sail grids in two layers (26x14, 22x12, 26x16); native bend 47.8 us per boat, the kite 38.8 us; each update
    rebuilds the surface with `clear_surfaces` and `add_surface_from_arrays` (`boat_view.gd:668-673`);
  - running sheets: 1,869 vertices, 40 us per native update, 15 Hz on LOD1, hidden on LOD2 (`boat_view.gd:641`,
    `boat_sheets.gd:370`);
  - livery text: 1024x512 RGBA8 per boat, 2 MB (`livery_text.gd:9`);
  - wakes: a 512x512 buffer viewport redrawn every frame on M and H (`sea_wakes.gd:23,203`).

### Boats after WM-100 (2026-10-06)

One detailed model per class; the engine's automatic LOD simplifies it by size on screen; one material per boat;
the static parts in one node; flat fittings painted; a shadow proxy casts instead of the boat (sail_visuals.md §11.4).

| | wm7 | wm12 |
| --- | --- | --- |
| Surfaces drawn without sails (before) | 4 (29 at LOD0) | 5 (32 at LOD0) |
| Surfaces with the sails shown (main and one other) | 6 | 7 |
| Model triangles without sails, full detail (before LOD0) | 51k (72k) | 60k (92k) |
| Drawn by the engine's levels at 25 / 50 / 100 / 250 m, other boats | 13.6k / 7.1k / 6.6k / 3.1k | 30k / 16k / 8k / 3.6k |
| The own boat (LOD bias 32) at 25 / 50 / 100 m | 51k / 51k / 27k | 60k / 60k / 60k |
| Shadow casters per cascade | proxy (about 600 triangles, 2 draws) and the sails | the same |
| Staged textures of one class (imported) | boat atlas 14 MB, sails 7.5 MB, shared tiling atlas 7.5 MB (before 52, 30, 27 MB) | |

Per boat at chase range with 2 cascades about 20 draws (prepass and colour of 5 to 7 surfaces, proxy and sails per
cascade) where it was about 130: an estimate from the surfaces, to confirm with a windowed `matrix.py` run.

### Venue (example_bay, now practice_waters)

| Item | Triangles | Note |
| --- | --- | --- |
| Island terrain, 5 m grid (`venue_view.gd:11`) | about 33k (max 47k, estimate) | 1 draw, casts shadows; land shader 3 value noises per pixel |
| Trees and shrubs (`venue_view.gd:129-157`) | about 25 to 45k (estimate) | 1 draw, vertex colour |
| Quay, rock, harbour light | under 2k | |
| Marks, committee boat, flags | about 1 to 2k | course lines drawn in the sea shader (8 lines, 4 circles per sea pixel) |
| Sea grid L / M / H (`sea_quality.gd:11-25`) | 38k / 92k / 197k | to 24 km |
| Sky | none | 5 noise octaves per sky pixel; radiance rebuilt only on a parameter change |

The land factor in the water shader is 4 `texelFetch` per vertex from a 13x13 RG32F texture, uploaded only when the
wind moves a whole 45 deg sector (`sea.gd:285-309`): negligible. **The venue is about 6 to 9 % of triangles and 3 to
5 draws: not the problem.** Optional: thin the trees (V1), halve the land grid away from shore (V2), trees and LOD2
boats not casting shadows on L (V3).

### Textures (VRAM estimate)

| Owner | Files | VRAM |
| --- | --- | --- |
| Baked livery hull and deck, 4096x2048 and 4096x1476, 3 maps | 10 per class | about 60 MB per class |
| Sail livery up to 1160x2048, 4 per sail | 12 to 16 per class | 30 MB (wm7), 38 MB (wm12) |
| Boat tiling textures 512x512 jpg, uncompressed | 207 files, 23 distinct | 32 MB resident |
| Rope livery | 14 | 5 MB |
| Sail cloth detail 3 x 512x512 | 3 | 4 MB |
| Livery text | runtime | 2 MB per boat |
| Sea detail, caps, wake | runtime | under 2 MB |
| Boot splash (uncompressed), icons | 3 | 5 MB, boot only |
| HUD, menus, fonts | procedural + 5 TTF | small |

The sail relief images live in `data/liveries` and are baked into the normal maps: no runtime cost.

### Commits since 432fad0 (2026-10-04 to 05)

| Change | Cost |
| --- | --- |
| WM-088 coachroof, leads, lifelines | +4k triangles on LOD0 (72k to 76k, 92k to 96k), +1k on LOD1 |
| WM-089 draped sheets | deck height field built once per class; routing inside the 40 us update |
| WM-090 fabric sails | Charlie sheen instead of Blinn-Phong, same cost (`sail_baked.gdshader:59-74`); relief baked offline |
| Menu live backdrop | **a full race scene with 4 AI boats while the menu is open** (`menu_stage.gd:9,41-84`): the menu costs as much as a race |
| Look panel | developer only, `_process` returns early when closed (`look_panel.gd:420`) |
| RRS 2025-2028, bowsprit overlap | a few flops per boat pair per tick (`rules.cpp:495`, `world.cpp:247`) |
| Race end | UI and finish camera at the finish only |
| Branding | icons and a 4 MB splash, boot only |
| Earlier: whitecaps, SMAA, haze, LUT, SSAO on H, DOF | sea per pixel +4 to 6 `exp` and 1 texture read |

Menu fix (M1): done (WM-101): on tier L the backdrop has 2 boats, no sun shadows and a 30 fps cap.

### Shaders by per-pixel cost

- Very heavy: `water_l/m/h` (sea_common). Vertex: up to 22 wave components plus 8 fetches (exposure, land). Pixel:
  H re-loops 22 components for the faded slope; puffs (10); 2 to 4 detail taps plus glint; whitecaps (4 to 6 `exp`,
  1 tap); wake tap; 12 overlay distance tests. Covers 50 to 70 % of the screen.
- Heavy: `sail.gdshader` procedural cloth (loops of 3, 6, 3, hashes, custom `light()`); fallback only, baked
  liveries use `sail_baked`.
- Medium: `boat_baked` (up to 10 reads, deck non-slip blend, derivative normals); `sail_baked` (5 reads, custom
  `light()`); `boat_shadow` (polygon loops).
- Light to medium: `sky` (5 octaves, sky pixels only), `land` (3 noises), `wake` and `bow_wave` (wave loop in the
  vertex stage), `mist` (2 reads, alpha blended).
- Light: `boat.gdshader` (4 taps), `wake_normal`, the grade (in the tonemap pass; there is no vignette).

Cheaper sea on L (W1): no whitecaps or puffs, the course overlays on their own mesh instead of in every sea pixel,
1 detail tap.

### Ranked static costs

1. Boat triangles x fleet x shadow cascades (about 0.45M plus shadows for 16 boats; LOD0 at chase range). The cuts
   above, LOD1 from about 15 m, LOD2 from about 80 m, a LOD3 and reduced sails: boat triangles -60 to 70 %.
2. Draw calls: 30 to 37 surfaces per boat, own livery materials, plus shadow passes: about 1,000 or more for 16
   boats. Merge static parts per material.
3. Sea pixel shader on integrated GPUs (W1).
4. Shadows on L: 1 to 2 cascades over 40 m, no casting from LOD2 boats or trees.
5. Textures for phones: 2048 hull and deck, 1024-wide sails, compressed shared tiles (A1 to A3).
6. Menu backdrop (M1).
7. The venue (V1, V2): optional.

## Measured cost per feature (2026-10-05)

Windowed ablation runs on the dev Mac (Apple M5, 10-core GPU), 1920x1080 render pixels, `--race --fleet=16
--watch --seed=7`, start camera `--skip=185` (fleet bunched before the gun), open leg `--skip=330`, 26 s per run,
first 6 s dropped. One run per configuration, on battery; some runs were capped by Low Power Mode (90 fps) or the
120 Hz display, which lowers the GPU clock, so GPU differences under about 1 ms are noise. Draw and primitive
counts are exact; CPU section times are fair. GPU ms from Vulkan (MoltenVK) timestamps (Godot's Metal driver
reports 0). Editor binary, so GDScript ran as a debug build. Flags and the core benchmark are on branch
`perf-measure`; driver and data: `matrix.py`, `agg.py`, `perf/runs/*.csv`.

### Baseline, 16 boats (start / leg)

| Tier | GPU ms | Main-thread CPU ms | Renderer CPU ms | Draws | Primitives |
| --- | --- | --- | --- | --- | --- |
| L | 4.6 / 4.0 | 2.8 / 2.2 | 3.2 / 2.8 | 429 / 336 | 395k / 315k |
| M | about 5.0 / 4.0 | 3.3 / 2.8 | 3.5 | 548 / 414 | 497k / 479k |
| H | 9.5 / 6.7 | 4.1 / 1.9 | 5.9 / 5.0 | 701 / 465 | 875k / 636k |

Metal, tier M, full power: 3.8 ms per frame at the start (262 fps), 5.5 ms on the leg. Video memory 350 to 510 MB.
On this Mac the frame is main-thread CPU plus renderer CPU; the GPU is not the limit. **Draw calls are.**

### Removing X saves (tier M, start camera)

| Removal | GPU ms | CPU ms | Draws | Primitives |
| --- | --- | --- | --- | --- |
| Boats not drawn (sim, sails, wakes still run) | about 1 to 1.5 | | 386 | 353k |
| Fleet 16 to 4 | about 1.3 | about 0.8 main | 266 | 102k |
| Sun shadows off | 0.2 to 0.5 | renderer | 292 | 241k |
| Boats cast no sun shadow | 0.3 | renderer | 290 | 240k |
| HUD | about 0 | 0.1 to 0.2 | 93 to 142 | |
| All boats on LOD2 | about 0.2 | 0.1 (sails) | 107 | 224k |
| Boat hardware hidden | noise | | 53 | 92k |
| Sails | about 0.5 | 0.4 | 59 | 57k |
| Rigging and sheets | noise | 0.1 | 48 | 39k |
| Wakes, bow waves, spray | noise | 0.5 | 34 | 47k |
| Water as a flat plane | 0 | | about 1 | 81 to 92k |
| Venue (land, quays, rocks) | 0 | | 4 | 80k (leg) |
| Post, AA off or FXAA, sky | 0.3 or less each | | | |
| Audio | | 0.35 to 0.6 | | |
| Course visuals | | 0.17 to 0.27 | | |

### Core tick, 16 intermediate AI boats (us per 50 ms tick)

| Phase | Mean | p99 | Max |
| --- | --- | --- | --- |
| Free sailing | 170 | | |
| Sequence | 460 | | |
| Gun to +60 s | 710 | | |
| Racing | 810 | 4,200 | 9,700 |

Without AI the same 16 boats cost 350 to 375 us per tick: the AI is about half the mean and all of the spikes.
24 boats: 1.45 ms mean, 13 ms max. A spike lands in one frame, so it shows as a hitch.

After WM-102 (C2, C2b, C3, C9), `windmark_race_bench` seed 7, the build before and after run back to back on a
quiet M5 (the audit's numbers above were taken on a busier machine), µs per tick, mean / p99 / max:

| Phase | 16 boats before | 16 boats after | 24 boats before | 24 boats after |
| --- | --- | --- | --- | --- |
| Free sailing | 88 / 94 / 1,225 | 57 / 71 / 244 | 129 / 144 / 1,247 | 72 / 76 / 146 |
| Sequence | 244 / 1,509 / 2,400 | 123 / 405 / 613 | 690 / 3,505 / 6,188 | 214 / 598 / 944 |
| Gun to +60 s | 376 / 1,451 / 1,677 | 105 / 252 / 286 | 701 / 3,178 / 4,116 | 208 / 597 / 669 |
| Racing | 426 / 2,227 / 3,964 | 124 / 416 / 938 | 766 / 4,357 / 7,208 | 186 / 463 / 964 |
| First finish to close | 145 / 1,213 / 1,461 | 63 / 100 / 238 | 485 / 1,942 / 2,452 | 127 / 290 / 460 |

Without AI, racing: 16 boats 201 to 77 µs mean, 24 boats 307 to 121. Seeds 3, 11 and 21 at 16 boats: racing max
631 to 851 µs.

### AI skippers alone after WM-236 (2026-12-06)

Same method (`AI_REL=<kind> AI_SEEDS=1,10`, Release, M5, one process at a time), main before WM-236 against the
branch; `big` is 16 Medium wm7, `bigmix` 16 boats of the three levels and both classes, `fleet21` ten wm21 (the
largest class). The two builds race different races (the decisions changed), so a few per cent either way is the
races, not the code:

| Fleet | Build | Mean | p50 | p99 | p99.9 | Max |
| --- | --- | --- | --- | --- | --- | --- |
| big | main | 12.4 to 12.7 | 5.3 | 137 to 140 | 284 to 289 | 604 to 749 |
| | WM-236 | 13.1 | 5.5 | 132 | 279 | 5,620 (one tick) |
| bigmix | main | 10.8 to 11.1 | 5.3 to 5.5 | 119 to 121 | 286 to 290 | 797 to 799 |
| | WM-236 | 12.3 | 5.5 | 137 | 275 | 782 |
| fleet21 | main | 11.0 to 11.6 | 2.8 to 3.0 | 199 to 211 | 377 to 405 | 809 to 940 |
| | WM-236 | 11.9 | 3.0 | 213 | 409 | 1,104 |

The removed tactics (reading the water, bad-air anticipation with the per-tick shadow snapshot of every boat) paid
for the new checks (manoeuvre arcs against course objects, the penalty turn's own track against the boats around,
twice a second). The cost is where it was: about 12 µs per tick for 16 boats on average. Single decisions of a big
boat in a crowd still take several milliseconds now and then (the keep-clear candidates against every hull near
her; 10 ms seen once in 2.2 million ticks of wm21, 5.6 ms once for `big`): above the 2 ms per tick of `ai.md` §1.

### AI skippers alone, 16 boats (WM-130, 2026-10-15)

The skippers' step timed on its own every tick from the warning signal to the close (`AI_REL=big|bigmix
AI_SEEDS=1,10`, `windmark_ai_race_tests`, Release, M5, one process at a time; `big` is 16 Intermediate wm7 boats on
the default course, `bigmix` 16 boats of every level and both classes; the wind cycles 8, 11, 15, 19 kn over the
seeds), µs per tick over the ten races:

| Build | Fleet | Mean | p50 | p99 | p99.9 | Max |
| --- | --- | --- | --- | --- | --- | --- |
| main before WM-126 | big | 24.0 | 4.8 | 249 | 408 | 815 |
| | bigmix | 23.4 | 4.7 | 250 | 443 | 769 |
| WM-126 fixes alone | big | 25.9 | 5.0 | 261 | 446 | 1,087 |
| | bigmix | 23.8 | 4.8 | 259 | 452 | 971 |
| WM-126 + WM-130 | big | 12.4 | 4.9 | 140 | 293 | 838 |
| | bigmix | 12.8 | 4.8 | 166 | 343 | 679 |
| main with the heel model and WM-119's fixes | big | 18.8 | 4.8 | 206 | 332 | 574 |
| | bigmix | 22.9 | 4.9 | 234 | 368 | 680 |
| the same merged with WM-126 + WM-130 | big | 10.1 | 4.8 | 110 | 246 | 539 |
| | bigmix | 11.1 | 5.0 | 126 | 261 | 520 |

The rows "WM-126 fixes alone" and "WM-126 + WM-130" race the same races bit for bit (the cost cut does not change a
decision): the mean halves and the 99th percentile drops by about 40 %; against main with the new heel model the
merged branch halves the mean and the 99th percentile too (the last two rows race different races). The cost was the keep-clear candidate
evaluation (ai.md §7.2: about 70 % of the AI time, nearly all of it hull-to-hull gaps along the predicted tracks):
the candidate held from the last decision is now checked first and stands when it is still clear, and the others are
taken in the order of a lower bound of their cost, so the track checks of candidates that cannot win are skipped. The
mean is about 0.8 µs per boat per tick; the worst ticks (several boats keeping clear at once) stay under 1 ms.

The whole core tick is now dominated by the rules engine, not the AI: in a `sample` profile of the 16-boat race
(`Rules::update` about three quarters of the tick, the AI about 13 %, the boats 8 %), a fifth of the tick is
`polar_vmg`, which the rules
engine calls for every boat on every tick whose true wind speed changed (it always does) to find the close-hauled
angle by scanning the polar. WM-140 replaced the scan with a per-class table (next section).

### Rules VMG angles from a per-class table (WM-140, 2026-10-16)

`rules.md` §3.7: the close-hauled and running angles (and the VMG speeds of projected finishes and course scaling)
come from a table built when the performance file loads, not from a 361-angle scan of every config per boat per
tick. The table is the scan's answer as a staircase in wind speed: each change of winner found by bisection over the
float bits, near ties kept as candidates, indexed every 0.05 m/s. A lookup equals the scan bit for bit (unit test:
every 1 mm/s from -0.1 to 24 m/s, every 1021st float from 0.5 to 21 m/s, both sides of every switch: max angle and
speed difference 0 for wm7 and wm12), so the races are unchanged (bench checksums identical before and after).
Table: wm7 42 up / 76 down segments, 3.9 KB; wm12 31 / 21, 2.6 KB. Build 3 ms (wm7) and 13 ms (wm12) at load; a lookup
0.08 to 0.15 µs against 9 µs for the scan.

`windmark_race_bench` seed 7, Release, M5, the two builds alternated eleven times, the run with the lowest total of
each shown (the four lowest totals of each within 1 %), µs per tick, mean / p99 / max:

| Phase | 16 boats before | 16 boats after | 24 boats before | 24 boats after |
| --- | --- | --- | --- | --- |
| Free sailing | 46 / 54 / 92 | 23 / 29 / 54 | 71 / 82 / 125 | 36 / 42 / 83 |
| Sequence | 96 / 245 / 566 | 73 / 232 / 566 | 189 / 445 / 726 | 155 / 416 / 698 |
| Gun to +60 s | 100 / 126 / 215 | 77 / 100 / 196 | 176 / 240 / 306 | 140 / 204 / 274 |
| Racing | 101 / 168 / 333 | 78 / 145 / 313 | 169 / 336 / 827 | 133 / 304 / 838 |
| First finish to close | 70 / 138 / 251 | 46 / 82 / 224 | 111 / 274 / 408 | 76 / 234 / 356 |
| Whole race | 92.5 | 69.3 | 154.3 | 119.1 |

About 23 µs per tick off at 16 boats and 35 at 24 (a quarter and a fifth of the tick); the spikes are the AI's and
barely move.

### Menu backdrop (4 boats)

3.2 ms per frame (about 310 fps): GPU 2.6 ms, main 1.0 ms, about 300 draws, 280 to 340k primitives, about two
thirds of a race scene.

### Verdicts

- **Boats:** draw calls, not triangles. LOD0 is 34 surfaces per boat; forcing LOD2 halves the primitives but barely
  moves the GPU. The cost is per-surface draws, repeated in up to 4 shadow cascades. Hardware detail costs
  triangles and memory but little measured time on this Mac (it matters more on a non-tile laptop GPU).
- **Shadows:** about 53 % of all draws, the biggest structural item.
- **Venue, water, sky, post:** each cheap. Removing them does not make the game fly.
- **Sails:** 0.5 to 0.9 ms CPU and 59 draws; the shaping is native, the overhead is per-sail GDScript.
- **Physics, AI, rules:** small on average (0.1 to 0.2 ms per frame); the AI spikes are the risk.
- **HUD:** 0.1 to 0.2 ms CPU but 90 to 140 draws. **Audio:** 0.35 to 0.6 ms GDScript, high for what it does.

### Scaling to cheap laptops

M5 is about 2.3x an M1 in compute and 2.25x in bandwidth, so an Intel UHD 620 has about 1/14 of its compute and
1/5.6 of its bandwidth. Tier M at 1080p (3 to 5 ms here) is roughly 30 to 60 ms there; tier L at 0.67 render
scale about 15 to 25 ms. Shadow and post passes cost relatively more on a non-tile GPU. The menu backdrop would
take 15 to 35 ms. An i3 laptop CPU: frame CPU of 6 to 7 ms here becomes 15 to 17 ms (borderline for 60 fps), and
AI tick spikes become 10 to 25 ms hitches.

### What would make it fly (measured ranking)

1. **Shadow casting:** a cheap proxy caster per boat (LOD2 or hull and sails), hardware out of the shadow pass,
   fewer cascades or a shorter distance on L and M: about 290 draws and 240k primitives.
2. **Boat draw calls:** merge surfaces per boat by material (G3, B5), LOD1 from about 15 m, no hardware at distance.
3. **AI spikes:** spread AI planning across ticks (C9) plus the hull gap geometry (C2): no 4 to 10 ms ticks (done,
   WM-102: under 1 ms at 16 and 24 boats on M5).
4. **Main-thread GDScript:** sails, wakes and audio (about 1.5 to 2 ms) native or at a lower rate for boats nobody
   is watching (C5, C6, C7); the simulation on a second core (C1).
5. **Low-end defaults:** tier L and 0.67 render scale on integrated GPUs (G1); a lighter menu backdrop on L (M1).

Re-run for clean numbers on AC power, avoiding the display refresh cap, with 3 repetitions (`matrix.py PLAN 3`),
and on a real Windows laptop with Intel UHD graphics.

## Before and after on another machine

Tags: `perf-before` (the last commit before WM-100 to WM-103, with the measurement flags) and `perf-after`. Each
side gets its own folder, its own native build and its own generated boats:

```
git clone https://github.com/MarkoKuret/windmark.git wm-after
cd wm-after && git checkout perf-after && game/native/build.sh && game/tests/run_boat_import_test.sh && cd ..
git -C wm-after worktree add ../wm-before perf-before
cd wm-before && game/native/build.sh && game/tests/run_boat_import_test.sh && cd ..
```

Needs Godot 4.6, CMake, Ninja and Python 3 with numpy, scipy, pillow and moderngl. Run each side the same way, on AC
power, Low Power Mode off, one at a time, nothing else running:

```
godot --path game --resolution 1920x1080 res://scenes/sail_test.tscn -- --race --fleet=16 --watch --seed=7 \
  --skip=185 --quality=M --no-vsync --perf-log=start_M.csv --perf-seconds=60
```

Repeat with `--skip=330` (open leg) and `--quality=L`, three times each, and compare the median `fps`, `main_ms`
and draw calls in the CSVs.

## Low-end pass (2026-10-17, branch `lowend`)

What the audit's open items came to, measured headless on the dev Mac (M5, Godot 4.6.3, the GDExtension's debug
build): `--race --fleet=16 --watch --seed=7 --skip=185 --no-vsync --perf-seconds=20`, the first 5 s dropped, medians
of the per-second means; a busy loop on another core keeps the clock up (without it the main thread reads about
twice as long and single runs differ by 30 %; with it two runs of the same build agree within 3 %, the `input`
section 0.025 ms in every run as the clock check). The GPU reads 0 headless: the sky figure is an estimate.

| Change | Tier | Before | After | What |
| --- | --- | --- | --- | --- |
| Sea height from the native sampler (`Sea.height_at`: the course marks take 30 heights a frame) | L | course 0.139 ms | 0.055 ms | main 1.34 to 1.21 ms |
| | M | course 0.137 ms | 0.056 ms | |
| Wake nodes touched only when a wake comes or goes | L | wakes 0.118 ms | 0.109 ms | |
| Other boats' ribbons at most 30 times a second (spec §5) | M | wakes 0.483 ms | 0.230 ms | at 145 fps; about half of that at 60 fps. Main on M 1.68 to 1.33 ms with the row above |
| Whitecap texture and grade LUT from `user://cache` (A6) | all | 207 + 31 ms per light at load | 0 ms | the race scene's build: core 44 ms, boat views and liveries 124 ms, venue 192 ms, course 13 ms, pause menu and results 222 ms, sea and sky before the scene's `_ready` about 250 ms (now about 10 ms); the race scene built (16 boats, headless, from the engine's start, cold and warm cache alternated three times, medians) 1.46 s to 1.19 s |
| Sky cumulus in the half-resolution pass (G4) | L | every sky pixel 7 value noises | a quarter of them | estimate 0.2 to 0.4 ms on a UHD 620 at 67 % of 1080p |

Main thread on L after the pass, 16 boats, clock-matched: 1.20 ms, of which `hud` 0.58 (`Hud.tick` and
`Hud.frame`; with `--no-hud` 0.08, and the whole process step 1.95 to 1.40 ms), `sails` 0.19, `wakes` 0.11, `audio`
0.09, `course` 0.055, `sim` 0.04, `sea` 0.03, `camera` 0.03, `boats` 0.025, `input` 0.025. The HUD is now half of the
game's own main-thread work on L (C4). Clock-matched, these are about 2.5 to 3x on an i3 or Ryzen 3: about 3.5 ms,
plus the renderer's draw submission on the same thread.

Checked and already right: the first start on an integrated GPU picks L at 67 % and the Steam Deck L at Auto
(native 1280 x 800), WM-101, `menus_test`; the boatgen tiling textures are VRAM-compressed and shared (A2); the
liveries are 2K on every tier (no 4K in the build); C5 to C8 and C1 are in (WM-103).

## HUD cost pass (2026-10-18, branch `hudcost`)

C4, measured as above (L, 16 boats, `--watch --seed=7 --skip=185`, 20 s, the first 5 s dropped, medians of the
per-second means, two runs each, a busy loop on another core; `input` 0.025 ms in every run). The `hud` column is
`Hud.tick` plus `Hud.frame`. A profile with timers round the suspects (not committed) put 0.55 of the 0.59 ms in
the frame's redraw: 0.30 ms of it was `keep_clear_rects` (the world tags keep clear of the blocks) rebuilding seven
blocks' primitives for their extents, then the instrument page 0.07 (the dial 0.02), the radar 0.05, the start block
0.03, the wind page and the race bug 0.02 each, `items()` 0.04 over 19 calls; the tick side was 0.025 ms a frame
(the rules pair loop 0.01). Text formatting runs at 4 Hz already and cost nothing measurable.

| Change | hud before | hud after | main thread |
| --- | --- | --- | --- |
| Blocks built once per frame: a primitives memo keyed on the frame, scale and size, and the extent kept while the primitives are unchanged (`hud_canvas.gd`) | 0.59 ms | 0.36 ms | 1.21 to 1.00 ms |
| `items()` kept for its density, phase and assist, `colours()` per palette, gauge node names set only on a sail change, the canvas list kept, the font cache keyed by an int, no per-point lambdas in the dial and the radar | 0.36 ms | 0.34 ms | |
| The page, bug, wind, start, helm, bars, gauges and tables built only when what they read may have changed (a content version raised on a tick, a text change, a command, density, assist, selection, palette, phase, the camera coming or going; `hud.md` §1); the world tags, radar, map, next-mark arrow and the fading finish card still build every frame | 0.34 ms | 0.24 ms | 0.95 ms |

At 60 fps on a real low-end machine the last row helps less than at the dev Mac's 145 fps: a tick comes every third
frame there, so those blocks build on a third of the frames instead of a seventh. The race HUD previews
(`tests/race_hud_preview_dump.gd`, 23 shots) are byte-identical before and after every row; `hud_test`,
`race_hud_test` and the layout check pass.

## Loading behind the fade (2026-11-07, branch `loading`)

WM-206 and the cheap part of WM-180. Measured headless on the dev Mac (M5, Godot 4.6.3, the GDExtension's debug
build) with `tests/load_cost.gd` (`game/README.md` "Scene builds and the warm-up"): the build from the load of the
scene file to the end of its `_ready`, a 16-boat quick race (pause menu and results screen), before (`ee450bc`) and
after run alternately, 6 processes each (the menu and free sail 4 and 3), medians. The machine was shared with
other builds (load average 30 to 150 on 10 cores), so single runs spread by 20 %; the before and after runs
alternated so both saw the same load. Headless the GPU does nothing: no textures go up and no pipeline compiles,
so a windowed build is longer (the freeze seen at Start race in a window is about 1.2 s; not measured here).

| Build | Before | After | What |
| --- | --- | --- | --- |
| Race, from the engine's start (cold) | 1190 ms | 1108 ms | the pause menu's and results screen's controls built on first open; their scripts still compile with the scene (pause 120 to 175 ms, results 28 to 44 ms of script compilation when nothing loaded them yet) |
| Race after the main menu (Start race) | 518 ms | 468 ms | the menu has compiled the shared menu scripts: pause 11 to 19 ms, results 22 to 37 ms left |
| Race again (second build in the process) | 466 ms | 408 ms | pause and results 0 ms |
| Main menu with its backdrop, cold / second | 1170 / 597 ms | 1181 / 595 ms | unchanged (not touched) |

The race build after the main menu, by part (after, medians): venue 215 ms (terrain mesh and trees in GDScript),
boat views and liveries 105 ms, core 53 ms, results 29 ms, pause 16 ms, course 10 ms, audio 6 ms, the rest (load
and instancing of the scene file, sea and sky before the scene's `_ready`) about 30 ms. What is left of WM-180: the
venue build baked per venue (about 215 ms), the livery texture means in the sidecar (part of the 105 ms), and the
cloth tiles to compress mode 2 (A9a).

The loading line (`menus.md` §5) shows on these builds: every one of them is over 0.3 s here, and a windowed build
is longer. The warm-up adds at least 3 frames of navy after the build (about 20 ms headless; at 60 fps 50 ms) and
at most 1 s while pipelines still compile; its pipeline counts (`--fade-log`) read 0 headless, so whether the first
frames after the fade in are free of compilation stutter can only be checked in a window: `godot --path game --
--fade-log`, Start race, Race again, Main menu, and read `in_pipelines` (draw 0 means no stutter from a
compilation; `warm_pipelines` shows what was compiled under the navy, `warm_frames` and `warm_ms` how long it
held). The first start after a driver or engine update compiles the most (the shader cache is empty then).


## Graphics cost on the M5 (2026-12-06, WM-240)

The owner: the game pushes the M5 MacBook Pro hard while it does not look that good. Measured headless on the dev
Mac (M5, Godot 4.6.3, the GDExtension's debug build) while other builds kept the machine busy (load average 18 to
30 on 10 cores), so single CPU runs spread by 10 to 20 % and only differences above that count. Headless the GPU and
the render thread read 0, so the GPU columns come from three sources, each marked: **W** the windowed ablation of
2026-10-05 above (M5, 1920 x 1080, Vulkan timestamps, 16 boats), **P** the offline proxy measured now on the M5's GPU
(`tests/water_cost.py`: the sea's own shading through OpenGL on Metal, one sample per pixel, good for ratios), **E**
estimates from the pass's pixel count and shader. The race: `--race --fleet=10 --watch --seed=7 --skip=185`, the
chase camera; `tests/perf_matrix.py` runs it (headless by default; `--window` for the GPU, below).

### What the owner's machine was running

The owner's settings file (`user://settings.cfg`, version 1): **tier H, render scale 100 %, vsync on, no frame rate
limit**. On a 14-inch MacBook Pro that is every Retina pixel (3024 x 1964 fullscreen, 5.9 M pixels, 2.9 times
1080p) on the heaviest tier, at the ProMotion screen's **120 Hz**. The render scale had no row since 2026-11-10, so
the 100 % saved by an older build's row could not be undone from the menus. The frame rate cap, the render scale
and one wasted sea pass explain the heat; the scene itself has no expensive features (no volumetric fog or clouds,
no glow, no TAA or MSAA, no positional lights, sky radiance redrawn only when the light steps).

### Cost per feature and tier

GPU ms per frame at 1920 x 1080 unless noted; "busy" is ms x frames per second (a GPU busy 60 % of the time runs hot).

| Feature | L | M | H | Source | What it buys on screen |
| --- | --- | --- | --- | --- | --- |
| Whole frame, GPU (start / open leg) | 4.6 / 4.0 | 5.0 / 4.0 | 9.5 / 6.7 | W | |
| Frame rate 120 Hz against 60 | x2 | x2 | x2 | | nothing a sailing camera needs; the frames are smoother on a 120 Hz screen |
| Render scale 100 % on Retina against Auto (5.9 M against 2.33 M pixels) | about x2.3 on the pixel work | x2.3 | x2.3 | E | a sharper image on a 2x screen, where the eye barely resolves the difference at this distance |
| Sea's own shading, whitecaps off (game default), 1930 x 1206 | 0.78 + **0.66 wasted** | 0.84 + **0.76 wasted** | 0.93 + **0.79 wasted** | P | the wasted part drew nothing: the whitecap sums ran with the caps off (fixed) |
| the same at 3024 x 1964 | 1.57 + **1.64** | 1.70 + **1.87** | 1.96 + **1.90** | P | |
| Sun shadows (cascades, atlas, filter) | 1, 2048, hard: about 0.1 | 2, 2048, soft low: 0.2 to 0.5 | 4, 4096, soft medium, the sea receives them: about 1 to 2 | W (M), E | boat and sail shadows on the boats; on H on the water too (L and M draw the boats' shadows on the water instead) |
| Boats casting sun shadows | | 0.3 | | W | |
| Boats drawn | | 1 to 1.5 | | W | the boats |
| Sails | | about 0.5 | | W | |
| Wakes, bow waves, spray, mist | | noise (under 0.3) | | W | wakes; GPU cheap, CPU below |
| Wake normal buffer (512 x 512 view) | none | under 0.2 | under 0.2 | W, E | the wake's ripples on the sea |
| Screen-space reflections | none | none | about 1 to 2 | E | boats and sails mirrored in the sea |
| SSAO (half size) | none | none | 0.3 to 0.6 | E | contact shading under fittings and in the cockpit |
| Depth of field | none | clip cameras only | clip cameras only | | nothing in the chase camera |
| Glow | off | off | off | | |
| Distance fog | in the main pass | | | | haze |
| Sky with cumulus | half-res pass | full res, under 0.3 | under 0.3 | W | clouds; the radiance map is redrawn only when the light steps |
| SMAA | under 0.3 | under 0.3 | under 0.3 | W | smooth edges on rigging and sails |
| FSR 1 upscale (scale under 1) | 0.2 to 0.4 at native output | | | E | |
| Sea grid vertices | negligible | | | | |

Main thread (CPU, headless, medians of 3 runs of 10 s, ms per frame; the render thread's draw submission adds about
3.2 (L), 3.5 (M) and 5.9 (H) ms per frame, W):

| Section | L | M | H |
| --- | --- | --- | --- |
| Main thread total | 2.36 | 2.48 | 2.50 |
| HUD | 0.62 | 0.61 | 0.62 |
| Sails | 0.46 | 0.38 | 0.48 |
| Wakes | 0.28 | 0.53 | 0.45 |
| Audio | 0.26 | 0.25 | 0.26 |
| Course | 0.17 | 0.17 | 0.17 |
| Sim, sea, camera | 0.10 each | 0.10 each | 0.10 each |
| Boats | 0.06 | 0.06 | 0.06 |

The whole process (headless, tier M, 30 s of race after loading): 10.3 s of CPU at 120 fps, 7.2 s at 60 fps; in a
window the render thread and the GPU halve as well.

### What changed (no look change)

1. **60 fps limit by default on laptop-class GPUs** (Apple, integrated, Steam Deck; `menus.md` §3 device defaults):
   a new settings file starts with it, and a version 1 file whose limit is off takes it once (off was the only
   default before). The Frame rate limit row in Advanced still offers Off, 90, 120 and 144.
2. **30 fps while the window has no focus** (or the player's lower limit), the player's limit back with the focus.
3. **Render scale back to Auto** for a version 1 file (the value came from a row the menus no longer have). Auto
   draws at most 2.33 M pixels (1930 x 1206) and FSR 1 upscales to the window. This one changes the look a little on
   a Retina screen: the owner judges it (below).
4. **The sea skips the whitecap step when the whitecaps are off**: pixel-identical (offline preview, max difference 0
   on L, M and H) and the sea's own shading 1.6 to 0.9 ms (M, 1930 x 1206; 3.6 to 1.7 ms at 3024 x 1964), every
   tier, every wind over 10 kn.
5. `--fps-limit=N` for measured runs; `tests/perf_matrix.py` runs a per-feature plan headless or in a window.

### Before and after (estimates from the table, 14-inch MacBook Pro, 10 boats at the start)

GPU work per frame scaled from the 1080p figures with about 70 % of the frame proportional to the pixels.

| Setup | GPU ms per frame | Frames per second | GPU busy |
| --- | --- | --- | --- |
| The owner's before: H, 100 % (5.9 M px), 120 Hz, no limit | about 22 + 1.9 wasted | GPU bound, about 40 to 45 | 100 % |
| The owner's after: H, Auto (2.33 M px), 60 fps | about 9.5 | 60 | about 57 % |
| M at Auto, 120 Hz (a new Apple player before) | about 5.4 + 0.8 wasted | 120 | about 74 % |
| M at Auto, 60 fps (a new Apple player after) | about 5.4 | 60 | about 32 % |

The CPU follows the frame rate: main thread 2.5 ms and render thread 3.5 to 6 ms per frame, so about 0.7 of a core at
120 fps and 0.35 at 60.

### For the owner to check in a window

The GPU only reads in a window (Godot's Metal driver reports 0, so these run on Vulkan through MoltenVK). On AC power,
Low Power Mode off, nothing else running:

```
python3 game/tests/perf_matrix.py --window --driver vulkan --resolution 3024x1964 --tiers M,H --reps 2 --csv perf_window.csv
```

about 25 minutes, one window at a time; it fills the per-feature GPU column of the table above for this machine. To
see the heat itself, Metal, the game's own settings, with the GPU's busy share and power in a second terminal:

```
godot --path game res://scenes/sail_test.tscn -- --race --fleet=10 --watch --seed=7 --skip=185 --perf --fps-limit=0 --render-scale=1.0 --quality=H
godot --path game res://scenes/sail_test.tscn -- --race --fleet=10 --watch --seed=7 --skip=185 --perf --fps-limit=60 --quality=H
sudo powermetrics --samplers gpu_power -i 1000 -n 30
```

### Options that change the look (the owner decides)

| Option | Saves (M5) | Loses | Preview |
| --- | --- | --- | --- |
| Render scale Auto on Retina (applied with the settings migration; put `render_scale=1.0` back in `settings.cfg` to undo) | about 55 % of the pixel work | a little sharpness; the offline stand-in shows thin stays a touch softer | `game/tests/previews/wm240_render_scale_crop.jpg` (side by side), `_native.jpg`, `_auto.jpg` |
| Play on M instead of H on the M5 | about half the GPU (9.5 to 5.0 ms at 1080p) | sea reflections of the boats (SSR), contact shading, real shadows on the water (drawn ones instead), 4 cascades, the per-pixel slope of faded waves, wakes of every boat (7 on M) | windowed: the commands above with `--quality=M` |
| SSAO off on H | 0.3 to 0.6 ms | contact shading in the cockpit and under fittings | windowed: `--ssao=off` |
| 2 shadow cascades on H | about 0.5 to 1 ms | crisper near shadows | windowed: `--shadow-splits=2` |
| Sky cumulus in the half-resolution pass on M and H (as L) | 0.1 to 0.3 ms | slightly softer cloud edges | windowed: `--quality=L` shows the L sky |
