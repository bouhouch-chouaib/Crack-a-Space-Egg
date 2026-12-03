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
    """Couleur sRGB (0-255) vers les valeurs linéaires de Blender : l'import dans Studio redonne la couleur voulue."""
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b), 1)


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

    def ring(self, role, R, r, z, segs=24, rsegs=8, x=0.0, y=CY, tilt=None, arc=None):
        """Tore horizontal (anneau) ; arc = (début, fin) en radians pour un arc ouvert."""
        bm = self.bm[role]
        rows = []
        m = Matrix.Translation((x, y, z)) @ (tilt or Matrix.Identity(4))
        a0, a1 = arc or (0, 2 * math.pi)
        count = segs + 1 if arc else segs
        for i in range(count):
            a = a0 + (a1 - a0) * i / segs
            row = []
            for j in range(rsegs):
                b = 2 * math.pi * j / rsegs
                rr = R + r * math.cos(b)
                row.append(bm.verts.new(m @ Vector((rr * math.cos(a), rr * math.sin(a), r * math.sin(b)))))
            rows.append(row)
        for i in range(segs):
            for j in range(rsegs):
                a, b = rows[i], rows[(i + 1) % count]
                bm.faces.new((a[j], b[j], b[(j + 1) % rsegs], a[(j + 1) % rsegs]))
        if arc:
            bm.faces.new(rows[0][::-1])
            bm.faces.new(rows[-1])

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
        self.flange(role, z_top, max(r_top, r_tip) * 1.04)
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

    def flange(self, role, z_top, r):
        """Collerette en haut de la mèche : sa boîte englobante reste centrée sur l'axe, la mèche tourne rond."""
        self.cyl(role, r, r, z_top - 0.07, z_top, segs=20)

    def handlebar(self, z, half=1.35, r=0.09, grip=0.14, grip_len=0.55, role="Trim", sweep=0.0, y=CY):
        """Guidon : barre en travers et deux poignées (sweep > 0 : poignées relevées)."""
        self.bar(role, r, (-half + grip_len, y, z), (half - grip_len, y, z))
        for sx in (-1, 1):
            a = (sx * (half - grip_len), y, z)
            b = (sx * half, y, z + sweep)
            self.bar("Dark", grip, a, b, segs=10)
            self.ball(role, grip * 1.1, b, segs=8)

    def finish(self, name, colors, flip=False):
        """Crée la collection « name » avec un objet par rôle (ceux qui ont de la géométrie).
        flip : demi-tour autour de Z, pour l'envoi dans Studio (l'avant du modèle y devient -Z, comme les anciens)."""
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
            if flip:
                bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.pi, 4, "Z"), verts=bm.verts)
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


def drill5(k):
    """Laser Drill : canon fin, lentilles en anneaux, deux griffes de visée, aiguille à anneaux et cœur lumineux."""
    k.cyl("Glow", 0.03, 0.09, 0, 2.9, segs=8)
    for i in range(5):
        zz = 0.55 + i * 0.5
        k.ring("Bit", 0.16 + i * 0.05, 0.05, zz, segs=16, rsegs=6)
        k.cyl("Bit", 0.05, 0.16 + i * 0.05, zz - 0.22, zz, segs=12)
    k.flange("Bit", 2.9, 0.45)
    z = collar(k, 2.9)
    k.cyl("Body", 0.5, 0.5, z, z + 2.0, segs=16)
    for dz in (0.35, 0.85, 1.35):
        k.ring("Glow", 0.52, 0.06, z + dz, segs=20, rsegs=6)
    k.cyl("Dark", 0.56, 0.56, z + 1.65, z + 2.05, segs=16)
    k.cyl("Trim", 0.3, 0.2, z + 2.05, z + 2.4, segs=12)
    k.ball("Glow", 0.2, (0, CY, z + 2.45), segs=10)
    # griffes de visée de part et d'autre de l'aiguille
    for sx in (-1, 1):
        k.bar("Dark", 0.08, (sx * 0.5, CY, z + 0.2), (sx * 0.85, CY, z - 0.5), segs=8)
        k.bar("Trim", 0.07, (sx * 0.85, CY, z - 0.5), (sx * 0.5, CY, z - 1.5), segs=8, r1=0.02)
    k.handlebar(z + 1.85, half=1.3, r=0.08, grip=0.13)
    return dict(Body=rgb(90, 230, 120), Trim=STEEL, Dark=DARK, Bit=STEEL, Glow=rgb(170, 255, 150))


