#!/usr/bin/env /usr/bin/python3
"""
Minimal zero-dependency (numpy only) binary glTF 2.0 (.glb) generator for hyperdetailed
articulated tactical FPS weapons, operator enemies, and realistic urban compound props.
Produces proper normals, UVs, PBR metallic/roughness materials, and named child nodes.
"""
import json
import math
import os
import struct
import numpy as np

OUT = "/home/antigravity/darshi-hub/mw4/godot_project/assets/models"
os.makedirs(OUT, exist_ok=True)


class MeshData:
    def __init__(self, material: str):
        self.material = material
        self.positions = []
        self.normals = []
        self.uvs = []
        self.indices = []

    def add_tri_list(self, verts, norms, uvs):
        base = len(self.positions)
        self.positions.extend(verts)
        self.normals.extend(norms)
        self.uvs.extend(uvs)
        for i in range(0, len(verts), 3):
            self.indices.extend([base + i, base + i + 1, base + i + 2])

    def add_quad(self, p0, p1, p2, p3, uv0=(0, 0), uv1=(1, 0), uv2=(1, 1), uv3=(0, 1), n=None):
        p0, p1, p2, p3 = map(lambda v: np.asarray(v, dtype=np.float32), (p0, p1, p2, p3))
        if n is None:
            e1 = p1 - p0
            e2 = p2 - p0
            nn = np.cross(e1, e2)
            ln = np.linalg.norm(nn)
            n = nn / ln if ln > 1e-8 else np.array([0, 1, 0], dtype=np.float32)
        else:
            n = np.asarray(n, dtype=np.float32)
            n = n / (np.linalg.norm(n) + 1e-8)
        base = len(self.positions)
        self.positions.extend([p0, p1, p2, p3])
        self.normals.extend([n, n, n, n])
        self.uvs.extend([uv0, uv1, uv2, uv3])
        self.indices.extend([base, base + 1, base + 2, base, base + 2, base + 3])

    def add_box(self, center, size, rot_xyz=(0.0, 0.0, 0.0), uv_scale=1.0, chamfer=0.0):
        cx, cy, cz = center
        sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        R = euler_matrix(*rot_xyz)
        c = np.array([cx, cy, cz], dtype=np.float32)

        # 6 faces outward CCW
        faces = [
            # +Z front
            ([(-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)], (0, 0, 1), (size[0], size[1])),
            # -Z back
            ([(sx, -sy, -sz), (-sx, -sy, -sz), (-sx, sy, -sz), (sx, sy, -sz)], (0, 0, -1), (size[0], size[1])),
            # +X right
            ([(sx, -sy, sz), (sx, -sy, -sz), (sx, sy, -sz), (sx, sy, sz)], (1, 0, 0), (size[2], size[1])),
            # -X left
            ([(-sx, -sy, -sz), (-sx, -sy, sz), (-sx, sy, sz), (-sx, sy, -sz)], (-1, 0, 0), (size[2], size[1])),
            # +Y top
            ([(-sx, sy, sz), (sx, sy, sz), (sx, sy, -sz), (-sx, sy, -sz)], (0, 1, 0), (size[0], size[2])),
            # -Y bottom
            ([(-sx, -sy, -sz), (sx, -sy, -sz), (sx, -sy, sz), (-sx, -sy, sz)], (0, -1, 0), (size[0], size[2])),
        ]
        for pts, n, (uw, uh) in faces:
            tp = [R @ np.array(p, dtype=np.float32) + c for p in pts]
            tn = R @ np.array(n, dtype=np.float32)
            self.add_quad(
                tp[0], tp[1], tp[2], tp[3],
                (0, 0), (uw * uv_scale, 0), (uw * uv_scale, uh * uv_scale), (0, uh * uv_scale),
                n=tn,
            )

    def add_cylinder(self, center, r_bottom, r_top, height, segs=16, axis="z", rot_xyz=(0, 0, 0), cap=True):
        c = np.array(center, dtype=np.float32)
        R_extra = euler_matrix(*rot_xyz)
        if axis == "z":
            R_ax = np.eye(3, dtype=np.float32)
        elif axis == "y":
            R_ax = euler_matrix(-math.pi / 2, 0, 0)
        elif axis == "x":
            R_ax = euler_matrix(0, math.pi / 2, 0)
        else:
            R_ax = np.eye(3, dtype=np.float32)
        R = R_extra @ R_ax
        hz = height * 0.5
        slope = (r_bottom - r_top) / max(height, 1e-5)
        for i in range(segs):
            a0 = 2.0 * math.pi * i / segs
            a1 = 2.0 * math.pi * (i + 1) / segs
            ca0, sa0 = math.cos(a0), math.sin(a0)
            ca1, sa1 = math.cos(a1), math.sin(a1)
            p0 = R @ np.array([ca0 * r_bottom, sa0 * r_bottom, -hz], dtype=np.float32) + c
            p1 = R @ np.array([ca1 * r_bottom, sa1 * r_bottom, -hz], dtype=np.float32) + c
            p2 = R @ np.array([ca1 * r_top, sa1 * r_top, hz], dtype=np.float32) + c
            p3 = R @ np.array([ca0 * r_top, sa0 * r_top, hz], dtype=np.float32) + c
            n0 = R @ normalize(np.array([ca0, sa0, slope], dtype=np.float32))
            n1 = R @ normalize(np.array([ca1, sa1, slope], dtype=np.float32))
            base = len(self.positions)
            u0, u1 = i / segs, (i + 1) / segs
            self.positions.extend([p0, p1, p2, p3])
            self.normals.extend([n0, n1, n1, n0])
            self.uvs.extend([(u0, 0), (u1, 0), (u1, 1), (u0, 1)])
            self.indices.extend([base, base + 1, base + 2, base, base + 2, base + 3])
            if cap:
                if r_top > 1e-5:
                    pt_c = R @ np.array([0, 0, hz], dtype=np.float32) + c
                    nt = R @ np.array([0, 0, 1], dtype=np.float32)
                    b = len(self.positions)
                    self.positions.extend([pt_c, p3, p2])
                    self.normals.extend([nt, nt, nt])
                    self.uvs.extend([(0.5, 0.5), (0.5 + 0.5 * ca0, 0.5 + 0.5 * sa0), (0.5 + 0.5 * ca1, 0.5 + 0.5 * sa1)])
                    self.indices.extend([b, b + 1, b + 2])
                if r_bottom > 1e-5:
                    pb_c = R @ np.array([0, 0, -hz], dtype=np.float32) + c
                    nb = R @ np.array([0, 0, -1], dtype=np.float32)
                    b = len(self.positions)
                    self.positions.extend([pb_c, p1, p0])
                    self.normals.extend([nb, nb, nb])
                    self.uvs.extend([(0.5, 0.5), (0.5 + 0.5 * ca1, 0.5 + 0.5 * sa1), (0.5 + 0.5 * ca0, 0.5 + 0.5 * sa0)])
                    self.indices.extend([b, b + 1, b + 2])

    def add_sphere(self, center, radii, segs=12, rings=8):
        cx, cy, cz = center
        rx, ry, rz = radii
        for r in range(rings):
            t0 = math.pi * r / rings
            t1 = math.pi * (r + 1) / rings
            for s in range(segs):
                p0_a = 2 * math.pi * s / segs
                p1_a = 2 * math.pi * (s + 1) / segs
                pts = []
                nrms = []
                uvs = []
                for th, ph in [(t0, p0_a), (t1, p0_a), (t1, p1_a), (t0, p1_a)]:
                    x = math.sin(th) * math.cos(ph)
                    y = math.cos(th)
                    z = math.sin(th) * math.sin(ph)
                    pts.append(np.array([cx + rx * x, cy + ry * y, cz + rz * z], dtype=np.float32))
                    nrms.append(normalize(np.array([x / max(rx, 1e-4), y / max(ry, 1e-4), z / max(rz, 1e-4)], dtype=np.float32)))
                    uvs.append((ph / (2 * math.pi), th / math.pi))
                b = len(self.positions)
                self.positions.extend(pts)
                self.normals.extend(nrms)
                self.uvs.extend(uvs)
                self.indices.extend([b, b + 1, b + 2, b, b + 2, b + 3])

    def add_profile_extrude_x(self, profile_yz, x_half, center=(0, 0, 0), uv_scale=1.0):
        """Extrudes a CCW 2D polygon [(y, z), ...] along local X from -x_half to +x_half."""
        cx, cy, cz = center
        n = len(profile_yz)
        # Side faces
        for i in range(n):
            y0, z0 = profile_yz[i]
            y1, z1 = profile_yz[(i + 1) % n]
            p0 = (cx - x_half, cy + y0, cz + z0)
            p1 = (cx + x_half, cy + y0, cz + z0)
            p2 = (cx + x_half, cy + y1, cz + z1)
            p3 = (cx - x_half, cy + y1, cz + z1)
            self.add_quad(p0, p1, p2, p3, (0, 0), (2 * x_half * uv_scale, 0), (2 * x_half * uv_scale, 0.3 * uv_scale), (0, 0.3 * uv_scale))
        # Caps (fan from centroid)
        yc = sum(p[0] for p in profile_yz) / n
        zc = sum(p[1] for p in profile_yz) / n
        for side, sign, nx in [(-x_half, -1, -1.0), (x_half, 1, 1.0)]:
            c_pt = np.array([cx + side, cy + yc, cz + zc], dtype=np.float32)
            nr = np.array([nx, 0, 0], dtype=np.float32)
            for i in range(n):
                y0, z0 = profile_yz[i]
                y1, z1 = profile_yz[(i + 1) % n]
                a = np.array([cx + side, cy + y0, cz + z0], dtype=np.float32)
                b_pt = np.array([cx + side, cy + y1, cz + z1], dtype=np.float32)
                idx = len(self.positions)
                if sign > 0:
                    self.positions.extend([c_pt, a, b_pt])
                else:
                    self.positions.extend([c_pt, b_pt, a])
                self.normals.extend([nr, nr, nr])
                self.uvs.extend([(0.5, 0.5), (y0 * uv_scale, z0 * uv_scale), (y1 * uv_scale, z1 * uv_scale)])
                self.indices.extend([idx, idx + 1, idx + 2])


