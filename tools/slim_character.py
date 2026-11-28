# Slims a Meshy rigged character for Timberline: keeps the mesh, skeleton and every animation, keeps only the colour texture (resized to
# SIZE, the flat matte pixel look the rest of the game uses), and drops the normal and metallic-roughness maps (4096 x 4096 each from Meshy).
# Run: blender -b -P tools/slim_character.py -- <in.glb> <out.glb> [size]
import bpy
import sys

args = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = args[0], args[1]
SIZE = int(args[2]) if len(args) > 2 else 1024

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):       ## the importer's bone-display sphere, not part of him
        bpy.data.objects.remove(o, do_unlink=True)

for m in bpy.data.materials:
    if not m.node_tree:
        continue
    nodes, links = m.node_tree.nodes, m.node_tree.links
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        continue
    colour = None
    for l in list(links):
        if l.to_node == bsdf and l.to_socket.name == "Base Color" and l.from_node.type == "TEX_IMAGE":
            colour = l.from_node
    # everything else feeding the shader (normal map, metallic-roughness and the nodes between) goes
    keep = {bsdf, colour} | {n for n in nodes if n.type == "OUTPUT_MATERIAL"}
    for n in list(nodes):
        if n not in keep:
            nodes.remove(n)
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 1.0              ## matte, like the rest of the world
    if colour is not None and colour.image is not None:
        img = colour.image
        w, h = img.size
        if max(w, h) > SIZE:
            img.scale(SIZE, int(h * SIZE / w))
        img.pack()
        colour.interpolation = "Closest"
for img in list(bpy.data.images):
    if img.users == 0:
        bpy.data.images.remove(img)

bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", export_animation_mode="ACTIONS", export_image_format="AUTO")
print("SLIM", [(i.name, tuple(i.size)) for i in bpy.data.images], "actions", [a.name for a in bpy.data.actions])