def drill6(k):
    """Plasma Drill : une boule de plasma dans sa cage, deux bobines, mèche à cœur lumineux."""
    k.auger("Bit", 2.8, 0.5, 0.14, turns=3, blade=0.3, thick=0.08, shaft=0.13)
    k.cyl("Glow", 0.05, 0.19, 0.3, 2.75, segs=8)
    z = collar(k, 2.8)
    k.cyl("Dark", 0.75, 0.85, z, z + 0.3, segs=16)
    c = Vector((0, CY, z + 1.15))
    k.ball("Glow", 0.72, c, segs=16)
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        x, y = 0.8 * math.cos(a), 0.8 * math.sin(a)
        k.bar("Trim", 0.08, (x, CY + y, z + 0.3), (x, CY + y, z + 2.0), segs=8)
    k.cyl("Body", 0.9, 0.7, z + 2.0, z + 2.4, segs=16)
    k.ring("Body", 0.84, 0.09, c.z, segs=24, rsegs=6)
    # bobines
    for sx in (-1, 1):
        k.bar("Dark", 0.09, (sx * 0.5, CY, z + 2.4), (sx * 0.5, CY, z + 3.0), segs=8)
        for i in range(3):
            k.ring("Trim", 0.16, 0.05, z + 2.5 + i * 0.16, segs=12, rsegs=6, x=sx * 0.5)
        k.ball("Glow", 0.16, (sx * 0.5, CY, z + 3.08), segs=8)
    k.handlebar(z + 2.2, half=1.45)
    return dict(Body=rgb(190, 100, 255), Trim=STEEL, Dark=DARK, Bit=STEEL, Glow=rgb(240, 170, 255))


def drill8(k):
    """Crystal Drill : un bouquet de cristaux pour corps, une grande pointe de cristal pour mèche."""
    k.crystal("Bit", (0, CY, 2.9), (0, CY, 0), 0.5, sides=6, waist=0.3)
    for i in range(3):
        a = 2 * math.pi * i / 3 + 0.5
        k.crystal("Glow", (0.3 * math.cos(a), CY + 0.3 * math.sin(a), 2.85), (0.48 * math.cos(a), CY + 0.48 * math.sin(a), 1.5), 0.17, sides=5, waist=0.4)
    k.flange("Bit", 2.9, 0.62)
    z = collar(k, 2.9)
    k.cyl("Dark", 0.7, 0.8, z, z + 0.35, segs=6)
    k.crystal("Body", (0, CY, z + 0.3), (0, CY, z + 2.7), 0.62, sides=6, waist=0.55)
    for i in range(5):
        a = 2 * math.pi * i / 5
        d = Vector((math.cos(a), math.sin(a), 0))
        base = Vector((0, CY, z + 0.4)) + d * 0.35
        k.crystal("Glow" if i % 2 else "Body", base, base + d * 0.75 + Vector((0, 0, 1.0 + 0.3 * (i % 3))), 0.3, sides=5, waist=0.5)
    k.handlebar(z + 1.0, half=1.5, r=0.09, grip=0.15, sweep=0.15)
    for sx in (-1, 1):
        k.crystal("Glow", (sx * 1.5, CY, z + 1.15), (sx * 1.95, CY, z + 1.35), 0.14, sides=5, waist=0.4)
    return dict(Body=rgb(120, 240, 255), Trim=rgb(240, 252, 255), Dark=rgb(50, 110, 150), Bit=rgb(225, 250, 255), Glow=rgb(170, 250, 255))


def drill9(k):
    """Nova Drill : réacteur à six ailettes, cœur ardent, mèche à trois lames."""
    k.auger("Bit", 3.0, 0.55, 0.12, turns=2, blade=0.4, thick=0.08, shaft=0.16, starts=3)
    z = collar(k, 3.0)
    k.cyl("Body", 0.6, 0.78, z, z + 0.5, segs=6)
    k.cyl("Body", 0.78, 0.78, z + 0.5, z + 1.6, segs=6)
    k.cyl("Body", 0.78, 0.45, z + 1.6, z + 2.2, segs=6)
    k.cyl("Glow", 0.3, 0.3, z + 2.2, z + 2.35, segs=12)
    for i in range(6):
        a = 2 * math.pi * i / 6 + math.pi / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        p = Vector((0, CY, z + 1.05)) + d * 0.7
        k.box("Trim", (0.7, 0.1, 1.3), p + d * 0.3, bevel=0.03, rot=Matrix.Rotation(a, 4, "Z"))
        k.spike("Glow", p + d * 0.6 + Vector((0, 0, 0.65)), p + d * 0.75 + Vector((0, 0, 1.2)), 0.1, sides=4)
    k.ring("Glow", 0.82, 0.07, z + 0.5, segs=6, rsegs=6)
    k.ring("Glow", 0.82, 0.07, z + 1.6, segs=6, rsegs=6)
    k.handlebar(z + 1.9, half=1.55, r=0.1, grip=0.16, sweep=0.2)
    return dict(Body=rgb(255, 120, 80), Trim=rgb(255, 214, 150), Dark=DARK, Bit=STEEL, Glow=rgb(255, 220, 90))


def drill10(k):
    """Galaxy Drill : un disque de galaxie incliné, des bras en spirale, deux planètes en orbite."""
    k.auger("Bit", 3.0, 0.5, 0.1, turns=3.5, blade=0.35, thick=0.07, shaft=0.14, starts=2)
    z = collar(k, 3.0)
    c = Vector((0, CY, z + 1.2))
    k.ball("Body", 0.7, c, segs=16, squash=(1, 1, 0.85))
    k.cyl("Body", 0.4, 0.55, z, z + 0.6, segs=14)
    tilt = Matrix.Rotation(math.radians(20), 4, "X")
    for R, role in ((1.0, "Glow"), (1.3, "Trim"), (1.6, "Glow")):
        k.ring(role, R, 0.07, c.z, segs=32, rsegs=6, tilt=tilt, arc=(0.3 + R, 0.3 + R + 4.6))
    for a, R, r in ((0.8, 1.3, 0.2), (3.6, 1.6, 0.14)):
        k.ball("Trim", r, c + tilt.to_3x3() @ Vector((R * math.cos(a), R * math.sin(a), 0)), segs=10)
    k.ball("Glow", 0.3, c + Vector((0, -0.6, 0.1)), segs=10, squash=(1, 0.5, 1))
    k.handlebar(z + 2.05, half=1.4, r=0.09, grip=0.15)
    k.bar("Dark", 0.12, (0, CY, z + 1.7), (0, CY, z + 2.05), segs=8)
    return dict(Body=rgb(255, 110, 210), Trim=rgb(255, 230, 250), Dark=rgb(70, 40, 110), Bit=rgb(235, 225, 255), Glow=rgb(170, 130, 255))


