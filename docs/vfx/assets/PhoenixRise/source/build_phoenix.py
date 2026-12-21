import bpy, math, json, os
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
OUT=r'C:/Users/reute/Documents/Codex/2026-10-25/oka/outputs/phoenix-rise'
os.makedirs(OUT,exist_ok=True)
if not os.path.exists(OUT+'/scene-before.blend'):
    bpy.ops.wm.save_as_mainfile(filepath=OUT+'/scene-before.blend',copy=True)
collection=bpy.data.collections.new('PhoenixRise_Authored')
bpy.context.scene.collection.children.link(collection)
colors={'Orange':'FF7A1A','Gold':'FFE066','Red':'E8352B','White':'FFF6D8'}
mats={}
for name,h in colors.items():
    mat=bpy.data.materials.new('Phoenix_'+name)
    mat.diffuse_color=tuple(int(h[i:i+2],16)/255 for i in (0,2,4))+(1,)
    mat.use_nodes=True
    node=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    node.inputs['Base Color'].default_value=mat.diffuse_color
    mats[name]=mat
def mesh(name,verts,faces,color):
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces);data.update()
    obj=bpy.data.objects.new(name,data);collection.objects.link(obj)
    obj.data.materials.append(mats[color])
    return obj
def polygon(name,points,color,thickness=.12):
    verts=[tuple(p) for p in points]+[(x,y,z-thickness) for x,y,z in points]
    n=len(points)
    tris=tessellate_polygon([[Vector(p) for p in points]])
    idx=lambda p:p if isinstance(p,int) else min(range(n),key=lambda i:(Vector(points[i])-p).length)
    faces=[]
    for tri in tris:
        ids=[idx(p) for p in tri];faces.append(tuple(ids));faces.append(tuple(i+n for i in reversed(ids)))
    for i in range(n):faces.append((i,(i+1)%n,(i+1)%n+n,i+n))
    return mesh(name,verts,faces,color)
def tube(name,rings,color):
    verts=[];faces=[]
    for y,z,w,h in rings:
        for i in range(6):
            a=math.pi*2*i/6
            verts.append((math.cos(a)*w,y,z+math.sin(a)*h))
    for j in range(len(rings)-1):
        for i in range(6):faces.append((j*6+i,j*6+(i+1)%6,(j+1)*6+(i+1)%6,(j+1)*6+i))
    faces.extend([tuple(reversed(range(6))),tuple((len(rings)-1)*6+i for i in range(6))])
    return mesh(name,verts,faces,color)
tube('PhoenixBody',[(1,.1,.12,.13),(.4,.2,.49,.36),(-.25,.27,.57,.5),(-.7,.48,.32,.42),(-1.05,.85,.21,.32),(-1.38,1.05,.33,.28),(-1.66,1.02,.18,.16),(-2.0,.94,.02,.02)],'Orange')
tube('PhoenixBreast',[(.55,.35,.05,.04),(-.15,.42,.38,.35),(-.55,.62,.21,.28),(-.95,.92,.1,.16),(-1.38,1.19,.15,.07),(-1.92,1.00,.02,.02)],'Gold')
wing=[(.3,-.35,.42),(1.25,-.9,.7),(2.6,-1.15,.95),(4.95,-.75,1.15),(3.5,-.12,.8),(4.85,.55,.91),(3.25,.4,.58),(4.15,1.45,.55),(2.55,.88,.36),(2.83,2.08,.22),(1.65,1.14,.25),(.62,1.02,.2)]
for side,label in [(-1,'Left'),(1,'Right')]:
    points=[(side*x,y,z) for x,y,z in wing]
    polygon('PhoenixWing'+label,points,'Red')
    inner=[(side*(.35+(x-.35)*.86),y*.84,z+.12) for x,y,z in wing]
    polygon('PhoenixWing'+label+'Flame',inner,'Orange',.07)
    ridge=[(side*.4,-.45,.63),(side*1.4,-.84,.9),(side*3.95,-.8,1.25),(side*2.12,-.36,1.0),(side*.7,.05,.65)]
    polygon('PhoenixWing'+label+'Core',ridge,'Gold',.05)
tailverts=[];tailfaces=[]
for side in [-1,0,1]:
    points=[(side*.15,.6,.29),(side*.65,1.7,.2),(side*.85,2.65,.65),(side*.65,3.6-abs(side)*.2,1.05),(side*.35,3.0,.4),(side*.29,2.0,-.05),(side*.05,.8,.13)]
    obj=polygon('TailRibbonPart',points,'Red',.1)
    off=len(tailverts);tailverts.extend([tuple(v.co) for v in obj.data.vertices]);tailfaces.extend([tuple(off+i for i in p.vertices) for p in obj.data.polygons]);bpy.data.objects.remove(obj,do_unlink=True)
mesh('PhoenixTail',tailverts,tailfaces,'Red')
polygon('PhoenixTailCore',[(-.18,.6,.4),(.0,1.6,.3),(.32,2.4,.75),(0,3.75,1.35),(-.16,2.7,.65),(-.3,1.5,.2)],'Gold',.07)
polygon('PhoenixCrest',[(-.04,-1.35,1.2),(-.04,-.8,1.95),(-.04,-.87,1.4),(-.04,-.35,1.65),(-.04,-.65,1.1)],'Red',.08)
# Move the authored hero away from the existing character, without modifying that scene content.
for obj in collection.objects:obj.location.x=12
bpy.ops.object.select_all(action='DESELECT')
for obj in collection.objects:obj.select_set(True)
bpy.context.view_layer.objects.active=next(iter(collection.objects))
bpy.ops.export_scene.fbx(filepath=OUT+'/PhoenixRise.fbx',use_selection=True,object_types={'MESH'},axis_forward='-Z',axis_up='Y',apply_unit_scale=False,bake_anim=False)
# Local geometry is also kept as a portable source and import fallback.
geometry={o.name:{'vertices':[list(v.co) for v in o.data.vertices],'faces':[list(p.vertices) for p in o.data.polygons],'color':list(o.data.materials[0].diffuse_color[:3])} for o in collection.objects}
with open(OUT+'/phoenix-geometry.json','w') as f:json.dump(geometry,f)
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/PhoenixRise.blend',copy=True)
print(json.dumps({'objects':len(collection.objects),'triangles':sum(len(p.vertices)-2 for o in collection.objects for p in o.data.polygons),'fbx':OUT+'/PhoenixRise.fbx'}))
