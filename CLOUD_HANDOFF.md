# Continue the dirt work in a cloud session

Work on branch `cloud/dirt-work`. `main` only holds the first prototype.

## What is here
- `prototype_excavation/`: the smooth voxel digging work (excavation, engineering, vehicles, conveyors).
- Read `prototype_excavation/HANDOFF.md` and `PHASE3_REPORT.md`. The handoff was written at Phase 5A;
  later commits added the modular conveyor kit (splitter, merger, 45 degree corners, ramps).

## Engine (required: stock Godot cannot run it)
Godot 4.3 custom build [77dcf97d8] with Voxel Tools 1.3.0. Linux editor:
https://github.com/Zylann/godot_voxel/releases/download/v1.3.0/godot.linuxbsd.editor.x86_64.zip
(Godot and Voxel Tools are MIT licensed.) On the owner's PC it is in `Documents/godot-voxel-4.3`.

    cd prototype_excavation
    export GODOT=/path/to/godot.linuxbsd.editor.x86_64
    "$GODOT" --headless --path . --import
    ./run_tests.sh smoke

Groups `trans`, `dig`, `eng`, `verify` and `bench` open a window (use xvfb-run on a server).
The Linux setup has not been tried yet.

## Owner's rules
- No extra Meshy credits without asking; reuse existing assets.
- Do not shrink vehicle proportions. Leave Timberline / Mountain Homestead alone.
- The owner does the play testing: avoid long runs, batch fixes, keep it credit-cheap.
- Do not overwrite approved executables. Windows exports are made on the owner's PC.
