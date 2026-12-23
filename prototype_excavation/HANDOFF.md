# Quarry Days: Excavation Prototype, handoff

**Branch:** `cloud/dirt-work` (latest, updated 2026-12-23). It continues `recovery/industrial-processing` (Phase 5A). Project folder: `prototype_excavation/`.
**Engine:** Godot 4.3 with the custom Voxel Tools build (`godot-voxel-4.3`). Export preset: "Windows Desktop".
**Approved baseline:** tag `phase-4c-approved` (point-and-click excavator). Earlier tags: `phase-4a-approved`, `phase-4a-final-approved`, `phase-4b-approved`.

## Where things stand
Phase 5A (industrial processing), 5A.1 (buckets, corner belts) and the modular conveyor kit are built and pass their automated tests. All of it awaits the owner's personal playtest. Not yet approved.

- Receiving hopper: separate from the cash hopper, 12 m3, visible contents, fed by shovel, bucket, barrow, truck and excavator.
- Modular conveyors: straight and inclined, auto supports, green/red preview, 0.35 m3/s, backpressure, mixed materials, numeric flow with pooled visuals.
- One rock crusher: bedrock in, aggregate out (ratio 0.95), stops when output is full, rejects other materials into a reject bin (E empties it).
- Aggregate is a 6th material that exists only in containers (`Economy.AGGREGATE = 5`), priced $45/m3 against bedrock $30. Balance is not final.
- Save and load cover equipment, connections, stored material, material in transit and crusher progress.
- Three independent buckets, each with its own contents, all saved. **B** fetches one; pressed again it brings the next.
- Shovel, bucket, barrow and excavator can load straight onto a belt. A full belt leaves the rest in the container.
- Belts and corners are solid (box shapes on layer 8).
- Modular conveyor kit (`assets/conveyor_kit/`): straights, 90 and 45 degree corners, ramps, splitter (takes turns, skips a full output), merger (takes turns between its inputs).
- Smooth joints (2026-12-23, after the owner's first playtest: digging, tools and belts are good, turns and machine joints were not): a belt leaves in line with whatever it starts at, curves and eases its slope by itself, and is drawn in one piece. It starts under a machine's outlet and ends in a head and chute at the crusher (from the back, between the guard's cheeks, when that is no big detour) and at the Cash Hopper. The preview shows the real route. Layouts saved before this are given proper bends on loading. Awaiting the owner's playtest.
- Side joins (2026-12-23): in the conveyor tool, end a belt on another belt (1 m or more from its start) and it feeds that belt there. It arrives square and 0.32 m higher, and drops over the rail through a chute. When both are full they take turns; when the line is blocked, both back up. Splitters, mergers and ramps cannot be joined at the side.
- Controls: **I** build mode; 1 hopper, 2 crusher, 3 conveyor, 4 remove, 5/6 corner left/right, 7/8 45 degree corner left/right, 9 splitter, 0 merger, - ramp up, = ramp down. R rotates; T switches the merger input; wheel raises or lowers the piece or belt end; LMB confirms; RMB cancels.

## Key files
- `industry.gd`: machines, belts, corners, ramps, splitter, merger, flow, crusher, build mode, persistence.
- `belt_shape.gd`: plans a belt's path (curve, straight, curve, eased slope) and builds its mesh from the kit's cross-section. No Meshy or Blender needed.
- `bucket.gd`: the carried buckets.
- `tools/conveyor_kit/build_kit.py`: Blender generator for the conveyor kit models.
- `main.gd`: hopper generalisation (`hoppers()`, `hopper_by_key`, `nearest_hopper`), build-mode hooks, save and load.
- `digger.gd`: excavator can unload into any hopper (`hopper_points`).
- `material_store.gd`, `economy.gd`, `pile.gd`: six-material containers.
- `assets/equipment/`: original Quarry Days models (crusher, belts, hopper, supports, bin), reused, zero Meshy credits.

## Testing
Run from `prototype_excavation/`: `./run_tests.sh <group>`. Durations are appended to `test_durations.log` (created on the first run).

| Group | Covers | Last result (Linux, 2026-12-23) |
|---|---|---|
| `smoke` | dump truck: loading, driving, tipping, save/reload | 22/22, 61 s |
| `ind` | hoppers, conveyors, crusher, save/reload | 36/36, 225 s |
| `mh` | buckets, belt loading, corners, splitter, merger, ramps | 36/36, 78 s |
| `joints` | smooth belts, machine joints, side joints, laying belts by clicking, repair of old layouts | 17/17, 108 s |
| `econ` | selling and upgrades (old 20 m area) | 46/46, 117 s |
| `lift` | wheelbarrow | 6/6, 31 s |
| `trans` | wheelbarrow and carrying | 11/11, 33 s |
| `dig` | excavator | 43/43, 95 s |
| `eng` | layers, rake, ramps, platforms, conservation | 22/22, 90 s |
| `verify` | reloads what the last `eng` run saved | 4/4, 4 s |
| `bench` | performance | not run: needs a real graphics card |

On a server or in a cloud session use `HEADLESS=1 ./run_tests.sh ...`: `trans`, `dig`, `eng` and `verify` otherwise open a window. The Linux results above are headless.
On a virtual screen with software drawing, frame-time checks in `dig` and `eng` fail, `dig`'s bucket fill check can fall just short, and `eng` can exceed its time limit. None of these happen headless.
Screenshots are saved to the Godot user data folder (`user://`), and are skipped without a window.

`--trans --look` takes screenshots of a built line (needs a window). Run `--headless --import` after adding assets or a script with a new `class_name`.
Headless runs log many `Parameter "m" is null` mesh errors from Godot's dummy renderer; they are harmless (absent with a window).

Godot on the owner's PC: `C:\Users\Themo\Documents\godot-voxel-4.3\editor\godot.windows.editor.x86_64.exe`.
Godot on Linux: see `../CLOUD_HANDOFF.md`; set `GODOT` to the editor's path. Tested and working.
In a cloud session fetch only the branch you need (`git fetch --filter=blob:none origin cloud/dirt-work`): the full history is over 6.8 GB.
Groups run at the same time need separate project copies and a separate `XDG_DATA_HOME` each, because they share save files.

## Known limitations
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
Owner playtests Phase 5A, the buckets and the conveyor kit, and gives feedback. Run `bench` on the owner's PC. Then fix what they find, and decide the next phase (workers, shop and progression are deliberately not started).
