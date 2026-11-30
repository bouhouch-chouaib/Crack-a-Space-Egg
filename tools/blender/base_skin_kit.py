# Décors des skins de base (1er déc.), au kit de Ropilot (ropilot.model, px = 8, picots dans la texture), comme le
# couloir : un modèle par skin (Config.BaseSkins), posé deux fois devant l'enclos, aux coins de l'entrée
# (shared/BaseSkin). Hauteur visée : environ 7 studs, emprise d'environ 4,5 x 4,5.
# À lancer avec ropilot_blender_run_python :  BK = {"bpy": bpy, "ropilot": ropilot}; exec(open(chemin).read(), BK)
# puis BK["build"](["Station", ...]) : chaque modèle est construit dans sa collection « Dec_<Nom> » et ses pièces
# sont fusionnées en « <Nom>__Body » (ce qui est peint) et « <Nom>__Glow » (néon).
# BK["batch"]("Work_BS_Lot1", [...]) range les modèles côte à côte dans une collection pour un seul import.
# Repère : +Z en haut, l'avant du modèle est -Y (il regarde +Z dans Roblox, vers la cour).
# Les couleurs sont un peu plus foncées que voulu : l'import les éclaircit.
import math

MODELS = {}


def model(fn):
    MODELS[fn.__name__] = fn
    return fn


def M(name):
    return ropilot.model("Dec_" + name, px=8, reset=True, symmetric=False, studs=True)


def plain(color, **kw):
    d = dict(color=color, noise=0.03, shade=0.15, top=0.14)
    d.update(kw)
    return d


def glow(color):
    return dict(color=color, glow=True)


def base_stone(m, role="stone", radius=2.2, height=0.8, sides=8):
    m.prism("base", radius=radius, height=height, at=(0, 0, height / 2), role=role, sides=sides, taper=0.88, turn=22.5)


@model
def Station():
    # lanterne de ferme sur un poteau de bois, sur un socle de pierre
    m = M("Station")
    m.palette(stone=plain("#8E8A80"), wood=plain("#8A5A34", streaks=("#6B4426", 0.3, "v")), woodd=plain("#5E3B22"),
              metal=plain("#3A3A44", shade=0.1), glow=glow("#FFB43A"))
    base_stone(m)
    m.box("post", size=(0.9, 0.9, 6.2), at=(0, 0, 3.9), role="wood", chamfer=0.1)
    m.box("cap", size=(1.3, 1.3, 0.4), at=(0, 0, 7.2), role="woodd")
    m.beam("arm", (0, 0, 6.6), (0, -2.1, 6.6), role="woodd", width=0.45)
    m.beam("brace", (0, -0.2, 5.4), (0, -1.4, 6.5), role="woodd", width=0.3)
    m.box("chain", size=(0.12, 0.12, 0.6), at=(0, -2.0, 6.15), role="metal")
    m.box("lampTop", size=(1.3, 1.3, 0.35), at=(0, -2.0, 5.7), role="metal", taper=0.6)
    m.box("lampCore", size=(0.8, 0.8, 1.1), at=(0, -2.0, 5.0), role="glow")
    m.box("lampBot", size=(1.2, 1.2, 0.3), at=(0, -2.0, 4.3), role="metal")
    m.box("plank", size=(2.4, 0.3, 0.9), at=(0, -0.6, 2.6), role="wood", chamfer=0.08, rot=(0, 0, 0))
    m.build()
    return m


@model
def Nebula():
    # grappe de cristaux violets sur un rocher sombre
    m = M("Nebula")
    m.palette(rock=plain("#3E3352", mottle=("#2C2440", 0.2, 4)), crys=dict(color="#8E5BD6", noise=0.02, shade=0.08, top=0.25),
              crysl=dict(color="#C79BFF", noise=0.02, shade=0.06, top=0.2), glow=glow("#B36BFF"))
    m.prism("base", radius=2.3, height=1.2, at=(0, 0, 0.6), role="rock", sides=7, taper=0.8, turn=12)
    specs = [(0, 0.2, 0.9, 6.4, "crys", (0, 0, 0)), (-1.2, -0.3, 0.6, 4.2, "crysl", (8, -18, 20)), (1.2, 0.4, 0.65, 4.8, "crys", (-6, 16, 40)),
             (0.4, -1.2, 0.5, 3.0, "crysl", (20, 8, 10)), (-0.6, 1.1, 0.5, 3.4, "crys", (-18, -8, 30))]
    for i, (x, y, r, h, role, rot) in enumerate(specs):
        m.crystal("c%d" % i, radius=r, height=h, at=(x, y, 1.0), role=role, sides=6, tip=0.3, solo=True, rot=rot)
    m.crystal("core", radius=0.35, height=1.2, at=(0, 0.2, 7.2), role="glow", sides=6, tip=0.4, base_tip=0.4, solo=True)
    m.build()
    return m


