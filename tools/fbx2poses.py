"""Convert armature-only binary FBX animations (R15 bones) into Roblox joint Transforms.

usage: python -I fbx2poses.py <fbx_dir> <manifest.json> <r15_rest.json> <out.luau> [--check]
Reads the FBX files as data only (no code from them is executed).
"""
import json, math, os, struct, sys, zlib
import numpy as np

TICKS = 46186158000.0

# ---------------------------------------------------------------- binary FBX reader
def read_fbx(path):
    data = open(path, 'rb').read()
    assert data[:20] == b'Kaydara FBX Binary  ', 'not a binary FBX'
    version = struct.unpack_from('<I', data, 23)[0]
    wide = version >= 7500
    pos = 27

    def read_prop(p):
        t = chr(data[p]); p += 1
        if t == 'Y': return struct.unpack_from('<h', data, p)[0], p + 2
        if t == 'C': return bool(data[p]), p + 1
        if t == 'I': return struct.unpack_from('<i', data, p)[0], p + 4
        if t == 'F': return struct.unpack_from('<f', data, p)[0], p + 4
        if t == 'D': return struct.unpack_from('<d', data, p)[0], p + 8
        if t == 'L': return struct.unpack_from('<q', data, p)[0], p + 8
        if t in 'fdlib':
            n, enc, clen = struct.unpack_from('<III', data, p); p += 12
            raw = data[p:p + clen]; p += clen
            if enc == 1: raw = zlib.decompress(raw)
            fmt = {'f': 'f', 'd': 'd', 'l': 'q', 'i': 'i', 'b': 'b'}[t]
            return list(struct.unpack('<%d%s' % (n, fmt), raw[:n * struct.calcsize(fmt)])), p
        if t in 'SR':
            n = struct.unpack_from('<I', data, p)[0]; p += 4
            raw = data[p:p + n]; p += n
            return (raw.decode('utf-8', 'replace') if t == 'S' else raw), p
        raise ValueError('unknown property type ' + t)

    def read_node(p):
        if wide:
            end, nprops, plen = struct.unpack_from('<QQQ', data, p); p += 24
        else:
            end, nprops, plen = struct.unpack_from('<III', data, p); p += 12
        nlen = data[p]; p += 1
        if end == 0: return None, p
        name = data[p:p + nlen].decode(); p += nlen
        props = []
        for _ in range(nprops):
            v, p = read_prop(p); props.append(v)
        children = []
        while p < end:
            child, p2 = read_node(p)
            if child is None:
                p = p2; break
            children.append(child); p = p2
        return {'name': name, 'props': props, 'children': children}, end

    nodes = []
    while pos < len(data) - 13:
        node, pos = read_node(pos)
        if node is None: break
        nodes.append(node)
    return nodes

def child(node, name):
    for c in node['children']:
        if c['name'] == name: return c
    return None

def props70(node):
    out = {}
    p70 = child(node, 'Properties70')
    if p70:
        for p in p70['children']:
            out[p['props'][0]] = p['props'][4:]
    return out

# ---------------------------------------------------------------- math
def rot_xyz(deg):
    x, y, z = [math.radians(v) for v in deg]
    rx = np.array([[1, 0, 0], [0, math.cos(x), -math.sin(x)], [0, math.sin(x), math.cos(x)]])
    ry = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    rz = np.array([[math.cos(z), -math.sin(z), 0], [math.sin(z), math.cos(z), 0], [0, 0, 1]])
    return rz @ ry @ rx  # FBX eEulerXYZ: X applied first

def m4(r=None, t=None, s=None):
    m = np.eye(4)
    if r is not None: m[:3, :3] = r
    if s is not None: m[:3, :3] = m[:3, :3] @ np.diag(s)
    if t is not None: m[:3, 3] = t
    return m

def quat(r):
    w = math.sqrt(max(0.0, 1 + r[0, 0] + r[1, 1] + r[2, 2])) / 2
    x = math.sqrt(max(0.0, 1 + r[0, 0] - r[1, 1] - r[2, 2])) / 2
    y = math.sqrt(max(0.0, 1 - r[0, 0] + r[1, 1] - r[2, 2])) / 2
    z = math.sqrt(max(0.0, 1 - r[0, 0] - r[1, 1] + r[2, 2])) / 2
    x = math.copysign(x, r[2, 1] - r[1, 2]); y = math.copysign(y, r[0, 2] - r[2, 0]); z = math.copysign(z, r[1, 0] - r[0, 1])
    return x, y, z, w

def cf(arr):  # Roblox CFrame components (x y z r00..r22) -> 4x4
    m = np.eye(4); m[:3, 3] = arr[:3]; m[:3, :3] = np.array(arr[3:]).reshape(3, 3); return m

