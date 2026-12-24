"""A generated part's own outline (red) over the cleaned pictures it is painted from, front and left, to see where the
generator set a feature off its drawing (fit_gen_head.py's pins put that right; pins already set are not shown).
blender -b --factory-startup -P tools/part_overlay.py -- art/busts/gen/cast/<who>/gen_head.glb <same>.json <full out path prefix>
"""
import bpy,sys,json,os,numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
g,j,o=sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=g)
ob=[x for x in bpy.context.scene.objects if x.type=="MESH"][0]
me=ob.data; M=ob.matrix_world
t=BVHTree.FromPolygons([M@v.co for v in me.vertices],[p.vertices[:] for p in me.polygons])
vs=json.load(open(j))["views"]
R=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..")+"/"
for v in vs[:2]:
    im=bpy.data.images.load(R+v["img"]); w,h=im.size; px=np.array(im.pixels[:]).reshape(h,w,4)[::-1].copy()
    cam=Vector(v["cam"]); st=2; D=np.zeros((h//st,w//st))
    for r in range(h//st):
        for c in range(w//st):
            a=(c*st+1-v["c0"])/v["c1"]; z=(r*st+1-v["r0"])/v["r1"]
            p=Vector((a,0,z)) if v["axis"]==0 else Vector((0,a,z))
            hit=t.ray_cast(p+cam*2,-cam); D[r,c]=hit[3] if hit[0] else 3
    e=np.zeros_like(D,bool); e[1:]|=abs(np.diff(D,axis=0))>.006; e[:,1:]|=abs(np.diff(D,axis=1))>.006
    e=np.repeat(np.repeat(e,st,0),st,1); px=px[:e.shape[0],:e.shape[1]]; px[...,3]=1; px[e]=(1,0,0,1)
    out=bpy.data.images.new("o",px.shape[1],px.shape[0]); out.pixels=px[::-1].ravel(); out.filepath_raw=o+"_"+("front" if v["axis"]==0 else "left")+".png"; out.file_format="PNG"; out.save()
