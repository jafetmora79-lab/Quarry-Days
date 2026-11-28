# TIMBERLINE (Timberlane) - handoff for the next Claude

Written at the end of a long session. Read this first, then `assets/house_kit/STYLE.md`, `assets/house_kit/LIGHTING.md`, and `scripts/house_kit.gd` / `scripts/town.gd` / `scripts/kit.gd`.

## What this is
"Timberline" (also called Timberlane): a cozy winter-survival first-person game, **Godot 4.3, GL Compatibility renderer**. The user (Spanish speaker, writes quick typo-heavy messages) wants it to look like a consistent low-poly / chunky pixel-texture winter world. Keep rendering cheap (no expensive effects), keep performance, keep gameplay, keep the mountain/terrain/trees/pixel textures as they are unless asked.

## Starting from GitHub (another machine or a fresh clone)
Code: `https://github.com/jafetmora79-lab/Timberlane`, branch `idea/mountain-homestead`. This file: `docs/HANDOFF.md` on that branch.
```
git clone --branch idea/mountain-homestead https://github.com/jafetmora79-lab/Timberlane.git
godot --headless --import
python -I tools/set_import_limits.py        # .import files are not in git; this restores the texture size limits
godot --headless --import
```
(A fresh clone has not been tried yet.) In the original worktree the `origin` remote is the **Quarry-Days** repo, so always push with the explicit Timberlane URL below. `build/` (including `Timberline.exe`) is not in git; the exe is inside the published zip. The F2 notes file and Meshy output live only on the user's PC.