@model
def Ocean():
    # corail rose et coquillage sur un socle de sable, perle lumineuse
    m = M("Ocean")
    m.palette(sand=plain("#D8C08A"), coral=plain("#E85C8A", top=0.2), corall=plain("#FF9DB8", top=0.2),
              shell=plain("#F2D7C2", streaks=("#D9A88E", 0.3, "u")), glow=glow("#7FE8FF"))
    m.prism("base", radius=2.3, height=0.8, at=(0, 0, 0.4), role="sand", sides=8, taper=0.85)
    m.prism("trunk", radius=0.55, height=2.6, at=(0.4, 0.4, 2.1), role="coral", sides=6, taper=0.8)
    branches = [((0.4, 0.4, 3.2), (-1.0, 0.2, 5.6)), ((0.4, 0.4, 3.0), (1.8, 0.6, 5.2)), ((0.4, 0.4, 3.4), (0.6, 1.4, 6.6)),
                ((-0.5, 0.3, 4.6), (-1.6, 0.6, 6.2)), ((1.3, 0.5, 4.4), (2.0, 0.0, 6.0))]
    for i, (a, b) in enumerate(branches):
        m.beam("br%d" % i, a, b, role="coral" if i % 2 == 0 else "corall", width=0.45, taper=0.6)
    m.box("shellA", size=(1.8, 1.4, 0.9), at=(-1.0, -1.1, 1.2), role="shell", chamfer=0.25, taper=(0.5, 0.9), rot=(0, 0, 20))
    m.box("shellB", size=(1.8, 1.4, 0.5), at=(-1.0, -1.2, 1.85), role="shell", chamfer=0.2, taper=(0.5, 0.9), rot=(-20, 0, 20))
    m.box("pearl", size=(0.5, 0.5, 0.5), at=(-1.0, -1.35, 1.75), role="glow", chamfer=0.12)
    m.build()
    return m


@model
def Jungle():
    # petit palmier sur une touffe d'herbe, fleurs rouges
    m = M("Jungle")
    m.palette(grass=plain("#4E9A3A", top=0.2), trunk=plain("#8A6A42", streaks=("#6E5232", 0.35, "u")),
              leaf=plain("#3E9C44", top=0.22), leafl=plain("#6CC24A", top=0.2), flower=plain("#E8453C"), heart=plain("#FFD23A"))
    m.prism("base", radius=2.3, height=0.8, at=(0, 0, 0.4), role="grass", sides=8, taper=0.85)
    seg = [(0, 0, 0.8, 0.55), (0.15, 0.05, 2.2, 0.5), (0.35, 0.1, 3.6, 0.45), (0.6, 0.15, 5.0, 0.4)]
    for i, (x, y, z, r) in enumerate(seg):
        m.prism("t%d" % i, radius=r, height=1.5, at=(x, y, z + 0.75), role="trunk", sides=6, taper=0.85, turn=15 * i)
    top = (0.7, 0.15, 6.4)
    for i in range(6):
        a = math.radians(i * 60 + 15)
        end = (top[0] + math.cos(a) * 2.6, top[1] + math.sin(a) * 2.6, top[2] - 0.9)
        m.beam("leaf%d" % i, top, end, role="leaf" if i % 2 == 0 else "leafl", width=0.9, depth=0.15, taper=0.3)
    m.box("crown", size=(0.9, 0.9, 0.6), at=top, role="trunk", chamfer=0.15)
    for i, (x, y) in enumerate([(-1.3, -1.1), (1.3, -1.0), (-1.5, 0.9)]):
        m.box("fl%d" % i, size=(0.7, 0.7, 0.35), at=(x, y, 1.0), role="flower", chamfer=0.1, rot=(0, 0, 45))
        m.box("hc%d" % i, size=(0.25, 0.25, 0.2), at=(x, y, 1.25), role="heart")
    m.build()
    return m