def drill11(k):
    """Cosmic Drill : grandes ailes, planète à anneau au sommet, antenne, grosse mèche."""
    k.auger("Bit", 3.1, 0.6, 0.14, turns=3, blade=0.4, thick=0.1, shaft=0.18, starts=2)
    z = collar(k, 3.1)
    k.box("Body", (1.3, 1.0, 1.7), (0, CY, z + 0.85), bevel=0.2)
    k.box("Dark", (0.8, 0.12, 0.9), (0, CY - 0.5, z + 0.9), bevel=0.04)
    k.box("Glow", (0.6, 0.08, 0.2), (0, CY - 0.57, z + 1.1), bevel=0.02)
    # ailes en trois plumes
    for sx in (-1, 1):
        for i in range(3):
            base = Vector((sx * 0.6, CY + 0.1, z + 1.3 - i * 0.4))
            tip = base + Vector((sx * (1.7 - i * 0.35), 0.25, 0.55 - i * 0.25))
            k.spike("Trim", base, tip, 0.3 - i * 0.04, sides=4, twist=math.pi / 4)
    # planète et son anneau
    c = Vector((0, CY, z + 2.3))
    k.cyl("Dark", 0.25, 0.2, z + 1.7, z + 1.95, segs=10)
    k.ball("Glow", 0.42, c, segs=12)
    k.ring("Trim", 0.68, 0.05, c.z, segs=24, rsegs=6, tilt=Matrix.Rotation(math.radians(25), 4, "Y"))
    k.bar("Dark", 0.04, c + Vector((0, 0, 0.4)), c + Vector((0, 0, 0.95)), segs=6)
    k.ball("Glow", 0.09, c + Vector((0, 0, 1.0)), segs=6)
    k.handlebar(z + 1.45, half=1.45, r=0.1, grip=0.16, y=CY + 0.45)
    return dict(Body=rgb(130, 255, 240), Trim=rgb(240, 255, 252), Dark=rgb(60, 70, 150), Bit=STEEL, Glow=rgb(120, 220, 255))


def drill12(k):
    """Diamond Drill : un gros diamant taillé pour corps, une mèche à pointe de diamant."""
    k.cyl("Bit", 0.02, 0.5, 0, 0.9, segs=8)
    k.cyl("Bit", 0.5, 0.3, 0.9, 1.15, segs=8)
    k.auger("Bit", 3.0, 0.48, 0.3, turns=2, blade=0.25, thick=0.07, shaft=0.17, starts=2)
    z = collar(k, 3.0)
    k.cyl("Dark", 0.5, 0.6, z, z + 0.25, segs=8)
    # diamant : culasse, rondiste, couronne, table
    k.cyl("Body", 0.25, 1.05, z + 0.2, z + 1.5, segs=8)
    k.cyl("Trim", 1.05, 1.05, z + 1.5, z + 1.62, segs=8)
    k.cyl("Body", 1.05, 0.62, z + 1.62, z + 2.1, segs=8)
    k.cyl("Glow", 0.5, 0.5, z + 2.1, z + 2.16, segs=8)
    for i in range(4):
        a = math.pi / 2 * i + math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        p = Vector((0, CY, z + 1.56)) + d * 1.05
        k.crystal("Glow", p, p + d * 0.45 + Vector((0, 0, 0.35)), 0.12, sides=4, waist=0.4)
    k.handlebar(z + 2.3, half=1.5, r=0.09, grip=0.15)
    k.bar("Dark", 0.12, (0, CY, z + 2.1), (0, CY, z + 2.3), segs=8)
    return dict(Body=rgb(135, 240, 255), Trim=rgb(255, 255, 255), Dark=rgb(60, 150, 220), Bit=rgb(232, 255, 255), Glow=rgb(175, 250, 255))


