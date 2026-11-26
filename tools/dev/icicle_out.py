import bpy, bmesh, sys, colorsys
src, dst, frac = sys.argv[-3], sys.argv[-2], float(sys.argv[-1])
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
tot=0; dele=0
for o in bpy.context.scene.objects:
    if o.type!='MESH': continue
    bm=bmesh.new(); bm.from_mesh(o.data)
    uv=bm.loops.layers.uv.active
    zs=[v.co.z for v in bm.verts]
    lo,hi=min(zs),max(zs)
    cut=lo+(hi-lo)*frac
    kill=[]
    for f in bm.faces:
        tot+=1
        cz=sum(v.co.z for v in f.verts)/len(f.verts)
        if cz>cut: continue
        u=sum(l[uv].uv.x for l in f.loops)/len(f.loops)
        v=sum(l[uv].uv.y for l in f.loops)/len(f.loops)
        r,g,b=sample(u,v)
        h,s,vv=colorsys.rgb_to_hsv(r,g,b)
        if vv>0.62 and s<0.35:
            kill.append(f)
    dele+=len(kill)
    bmesh.ops.delete(bm,geom=kill,context='FACES')
    bm.to_mesh(o.data); bm.free()
print('ICE',dele,'of',tot)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB')
