import bpy, bmesh, sys, colorsys
src, dst, mode = sys.argv[-3], sys.argv[-2], sys.argv[-1]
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
def is_glass(c):
    r,g,b=c
    h,s,vv=colorsys.rgb_to_hsv(r,g,b)
    if mode=='amber':
        return vv>0.62 and s>0.35 and 0.04<h<0.17
    else: # blue/grey glass
        return 0.45<h<0.72 and s>0.12 and vv>0.35
tot=0; dele=0
for o in bpy.context.scene.objects:
    if o.type!='MESH': continue
    bm=bmesh.new(); bm.from_mesh(o.data)
    uv=bm.loops.layers.uv.active
    kill=[]
    for f in bm.faces:
        u=sum(l[uv].uv.x for l in f.loops)/len(f.loops)
        v=sum(l[uv].uv.y for l in f.loops)/len(f.loops)
        tot+=1
        if is_glass(sample(u,v)): kill.append(f)
    dele+=len(kill)
    bmesh.ops.delete(bm,geom=kill,context='FACES')
    bm.to_mesh(o.data); bm.free()
print('GLASS',dele,'of',tot)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB')
