# Timberline: lighting, shading and texture standard

Godot 4.3, GL Compatibility. Everything here works in that renderer (no SSAO, SDFGI, volumetric fog or Forward+ features).

## Final lighting values (`scripts/game.gd`: `_build_environment`, `_update_sky`, `_update_weather`)

| Property | Before | Now |
|---|---|---|
| Tone mapping | ACES, exposure 0.93 | ACES, exposure 0.95 |
| Contrast / saturation | 1.10 / 1.18 | 1.06 / 0.94 |
| Glow | on, 0.25 | off (it only bloomed the snow) |
| Daylight ambient | colour (0.56, 0.64, 0.98), energy 0.82 | colour (0.72, 0.78, 0.86), energy 0.50 (0.58 at night, colour unchanged) |
| Midday sun | energy 1.3, colour (1.0, 0.9, 0.76) | energy 0.98, colour (1.0, 0.95, 0.87); sunrise and sunset stay warm |
| Fog density, clear | 0.0075 (set every frame by the weather) | 0.0010 + 0.058 x storm^2, so a blizzard still closes the view in |
| Fog colour | the sky horizon | the horizon pulled toward a muted blue-grey (0.50, 0.58, 0.68) by day; at night and in storms it follows the sky |
| Shadows | 70 m, bias 0.12, normal bias 2.5, blur 1.5 | 75 m, bias 0.08, normal bias 1.6, blur 1.2 (110 m was tried: it cost 8 fps with the longer tree range) |

Nearby trees keep their colours, the middle distance softens, and the far forest turns blue-grey. The interior warmth is untouched: the furnace, lanterns, window glow and
lamps are as before, and the bunker is still lit only by your lantern until the generator runs (ambient 0.1 inside).

## Snow (`assets/textures/T_snow_pixel.png`, made by `tools/make_textures.py`)

A seamless 128 x 128 pixel-art texture: off-white base, three tones in blocky patches (loose, normal, light-grey compacted), small irregular pixel clusters and a few specks of
grit; no blue baked in. On the terrain it is triplanar (about 16 cm per pixel), nearest filtering with mipmaps, roughness 1.0, metallic 0, specular 0, no emission, no normal map
(the old noise normal map and blue gradient are gone). The vertex colour only says rock or snow, and is darker than before (0.66, 0.67, 0.70) because white snow under the sun
saturated to flat white and hid the texture. Terrain geometry and collision are unchanged.

## Texture standard (`Kit.pixelate`, `Kit.pixelate_node`)

Every imported textured asset is reduced with Lanczos to a small size and sampled with nearest filtering plus mipmaps (crisp pixels, no shimmer), and made matte (roughness 1,
metallic 0, specular 0, no emission). Sizes: Meshy pines 128, mountains 256, first-person axe 256, furniture and tools 256, forest-floor pieces 64, snow 128.
The HUD is not pixelated.

## Trees and the forest at every distance

- Near pines: the Meshy texture, 128 px, no blue tint (the old (0.58, 0.70, 0.80) multiplier is gone; a mild (0.82, 0.86, 0.82) gives deep green), shadows are received.
- Far pines (`_make_far_trees`): the same dark greens, written as sRGB so they are no longer pale mint, much less white mixed in; autumn uses a gentle tint, not (2.0, 1.2, 0.7).
- Valley and slope pines (`mountains.gd`): dark green boughs with a separate snow cap per tier instead of snow mixed through the green.
- Far pines are painted from the near pine's own texture (its average dark green, light green and snow colours, read at start-up) and have more tiers and more snow, so the swap at 78 m (it was 60 m) is hard to see. Trees still swap model per tree; MultiMeshes, collisions, chopping, stumps and regrowth are unchanged.

## Mountains

The Meshy range (see `scripts/mountains.gd`, `shaders/mountain_tex.gdshader`): 256 px pixel texture, saturation pulled to 0.72 (the painted texture was electric blue), haze
starts at 1100 m, at most 0.50 in clear weather (was 0.58), the haze colour leans less toward blue; a storm still pulls the range in. The shader does the haze itself (fog
disabled) so it is not applied twice. The old Blender sectors remain as the fallback when the Meshy file is absent, with their own vertex-colour shader.

## First-person tools

The axe: pixel texture 256, matte steel and wood, no glow (the extra glow I had added is removed). The axe is shown on its own, with no arms or gloves (`assets/tools/TOOL_axe.glb`: the sleeves, gloves and hands of the old `TOOL_axe_arms.glb` were cut out of the mesh).

## Performance (RX 550 at 1080p, same probe as before)

35 to 60 fps in every place measured (cabin yard 35, forest 39, town 56 to 60, truck 36), after extending the real-model range from 60 m to 78 m (this cost about 6 to 8 fps in the
forest; the pixel textures themselves cost nothing).

## Known limits

