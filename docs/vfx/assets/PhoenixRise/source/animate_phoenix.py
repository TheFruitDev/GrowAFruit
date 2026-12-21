import bpy,json,math,os
from mathutils import Matrix,Vector,Euler
OUT=r'C:/Users/reute/Documents/Codex/2026-10-25/oka/outputs/phoenix-rise'
rest=json.load(open(r'C:/Users/reute/OneDrive/Documents/Desktop/Grow a Fruit/tools/r15_rest.json'))
A=Matrix(((1,0,0),(0,0,-1),(0,1,0)))
def point(v):return A@Vector(v)
collection=bpy.data.collections.new('PhoenixRise_Animation')
bpy.context.scene.collection.children.link(collection)
arm=bpy.data.armatures.new('Phoenix_R15_Rest')
rig=bpy.data.objects.new('Phoenix_R15',arm);collection.objects.link(rig)
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode='EDIT')
bychild={j['p1']:(n,j) for n,j in rest['joints'].items()}
for name in rest['parts']:
    bone=arm.edit_bones.new(name)
    if name in bychild:
        _,j=bychild[name];pos=Vector(rest['parts'][j['p0']])+Vector(j['c0'][:3])
    else:pos=Vector(rest['parts'][name])
    bone.head=point(pos);bone.tail=bone.head+Vector((0,0,.3))
for name,(_,j) in bychild.items():arm.edit_bones[name].parent=arm.edit_bones[j['p0']]
bpy.ops.object.mode_set(mode='OBJECT')
# Lightweight, bone-parented R15 preview; the user's imported rig is preserved.
for name,position in rest['parts'].items():
    if name=='HumanoidRootPart':continue
    size=(1,1,1)
    if name=='UpperTorso':size=(2,1.6,1)
    elif name=='LowerTorso':size=(2,.4,1)
    elif name=='Head':size=(1.2,1.2,1.2)
    elif 'Hand' in name or 'Foot' in name:size=(1,.3,1)
    elif 'LowerLeg' in name:size=(1,1.19,1)
    elif 'UpperLeg' in name:size=(1,1.21,1)
    elif 'UpperArm' in name:size=(1,1.16,1)
    elif 'LowerArm' in name:size=(1,1.05,1)
    bpy.ops.mesh.primitive_cube_add(size=1,location=point(position))
    obj=bpy.context.object;obj.name='Preview_'+name;obj.dimensions=(size[0],size[2],size[1])
    world=obj.matrix_world.copy();obj.parent=rig;obj.parent_type='BONE';obj.parent_bone=name;obj.matrix_world=world
    for coll in list(obj.users_collection):coll.objects.unlink(obj)
    collection.objects.link(obj)
bpy.context.scene.render.fps=30
bpy.context.scene.frame_start=0;bpy.context.scene.frame_end=20
rig.animation_data_create();action=bpy.data.actions.new('Ember_PhoenixRise');rig.animation_data.action=action
neutral={'RightShoulder':(45,0,12),'LeftShoulder':(40,0,-12),'RightElbow':(85,0,0),'LeftElbow':(85,0,0)}
poses=[
(1,neutral,(0,0,0)),
(4,dict(neutral,Root=(8,0,0),Waist=(7,-25,0),RightShoulder=(25,-25,25),LeftShoulder=(30,35,-25),RightElbow=(125,0,0),LeftElbow=(115,0,0),RightHip=(20,0,0),LeftHip=(20,0,0),RightKnee=(-35,0,0),LeftKnee=(-35,0,0)),(0,-.25,0)),
(7,dict(neutral,Root=(10,0,0),Waist=(8,-38,0),RightShoulder=(30,-30,30),LeftShoulder=(35,42,-25),RightElbow=(130,0,0),LeftElbow=(125,0,0),RightHip=(30,0,0),LeftHip=(25,0,0),RightKnee=(-48,0,0),LeftKnee=(-40,0,0)),(0,-.4,.05)),
(10,dict(neutral,Root=(-28,0,0),Waist=(-10,16,0),Neck=(16,0,0),RightShoulder=(40,0,18),LeftShoulder=(40,0,-18),RightElbow=(10,0,0),LeftElbow=(10,0,0),RightHip=(55,0,0),LeftHip=(40,0,0),RightKnee=(-80,0,0),LeftKnee=(-65,0,0)),(0,-.6,-.1)),
(11,dict(neutral,Root=(-28,0,0),Waist=(-10,16,0),Neck=(16,0,0),RightShoulder=(40,0,18),LeftShoulder=(40,0,-18),RightElbow=(10,0,0),LeftElbow=(10,0,0),RightHip=(55,0,0),LeftHip=(40,0,0),RightKnee=(-80,0,0),LeftKnee=(-65,0,0)),(0,-.6,-.1)),
(14,dict(neutral,Waist=(-8,8,0),RightShoulder=(115,0,-12),LeftShoulder=(35,0,-25),RightElbow=(20,0,0),LeftElbow=(65,0,0)),(0,0,0)),
(18,dict(neutral,Waist=(0,0,0),RightShoulder=(75,0,15)),(0,0,0)),
(21,neutral,(0,0,0))]
for frame,joints,translation in poses:
    for name,pb in rig.pose.bones.items():
        pb.rotation_mode='QUATERNION'
        jname=bychild[name][0] if name in bychild else ''
        angles=joints.get(jname,(0,0,0))
        r=Euler(tuple(math.radians(v) for v in angles),'XYZ').to_matrix()
        basis=arm.bones[name].matrix_local.to_3x3()
        pb.rotation_quaternion=(basis.inverted()@A@r@A.inverted()@basis).to_quaternion()
        pb.location=(basis.inverted()@point(translation)) if name=='LowerTorso' else Vector((0,0,0))
        pb.keyframe_insert('rotation_quaternion',frame=frame-1);pb.keyframe_insert('location',frame=frame-1)
bpy.context.scene.frame_set(-1)
for pb in rig.pose.bones:pb.matrix_basis=Matrix.Identity(4)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.fbx(filepath=OUT+'/Ember_PhoenixRise.fbx',use_selection=True,object_types={'ARMATURE'},axis_forward='-Z',axis_up='Y',add_leaf_bones=False,bake_anim=True,bake_anim_use_all_actions=False,bake_anim_use_nla_strips=False,bake_anim_simplify_factor=0,apply_unit_scale=False)
json.dump([{'name':'Ember_PhoenixRise','duration_seconds':2/3,'impact_seconds':.3,'loop':False}],open(OUT+'/animation-manifest.json','w'))
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/PhoenixRise.blend',copy=True)
print('Created canonical R15 rig, custom action, preview and FBX; original Uthana rig untouched.')