@model
def Magma():
    # rocher de lave fendu, fissures et flamme qui brillent
    m = M("Magma")
    m.palette(rock=plain("#3A2A26", mottle=("#2A1E1B", 0.2, 4)), rockl=plain("#5A3E34"), glow=glow("#FF6A1A"), glowy=glow("#FFC23A"))
    m.prism("base", radius=2.3, height=1.4, at=(0, 0, 0.7), role="rock", sides=7, taper=0.78, turn=10)
    m.box("block", size=(2.6, 2.4, 2.6), at=(0, 0.2, 2.7), role="rockl", chamfer=0.4, taper=0.75, rot=(0, 0, 18))
    m.box("block2", size=(1.6, 1.5, 1.8), at=(0.2, 0.2, 4.7), role="rock", chamfer=0.3, taper=0.7, rot=(0, 0, -12))
    m.box("crack1", size=(0.25, 0.1, 2.2), at=(0.1, -1.0, 2.6), role="glow", rot=(0, 18, 0))
    m.box("crack2", size=(1.4, 0.1, 0.2), at=(-0.3, -1.02, 1.6), role="glow", rot=(0, -10, 0))
    m.box("crack3", size=(0.2, 1.4, 0.1), at=(0.3, 0.2, 4.02), role="glow", rot=(0, 0, 30))
    m.crystal("flame", radius=0.7, height=2.2, at=(0.2, 0.2, 5.5), role="glow", sides=5, tip=0.25, solo=True)
    m.crystal("flame2", radius=0.4, height=1.4, at=(0.2, 0.2, 5.7), role="glowy", sides=5, tip=0.25, solo=True)
    m.build()
    return m


@model
def Frost():
    # pics de glace sur un tas de neige
    m = M("Frost")
    m.palette(snow=plain("#D6E6F0", top=0.12, shade=0.12), snowd=plain("#A9C4D6"), ice=dict(color="#7FBFE6", noise=0.02, shade=0.1, top=0.25),
              icel=dict(color="#BFE4F6", noise=0.02, shade=0.08, top=0.2), glow=glow("#6FD8FF"))
    m.prism("base", radius=2.3, height=1.0, at=(0, 0, 0.5), role="snow", sides=8, taper=0.8, turn=12)
    m.box("drift", size=(2.0, 1.6, 0.9), at=(1.0, -0.9, 1.1), role="snowd", chamfer=0.35, taper=0.7)
    specs = [(0, 0.2, 0.85, 6.6, "ice", (0, 0, 0)), (-1.2, -0.4, 0.55, 4.0, "icel", (10, -16, 20)), (1.2, 0.5, 0.6, 4.6, "ice", (-8, 18, 40)),
             (-0.4, 1.2, 0.45, 3.2, "icel", (-20, -8, 30))]
    for i, (x, y, r, h, role, rot) in enumerate(specs):
        m.crystal("c%d" % i, radius=r, height=h, at=(x, y, 0.9), role=role, sides=6, tip=0.28, solo=True, rot=rot)
    m.crystal("core", radius=0.3, height=1.0, at=(0, 0.2, 7.3), role="glow", sides=6, tip=0.4, base_tip=0.4, solo=True)
    m.build()
    return m


@model
def Galaxy():
    # planète à anneau qui flotte au-dessus d'un socle, petites étoiles
    m = M("Galaxy")
    m.palette(stone=plain("#2E2A4A"), stonel=plain("#4A4272"), planet=plain("#7A4FD0", mottle=("#5A36A8", 0.25, 3)),
              ring=plain("#F0B7FF", top=0.2), glow=glow("#FF7AE0"), star=glow("#FFE87A"))
    base_stone(m, role="stone", radius=2.1, height=0.8, sides=8)
    m.prism("column", radius=0.7, height=2.6, at=(0, 0, 2.1), role="stonel", sides=8, taper=0.7)
    m.prism("cup", radius=1.1, height=0.4, at=(0, 0, 3.6), role="stone", sides=8, taper=1.3)
    m.box("planet", size=(2.6, 2.6, 2.6), at=(0, 0, 5.6), role="planet", chamfer=0.7)
    # anneau : huit barreaux en octogone autour de la planète, penché
    tilt = math.radians(20)
    pts = []
    for i in range(8):
        a = math.radians(i * 45)
        x, y = math.cos(a) * 2.3, math.sin(a) * 2.3
        pts.append((x, y * math.cos(tilt), 5.6 + y * math.sin(tilt)))
    for i in range(8):
        m.beam("ring%d" % i, pts[i], pts[(i + 1) % 8], role="ring", width=0.35, depth=0.15)
    for i, (x, y, z, s) in enumerate([(-1.8, -0.6, 7.4, 0.5), (1.7, 0.4, 7.0, 0.4), (1.3, -1.2, 3.4, 0.35)]):
        m.crystal("st%d" % i, radius=s * 0.6, height=s * 2, at=(x, y, z), role="star" if i != 1 else "glow", sides=4, tip=0.5, base_tip=0.5, solo=True)
    m.build()
    return m


