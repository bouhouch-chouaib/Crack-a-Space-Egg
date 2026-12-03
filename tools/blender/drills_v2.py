"""Foreuses v2 (3 déc.) : un vrai modèle par foreuse, à partir du palier 4, en rapport avec son nom.
À lancer dans le Blender de Ropilot :  exec(open(r"<dépôt>/tools/blender/drills_v2.py", encoding="utf-8").read())
puis build("Drill4") (ou build_all()). Chaque foreuse devient une collection « New_DrillN » avec un objet par rôle,
les mêmes que les anciens modèles : Body (corps, à la couleur de la foreuse), Trim (guidon, moteur), Dark (pièces
sombres), Bit (mèche, tourne sur son axe), Glow (pièces lumineuses). Repère : Z vers le haut, pointe de la mèche en
z = 0, axe de la mèche en (0, CY), l'avant vers -Y. Unité = stud.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

CY = 0.15  # axe vertical de la foreuse (y)
ROLES = ("Body", "Trim", "Dark", "Bit", "Glow")


def rgb(r, g, b):
    return (r / 255, g / 255, b / 255, 1)


class Kit:
    """Accumule la géométrie de chaque rôle."""

    def __init__(self):
        self.bm = {r: bmesh.new() for r in ROLES}

    def _add(self, role, verts, mat):
        for v in verts:
            v.co = mat @ v.co

    def cyl(self, role, r0, r1, z0, z1, segs=16, x=0.0, y=CY):
        """Tronc de cône vertical : rayon r0 en bas (z0), r1 en haut (z1)."""
        geom = bmesh.ops.create_cone(self.bm[role], cap_ends=True, segments=segs, radius1=max(r0, 1e-3), radius2=max(r1, 1e-3), depth=z1 - z0)
        self._add(role, geom["verts"], Matrix.Translation((x, y, (z0 + z1) / 2)))

    def bar(self, role, r, p0, p1, segs=10, r1=None):
        """Cylindre (ou cône) entre deux points quelconques."""
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        geom = bmesh.ops.create_cone(self.bm[role], cap_ends=True, segments=segs, radius1=r, radius2=max(r if r1 is None else r1, 1e-3), depth=d.length)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        self._add(role, geom["verts"], Matrix.Translation((p0 + p1) / 2) @ rot)

    def box(self, role, size, at, bevel=0.07, rot=None):
        bm = self.bm[role]
        geom = bmesh.ops.create_cube(bm, size=1)
        verts = geom["verts"]
        for v in verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if bevel > 0:
            edges = list({e for v in verts for e in v.link_edges})
            res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES")
            verts = res["verts"]
        m = Matrix.Translation(at)
        if rot is not None:
            m = m @ rot
        self._add(role, verts, m)

    def ball(self, role, r, at, segs=12, squash=(1, 1, 1)):
        geom = bmesh.ops.create_uvsphere(self.bm[role], u_segments=segs, v_segments=max(6, segs // 2), radius=r)
        self._add(role, geom["verts"], Matrix.Translation(at) @ Matrix.Diagonal((*squash, 1)))

    def ring(self, role, R, r, z, segs=24, rsegs=8, x=0.0, y=CY, tilt=None):
        """Tore horizontal (anneau)."""
        bm = self.bm[role]
        rows = []
        m = Matrix.Translation((x, y, z)) @ (tilt or Matrix.Identity(4))
        for i in range(segs):
            a = 2 * math.pi * i / segs
            row = []
            for j in range(rsegs):
                b = 2 * math.pi * j / rsegs
                rr = R + r * math.cos(b)
                row.append(bm.verts.new(m @ Vector((rr * math.cos(a), rr * math.sin(a), r * math.sin(b)))))
            rows.append(row)
        for i in range(segs):
            for j in range(rsegs):
                a, b = rows[i], rows[(i + 1) % segs]
                bm.faces.new((a[j], b[j], b[(j + 1) % rsegs], a[(j + 1) % rsegs]))

    def spike(self, role, base, tip, r, sides=4, twist=0.0):
        """Pointe ou cristal : pyramide de base « base » vers « tip »."""
        base, tip = Vector(base), Vector(tip)
        d = tip - base
        geom = bmesh.ops.create_cone(self.bm[role], cap_ends=True, segments=sides, radius1=r, radius2=1e-3, depth=d.length)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        self._add(role, geom["verts"], Matrix.Translation((base + tip) / 2) @ rot @ Matrix.Rotation(twist, 4, "Z"))

    def crystal(self, role, base, tip, r, sides=6, waist=0.7):
        """Cristal à deux pentes : fût puis pointe."""
        base, tip = Vector(base), Vector(tip)
        mid = base.lerp(tip, waist)
        self.bar(role, r * 0.8, base, mid, segs=sides, r1=r)
        self.bar(role, r, mid, tip, segs=sides, r1=0.02)

    def auger(self, role, z_top, r_top, r_tip, turns=3.0, blade=0.3, thick=0.1, shaft=0.16, starts=1, steps=18, hand=1):
        """Mèche en vis : un fût conique jusqu'à la pointe (z = 0) et une ou plusieurs lames en hélice."""
        bm = self.bm[role]
        self.cyl(role, 0.02, shaft, 0, z_top * 0.25, segs=10)
        self.cyl(role, shaft, shaft * 1.15, z_top * 0.25, z_top, segs=10)
        n = int(turns * steps)
        for s in range(starts):
            prev = None
            for i in range(n + 1):
                t = i / n
                z = 0.12 + (z_top - 0.2) * t
                a = hand * 2 * math.pi * turns * t + 2 * math.pi * s / starts
                grow = min(1.0, t * 6) * min(1.0, (1 - t) * 8 + 0.35)
                r_out = (r_tip + (r_top - r_tip) * t) * (0.35 + 0.65 * grow)
                r_in = shaft * (0.3 + 0.7 * t) * 0.8
                c, sn = math.cos(a), math.sin(a)
                quad = [
                    bm.verts.new((r_in * c, CY + r_in * sn, z + thick)),
                    bm.verts.new((r_out * c, CY + r_out * sn, z + thick * 0.35 - blade * 0.15)),
                    bm.verts.new((r_out * c, CY + r_out * sn, z - thick * 0.35 - blade * 0.15)),
                    bm.verts.new((r_in * c, CY + r_in * sn, z - thick)),
                ]
                if prev:
                    for k in range(4):
                        bm.faces.new((prev[k], quad[k], quad[(k + 1) % 4], prev[(k + 1) % 4]))
                else:
                    bm.faces.new(quad[::-1])
                prev = quad
            bm.faces.new(prev)

    def handlebar(self, z, half=1.35, r=0.09, grip=0.14, grip_len=0.55, role="Trim", sweep=0.0, y=CY):
        """Guidon : barre en travers et deux poignées (sweep > 0 : poignées relevées)."""
        self.bar(role, r, (-half + grip_len, y, z), (half - grip_len, y, z))
        for sx in (-1, 1):
            a = (sx * (half - grip_len), y, z)
            b = (sx * half, y, z + sweep)
            self.bar("Dark", grip, a, b, segs=10)
            self.ball(role, grip * 1.1, b, segs=8)

    def finish(self, name, colors):
        """Crée la collection « name » avec un objet par rôle (ceux qui ont de la géométrie)."""
        old = bpy.data.collections.get(name)
        if old:
            for o in list(old.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.collections.remove(old)
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
        for role in ROLES:
            bm = self.bm[role]
            if not bm.verts:
                bm.free()
                continue
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            mesh = bpy.data.meshes.new(name + "/" + role)
            bm.to_mesh(mesh)
            bm.free()
            mat = bpy.data.materials.new(name + "/" + role)
            mat.use_nodes = True
            color = colors[role]
            mat.diffuse_color = color
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = color
                if role == "Glow":
                    bsdf.inputs["Emission Color"].default_value = color
                    bsdf.inputs["Emission Strength"].default_value = 2.0
            mesh.materials.append(mat)
            for p in mesh.polygons:
                p.use_smooth = True
            obj = bpy.data.objects.new(name + "/" + role, mesh)
            col.objects.link(obj)
            split = obj.modifiers.new("Split", "EDGE_SPLIT")
            split.split_angle = math.radians(38)
        return col


STEEL = rgb(222, 228, 240)
GREY = rgb(170, 176, 190)
DARK = rgb(64, 68, 82)


def collar(k, z0, role="Dark"):
    """Collier et ressort entre le corps et la mèche ; renvoie le z du bas du corps."""
    k.cyl(role, 0.34, 0.4, z0, z0 + 0.14, segs=14)
    for i in range(3):
        k.ring("Trim", 0.3, 0.055, z0 + 0.2 + i * 0.12, segs=16, rsegs=6)
    k.cyl(role, 0.42, 0.36, z0 + 0.5, z0 + 0.62, segs=14)
    return z0 + 0.62


# RECETTES ---------------------------------------------------------------------------------------------------

def drill4(k):
    """Turbo Drill : profilée, turbine et deux pots d'échappement, mèche fine à double hélice serrée."""
    k.auger("Bit", 2.9, 0.42, 0.1, turns=4.5, blade=0.2, thick=0.06, shaft=0.15, starts=2)
    z = collar(k, 2.9)
    # turbine : couronne d'ailettes
    k.cyl("Trim", 0.62, 0.62, z, z + 0.3, segs=20)
    for i in range(10):
        a = 2 * math.pi * i / 10
        k.box("Dark", (0.08, 0.3, 0.26), (0.62 * math.cos(a), CY + 0.62 * math.sin(a), z + 0.15), bevel=0.02, rot=Matrix.Rotation(a + 0.6, 4, "Z"))
    # corps profilé
    k.cyl("Body", 0.6, 0.72, z + 0.3, z + 1.0, segs=20)
    k.cyl("Body", 0.72, 0.5, z + 1.0, z + 2.1, segs=20)
    k.cyl("Trim", 0.5, 0.3, z + 2.1, z + 2.3, segs=20)
    # bande de vitesse
    k.ring("Glow", 0.71, 0.05, z + 1.0, segs=24, rsegs=6)
    # pots d'échappement relevés vers l'arrière
    for sx in (-1, 1):
        k.bar("Dark", 0.14, (sx * 0.5, CY + 0.35, z + 0.7), (sx * 0.62, CY + 0.75, z + 1.9), segs=10)
        k.bar("Trim", 0.17, (sx * 0.62, CY + 0.75, z + 1.9), (sx * 0.66, CY + 0.88, z + 2.3), segs=10, r1=0.2)
        k.ball("Glow", 0.13, (sx * 0.66, CY + 0.88, z + 2.3), segs=8)
    k.handlebar(z + 1.75, half=1.4, sweep=0.22)
    return dict(Body=rgb(80, 170, 255), Trim=STEEL, Dark=DARK, Bit=STEEL, Glow=rgb(150, 230, 255))


def drill7(k):
    """Golden Drill : massive et royale, couronne, gemme, mèche large à lame épaisse."""
    k.auger("Bit", 2.8, 0.62, 0.16, turns=2.5, blade=0.45, thick=0.13, shaft=0.2)
    z = collar(k, 2.8, role="Trim")
    k.box("Body", (1.5, 1.15, 1.9), (0, CY, z + 0.95), bevel=0.16)
    # moulures
    for dz in (0.2, 1.7):
        k.box("Trim", (1.62, 1.27, 0.16), (0, CY, z + dz), bevel=0.05)
    # gemme devant
    k.crystal("Glow", (0, CY - 0.5, z + 0.95), (0, CY - 0.82, z + 0.95), 0.3, sides=6, waist=0.4)
    # couronne
    k.cyl("Trim", 0.6, 0.66, z + 1.9, z + 2.1, segs=16)
    for i in range(6):
        a = 2 * math.pi * i / 6
        p = Vector((0.58 * math.cos(a), CY + 0.58 * math.sin(a), z + 2.1))
        k.spike("Trim", p, p + Vector((0.12 * math.cos(a), 0.12 * math.sin(a), 0.5)), 0.15, sides=4)
        k.ball("Glow", 0.08, p + Vector((0.12 * math.cos(a), 0.12 * math.sin(a), 0.52)), segs=6)
    k.handlebar(z + 1.45, half=1.5, r=0.11, grip=0.17)
    return dict(Body=rgb(255, 200, 50), Trim=rgb(255, 236, 150), Dark=rgb(120, 78, 24), Bit=rgb(255, 222, 110), Glow=rgb(255, 80, 110))


def drill15(k):
    """Supernova Drill : un cœur d'étoile, des pointes qui rayonnent, deux anneaux, mèche en flamme torsadée."""
    k.auger("Bit", 3.1, 0.6, 0.12, turns=2.2, blade=0.6, thick=0.09, shaft=0.17, starts=3)
    z = collar(k, 3.1)
    c = Vector((0, CY, z + 1.15))
    k.ball("Body", 0.85, c, segs=16)
    k.ball("Glow", 0.5, c + Vector((0, -0.55, 0)), segs=12, squash=(1, 0.6, 1))
    # pointes de l'étoile
    for i in range(8):
        a = 2 * math.pi * i / 8
        d = Vector((math.cos(a), 0, math.sin(a)))
        if d.z < -0.5:
            continue  # pas vers la mèche
        length = 0.95 if i % 2 == 0 else 0.6
        k.spike("Trim", c + d * 0.7, c + d * (0.85 + length), 0.26, sides=4)
    # anneaux inclinés
    k.ring("Glow", 1.25, 0.06, c.z, segs=32, rsegs=6, tilt=Matrix.Rotation(math.radians(24), 4, "X"))
    k.ring("Dark", 1.05, 0.07, c.z, segs=32, rsegs=6, tilt=Matrix.Rotation(math.radians(-30), 4, "Y"))
    k.handlebar(z + 1.15, half=1.75, r=0.1, grip=0.16, sweep=0.3)
    return dict(Body=rgb(255, 200, 60), Trim=rgb(255, 90, 180), Dark=rgb(90, 30, 80), Bit=rgb(255, 240, 200), Glow=rgb(255, 140, 60))


RECIPES = {"Drill4": drill4, "Drill7": drill7, "Drill15": drill15}


def build(name):
    k = Kit()
    colors = RECIPES[name](k)
    return k.finish("New_" + name, colors)


def build_all():
    for i, name in enumerate(RECIPES):
        col = build(name)
        for o in col.objects:
            o.location.x = i * 4.5