## Where everything is (user's PC)
- Worktree: `C:\Users\Themo\Documents\Mountain-Homestead`, branch `idea/mountain-homestead`. **Never touch Timberlane `main`.**
- Push code: `git push https://github.com/jafetmora79-lab/Timberlane.git HEAD:idea/mountain-homestead` (plain push, never force).
- Commit messages end with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`; PR bodies end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`. Do not open PRs or merge unless asked. Treat the user's email as private.
- Playable zip is published to branch `game-zip` of `https://github.com/jafetmora79-lab/Quarry-Days` as `Timberline_latest.zip` (download: `https://github.com/jafetmora79-lab/Quarry-Days/raw/game-zip/Timberline_latest.zip`). GitHub rejects files over 100 MB, so see "Publishing the zip" below.
- Godot exe: `C:\Users\Themo\Documents\godot43\Godot_v4.3-stable_win64.exe`. Blender 5.2 headless: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`.
- Scratch/render scripts (outside the repo): `C:\Users\Themo\Documents\mh_shots\` - `kit_view.gd` (contact sheet of kit pieces; edit the `var names := [...]` line 6), `town_view.gd` (town screenshots; edit `var views := [...]`, coordinates are town-local u east / v south), `bshot.gd` (one standalone building from 6 angles; env `BSTYLE=log|clap|barn`), `note_view.gd` (screenshots from review-note coordinates; env `NV` JSON), `gaps.gd`/`gaps2.gd`/`stages.gd` (starting-cabin views), `glassout.py` (Blender: delete amber/blue glass faces from a piece), `icicle_out.py` (Blender: delete white icicle faces from roof pieces), `decim.py` (Blender decimate).
- Copies of the render / Blender scripts are in `tools/dev/` (ignored by Godot); they contain absolute paths from the user's PC, so edit those on another machine.
- Meshy output: `C:\Users\Themo\Documents\Quarry-Days\meshy_output\<timestamp>_image-to-3d_<id>\model.glb`.

## Tests (run before every commit)
```
TIMBERLINE_FRESH=1 godot --headless --fixed-fps 60 -s tests/test_prototype.gd     # 333 checks, 0 failures at last run (takes ~1.5 min)
godot --headless --fixed-fps 60 -s tests/test_review_mode.gd                       # F2 review mode
godot --headless --fixed-fps 60 -s tests/test_doors.gd                             # walks a capsule out of/into every kind of town building
godot --headless --fixed-fps 60 -s tests/test_berries.gd                           # berry picking, regrowth, save
godot --headless --fixed-fps 60 -s tests/test_water.gd                             # river/lake depth, no swimming, the south tunnel, no trees in water
```
After adding or renaming a `class_name` script, run `godot --headless --import` once so the global class cache refreshes. Ambient light energy must stay 0.4-0.55 (a test checks it).

## The Meshy house kit (the user's main art effort)
The user makes concept images in ChatGPT (up to 5 per message) and wants me to convert them with Meshy (`mcp__meshy__meshy_image_to_3d`, ai_model `meshy-t2.5`, target_polycount ~8000, 15 credits each). **Style consistency across all assets matters.** Account balance was ~1,450 credits at the end; the user's own planned budget was 900 for housing/town assets (about 810-885 used).
Pipeline per piece:
1. `meshy_image_to_3d` -> `meshy_get_task_status` (wait) -> `meshy_download_model` (files only land in meshy_output when download is called).
2. Copy `model.glb` to `assets/house_kit/HK_<name>.glb`, run `godot --headless --import`.
3. Set `process/size_limit=256` in the new `HK_<name>_0.*.import` (and `_Image_0`/`_base_color` imports) - keeps the pack small and the look chunky. Re-run import.
4. `python -I tools/normalise_kit_textures.py` (pulls wood into the shared warm-brown palette).
5. Render with `kit_view.gd`, look, commit (`.import` files are git-ignored, the `HK_*_0.*` textures are tracked).
Flat wall images come back from Meshy as thick boxes; I sliced the front slab in Blender. Mid-turn images the user pastes are not saved to disk; they must be resent as a normal message (files then appear in `C:\Users\Themo\AppData\Local\Temp\claude\<id>\...\images\NNN.webp`).

Pieces in `assets/house_kit/` (all `HK_*.glb`): awning barn_door barn_gable barn_roof barn_wall barrel_crate bridge chapel_door chapel_steeple chapel_window chimney chimney_brick cl_corner cl_gable cl_wall cl_wall_door cl_wall_window cl_window corner counter diner_counter dock door door_rough door_shop fence floor_finished floor_worn furnace gable garage_wall gas_pump gate hatch hay lantern log_pile mailbox open_sign outhouse partition pew picnic plank_stack porch roof_end roof_section sign_board signpost silo steps string_lights tyres_drums wall_chinked wall_door wall_interior wall_plain wall_shop well windmill window window_boarded woodpile workbench. Pieces never used in code (excluded from the export, see below): barn_door (it is a whole mini-barn front, not a door), barn_gable (replaced by exact procedural red gables), cl_corner, cl_window, corner, door_rough, gate, partition.
Edited by me in Blender (originals kept as `*.orig.glb` in `mh_shots`): `fence`, `gate` (decimated to ~600 tris), `window`, `chapel_window` (glass faces removed so they are see-through), `roof_section`, `barn_roof`, `gable` (icicle faces removed; `gable` glass removed too).

### Code map
- `scripts/house_kit.gd` (class `HouseKit`): `place(parent, name, pos, yaw, size, crop_l, crop_r)` scales a piece per-axis to `size` metres, centres xz on pos, lowest point at pos.y, applies `Kit.pixelate_node(256)` + `Kit.grade_node` (barn pieces get a stronger desaturation). Sizes refer to model-local axes (pieces face +z). Also `walls()`, `wall_run()`, `wall_open()` (window openings with kit windows), `roof()` (roof sections + gables; barn uses `barn_roof` panels with procedural red gables; `front_gable` for the chapel), `floor_and_door()` (kit floor slabs, stone foundation, threshold, door frame, door swung open inside), `chimney()` (brick stack from the ground up the end wall), `chapel_extras()`, `build_shop()`, `build_a_cabin()`.
- `scripts/kit.gd`: `Kit.building(parent, pos, size, yaw, title, roof_col, opts)` makes a walk-in building. `opts["wall"]` = `"log"`, `"clap"`, `"barn"` or `"chapel"` selects the kit-built version (no `wall` key = the old procedural log building). Other opts: `h`, `door` (doorway width, default 1.3), `shop`, `awning`, `porch`, `pumps`, `chimney`, `chapel`, `open_sign`. `Kit.fence_line/fence_rect` now tile kit fence panels. `Kit.counter` uses kit counters (invisible box keeps the shop interaction group `counter`).
- `scripts/town.gd`: Pinecrest layout (shops, homes, farm, lake, creek); `_prop()` places a kit piece with optional invisible collision; `_kit_props()` scatters props.
- `scripts/game.gd`: `_build_cabin` builds the starting cabin from kit pieces; upgrade stages swap pieces in `_apply_furniture` (groups `walls_plain`/`walls_chinked`, `floor_worn`, `window_boards`, `brick_chimney`, `cabin_steps`). Cabin stove: stovepipe cylinder + brick stack that starts under the roof. Review mode node is created in `_build_hud`.
- `scripts/review_mode.gd` (class `TimberlineReviewMode`) + `tools/review_notes.py`: see "Review notes".
- Looks: ACES exposure 0.95, fog density 0.0007, sun 0.9, ambient 0.54, shadow blur 2.6, snow with triplanar pixel texture, far pines use `shaders/far_tree.gdshader`.

## Review notes (F2) - how the user reports problems
In game press **F2**, aim, click, type a note. Notes are saved to `%APPDATA%\Godot\app_userdata\Timberline\tl_notes.json` with screenshots in `...\Timberline\review\note_NNN.png`.
```
python -I tools/review_notes.py list          # open notes
python -I tools/review_notes.py show 7
python -I tools/review_notes.py done 7 "what was changed" <commit>
python -I tools/review_notes.py wontfix 7 "why"
```
To look at a note, view its screenshot and use `mh_shots\note_view.gd` with the note's `player.position` and `target.hit_position` (world coordinates). Always mark notes done only after checking.

## Status (2026-11-26, later)
All 14 batch-1/2 review notes are closed. Tests: test_prototype (333 checks), test_review_mode, test_doors, test_berries, test_water all pass.
- Note 8 (road snowbanks): the bank triangles were wound the wrong way (Godot front faces are clockwise), so every heap was drawn as back faces lit from below = dark slab. Fixed in `_build_road_details` / `_build_town_streets`; banks also taper at run ends and stop before other roads.
- Notes 6, 7, 13 (plants): new Meshy plants `assets/nature/PL_{evergreen,juniper,berry,twig,snowbush}.glb` (meshy-t2.5, 8000 polys, textures limited to 256 in `tools/import_limits.txt`). In the scatter / town specs the two numbers for PL_ entries are the height in metres. The old BUSH_* models are deleted. The "completely white" things were the WLD_QD_* stump/log/fern/grass/field-stone models: they have no textures or vertex colours, so `Kit.tint_named` colours each part by its material name (Bark, Moss, Fern...).
- Berry bushes (user request): each one is a `StaticBody3D` in group `berry_bush` with child meshes `Full` and `Picked` (`PL_berry_picked.glb` = berry faces removed by `tools/dev/berries_out.py` in Blender). E eats a handful (+6 hunger, `BERRY_HUNGER`), they regrow after `BERRY_REGROW_DAYS` = 3 days, picked state saved under `"berries"`. 45 in the forest plus some in town.
- Batch 3 notes (15-19), fixed: faceted ROCK_* rocks and the green WLD_QD fern/grass removed (more PL_ plants instead); decor stumps and logs are now the real felled-tree stump (`tree_stump_meshes[0]`) and the carried log (`_log_mesh()`) via `decor_piece()` / `_decor_mesh()` ("tree:stump" / "tree:log" in the scatter and town specs); the dark band on the distant foothills was the same wrong triangle winding, fixed in `Mountains._tri`. The peaks themselves are already Meshy models (`assets/mountains/MTN_peak_*.glb`).
Next: more plant variety if wanted (grass, cattails, ferns as Meshy models), then the other open issues below.
`assets/house_kit/HK_hay_0.jpg` shows as modified in the original worktree: re-runs of the texture normaliser keep nudging it; it is not a code change.

## Publishing the zip
```
cp export_presets.cfg ep_backup.cfg                     # temporary change only
set exclude_filter in export_presets.cfg to: tests/*, assets/house_kit/HK_{barn_door,barn_gable,cl_corner,cl_window,corner,door_rough,gate,partition}.glb and their HK_<name>_0.* textures
godot --headless --export-pack "Windows Desktop" build/Timberline/Timberline.pck
restore export_presets.cfg
zip build/Timberline/* with python zipfile (ZIP_DEFLATED, compresslevel=9)   # ~87 MB; must stay under 100 MB
cd <scratchpad>/gz (clone of Quarry-Days)
git fetch origin && git reset --hard origin/game-zip     # never include an oversize blob in history, the hook rejects the whole push
copy zip in, git add, commit, git push origin HEAD:game-zip   # plain push, never force
```
`build/Timberline/` also holds `Timberline.exe` and `HOW_TO_PLAY.txt`.

## Open / known issues
- Painted-on windows remain on `wall_shop`, `wall_door`, `cl_wall_window`, `barn_wall`, `cl_gable` pieces (cannot be made see-through without remodelling); real kit windows are used in all town buildings. Window glass in the cabin is see-through too.
- Barn walls show a strong vertical stripe pattern up close (texture).
- Chapel/barn/clapboard door pieces: clapboard door wall has a leftover white wedge and the plain clapboard wall is a block, so `cl_wall_door` is unused.
- The steeple building, bedroom partition, workshop bench, cellar hatch and furnace2 upgrades in the starting cabin are still procedural (kit pieces `partition`, `workbench`, `hatch`, `furnace` exist).
- Window glass no longer glows at night (open frames); interior lights show through instead.
- The Blender-made homes (farmhouse, cottage, A-frame via `Kit.house`) are not kit-built.
- Not tested in game: buying at the new shop counters, save/reload with the kit cabin, night lighting of the new buildings.
- Shop door leaves (swung open inside) are barely visible from outside.

## Working style that the user likes
Short status messages; do the work, then show screenshots (`SendUserFile`) and publish the zip so they can try it. They test by playing and F2 notes. When they say "use them all" or "fix as needed" they mean do it without asking. Their typos are frequent ("curstion", "4mage"): read for intent, state the interpretation in one line.

## Notes
Batch 1 (13 notes, from the first F2 playtest): fixed and marked done = 1, 2, 3, 4, 5, 9, 10, 11, 12 (see `tl_notes.json` for the done text). Still open = 6 (bushes ugly), 7 (trees completely white, not covered in snow; unclear which trees, check note_007.png), 8 (road snow corners look bad), 13 (plants need new graphics). Notes 6 / 7 / 13 need new plant art: ask the user for ChatGPT images of bushes, shrubs and small plants, convert with Meshy, replace the procedural ones.

Batch 2: note 14 (walking through things) fixed: road drifts now stop walkers, big rocks / bushes / stumps / small town trees have invisible solid posts (`_solid_post`, group `decor_solid`). Also fixed from chat screenshots: leftover procedural eave icicles and window/door trim no longer added to kit-built buildings (`_building_details` only for the old log style), barn gables are now exact procedural red triangles under the roof panels (the `barn_gable` piece is unused), the sawmill front no longer takes the log shop wall, the sawmill yard fence no longer runs through the building (tests/test_doors.gd checks this), sawmill has no chimney.

## Ambiance and axe (latest)
- Warm filter: `scripts/warm_filter.gd` and `shaders/warm_filter.gdshader`, built in `Game._build_warm_filter`; F9 toggles it (details in LIGHTING.md).
- The first-person axe has no arms: `assets/tools/TOOL_axe.glb` is `TOOL_axe_arms.glb` with the two sleeves, cuffs, gloves and hands removed. Placement constants (`AXE_SCALE`, `AXE_PIVOT`, `AXE_LEAN`, `AXE_SWING_POINT`) are in `player.gd`; scale 1.1 and pivot low right so the handle end runs off the bottom of the screen (it floated before).
- The warm filter's halation reads mip 5 (was 3.5) above 0.78, so single near-camera snowflakes no longer bloom into glowing balls.
- Godot re-extracts the GLB-embedded `*_0.png/jpg` textures on import and rewrites them with tiny byte changes; discard those (`git checkout -- assets`) instead of committing them.
- Concept-art prompts for the item upgrades: `docs/CHATGPT_PROMPTS.md`.
- `tools/slim_assets.py` caps all textures at 512 px (assets went from 640 MB to 80 MB).

## Batch 4 notes (20-29): river, lake, tunnel, frost
- `scripts/waterways.gd` (class `Waterways`) owns the river, the lake, the waterfall hill and the south tunnel. `Game.height_at` = `Waterways.shape(x, z, _height_raw(x, z))`; `height_at_uncut` skips the tunnel cut (used to redraw the hill over the tunnel roof).
- River: `RIVER` polyline from the pool under a waterfall on a hill east of town (`MOUND` at 428, 500) west along z 505 under the south-road bridge, then north into the lake. 1.9 m deep, banks to 7.5 m, waterline ~5.9 m. Lake: basin 3 m deep, waterline radius 26, broken shelf ice. Water shader `shaders/water.gdshader` (vertex colour r = depth, g = flow, b = churn; `fall` uniform for the falls). Sounds `river_loop.wav` / `waterfall_loop.wav` from `tools/make_water_sounds.py` (needs numpy + scipy; run without -I).
- No swimming: `Game._keep_out_of_water` puts the player (or the truck) back at the last dry spot with a line of text. Trees, plants, houses, snowbanks, animals and predators all keep out via `Waterways.water_distance` / `water_fps` (the water's share of `footprints`).
- South tunnel: the south road now runs to a stone portal ("HARLAN PASS") at z 547; inside it bends east (left) and is lit. An invisible wall and `Waterways.at_portal` turn the player back: "No need to leave. The next town is miles away."
- Fence gates follow the door (`door + 1`); town snowbanks taper at both ends of every run; banks shade as heaps; plain orange crates removed; far foothills no longer teal; shivering grows frost in from the screen edges (`frost` in the warm filter, stays on with F9).
- Batch 5 (chat): `scripts/water_dressing.gd` (`WaterDressing`) dresses the water. The bridge on the south road is a snowed-on timber bridge (deck in the road's packed snow, railings with snow caps, stone abutments, log piers with ice collars, icicles, corner snowbanks, lamps). Lake and tarn: shelf ice with an edge, snow drifts, cracks, reeds, a THIN ICE sign. The waterfall hill is now a highland ridge (`Waterways.ridge`): sheer only by the falls, walkable from the north and west; the `STREAM` runs across it from a tarn at (548, 500), fed by a tall cascade from the world-edge mountains, to the lip of the falls (two-layer sheet, icicle curtains, boulders, spray). test_water checks the water can be followed from the tarn to the lake.
- Batch 6: house interiors (`HouseKit.lining`: half-log or plank lining, door/window frames through the wall, plank ceilings in town; the kit panels are outside-only), pixel snow for every plain-snow piece (`Kit.SNOW_C` -> `Kit.snow_mat()`), plaza dressing (`Game._build_plaza_dressing`), chapel chancel and lintel, windmill sails (`HouseKit.spin_blades`), truck blockage hints, no jumping off the dock/bridge, eye height 1.74 (`FirstPerson.EYE`).
- New mountains (note 36): `assets/mountains/MTN_peak_0..3.glb` are now four Meshy models from the user's ChatGPT images (0 massif, 1 tall peak = the big one behind the cabin, 2 twin peaks, 3 snowy dome); concept images and the raw downloads are in `Documents/mh_shots/mtn/`. They were decimated to ~6,200 triangles each in Blender (`tools/dev/decimate_peak.py`, ratio 0.4) to stay under the mountain triangle budget. `RangeV3._stand_on_base` puts each model's foot at y 0, and each shape gets its own copy of the haze material with its own texture.
- UI overhaul: `scripts/ui_style.gd` (UiStyle: colours, system fonts Georgia/Segoe UI, panels, menu theme, vector icons, key caps), `scripts/hud.gd` (day card, compass with landmarks, resources card with pips, vitals with icons and status pills, key-cap prompts, toasts, driving gauge; same public fields as before), `scripts/main_menu.gd` (title over the frozen world, camera over the yard looking down the valley, falling snow, Continue/New game/Settings/Controls/Quit; `MainMenu.skip_next` starts a new game straight in; not shown when TIMBERLINE_FRESH is set), `scripts/pause_menu.gd` (blurred game, side panel with summary), `scripts/menu_panels.gd` (shared Settings and Controls), `scripts/settings.gd` (user://settings.cfg: volumes, mouse sensitivity, FOV, fullscreen, warm filter, compass).

## The main character (2026-11-28)
The user's Meshy main character (rigged and animated: Idle_4, Walking, Running, Talk_with_Right_Hand_Open) is `assets/people/hero.glb`, slimmed from Meshy's 35 MB
(three 4096 maps) to 2.6 MB by `tools/slim_character.py` (keeps the colour map at 1024, drops the normal and metallic-roughness maps; mesh, rig and clips kept).
`scripts/hero.gd` (`Hero`) loads him at 1.86 m, plays clips by name ("idle", "walk", "run", "talk"), keeps animating behind the paused title screen, and in first
person hides his head and neck (bone scale) so the camera never sees inside them. He appears in three places:
- the title screen (`main_menu.gd`): standing in the yard looking down the valley, the camera low behind his right shoulder;
- the new-game intro (`scripts/intro.gd`, only when no save was loaded): he walks up the yard to the cabin with a caption, the camera glides into his eyes, and play
  begins there in first person; any key or click skips it;
- the first-person player's body (`player.gd`, `body`): headless, 0.2 m behind the camera, walking/running/idling with the player's speed, on layer 2 (not on the
  minimap), casting the player's shadow; hidden while driving and while the player is locked (menus, intro).
Rendering it from a windowed test script: the desktop keyboard reaches the test window (keys skip the intro and move the player), so disable input in the script.
- The axe is held in his own right hand (`Hero.hold(grip, cam)`, `player.gd` `grip`): the hand sits on the axe's leather wrap (found from the axe model's
  vertices; a measured fallback under headless tests), turned with its thumb up the handle and its fingers curled closed; the forearm comes in square to the handle
  from the bottom of the screen; the upper arm stretches from the shoulder to the elbow to meet it (always behind and below the camera, so the stretch is only
  seen from outside, and faintly in the player's shadow). The axe sits a little higher than before (AXE_PIVOT y -0.34) so the hand is on screen.