# ---------------------------------------------------------------- FBX scene -> bone globals over time
class Scene:
    def __init__(self, path):
        nodes = read_fbx(path)
        objects = next(n for n in nodes if n['name'] == 'Objects')
        conns = next(n for n in nodes if n['name'] == 'Connections')
        self.models, curvenodes, curves = {}, {}, {}
        for o in objects['children']:
            oid = o['props'][0]
            if o['name'] == 'Model':
                self.models[oid] = {'name': o['props'][1].split('\x00')[0], 'p': props70(o), 'parent': None, 'anim': {}}
            elif o['name'] == 'AnimationCurveNode':
                curvenodes[oid] = {'name': o['props'][1].split('\x00')[0], 'defaults': props70(o), 'curves': {}}
            elif o['name'] == 'AnimationCurve':
                times = [t / TICKS for t in child(o, 'KeyTime')['props'][0]]
                values = child(o, 'KeyValueFloat')['props'][0]
                curves[oid] = (np.array(times), np.array(values))
        for c in conns['children']:
            kind, src, dst = c['props'][0], c['props'][1], c['props'][2]
            if kind == 'OO' and src in self.models and dst in self.models:
                self.models[src]['parent'] = dst
            elif kind == 'OP' and src in curves and dst in curvenodes:
                curvenodes[dst]['curves'][c['props'][3]] = curves[src]
            elif kind == 'OP' and src in curvenodes and dst in self.models:
                self.models[dst]['anim'][c['props'][3]] = curvenodes[src]
        self.byname = {m['name']: mid for mid, m in self.models.items()}
        self.duration = 0.0
        for c in curves.values():
            self.duration = max(self.duration, float(c[0][-1]))

    def channel(self, model, prop, t):
        base = list(model['p'].get(prop, [0.0, 0.0, 0.0] if prop != 'Lcl Scaling' else [1.0, 1.0, 1.0]))
        node = model['anim'].get(prop)
        if node is None or t is None: return base
        out = []
        for i, axis in enumerate('XYZ'):
            curve = node['curves'].get('d|' + axis)
            if curve is None:
                out.append(base[i])
            else:
                out.append(float(np.interp(t, curve[0], curve[1])))
        return out

    def local(self, model, t):
        p = model['p']
        T = self.channel(model, 'Lcl Translation', t)
        R = self.channel(model, 'Lcl Rotation', t)
        S = self.channel(model, 'Lcl Scaling', t)
        pre = p.get('PreRotation', [0, 0, 0]); post = p.get('PostRotation', [0, 0, 0])
        roff = p.get('RotationOffset', [0, 0, 0]); rp = p.get('RotationPivot', [0, 0, 0])
        soff = p.get('ScalingOffset', [0, 0, 0]); sp = p.get('ScalingPivot', [0, 0, 0])
        m = m4(t=T) @ m4(t=roff) @ m4(t=rp) @ m4(r=rot_xyz(pre)) @ m4(r=rot_xyz(R)) @ np.linalg.inv(m4(r=rot_xyz(post))) @ np.linalg.inv(m4(t=rp))
        m = m @ m4(t=soff) @ m4(t=sp) @ m4(s=S) @ np.linalg.inv(m4(t=sp))
        return m

    def globals(self, t):
        cache = {}
        def g(mid):
            if mid in cache: return cache[mid]
            model = self.models[mid]
            parent = model['parent']
            mat = self.local(model, t)
            if parent is not None: mat = g(parent) @ mat
            cache[mid] = mat
            return mat
        return {self.models[mid]['name']: g(mid) for mid in self.models}

# ---------------------------------------------------------------- calibration against the R15 rig
def calibrate(scene, rest):
    G = scene.globals(None)  # rest pose (static Lcl values)
    def origin(name): return G[name][:3, 3]
    up_f = origin('Head') - origin('LowerTorso')
    left_f = origin('LeftUpperArm') - origin('RightUpperArm')
    J = rest['joints']; P = rest['parts']
    def jpos(name):
        j = J[name]; return cf(P[j['p0']] + [1, 0, 0, 0, 1, 0, 0, 0, 1]) @ cf(j['c0'])
    up_r = jpos('Neck')[:3, 3] - jpos('Root')[:3, 3]
    left_r = jpos('LeftShoulder')[:3, 3] - jpos('RightShoulder')[:3, 3]
    def basis(u, l):
        u = u / np.linalg.norm(u); l = l - u * np.dot(l, u); l = l / np.linalg.norm(l)
        return np.column_stack([u, l, np.cross(u, l)])
    A = basis(up_r, left_r) @ basis(up_f, left_f).T
    s = np.linalg.norm(up_r) / np.linalg.norm(up_f)
    # report how well the FBX rest skeleton matches the R15 joints after mapping
    errs = []
    joint_child = {j['p1']: n for n, j in J.items()}
    base_f = origin('LowerTorso'); base_r = jpos('Root')[:3, 3]
    for part, jname in joint_child.items():
        if part in scene.byname:
            pf = A @ (origin(part) - base_f) * s + base_r
            errs.append((float(np.linalg.norm(pf - jpos(jname)[:3, 3])), part))
    rot_errs = []
    for part in joint_child:
        if part in scene.byname:
            # rest bone orientations don't have to match parts; they cancel out in deltas
            pass
    return A, s, G, sorted(errs, reverse=True)