@model
def Gold():
    # colonne d'or à marches, gemme qui brille au sommet
    m = M("Gold")
    m.palette(gold=plain("#D9A428", top=0.25), goldd=plain("#A87A1A"), goldl=plain("#F4D06A", top=0.2), gem=glow("#3AE0FF"))
    m.box("step1", size=(4.2, 4.2, 0.6), at=(0, 0, 0.3), role="goldd", chamfer=0.1)
    m.box("step2", size=(3.4, 3.4, 0.6), at=(0, 0, 0.9), role="gold", chamfer=0.1)
    m.prism("shaft", radius=1.0, height=4.0, at=(0, 0, 3.2), role="goldl", sides=8, taper=0.92, turn=22.5)
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        m.box("flute%d" % i, size=(0.18, 0.18, 3.6), at=(math.cos(a) * 0.98, math.sin(a) * 0.98, 3.2), role="goldd")
    m.box("capital", size=(2.6, 2.6, 0.6), at=(0, 0, 5.5), role="gold", chamfer=0.12)
    m.box("crown", size=(1.8, 1.8, 0.4), at=(0, 0, 6.0), role="goldd", taper=0.8)
    m.crystal("gem", radius=0.7, height=1.6, at=(0, 0, 6.2), role="gem", sides=6, tip=0.35, base_tip=0.35, solo=True)
    m.build()
    return m


@model
def Rainbow():
    # sucette arc-en-ciel géante plantée dans un gâteau
    m = M("Rainbow")
    m.palette(cake=plain("#F7D9E8"), icing=plain("#FF8FC8", top=0.2), stick=plain("#F4F0E6"),
              r1=plain("#FF5A5A"), r2=plain("#FFA43A"), r3=plain("#FFE14A"), r4=plain("#5AD86A"), r5=plain("#4AB8FF"), r6=plain("#9A6AFF"), glow=glow("#FFFFFF"))
    m.prism("base", radius=2.2, height=1.2, at=(0, 0, 0.6), role="cake", sides=10, taper=0.95)
    m.prism("icing", radius=2.25, height=0.3, at=(0, 0, 1.3), role="icing", sides=10)
    m.box("stick", size=(0.4, 0.4, 3.4), at=(0, 0, 3.1), role="stick")
    roles = ["r1", "r2", "r3", "r4", "r5", "r6"]
    for i, role in enumerate(roles):
        r = 2.0 - i * 0.3
        # disques de couleur emboîtés, tournés vers l'avant, du plus grand (derrière) au plus petit (devant)
        m.prism("disc%d" % i, radius=r, height=0.4, at=(0, 0.2 - 0.08 * i, 6.2), role=role, sides=14, rot=(90, 0, 0))
    m.prism("dot", radius=0.35, height=0.5, at=(0, -0.35, 6.2), role="glow", sides=10, rot=(90, 0, 0))
    m.build()
    return m


def join(name):
    col = bpy.data.collections["Dec_" + name]
    groups = {}
    for o in list(col.all_objects):
        if o.type != "MESH":
            continue
        key = "Glow" if "glow" in o.material_slots[0].material.name else "Body"
        groups.setdefault(key, []).append(o)
    out = []
    for key, objs in groups.items():
        if len(objs) > 1:
            with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, object=objs[0]):
                bpy.ops.object.join()
        objs[0].name = name + "__" + key
        out.append(objs[0].name)
    return out


def build(names):
    report = []
    for n in names:
        m = MODELS[n]()
        problems = m.check()
        report.append("%s : %s | %s" % (n, problems, join(n)))
    return "\n".join(report)


def batch(batch_name, names, gap=4.0):
    # range les modèles côte à côte (le long de X) dans une collection, pour un seul import
    col = bpy.data.collections.get(batch_name)
    if col is None:
        col = bpy.data.collections.new(batch_name)
        bpy.context.scene.collection.children.link(col)
    x = 0.0
    layout = []
    for n in names:
        src = bpy.data.collections["Dec_" + n]
        objs = [o for o in src.all_objects if o.type == "MESH"]
        lo = min(min((o.matrix_world @ v.co).x for v in o.data.vertices) for o in objs)
        hi = max(max((o.matrix_world @ v.co).x for v in o.data.vertices) for o in objs)
        dx = x - lo
        for o in objs:
            o.location.x += dx
            for c in list(o.users_collection):
                c.objects.unlink(o)
            col.objects.link(o)
        layout.append((n, round(dx, 3)))
        x += (hi - lo) + gap
    return layout
