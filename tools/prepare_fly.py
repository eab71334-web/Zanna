"""Turns the Sketchfab fly (CC BY 4.0, Lukas Hahn Graphics) into a light, jointed game model.

usage: python3 -I prepare_fly.py <source fly.glb> <out.glb>
Light mesh (vertex clustering), six separate legs, two wings, and a proboscis made by
stretching the model's own mouth.
"""
import io, json, struct, sys
import numpy as np
from PIL import Image

raw = open(sys.argv[1], 'rb').read()
jl = struct.unpack('<I', raw[12:16])[0]
J = json.loads(raw[20:20 + jl])
BIN = raw[28 + jl:]
TYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
COMP = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def acc(i):
    a = J['accessors'][i]
    v = J['bufferViews'][a['bufferView']]
    off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    dt = np.dtype(TYPES[a['componentType']])
    n = COMP[a['type']]
    stride = v.get('byteStride') or dt.itemsize * n
    idx = off + np.arange(a['count'])[:, None] * stride + np.arange(n * dt.itemsize)[None, :]
    return np.frombuffer(BIN, np.uint8)[idx].reshape(-1).view(dt).reshape(a['count'], n)


def local(node):
    if 'matrix' in node:
        return np.array(node['matrix']).reshape(4, 4).T
    x, y, z, w = node.get('rotation', [0, 0, 0, 1])
    R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4)
    M[:3, :3] = R * np.array(node.get('scale', [1, 1, 1]))
    M[:3, 3] = node.get('translation', [0, 0, 0])
    return M


parts = {}          # top node name -> list of (mesh index, P, UV, tris, material)


def walk(i, M, top):
    node = J['nodes'][i]
    M = M @ local(node)
    if top is None and i in J['nodes'][2]['children']:
        top = node['name']
    if 'mesh' in node and top and not top.startswith('Hair'):
        for p in J['meshes'][node['mesh']]['primitives']:
            P = acc(p['attributes']['POSITION']).astype(float) @ M[:3, :3].T + M[:3, 3]
            uv = p['attributes'].get('TEXCOORD_0')
            UV = acc(uv).astype(float) if uv is not None else np.zeros((len(P), 2))
            tri = acc(p['indices']).reshape(-1, 3).astype(np.int64) if 'indices' in p else np.arange(len(P)).reshape(-1, 3)
            parts.setdefault(top, []).append((node['mesh'], P, UV, tri, p['material']))
    for c in node.get('children', []):
        walk(c, M, top)


walk(0, np.eye(4), None)


def merge(items):
    out = {}
    for _, P, UV, tri, mat in items:
        o = out.setdefault(mat, [[], [], [], 0])
        o[0].append(P)
        o[1].append(UV)
        o[2].append(tri + o[3])
        o[3] += len(P)
    return {m: (np.vstack(o[0]), np.vstack(o[1]), np.vstack(o[2])) for m, o in out.items()}


def cluster(P, UV, tri, cell):
    key = np.concatenate([np.round(P / cell), np.round(UV * 24)], axis=1).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    t = inv[tri]
    good = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
    t = t[good]
    _, keep = np.unique(np.sort(t, axis=1), axis=0, return_index=True)
    t = t[keep]
    used = np.unique(t)
    remap = np.full(len(first), -1)
    remap[used] = np.arange(len(used))
    return P[first][used], UV[first][used], remap[t]