def normalize(v):
    return v / (np.linalg.norm(v) + 1e-8)


def euler_matrix(rx, ry, rz):
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    Rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], dtype=np.float32)
    Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], dtype=np.float32)
    Rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], dtype=np.float32)
    return Rz @ Ry @ Rx


class GLBBuilder:
    def __init__(self):
        self.materials = []
        self.mat_idx = {}
        self.nodes = []
        self.meshes = []
        self.bin_chunks = []
        self.buffer_views = []
        self.accessors = []
        self.bin_offset = 0

    def add_material(self, name, base_color=(0.5, 0.5, 0.5, 1.0), metallic=0.0, roughness=0.7,
                     emissive=(0.0, 0.0, 0.0), alpha_mode=None, double_sided=False):
        if name in self.mat_idx:
            return self.mat_idx[name]
        mat = {
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": list(base_color),
                "metallicFactor": float(metallic),
                "roughnessFactor": float(roughness),
            },
        }
        if any(e > 0 for e in emissive):
            mat["emissiveFactor"] = list(emissive)
        if alpha_mode:
            mat["alphaMode"] = alpha_mode
        if double_sided:
            mat["doubleSided"] = True
        idx = len(self.materials)
        self.materials.append(mat)
        self.mat_idx[name] = idx
        return idx

    def _append_bytes(self, data: bytes, target: int = None):
        pad = (4 - (len(data) % 4)) % 4
        if pad:
            data = data + b"\x00" * pad
        bv = {
            "buffer": 0,
            "byteOffset": self.bin_offset,
            "byteLength": len(data) - pad,
        }
        if target is not None:
            bv["target"] = target
        bv_idx = len(self.buffer_views)
        self.buffer_views.append(bv)
        self.bin_chunks.append(data)
        self.bin_offset += len(data)
        return bv_idx

    def _add_mesh(self, mesh_list):
        primitives = []
        for md in mesh_list:
            if not md.indices:
                continue
            pos = np.asarray(md.positions, dtype=np.float32)
            nrm = np.asarray(md.normals, dtype=np.float32)
            uv = np.asarray(md.uvs, dtype=np.float32)
            idx = np.asarray(md.indices, dtype=np.uint32)

            bv_pos = self._append_bytes(pos.tobytes(), 34962)
            acc_pos = len(self.accessors)
            self.accessors.append({
                "bufferView": bv_pos, "componentType": 5126, "count": len(pos), "type": "VEC3",
                "min": pos.min(axis=0).tolist(), "max": pos.max(axis=0).tolist(),
            })

            bv_nrm = self._append_bytes(nrm.tobytes(), 34962)
            acc_nrm = len(self.accessors)
            self.accessors.append({
                "bufferView": bv_nrm, "componentType": 5126, "count": len(nrm), "type": "VEC3",
            })

            bv_uv = self._append_bytes(uv.tobytes(), 34962)
            acc_uv = len(self.accessors)
            self.accessors.append({
                "bufferView": bv_uv, "componentType": 5126, "count": len(uv), "type": "VEC2",
            })

            bv_idx = self._append_bytes(idx.tobytes(), 34963)
            acc_idx = len(self.accessors)
            self.accessors.append({
                "bufferView": bv_idx, "componentType": 5125, "count": len(idx), "type": "SCALAR",
            })

            primitives.append({
                "attributes": {"POSITION": acc_pos, "NORMAL": acc_nrm, "TEXCOORD_0": acc_uv},
                "indices": acc_idx,
                "material": self.mat_idx[md.material],
            })
        mesh_idx = len(self.meshes)
        self.meshes.append({"primitives": primitives})
        return mesh_idx

    def add_node(self, name, mesh_list=None, translation=(0, 0, 0), rotation=(0, 0, 0, 1), parent=None):
        node = {"name": name}
        if translation != (0, 0, 0):
            node["translation"] = [float(x) for x in translation]
        if rotation != (0, 0, 0, 1):
            node["rotation"] = [float(x) for x in rotation]
        if mesh_list:
            m = self._add_mesh(mesh_list)
            if self.meshes[m]["primitives"]:
                node["mesh"] = m
        idx = len(self.nodes)
        self.nodes.append(node)
        if parent is not None:
            self.nodes[parent].setdefault("children", []).append(idx)
        return idx

    def save(self, filename):
        roots = []
        children_set = set()
        for nd in self.nodes:
            for c in nd.get("children", []):
                children_set.add(c)
        for i in range(len(self.nodes)):
            if i not in children_set:
                roots.append(i)
        gltf = {
            "asset": {"version": "2.0", "generator": "mw4_bodycam_gen"},
            "scene": 0,
            "scenes": [{"nodes": roots}],
            "nodes": self.nodes,
            "meshes": self.meshes,
            "materials": self.materials,
            "accessors": self.accessors,
            "bufferViews": self.buffer_views,
            "buffers": [{"byteLength": self.bin_offset}],
        }
        jbytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        jpad = (4 - (len(jbytes) % 4)) % 4
        jbytes += b" " * jpad
        bbytes = b"".join(self.bin_chunks)
        total_len = 12 + 8 + len(jbytes) + 8 + len(bbytes)
        path = os.path.join(OUT, filename)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total_len))
            f.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
            f.write(jbytes)
            f.write(struct.pack("<II", len(bbytes), 0x004E4942))
            f.write(bbytes)
        print(f"Wrote {path} ({total_len // 1024} KB)")


