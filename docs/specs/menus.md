# Menus

The front end's menus before the phase 4 online screens: the main menu, the session setup it writes, the settings
the in-race pause menu, the race end with its results screen (§5) and the local race history (§6). The session setup is `GameSetup` (`game/scripts/game_setup.gd`); the options are those
of `controls.md` §6, `cameras.md` §3 and §6, `hud.md` §14, `water_render.md` §7 and `audio.md` §1.1.

## 1. Main menu

The project's main scene: the wordmark top-left, the live backdrop (§4), the **menu card** bottom-left with few,
large items, and the build in the bottom-right corner. Items, top to bottom: **Continue**, **Race**, **Free sail**,
**Settings**, **Quit**. The card holds the items alone: no hint under an item and no line explaining the keys
(owner, 2026-11-10: the names say it, and explanatory text everywhere read as clutter). The same rule holds on
every screen: **a name, a number or a picture, not a sentence about it.**

| item | does |
| --- | --- |
| Continue | the last remembered session again (below) |
| Race | the race setup (§1.1), four steps |
| Free sail | the free sail setup (§1.1), three steps |
| Settings | the settings screen (§3) |
| Quit | leaves the game |

- **Continue** starts the last remembered session again (the setup Start last wrote, its mode, race or free sail,
  with a new seed), straight to the sail scene, and has the focus when the menu opens. Hidden on the first launch,
  and whenever the remembered setup cannot start any more (a class, venue or course no longer on disk); the focus
  then starts on Race.
- On the card there is nothing to go back to, so Esc or B moves the focus to Quit (with the back sound; Quit
  still wants Enter or A), and with the focus on Quit it does nothing and is silent.
- **Wordmark**: the game's logo, `WINDMARK` with the tagline bar under it (§1.2), in the top-left corner. It is
  one scene (`scenes/menu/wordmark.tscn`), so a later logo replaces it without touching the menu.
- **Version**: the bottom-right corner shows the build, small and dim: `v<version>` from the project settings
  (`application/config/version`), followed by the export stamp when the build has one (`game/build.txt`, written
  by `tools/stamp_build.sh` before an export from `git describe --tags --always --dirty`; every export is stamped),
  else `dev` when the developer tools are on (below) and nothing in a release build.
- **Developer tools** (the look panel on F9 and the frame-time overlay on Shift+F9, `hud.md` §17 and §18, and the
  Capture preset row of §3) are on only in a debug build (`OS.is_debug_build()`: the editor, `godot --path`, a
  debug export) or with `--dev` on the command line (`BuildInfo.dev_tools()`); a release export has none of them.
- **First launch**: the first time the game starts (the settings file has no `menu.welcomed`), a short screen comes
  before the menu: a heading, two rows,
  **Steering** (the helm key mode of `controls.md` §5.2: Set and hold or Hold to steer; the controls preset, since
  the gamepad needs no choice; the same name and help line as in Settings, §3) and **Quality** (Low, Medium, High; the settings' value preselected, on a first
  start the device default of §3), the help line of the focused row (§3), and a footer (§4) with **Skip** on the
  left (keeps the defaults, the device's for quality; Esc or B too) and **Let's sail** on the right (keeps them,
  the primary action). Either saves the settings with `welcomed` set, so it shows once.
- **Pages.** Race, Free sail and Settings open a **page**: a cloth panel on the right of the window (under the
  wordmark in a portrait window), the menu card hidden while a page is open, so the page and the backdrop are the
  screen; Back, Done, Esc or B bring the card back with the focus on the item that opened the page. The page is
  **wide** (the window's width inside the margins, at most 980 px logical: on a big window the backdrop stays in
  view on the left) or **narrow** (540 px: the Boat step, §1.1, which leaves the stage room for the boat).
- Lists come from the data on disk: classes from `data/classes/*.boat.json` (name from the file), smallest first
  (by length over all, so the picker walks the fleet from the sportsboat up to the classic yacht), venues from
  `data/venues/*.venue.json`, Practice Waters first (the default, where a new player starts) and the rest by name,
  courses from `game/data/courses/<venue>/*.course.json` that list the chosen class
  in their `classes` (a course without `classes` suits every class). A venue without a course for the class cannot
  start a race.
- **Class names** follow one pattern, `Windmark <length> <kind>`: the length over all in whole metres, then one
  word or two for what the boat is (`Windmark 6 Cat`, `Windmark 7 Sportsboat`, `Windmark 9 Classic`,
  `Windmark 10 Offshore`, `Windmark 12 One-Design`, `Windmark 16 Grand Prix`, `Windmark 21 Classic`). The class
  ids stay as they are (`wmc`, `wm7`, ...).
- **Sail number**: the player's boat, from the boats of the class's livery file (`data_format.md` §8.4, in file
  order, shown as sail number and name, for example `7  Kestrel`); the list follows the class. Every boat wears the
  class livery and sails; the AI boats get the other sail numbers and names by the fleet rule of
  `data_format.md` §8.4.
- Ranges: fleet size 2 to 40 boats including the player (default 10); AI level Easy (default: the first race is
  against boats the player can beat while she learns the keys), Medium, Hard (`ai.md` §13). The
  defaults hold until the player picks otherwise; her picks are remembered (below). A remembered level, a history
  entry or a scenario saved under the old four level names reads as the new three: `easy` as Easy, `intermediate`
  as Medium, `expert` and `pro` as Hard (likewise the old numbers 0, 1, 2, 3); anything else as Medium.
- The race runs on the course's race settings (`race.md` §2) with the finishing window off (`race.md` §7.3: no
  `DNF` for being slow in a race nobody waits for; the time limit still closes it) and the **P flag** (`race.md`
  §3.3: a boat over early dips back behind the line, nobody rounds an end in her first race; the course files keep
  their own flag for events).
- **Weather**: three modes, `local` (default), `random` and `custom` (`race.md` §2.1), shown to the player as
  **Typical**, **Surprise** and **Custom** (owner, 2026-11-10: Local and Random did not say what they do). This
  spec calls them Local, Random and Custom, as `race.md` does.
  - **Local**: the venue's own conditions, drawn within its ranges from the seed. Nothing to adjust; the briefing
    is the full one with the Tip.
  - **Random**: a surprise day from everything the venue can produce. Nothing to adjust and **no briefing**, ever:
    the briefing shows only `Weather  Unknown: read it on the water` (key `briefing.unknown`), and nothing
    before the start or in the race tells the conditions; the player reads them from the instruments and the
    water. After the finish the results screen reveals them (§5, `Today:` line).
  - **Custom**: four more rows. **Wind speed** 4 to 25 kn in 1 kn steps and **wind direction** 0° to 355° in 5°
    steps, shown as `030°  NE` with the briefing's 8 compass points (§1.3: one compass everywhere in the menus
    and the results, never 16 points) (defaults: the middle of the venue's range, rounded, and its typical direction rounded to 5°); **Shifts**
    Steady, Stable, Oscillating, Shifty, Unstable (the shift presets of `wind.md` §1); **Gusts** None, Light,
    Moderate, Very strong (the puff presets `none`, `light`, `standard`, `gusty` of `wind.md` §6.1, named after the
    word the briefing gives them). Shifts and Gusts default to the venue's (for an explicit venue shift, the preset
    whose band in §1.3 holds it). The shifts themselves still come from the seed; current, tide and sea stay the
    venue's. The briefing shows without the Tip.
  - A venue without `conditions` (`data_format.md` §6.9) offers Custom only, at 12 kn, 0°, Shifty, Moderate.
  - Choosing another venue sets the Custom rows to that venue's defaults and offers its modes (a mode it lacks
    falls back to its first, Custom for a venue without `conditions`).