def components(P, tri):
    _, weld = np.unique(np.round(P, 1), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    parent = np.arange(weld.max() + 1)

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    for a, b, c in weld[tri]:
        ra, rb, rc = find(a), find(b), find(c)
        parent[rb] = ra
        parent[find(rc)] = ra
    roots = np.array([find(x) for x in range(len(parent))])
    return roots[weld]


# ---- legs: split the three segment meshes into six legs ----
legs = {}
for segment in ['UP', 'Mid_', 'Low']:
    for mat, (P, UV, tri) in merge(parts[segment]).items():
        comp = components(P, tri)
        ids = np.unique(comp)
        for side, name in [(1, 'L'), (-1, 'R')]:
            # pieces of this side ordered front to back (the model faces +Z)
            mine = [c for c in ids if np.sign(P[comp == c, 0].mean()) == side]
            z = np.array([P[comp == c, 2].mean() for c in mine])
            centres = np.array([z.max(), np.median(z), z.min()])
            for _ in range(20):
                group = np.abs(z[:, None] - centres[None, :]).argmin(1)
                centres = np.array([z[group == k].mean() if (group == k).any() else centres[k] for k in range(3)])
            order = np.argsort(-centres)
            for rank, k in enumerate(order):
                chosen = np.isin(comp, [c for c, g in zip(mine, group) if g == k])
                t = tri[chosen[tri].all(1)]
                legs.setdefault('leg_%s%d' % (name, rank), []).append((segment, mat, P, UV, t))
            print(segment, name, 'pieces', len(mine), 'z', np.sort(centres)[::-1].round())

nodes = []          # (name, pivot, {mat: (P, UV, tri)})
for name, items in sorted(legs.items()):
    by_mat = {}
    for segment, mat, P, UV, t in items:
        used = np.unique(t)
        remap = np.full(len(P), -1)
        remap[used] = np.arange(len(used))
        by_mat.setdefault(mat, []).append((None, P[used], UV[used], remap[t], mat))
    geo = {m: merge(v)[m] for m, v in by_mat.items()}
    hip_points = np.vstack([P[np.unique(t)] for s, m, P, UV, t in items if s == 'UP'])
    inner = hip_points[np.argsort(np.abs(hip_points[:, 0]))[:max(len(hip_points) // 10, 3)]]
    geo = {m: cluster(*g, cell=1.6) for m, g in geo.items()}
    nodes.append((name, inner.mean(0), geo))

# ---- body, head, eyes, antennae ----
body = {}
for top, cell in [('Bodz', 11.0), ('Head', 6.0), ('Symmetrie', 1.0), ('Symmetrie_5', 2.2)]:
    for mat, g in merge(parts[top]).items():
        body.setdefault(mat, []).append((None,) + cluster(*g, cell=cell) + (mat,))
nodes.append(('body', np.zeros(3), {m: merge(v)[m] for m, v in body.items()}))

# ---- wings: one thin layer per side is enough ----
wing_items = [p for p in parts['WINGS'] if p[0] == 12]
for mat, (P, UV, tri) in merge(wing_items).items():
    for side, name in [(1, 'wing_L'), (-1, 'wing_R')]:
        t = tri[(P[tri][:, :, 0] * side > 0).all(1)]
        g = cluster(P, UV, t, 3.0)
        root = g[0][np.argsort(np.abs(g[0][:, 0]))[:20]].mean(0)
        nodes.append((name, root, {mat: g}))

# ---- proboscis: the model's own mouth lobe, drawn out into a feeding tube ----
mouth = merge(parts['Head'])
for mat, (P, UV, tri) in mouth.items():
    region = (P[:, 1] < -38) & (P[:, 2] > 8) & (np.abs(P[:, 0]) < 62)
    t = tri[region[tri].all(1)]
    P2, UV2, t2 = cluster(P, UV, t, 3.0)
    top_y, bottom_y = -38.0, P2[:, 1].min()
    zc = np.median(P2[:, 2])
    k = np.clip((top_y - P2[:, 1]) / (top_y - bottom_y), 0, 1)
    flare = np.where(k > 0.8, 1.0 + (k - 0.8) * 4.0, 1.0)
    width = (0.55 - 0.35 * np.clip(k * 2.5, 0, 1)) * flare
    out = P2.copy()
    out[:, 0] = P2[:, 0] * width
    out[:, 2] = zc + (P2[:, 2] - zc) * width + k * 30.0
    out[:, 1] = top_y - k * 175.0
    nodes.append(('proboscis', np.array([0.0, top_y, zc]), {mat: (out, UV2, t2)}))

# ---- write GLB: face -Z, body length 1 unit ----
all_points = np.vstack([g[0] for n, p, geo in nodes if n != 'proboscis' for g in geo.values()])
body_points = np.vstack([g[0] for n, p, geo in nodes if n == 'body' for g in geo.values()])
centre = (body_points.min(0) + body_points.max(0)) / 2
scale = 1.0 / (body_points.max(0) - body_points.min(0))[2]


def to_game(P):
    q = (P - centre) * scale
    q[..., 0] *= -1
    q[..., 2] *= -1
    return q.astype(np.float32)


out = {'asset': {'version': '2.0', 'generator': 'zanna prepare_fly', 'extras': J['asset']['extras']},
       'scene': 0, 'scenes': [{'nodes': []}], 'nodes': [], 'meshes': [], 'materials': [], 'accessors': [],
       'bufferViews': [], 'images': [], 'textures': [], 'samplers': [{}]}
blob = bytearray()


def view(data, target=None):
    while len(blob) % 4:
        blob.append(0)
    v = {'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(data)}
    if target:
        v['target'] = target
    blob.extend(data)
    out['bufferViews'].append(v)
    return len(out['bufferViews']) - 1


def add(array, ctype, kind, target, bounds=False):
    a = {'bufferView': view(array.tobytes(), target), 'componentType': ctype, 'count': len(array), 'type': kind}
    if bounds:
        a['min'] = array.min(0).tolist()
        a['max'] = array.max(0).tolist()
    out['accessors'].append(a)
    return len(out['accessors']) - 1


def texture(source_index, size):
    image = J['images'][J['textures'][source_index]['source']]
    v = J['bufferViews'][image['bufferView']]
    pic = Image.open(io.BytesIO(BIN[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']])).convert('RGB')
    pic.thumbnail((size, size))
    data = io.BytesIO()
    pic.save(data, 'JPEG', quality=88)
    out['images'].append({'bufferView': view(data.getvalue()), 'mimeType': 'image/jpeg'})
    out['textures'].append({'source': len(out['images']) - 1, 'sampler': 0})
    return {'index': len(out['textures']) - 1}


mat_map = {}


def material(i):
    if i in mat_map:
        return mat_map[i]
    src = J['materials'][i]
    pbr = src['pbrMetallicRoughness']
    m = {'name': src['name'], 'doubleSided': True,
         'pbrMetallicRoughness': {'metallicFactor': 0.0, 'roughnessFactor': 0.45}}
    colour = list(pbr.get('baseColorFactor', [1, 1, 1, 1]))
    if src.get('alphaMode') == 'BLEND':
        m['alphaMode'] = 'BLEND'
        colour = [0.8, 0.87, 0.95, 0.38]
    elif src['name'] == 'material':
        colour = [0.42, 0.36, 0.3, 1.0]       # the source tint is almost black
    if 'baseColorTexture' in pbr and src.get('alphaMode') != 'BLEND':
        m['pbrMetallicRoughness']['baseColorTexture'] = texture(pbr['baseColorTexture']['index'], 512)
    m['pbrMetallicRoughness']['baseColorFactor'] = colour
    out['materials'].append(m)
    mat_map[i] = len(out['materials']) - 1
    return mat_map[i]


total = 0
for name, pivot, geo in nodes:
    origin = to_game(pivot[None, :])[0]
    prims = []
    for mat, (P, UV, tri) in geo.items():
        V = to_game(P) - origin
        normal = np.zeros_like(V)
        face = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
        for k in range(3):
            np.add.at(normal, tri[:, k], face)
        normal /= np.linalg.norm(normal, axis=1)[:, None] + 1e-12
        total += len(tri)
        prims.append({'attributes': {'POSITION': add(V, 5126, 'VEC3', 34962, True),
                                     'NORMAL': add(normal.astype(np.float32), 5126, 'VEC3', 34962),
                                     'TEXCOORD_0': add(UV.astype(np.float32), 5126, 'VEC2', 34962)},
                      'indices': add(tri.astype(np.uint32).reshape(-1, 1), 5125, 'SCALAR', 34963),
                      'material': material(mat)})
    out['meshes'].append({'name': name, 'primitives': prims})
    out['nodes'].append({'name': name, 'mesh': len(out['meshes']) - 1, 'translation': origin.tolist()})
    out['scenes'][0]['nodes'].append(len(out['nodes']) - 1)
    print(name, 'pivot', origin.round(3), 'tris', sum(len(g[2]) for g in geo.values()))

while len(blob) % 4:
    blob.append(0)
out['buffers'] = [{'byteLength': len(blob)}]
text = json.dumps(out).encode()
text += b' ' * (-len(text) % 4)
with open(sys.argv[2], 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(text) + len(blob)))
    f.write(struct.pack('<II', len(text), 0x4E4F534A) + text)
    f.write(struct.pack('<II', len(blob), 0x004E4942) + bytes(blob))
print('triangles', total, 'bytes', 28 + len(text) + len(blob))