def build_m4a1_sopmod():
    """High-detail M4A1 SOPMOD Block III pointing down -Z."""
    g = GLBBuilder()
    g.add_material("gunmetal", (0.11, 0.115, 0.125, 1.0), metallic=0.88, roughness=0.34)
    g.add_material("anodized_dark", (0.06, 0.065, 0.072, 1.0), metallic=0.78, roughness=0.40)
    g.add_material("fde_tan", (0.38, 0.32, 0.23, 1.0), metallic=0.18, roughness=0.58)
    g.add_material("polymer_blk", (0.08, 0.082, 0.086, 1.0), metallic=0.04, roughness=0.68)
    g.add_material("steel_chrome", (0.34, 0.35, 0.37, 1.0), metallic=0.95, roughness=0.22)
    g.add_material("suppressor", (0.14, 0.13, 0.115, 1.0), metallic=0.82, roughness=0.44)
    g.add_material("reticle_glass", (0.12, 0.20, 0.18, 0.22), metallic=0.1, roughness=0.06, alpha_mode="BLEND", double_sided=True)
    g.add_material("optic_dot", (1.0, 0.16, 0.08, 0.95), metallic=0.0, roughness=0.1, emissive=(1.0, 0.18, 0.08))
    g.add_material("laser_lens", (0.1, 1.0, 0.25, 1.0), metallic=0.1, roughness=0.1, emissive=(0.15, 1.0, 0.25))
    g.add_material("light_lens", (0.95, 0.92, 0.80, 1.0), metallic=0.1, roughness=0.1, emissive=(0.8, 0.78, 0.65))
    g.add_material("glove", (0.14, 0.135, 0.125, 1.0), metallic=0.0, roughness=0.86)
    g.add_material("sleeve", (0.20, 0.21, 0.18, 1.0), metallic=0.0, roughness=0.90)
    g.add_material("brass", (0.78, 0.62, 0.25, 1.0), metallic=0.95, roughness=0.26)

    root = g.add_node("M4A1Root")

    gm = MeshData("gunmetal")
    ad = MeshData("anodized_dark")
    tan = MeshData("fde_tan")
    poly = MeshData("polymer_blk")
    st = MeshData("steel_chrome")
    sup = MeshData("suppressor")
    glass = MeshData("reticle_glass")
    dot = MeshData("optic_dot")
    ll = MeshData("laser_lens")
    lt = MeshData("light_lens")
    glove = MeshData("glove")
    sleeve = MeshData("sleeve")

    # Upper receiver
    ad.add_box((0.0, 0.022, -0.02), (0.044, 0.046, 0.205))
    # Lower receiver
    gm.add_box((0.0, -0.012, 0.0), (0.042, 0.036, 0.175))
    # Flared magwell
    gm.add_box((0.0, -0.035, -0.055), (0.044, 0.032, 0.072))
    # Brass deflector + forward assist
    ad.add_box((0.026, 0.022, 0.032), (0.014, 0.022, 0.024))
    gm.add_cylinder((0.028, 0.018, 0.056), 0.008, 0.010, 0.032, segs=12, axis="z")
    # Dust cover hinge bar
    st.add_cylinder((0.024, 0.010, -0.015), 0.003, 0.003, 0.075, segs=8, axis="z")
    # Trigger guard & trigger
    ad.add_box((0.0, -0.044, 0.012), (0.012, 0.005, 0.052))
    ad.add_box((0.0, -0.033, 0.012), (0.005, 0.020, 0.008), rot_xyz=(0.25, 0, 0))
    # Charging handle latch
    ad.add_box((0.0, 0.046, 0.088), (0.036, 0.010, 0.016))
    # Ergonomic pistol grip (FDE tan)
    tan.add_box((0.0, -0.072, 0.068), (0.030, 0.098, 0.042), rot_xyz=(-0.34, 0, 0))
    poly.add_box((0.0, -0.072, 0.064), (0.032, 0.080, 0.030), rot_xyz=(-0.34, 0, 0))

    # Buffer tube + castle nut + B5 SOPMOD stock
    gm.add_cylinder((0.0, 0.020, 0.178), 0.017, 0.017, 0.19, segs=14, axis="z")
    ad.add_cylinder((0.0, 0.020, 0.092), 0.022, 0.022, 0.016, segs=12, axis="z")
    tan.add_box((0.0, 0.018, 0.255), (0.044, 0.052, 0.145))
    tan.add_box((0.0, -0.020, 0.268), (0.032, 0.064, 0.125), rot_xyz=(-0.08, 0, 0))
    poly.add_box((0.0, -0.005, 0.332), (0.044, 0.118, 0.016))

    # Free-float M-LOK / URG-I rail handguard (FDE anodized)
    tan.add_box((0.0, 0.022, -0.270), (0.046, 0.050, 0.295))
    # Barrel nut ring
    ad.add_cylinder((0.0, 0.022, -0.125), 0.026, 0.026, 0.028, segs=16, axis="z")
    # Dark vented slot insets along left/right/bottom handguard
    for i in range(6):
        zz = -0.165 - i * 0.040
        ad.add_box((0.0235, 0.022, zz), (0.003, 0.018, 0.026))
        ad.add_box((-0.0235, 0.022, zz), (0.003, 0.018, 0.026))
        ad.add_box((0.0, -0.0035, zz), (0.018, 0.003, 0.026))

    # Full-length Picatinny top rail teeth
    for i in range(38):
        zz = 0.070 - i * 0.0128
        ad.add_box((0.0, 0.049, zz), (0.024, 0.006, 0.0065))

    # Angled foregrip
    poly.add_box((0.0, -0.018, -0.275), (0.026, 0.032, 0.095), rot_xyz=(0.24, 0, 0))
    poly.add_box((0.0, -0.032, -0.312), (0.026, 0.042, 0.022), rot_xyz=(-0.18, 0, 0))

    # Free-float barrel + gas block + SureFire SOCOM RC2 suppressor
    gm.add_cylinder((0.0, 0.022, -0.455), 0.0095, 0.0095, 0.145, segs=14, axis="z")
    ad.add_box((0.0, 0.030, -0.395), (0.020, 0.026, 0.034))
    # Suppressor body (multi-step tactical FDE/black metal)
    sup.add_cylinder((0.0, 0.022, -0.575), 0.021, 0.021, 0.145, segs=18, axis="z")
    ad.add_cylinder((0.0, 0.022, -0.502), 0.0235, 0.022, 0.022, segs=18, axis="z")
    # Suppressor heat/weld rings
    for zz in [-0.525, -0.570, -0.618, -0.642]:
        ad.add_cylinder((0.0, 0.022, zz), 0.0218, 0.0218, 0.005, segs=18, axis="z")
    # Dark muzzle bore disk at front
    poly.add_cylinder((0.0, 0.022, -0.649), 0.0085, 0.0085, 0.003, segs=12, axis="z")

    # EOTech EXPS3 Holographic Sight (centered at x=0, y=0.075, z=-0.032)
    ad.add_box((0.0, 0.058, -0.032), (0.036, 0.014, 0.068))   # riser base
    ad.add_box((0.021, 0.056, -0.030), (0.010, 0.014, 0.024)) # QD clamp
    tan.add_box((0.0, 0.078, -0.018), (0.048, 0.040, 0.008))   # rear hood thick frame
    tan.add_box((0.022, 0.078, -0.042), (0.006, 0.040, 0.056)) # right hood wall
    tan.add_box((-0.022, 0.078, -0.042), (0.006, 0.040, 0.056))# left hood wall
    tan.add_box((0.0, 0.097, -0.042), (0.050, 0.006, 0.056))   # top hood roof
    # Inner dark bezel frame
    ad.add_box((0.018, 0.078, -0.040), (0.004, 0.034, 0.048))
    ad.add_box((-0.018, 0.078, -0.040), (0.004, 0.034, 0.048))
    ad.add_box((0.0, 0.093, -0.040), (0.040, 0.004, 0.048))
    # Rear hollow look — actually build open-frame rear instead of solid block:
    tan.positions.clear(); tan.normals.clear(); tan.uvs.clear(); tan.indices.clear()
    # Rebuild FDE parts cleanly without solid rear EOTech block!
    tan.add_box((0.0, -0.072, 0.068), (0.030, 0.098, 0.042), rot_xyz=(-0.34, 0, 0))
    tan.add_box((0.0, 0.018, 0.255), (0.044, 0.052, 0.145))
    tan.add_box((0.0, -0.020, 0.268), (0.032, 0.064, 0.125), rot_xyz=(-0.08, 0, 0))
    tan.add_box((0.0, 0.022, -0.270), (0.046, 0.050, 0.295))
    # Open-window EOTech protective shroud
    tan.add_box((0.023, 0.079, -0.038), (0.006, 0.042, 0.060))
    tan.add_box((-0.023, 0.079, -0.038), (0.006, 0.042, 0.060))
    tan.add_box((0.0, 0.099, -0.038), (0.052, 0.006, 0.060))
    tan.add_box((0.0, 0.066, -0.060), (0.042, 0.016, 0.020))  # front battery housing base
    # Glass window & crisp holographic red dot/ring
    glass.add_quad((-0.018, 0.066, -0.038), (0.018, 0.066, -0.038), (0.018, 0.094, -0.038), (-0.018, 0.094, -0.038), n=(0, 0, 1))
    # Emissive reticle center dot + 4 tick marks
    dot.add_box((0.0, 0.082, -0.037), (0.0018, 0.0018, 0.001))
    dot.add_box((0.0055, 0.082, -0.037), (0.0032, 0.0009, 0.001))
    dot.add_box((-0.0055, 0.082, -0.037), (0.0032, 0.0009, 0.001))
    dot.add_box((0.0, 0.0875, -0.037), (0.0009, 0.0032, 0.001))
    dot.add_box((0.0, 0.0765, -0.037), (0.0009, 0.0032, 0.001))

    # PEQ-15 tactical laser unit on top forward rail
    tan.add_box((0.0, 0.062, -0.345), (0.048, 0.026, 0.092))
    ad.add_cylinder((0.014, 0.062, -0.394), 0.006, 0.006, 0.010, segs=10, axis="z")
    ad.add_cylinder((-0.014, 0.062, -0.394), 0.007, 0.007, 0.010, segs=10, axis="z")
    ll.add_cylinder((0.014, 0.062, -0.399), 0.0042, 0.0042, 0.002, segs=10, axis="z")
    ad.add_cylinder((0.0, 0.077, -0.335), 0.008, 0.008, 0.006, segs=10, axis="y")

    # SureFire tactical flashlight on right handguard rail
    ad.add_cylinder((0.038, 0.024, -0.340), 0.012, 0.012, 0.115, segs=14, axis="z")
    ad.add_cylinder((0.038, 0.024, -0.402), 0.0155, 0.0145, 0.022, segs=14, axis="z")
    lt.add_cylinder((0.038, 0.024, -0.413), 0.0125, 0.0125, 0.002, segs=14, axis="z")

    # First-person gloved hands & tactical sleeves
    # Right hand on pistol grip
    glove.add_box((0.008, -0.062, 0.058), (0.048, 0.056, 0.054), rot_xyz=(-0.25, -0.1, 0))
    sleeve.add_cylinder((0.045, -0.115, 0.215), 0.042, 0.054, 0.30, segs=12, axis="z", rot_xyz=(0.24, -0.22, 0))
    # Left C-clamp support hand wrapping foregrip / handguard
    glove.add_box((-0.020, -0.005, -0.268), (0.042, 0.054, 0.068), rot_xyz=(0.1, 0.18, 0.28))
    glove.add_box((-0.012, 0.042, -0.268), (0.024, 0.022, 0.046), rot_xyz=(0, 0.25, 0.15)) # thumb over rail
    sleeve.add_cylinder((-0.115, -0.105, -0.075), 0.042, 0.056, 0.38, segs=12, axis="z", rot_xyz=(0.30, 0.56, 0))

    g.add_node("Body", [gm, ad, tan, poly, st, sup, glass, dot, ll, lt, glove, sleeve], parent=root)

    # Reciprocating bolt carrier node
    bolt = MeshData("steel_chrome")
    bolt.add_box((0.019, 0.022, -0.018), (0.008, 0.015, 0.054))
    g.add_node("Bolt", [bolt], parent=root)

    # Detachable curved 30rd PMAG magazine node
    mag = MeshData("fde_tan")
    mag_lip = MeshData("polymer_blk")
    mag.add_box((0.0, -0.078, -0.056), (0.026, 0.088, 0.056), rot_xyz=(0.14, 0, 0))
    mag.add_box((0.0, -0.134, -0.070), (0.026, 0.060, 0.056), rot_xyz=(0.30, 0, 0))
    mag_lip.add_box((0.0, -0.165, -0.079), (0.029, 0.010, 0.060), rot_xyz=(0.30, 0, 0))
    brass = MeshData("brass")
    brass.add_box((0.0, -0.032, -0.056), (0.010, 0.009, 0.040))
    g.add_node("Magazine", [mag, mag_lip, brass], parent=root)

    # Helper anchor empties
    g.add_node("MuzzlePoint", translation=(0.0, 0.022, -0.66), parent=root)
    g.add_node("EjectPoint", translation=(0.032, 0.024, -0.015), parent=root)
    g.add_node("LaserPoint", translation=(0.014, 0.062, -0.402), parent=root)
    g.add_node("LightPoint", translation=(0.038, 0.024, -0.420), parent=root)
    g.add_node("AdsAnchor", translation=(0.0, -0.082, 0.085), parent=root)

    g.save("m4a1_sopmod.glb")


