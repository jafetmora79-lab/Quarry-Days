# Quarry Days: Excavation Prototype, handoff

**Branch:** `recovery/industrial-processing` (Phase 5A, latest). Project folder: `prototype_excavation/`.
**Engine:** Godot 4.3 with the custom Voxel Tools build (`godot-voxel-4.3`). Export preset: "Windows Desktop".
**Approved baseline:** tag `phase-4c-approved` (point-and-click excavator). Earlier tags: `phase-4a-approved`, `phase-4a-final-approved`, `phase-4b-approved`.

## Where things stand
Phase 5A (industrial processing) is built, tested and awaiting the owner's personal playtest. Not yet approved.

- Receiving hopper: separate from the cash hopper, 12 m3, visible contents, fed by shovel, bucket, barrow, truck and excavator.
- Modular conveyors: straight and inclined, auto supports, green/red preview, 0.35 m3/s, backpressure, mixed materials, numeric flow with pooled visuals.
- One rock crusher: bedrock in, aggregate out (ratio 0.95), stops when output is full, rejects other materials into a reject bin (E empties it).
- Aggregate is a 6th material that exists only in containers (`Economy.AGGREGATE = 5`), priced $45/m3 against bedrock $30. Balance is not final.
- Save and load cover equipment, connections, stored material, material in transit and crusher progress.
- Controls: **I** build mode; 1 hopper, 2 crusher, 3 conveyor, 4 remove; R rotates; wheel moves the belt end; LMB confirms; RMB cancels.

## Key files
- `industry.gd`: all new logic (machines, belts, flow, crusher, build mode, persistence).
- `main.gd`: hopper generalisation (`hoppers()`, `hopper_by_key`, `nearest_hopper`), build-mode hooks, save and load.
- `digger.gd`: excavator can unload into any hopper (`hopper_points`).
- `material_store.gd`, `economy.gd`, `pile.gd`: six-material containers.
- `assets/equipment/`: original Quarry Days models (crusher, belts, hopper, supports, bin), reused, zero Meshy credits.

## Testing
Run from `prototype_excavation/`: `./run_tests.sh smoke` (22 checks, about 66 s) and `./run_tests.sh ind` (36 checks, about 230 s). Other groups: `trans`, `lift`, `dig`, `econ`, `eng`, `verify`, `bench`. Durations are logged in `test_durations.log`. Last results: ind 36/36, smoke 22/22. `--trans --look` takes screenshots of a built line (needs a window).
Godot path: `C:\Users\Themo\Documents\godot-voxel-4.3\editor\godot.windows.editor.x86_64.exe`. Run `--headless --import` after adding assets.

## Known limitations
- Belts have no collision.
- One crusher type, only bedrock counts as stone.
- Temporary build interface, no shop or progression.
- Belts link by geometry: an end must sit near a machine port.
- Aggregate economy and bulking (`crush_ratio`) are placeholders.

## Rules to keep
- Original Quarry Days project (`Quarry-Days-latest`) is read-only.
- No extra Meshy credits; reuse existing assets before creating new ones.
- Do not shrink original vehicle proportions. Leave Timberline / Mountain Homestead alone.
- The owner does the play testing: avoid long simulated runs, and batch fixes before re-running tests.
- Do not overwrite approved executables; export new builds to a new folder.

## Next
Owner playtests Phase 5A and gives feedback. Then fix what they find, and decide the next phase (workers, shop and progression are deliberately not started).