def drill13(k):
    """Nebula Drill : un nuage de gaz en boules, des étoiles piquées dedans, mèche large et douce."""
    k.auger("Bit", 2.9, 0.62, 0.2, turns=1.8, blade=0.5, thick=0.14, shaft=0.2, steps=14)
    z = collar(k, 2.9)
    c = Vector((0, CY, z + 1.15))
    k.cyl("Dark", 0.45, 0.6, z, z + 0.55, segs=12)
    k.ball("Body", 0.75, c, segs=14)
    puffs = [(-0.6, 0.1, 0.35, 0.5), (0.62, -0.05, 0.2, 0.52), (0.1, 0.3, 0.75, 0.48), (-0.3, -0.35, -0.35, 0.45), (0.4, 0.3, -0.4, 0.42), (-0.15, -0.45, 0.5, 0.4), (0.75, 0.2, 0.75, 0.3), (-0.8, -0.1, -0.2, 0.32)]
    for i, (x, y, dz, r) in enumerate(puffs):
        k.ball("Trim" if i % 3 == 2 else "Body", r, c + Vector((x, y, dz)), segs=10)
    for x, y, dz in ((0.2, -0.75, 0.3), (-0.55, -0.55, 0.75), (0.75, -0.45, -0.2), (-0.2, -0.6, -0.5), (0.95, 0.1, 0.95)):
        p = c + Vector((x, y, dz))
        for d in (Vector((1, 0, 0)), Vector((0, 0, 1))):
            k.spike("Glow", p - d * 0.02, p + d * 0.22, 0.06, sides=4)
            k.spike("Glow", p + d * 0.02, p - d * 0.22, 0.06, sides=4)
    k.ring("Dark", 1.2, 0.06, c.z, segs=32, rsegs=6, tilt=Matrix.Rotation(math.radians(-18), 4, "Y"), arc=(0.6, 5.2))
    k.handlebar(z + 2.2, half=1.4, r=0.09, grip=0.15)
    k.bar("Dark", 0.12, (0, CY, z + 1.8), (0, CY, z + 2.2), segs=8)
    return dict(Body=rgb(110, 60, 200), Trim=rgb(255, 140, 230), Dark=rgb(30, 20, 70), Bit=rgb(205, 185, 255), Glow=rgb(255, 140, 240))


def drill14(k):
    """Rainbow Drill : un arc-en-ciel au-dessus de deux nuages, mèche en sucre d'orge."""
    k.auger("Bit", 2.9, 0.5, 0.14, turns=2.5, blade=0.5, thick=0.12, shaft=0.18, starts=3, steps=14)
    z = collar(k, 2.9)
    k.cyl("Dark", 0.5, 0.6, z, z + 0.4, segs=12)
    up = Matrix.Rotation(math.radians(90), 4, "X")
    for R, role in ((1.25, "Body"), (1.03, "Trim"), (0.81, "Glow"), (0.59, "Body")):
        k.ring(role, R, 0.115, z + 0.75, segs=24, rsegs=8, tilt=up, arc=(0, math.pi))
    # nuages au pied de l'arc
    for sx in (-1, 1):
        base = Vector((sx * 0.95, CY, z + 0.7))
        for x, dz, r in ((0, 0, 0.42), (0.35, -0.08, 0.3), (-0.35, -0.05, 0.32), (0.05, 0.28, 0.3)):
            k.ball("Trim", r, base + Vector((x, 0, dz)), segs=10, squash=(1, 0.8, 1))
    k.ball("Glow", 0.22, (0, CY, z + 2.2), segs=10)
    k.handlebar(z + 0.85, half=1.9, r=0.09, grip=0.15, sweep=0.12)
    return dict(Body=rgb(255, 90, 90), Trim=rgb(255, 255, 255), Dark=rgb(60, 50, 90), Bit=rgb(255, 255, 255), Glow=rgb(255, 220, 90))


def drill15(k):
    """Supernova Drill : un cœur d'étoile, des pointes qui rayonnent, deux anneaux, mèche en flamme torsadée."""
    k.auger("Bit", 3.1, 0.6, 0.12, turns=2.2, blade=0.6, thick=0.09, shaft=0.17, starts=3)
    z = collar(k, 3.1)
    c = Vector((0, CY, z + 1.05))
    k.cyl("Dark", 0.45, 0.6, z, z + 0.45, segs=14)
    k.ball("Body", 0.85, c, segs=16)
    k.ball("Glow", 0.42, c + Vector((0, -0.62, 0)), segs=12)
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
    k.handlebar(z + 1.05, half=1.75, r=0.1, grip=0.16, sweep=0.3)
    return dict(Body=rgb(255, 200, 60), Trim=rgb(255, 90, 180), Dark=rgb(90, 30, 80), Bit=rgb(255, 240, 200), Glow=rgb(255, 140, 60))


# LES 10 FOREUSES DU 4 DÉC. (thèmes des anneaux) -----------------------------------------------------------------