def build_m17_pistol():
    """High-detail tactical SIG M17 / P320 sidearm pointing down -Z."""
    g = GLBBuilder()
    g.add_material("coyote", (0.46, 0.36, 0.24, 1.0), metallic=0.06, roughness=0.62)
    g.add_material("slide_metal", (0.12, 0.125, 0.135, 1.0), metallic=0.88, roughness=0.34)
    g.add_material("polymer_blk", (0.08, 0.08, 0.085, 1.0), metallic=0.04, roughness=0.66)
    g.add_material("optic_dot", (1.0, 0.14, 0.08, 1.0), metallic=0.0, roughness=0.1, emissive=(1.0, 0.15, 0.08))
    g.add_material("light_lens", (0.95, 0.92, 0.80, 1.0), metallic=0.1, roughness=0.1, emissive=(0.8, 0.78, 0.65))
    g.add_material("glove", (0.14, 0.135, 0.125, 1.0), metallic=0.0, roughness=0.86)
    g.add_material("sleeve", (0.20, 0.21, 0.18, 1.0), metallic=0.0, roughness=0.90)

    root = g.add_node("M17Root")
    coy = MeshData("coyote")
    poly = MeshData("polymer_blk")
    lt = MeshData("light_lens")
    glove = MeshData("glove")
    sleeve = MeshData("sleeve")

    # Grip frame
    coy.add_box((0.0, 0.0, -0.045), (0.029, 0.022, 0.165))  # dust cover / rail frame
    coy.add_box((0.0, -0.060, 0.018), (0.030, 0.112, 0.046), rot_xyz=(-0.26, 0, 0))
    coy.add_box((0.0, -0.028, -0.040), (0.014, 0.006, 0.056)) # trigger guard bottom
    poly.add_box((0.0, -0.016, -0.025), (0.006, 0.020, 0.008), rot_xyz=(0.22, 0, 0))
    # Compact weapon light (Streamlight TLR-7)
    poly.add_cylinder((0.0, -0.020, -0.095), 0.013, 0.013, 0.064, segs=12, axis="z")
    lt.add_cylinder((0.0, -0.020, -0.128), 0.010, 0.010, 0.002, segs=12, axis="z")
    # Two-handed tactical grip
    glove.add_box((0.006, -0.058, 0.026), (0.046, 0.060, 0.056), rot_xyz=(-0.20, 0, 0))
    glove.add_box((-0.014, -0.052, 0.002), (0.032, 0.052, 0.054), rot_xyz=(-0.15, 0.2, 0))
    sleeve.add_cylinder((0.038, -0.115, 0.19), 0.040, 0.050, 0.30, segs=12, axis="z", rot_xyz=(0.26, -0.18, 0))
    sleeve.add_cylinder((-0.052, -0.118, 0.18), 0.038, 0.048, 0.29, segs=12, axis="z", rot_xyz=(0.28, 0.26, 0))
    g.add_node("Frame", [coy, poly, lt, glove, sleeve], parent=root)

    # Reciprocating Slide + Micro Red Dot
    sl = MeshData("slide_metal")
    dot = MeshData("optic_dot")
    sl.add_box((0.0, 0.022, -0.048), (0.028, 0.030, 0.178))
    sl.add_cylinder((0.0, 0.022, -0.145), 0.0075, 0.0075, 0.022, segs=12, axis="z") # threaded barrel tip
    # RMR optic hood
    sl.add_box((0.012, 0.044, -0.004), (0.004, 0.018, 0.036))
    sl.add_box((-0.012, 0.044, -0.004), (0.004, 0.018, 0.036))
    sl.add_box((0.0, 0.052, -0.004), (0.028, 0.004, 0.036))
    dot.add_box((0.0, 0.044, -0.005), (0.0020, 0.0020, 0.001))
    # Front iron sight dot
    dot.add_box((0.0, 0.040, -0.128), (0.003, 0.005, 0.004))
    g.add_node("Slide", [sl, dot], parent=root)

    mag = MeshData("polymer_blk")
    mag.add_box((0.0, -0.072, 0.020), (0.022, 0.095, 0.034), rot_xyz=(-0.26, 0, 0))
    mag.add_box((0.0, -0.118, 0.034), (0.026, 0.012, 0.040), rot_xyz=(-0.26, 0, 0))
    g.add_node("Magazine", [mag], parent=root)

    g.add_node("MuzzlePoint", translation=(0.0, 0.022, -0.16), parent=root)
    g.add_node("EjectPoint", translation=(0.020, 0.028, -0.040), parent=root)
    g.add_node("LightPoint", translation=(0.0, -0.020, -0.135), parent=root)
    g.add_node("AdsAnchor", translation=(0.0, -0.045, 0.085), parent=root)
    g.save("m17_pistol.glb")


