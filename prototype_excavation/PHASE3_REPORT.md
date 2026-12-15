# Phase 3: Quarry Engineering — report (2026-12-14)

Build: `Desktop\Quarry Days Engineering Prototype\QuarryDaysEngineering.exe`. The Phase 2 executable was not touched.

## Assets
| Asset | Source | Meshy credits |
|---|---|---|
| Industrial (turquoise) shovel, leveling rake, survey tripod (separate head) | Meshy, one attempt each | 45 |
| Reinforced (yellow/orange) shovel, wheelbarrow (hollow tray, spinning wheel) | existing game models, cleaned/recoloured in Blender | 0 |
| Three pickaxes | existing game models | 0 |
| Three buckets (swinging handle), three stakes | built in Blender | 0 |

Meshy total: **45 credits** (balance 1,110 to 1,065). No failed generations, none since the equipment approval.
Source files and the build script are in `equipment/source/`.

## What is in the build
* A separate 40 x 40 m site, diggable to 11 m: topsoil (sells as dirt), dirt, gravel with lenses, bedrock, three copper veins,
  all with uneven thickness. The old 20 m area is kept (`--test-area`).
* Rake: skims the exposed surface only, 5 cm a pass and at most 0.08 m3 a second, never more than 0.3 m above its level, soft
  ground only, into the shovel's capacity. Hold to stroke: the level is taken where the stroke starts (AUTO), or locked with
  Q / Z / X (LOCKED), or follows a marked platform or ramp (SURVEYED).
* Surveying: boundary, platform and ramp plans with stakes and overlays. Ramps are cut-only, width 2-6 m, gradient limit 5-40%.
  "Planned levels protected" (G) stops every tool digging below a plan.
* Road centreline, width, gradient and built share are saved (`eng_road_data.json`).
* Looks only: the carried shovel, pickaxe and bucket change model at higher upgrade levels. Numbers are unchanged.

## Tests (automated, muted)
* Phase 2 economy test on the old area: 46/46.
* Engineering demonstration with real dig calls: 22/22; save and reload: 4/4.
* Material removed matches material held and sold.

## Rake against shovel (equal ground, equal time, shovel emptied instantly)
* 8 s on flat ground: shovel 6.07 m3, rake 0.44 m3 (to a level 25 cm down).
* 10 s on bumps: rake took 0.17 m3 and left the ground 4 mm from level (from 35 mm); shovel took 6.79 m3 and left a pit.
* A level 2 m down takes nothing; an AUTO stroke on flat ground takes nothing.
* Platform and ramp within 0.15 m of plan; player walks down and back up without leaving the ground.

## Large brush
The cost is in the per-voxel loop: one bite is about 3 ms at 0.6 m, 7 ms at 1.0 m and 12 ms at 1.3 m (worst 20 ms).
Changes: voxels out of reach are skipped early, and brushes over 0.6 m bite less often but remove more per bite.
Holding a 1.3 m brush: average frame 4 ms, 99th percentile 16 ms. Single bites can still spike; a native or threaded
loop would be the next step.

## Known limits
* Pit walls can look saw-toothed where bite circles overlap.
* The wheelbarrow is a yard prop; nothing is transported with it.
* Feel, sound and animation timing have not been judged by a person.