def Rot(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def puffs(k, c, items, roles=("Body", "Trim")):
    """Nuage : boules (x, y, dz, rayon) autour de c ; une sur trois dans le second rôle."""
    for i, (x, y, dz, r) in enumerate(items):
        k.ball(roles[1] if i % 3 == 2 else roles[0], r, c + Vector((x, y, dz)), segs=10)


def gear(k, role, R, y0, y1, x, z, teeth):
    """Rouage tourné vers l'avant (axe Y), centré en (x, z)."""
    k.bar(role, R, (x, y0, z), (x, y1, z), segs=max(10, teeth * 2))
    for i in range(teeth):
        a = 2 * math.pi * i / teeth
        k.box(role, (R * 0.36, y1 - y0, R * 0.36), (x + R * math.cos(a), (y0 + y1) / 2, z + R * math.sin(a)), bevel=0.02, rot=Matrix.Rotation(-a, 4, "Y"))


def frost(k):
    """Frost Drill : bloc de glace coiffé de neige, flocon devant, glaçons qui pendent, mèche en stalactite."""
    k.crystal("Bit", (0, CY, 2.9), (0, CY, 0), 0.42, sides=8, waist=0.25)
    for i in range(4):
        a = math.pi / 2 * i + 0.4
        k.spike("Bit", (0.26 * math.cos(a), CY + 0.26 * math.sin(a), 2.85), (0.42 * math.cos(a), CY + 0.42 * math.sin(a), 1.8), 0.13, sides=5)
    k.flange("Bit", 2.9, 0.56)
    z = collar(k, 2.9)
    k.box("Body", (1.5, 1.1, 1.8), (0, CY, z + 0.9), bevel=0.22)
    c = Vector((0, CY - 0.58, z + 0.95))
    for i in range(3):
        a = math.pi / 3 * i
        d = Vector((math.cos(a), 0, math.sin(a)))
        k.bar("Glow", 0.06, c - d * 0.5, c + d * 0.5, segs=6)
        for s in (-1, 1):
            k.ball("Glow", 0.09, c + d * 0.5 * s, segs=6)
    for sx in (-1, 1):
        for sy in (-1, 1):
            k.spike("Trim", (sx * 0.58, CY + sy * 0.4, z + 0.08), (sx * 0.58, CY + sy * 0.4, z - 0.5), 0.13, sides=5)
    k.box("Trim", (1.62, 1.22, 0.3), (0, CY, z + 1.85), bevel=0.12)
    k.ball("Trim", 0.3, (0.3, CY, z + 2.05), segs=8, squash=(1.4, 1, 0.6))
    k.handlebar(z + 1.5, half=1.45)
    return dict(Body=rgb(150, 220, 255), Trim=rgb(245, 252, 255), Dark=rgb(60, 110, 160), Bit=rgb(215, 245, 255), Glow=rgb(255, 255, 255))


def magma(k):
    """Magma Drill : un bloc de basalte fissuré de lave, un cratère au sommet, mèche trapue à cœur rougeoyant."""
    k.auger("Bit", 2.8, 0.58, 0.16, turns=2.5, blade=0.4, thick=0.12, shaft=0.2)
    k.cyl("Glow", 0.06, 0.23, 0.35, 2.76, segs=8)
    z = collar(k, 2.8)
    c = Vector((0, CY, z + 1.0))
    k.cyl("Body", 0.5, 0.7, z, z + 0.4, segs=7)
    k.ball("Body", 0.95, c, segs=8, squash=(1, 1, 0.9))
    for tilt in (Rot(25, "X"), Rot(-35, "Y"), Rot(70, "X")):
        k.ring("Glow", 0.9, 0.07, c.z, segs=10, rsegs=5, tilt=tilt)
    k.cyl("Body", 0.62, 0.4, z + 1.65, z + 2.15, segs=7)
    k.cyl("Glow", 0.36, 0.36, z + 2.1, z + 2.19, segs=7)
    for x, y, dz, r in ((0.2, -0.1, 2.3, 0.14), (-0.15, 0.1, 2.5, 0.1), (0.05, 0.0, 2.72, 0.07)):
        k.ball("Trim", r, (x, CY + y, z + dz), segs=6)
    k.handlebar(z + 1.2, half=1.6, r=0.11, grip=0.17)
    return dict(Body=rgb(64, 50, 50), Trim=rgb(255, 150, 50), Dark=rgb(34, 28, 30), Bit=rgb(110, 90, 90), Glow=rgb(255, 100, 30))


def void(k):
    """Void Drill : un cristal noir, un portail violet devant, deux yeux, des griffes, un anneau, mèche à trois lames."""
    k.auger("Bit", 3.0, 0.5, 0.1, turns=3, blade=0.35, thick=0.07, shaft=0.15, starts=3)
    z = collar(k, 3.0)
    c = Vector((0, CY, z + 1.0))
    k.cyl("Body", 0.3, 0.95, z, z + 1.0, segs=6)
    k.cyl("Body", 0.95, 0.3, z + 1.0, z + 2.0, segs=6)
    k.ring("Trim", 0.55, 0.09, c.z, segs=20, rsegs=6, y=CY - 0.72, tilt=Rot(90, "X"))
    k.ball("Glow", 0.46, (0, CY - 0.7, c.z), segs=10, squash=(1, 0.25, 1))
    for sx in (-1, 1):
        k.ball("Glow", 0.09, (sx * 0.24, CY - 0.5, z + 1.62), segs=6)
    for i in range(5):
        a = math.pi * (0.1 + 0.2 * i)
        d = Vector((math.cos(a), math.sin(a) * 0.6 + 0.2, 0))
        k.spike("Dark", c + d * 0.7, c + d * 1.45 + Vector((0, 0, -0.7)), 0.16, sides=4)
    k.ring("Glow", 1.25, 0.05, c.z + 0.3, segs=28, rsegs=6, tilt=Rot(16, "Y"))
    k.handlebar(z + 1.75, half=1.4)
    return dict(Body=rgb(44, 32, 76), Trim=rgb(170, 90, 255), Dark=rgb(22, 18, 40), Bit=rgb(125, 105, 175), Glow=rgb(205, 125, 255))


def hive(k):
    """Hive Drill : une ruche à étages, son entrée, des ailes, du miel qui coule, un dard rayé pour mèche."""
    for i in range(6):
        r0 = 0.05 + i * 0.085
        k.cyl("Bit" if i % 2 == 0 else "Dark", r0, r0 + 0.085, i * 0.45, i * 0.45 + 0.45, segs=10)
    k.flange("Bit", 2.75, 0.6)
    z = collar(k, 2.7)
    for i, r in enumerate((0.7, 0.95, 1.0, 0.85, 0.6)):
        z0 = z + i * 0.42
        k.cyl("Body", r * 0.9, r, z0, z0 + 0.21, segs=14)
        k.cyl("Body", r, r * 0.9, z0 + 0.21, z0 + 0.42, segs=14)
    k.cyl("Trim", 0.3, 0.12, z + 2.1, z + 2.3, segs=10)
    k.ball("Dark", 0.27, (0, CY - 0.9, z + 0.95), segs=8, squash=(1, 0.5, 1.2))
    for sx in (-1, 1):
        for j in (0, 1):
            k.box("Trim", (1.25, 0.05, 0.5), (sx * 1.3, CY + 0.55, z + 1.75 - j * 0.45), bevel=0.02, rot=Rot(sx * (-22 + j * 30), "Y"))
    for x, dz, r in ((0.45, 1.7, 0.13), (0.5, 1.45, 0.09), (-0.5, 1.25, 0.12), (-0.52, 1.02, 0.08), (0.3, 0.5, 0.1)):
        k.ball("Glow", r, (x, CY - 0.78, z + dz), segs=6, squash=(1, 1, 1.3))
    k.handlebar(z + 1.05, half=1.6, r=0.1, grip=0.16)
    return dict(Body=rgb(255, 185, 40), Trim=rgb(240, 250, 255), Dark=rgb(70, 46, 24), Bit=rgb(255, 215, 80), Glow=rgb(255, 150, 20))


def coral(k):
    """Coral Drill : un massif de corail à branches, une perle dans son coquillage, mèche en conque."""
    k.auger("Bit", 2.8, 0.7, 0.08, turns=3.5, blade=0.2, thick=0.2, shaft=0.3, steps=14)
    z = collar(k, 2.8)
    c = Vector((0, CY, z + 1.0))
    k.cyl("Body", 0.55, 0.75, z, z + 0.5, segs=10)
    k.ball("Body", 0.8, c, segs=10, squash=(1, 1, 0.8))
    for i in range(6):
        a = 2 * math.pi * i / 6 + 0.3
        d = Vector((math.cos(a), math.sin(a), 0))
        base = c + d * 0.45 + Vector((0, 0, 0.35))
        mid = base + d * 0.45 + Vector((0, 0, 0.55 + 0.15 * (i % 2)))
        tip = mid + d * 0.1 + Vector((0, 0, 0.5))
        side = mid + Vector((-d.y, d.x, 0)) * 0.35 + Vector((0, 0, 0.3))
        k.bar("Trim", 0.17, base, mid, segs=7, r1=0.12)
        k.bar("Trim", 0.12, mid, tip, segs=7, r1=0.07)
        k.bar("Trim", 0.1, mid, side, segs=7, r1=0.06)
        k.ball("Trim", 0.1, tip, segs=6)
        k.ball("Trim", 0.09, side, segs=6)
    k.ball("Dark", 0.4, (0, CY - 0.72, z + 0.9), segs=8, squash=(1, 0.5, 0.8))
    k.ball("Glow", 0.2, (0, CY - 0.88, z + 0.92), segs=8)
    k.handlebar(z + 0.95, half=1.55)
    return dict(Body=rgb(255, 130, 140), Trim=rgb(255, 190, 170), Dark=rgb(60, 150, 160), Bit=rgb(255, 235, 215), Glow=rgb(255, 255, 255))


def thunder(k):
    """Thunder Drill : un nuage d'orage, deux éclairs en zigzag, un paratonnerre, mèche en lames fines."""
    k.auger("Bit", 3.0, 0.5, 0.08, turns=2, blade=0.55, thick=0.05, shaft=0.12, starts=2)
    z = collar(k, 3.0)
    k.cyl("Dark", 0.45, 0.6, z, z + 0.5, segs=10)
    c = Vector((0, CY, z + 1.15))
    k.ball("Body", 0.75, c, segs=12)
    puffs(k, c, [(-0.65, 0.1, 0.2, 0.5), (0.65, -0.05, 0.15, 0.52), (0.1, 0.3, 0.6, 0.5), (-0.35, -0.35, -0.3, 0.42), (0.4, 0.3, -0.35, 0.4), (-0.15, -0.4, 0.45, 0.42), (0.9, 0.2, 0.5, 0.3)])
    for sx in (-1, 1):
        pts = [Vector((sx * 0.85, CY - 0.25, z + 0.75)), Vector((sx * 1.25, CY - 0.25, z + 0.3)), Vector((sx * 0.95, CY - 0.25, z + 0.1)), Vector((sx * 1.35, CY - 0.25, z - 0.6))]
        k.bar("Glow", 0.1, pts[0], pts[1], segs=6)
        k.bar("Glow", 0.1, pts[1], pts[2], segs=6)
        k.bar("Glow", 0.1, pts[2], pts[3], segs=6, r1=0.02)
    k.bar("Dark", 0.05, (0, CY, z + 1.8), (0, CY, z + 2.75), segs=6)
    k.ball("Glow", 0.12, (0, CY, z + 2.8), segs=6)
    k.bar("Dark", 0.12, (0, CY, z + 1.7), (0, CY, z + 2.1), segs=8)
    k.handlebar(z + 2.1, half=1.4)
    return dict(Body=rgb(110, 125, 200), Trim=rgb(190, 200, 240), Dark=rgb(50, 55, 90), Bit=rgb(255, 235, 120), Glow=rgb(255, 240, 110))


def clockwork(k):
    """Clockwork Drill : un corps de laiton, trois rouages devant, une cheminée, une clé à remonter."""
    k.auger("Bit", 2.9, 0.55, 0.12, turns=3, blade=0.3, thick=0.1, shaft=0.18)
    z = collar(k, 2.9, role="Trim")
    k.cyl("Body", 0.75, 0.75, z, z + 1.9, segs=12)
    for dz in (0.0, 1.72):
        k.cyl("Trim", 0.83, 0.83, z + dz, z + dz + 0.18, segs=12)
    gear(k, "Trim", 0.5, CY - 0.98, CY - 0.76, 0, z + 1.0, 8)
    k.bar("Dark", 0.14, (0, CY - 1.04, z + 1.0), (0, CY - 0.7, z + 1.0), segs=8)
    gear(k, "Dark", 0.3, CY - 0.92, CY - 0.74, 0.6, z + 0.42, 6)
    gear(k, "Glow", 0.26, CY - 0.92, CY - 0.74, -0.58, z + 1.55, 6)
    k.cyl("Dark", 0.16, 0.21, z + 1.9, z + 2.55, segs=10, x=0.38, y=CY + 0.3)
    k.ring("Trim", 0.2, 0.05, z + 2.55, segs=12, rsegs=6, x=0.38, y=CY + 0.3)
    k.bar("Trim", 0.07, (-0.35, CY + 0.2, z + 1.9), (-0.35, CY + 0.2, z + 2.3), segs=6)
    k.ring("Trim", 0.22, 0.06, z + 2.5, segs=14, rsegs=6, x=-0.35, y=CY + 0.2, tilt=Rot(90, "X"))
    k.handlebar(z + 1.45, half=1.55, r=0.1, grip=0.16)
    return dict(Body=rgb(205, 150, 80), Trim=rgb(255, 215, 120), Dark=rgb(90, 60, 40), Bit=rgb(230, 200, 150), Glow=rgb(255, 170, 60))


def candy(k):
    """Candy Drill : un bonbon dans son papier, une sucette en spirale au sommet, mèche en sucre d'orge."""
    k.auger("Bit", 2.9, 0.5, 0.14, turns=3, blade=0.5, thick=0.13, shaft=0.18, starts=2, steps=14)
    z = collar(k, 2.9, role="Trim")
    c = Vector((0, CY, z + 0.95))
    k.cyl("Trim", 0.55, 0.62, z, z + 0.35, segs=12)
    k.ball("Body", 0.85, c, segs=14, squash=(1, 0.9, 0.85))
    for sx in (-1, 1):
        k.bar("Body", 0.2, (sx * 0.72, CY, c.z), (sx * 1.25, CY, c.z), segs=10, r1=0.5)
    for dx in (-0.3, 0.3):
        k.ring("Trim", 0.8, 0.07, c.z, segs=20, rsegs=6, x=dx, tilt=Rot(90, "Y"))
    k.bar("Trim", 0.07, (0, CY, z + 1.6), (0, CY, z + 2.3), segs=6)
    k.bar("Glow", 0.62, (0, CY - 0.1, z + 2.85), (0, CY + 0.1, z + 2.85), segs=18)
    k.ring("Trim", 0.42, 0.07, z + 2.85, segs=18, rsegs=6, y=CY - 0.12, tilt=Rot(90, "X"), arc=(0, 4.6))
    k.ring("Trim", 0.2, 0.06, z + 2.85, segs=12, rsegs=6, y=CY - 0.12, tilt=Rot(90, "X"), arc=(1.2, 5.6))
    k.handlebar(z + 0.95, half=1.85, r=0.09, grip=0.15)
    return dict(Body=rgb(255, 140, 200), Trim=rgb(255, 255, 255), Dark=rgb(200, 60, 120), Bit=rgb(255, 240, 245), Glow=rgb(255, 90, 130))


def mushroom(k):
    """Mushroom Drill : un grand champignon lumineux, des taches, deux petits au pied, des spores."""
    k.auger("Bit", 2.8, 0.55, 0.16, turns=2.2, blade=0.4, thick=0.12, shaft=0.2, steps=14)
    z = collar(k, 2.8)
    k.cyl("Trim", 0.5, 0.4, z, z + 1.2, segs=12)
    k.ring("Trim", 0.5, 0.08, z + 0.85, segs=16, rsegs=6)
    k.cyl("Dark", 0.4, 1.2, z + 1.05, z + 1.2, segs=16)
    k.cyl("Body", 1.25, 0.95, z + 1.2, z + 1.6, segs=16)
    k.cyl("Body", 0.95, 0.3, z + 1.6, z + 2.0, segs=16)
    for a, rr, dz, r in ((0.3, 1.0, 1.45, 0.2), (1.9, 0.95, 1.5, 0.16), (3.4, 1.02, 1.42, 0.22), (4.7, 0.9, 1.55, 0.17), (5.6, 0.6, 1.82, 0.15), (2.6, 0.55, 1.85, 0.13)):
        k.ball("Glow", r, (rr * math.cos(a), CY + rr * math.sin(a), z + dz), segs=8, squash=(1, 1, 0.55))
    for x, y in ((0.25, -0.8), (-0.3, 0.8)):
        k.bar("Trim", 0.09, (x * 0.6, CY + y * 0.65, z + 0.1), (x, CY + y, z + 0.5), segs=6)
        k.cyl("Body", 0.34, 0.08, z + 0.5, z + 0.75, segs=10, x=x, y=CY + y)
    for x, y, dz in ((1.5, 0.2, 1.0), (-1.45, -0.3, 1.7), (0.9, -0.8, 2.3), (-0.7, 0.6, 2.4), (1.2, 0.5, 2.1)):
        k.ball("Glow", 0.06, (x, CY + y, z + dz), segs=6)
    k.handlebar(z + 0.6, half=1.6)
    return dict(Body=rgb(110, 230, 200), Trim=rgb(245, 235, 215), Dark=rgb(60, 90, 110), Bit=rgb(225, 240, 235), Glow=rgb(200, 255, 170))


def jade(k):
    """Jade Drill : un pilier de jade cerclé d'or sous un toit de pagode, un dragon enroulé autour."""
    k.auger("Bit", 3.0, 0.55, 0.12, turns=3, blade=0.35, thick=0.09, shaft=0.17, starts=2)
    z = collar(k, 3.0, role="Trim")
    k.cyl("Body", 0.6, 0.6, z, z + 2.0, segs=8)
    for dz in (0.1, 1.0, 1.9):
        k.cyl("Trim", 0.68, 0.68, z + dz - 0.08, z + dz + 0.08, segs=8)
    k.cyl("Dark", 1.05, 0.25, z + 2.0, z + 2.45, segs=4)
    k.ball("Glow", 0.16, (0, CY, z + 2.55), segs=8)
    prev = None
    n = 22
    for i in range(n + 1):
        t = i / n
        a = math.pi / 2 + 2 * math.pi * 1.4 * t
        p = Vector((0.82 * math.cos(a), CY + 0.82 * math.sin(a), z + 0.25 + 1.4 * t))
        r = 0.1 + 0.08 * t
        if prev is not None:
            k.bar("Glow", r, prev, p, segs=8)
        k.ball("Glow", r, p, segs=8)
        prev = p
    head = prev + Vector((0, -0.12, 0.1))
    k.box("Glow", (0.44, 0.5, 0.36), head, bevel=0.08)
    for sx in (-1, 1):
        k.spike("Trim", head + Vector((sx * 0.14, 0.1, 0.15)), head + Vector((sx * 0.3, 0.3, 0.55)), 0.07, sides=4)
        k.ball("Dark", 0.06, head + Vector((sx * 0.14, -0.25, 0.08)), segs=6)
    k.handlebar(z + 1.45, half=1.6)
    return dict(Body=rgb(70, 200, 130), Trim=rgb(255, 215, 110), Dark=rgb(190, 60, 50), Bit=rgb(220, 245, 230), Glow=rgb(150, 255, 190))


# Numéros des 25 foreuses (Config.Drills). Les 3 premières sont l'ancien modèle retaillé dans Studio.
RECIPES = {
    "Drill4": frost, "Drill5": drill4, "Drill6": magma, "Drill7": drill5, "Drill8": drill6, "Drill9": drill7,
    "Drill10": void, "Drill11": drill8, "Drill12": hive, "Drill13": drill9, "Drill14": coral, "Drill15": thunder,
    "Drill16": drill10, "Drill17": clockwork, "Drill18": candy, "Drill19": drill11, "Drill20": mushroom,
    "Drill21": jade, "Drill22": drill12, "Drill23": drill13, "Drill24": drill14, "Drill25": drill15,
}
# Hauteur du guidon au-dessus de la pointe de la mèche (pour l'attache « Handle » posée dans Studio)
HANDLE = {
    "Drill4": 5.02, "Drill5": 5.27, "Drill6": 4.62, "Drill7": 5.37, "Drill8": 5.62, "Drill9": 4.87, "Drill10": 5.37,
    "Drill11": 4.52, "Drill12": 4.37, "Drill13": 5.52, "Drill14": 4.37, "Drill15": 5.72, "Drill16": 5.67,
    "Drill17": 4.97, "Drill18": 4.47, "Drill19": 5.17, "Drill20": 4.02, "Drill21": 5.07, "Drill22": 5.92,
    "Drill23": 5.72, "Drill24": 4.37, "Drill25": 4.77,
}
# Les 10 ajoutées le 4 déc.
NEW = ["Drill4", "Drill6", "Drill10", "Drill12", "Drill14", "Drill15", "Drill17", "Drill18", "Drill20", "Drill21"]


def build(name, flip=False):
    k = Kit()
    colors = RECIPES[name](k)
    return k.finish("New_" + name, colors, flip)


def build_all():
    for i, name in enumerate(RECIPES):
        col = build(name)
        for o in col.objects:
            o.location.x = i * 4.5
