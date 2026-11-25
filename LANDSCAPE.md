# Timberline: the landscape (V3.1)

Preserved from earlier work: the lighting calibration, pixel textures, the 78 m near-tree range, far trees painted from the near pine's palette, the 75 m shadow distance, chopping,
falling physics, logs, regrowth, furniture and tools. Nothing global was changed in the lighting; only the distant landscape was rebuilt.

## The range (`scripts/range_v3.gd`, driven from `Mountains.build`)

- **Four different peaks** (cut from the Meshy range by `MTN_peak_0..3.glb`, one shared atlas texture at 256 px, pixel sampling) replace 41 copies of one cluster. Each placement has its
  own width, a mild vertical stretch (1.0 to 1.4 at most), a yaw, and jitter off the ridge line.
- **Ridge lines, not rings:** eight irregular polylines (north range with a high second line behind it, a long jagged east spine, a rounder west massif, low broken hills either
  side of the pass behind Pinecrest) are populated at about 520 to 800 m steps, so peaks overlap and run together. 57 peaks in all.
- **A dominant mountain behind the cabin:** the tallest summit stands north (about 1,850 m above the valley base) with two shoulders tying it into the north range.
- **Foothills:** one undulating terrain mesh continues the playable terrain's own edge (`Mountains.floor_height`), then adds rolling hills, ridged spurs and an uplift under each peak
  (the highest bump counts; its radius reaches past the peak's foot), and each peak's flat foot is set below the lowest foothill ground round its rim, so the base is buried all the way round and nothing floats (the first version set the foot from the centre height and some peaks hung above the land). The open valley behind Pinecrest is kept lower. About 4,800 vertices, coloured by height and
  slope in the same muted palette: pale snowy forest floor, blue-grey rock on steep ground, snow high up and on gentle high ground.
- **Slope forest from the real surfaces:** each peak mesh is rasterised once into a 40 x 40 height map; all peaks are written into a 160 x 160 coarse grid, and `top_h()` returns the
  higher of the foothills and a peak's own surface. Pines (the cheap dark-green tiered cone with a separate snow cap) are placed by that height: dense below about 110 m, clusters up to
  about 170 m, a few alpine trees to the tree line (about 235 m, noisy), none above and none on steep slopes. About 3,500 trees, MultiMeshes in 450 m tiles, no collision.
- **Atmosphere:** terrain, trees and peaks share one distance haze: the world's own fog density (so they match the playable forest) capped at 0.45 for foothills and forest and
  0.30 for the peaks in clear weather, plus the late blue haze from before; storms raise the cap to 1.0 so a blizzard still hides the range. Steered by `Mountains.apply_light`.
- The previous ring layout and the Blender sectors remain as fallbacks if the peak files are missing.

## Ground-level scenes (`_build_forest_floor`)

Instead of a uniform sprinkle: litter at the foot of a tree (2 to 4 pinecones and a stick or two), small rock groups in the open (a big rock, small neighbours, a patch of compacted
snow under them), and mushrooms by a trunk (1 to 2 of each kind). Spots keep clear of roads (6 m), the yard, the town, every building footprint (3 m) and tree trunks. About 120 + 75 + 42
scenes, all in 120 m tiles with short visibility ranges.

## Performance

Unchanged from the last measurement (RX 550, 1080p): 35 to 44 fps in the forest and cabin yard, 55 to 58 in town. Startup cost of the new range: about 1.5 s
(shapes 0.4 s, layout and rasterising 0.15 s, terrain 0.1 s, forest and peaks 0.8 s).

## Limits

- The foothills are coarse (about 100 to 200 m cells in the middle distance), so spurs are broad; fine detail comes from the peaks and trees.
- From the cabin the north range is mostly in shade (the sun is in the south), so it reads as a dark blue-grey wall; that is the lighting, not a missing texture.
- The Meshy peak textures should be imported at 256 px (see LIGHTING.md, build size note); `.import` files are git-ignored.