def convert(path, rest, fps):
    scene = Scene(path)
    A, s, G0, errs = calibrate(scene, rest)
    J = rest['joints']; P = rest['parts']
    rest_parts = {n: cf(v + [1, 0, 0, 0, 1, 0, 0, 0, 1]) for n, v in P.items()}
    # pivot: the FBX LowerTorso origin corresponds to the Roblox Root joint (hips)
    o_f = G0['LowerTorso'][:3, 3]
    o_r = (rest_parts['HumanoidRootPart'] @ cf(J['Root']['c0']))[:3, 3]
    duration = scene.duration
    n = max(1, round(duration * fps))
    frames = []
    for i in range(n + 1):
        t = min(duration, i / fps)
        G = scene.globals(t)
        world = dict(rest_parts)
        for part in P:
            if part in G and part in G0 and part != 'HumanoidRootPart':
                d = G[part] @ np.linalg.inv(G0[part])
                rot = A @ d[:3, :3] @ A.T
                D = np.eye(4); D[:3, :3] = rot
                D[:3, 3] = o_r - rot @ o_r + s * (A @ (d[:3, :3] @ o_f + d[:3, 3] - o_f))
                world[part] = D @ rest_parts[part]
        joints = {}
        for name, j in J.items():
            tr = np.linalg.inv(cf(j['c0'])) @ np.linalg.inv(world[j['p0']]) @ world[j['p1']] @ cf(j['c1'])
            joints[name] = tr
        frames.append((t, joints))
    return duration, frames, errs, s

def fmt(x): return ('%.4f' % x).rstrip('0').rstrip('.').replace('-0', '-0') if abs(x) > 5e-5 else '0'

def main():
    fbx_dir, manifest_path, rest_path, out_path = sys.argv[1:5]
    check = '--check' in sys.argv
    rest = json.load(open(rest_path))
    manifest = json.load(open(manifest_path))
    items = manifest if isinstance(manifest, list) else manifest.get('animations', manifest)
    lines = []
    for item in items:
        name = item['name']
        dur = float(item.get('duration_seconds', 1))
        fps = 60 if dur <= 1.0 else 20
        duration, frames, errs, s = convert(os.path.join(fbx_dir, name + '.fbx'), rest, fps)
        if check:
            print(name, 'dur %.3f' % duration, 'scale %.4f' % s, 'worst rest mismatch', ['%s %.3f' % (p, e) for e, p in errs[:3]])
            continue
        loop = str(item.get('loop', False)).lower() == 'true'
        body = []
        for t, joints in frames:
            js = []
            for jn, m in joints.items():
                q = quat(m[:3, :3]); p = m[:3, 3]
                if jn == 'Root' and np.linalg.norm(p) > 1e-3:
                    js.append('%s=P(%s,%s,%s,%s,%s,%s,%s)' % (jn, fmt(p[0]), fmt(p[1]), fmt(p[2]), fmt(q[0]), fmt(q[1]), fmt(q[2]), fmt(q[3])))
                else:
                    js.append('%s=Q(%s,%s,%s,%s)' % (jn, fmt(q[0]), fmt(q[1]), fmt(q[2]), fmt(q[3])))
            body.append('{T=%s,J={%s}}' % (fmt(t), ','.join(js)))
        impact = item.get('impact_seconds')
        lines.append('\t%s = { Length = %s, Loop = %s, Baked = true, Impact = %s, Frames = {\n\t\t%s,\n\t} },' % (
            name, fmt(duration), 'true' if loop else 'false', fmt(float(impact)) if impact not in (None, '', 'None') else 'nil', ',\n\t\t'.join(body)))
    if check: return
    header = ('--!strict\n-- GENERATED by fbx2poses.py from the 26 Blender FBX animations (Grow_a_Fruit_R15). Do not edit by hand:\n'
              '-- re-run the converter instead. Each pose is { T, J = { JointName = Transform } } baked at 60 fps\n'
              '-- (20 fps for clips over 1 s) and played by ClientModules.Poses (no Roblox asset uploads needed).\n\n'
              'local function Q(x: number, y: number, z: number, w: number): CFrame\n\treturn CFrame.new(0, 0, 0, x, y, z, w)\nend\n'
              'local function P(px: number, py: number, pz: number, x: number, y: number, z: number, w: number): CFrame\n\treturn CFrame.new(px, py, pz, x, y, z, w)\nend\n\n'
              'return {\n')
    open(out_path, 'w', encoding='utf-8').write(header + '\n'.join(lines) + '\n}\n')
    print('wrote', out_path, os.path.getsize(out_path), 'bytes')

main()
