# How the reference character model is built (and how we build ours)

Studied from a 3D reference of Cole (one 10,088-triangle mesh, 13k vertices, 1.9 m tall, 4096 px baked maps). Used for understanding only; nothing from it ships.

## What the reference does
- **One welded skin, not stacked boxes.** A single decimated triangle surface; median edge about 1.4 % of the height (2.6 cm). Triangles are spread over the whole body (densest across torso, hips and hands), not piled on the face.
- **Soft shapes with real relief.** 95 % of faces are smooth-shaded and only about 12 % face along an axis, so it is *not* a voxel look. The chunky read comes from large, softly bevelled planes (legs, torso, forearms) with a bevel of roughly 0.5-1 cm on every edge.
- **Details are modelled as raised or sunken shapes of 1-2 cm**, not painted on: brow ridge, eye sockets with pupil blocks, a nose block and cheek pads, a modelled jaw-and-beard mass, ears with a rim, a cap with a raised band and curved brim, collar flaps lying open on the chest, thick turned-back cuffs (a ring of cloth, not a texture), the bib as a thin raised plate with a framed pocket and a flap, straps as raised ribbons that run over the shoulder and down the back, brass buttons as little discs, knee patches, rolled trouser cuffs, boots with a toe box.
- **Hands are fists, not fingers.** A palm slab, a curled knuckle mass, a thumb wedge pointing forward and down. No separate finger sticks.
- **Proportions:** about 6 head-widths tall, head and cap 23-25 % of the height, shoulders over the sleeves about 2.6 head-widths, legs about 34 %, hands about 0.9 head-widths long, relaxed arms a few degrees out with the elbows slightly forward.
- **Texture:** an auto-unwrapped bake (hundreds of small islands, no pixel grid), colour + normal + metallic-roughness. The "pixel" feel is large flat colour blocks with little noise, plus the stepped hair and beard edges. We do not copy this: it is heavy and not hand-editable.

## What we do instead (tools/character_cole/cole.py)
1. **Lofted parts with rounded cross-sections** for every body part (head, torso, limbs, boots, cap), measured from the reference sheet in head-width units.
2. **Modelled relief parts layered on top**: bib, pocket, straps, buttons, collar, cuffs, patches, brows, nose, cheeks, ears, beard shell, fists with a thumb. Each is its own small loft or softly bevelled prism.
3. **A planar-projected pixel palette** (512 px or smaller, nearest filtered) per material, plus one 64x48 face atlas.
4. **A comparison tool** (compare.py) that renders at the sheet's scale and overlays silhouettes, so every correction is judged against the reference, not by eye alone.
5. For game use the model is rigid-skinned onto the shared humanoid bone set (same names and hierarchy as the existing cast), so VeilRig drives it.

## To do for other characters
Make cole.py data-driven (a spec per character: proportions, outfit pieces, face, hair, gear), like tools/character_cast/cast_specs.py, so a new person is a spec plus a reference sheet.
