import bpy, bmesh, sys, colorsys
## Deletes the bright red berry faces from a bush (the "picked" version).
src, dst = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
img=None
for o in bpy.context.scene.objects:
    if o.type=='MESH':
        for m in o.data.materials:
            for n in m.node_tree.nodes:
                if n.type=='TEX_IMAGE': img=n.image
W,H=img.size
px=list(img.pixels)
def sample(u,v):
    x=min(W-1,max(0,int(u*W))); y=min(H-1,max(0,int(v*H)))
    i=(y*W+x)*4
    return px[i],px[i+1],px[i+2]
def is_berry(c):
    h,s,v=colorsys.rgb_to_hsv(*c)
    return (h<0.025 or h>0.94) and s>0.6 and v>0.45
tot=0; dele=0
for o in bpy.context.scene.objects:
    if o.type!='MESH': continue
    bm=bmesh.new(); bm.from_mesh(o.data)
    uv=bm.loops.layers.uv.active
    kill=[]
    for f in bm.faces:
        tot+=1
        hits=sum(1 for l in f.loops if is_berry(sample(l[uv].uv.x,l[uv].uv.y)))
        u=sum(l[uv].uv.x for l in f.loops)/len(f.loops); v=sum(l[uv].uv.y for l in f.loops)/len(f.loops)
        if is_berry(sample(u,v)) and hits>=2: kill.append(f)
    dele+=len(kill)
    bmesh.ops.delete(bm,geom=kill,context='FACES')
    bm.to_mesh(o.data); bm.free()
print('BERRY',dele,'of',tot)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB')
