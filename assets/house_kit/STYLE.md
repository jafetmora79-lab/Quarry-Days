# House kit style rules

Every piece in this folder comes from a generated image, so the style can drift from piece to piece. To keep one look:

- Run `python tools/normalise_kit_textures.py` after every batch. It pulls the wood pixels of each `HK_*_0.png` (and the `_Image_0.png` of the sliced walls) to one palette: hue about 20 degrees, mean saturation 0.62, slightly darker. Snow, stone, shutters and glass are left alone.
- Flat pieces (walls) are read by the 3D generator as the front of a room: slice the front 0.17 slab out in Blender (see the notes in the session history / `tools/`), and re-run the normaliser.
- Worn variants (old floor, boarded window, rough door) are allowed to be darker and greyer; they are the "before" stage of an upgrade.
- At placement `HouseKit.place` applies `Kit.pixelate_node(256)` and a light `Kit.grade_node`, so the in-game result is matte and pixel-crisp whatever the source.