def build_flashbang():
    g = GLBBuilder()
    g.add_material("olive", (0.24, 0.27, 0.19, 1.0), metallic=0.35, roughness=0.58)
    g.add_material("steel", (0.48, 0.50, 0.52, 1.0), metallic=0.92, roughness=0.32)
    root = g.add_node("FlashbangRoot")
    body = MeshData("olive")
    st = MeshData("steel")
    body.add_cylinder((0, 0, 0), 0.024, 0.024, 0.115, segs=12, axis="y")
    st.add_cylinder((0, 0.062, 0), 0.016, 0.014, 0.024, segs=12, axis="y")
    st.add_cylinder((0, -0.060, 0), 0.0245, 0.022, 0.012, segs=12, axis="y")
    st.add_box((0.026, 0.020, 0), (0.008, 0.095, 0.014), rot_xyz=(0, 0, -0.08))
    g.add_node("Body", [body, st], parent=root)
    g.save("flashbang_m84.glb")


def build_enemy_operator():
    """Articulated tactical hostile PMC operator facing -Z (origin at feet y=0)."""
    g = GLBBuilder()
    g.add_material("bdu_dark", (0.16, 0.17, 0.15, 1.0), metallic=0.0, roughness=0.88)
    g.add_material("carrier", (0.24, 0.22, 0.18, 1.0), metallic=0.02, roughness=0.82)
    g.add_material("helmet", (0.19, 0.185, 0.165, 1.0), metallic=0.08, roughness=0.68)
    g.add_material("balaclava", (0.09, 0.09, 0.095, 1.0), metallic=0.0, roughness=0.92)
    g.add_material("boot", (0.10, 0.095, 0.088, 1.0), metallic=0.05, roughness=0.78)
    g.add_material("gunmetal", (0.09, 0.095, 0.105, 1.0), metallic=0.85, roughness=0.38)
    g.add_material("accent_red", (0.58, 0.13, 0.11, 1.0), metallic=0.0, roughness=0.82) # subtle opposing armband
    g.add_material("nvg_lens", (0.10, 0.38, 0.22, 1.0), metallic=0.2, roughness=0.1, emissive=(0.06, 0.32, 0.14))

    root = g.add_node("OperatorRoot")
    pelvis = g.add_node("Pelvis", translation=(0, 0.94, 0), parent=root)

    # Torso + plate carrier
    t_bdu = MeshData("bdu_dark")
    t_car = MeshData("carrier")
    t_arm = MeshData("accent_red")
    t_gun = MeshData("gunmetal")
    t_bdu.add_box((0, 0.24, 0), (0.34, 0.46, 0.22))
    t_bdu.add_box((0, -0.02, 0), (0.31, 0.16, 0.21))
    # JPC Plate carrier front/back + cummerbund
    t_car.add_box((0, 0.26, -0.125), (0.28, 0.34, 0.045))
    t_car.add_box((0, 0.26, 0.125), (0.28, 0.34, 0.045))
    t_car.add_box((0.165, 0.19, 0), (0.036, 0.18, 0.25))
    t_car.add_box((-0.165, 0.19, 0), (0.036, 0.18, 0.25))
    # Shoulder straps + 3 chest mag pouches + battle belt
    t_car.add_box((0.11, 0.46, 0), (0.06, 0.04, 0.26))
    t_car.add_box((-0.11, 0.46, 0), (0.06, 0.04, 0.26))
    for ox in (-0.085, 0.0, 0.085):
        t_car.add_box((ox, 0.18, -0.155), (0.072, 0.13, 0.036))
    t_car.add_box((0, 0.02, 0), (0.34, 0.068, 0.245))
    # Back radio pouch + whip antenna
    t_car.add_box((-0.09, 0.26, 0.165), (0.08, 0.14, 0.055))
    t_gun.add_cylinder((-0.09, 0.48, 0.165), 0.004, 0.002, 0.34, segs=6, axis="y")
    t_arm.add_box((0.13, 0.39, -0.135), (0.06, 0.04, 0.025)) # IFF patch
    torso = g.add_node("Torso", [t_bdu, t_car, t_arm, t_gun], translation=(0, 0.02, 0), parent=pelvis)

    # Head + FAST helmet + Balaclava + PVS-31 NVG
    h_bal = MeshData("balaclava")
    h_hel = MeshData("helmet")
    h_gun = MeshData("gunmetal")
    h_nvg = MeshData("nvg_lens")
    h_bal.add_sphere((0, 0.10, 0), (0.096, 0.118, 0.105), segs=12, rings=8)
    h_bal.add_cylinder((0, 0.02, 0), 0.068, 0.064, 0.10, segs=10, axis="y")
    h_hel.add_sphere((0, 0.142, 0.008), (0.116, 0.098, 0.125), segs=14, rings=7)
    h_hel.add_box((0, 0.095, 0.055), (0.215, 0.085, 0.115))
    # Headset ear-pro cups
    h_gun.add_cylinder((0.118, 0.105, -0.005), 0.036, 0.032, 0.032, segs=10, axis="x")
    h_gun.add_cylinder((-0.118, 0.105, -0.005), 0.036, 0.032, 0.032, segs=10, axis="x")
    # NVG mount shroud + dual tubes flipped forward
    h_gun.add_box((0, 0.145, -0.125), (0.052, 0.050, 0.022))
    h_gun.add_cylinder((0.028, 0.128, -0.168), 0.017, 0.015, 0.088, segs=10, axis="z")
    h_gun.add_cylinder((-0.028, 0.128, -0.168), 0.017, 0.015, 0.088, segs=10, axis="z")
    h_nvg.add_cylinder((0.028, 0.128, -0.213), 0.012, 0.012, 0.004, segs=8, axis="z")
    h_nvg.add_cylinder((-0.028, 0.128, -0.213), 0.012, 0.012, 0.004, segs=8, axis="z")
    g.add_node("Head", [h_bal, h_hel, h_gun, h_nvg], translation=(0, 0.49, 0), parent=torso)

    # Right Arm + Enemy Rifle (AK-105 tactical)
    ra = MeshData("bdu_dark")
    ra_patch = MeshData("accent_red")
    ra_boot = MeshData("boot")
    ra.add_cylinder((0, -0.11, -0.05), 0.056, 0.048, 0.28, segs=10, axis="y", rot_xyz=(0.65, 0, 0))
    ra_patch.add_cylinder((0.0, -0.08, -0.02), 0.059, 0.057, 0.055, segs=10, axis="y", rot_xyz=(0.65, 0, 0))
    ra.add_cylinder((0, -0.19, -0.22), 0.045, 0.036, 0.26, segs=10, axis="z")
    ra_boot.add_sphere((0, -0.19, -0.35), (0.040, 0.040, 0.048), segs=8, rings=6)
    r_gun = MeshData("gunmetal")
    r_gun.add_box((-0.05, -0.16, -0.45), (0.040, 0.068, 0.34))
    r_gun.add_cylinder((-0.05, -0.155, -0.72), 0.012, 0.012, 0.28, segs=10, axis="z")
    r_gun.add_box((-0.05, -0.25, -0.48), (0.028, 0.145, 0.052), rot_xyz=(-0.22, 0, 0)) # curved AK mag
    r_gun.add_box((-0.05, -0.17, -0.22), (0.030, 0.064, 0.16)) # stock
    r_arm_node = g.add_node("RightArm", [ra, ra_patch, ra_boot, r_gun], translation=(0.22, 0.40, 0), parent=torso)
    g.add_node("EnemyMuzzle", translation=(-0.05, -0.155, -0.87), parent=r_arm_node)

    # Left Arm supporting weapon
    la = MeshData("bdu_dark")
    la_patch = MeshData("accent_red")
    la_boot = MeshData("boot")
    la.add_cylinder((0.04, -0.11, -0.11), 0.055, 0.046, 0.28, segs=10, axis="y", rot_xyz=(0.78, -0.28, 0))
    la_patch.add_cylinder((0.02, -0.08, -0.06), 0.058, 0.056, 0.055, segs=10, axis="y", rot_xyz=(0.78, -0.28, 0))
    la.add_cylinder((0.16, -0.17, -0.34), 0.044, 0.035, 0.26, segs=10, axis="z", rot_xyz=(0, -0.55, 0))
    la_boot.add_sphere((0.28, -0.17, -0.46), (0.038, 0.038, 0.046), segs=8, rings=6)
    g.add_node("LeftArm", [la, la_patch, la_boot], translation=(-0.22, 0.40, 0), parent=torso)

    # Legs (Right / Left with knee pads & boots)
    for side, sname in [(0.11, "RightLeg"), (-0.11, "LeftLeg")]:
        leg_b = MeshData("bdu_dark")
        pad = MeshData("carrier")
        boot = MeshData("boot")
        leg_b.add_cylinder((0, -0.22, 0), 0.088, 0.072, 0.44, segs=10, axis="y")
        pad.add_box((0, -0.44, -0.068), (0.105, 0.11, 0.048))
        leg_b.add_cylinder((0, -0.64, 0.01), 0.068, 0.052, 0.40, segs=10, axis="y")
        boot.add_box((0, -0.88, -0.045), (0.115, 0.125, 0.265))
        g.add_node(sname, [leg_b, pad, boot], translation=(side, -0.02, 0), parent=pelvis)

    g.save("enemy_operator.glb")