- Sunlit snow still brightens strongly under ACES; the texture reads best in partial shade and at an angle.
- Night and storm ambient were not changed: night is deep blue by design.
- Distant forest on the Meshy foothills is only the valley-floor band; the old slope forest belonged to the replaced sectors and is not drawn.
- Trees in the shade of other trees can show faint banding from the 110 m shadow map at the edges.

## Build size note

The Meshy textures arrive at 1024 px or more but are used at 64 to 256 px, so their `.import` files carry `process/size_limit=256` (this cut the playtest zip from 103 MB to 58 MB,
under GitHub's 100 MB file limit). The `.import` files are git-ignored, so after a fresh checkout set that option again (Import dock, Max Size 256) for `assets/furniture`,
`assets/forest_floor`, `assets/tools`, `assets/mountains/MTN_meshy_range_0.png` and `assets/world/TREE_meshy_pine_0.png` before building a release.

## Art Direction Polish V4

Goal: cozy, semi-realistic low-poly with pixel textures and natural colours; materials corrected one by one (no global darkening).

- Snow: `T_snow_pixel.png` regenerated with real contrast (mean ~0.77, tones from cool compacted to loose); terrain vertex snow 0.58, so lit snow lands near 215/255 instead of clipping; world-space triplanar at 0.09 (about 9 cm pixels). Ploughed banks (`_bank_mat`), the road-snow overlay, cabin roof snow and the painted-in snow on batched imported models (`StaticBatcher`, x0.74) use the same snow level.
- Pines: `Kit.grade` recolours the Meshy pine texture (green hue pulled to 0.36, half saturation, 0.74 value, snow x0.84); `_pine_palette` reads the graded texture so the far copies match.
- Mountains: `mountain_tex.gdshader` pushes exposed rock to slate (`rock_contrast`) and caps snow glare; foothill rock/snow colours separated. Haze: fog density 0.0007, `fog_cap` 0.2 (peaks) / 0.3 (foothills), `haze_max` 0.3 in clear weather (storms still go to 1.0).
- Shadows: `shadow_blur` 2.6 and `shadow_opacity` 0.72 (filter settings only, no extra cascades).
- Roads: `T_road_pixel.png` compacted snow (triplanar, world space), wandering edges, a feathered snowbank beyond the edge; the cabin driveway uses it. Clearing mechanics untouched.
- Clouds: long low lumpy banks with a flat grey-blue base, smaller than before.
- Cabin: one textured mesh per log wall (`Kit.log_wall(... textured)`, `T_log_weathered_pixel.png`), shingle roof (`T_shingle_pixel.png`) under pixel snow, stone plinth, ridge board, eave fascia, window lintels and muted-green shutters; windows glow 0.9 (amber 1.0, 0.64, 0.3), lamps 0.55-0.8. Collision, interior and the six upgrade stages are unchanged.
- Dry grass: shorter, duller straw, 7 blades per tuft, noise-driven clumping (fewer tufts, varied height).
- Axe: `Kit.grade_node(model, 0.78, 0.9)`.


## Final Environmental Art Polish V4.1

- Distant forests: `shaders/far_tree.gdshader` (vertex-coloured far pines read as sRGB) fades saturation, contrast and value toward a blue-grey with distance (exponential, strongest in the first few hundred metres); `_update_sky` feeds it the haze colour. No new fog.
- Mountains: `mountain_tex.gdshader` also treats steep faces as bare slate (`wup`), with a stronger rock mix and a darker slate; foothill rock starts at lower slopes.
- Cabin wood: `T_log_weathered_pixel.png` is now a 32 px warm-brown texture with long grain bands (clean, chunky); the cabin yard fence uses it (one merged mesh per fence run, grain along each board).
- Snow banks: road and street banks are subdivided finer with sideways and height wander (irregular faceted heaps); painted-in snow on batched imported models gets blocky tone patches and is brought to the ground-snow level; plain snow boxes sit at 0.6 so they no longer clip.
- Lighting: shadow opacity 0.62, ambient 0.6 to 0.54, sun 0.9 at noon.
- HUD notification wraps (`draw_multiline_string`) in a column of at most 58% of the screen width, with font size scaled to the window height.
- The cabin's yard lamp moved from (3.2, 11.3) to (-6.4, 8.6) so it no longer stands in front of the truck; it is only a visual prop.

## Ambiance filter (warm grade)

`scripts/warm_filter.gd` + `shaders/warm_filter.gdshader`: a full-screen canvas shader on a `CanvasLayer` at layer -1, so it grades the 3D view and the HUD and menus (drawn above) stay untouched.
It warms the shadows toward brown instead of blue, pushes highlights to cream-gold, adds a gentle S-curve, a soft halation around bright snow and sky, a warm vignette and a hint of grain.
One screen read plus one blurred read per pixel. `warmth` follows the clock (about 0.62 at midday, up to 1.0 at sunrise and sunset, 0.45 at night, 30% less in a storm). F9 toggles it.
Tweak the look with the uniforms at the top of the shader (`strength`, `saturation`, `contrast`, `halation`, `vignette`, `grain`, `shadow_tint`, `highlight_tint`).