- **Time of day** and **Sky**: the light of the session (`water_render.md` §4.5), two rows after the weather rows.
  Both always show a real value, never a word standing for one (owner, 2026-11-10: `Venue default` hid what the
  player would get): until the player picks, the venue's own hour and sky.
  - **Time of day**: a clock time in 30 min steps across the venue's race window (`VenueLook.race_window`: at
    Practice Waters 10:00 to 18:30), shown as `14:30`; it starts on the venue look file's hour
    (`data_format.md` §6.11), which is in the list also when it is off the 30 min steps.
  - **Sky**: `Clear`, `Fair`, `Hazy` or `Overcast`; it starts on the look file's conditions.
  - With **Random** weather both rows are hidden, as the Custom rows are outside Custom: the race seed draws the
    hour and the conditions (`water_render.md` §4.5). Leaving Random gives back the earlier picks.
  - A row left on the venue's own value follows the venue: choosing another venue shows that venue's hour and
    sky. A picked time stays when the new venue's window has it, else the row goes to the venue's own hour; a
    picked sky stays. Both are remembered like the other rows (a remembered time the venue's window lacks falls
    back to the venue's own). Stepping a row back on to the venue's own value is the venue's again.
  - Start writes `GameSetup.light_time` (the picked hour, or −1 for the venue's own and in Random) and
    `GameSetup.light_conditions` (the picked conditions, or `""` for the venue's own and in Random).
- **Start** fills `GameSetup.current()` (mode `race` or `free`, the weather mode and the Custom picks, and the
  setup's race seed) and changes to the sail scene, which reads it and resolves the weather once (`race.md` §2.1).
  The last choices are remembered in the settings file (§3) for the next visit; a remembered choice that is no
  longer offered (a venue, class or mode gone) falls back to the default (Practice Waters, Local), else the first.
- **Race seed**: the setup draws the race seed (non-zero, from the clock) when it opens and again after each start,
  and computes the briefing for it (§1.3), so the tide the briefing names is the one the race gets. Starts without
  the setup (Continue, Race again) take a new seed from the clock and show no briefing.
- **Backdrop** (§4): the live sail scene behind the menu.
- Rules scenarios (`race.md` §14) have no menu item: they start from the command line of the sail scene,
  `--scenario=<id>`, which sets `GameSetup` mode `scenario` with the scenario id.

### 1.1 Race setup: the steps

Race and Free sail are one page each, walked in **steps**, one choice at a time: the player never sees the boat,
the venue and the race rows together. A race has four steps, a free sail three:

| step | Race | Free sail |
| --- | --- | --- |
| 1 | **Boat** (narrow page): the class picker, the class shown on the stage, the Sail number | the same |
| 2 | **Venue**: the venue picker, the Course row; the chart and the briefing beside them | the same without the Course row and the briefing |
| 3 | **Race**: Fleet, AI level, Weather and its Custom rows, Time of day, Sky; the chart and the briefing beside them | **Set sail**: Weather and its Custom rows, Time of day, Sky; the summary (with the course laid) and the chart; **Set sail** |
| 4 | **Start**: the summary, the chart and the briefing, and **Start race** | |

- **Step bar**, the page's header, the same on every step: the steps in order as `1 BOAT  2 VENUE  3 RACE  4 START`
  (free sail `1 BOAT  2 VENUE  3 SET SAIL`), SemiBold caps (§4); the current step navy on a
  yellow bar (the accent as a fill, §4), the steps done navy, the steps ahead muted. A click on a step done goes
  back to it. There is no other heading: the bar says where the player is.
- **Footer**, the same on every step: **Back** on the left and the step's one primary action on the right: **Next**
  (a yellow bar, menu-item sized) on every step but the last, **Start race** or **Set sail** on the last. Back on
  step 1 closes the page to the menu. Under the footer, in red, the reason the player cannot go on when there is
  one (a venue without a course for the boat: `This venue has no course for this boat yet.`; Next is then disabled
  on the Venue step).
- **Keys** (§4): up and down move through the step's rows, down from the last row is the primary action, up from it
  the last row; left and right move between Back and the primary action; Esc or B is Back on every step (to the
  menu from step 1). On the **pickers** (the class and the venue, below) left and right cycle the list and
  **Enter or A is Next** (the picker's value is the thing chosen; a press on it goes on). On every other row Enter
  or A steps the value forward as before. The mouse focuses on hover and accepts on a click, the pickers' arrows
  included.
- **Boat step.** The page is narrow (§1) so the stage shows the boat: the chosen class as a **showcase boat** on
  the live backdrop (§4.1), standing on its cradle in the boatyard with its keel in view, the camera circling it slowly;
  changing the class swaps the boat at once, changing the sail number repaints it. On the page: the **class
  picker**, `‹  WINDMARK 7 SPORTSBOAT  ›` (menu-item sized caps, centred, an arrow at each end of the row, the
  focus when the step opens); a picker always shows the whole name: a name too long for the row at 28 px is set
  smaller, down to 20 px, and only a name that does not fit even then is trimmed (none of the shipped classes and
  venues is, at 1280 x 800 and every UI scale, `menus_test.gd`); then the class's **character line**, one short
  muted line in plain words saying what the boat is like and who it suits (key `class.character.<id>` in the
  string table; for example `Light and forgiving planing sportsboat: the one to start with`), so a stranger can
  choose among seven classes; the Windmark 7 Sportsboat's line names it as the boat to start with (beta sweep
  WM-255; it replaces the earlier rule of no sentence about the class); then the **fleet line-up**: every class as a small
  profile silhouette (hull with its sheer, mast, main and headsail, drawn from the class file's hull, rig and
  freeboard numbers) side by side at one scale on a faint waterline, in the picker's order, the chosen class navy
  and the others muted (`#b9b3a3`), the strip 76 px tall and the row centred, so one glance says how big the chosen
  boat is next to the rest and which of the classes it is; a click on a silhouette picks that class. Then four
  **key numbers** as label and value pairs
  (SemiBold caps labels, tabular values): **Length** (`7.2 m`, `hull.loa`), **Sail area** (`37 m²`, the main and
  the headsail, `sails[].area`), **Crew** (`4`, `crew.count`), **Kite** (`Asymmetric 54 m²`, `Symmetric 45 m²`, or
  `None`, from the spinnaker's type and area); then the **Sail number** row (§1). The numbers follow the picker at once.
- **Venue step.** A wide page in two columns. Left: the **venue picker** `‹  PRACTICE WATERS  ›` (as the class
  picker, the focus when the step opens, the whole name shown as there) and, in a race, the **Course** row (the
  courses of the venue for the class; its name is a small heading over the row, so a long course name has the
  row's width; the course name is left-aligned under that heading, its arrows keeping their room so it does not
  move as the focus comes). Right, the **preview column**, the same on every wide step: the **chart** of §1.1.1 (the course in its
  surroundings, with the venue's land, a scale bar and N) and under it, in a race, the **briefing** of §1.3 as
  plain lines on the cloth (the weather mode chosen on the Race step, Local at first: the full briefing with the
  Tip; Random: the one Unknown line). Changing the venue redraws the chart, the briefing and the Course row at
  once; changing the course redraws the chart.
- **Race step.** Left: the rows **Fleet**, **AI level**, **Weather** (Typical, Surprise, Custom), the Custom rows
  when Custom (**Wind speed**, **Wind from**, **Shifts**, **Gusts**), and **Time of day** and **Sky** unless the
  weather is a Surprise (§1). Right: the preview column, following the rows as they change. Free sail's
  **Set sail** step has the Weather, Custom, Time of day and Sky rows and the summary lines (below) on the left,
  and the chart on the right; its primary action is **Set sail**.
- **One preview, one size** (owner, 2026-11-10: the venue displays were unclear and changed shape from step to
  step). The chart has one shape (its height 80 % of its width) and one framing on every step, so nothing jumps
  or rescales as the player walks the steps, and it is the page's only dark surface: the briefing under it has
  no box and no header of its own (the picker already names the venue).
- **Free sail's course.** Free sail lays the venue's **first course for the class** (the first of the list the
  race's Course row offers for that venue and class) so starts and roundings can be practised: its marks, start
  and finish lines, committee and mark boats, with no start sequence, no clock, no results and no fleet
  (`courses.md` §6.4; on the water `hud.md` §7.2). The player does not choose it (the setup stays three steps). The
  Set sail summary names it, `Course  Windward-leeward, 2 laps`, after the Venue line, and the chart draws
  it at its place; a venue without a course for the boat is never a block in free sail: the line reads
  `Course  None, open water` and the boat sails on empty water as before.
- **Start step.** Left: the **summary**, each line a small muted caps label over its navy value (18 px), as the
  Boat step's key numbers, so a value has the column's whole width and none wraps at 1280 x 800 for any class,
  venue or course (side by side, the 200 px a value had left broke `Windmark 7 Sportsboat` and the course names
  over two lines): `Boat  Windmark 7 Sportsboat` (the class
  alone), `Venue  Practice Waters`, `Course  Windward-leeward, 2 laps`, `Duration  about 12 min` (below),
  `Fleet  10 boats · Easy`, `Weather  Typical` (`Surprise`; in Custom the line is `Weather  Custom` and the
  picks follow on their own lines with the rows' names, `Wind  14 kn from the NE`, `Shifts  Shifty`,
  `Gusts  Moderate`), `Light  14:30, fair` (the hour and sky the session will have; no Light line in a
  Surprise). Right: the preview column (the chart and the briefing). The primary action is **Start race**,
  menu-item sized.
- **Duration**: how long the winner will take, `about 12 min` (whole minutes, rounded to the nearest), or
  `about 10 to 14 min` when the low and the high end of the wind differ by 2 min or more (Typical and Surprise
  over the venue's speed range, Custom at its speed). `RaceEstimate.minutes` works it out as the core lays the
  course: the legs of the course resolved on the wind direction (`courses.md` §3), each sailed at the class's
  VMG upwind (beats), VMG downwind (runs) or the faster boat speed of the two (reaches) from the performance
  file's `vpp.vmg` table at the wind speed. A wind-frame course with a `target_duration` is scaled as
  `courses.md` §6.3 scales it, with `k` clamped to 0.5 to 2.0, so in light air the estimate grows past the target
  as the race does: the longer of 90 % of the target and 42 % of the legs' time, plus 20 s a leg (the start, the
  roundings, the tacks and gybes); a course at its own distances (the island) takes the legs' time and 4 %. Measured against the core's
  AI fleet (`windmark_race_trace`, every class and course at 6 to 20 kn) the estimate is within 20 % of the
  winner's time.
- **Narrow pages** (a portrait capture window, a large UI scale): when a wide page is narrower than 760 px
  (logical, after the UI scale), its right column goes under the left one. The body scrolls with the focus when
  it does not fit; the step bar and the footer never scroll.
- **Remembered setup.** Opening Race or Free sail takes the remembered choices (§1) and starts at the Boat step.
  **Change setup** on the results screen (§5) opens Race at the Boat step with that race's setup, so the player
  walks the same steps again; Race again does not come here.
- Fits 1280 × 800 at every UI scale (80 % to 130 %) and the portrait capture window; the keyboard and the gamepad
  reach every row, Back and the primary action on every step.
- **Preview states** (`tests/menu_preview_dump.gd`, §4): `main`, `race_boat`, `race_venue`, `race_venue_garda` (a venue with a shore), `race_race` (Local),
  `race_race_random`, `race_race_custom`, `race_start`, `free_boat`, `free_venue`, `free_sail`, `settings`,
  `settings_controls`, `settings_advanced`, `bindings`, `pause`, `welcome`, `race_end`, `race_end_portrait`.

#### 1.1.1 The chart

The chart is drawn from the course file (`courses.md`) on a dark chart (the HUD's `ink`), north up: the marks
resolved as `courses.md` §3 resolves them with the course axis on the chosen wind direction, at the file's
distances (the preview skips the scaling of §6.3, so it shows the course's shape, not its exact size); rounding
marks as yellow diamonds (the HUD's `mark`, the course colour), other buoys as small paper dots, the committee and
mark boats as small paper hulls; the start line (between its two ends) as a dashed paper line, the finish line as a
checkered one; the course as a faint hairline from the start through the sequence's marks and gates to the finish;
the wind as an arrow in the top-right corner, blowing the way the wind goes, with the speed and the direction under
it (`12 KN  000°`), and a small N. In the map's bottom-right corner: the laps and legs (`2 laps, 6 legs`), muted; when the course's name already says
its laps (`Windward-leeward, 2 laps`) the legs alone (`6 legs`), so the two lines never repeat each other.

- **Frame**, the same on every step (`CourseMap.course_frame`): a square of world round the course, centred on
  the box of its marks and 2.6 times as wide as that box's diagonal (at least 1500 m), so the course fills about a
  third of the chart and reads at a glance, with the shore round it in view. The venue's land polygons
  (`data_format.md` §6.5) inside the frame are filled in a muted sand (`#5e5a4c`) with a paper shore line, under
  the course. A **scale bar** in the bottom-left corner shows a round length (`500 m`, `1 km`, `2 km`: the
  largest under a third of the width). Without a course (free sail on a venue with none for the boat) the frame
  is the venue's `bounds`.
- **Size**: the preview column is the wider one, 1.35 times the rows' column (owner, 2026-11-10: the venue
  bigger), so on a 1280 × 800 window the chart is about 430 px wide.
- **Shape**: the chart's height is 80 % of its width, whatever column it sits in; it never stretches to fill a
  tall page.
- **Wind**: in Local the arrow shows the venue's typical direction and the middle of its speed range; in Custom the
  chosen values; in Random the course is drawn on the venue's typical direction with no wind arrow and no numbers.

### 1.2 Logo and app icon

The logo is a wordmark only (no symbol, no badge). Colours: cream `#F4F1E8`, navy `#1A2A3A`, yellow `#FFD23F` (the
menus' cloth, navy and accent, §4).

- **WINDMARK**: Barlow Semi Condensed Black Italic (weight 900), all caps, letter spacing +3 %. Cream fill with a
  navy outline of 3 % of the font size (4 px at 132 px, 2.3 px at 76 px), and two hard (unblurred) drop shadows
  stacked behind it, each the outlined letters in one colour: navy offset (+3.8 %, +3.8 %) of the font size and
  yellow offset (+7.6 %, +7.6 %), the yellow one furthest back. In Godot: the outline is the label's outline
  (`outline_size` is 4 times the visible width: the engine strokes `outline_size / 4` px each side), the shadows
  are two copies of the label behind it (yellow, then navy, each with the outline in its own colour). Offsets and
  sizes are whole pixels, so it stays crisp at every UI scale.
- **Tagline bar**: `REGATTA SAILING SIMULATOR` in Barlow Semi Condensed ExtraBold Italic (800), tracking +30 %, at
  22 % of the WINDMARK size, navy on a yellow parallelogram slanted 14° (the text keeps its own italic, no extra
  slant), with a hard navy shadow offset 5.3 % of the WINDMARK size (4 px at 76 px). The bar starts under the left
  edge of WINDMARK, 4 % of its size below the yellow shadow.
- **Main menu**: WINDMARK at 76 px, the lockup 368 x 97 px, top-left. It scales down (a smaller font size, not a
  scaled image) to fit the window's width inside the menu's margins, and beside the page it leaves a wide page
  its two columns (760 px, §1.1) when that costs it at most 10 % (73 px at 1280 x 800 and 100 % UI scale). It fits
  1280 x 800 at 80 % to 130 % UI scale and the portrait capture window.
- **App icon**: the owner's art, `docs/branding/app_icon_1080.png` (outside `game/` so it does not ship; 1080 x 1080, a rounded square with a
  transparent outside), is the master. Made from it (`tools/branding/make_icons.py`): `app_icon_512.png` (the
  project icon, `application/config/icon`, and the window icon), `app_icon_256.png`, `app_icon.icns` (macOS:
  `application/config/macos_native_icon`, the dock icon) and `app_icon.ico` (Windows, 16, 32, 48, 64, 128 and
  256 px: `application/config/windows_native_icon`). There are no export presets yet: when they are set up, the
  macOS preset's `application/icon` is `res://branding/app_icon.icns` and the Windows preset's
  `application/icon` is `res://branding/app_icon.ico`.
- Everything about the brand (files, colours, fonts) is listed in `docs/BRANDING.md`.

### 1.3 Venue briefing

A short, standard briefing of the conditions the race will have, in the race setup only (the Venue, Race and Start
steps of §1.1; not on the loading screen, in the free sail setup or before the start), in the Local and Custom weather modes; Random has none (§1). Fixed lines in a fixed order, fixed rating words chosen by the
thresholds below from the venue's numbers (`data_format.md` §6.7) and the setup's choices, plus one hand-written Tip.
Computed in the menu when a row changes; it reads exactly the settings the race will resolve (`race.md` §2.1), so
every line stays true for the race that starts.

```
Wind     10-16 kn from the SW
Shifts   Stable: small, slow (4°)
Gusts    Light: to +15 %, frequent
Current  Strong, 1.5 kn, flooding (sets E)
Sea      Flat to chop
Tip      The stream runs hardest mid-channel; cheat it along the shore.
```

Layout: plain lines on the cloth under the chart, no box: the labels in one column (muted) and the values beside
them (navy, SemiBold), one line each; the Tip may wrap to two lines. No header on the page: the venue picker
names the venue (the header line of the table below is kept for
other uses of the briefing, `VenueWeather.header`). No Light line: the Time of day and Sky rows and the summary
show the light (§1.1). No em dashes anywhere in it. In Random it is the one line `Weather  Unknown: read it on
the water`.

**Inputs.** `S = [s0, s1]` the wind speed (Local: the venue's range; Custom: `[v, v]`), `θ` the direction (Local:
the venue's `from`; Custom: the chosen one), the shift and puff values (Local: the venue's after presets; Custom: the
chosen presets), the venue's current, tide and sea values
(`race.md` §2.1), the chosen course's `T_race` and `t_gun` (`race.md` §2.1; the setup's sequence and
`free_sailing_s`), and the setup's race seed (§1), which fixes the tide's phase.

**Number formats.** Knots: speeds as whole knots (`round_half_even`), current to 0.1 kn. Degrees: whole degrees.
Compass: 8 points, `N NE E SE S SW W NW`, point `round_half_even(deg / 45) mod 8`. Percentages: whole percent.
Ranges join with a hyphen (`10-16 kn`); equal ends show one value.

| Line | Text | Source and rule |
| --- | --- | --- |
| header (not shown in the setup) | `<NAME> · <tag>` | venue `name` in capitals, a middle dot, `briefing.tag` (`data_format.md` §6.8); the name alone when the tag repeats a word of the name (`FREMANTLE`, not `FREMANTLE · Fremantle Doctor`) |
| Wind | `<s0>-<s1> kn from the <point>` | `S` and `θ`; e.g. `14 kn from the NE` with an explicit speed |
| Shifts | `<word>: <size>, <pace> (<A>°)` and, with a trend, `, veers <N>°` or `, backs <N>°` | `A` = `shift_amplitude`, `H` = `shift_hold_max`; `steady` alone when `A < 1.5°`; trend below |
| Gusts | `<word>: to +<g> %, <spread>`, or `None` | `g = min(puff_cap_up, puff_strength_max)`; `None` when puffs are off |
| Current | `<word>, <c> kn` and `, flooding (sets <point>)` or `, ebbing (sets <point>)` (a tide), or `, sets <point>` (a uniform current only); `Slack, turning` (a tide near slack); or `None` | `c` below |
| Sea | `<word>` or `<word> to <word>`, and `, swell <hs> m from the <point>` for each swell with `hs ≥ 0.3 m` | wind-sea `Hs` at `s0` and `s1` (below) |
| Tip | `briefing.tip` | Local only (a tip is written for the venue's own weather); never in Custom, and none for a venue without `briefing` |

**Shifts.** Word by `A`: Steady `< 1.5°`, Stable `< 5.5°`, Oscillating `< 11.5°`, Shifty `< 20°`, Unstable
`≥ 20°` (the presets of `wind.md` §1 fall in their own band). Size by `A`: small `< 5.5°`, medium `< 11.5°`, large
`< 20°`, very large `≥ 20°`. Pace by `H`: slow `≥ 100 s`, regular `≥ 55 s`, fast `< 55 s`. Trend: the rotation during
the race, `N = |trend(t_gun + T_race) − trend(t_gun)|` (`wind.md` §3) in whole degrees, shown when the rounded `N`
is at least 3°, also after `Steady`; veers
for a positive rate, backs for a negative one. The oscillation is not rated (at most ±3°, texture).

**Gusts.** Word by `g`: Light `< 0.18`, Moderate `< 0.28`, Strong `< 0.40`, Very strong `≥ 0.40`. Spread by the
puff cover `k = puff_count · π · ((puff_diameter_min + puff_diameter_max) / 4)² / puff_tile²`: scattered `< 0.15`,
frequent `< 0.35`, everywhere `≥ 0.35`.

**Current.** The tide at the start signal of the race the setup will start: the settings resolved for the setup's
seed (`race.md` §2.1) give `τ = tide_scale · cos(2π · ((t_gun + tide_phase_ms) mod P) / P)` (`wind.md` §7; `τ = 0`
without a tide), the tidal stream `c_t = |τ| · ref_speed` and `c = |uniform| + c_t` (`data_format.md` §6.3; 0 for a
missing part), in knots. The tide keeps the real period, so the stream named holds through the race (in 20 minutes
`τ` moves by at most a sixth of the scale, and that only near slack). Word: None `< 0.2 kn` (the line is `None`), Light `< 0.6`, Moderate `< 1.2`,
Strong `< 2.0`, Very strong `≥ 2.0`. With a tide:
- `c_t < 0.3 kn` (near slack: about 50 minutes around each turn at the Solent's 1.5 kn) and `|uniform| < 0.2 kn`:
  `Slack, turning`; near slack with a uniform current the line is the uniform one below;
- otherwise `, flooding` for `τ > 0` (the field's own direction, the flood, `venues.md` §5.4) or `, ebbing` for
  `τ < 0`, then ` (sets <point>)` from `ref_to` (flooding) or `ref_to + π` (ebbing); a file without `ref_to` gives
  no set.

A uniform current alone gives `, sets <point>` from `current_to`.

**Sea.** `Hs` of the wind sea by `sea.md` §2 at the speed and the venue `fetch`, times `sea_scale`, at open-water
exposure. Word: Flat `< 0.25 m`, Chop `< 0.5 m`, Moderate `< 1.0 m`, Rough `≥ 1.0 m`; one word when `s0` and `s1`
give the same. Swell heights to 0.1 m, times `sea_scale`.

**Strings.** Every fixed text comes from the front end's string table by key, English as the source:
`briefing.label.<wind|shifts|gusts|current|sea|tip>`, `briefing.word.shifts.<steady|stable|oscillating|shifty|unstable>`,
`briefing.size.<small|medium|large|very_large>`, `briefing.pace.<slow|regular|fast>`,
`briefing.word.gusts.<none|light|moderate|strong|very_strong>`, `briefing.spread.<scattered|frequent|everywhere>`,
`briefing.word.current.<none|light|moderate|strong|very_strong>`, `briefing.tide.<flooding|ebbing>`,
`briefing.word.sea.<flat|chop|moderate|rough>`, `compass.<n|ne|e|se|s|sw|w|nw>`, `briefing.unknown` (Random),
`briefing.label.weather` (the Random line's label), `weather.mode.<local|random|custom>`,
`weather.<label|wind_speed|wind_from|shifts|gusts>` (the row names), `weather.shifts.<preset>`,
`weather.gusts.<none|light|moderate|very_strong>`, `briefing.trend.<veers|backs>`, and one template per line part
so a language can reorder them: `briefing.header` (`{name} · {tag}`), `briefing.line.wind` (`{lo}-{hi} kn from the
{point}`), `briefing.line.wind_one` (`{v} kn from the {point}`), `briefing.line.shifts`, `briefing.line.trend`,
`briefing.line.gusts`, `briefing.line.current`, `briefing.line.current_tide` (`{line}, {state} (sets {point})`),
`briefing.line.current_tide_noset` (`{line}, {state}`), `briefing.line.current_slack` (`Slack, turning`),
`briefing.line.current_sets`,
`briefing.line.sea_range` and `briefing.line.swell`; the Time of day and Sky rows' `light.time`, `light.sky` and
`light.sky.<clear|fair|hazy|overcast>`, and the summary's Light line, `light.label`, `light.line`
(`{time}, {sky}`) and `light.sky_word.<clear|fair|hazy|overcast>`; the results' `results.today` (`Today: {wind} · {shifts} ·
{gusts}`), `results.today.shifts` (`{word} wind`), `results.today.gusts` (`{word} gusts`) and `results.today.no_gusts`, and the best line's
`results.best` (`Your best here: {time}`), `results.new_best` (`New best: {time}, was {old}`),
`results.first_race` and `results.first_finish` (§5). The table is
`game/scripts/text/strings.gd`. The venue's
name, tag and tip come from the venue file with its translations (`data_format.md` §6.8).

## 2. Pause menu

Opened by `pause_menu` in a race or free sail (`controls.md` §7). Offline the simulation stops while it is open.
A card with the heading `PAUSED` and the items, menu-item sized (§4).
Items: **Resume** (the focus when it opens), **Restart** (the same session from its start on the **same seed**: the
same wind, shifts, weather, light and fleet again, whether the session came from Start, Continue or Race again;
the reset key does the same in a race, `controls.md` §2; a new day is Race again on the results screen, §5), **Retire** (a quick race only, from the warning
signal until the player's race is over, `race.md` §6.4: red, as a destructive action; the first press turns it into
`Retire? Press again` for 3 s and a second press within them retires the boat and closes the menu), **Settings**,
**Main menu**. While the player's race is on (the same window as Retire) **Restart** and **Main menu** ask
the same way (`Restart? Press again`, `Leave the race? Press again`, 3 s), since either throws the race away; in free sail,
before the warning signal and over the results screen they act at once. Only one item asks at a time (moving to
another item or 3 s cancels the question). `pause_menu` again resumes (in the settings it goes back to the card,
the menu stays open). Over the results screen (§5) it works the same, Retire hidden, and
Resume goes back to the results. While it is open the boat's controls are held as in `controls.md` §7 (held let-fly and
hold-to-steer keys count as released). Settings opens the settings screen (§3) in the card's place, a page as wide
as the main menu's (§4), centred; a setting changed here applies to the running scene at once, as on the main menu
(the volumes on the buses, the quality on the sea and sky, the controls, cameras and HUD; the display on the window),
and when the settings screen closes the focus comes back to Settings. The card is built the first time the menu
opens and the settings screen the first time it shows (not while the race scene builds behind the fade, §5); the
player's settings still apply to the scene at its start.

## 3. Settings

Six sections: **Controls**, **Cameras**, **HUD**, **Graphics**, **Audio**, each a handful of everyday options,
and **Advanced**, which holds what few players touch: the fine controls and graphics options and the key bindings
(owner, 2026-11-10: the settings were crowded; the advanced things go in a part of their own). A change applies at once where the
game has the setting and is saved when the settings screen closes, to one file per player
(`user://settings.cfg`, a Godot ConfigFile with a `version`); the capture preset alone is for the session only (below).

| section | settings |
| --- | --- |
| Controls | **Steering**, the helm key mode (Set and hold, Hold to steer; the name of the first-launch screen too, §1), weather helm, vibration (off, 10 % to 100 %) |
| Cameras | camera speed (0.25 to 3), invert left and right, invert up and down (each on the orbit of the chase and aerial cameras and the look of the onboard and free cameras alike), reduced motion |
| HUD | assist preset (Full, Standard, Minimal; online lobbies may force a lower one), instruments (Auto, Glance, Race, Data: the density of `hud.md` §16.1; Auto picks the device default, the `hud_density` key stores its choice here) |
| Graphics | quality (Low, Medium, High: the tiers of `water_render.md` §7, default Medium or the device default, below), display (windowed, fullscreen) |
| Audio | master, effects, signals (the race signals; the hails too once online play has them, `controls.md` §2), ambience, interface volumes, 0 to 100 % (default 100 %, master 80 %) |
| Advanced | stick dead zone (0 to 30 %), held keys (Hold, Toggle: let fly, fine helm, the rankings and the camera boost together, below), interface scale (80 % to 130 %, `hud.md` §16.2.2), **Colour-blind mode** (Off, Deuteranopia, Protanopia, Tritanopia: the palettes of `hud.md` §16.2.1, Off the standard one), anti-aliasing (SMAA, FXAA: `water_render.md` §7; default SMAA or the device default, below), vsync, frame rate limit (off, 30, 60, 90, 120, 144; default off or the device default, below), capture preset (Off, Portrait 9:16; below; the row shows only with the developer tools on, §1); then, under the sub-heading **Key bindings**, a row per action (rebinding, below) |

**No row** (owner, 2026-11-10: a player should not have to know what they are): the **render scale** stays on
Auto (below; the device default at the first start, Reset section in Advanced puts that back) and the **onboard
heel follow** on its default (`cameras.md` §6; reduced motion gives the level horizon). Both stay in the settings
file and the code.

Only settings the game reads and that a player would look for are offered: the audit of 2026-11-07
(`docs/design/settings_audit_2026-11-07.md`) dropped the stick curve, the sheet key rate, sheeting turning the auto
trim off, the smooth camera switch and the per-camera inversions, and folded the four hold-or-toggle rows into
**Held keys**; the code keeps those behaviours at their defaults (`controls.md` §6, `cameras.md` §6). Captions
(`controls.md` §6) and a separate voice volume come back when the audio has caption lines and hail recordings
(`audio.md` §8). A settings file from an older build that has any of these keys keeps its other values, and the
next save drops them (unknown keys are ignored on load).

**Window mode.** The display setting is the player's: the game sets the window mode at its start (from the settings file) and when the display or capture setting changes, never when a race, free sail or the menu opens. Entering or leaving fullscreen through the system (the window's green button on macOS, a system shortcut) becomes the new display setting and is saved at once, so the game never puts the old mode back. A new windowed game opens at 1280 × 800 (the Steam Deck's size; the system may cap it to the screen). While the engine loads, the boot splash shows the logo on navy (`game/branding/boot_splash.png`, background #1A2A3A).

**Reset section** restores the defaults of the rows the section shows (in Advanced, the bindings too; in Graphics and Advanced, the device defaults below, and the display stays as it is: windowed or fullscreen is the player's,
see Window mode). Its help line is `Back to the defaults.` (Advanced: `Back to the defaults, the key bindings too.`; Graphics: `Back to this computer's defaults. The display stays.`).

**Device defaults** (WM-101, `PERFORMANCE.md` G1 and G5). At the first start (no settings file) the game picks
quality, render scale, anti-aliasing and the frame rate limit from the graphics adapter, so a cheap laptop starts on a
frame rate it can hold and a laptop does not draw twice the frames its player needs (a MacBook Pro's ProMotion screen
runs at 120 Hz, so with vsync and no limit the game drew 120 frames a second, double the GPU and CPU work of 60:
WM-240, `PERFORMANCE.md` "Graphics cost on the M5"); the player can change quality, anti-aliasing and the limit at once
(the render scale has no row, above). The adapter's name and vendor (`RenderingServer.get_video_adapter_name()` and `_vendor()`) and the
RenderingDevice's device type (integrated, discrete, CPU; none on the Compatibility renderer) are read once:

| adapter | examples | quality | render scale | anti-aliasing | frame rate limit |
| --- | --- | --- | --- | --- | --- |
| Steam Deck (the `SteamDeck` environment variable Steam sets, or an AMD Custom GPU 0405 / 0932, VanGogh or Sephiroth) | | Low | Auto (native on its 1280 × 800 screen) | SMAA | 60 |
| Apple (Apple silicon: the adapter name says Apple) | Apple M1 to M5 | Medium | Auto | SMAA | 60 |
| integrated Intel (any Intel but an Arc A or B card) | Intel UHD 620, Iris Xe, HD Graphics, Arc Graphics (Core Ultra) | Low | 67 % | FXAA | 60 |
| integrated AMD (a Radeon whose name ends in `Graphics`, or a number with M or S and no RX or Pro) | Radeon Graphics, Radeon Vega 8 Graphics, Radeon RX Vega 10 Graphics, Radeon 780M | Low | 67 % | FXAA | 60 |
| other integrated or software (Adreno, Mali, PowerVR, llvmpipe, SwiftShader, Microsoft Basic Render, or device type integrated or CPU) | | Low | 67 % | FXAA | 60 |
| discrete (NVIDIA, AMD RX or Pro, Intel Arc A or B, or device type discrete) | GeForce RTX 3060, Radeon RX 6600 | Medium | Auto | SMAA | off |
| unknown (headless, no name) | | Medium | Auto | SMAA | off |

FXAA on the integrated classes (2026-10-18, `PERFORMANCE.md` G5): SMAA's three passes are estimated at 1.5 to 3 ms on
an Intel UHD 620 at 1080p against 0.3 to 0.5 ms for FXAA, and nobody here has such a laptop to measure on; the Steam
Deck measured 0.35 to 0.8 ms for SMAA (`water_render.md` §7) and keeps it. An AMD APU is told from a card by its
name alone (above) and, when the name does not say, by the RenderingDevice's device type; there is no other
integrated signal.

A settings file that exists keeps the player's values; the device defaults are not applied again (Reset section in
Graphics and Advanced and Skip on the first-launch screen use them). One exception, once: a file written before the
frame rate limit had a device default (settings version 1) whose limit is off takes the device's limit, since off
was the only default those builds had, and its render scale goes back to the device's (Auto, or 67 % on an integrated
GPU), since the render scale has had no row since 2026-11-10 and a version 1 value (often 100 %, which on a Retina
screen draws every native pixel) was set on the old row; the file is version 2 from its next save, and a player who
sets the limit back to off keeps it.

**In the background.** While the game's window does not have the focus (another app in front, the window minimised)
the game draws at most 30 frames a second (or the player's lower limit); the race and its sounds go on as before.
The player's limit is back the moment the window has the focus again.

**Help line.** Under the rows, one short line (at most 95 characters, one sentence or two short ones) for
whatever has the focus, only where the name does not say it: what its values mean, and for a binding how to
change it or which action it conflicts with. Most rows have none (the volumes but Signals, quality, display,
frame rate limit, interface scale, the inversions, camera speed, vibration), nor do the footer buttons but
Reset section (above); the line stays empty.

**Footer.** **Reset section** on the left and **Done** (the primary action, saves and goes back, footer-action
sized, §4) on the right. Reset section is quiet at rest, small muted caps (18 px), so the footer reads as Done;
it is a red bar once it has the focus or the pointer (§4).

**Where each setting goes.** Every setting is applied where the game has it: the helm key mode and the stick dead
zone to the boat's controls (`PlayerControls`); **Held keys** to the four held actions at once: let fly and fine
helm in the controls, the rankings in the HUD's ranking list (Toggle: `Tab` or a `View` press opens and closes it,
and `View` then no longer cycles the density, `controls.md` §3) and the camera boost in the free camera (Toggle: a
press turns the boost on and the next off); vibration to the gamepad rumble of `controls.md` §6 (scaled by the
setting, none at Off, only while the player sails); camera speed, the two inversions (each sets the orbit and the
look inversion of its axis, `controls.md` §4), reduced motion and the heel follow to the camera rig; assists,
density and the colour-blind palette to the HUD (`hud.md` §16.2.1); interface scale, display, render scale,
anti-aliasing and the capture preset to the window; quality to the sea and sky; the volumes to the audio buses
(signals to the `race` and `voice` buses).

**Rebinding** (the Advanced section, under its options; `controls.md` §3 and §6). Under the column heads, one row per
action of `controls.md` §3 (not the online-only `hail` and `protest` until online play exists, `controls.md` §2),
each with three slots, **Key 1**, **Key 2** (keyboard or mouse) and **Pad** (a
gamepad button, or a stick or trigger direction). (Actions whose defaults have three keyboard or mouse bindings, the zoom keys with the wheel, get a **Key 3**.) The slots are 104 px wide on a wide page and
narrow, down to 64 px, on a narrow one (a 1280 × 800 window at 130 % UI scale), the action's name keeping 42 % of
the row; a name or a binding that does not fit is trimmed with an ellipsis. An empty slot is blank, so the list
reads as the bindings there are; on the focused row it shows a dash, so there is something to pick. On a
row, left and right pick the slot; Enter or A listens for
the new binding (the slot reads `Press a key` or `Press a button`): the next key (with Shift, Ctrl or Alt held, the
combination; a modifier pressed and released alone is that key), mouse button, gamepad button or stick or
trigger pushed past halfway becomes the slot's binding. Esc cancels listening (so Esc itself cannot be bound
there; `pause_menu` keeps it), and so do 5 s without input. Delete, or the gamepad's X on a row, clears the
selected slot. A keyboard or mouse input goes to the picked Key slot (Key 1 when Pad is picked) and a gamepad input
to the Pad slot. **Conflicts**: a binding that another action also has is shown in red on both rows, with the other
action's name in the help line, unless the defaults already give both actions that input (the context pairs of
`controls.md` §3, such as Shift for fine helm and camera boost, or LB for fine helm, camera boost and spectate
previous); the binding is kept, and the player resolves it by rebinding one of them. **Reset section** in the
footer puts every action back to the defaults of `controls.md` §3. The bindings apply to the input
map at once and are saved with the other settings when the screen closes, as the actions that differ from the
defaults (section `bindings` of the settings file); at start-up the defaults are put in and the saved ones over
them.

**Action names.** The rows and the conflict help name each action in plain words, never its id
(`game/scripts/controls/action_names.gd`). The front-sail keys name the sails they hoist in the classes on disk
(a class's front sails in file order, `controls.md` §5.4):

| action | name | action | name |
| --- | --- | --- | --- |
| `helm_left` / `helm_right` | Steer left / Steer right | `camera_orbit_left` / `right` | Turn the camera left / right |
| `helm_stick_left` / `right` | Steer left / right (stick) | `camera_orbit_up` / `down` | Tilt the camera up / down |
| `helm_centre` | Centre the helm | `camera_orbit_drag` | Turn the camera (drag) |
| `helm_fine` | Fine helm | `camera_look_left` … `down` | Look left … down (stick) |
| `sheet_in` / `sheet_out` | Sheet in / Ease the sheet | `camera_zoom_in` / `out` | Zoom in / Zoom out |
| `sheet_in_trigger` / `out` | Sheet in / Ease the sheet (trigger) | `camera_fov` | Lens angle (with zoom) |
| `let_fly` | Let fly | `camera_recentre` | Recentre the camera |
| `auto_trim` | Auto trim | `camera_preset_1` … `8` | Camera view 1 … 8 |
| `sail_1` | Jib or genoa | `camera_preset_store` | Store a camera view |
| `sail_2` | Code zero or kite | `camera_boost` | Free camera boost |
| `sail_3` | Kite | `camera_clip` | Clip cameras |
| `sail_4` … `sail_9` | Front sail 4 … 9 | `rankings` | Rankings |
| `sail_prev` / `sail_next` | Previous sail / Next sail | `rankings_pad` | Rankings and instruments |
| `sail_set` | Hoist the chosen sail | `hud_density` | Instruments |
| `drop_front` | Drop the front sail | `map` | Course map |
| `camera_next` | Next camera | `radar_zoom_in` / `out` | Radar zoom in / out |
| `camera_chase` … `camera_free` | Chase, Onboard, Aerial, Free camera | `radar_orientation` | Radar orientation |
| `boat_names` | Name tags | `wind_shadow_view` | Wind shadows |
| `boat_select` | Select a boat | `hud_hide` | Hide the HUD |
| `boat_pick` | Pick a boat (click) | `world_tags` | Tags and guides |
| `spectate_next` / `prev` | Watch the next / previous boat | `chat` | Chat |
| `spectate_leader` | Watch the leader | `pause_menu` | Pause menu |
| `reset_boat` | Restart | `capture_pause` / `capture_slow` | Clean pause / Slow motion |
| `screenshot` | Screenshot | | |

**Render scale.** The 3D view is drawn at that fraction of the window's pixels in each direction and upscaled to
the window; the HUD, the menus and everything 2D stay at the window's native resolution. The upscaler is AMD FSR
1.0 (edge-adaptive upscale and sharpening) on the Forward+ and Mobile renderers, bilinear where FSR is not there
(Compatibility); at 100 % nothing is upscaled. **Auto** picks 67 % when the window is larger than 1920 × 1200
pixels (wider than 1920 or taller than 1200), or larger than 1280 × 800 on a HiDPI screen (the system scales the
screen, as on Retina Macs); otherwise 100 %. Auto then caps the 3D view at **2.33 million pixels** (the
1930 × 1206 measured at 60 fps on tier M on a MacBook Air M1, 2026-10-01): if the chosen scale would draw more, it
drops to `sqrt(2 330 000 / window pixels)`. So a MacBook's 2560 × 1600 Retina screen renders the 3D at 1715 × 1072,
a 3840 × 2160 window at 53 % (2035 × 1145), a 6880 × 2880 window (a 3440 × 1440 monitor that macOS runs at 2×) at
34 % (2359 × 987), and the Steam Deck's 1280 × 800 at full size. Auto is resolved again whenever the display settings
apply and when the window changes size. The setting is independent of the quality tier.

**Capture preset.** For recording vertical clips (a developer tool: its row shows only in a debug build or with
`--dev`, §1); while it is on the capture keys of `controls.md` §7 (the clean
pause and slow motion) are live, otherwise they do nothing. **Portrait 9:16** makes the window 1080 × 1920 pixels (windowed,
centred on its screen; on a screen too small for that, the largest 9:16 window that fits its usable area) and the HUD
takes its portrait layout (`hud.md` §16.5); the display row has no effect while it is on and render scale Auto picks
100 % (clips want the full detail). On a HiDPI screen the pixels are the screen's, so a Retina MacBook shows it at
540 × 960 points. **Off** (default) puts the window back to the size it had before and the display setting applies
again. Session only: it is not saved, so the game always starts with it Off in the player's normal window (a
settings file from an older build that has it is ignored); turning it on and off within a session still restores the
window size it had before. Reset section turns it off. The menus work in the portrait window too (they fit its width
at every UI scale; the main menu puts the page under the menu). On a 1080p monitor the window is 590 × 1050 (the
largest 9:16 that fits the usable area); a full 1080 × 1920 capture wants a taller screen, a HiDPI one, or the
command line (`--resolution 1080x1920`).

## 4. Look and input

- A live sea backdrop, a light sail-cloth panel, navy text, one accent colour; no stock widgets' look.
- **Live backdrop.** Behind the main menu runs the sail scene itself (`scenes/sail_test.tscn`, the renderer of a
  race): the example venue (`practice_waters`), the default class, 12 kn from the north with the venue's puffs and
  shifts, a race on the venue's first course with **4 AI boats** of the Hard level and no player (the player's
  entry is taken over by the AI, `--watch`), the seed from the clock. The race starts from its sequence (the boats
  mill round the line, then beat up the course); 30 s after the first boat finishes it starts again. Nothing of the
  game's chrome shows: no HUD, no pause menu, no course guides on the water (laylines, start line, zone circles;
  the marks and the committee boat stay), no player input reaches the scene, and the scene is silent (the menu has
  its own sounds and its quiet ambience, below). **Camera**: a slow cinematic drift, not one of the game's cameras: it circles the boat it
  follows at 45 to 70 m and 5 to 11 m above the water, going round it at 1.5° a second, its distance and height
  breathing over 40 s, with the boat a little right of centre (clear of the menu); every 35 s it eases (over about
  4 s) on to the next boat of the fleet. With reduced motion (`cameras.md` §6) the drift is a third of that speed.
  **Cost**: the scene draws at the player's quality tier and render scale (§3; a change in the settings applies to
  the backdrop at once), 4 boats, no HUD and no audio: about two thirds of a race (3.2 ms a frame, 300 draws on an
  Apple M5, `PERFORMANCE.md` M1). On tier **Low** it is lighter still: **2 boats** (the fleet is set when the menu
  opens; a quality change applies to the boat count the next time the menu opens), **no sun shadows** (the boats'
  shadows drawn on the water stay, `water_render.md` §4.7) and the frame rate **capped at 30** while the menu shows
  (or the player's frame rate limit when that is lower); leaving the menu puts the player's limit back. **Fallback**: when the sail scene is not there or does not load (a build without it, a
  missing boat file), the painted backdrop is drawn instead: a hazy sky over a calm sea with long swells and one
  distant sail, drawn without image files. Over either backdrop a soft haze in the top-left corner keeps the
  wordmark and the menu legible.
- **One accent across the game**: the HUD's `mark` yellow (`#FFD23F`, `hud.md` §16.2). Yellow on the cream cloth
  fails as text (1.3:1), so the menus use it as a **fill** with navy text on it (navy `#1A2A3A` on yellow is
  10:1): the focused row or button is a plain yellow bar, with **no edge bar down its side** (owner, 2026-11-10;
  the fill alone shows the focus on the cloth, and the HUD's chips have none either, `hud.md` §16.7); each
  screen's one primary action (Next, Start race, Set sail, Race again, Let's sail, Done)
  is a yellow bar at all times, with a 2 px navy outline all round when it has the focus or the pointer; the current step of the step bar (§1.1) is a yellow bar too; the selected settings section's underline and the scroll grabber are yellow bars.
  Navy text on the cloth is 13:1, the muted grey `#56646E` 5.4:1.
- **Red** (`#B8361C`, 5.2:1 on the cloth) only for warnings, actions that throw something away (**Retire**,
  **Reset section**) and penalties; Quit and Main menu are plain items. A focused red button is a
  red bar with cloth-coloured text (5.2:1).
- **Rhythm**, the same on every screen (`MenuTheme`): 40 px of room between the window's edge and anything but the
  version line; cloth panels padded 28 px at the sides and 26 px top and bottom; a heading in Bold caps 30 px with
  12 px under it (the settings' section tabs sit there, SemiBold caps 18 px, the shown one navy on a yellow
  underline, the others muted); the rows or items of a list 2 px apart; a **sub-heading** inside a page (Key bindings, Your race) in small navy SemiBold caps, lined up with what it heads; the **help line** under the
  rows (§3) small, muted, at least 40 px tall so the screen does not jump when it empties; 12 px above the
  **footer**, whose actions are 12 px apart with the way back or the lesser actions on the left (Back, Skip,
  Reset section) and the primary action on the right (Next, Start race, Set sail, Let's sail, Done). The results
  screen has no way back, so its actions run from the primary on the left (§5). The settings screen is one page
  wherever it opens: beside the wordmark in the main menu, centred and at most as wide (980 px) over the pause
  menu.
- **Plain surfaces**: the cloth panels are flat (no shadow, no edge line), headings have no rule under them, and
  there are no sub-lines restating a heading or a row; a screen says a thing once.
- **Sizes**: menu items (main menu, pause menu, Next, Start race and Set sail) Bold caps 28 px, at least 58 px tall
  with 22 px side padding; footer actions (Back, Race again, Change setup, Main menu, Done, Reset section, Let's
  sail, Skip) 24 px, at least 54 px tall; setting rows at least 46 px tall with 18 px side padding; sentence text (help, notes)
  at least 16 px.
- **Type**: Barlow Semi Condensed, the HUD's family (`docs/design/hud_direction.md` §2). Menu items and buttons:
  Bold, all caps, tracking +6 %. Section tabs, step names and small headings: SemiBold, all caps, tracking +8 %.
  **Setting names and action names: Medium, sentence case** (`Stick dead zone`, `Steer left`), 20 px: a page of
  rows reads as text, not as a wall of capitals (owner, 2026-11-10). Values: SemiBold with tabular figures, as
  the HUD numerals; a name always shows whole and a value too long for the rest of the row is trimmed with an
  ellipsis; the `‹` and `›` round a value show **on the focused row only** (always on a picker) and keep
  their room when hidden, so the values do not move as the focus passes. Headings: Bold caps; sentence text (sub-lines, notes, help)
  Medium in sentence case.
- Every screen works with the mouse, the keyboard (arrows, Enter, Esc) and the gamepad (D-pad or left stick, A,
  B), through Godot's built-in `ui_*` navigation actions; the engine's defaults bind no pad button to `ui_accept`
  and `ui_cancel`, so the main menu adds A and B to them when it starts (`MenuTheme.ensure_pad_actions`). On a setting, left and right change the value; Enter or
  A steps it forward. B or Esc goes back one level (Esc in the pause menu resumes, it is `pause_menu`).
- Fits 1280 × 800 (Steam Deck) at every UI scale; lists scroll with the focus.
- **Sounds** on the `ui` bus (`audio.md` §1.1, the Interface volume): a soft tick when the focus moves or a value
  steps, a brighter click on accept (Enter, A, a click), a lower one on back (Esc, B; only where back does
  something). Holding left or right sweeps a value on the key's repeats, and each repeat step ticks 10 dB quieter
  (none once a range stands at its end), so a sweep is heard without rattling. Made by `tools/soundgen`
  (`ui/focus`, `ui/accept`, `ui/back`), short (under 0.1 s) and quiet (peaks at -12 dBFS or lower).
- **Ambience** (decided 2026-11-07, WM-216): while the main menu shows (the welcome screen and every page
  included) a quiet bed of the game's own ambience plays on the `ambience` bus, so the Ambience and Master volumes
  act on it at once: the sound map's sea bed for the backdrop's 12 kn (the moderate bed) at 0.24 and the wind bed
  at 0.12, with a halyard or a gull (the map's `amb.halyard`, `amb.gull`) every 25 to 70 s at 0.12 to 0.25,
  centred. It fades in over 2 s when the menu opens and out with the fade of a scene change (§5); the live
  backdrop itself stays silent. No music, here or anywhere else (`audio.md` §6.1).
- Player-facing text has no em dashes.

### 4.1 Showcase boat and the boatyard

While a setup page is open (Race or Free sail, every step of §1.1) the stage shows the chosen class **in the
boatyard**: the choosing happens ashore, the sailing on the water (owner, 2026-11-10: the yard is the one place
the hull bottom, the keel and the rudder are seen, and a boat hung in the air over the sea looked wrong).

- **The yard** (`BoatYard`, built from boxes, no model files): a quay on the backdrop venue 700 m east of the
  course, its top 1.4 m over the still water (clear of the waves). It must read as a working boatyard at a
  glance, not as an empty plain (owner, 2026-11-10: the first, bare slab "looks like a desert"): the **water's
  edge runs 13 m to starboard of the boat**, with a dark quay wall, a yellow edge line and bollards, so the sea
  is always in the picture; the concrete is laid in 6 m bays with dark joints; a yellow **bay** is painted round
  the cradle; a blue **travel lift** stands astern of it; inland a **boat shed** with a pitched roof and two tall
  doors, stacked **containers** and lamp posts. Nothing taller than a bollard stands between 40 m and 60 m from
  the boat, where the camera goes round. The backdrop's fleet races on in the distance. A soft dark patch under
  the boat stands in for its shade on the tiers without sun shadows.
- **The boat**: one `BoatView` of the class in the player's livery (the Sail number row), heading north-west,
  upright and still on a **cradle** fitted to the class: a keelboat stands on its keel on a timber block (0.18 m)
  inside a steel frame, with four props up to pads on the bilge; a catamaran sits on two trestles under its
  hulls. Its waterline is the slab's top plus the block plus its draft (the deepest of the class file's keel,
  boards and rudder) above the still water. **Every sail is down**: a boat ashore sets none; the line-up on the
  Boat step shows the sail plan.
- **The camera** circles it at a three-quarter view from above (a low camera looking up was tried and dropped:
  the boat could not be read): distance 1.9 x the reference mast height + 2 m, height 0.35 x it over the slab,
  aimed a third of the way up that mast, going round at 2.5° a second (a third with reduced motion), starting
  from the bow quarter, with the boat centred in the room left of the page. The **reference mast** is the tallest
  in the fleet (the classes on disk; at least the class's own mast and half its length), the same for every
  class: the camera stays where it is when the class changes, so the boats show at their true size next to each
  other.
- Changing the class frees the boat and makes the new one at once (the first make of a class takes its load),
  refits the cradle and keeps the camera's bearing; changing the sail number repaints it. The boat stays through
  the Venue, Race and Start steps. Closing the page frees the boat, hides the yard, and the drift cuts back to
  the fleet. The painted backdrop (no live scene) shows no boat: the page alone.

## 5. Race end

What follows the player's race (`hud.md` §13.1 to §13.3): the finish card, then the results screen over the live
scene, then the next race or the menu.

- **Timeline.** Crossing the line: the finish horn and the finish card in the HUD (5 s), the camera eases into the
  finish view (`cameras.md` §9.1) and the boat sails clear on the autopilot (`race.md` §6.2). Retiring, a
  disqualification or the race closing with her still racing end it the same way with their own card or banner.
  5 s of race time after the end the results screen fades in (0.5 s) and the HUD hides; the race keeps running
  behind it (the other boats finish, the camera drifts).
- **Title**, over the scene in the logo's styles (§1.2, the Wordmark lockup with other words): the place
  (`3RD`) or the code (`RET`, `DNF`, `DSQ`, `OCS`; `NO RACE` when the race was abandoned) as the title, and in the
  tagline bar the result in words: `FINISHED 0:23:32.35  +0:42`, `WINNER 0:23:32.35`, `RETIRED`,
  `DID NOT FINISH`, `DISQUALIFIED`, `FINISHED, SCORED OCS (OVER EARLY)` (a finish with no place because she never
  returned after starting early), `DID NOT START` (a boat ghosted at the start limit, `race.md` §6.4, is a `DNS`,
  not a disqualification), `DID NOT COMPETE`, `RACE ABANDONED`. Top left at 76 px, scaled down by font size to fit.
- **Panel** (cloth, §4), beside the title on the right, or under it when the window is narrower than 1100 px or in
  portrait (there inside the HUD's portrait margins, `hud.md` §16.5), as tall as its content and at most the
  window's height, so the scene stays in view around it: the heading `RESULTS` with one line under it (`Practice Waters · Windward-leeward · 10 boats`; the venue is left out
  when the course's name starts with it), after a Random race a second line `Today: 18 kn from the SW · Shifty wind ·
  Very strong gusts` built from the race's actual settings with the briefing's rating words (the drawn speed and
  direction, the shift word with `wind`, the gust word with `gusts`, or `No gusts`; keys `results.today`, `results.today.gusts`,
  `results.today.no_gusts`; Local and Custom show none), the
  **table**, the **summary** under the table, and a footer with the actions. The table and the summary scroll
  (mouse wheel, or up and down on the actions) when they do not fit; the heading and the footer never scroll.
- **Table**: Place, Sail (sail number), Boat (name), Skipper (`You` for the player; an AI boat shows the AI badge,
  `AI · Hard`, here), Time (finish time, `h:mm:ss.ss`; a projected one, an AI boat still racing when the race closed, as
  `about h:mm:ss` in the muted colour), Gap (to the winner),
  Status (the result code, `RET`, `DSQ`, `OCS`, ..., or `Racing` while finishing), Points (low point, `race.md` §9). The player's row is the accent: a yellow bar with navy text and the navy
  edge on its left (the focus look of §4); the other rows navy on the cloth, a faint navy tint on every other row.
- **Finishing** (before `RaceClosed`, e.g. while other humans race on): the heading reads `FINISHING` and the line
  `4 of 10 home · results when the race closes`; the rows are the live order (finished boats with place, time
  and gap, the others with their status: `Racing`, `RET`, `DSQ`, `OCS`) and fill in as boats finish; at the close
  it becomes the final table.
- **Summary** (`YOUR RACE`, a heading in caps and label value lines): the items of `hud.md` §13.3 that have data,
  in two columns so it stays short: on the left the start, the places, the top speed and the distance sailed, on
  the right the roundings; the penalties (and a disqualification) under both, across the panel's width, as their
  lines are long.
- **No line cut.** When the table and the summary do not fit, the scroll area ends at a whole line (a table row or
  a summary line), never through one, its thin scroll bar shows that there is more, and up and down scroll by
  whole lines, so the line at the top is whole too.
- **Best line**: one muted line under the summary from the race history (§6), for this course and class, compared
  with the history as it was before this race (one line, never more):
  - she finished (a place) and beat her best here: `New best: 0:23:12.40, was 0:23:40.10`;
  - she has a best here and did not beat it (or did not finish): `Your best here: 0:23:12.40`;
  - no race here before: `First race here`;
  - races here before but no finish, and now a finish: `First finish here`; and no finish again: no line.
  Times in the finish format of the table. No line after an abandoned race. Keys `results.best`,
  `results.new_best`, `results.first_race`, `results.first_finish`.
- **Actions** in the footer, footer-action sized (§4), from the left (there is no way back here): **Race again** (primary, the focus when the screen opens): the same setup (class,
  sail number, venue, course, fleet, AI level, wind, Time and Sky) with a new seed: **a new day** on the same
  setup (Random weather draws a new day, Local new shifts and puffs within the venue's ranges), where the pause
  menu's Restart over this screen and the reset key (§2, `controls.md` §2) sail the same race again on its seed.
  **Change setup**: this setup becomes the
  remembered one (§1) and the main menu opens the race setup (§1.1) at its Boat step with it. **Main menu**: the main menu.
- **Input** (§4): left and right move between the actions, Enter or A accepts, the mouse focuses on hover and
  accepts on a click; up and down scroll the table and summary; `pause_menu` opens the pause menu over the screen
  (§2), and when it closes the focus is back on the action it was on.
- **Fit**: 1280 × 800 at every UI scale (80 % to 130 %) and the portrait capture window, every text inside the
  window (the table and summary may scroll); player-facing text has no em dashes.
- **Fades.** Scene changes from the results (Race again, Change setup, Main menu), the pause menu (Restart, Main
  menu) and the main menu (Start, Continue) fade to navy (`#0B1620`) over 0.35 s, change, and fade the new
  scene in over 0.45 s; the input is ignored while the screen is dark.
  - **Loading line.** The new scene builds on the main thread, so the screen holds still while it builds (about
    1.2 s for a 16-boat race from the menu on an Apple M5). When that build is expected to take longer than 0.3 s
    (the last build of the same scene in this session did, or it has not been built yet this session), one quiet
    line shows centred on the navy before the change starts: Barlow Semi Condensed Medium 22 px, sentence case,
    the cloth colour at 55 % (5.4:1 on the navy, the muted grey's contrast on the cloth). The line is drawn on two
    frames first and the scene changes after them, so it is on the screen for the whole build; there is no spinner
    (it would freeze). It fades out with the navy. The words: a race or a restart **Setting up <venue>** (Setting
    up Practice Waters), free sail the venue's name alone (Practice Waters), a rules scenario **Setting up the
    scenario**, the way out (Main menu, Change setup) **Back to the menu**.
  - **Warm-up.** After the change the navy stays fully opaque while the new scene draws under it, until the
    renderer has finished compiling its pipelines: at least 3 frames, then until a frame passes with no new
    pipeline compilation (the renderer's mesh, surface and draw counters), at most 1 s. For the first two of those
    frames a tiny copy of every mesh and material the scene holds that is not drawn yet (other boats' sails, wakes,
    mist, the course's hidden guides, the boats' levels of detail and shadows on the water) sits just in front of
    the camera that draws it, so each shader and its passes compile under the navy instead of on the first frame
    that shows it (`PERFORMANCE.md` A8). The fade in starts after that, so it runs without a first-frame stutter.
- The results screen's controls are built when it first opens, not while the race scene builds behind the fade.
- The results screen is for the player's quick races: not in free sail, the rules scenarios (`race.md` §14) or
  the menu's backdrop (`--watch`).
- **Recording.** The screen writes the player's result to the race history (§6) once: when the results become final
  (`RaceClosed`; offline the race closes as soon as her race is over, `race.md` §7.2), or, if she leaves the screen
  before that (an action, or the scene ends), from her row as it stands then (her place, time and gap are fixed at
  her finish). An abandoned race is not recorded.

## 6. Race history

A small local record of the player's quick races, kept between sessions in `user://history.cfg` (a Godot
ConfigFile with a `version`, beside the settings file of §3). Written only by the results screen (§5 Recording);
free sail, the rules scenarios, the menu's backdrop and abandoned races are not recorded. No player name or
profile: that comes with networking.

- **Results**: the last **50** results, oldest first; a new one past the cap drops the oldest. Each one:
  `date` (local, `2026-11-07 18:47`), `class`, `venue`, `course` (`<venue>/<id>`), `fleet` (boats including
  her), `ai_level` (`easy`, `medium`, `hard`; an older entry's name is read as in §1), `weather` (`local`,
  `random`, `custom`), `place` (0 without one), `code` (`""`, `RET`, `DNF`, `DSQ`, `OCS`, `DNS`, ...), `time` (her finishing time in seconds, −1 without one) and `gap` (to the winner in
  seconds, 0 for the winner, −1 without one).
- **Bests**: the best finishing time per course and class (a race she finished with a place; a code such as a
  finish scored `OCS` does not count), kept past the cap of the results.
- **Counts**: races and wins (place 1) per class, kept past the cap.
- **Robust.** A missing, unreadable or corrupt file, or one whose `version` the game does not know, starts an empty
  history (the next record writes a fresh file of the current version); an entry of the wrong shape is dropped and
  the rest kept; a file with more than 50 results keeps the last 50. The file is written whole to a temporary file
  and then moved over the old one, so a crash mid-write leaves the old file.
- Shown only on the results screen (§5 Best line). No stats page for now.