def build_props():
    # Jersey Barrier (3.0m wide x 0.96m high x 0.65m base)
    g = GLBBuilder()
    g.add_material("concrete", (0.58, 0.57, 0.55, 1.0), metallic=0.0, roughness=0.90)
    md = MeshData("concrete")
    profile = [
        (0.0, -0.32), (0.0, 0.32), (0.18, 0.32), (0.34, 0.18),
        (0.96, 0.10), (0.96, -0.10), (0.34, -0.18), (0.18, -0.32),
    ]
    md.add_profile_extrude_x(profile, 1.48, uv_scale=0.6)
    g.add_node("JerseyBarrier", [md])
    g.save("jersey_barrier.glb")

    # Corrugated Shipping Container (2.44 x 2.60 x 6.0m)
    g = GLBBuilder()
    g.add_material("panel", (0.28, 0.33, 0.28, 1.0), metallic=0.45, roughness=0.62)
    g.add_material("frame", (0.18, 0.21, 0.18, 1.0), metallic=0.72, roughness=0.52)
    p = MeshData("panel")
    f = MeshData("frame")
    # Main body core
    p.add_box((0, 1.30, 0), (2.38, 2.52, 5.92), uv_scale=0.45)
    # Exterior vertical corrugation ribs along left/right sides
    for i in range(28):
        zz = -2.75 + i * 0.204
        p.add_box((1.21, 1.30, zz), (0.05, 2.40, 0.10), uv_scale=0.5)
        p.add_box((-1.21, 1.30, zz), (0.05, 2.40, 0.10), uv_scale=0.5)
    # Corner structural steel beams
    for sx in (-1.20, 1.20):
        for sz in (-2.96, 2.96):
            f.add_box((sx, 1.30, sz), (0.14, 2.60, 0.14))
        f.add_box((sx, 0.08, 0), (0.14, 0.16, 6.0))
        f.add_box((sx, 2.54, 0), (0.14, 0.14, 6.0))
    # Rear locking bars
    for ox in (-0.65, -0.25, 0.25, 0.65):
        f.add_cylinder((ox, 1.30, 2.99), 0.022, 0.022, 2.38, segs=8, axis="y")
    g.add_node("ShippingContainer", [p, f])
    g.save("shipping_container.glb")

    # Steel Oil Drum (200L)
    g = GLBBuilder()
    g.add_material("drum", (0.24, 0.29, 0.34, 1.0), metallic=0.68, roughness=0.48)
    g.add_material("rim", (0.16, 0.16, 0.17, 1.0), metallic=0.82, roughness=0.42)
    d = MeshData("drum")
    r = MeshData("rim")
    d.add_cylinder((0, 0.44, 0), 0.29, 0.29, 0.88, segs=18, axis="y")
    for hy in (0.03, 0.29, 0.59, 0.85):
        r.add_cylinder((0, hy, 0), 0.302, 0.302, 0.032, segs=18, axis="y")
    r.add_cylinder((0.12, 0.89, 0.08), 0.028, 0.028, 0.025, segs=10, axis="y")
    g.add_node("OilDrum", [d, r])
    g.save("oil_drum.glb")

    # Sandbag wall barricade (stacked bulging sacks)
    g = GLBBuilder()
    g.add_material("burlap", (0.48, 0.42, 0.31, 1.0), metallic=0.0, roughness=0.95)
    sb = MeshData("burlap")
    rng = np.random.default_rng(7)
    for row in range(5):
        y = 0.09 + row * 0.165
        count = 4 if row % 2 == 0 else 3
        for col in range(count):
            x = (col - (count - 1) * 0.5) * 0.62 + rng.uniform(-0.02, 0.02)
            z = rng.uniform(-0.025, 0.025)
            sb.add_sphere((x, y, z), (0.31, 0.11, 0.22), segs=10, rings=6)
    g.add_node("SandbagWall", [sb])
    g.save("sandbag_wall.glb")

    # Rugged Military Crate
    g = GLBBuilder()
    g.add_material("crate_body", (0.28, 0.29, 0.22, 1.0), metallic=0.05, roughness=0.82)
    g.add_material("latch", (0.12, 0.12, 0.13, 1.0), metallic=0.78, roughness=0.45)
    cb = MeshData("crate_body")
    cl = MeshData("latch")
    cb.add_box((0, 0.34, 0), (1.05, 0.68, 0.72), uv_scale=1.0)
    for sx in (-0.525, 0.525):
        cl.add_box((sx, 0.34, 0), (0.04, 0.70, 0.74))
    for sz in (-0.365, 0.365):
        cl.add_box((-0.26, 0.55, sz), (0.07, 0.12, 0.03))
        cl.add_box((0.26, 0.55, sz), (0.07, 0.12, 0.03))
    cl.add_box((0, 0.69, 0), (1.09, 0.04, 0.76))
    g.add_node("TacticalCrate", [cb, cl])
    g.save("tactical_crate.glb")

    # Ruggedized Intel Laptop
    g = GLBBuilder()
    g.add_material("shell", (0.13, 0.14, 0.12, 1.0), metallic=0.32, roughness=0.58)
    g.add_material("screen", (0.08, 0.48, 0.62, 1.0), metallic=0.0, roughness=0.15, emissive=(0.18, 0.85, 1.0))
    sh = MeshData("shell")
    sc = MeshData("screen")
    sh.add_box((0, 0.018, 0), (0.38, 0.036, 0.28))
    sh.add_box((0, 0.16, -0.14), (0.38, 0.26, 0.022), rot_xyz=(-0.18, 0, 0))
    sc.add_box((0, 0.16, -0.126), (0.32, 0.20, 0.005), rot_xyz=(-0.18, 0, 0))
    g.add_node("IntelLaptop", [sh, sc])
    g.save("intel_laptop.glb")


if __name__ == "__main__":
    build_m4a1_sopmod()
    build_m17_pistol()
    build_flashbang()
    build_enemy_operator()
    build_props()
