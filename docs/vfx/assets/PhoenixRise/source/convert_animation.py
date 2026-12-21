import sys, pathlib
base=pathlib.Path(r'C:/Users/reute/OneDrive/Documents/Desktop/Grow a Fruit/tools/fbx2poses.py')
exec(base.read_text().rsplit('\nmain()',1)[0],globals())
# Blender writes the active pose into the animation FBX's static transforms.
# Calibrate against an explicit rest FBX, rather than subtracting the first fighting pose.
reference=Scene(r'C:/Users/reute/Documents/Codex/2026-10-25/oka/outputs/phoenix-rise/R15_Rest.fbx')
original_calibrate=calibrate
def calibrate(scene,rest):return original_calibrate(reference,rest)
original_convert=convert
def convert(path,rest,fps):
    duration,frames,errs,scale=original_convert(path,rest,fps)
    for t,joints in frames:
        if t>0.35:
            for name in ('Root','LeftHip','RightHip','LeftKnee','RightKnee','LeftAnkle','RightAnkle'):
                joints.pop(name,None)
    return duration,frames,errs,scale
main()
