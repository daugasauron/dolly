# The first version of the game's models: every part an object of its own, with a material and its
# modifiers live, one collection to a model. It writes puffin.blend, tortoise.blend and the others at its end:
#   blender -b --factory-startup --python make.py -- DIRECTORY [NAME...]
# From then on the .blend files are the source, and bake.py makes of them what the game reads.
# Blender's axes: x to the right, y forward (a boat's bow), z up, a unit a metre, the sea at 0.
import math
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

TAU = math.tau
OUT = sys.argv[sys.argv.index("--") + 1]
into = None  # the collection new objects go to


# --- Paint ------------------------------------------------------------------------------------

def paint(name, colour, glow=0.0):
    """A material by its picked colour (sRGB, "rrggbb"); glow above 0 is a light: a lamp, a lit window."""
    material = bpy.data.materials.get(name)
    if material is None:
        rgb = [(int(colour[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)]
        material = bpy.data.materials.new(name)
        material.use_nodes = True
        shader = material.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*rgb, 1)
        shader.inputs["Roughness"].default_value = 0.7
        shader.inputs["Emission Color"].default_value = (*rgb, 1)
        shader.inputs["Emission Strength"].default_value = glow
        material.diffuse_color = (*rgb, 1)
    return material


PAINTS = dict(cream="efe3c8", white="f4efe2", red="c23a2b", teal="1f7f83", navy="21476b", wood="9a6238", plank="c08a55",
              dark="4b3226", rope="cdb68a", iron="3a4350", steel="8793a0", slate="4d6479", tile="b9512f", tile2="8c3b2a",
              stone="8f9296", stone2="70767f", stone3="a9a79f", rock="4a5263", rock2="3b4254", rock3="5c6473", weed="4d6b4a",
              grass="5d8a4c", leaf="2f6b4f", leaf2="3c7f58", coat="f2b51d", skin="e2a77c", boot="2f3a45", canvas="e8d2a6",
              rust="b4482f", rust2="98351f", brass="d6a23c", ochre="d99a3b", pink="cf7c6a", blue="5b8fb0", mint="86b29a",
              black="22262e", moss="6f8b4d", feather="262b3a", feather2="3a4157", snowy="fbf6ea", bill="f0702a", bill2="f6b13c", bill3="4a5a78",
              scarf="d8402f", scarf2="f4e3c0", shell="9a5636", shell2="b8743f", shell3="743f33", shell_dark="55291c", shell2_dark="6e3c22", shell3_dark="3f1f1d", shell_light="b87046", shell2_light="d6995c", shell3_light="93564a",
              belly="d8c08c", belly2="bf9f6c", belly3="a98554", seam="5a4130", groove="27352f", hide="4c827c", hide2="32605f",
              hide3="86b09b", claw="d9cba6", stem="b9c9c4", gill="7fd8d0", cap="2f6f8f", cap2="3f93a6", night2="29497c", pale="c4d3dc", petal="f3a6b8", bark="6a4a35")
GLOWS = dict(lamp=("ffc65a", 1.0), window=("ffb347", 0.8), port=("ff5a3c", 1.0), starboard=("54e0a0", 1.0), lens=("fff1c4", 1.0), rim=("7ff5e6", 0.5), spot=("a8fff0", 0.8), iris=("ffb63d", 1.0))


def material(name):
    return paint(name, GLOWS[name][0], GLOWS[name][1]) if name in GLOWS else paint(name, PAINTS[name])


# --- Shapes -----------------------------------------------------------------------------------

def thing(name, verts, faces, colour, at=(0, 0, 0), turn=(0, 0, 0), bevel=0.0, segments=2, smooth=True, colours=None, solid=0.0):
    """An object of a mesh; colours names each face's paint where they differ."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    names = [colour] if colours is None else sorted(set(colours))
    for paint_name in names:
        mesh.materials.append(material(paint_name))
    if colours is not None:
        for polygon, paint_name in zip(mesh.polygons, colours):
            polygon.material_index = names.index(paint_name)
    mesh.validate()
    lump = bmesh.new()
    lump.from_mesh(mesh)
    if solid == 0.0:
        bmesh.ops.recalc_face_normals(lump, faces=lump.faces)
    lump.to_mesh(mesh)
    lump.free()
    if smooth:
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(38))
    made = bpy.data.objects.new(name, mesh)
    made.location, made.rotation_euler = at, turn
    into.objects.link(made)
    if solid:
        modifier = made.modifiers.new("Thickness", "SOLIDIFY")
        modifier.thickness, modifier.offset = solid, 0
    if bevel:
        modifier = made.modifiers.new("Edges", "BEVEL")
        modifier.width, modifier.segments, modifier.limit_method = bevel, segments, "ANGLE"
    return made


def box(name, size, at, colour, bevel=0.03, turn=(0, 0, 0), taper=1.0):
    x, y, z = (s / 2 for s in size)
    verts = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z)] + [(a * taper, b * taper, z) for a, b in ((-x, -y), (x, -y), (x, y), (-x, y))]
    return thing(name, verts, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], colour, at, turn, bevel)


def lathe(name, profile, colour, at=(0, 0, 0), sides=20, turn=(0, 0, 0), colours=None, bevel=0.0):
    """A turned shape: profile is (radius, height) from below; colours one for each ring of faces."""
    verts, faces, painted = [], [], []
    for r, z in profile:
        verts += [(r * math.cos(TAU * i / sides), r * math.sin(TAU * i / sides), z) for i in range(sides)]
    for k in range(len(profile) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((k * sides + i, k * sides + j, (k + 1) * sides + j, (k + 1) * sides + i))
            painted.append(colours[k] if colours else colour)
    for k in (0, len(profile) - 1):
        if profile[k][0] > 0.001:
            faces.append(tuple(range(k * sides, (k + 1) * sides)))
            painted.append(painted[-1] if k else painted[0])
    return thing(name, verts, faces, colour, at, turn, bevel, colours=painted)


def tube(name, points, radius, colour, sides=6, closed=False, thin=None, mirrored=False):
    """A round bar along points; thin is the radius at its end. Mirrored, it begins at the middle (x = 0) and goes to both sides, in one piece."""
    points = [Vector(p) for p in points]
    if mirrored:
        points = [Vector((-p.x, p.y, p.z)) for p in points[:0:-1]] + points
    verts, faces, count = [], [], len(points)
    side = None
    for k, p in enumerate(points):
        ahead = points[(k + 1) % count] - p if k + 1 < count or closed else p - points[k - 1]
        behind = p - points[k - 1] if k or closed else ahead
        way = (ahead.normalized() + behind.normalized()).normalized()
        if side is None:
            side = way.orthogonal().normalized()
        side = (side - way * side.dot(way)).normalized()
        up = way.cross(side)
        r = radius if thin is None else radius + (thin - radius) * (abs(2 * k / (count - 1) - 1) if mirrored else k / max(count - 1, 1))
        verts += [p + (side * math.cos(TAU * i / sides) + up * math.sin(TAU * i / sides)) * r for i in range(sides)]
    for k in range(count if closed else count - 1):
        n = (k + 1) % count
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((k * sides + i, k * sides + j, n * sides + j, n * sides + i))
    if not closed:
        faces += [tuple(range(sides)), tuple(range((count - 1) * sides, count * sides))]
    return thing(name, verts, faces, colour)


def ring(centre, radius, count=16, up=(0, 0, 1)):
    centre, up = Vector(centre), Vector(up).normalized()
    side = up.orthogonal().normalized()
    other = up.cross(side)
    return [centre + (side * math.cos(TAU * i / count) + other * math.sin(TAU * i / count)) * radius for i in range(count)]


def sheet(name, rows, colour, thick=0.03):
    """A cloth or a skin through rows of points."""
    wide = len(rows[0])
    faces = [(r * wide + i, r * wide + i + 1, (r + 1) * wide + i + 1, (r + 1) * wide + i) for r in range(len(rows) - 1) for i in range(wide - 1)]
    return thing(name, [p for row in rows for p in row], faces, colour, solid=thick)


def ball(name, radius, at, colour, scale=(1, 1, 1), sides=14):
    rings = sides // 2
    made = lathe(name, [(max(radius * math.sin(math.pi * k / rings), 0.0005), -radius * math.cos(math.pi * k / rings)) for k in range(rings + 1)], colour, at, sides)
    made.scale = scale
    return made


# --- Boats ------------------------------------------------------------------------------------

class Hull:
    """A clinker hull: planks that overlap, each a paint of its own, its sheer rising to bow and stern."""

    def __init__(self, length, beam, height, planks, stern=0.62, rise=0.42, draught=0.35):
        self.length, self.beam, self.height, self.stern, self.rise, self.draught = length, beam, height, stern, rise, draught
        rows, count, faces, painted = [], 22, [], []
        for lap in range(len(planks)):
            low, high = lap / len(planks), (lap + 1) / len(planks) + 0.02
            for edge, out in ((low, 0.055 * beam / 2.2), (high, 0.0)):
                rows.append([self.at(k / (count - 1), edge, out) for k in range(count)])
        for side in (1, -1):
            base = 0 if side == 1 else len(rows) * count
            for r in range(len(rows) - 1):
                for k in range(count - 1):
                    a = base + r * count + k
                    face = (a, a + 1, a + count + 1, a + count)
                    faces.append(face if side == 1 else face[::-1])
                    painted.append(planks[r // 2])
        verts = [Vector((p.x * side, p.y, p.z)) for side in (1, -1) for row in rows for p in row]
        # The transom: the two sides' last points joined.
        span = len(rows) * count
        for r in range(len(rows) - 1):
            faces.append((r * count, (r + 1) * count, span + (r + 1) * count, span + r * count))
            painted.append(planks[r // 2])
        thing("hull", verts, faces, planks[0], colours=painted, solid=0.05)
        for side in (1, -1):
            tube("gunwale", [self.at(k / 21, 1.0, 0.03, side) + Vector((0, 0, 0.02)) for k in range(22)], 0.055, "plank", 6)
        tube("stem", [(0, length / 2 * (0.86 + 0.14 * t) + 0.02, -draught * (1 - t) + (height + rise + 0.18) * t) for t in (0, 0.25, 0.5, 0.75, 1)], 0.07, "wood", 6)
        a, b = self.at(0, 1, 0), self.at(0, 1, 0, -1)
        tube("stern rail", [a, (a + b) / 2 + Vector((0, 0, 0.04)), b], 0.055, "plank")

    def sheer(self, t):
        return self.height + self.rise * (max(0.0, (t - 0.35) / 0.65) ** 2.2 + 0.35 * max(0.0, (0.35 - t) / 0.35) ** 2)

    def half(self, t):
        """Half its breadth at the gunwale, from the stern (0) to the bow (1)."""
        aft = self.stern + (1 - self.stern) * math.sin(min(t / 0.45, 1.0) * math.pi / 2)
        fore = 1.0 if t < 0.45 else max(1 - ((t - 0.45) / 0.55) ** 2.3, 0.0)
        return self.beam / 2 * aft * fore

    def at(self, t, up, out=0.0, side=1):
        """A point of its skin: t from stern to bow, up from the keel (0) to the gunwale (1)."""
        full = math.sin(min(up * 1.12, 1.0) * math.pi / 2) ** 0.62 if up > 0 else 0.0
        reach = self.length / 2 * (1 - 0.14 * (1 - up) * (t > 0.5) * ((t - 0.5) * 2) ** 2)
        width = self.half(t)
        return Vector((side * max(width * full + out * min(width * 4, 1.0), 0.0), -self.length / 2 + t * (self.length / 2 + reach), -self.draught + (self.sheer(t) + self.draught) * up))

    def deck(self, height, start, end, colour, boards=7):
        """Planks across the hull at a height above the sea."""
        for i in range(boards):
            low, high = start + (end - start) * i / boards, start + (end - start) * (i + 1) / boards
            verts = []
            for t in (low, high - 0.004):
                up = (height + self.draught) / (self.sheer(t) + self.draught)
                edge = self.at(t, min(up, 1.0), -0.03)
                verts += [(-edge.x, edge.y, height), (edge.x, edge.y, height)]
            thing("board", verts, [(0, 1, 3, 2)], colour, solid=0.05)

    def bench(self, t, height, colour="plank"):
        up = (height + self.draught) / (self.sheer(t) + self.draught)
        edge = self.at(t, up, -0.02)
        box("bench", (edge.x * 2, 0.3, 0.06), (0, edge.y, height), colour, 0.015)


def lantern(at, size=1.0):
    """A ship's lamp: a brass foot and cap, the light between them, a handle."""
    x, y, z = at
    s = 0.17 * size
    lathe("lamp foot", [(s * 1.05, 0), (s * 1.05, s * 0.3), (s * 0.8, s * 0.45)], "brass", at, 10)
    lathe("lamp light", [(s * 0.72, s * 0.4), (s * 0.95, s * 1.1), (s * 0.72, s * 1.9)], "lamp", at, 10)
    lathe("lamp cap", [(s * 1.1, s * 1.85), (s * 0.95, s * 2.1), (s * 0.35, s * 2.6), (s * 0.3, s * 2.9)], "brass", at, 10)
    tube("lamp handle", ring((x, y, z + s * 3.2), s * 0.45, 8, (1, 0, 0)), s * 0.1, "brass", 4, True)


def sailor(at, facing=0.0, coat="navy", arm=0.6):
    """In oilskins, a hand on the tiller or an oar."""
    where = Matrix.Translation(at) @ Matrix.Rotation(facing, 4, "Z")
    before = set(into.objects)
    lathe("coat", [(0.24, 0), (0.25, 0.1), (0.2, 0.42), (0.15, 0.62), (0.08, 0.68)], coat, (0, 0, 0.12), 12)
    for side in (1, -1):
        lathe("boot", [(0.085, 0), (0.09, 0.2)], "boot", (0.1 * side, 0.02, 0), 8)
        tube("sleeve", [(0.15 * side, 0, 0.7), (0.25 * side, 0.1, 0.55), (0.2 * side, 0.18 + 0.18 * arm, 0.5 + 0.12 * arm)], 0.065, coat, 7)
        ball("hand", 0.06, (0.2 * side, 0.21 + 0.18 * arm, 0.51 + 0.12 * arm), "skin", sides=8)
    ball("head", 0.155, (0, 0.02, 0.93), "skin", (1, 1, 1.05), 12)
    ball("beard", 0.13, (0, 0.07, 0.86), "white", (1, 0.8, 0.9), 10)
    lathe("sou'wester", [(0.25, -0.02), (0.24, 0.02), (0.165, 0.06), (0.14, 0.17), (0.06, 0.22), (0.001, 0.225)], coat, (0, -0.02, 0.98), 12, turn=(0.12, 0, 0))
    ball("nose", 0.035, (0, 0.18, 0.94), "pink", sides=8)
    for made in set(into.objects) - before:
        made.matrix_world = where @ Matrix.LocRotScale(made.location, made.rotation_euler, made.scale)


def sail(name, corners, belly, colour, seams=5, tail=None):
    """A sail between four corners (tack, clew, peak, throat), full of wind, with its seams as bands."""
    tack, clew, peak, throat = (Vector(c) for c in corners)
    rows, across = [], 10
    for r in range(13):
        v = r / 12
        low, high = tack.lerp(throat, v), clew.lerp(peak, v)
        row = []
        for i in range(across + 1):
            u = i / across
            p = low.lerp(high, u)
            p.x += belly * math.sin(math.pi * u ** 0.8) * math.sin(math.pi * (0.12 + 0.8 * v))
            row.append(p)
        rows.append(row)
    wide = across + 1
    faces, painted = [], []
    for r in range(12):
        for i in range(across):
            faces.append((r * wide + i, r * wide + i + 1, (r + 1) * wide + i + 1, (r + 1) * wide + i))
            painted.append(colour if (r // 3) % 2 == 0 or tail is None else tail)
    return thing(name, [p for row in rows for p in row], faces, colour, colours=painted, solid=0.03)


def dinghy():
    hull = Hull(4.4, 1.9, 0.62, ["dark", "teal", "teal", "white", "teal"])
    hull.deck(0.16, 0.04, 0.86, "plank", 9)
    hull.bench(0.2, 0.46), hull.bench(0.52, 0.46), hull.bench(0.76, 0.5)
    tube("mast", [(0, 0.5, 0.1), (0, 0.48, 1.8), (0, 0.42, 3.9)], 0.07, "wood", 8, thin=0.04)
    tube("yard", [(0.06, 0.95, 2.9), (0.06, -1.35, 4.15)], 0.045, "wood", 6)
    tube("boom", [(0.06, 0.6, 1.2), (0.12, -1.7, 1.15)], 0.04, "wood", 6)
    sail("sail", [(0.08, 0.6, 1.27), (0.12, -1.6, 1.22), (0.08, -1.3, 4.08), (0.08, 0.9, 2.88)], 0.42, "rust", tail="rust2")
    tube("stay", [(0, 0.42, 3.8), (0, 2.25, 1.15)], 0.014, "rope", 4)
    tube("sheet", [(0.12, -1.65, 1.15), (0.1, -1.95, 0.75)], 0.014, "rope", 4)
    tube("lamp pole", [(0, 1.95, 0.8), (0, 2.3, 1.5), (0, 2.55, 1.55)], 0.03, "iron", 6)
    lantern((0, 2.55, 0.98), 1.25)
    sailor((0, -1.35, 0.42), 0.0, "navy")
    tube("tiller", [(0, -2.15, 0.78), (0, -1.05, 0.95)], 0.03, "wood")
    box("rudder", (0.06, 0.3, 1.0), (0, -2.3, 0.3), "wood", 0.02)
    lathe("basket", [(0.2, 0), (0.26, 0.24), (0.24, 0.25), (0.18, 0.05)], "ochre", (0.32, 0.1, 0.2), 12)
    for k in range(5):
        ball("fish", 0.1, (0.26 + 0.05 * k * (k % 2), 0.02 + 0.04 * k, 0.44 + 0.01 * k), "steel", (0.45, 1.5, 0.4), 8)
    tube("oar", [(-0.5, -1.6, 0.66), (-0.42, 1.5, 0.74)], 0.03, "plank")
    box("blade", (0.05, 0.6, 0.16), (-0.41, 1.75, 0.74), "plank", 0.02)
    tube("coil", ring((0.1, 1.45, 0.3), 0.16, 12) , 0.04, "rope", 6, True)
    tube("coil", ring((0.1, 1.45, 0.37), 0.13, 12), 0.04, "rope", 6, True)


def trawler():
    hull = Hull(6.6, 2.7, 0.95, ["rust2", "red", "red", "red", "white"], stern=0.74, rise=0.62, draught=0.5)
    hull.deck(0.55, 0.03, 0.9, "plank", 13)
    # The wheelhouse, its windows lit.
    box("house", (1.5, 1.7, 1.35), (0, -0.95, 1.22), "white", 0.07, taper=0.95)
    box("skirting", (1.56, 1.76, 0.22), (0, -0.95, 0.66), "navy", 0.03)
    box("roof", (1.78, 2.05, 0.13), (0, -0.92, 1.95), "navy", 0.05)
    for x in (-0.36, 0.36):
        box("window frame", (0.56, 0.06, 0.56), (x, -0.11, 1.45), "wood", 0.02)
        box("window", (0.42, 0.06, 0.42), (x, -0.09, 1.45), "window", 0.02)
    for side in (1, -1):
        for y in (-0.6, -1.3):
            box("window frame", (0.06, 0.5, 0.5), (0.735 * side, y, 1.45), "wood", 0.02)
            box("window", (0.06, 0.37, 0.37), (0.75 * side, y, 1.45), "window", 0.02)
        tube("lifebuoy", ring((0.78 * side, -0.95, 0.98), 0.2, 14, (1, 0, 0)), 0.055, "rust", 7, True)
    lathe("funnel", [(0.2, 0), (0.19, 0.5), (0.19, 0.51), (0.18, 0.72), (0.23, 0.74), (0.23, 0.84), (0.14, 0.84)], "red", (0, -1.45, 1.98), 16,
          colours=["red", "white", "white", "black", "black", "black"])
    # A mast with its derrick, the net's drum, crates of fish.
    tube("mast", [(0, 0.75, 0.55), (0, 0.72, 3.9)], 0.085, "wood", 8, thin=0.05)
    tube("derrick", [(0, 0.8, 1.0), (0.1, 2.2, 2.7)], 0.05, "wood", 6)
    tube("derrick stay", [(0, 0.72, 3.8), (0.1, 2.2, 2.7)], 0.016, "rope", 4)
    for side in (1, -1):
        edge = hull.at(0.45, 1, 0, side)
        tube("shroud", [(0, 0.72, 3.6), edge], 0.016, "rope", 4)
    tube("forestay", [(0, 0.72, 3.8), (0, 3.2, 1.75)], 0.016, "rope", 4)
    tube("hook", [(0.1, 2.2, 2.7), (0.1, 2.2, 1.7)], 0.014, "rope", 4)
    box("net", (0.75, 0.6, 0.42), (0.1, 2.05, 0.82), "leaf", 0.16)
    for k in range(6):
        ball("float", 0.075, (0.1 + 0.36 * math.cos(k * 1.05), 2.05 + 0.3 * math.sin(k * 1.05), 0.95 + 0.06 * (k % 2)), "ochre", sides=8)
    lantern((0, 0.74, 3.9), 1.6)
    tube("bow lamp pole", [(0, 3.1, 1.5), (0, 3.25, 2.1)], 0.035, "iron")
    lantern((0, 3.25, 2.05), 1.1)
    for k, (x, y, z) in enumerate([(-0.65, 0.25, 0.72), (-0.62, 0.72, 0.72), (-0.64, 0.45, 1.0)]):
        box("crate", (0.5, 0.42, 0.26), (x, y, z), "plank", 0.02, (0, 0, 0.12 * k))
    lathe("barrel", [(0.17, 0), (0.21, 0.2), (0.21, 0.32), (0.17, 0.52)], "wood", (0.72, 0.35, 0.57), 14, colours=["iron", "wood", "iron"])
    for side in (1, -1):
        for t in (0.22, 0.42, 0.62):
            p = hull.at(t, 0.84, 0.08, side)
            tube("fender", ring(p + Vector((0.05 * side, 0, -0.08)), 0.17, 12, (1, 0, 0)), 0.07, "black", 7, True)
        for t in (0.72, 0.8, 0.88, 0.95):
            p = hull.at(t, 1, 0, side)
            tube("rail post", [p, p + Vector((0, 0, 0.42))], 0.022, "white")
        tube("rail", [hull.at(0.7 + 0.29 * k / 6, 1, 0, side) + Vector((0, 0, 0.42)) for k in range(7)], 0.024, "white")
    box("port lamp", (0.1, 0.16, 0.14), (-0.88, -0.2, 2.06), "port", 0.03)
    box("starboard lamp", (0.1, 0.16, 0.14), (0.88, -0.2, 2.06), "starboard", 0.03)
    sailor((-0.5, 1.2, 0.58), 0.3, "navy")


def sloop():
    hull = Hull(5.6, 2.0, 0.72, ["navy", "navy", "navy", "ochre", "white"], stern=0.55, rise=0.55, draught=0.45)
    hull.deck(0.5, 0.05, 0.9, "plank", 12)
    box("cabin", (1.05, 1.9, 0.5), (0, 0.15, 0.78), "white", 0.1, taper=0.9)
    box("cabin roof", (1.14, 2.0, 0.08), (0, 0.15, 1.06), "wood", 0.035)
    for side in (1, -1):
        for y in (-0.45, 0.15, 0.75):
            lathe("porthole frame", [(0.15, 0), (0.15, 0.05)], "brass", (0.49 * side, y, 0.82), 14, (0, math.pi / 2 * side, 0))
            lathe("porthole", [(0.105, 0), (0.105, 0.07)], "window", (0.49 * side, y, 0.82), 14, (0, math.pi / 2 * side, 0))
    tube("mast", [(0, 0.95, 0.5), (0, 0.9, 5.6)], 0.075, "wood", 8, thin=0.035)
    tube("boom", [(0.04, 0.8, 1.5), (0.18, -2.5, 1.4)], 0.05, "wood", 6)
    tube("gaff", [(0.04, 0.8, 3.7), (0.12, -1.6, 4.8)], 0.042, "wood", 6)
    sail("mainsail", [(0.05, 0.75, 1.58), (0.18, -2.35, 1.48), (0.12, -1.55, 4.72), (0.05, 0.75, 3.68)], 0.5, "canvas", tail="cream")
    sail("jib", [(0.02, 3.25, 1.5), (0.35, 1.05, 1.45), (0.03, 0.98, 4.55), (0.01, 1.02, 4.62)], 0.38, "rust", tail="rust")
    tube("bowsprit", [(0, 2.2, 1.12), (0, 3.45, 1.5)], 0.055, "wood", 7, thin=0.035)
    tube("forestay", [(0, 0.9, 5.2), (0, 3.4, 1.5)], 0.014, "rope", 4)
    tube("backstay", [(0, 0.9, 5.4), (0, -2.65, 1.0)], 0.014, "rope", 4)
    tube("pennant pole", [(0, 0.9, 5.6), (0, 0.9, 5.95)], 0.018, "wood")
    sheet("pennant", [[(0, 0.9 - 0.1 * i, 5.9 - 0.01 * i + 0.03 * math.sin(i * 1.3)) for i in range(8)],
                      [(0.02 * math.sin(i), 0.9 - 0.1 * i, 5.72 + 0.02 * i + 0.03 * math.sin(i * 1.3)) for i in range(8)]], "red", 0.012)
    tube("lamp pole", [(0, 2.35, 1.2), (0, 2.65, 1.9)], 0.028, "iron")
    lantern((0, 2.65, 1.85), 1.25)
    sailor((0, -1.75, 0.52), 0.0, "red")
    tube("wheel", ring((0, -1.25, 1.12), 0.27, 16, (0, 1, 0)), 0.03, "wood", 6, True)
    for k in range(4):
        way = Vector((math.cos(k * math.pi / 4), 0, math.sin(k * math.pi / 4))) * 0.36
        tube("spoke", [Vector((0, -1.25, 1.12)) - way, Vector((0, -1.25, 1.12)) + way], 0.018, "wood", 5)
    tube("wheel stand", [(0, -1.18, 0.5), (0, -1.2, 1.12)], 0.06, "wood")


# --- Rock -------------------------------------------------------------------------------------

def wrapped(points):
    """The convex hull of points, as triangles: each point outside it so far takes the place of the faces it sees."""
    a = 0
    b = max(range(len(points)), key=lambda i: (points[i] - points[a]).length)
    c = max(range(len(points)), key=lambda i: (points[i] - points[a]).cross(points[b] - points[a]).length)
    way = (points[b] - points[a]).cross(points[c] - points[a])
    d = max(range(len(points)), key=lambda i: abs((points[i] - points[a]).dot(way)))
    middle = (points[a] + points[b] + points[c] + points[d]) / 4
    def outward(i, j, k):
        return (i, j, k) if (points[j] - points[i]).cross(points[k] - points[i]).dot(points[i] - middle) > 0 else (i, k, j)
    faces = [outward(*f) for f in ((a, b, c), (a, b, d), (a, c, d), (b, c, d))]
    for n, p in enumerate(points):
        if n in (a, b, c, d):
            continue
        seen = [f for f in faces if (points[f[1]] - points[f[0]]).cross(points[f[2]] - points[f[0]]).dot(p - points[f[0]]) > 1e-6]
        edges = {(f[i], f[(i + 1) % 3]) for f in seen for i in range(3)}
        faces = [f for f in faces if f not in seen] + [(i, j, n) for i, j in edges if (j, i) not in edges]
    return faces


def shard(rng, at, width, height, colour, lean=(0, 0), bevel=0.09):
    """A rock as if split: the hull of points in a tall lump, its edges a little worn."""
    points = []
    for _ in range(26):
        a, u = rng.random() * TAU, rng.random()
        r = width * (0.35 + 0.65 * rng.random()) * (1 - 0.62 * u ** 1.4)
        points.append(Vector((math.cos(a) * r + lean[0] * u * height, math.sin(a) * r + lean[1] * u * height, -0.9 + (height + 0.9) * u)))
    lump = bmesh.new()
    corners = [lump.verts.new(p) for p in points]
    for face in wrapped(points):
        lump.faces.new([corners[i] for i in face])
    bmesh.ops.delete(lump, geom=[v for v in lump.verts if not v.link_faces], context="VERTS")
    bmesh.ops.dissolve_limit(lump, angle_limit=0.16, verts=lump.verts, edges=lump.edges)
    lump.verts.index_update()
    verts, faces = [v.co.copy() for v in lump.verts], [[v.index for v in f.verts] for f in lump.faces]
    lump.free()
    return thing("rock", verts, faces, colour, at, bevel=bevel, segments=2)


def reef(seed, shards, reach, height):
    rng = random.Random(seed)
    for k in range(shards):
        a, far = TAU * k / shards + rng.random() * 0.8, reach * (0.0 if k == 0 else 0.35 + 0.65 * rng.random())
        tall = height * (1.0 if k == 0 else 0.75 - 0.55 * far / reach) * (0.75 + 0.5 * rng.random())
        shard(rng, (math.cos(a) * far, math.sin(a) * far, 0), 0.9 + 0.6 * rng.random(), tall, ("rock", "rock2", "rock3")[k % 3], (0.22 * math.cos(a) * (k > 0), 0.22 * math.sin(a) * (k > 0)))
    for k in range(9):
        a = rng.random() * TAU
        far = reach * (0.9 + 0.35 * rng.random())
        shard(rng, (math.cos(a) * far, math.sin(a) * far, 0), 0.25 + 0.3 * rng.random(), 0.2 + 0.35 * rng.random(), "weed" if k % 3 == 0 else "rock2", bevel=0.04)


# --- The coast --------------------------------------------------------------------------------

def gabled(at, size, wall, roof, turn=0.0, floors=1, rng=None):
    """A house: plaster, a tiled roof with its courses, lit windows with frames, a door, a chimney."""
    wide, deep, high = size
    where = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z")
    before = set(into.objects)
    peak = wide * 0.52
    x, y = wide / 2, deep / 2
    verts = [(-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0), (-x, -y, high), (x, -y, high), (x, y, high), (-x, y, high), (0, -y, high + peak), (0, y, high + peak)]
    thing("walls", verts, [(0, 3, 2, 1), (0, 1, 5, 8, 4), (2, 3, 7, 9, 6), (1, 2, 6, 5), (3, 0, 4, 7), (4, 8, 9, 7), (5, 6, 9, 8)], wall, bevel=0.04)
    box("footing", (wide + 0.12, deep + 0.12, 0.3), (0, 0, 0.12), "stone2", 0.04)
    courses, slope = 7, math.atan2(peak, x)
    long = math.hypot(peak, x) + 0.34
    for side in (1, -1):
        for k in range(courses):
            mid = (k + 0.5) / courses * long
            box("tiles", (long / courses * 1.32, deep + 0.42, 0.075), (side * mid * math.cos(slope), 0, high + peak + 0.07 - mid * math.sin(slope)), roof if k % 2 else roof, 0.02,
                (0, side * (slope - 0.07), 0))
    box("ridge", (0.2, deep + 0.48, 0.13), (0, 0, high + peak + 0.1), "tile2", 0.05)
    for floor in range(floors):
        level = high * (floor + 0.55) / floors
        for end in (1, -1):
            for px in ((-wide * 0.24, wide * 0.24) if floor or end < 0 else (wide * 0.24,)):
                box("window frame", (0.56, 0.08, 0.66), (px, y * end, level), "white", 0.02)
                box("window", (0.42, 0.1, 0.52), (px, y * end, level), "window", 0.01)
                box("bar", (0.04, 0.13, 0.52), (px, y * end, level), "white", 0.01)
                box("bar", (0.42, 0.13, 0.04), (px, y * end, level), "white", 0.01)
                box("sill", (0.66, 0.2, 0.06), (px, (y + 0.04) * end, level - 0.36), "stone3", 0.015)
        for side in (1, -1):
            for py in (-deep * 0.24, deep * 0.24):
                box("window frame", (0.08, 0.5, 0.6), (x * side, py, level), "white", 0.02)
                box("window", (0.1, 0.38, 0.46), (x * side, py, level), "window", 0.01)
                box("bar", (0.13, 0.04, 0.46), (x * side, py, level), "white", 0.01)
    box("door frame", (0.72, 0.1, 1.12), (-wide * 0.2, y, 0.6), "white", 0.02)
    box("door", (0.56, 0.13, 1.0), (-wide * 0.2, y, 0.56), "teal", 0.02)
    ball("knob", 0.045, (-wide * 0.2 + 0.18, y + 0.08, 0.55), "brass", sides=8)
    box("attic window", (0.34, 0.1, 0.34), (0, y + 0.01, high + peak * 0.38), "window", 0.02)
    box("chimney", (0.42, 0.42, 1.0), (wide * 0.22, -deep * 0.2, high + peak * 0.8), "stone", 0.04)
    box("chimney cap", (0.54, 0.54, 0.12), (wide * 0.22, -deep * 0.2, high + peak * 0.8 + 0.52), "stone2", 0.03)
    lathe("pot", [(0.13, 0), (0.11, 0.24)], "tile", (wide * 0.22, -deep * 0.2, high + peak * 0.8 + 0.56), 10)
    for made in set(into.objects) - before:
        made.matrix_world = where @ Matrix.LocRotScale(made.location, made.rotation_euler, made.scale)


def pine(rng, at, height):
    x, y, z = at
    tube("trunk", [(x, y, z), (x, y, z + height * 0.4)], 0.11, "dark")
    for k in range(5):
        u = k / 5
        r = height * 0.27 * (1 - u) ** 0.85 + 0.08
        low = z + height * (0.2 + 0.72 * u)
        lathe("boughs", [(r, 0), (r * 0.94, 0.05), (r * 0.42, height * 0.2), (0.02, height * 0.3)], "leaf" if k % 2 else "leaf2", (x, y, low), 9, (rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), rng.random()))


def lamp_post(at, light="lamp", height=1.9):
    x, y, z = at
    lathe("post foot", [(0.13, 0), (0.12, 0.2), (0.05, 0.3)], "iron", at, 10)
    tube("post", [at, (x, y, z + height)], 0.045, "iron", 8)
    lathe("post light", [(0.09, 0), (0.15, 0.16), (0.12, 0.34)], light, (x, y, z + height), 10)
    lathe("post cap", [(0.2, 0), (0.12, 0.1), (0.03, 0.2)], "iron", (x, y, z + height + 0.33), 10)


def lighthouse():
    """On its rock: a banded tower, its gallery and lantern room, the keeper's cottage, steps to a jetty."""
    rng = random.Random(7)
    for k in range(17):
        a = TAU * k / 17 + rng.random() * 0.25
        far = 3.7 + 1.5 * rng.random()
        shard(rng, (math.cos(a) * far * 1.15, math.sin(a) * far, 0), 1.35 + 0.7 * rng.random(), 1.4 + 1.0 * rng.random(), ("rock", "rock3", "rock2")[k % 3], (-0.12 * math.cos(a), -0.12 * math.sin(a)))
    for k in range(14):
        a = TAU * k / 14 + rng.random() * 0.4
        shard(rng, (math.cos(a) * 6.6, math.sin(a) * 5.7, 0), 0.4 + 0.5 * rng.random(), 0.3 + 0.6 * rng.random(), ("rock2", "weed")[k % 2], bevel=0.05)
    lathe("ground", [(4.5, 1.2), (4.2, 1.95), (3.6, 2.15), (0.01, 2.2)], "grass", (0, 0, 0), 26, colours=["rock3", "moss", "grass"])
    lathe("base", [(1.95, 0), (1.95, 0.35), (1.8, 0.45), (1.72, 0.8)], "stone3", (0, 0, 2.05), 28, colours=["stone", "stone2", "stone3"])
    high, bands = 8.6, 5
    profile, painted = [], []
    for k in range(bands * 4 + 1):
        u = k / (bands * 4)
        profile.append((1.55 - 0.62 * u ** 0.8, 0.75 + high * u))
        painted.append("red" if (k // 4) % 2 else "white")
    lathe("tower", profile, "white", (0, 0, 2.05), 32, colours=painted[:-1])
    top = 2.05 + 0.75 + high
    lathe("collar", [(0.94, 0), (1.35, 0.35), (1.62, 0.42), (1.62, 0.56), (1.0, 0.58)], "stone3", (0, 0, top - 0.42), 32)
    for k in range(16):
        a = TAU * k / 16
        c, s = math.cos(a), math.sin(a)
        tube("baluster", [(1.52 * c, 1.52 * s, top + 0.12), (1.52 * c, 1.52 * s, top + 0.82)], 0.026, "iron")
        if k % 2:
            tube("bracket", [(0.98 * c, 0.98 * s, top - 0.7), (1.5 * c, 1.5 * s, top - 0.02)], 0.05, "iron")
    for level in (0.45, 0.82):
        tube("railing", ring((0, 0, top + level), 1.52, 32), 0.032, "iron", 6, True)
    lathe("lantern foot", [(0.86, 0), (0.86, 0.36), (0.93, 0.4), (0.93, 0.46), (0.8, 0.46)], "red", (0, 0, top + 0.12), 24)
    for k in range(8):
        a = TAU * k / 8
        c, s = math.cos(a), math.sin(a)
        tube("mullion", [(0.82 * c, 0.82 * s, top + 0.55), (0.82 * c, 0.82 * s, top + 1.75)], 0.035, "iron")
    tube("glazing bar", ring((0, 0, top + 1.15), 0.82, 24), 0.022, "iron", 5, True)
    lathe("dome", [(1.02, 0), (1.04, 0.08), (0.95, 0.14), (0.86, 0.36), (0.62, 0.62), (0.3, 0.78), (0.12, 0.82), (0.12, 0.95), (0.001, 1.0)], "red", (0, 0, top + 1.72), 28)
    ball("finial", 0.13, (0, 0, top + 2.8), "brass")
    tube("rod", [(0, 0, top + 2.8), (0, 0, top + 3.7)], 0.024, "iron")
    tube("vane", [(-0.4, 0, top + 3.35), (0.45, 0, top + 3.35)], 0.022, "brass")
    thing("vane tail", [(-0.4, 0, top + 3.2), (-0.7, 0, top + 3.15), (-0.7, 0, top + 3.55), (-0.4, 0, top + 3.5)], [(0, 1, 2, 3)], "brass", solid=0.02)
    # Windows up the tower, toward the camera and the sea, and the door.
    for k, a in enumerate((-math.pi / 2 - 0.35, -math.pi / 2 + 0.45, -math.pi / 2 - 0.1, math.pi / 2)):
        u = (0.24, 0.48, 0.72, 0.4)[k]
        r = 1.55 - 0.62 * u ** 0.8
        z = 2.8 + high * u
        where = (r * math.cos(a), r * math.sin(a), z)
        box("window frame", (0.2, 0.56, 0.84), where, "stone3", 0.05, (0, 0, a))
        box("window", (0.24, 0.36, 0.62), where, "window", 0.03, (0, 0, a))
        box("hood", (0.34, 0.68, 0.1), (where[0], where[1], z + 0.48), "stone3", 0.03, (0, 0, a))
    a = -0.9
    box("porch", (0.7, 1.1, 1.75), (1.75 * math.cos(a), 1.75 * math.sin(a), 2.95), "white", 0.06, (0, 0, a))
    box("door", (0.74, 0.7, 1.4), (1.78 * math.cos(a), 1.78 * math.sin(a), 2.8), "teal", 0.03, (0, 0, a))
    lantern((2.3 * math.cos(a) + 0.35, 2.3 * math.sin(a) + 0.4, 3.35), 1.0)
    gabled((-2.75, -0.55, 2.05), (2.2, 2.7, 1.5), "cream", "tile", 0.35)
    # Steps down to a jetty toward the harbour.
    for k in range(9):
        box("step", (1.0, 0.42, 0.24), (2.9 + 0.33 * k, -2.2 - 0.28 * k, 2.0 - 0.17 * k), "stone3" if k % 2 else "stone", 0.04, (0, 0, -0.86))
    for k in range(9):
        box("jetty plank", (1.4, 0.34, 0.08), (6.1 + 0.3 * k, -4.75 - 0.24 * k, 0.62), "plank" if k % 3 else "wood", 0.02, (0, 0, -0.68 + 0.02 * (k % 3)))
    for k in (0, 4, 8):
        for side in (1, -1):
            p = Vector((6.1 + 0.3 * k, -4.75 - 0.24 * k, 0)) + Vector((0.62, 0.78, 0)) * 0.62 * side
            tube("pile", [(p.x, p.y, -0.8), (p.x, p.y, 1.05)], 0.11, "dark", 8)
    lamp_post((8.6, -6.4, 0.65), "lamp", 1.7)
    for k in range(12):
        a = 1.0 + 3.0 * k / 11
        c, s = 3.75 * math.cos(a), 3.6 * math.sin(a)
        box("picket", (0.09, 0.05, 0.55), (c, s, 2.32), "white", 0.015, (0, 0, a + math.pi / 2))
    tube("fence rail", [(3.75 * math.cos(1.0 + 3.0 * k / 24), 3.6 * math.sin(1.0 + 3.0 * k / 24), 2.42) for k in range(25)], 0.03, "white")
    for x, y, size in ((1.0, 2.6, 0.36), (1.5, 2.3, 0.28), (-0.4, 3.0, 0.4), (3.2, 0.6, 0.3)):
        ball("bush", size, (x, y, 2.25), "leaf2", (1, 1, 0.8), 9)


def lens():
    """The lamp in the lantern room, which the game turns: a Fresnel lens, bright, its rings of brass."""
    lathe("light", [(0.18, -0.42), (0.36, -0.25), (0.42, 0), (0.36, 0.25), (0.18, 0.42)], "lens", (0, 0, 0), 16)
    for z in (-0.3, -0.1, 0.1, 0.3):
        tube("prism", ring((0, 0, z), 0.46 - abs(z) * 0.35, 18), 0.02, "brass", 5, True)


def harbour():
    """The quay at the camera's feet, houses at its right, two moles that hold the harbour mouth."""
    rng = random.Random(21)
    def quay(name, x0, x1, y0, y1, top):
        box(name, (x1 - x0, y1 - y0, top + 1.2), ((x0 + x1) / 2, (y0 + y1) / 2, (top - 1.2) / 2), "stone2", 0.05)
        length = x1 - x0
        for k in range(int(length / 0.95)):
            box("coping", (0.9, 0.7, 0.2), (x0 + 0.5 + 0.95 * k, y1 - 0.25, top + 0.06), rng.choice(("stone", "stone3", "stone")), 0.05, (0, 0, rng.uniform(-0.02, 0.02)))
            for row in range(2):
                box("block", (0.9, 0.2, 0.42), (x0 + 0.5 + 0.95 * k + 0.4 * row, y1 + 0.02, top - 0.32 - 0.48 * row), rng.choice(("stone", "stone2", "stone3")), 0.05)
    quay("quay", -16, 24, -16, -9.5, 1.1)
    # Three piers into the basin.
    for x in (-3.6, 1.4, 6.4):
        for k in range(17):
            box("pier plank", (1.5, 0.36, 0.09), (x + rng.uniform(-0.04, 0.04), -9.3 + 0.4 * k, 0.86), "plank" if rng.random() < 0.7 else "wood", 0.02, (0, 0, rng.uniform(-0.03, 0.03)))
        for k in range(5):
            for side in (1, -1):
                tube("pile", [(x + 0.72 * side, -9.1 + 1.55 * k, -0.9), (x + 0.72 * side, -9.1 + 1.55 * k, 1.18)], 0.12, "dark", 8)
                lathe("pile cap", [(0.14, 0), (0.13, 0.07), (0.02, 0.1)], "rope", (x + 0.72 * side, -9.1 + 1.55 * k, 1.18), 8)
        lamp_post((x - 0.72, -2.9, 1.2), "lamp", 1.6)  # on a pile, out of the way of who walks
    # Houses on the quay at the right, their backs to the hill.
    for k, (x, y, w, d, h, wall, roof, floors) in enumerate([(11.2, -13.2, 3.0, 3.4, 2.7, "ochre", "tile", 2), (15.0, -12.6, 2.7, 3.2, 3.3, "mint", "slate", 2),
                                                            (18.6, -13.3, 3.2, 3.5, 2.5, "pink", "tile", 2), (22.3, -12.4, 2.7, 3.3, 3.5, "blue", "slate", 2)]):
        gabled((x, y, 1.1), (w, d, h), wall, roof, 0.05 * (k % 3 - 1), floors)
    for x in (9.0, 13.1, 17.0, 20.6):
        lamp_post((x, -10.0, 1.15), "lamp", 1.9)
    for x, y in ((-6.5, -10.6), (-1.0, -10.4), (3.9, -10.4)):
        lathe("bollard", [(0.2, 0), (0.17, 0.35), (0.25, 0.42), (0.25, 0.5), (0.1, 0.56)], "iron", (x, y, 1.15), 12)
    for k, (x, y, z) in enumerate([(-8.4, -11.2, 1.45), (-7.6, -11.3, 1.45), (-8.0, -11.2, 2.05), (8.2, -11.6, 1.45), (8.0, -12.4, 1.45)]):
        box("crate", (0.72, 0.62, 0.58), (x, y, z), "plank" if k % 2 else "wood", 0.03, (0, 0, 0.2 * k))
    for x, y in ((-9.6, -11.0), (-10.2, -11.3), (7.2, -11.0)):
        lathe("barrel", [(0.26, 0), (0.32, 0.25), (0.32, 0.5), (0.26, 0.78)], "wood", (x, y, 1.12), 14, colours=["iron", "wood", "iron"])
    # The moles: rubble and a walk on it, a light at each head, red to port and green to starboard.
    for side, x, light in ((1, 11.5, "starboard"), (-1, -10.5, "port")):
        if side == 1:
            for k in range(26):
                y = -9 + 9.4 * k / 26
                shard(rng, (x + rng.uniform(-1.3, 1.5) , y, 0), 0.75 + 0.4 * rng.random(), 0.6 + 0.6 * rng.random(), rng.choice(("rock", "rock3", "rock2")), bevel=0.07)
            box("walk", (1.3, 9.6, 0.4), (x, -4.6, 1.15), "stone", 0.07)
            lathe("head", [(1.3, -0.8), (1.25, 1.3), (1.1, 1.45)], "stone3", (x, 0.6, 0), 20)
            lathe("beacon", [(0.42, 0), (0.34, 1.5), (0.5, 1.55), (0.5, 1.66)], "white", (x, 0.6, 1.42), 16, colours=["leaf2", "white", "white"])
            lathe("beacon light", [(0.2, 0), (0.26, 0.2), (0.2, 0.42)], light, (x, 0.6, 3.08), 12)
            lathe("beacon cap", [(0.36, 0), (0.3, 0.1), (0.05, 0.36)], "leaf2", (x, 0.6, 3.5), 14)


def hills():
    """The land behind the houses at the right, with pines."""
    rng = random.Random(4)
    for k in range(11):
        x = 25 + 2.6 * (k % 4) + rng.uniform(-0.5, 0.5)
        y = -14 + 3.2 * (k // 4) + rng.uniform(-0.6, 0.6)
        shard(rng, (x, y, 0), 2.6, 3.0 + 2.4 * rng.random(), ("rock", "rock3", "rock2")[k % 3], bevel=0.2)
    for k in range(14):
        pine(rng, (24 + 9 * rng.random(), -16.5 + 9.5 * rng.random(), 2.4 + rng.random()), 2.6 + 1.6 * rng.random())


def buoy():
    """At the harbour mouth, rocking: a bell in a cage and a light."""
    lathe("float", [(0.55, -0.4), (0.72, -0.1), (0.72, 0.22), (0.5, 0.34)], "red", (0, 0, 0), 18, colours=["dark", "red", "white"])
    for k in range(4):
        a = TAU * k / 4 + 0.4
        tube("leg", [(0.45 * math.cos(a), 0.45 * math.sin(a), 0.3), (0.16 * math.cos(a), 0.16 * math.sin(a), 1.7)], 0.04, "red")
    lathe("bell", [(0.24, 0), (0.17, 0.12), (0.13, 0.3), (0.02, 0.36)], "brass", (0, 0, 0.8), 14)
    lantern((0, 0, 1.7), 1.2)


def gull():
    """Three parts, for the wings beat."""
    ball("body", 0.16, (0, 0, 0), "white", (0.75, 2.0, 0.8), 10)
    ball("head", 0.095, (0, 0.33, 0.07), "white", sides=9)
    lathe("beak", [(0.03, 0), (0.002, 0.12)], "ochre", (0, 0.4, 0.06), 6, (-math.pi / 2, 0, 0))
    thing("tail", [(-0.05, -0.25, 0), (0.05, -0.25, 0), (0.11, -0.5, 0.02), (-0.11, -0.5, 0.02)], [(0, 1, 2, 3)], "white", solid=0.02)


def wing():
    rows = [[(0.05 + 0.85 * u, (0.14 - 0.16 * u) * (1 - 2 * v) - 0.16 * u * u + 0.12 * u, 0.10 * math.sin(u * 2.4)) for v in (0, 0.5, 1)] for u in (0, 0.2, 0.4, 0.6, 0.8, 1.0)]
    sheet("wing", rows, "white", 0.02)
    sheet("tip", [[(0.9 + 0.22 * u, -0.06 - 0.09 * u + 0.03 * (1 - 2 * v) * (1 - u), 0.07 - 0.05 * u) for v in (0, 0.5, 1)] for u in (0, 0.5, 1.0)], "black", 0.02)


# --- The puffin -------------------------------------------------------------------------------
# Each part lies about its joint, where the game hangs it: the body about the hips, the head about the neck.

def puffin_body():
    lathe("body", [(0.001, -0.09), (0.13, -0.07), (0.235, 0.03), (0.275, 0.17), (0.262, 0.32), (0.2, 0.47), (0.13, 0.56), (0.001, 0.6)], "feather", (0, -0.01, 0), 28)
    ball("breast", 0.255, (0, 0.062, 0.2), "snowy", (0.93, 0.93, 1.12), 26)
    thing("tail", [(-0.09, -0.2, 0.04), (0.09, -0.2, 0.04), (0.13, -0.42, 0.0), (0.05, -0.47, -0.01), (-0.05, -0.47, -0.01), (-0.13, -0.42, 0.0)], [(0, 1, 2, 3, 4, 5)], "feather", solid=0.05, bevel=0.015)
    # A knitted scarf, its rows of two wools.
    for k in range(3):
        tube("scarf", [Vector((p.x, p.y * 1.02 + 0.012, p.z + 0.012 * math.sin(3 * i))) for i, p in enumerate(ring((0, 0, 0.465 + 0.052 * k), 0.193 - 0.018 * k, 20))], 0.043, "scarf2" if k == 1 else "scarf", 8, True)
    ball("knot", 0.062, (-0.12, 0.165, 0.5), "scarf", (1, 0.9, 1.1), 12)
    # A satchel on its strap.
    box("satchel", (0.09, 0.2, 0.16), (0.27, -0.02, 0.12), "wood", 0.03, (0, 0.14, 0))
    box("flap", (0.1, 0.215, 0.09), (0.278, -0.02, 0.165), "plank", 0.03, (0, 0.14, 0))
    ball("buckle", 0.018, (0.335, -0.02, 0.125), "brass", sides=8)
    tube("strap", [(0.25, 0.02, 0.2), (0.17, 0.2, 0.33), (0.0, 0.262, 0.42), (-0.14, 0.17, 0.5), (-0.18, 0.0, 0.52), (-0.05, -0.19, 0.44), (0.12, -0.2, 0.32), (0.25, -0.06, 0.2)], 0.014, "wood", 6)


def puffin_head():
    ball("skull", 0.2, (0, 0.0, 0.14), "feather", (0.98, 1.04, 1.0), 26)
    for side in (1, -1):
        ball("cheek", 0.158, (0.072 * side, 0.045, 0.135), "snowy", (0.86, 0.98, 1.02), 22)
        ball("eye ring", 0.043, (0.17 * side, 0.112, 0.172), "rust", (0.45, 1, 1), 14)
        ball("eye", 0.033, (0.184 * side, 0.117, 0.172), "black", (0.5, 1, 1), 12)
        ball("glint", 0.01, (0.199 * side, 0.128, 0.184), "snowy", sides=8)
        thing("eye mark", [(0.176 * side, 0.09, 0.212), (0.176 * side, 0.142, 0.212), (0.158 * side, 0.112, 0.262)], [(0, 1, 2)], "bill3", solid=0.012)
        ball("rosette", 0.026, (0.082 * side, 0.2, 0.078), "bill2", (0.6, 1, 1.2), 10)
    # The bill: deep, thin and banded, slate, then cream, then orange to the tip.
    def bill(name, low, high, y0, y1, paints):
        verts, faces, colours, count = [], [], [], len(paints)
        for k in range(count + 1):
            u = k / count
            y, top, foot = y0 + (y1 - y0) * u, high(u), low(u)
            half = 0.066 * (1 - u) ** 0.7 + 0.012
            verts += [(-half, y, foot), (half, y, foot), (half, y, (top + foot) / 2), (half * 0.35, y, top), (-half * 0.35, y, top), (-half, y, (top + foot) / 2)]
        for k in range(count):
            for i in range(6):
                j = (i + 1) % 6
                faces.append((k * 6 + i, k * 6 + j, k * 6 + 6 + j, k * 6 + 6 + i)), colours.append(paints[k])
        faces += [tuple(range(6)), tuple(range(count * 6, count * 6 + 6))]
        colours += [paints[0], paints[-1]]
        thing(name, verts, faces, paints[0], colours=colours, bevel=0.008)
    bands = ["bill3", "bill3", "bill2", "bill", "bill", "bill", "bill"]
    bill("upper bill", lambda u: 0.095 - 0.02 * u, lambda u: 0.245 - 0.03 * u - 0.115 * u ** 2.4, 0.165, 0.405, bands)
    bill("lower bill", lambda u: 0.028 + 0.052 * u ** 1.6, lambda u: 0.09 - 0.018 * u, 0.165, 0.37, bands)


def puffin_wing():
    """The right one; its shoulder at 0, hanging down. The game mirrors it."""
    rows = []
    for r in range(9):
        u = r / 8
        chord = 0.135 * math.sin(math.pi * min(0.22 + 0.8 * u, 1.0)) ** 0.7 + 0.012
        rows.append([(0.035 * math.sin(math.pi * u) + 0.012 - 0.02 * abs(v), -0.05 * u ** 2 + chord * v, -0.42 * u) for v in (-1, -0.6, -0.2, 0.2, 0.6, 1)])
    sheet("wing", rows, "feather", 0.035)
    sheet("feathers", [[(p[0] + 0.022, p[1] * 0.8 - 0.012, p[2] * 0.75 - 0.03) for p in row] for row in rows], "feather2", 0.022)


def puffin_foot():
    """Its hip at 0."""
    tube("leg", [(0, 0, 0.03), (0, 0.005, -0.1), (0, 0.0, -0.17)], 0.028, "bill", 8)
    web = [(0, -0.045, -0.185), (0.085, 0.13, -0.2), (0.04, 0.125, -0.196), (0, 0.17, -0.2), (-0.04, 0.125, -0.196), (-0.085, 0.13, -0.2)]
    thing("web", web, [(0, 1, 2, 3, 4, 5)], "bill", solid=0.022, bevel=0.006)
    for x, y in ((0.082, 0.13), (0, 0.168), (-0.082, 0.13)):
        tube("toe", [(0, -0.03, -0.183), (x, y, -0.196)], 0.017, "rust", 6, thin=0.013)


def puffin_scarf():
    """One of the scarf's ends: a length of it from its knot, backward."""
    rows = [[(0.05 * v * (1 + 0.25 * u), -0.13 * u, 0.012 * math.sin(4 * u)) for v in (-1, 0, 1)] for u in (0, 0.25, 0.5, 0.75, 1)]
    faces = [(r * 3 + i, r * 3 + i + 1, r * 3 + i + 4, r * 3 + i + 3) for r in range(4) for i in range(2)]
    thing("scarf end", [p for row in rows for p in row], faces, "scarf", colours=["scarf", "scarf", "scarf", "scarf", "scarf2", "scarf2", "scarf", "scarf"], solid=0.026, bevel=0.006)


# --- The tortoise -----------------------------------------------------------------------------
# It lies as a hill: the shell about the middle of its foot, twenty metres long, its head to +y.

SHELL = (8.6, 10.4, 6.6)  # half its breadth, half its length, its height; the game walks on it (tortoise.gd)


def tortoise_shell(sides=264, rings=46, wood=True):
    rng = random.Random(3)
    # A row along the spine, a ring about it, a ring at the edge, as a tortoise's plates lie.
    seeds = [Vector((0, math.sin(a), math.cos(a))) for a in (-0.95, -0.48, 0, 0.48, 0.95)]
    seeds += [Vector((side * math.cos(0.62), math.sin(b) * 0.9, 0)).normalized() * 0.86 + Vector((0, 0, 0.52)) for side in (1, -1) for b in (-0.95, -0.32, 0.32, 0.95)]
    seeds = [seed.normalized() for seed in seeds]
    edge = [Vector((math.cos(TAU * (k + 0.5) / 22), math.sin(TAU * (k + 0.5) / 22), 0.1)).normalized() for k in range(22)]
    cells = [(seed, rng.choice(("shell", "shell2", "shell3", "shell2"))) for seed in seeds] + [(seed, ("shell3", "shell")[k % 2]) for k, seed in enumerate(edge)]
    verts, faces, colours = [], [], []
    def point(i, r):
        a, u = TAU * i / sides, r / rings
        up = math.pi / 2 * u
        way = Vector((math.cos(a) * math.cos(up), math.sin(a) * math.cos(up), math.sin(up)))
        near = sorted((way - seed).length for seed, _ in cells)[:2]
        gap = near[1] - near[0]
        plate = min(gap / 0.16, 1.0)
        plate = plate * plate * (3 - 2 * plate)
        rows = 0.005 * math.sin(gap * 34 + 0.8 * noise.noise(way * 5)) * plate  # a plate's rings of growth, as its border runs
        out = 1 + 0.052 * plate + rows + 0.035 * max(0, 1 - near[0] * 2.4) + 0.02 * noise.noise(way * 5)
        flare = 1 + 0.09 * (1 - u) ** 6
        # The plates at the edge hang down, each as far as it likes.
        hangs = (1 - u) ** 5 * math.sin(math.pi / 2 * min(gap / 0.24, 1.0)) ** 0.8 * (0.55 + 0.5 * noise.noise(sorted(cells, key=lambda cell: (way - cell[0]).length)[0][0] * 7.0))
        return Vector((way.x * SHELL[0] * out * flare, way.y * SHELL[1] * out * flare, way.z ** 0.86 * SHELL[2] * out - 0.25 - hangs)), gap, way
    for r in range(rings):
        for i in range(sides):
            verts.append(point(i, r)[0])
    verts.append(Vector((0, 0, SHELL[2] * 1.05)))
    for r in range(rings):
        for i in range(sides):
            j = (i + 1) % sides
            a = TAU * (i + 0.5) / sides
            up = math.pi / 2 * (r + 0.5) / rings
            way = Vector((math.cos(a) * math.cos(up), math.sin(a) * math.cos(up), math.sin(up)))
            near = sorted(((way - seed).length, tone) for seed, tone in cells)[:2]
            gap = near[1][0] - near[0][0]
            grown = noise.noise(way * 3.1 + Vector((4, 1, 0))) * 0.5 + way.z
            tone = "groove" if gap < 0.045 else "moss" if grown > 0.86 else "grass" if grown > 1.04 else near[0][1]
            if grown > 1.0 and gap >= 0.02:
                tone = "grass"
            # A plate has grown ring by ring: dark at its border and in one line further in, light in the middle.
            if tone.startswith("shell"):
                ring_of = math.sin(gap * 34 + 0.8 * noise.noise(way * 5))
                tone += "_dark" if gap < 0.06 or ring_of < -0.2 else "_light" if ring_of > 0.2 else ""
            if r < rings - 1:
                faces.append((r * sides + i, r * sides + j, (r + 1) * sides + j, (r + 1) * sides + i))
            else:
                faces.append((r * sides + i, r * sides + j, len(verts) - 1))
            colours.append(tone)
    # The rim is thick and turns in under it, in its plates' own paint: who wakes it stands beneath.
    rim, first = [(p, math.hypot(p.x / SHELL[0], p.y / SHELL[1])) for p in verts[:sides]], len(verts)
    verts += [Vector((p.x * wide, p.y * wide, p.z + up)) for wide, up in ((0.985, 0.05), (0.955, 0.3)) for p, _ in rim]
    verts += [Vector((p.x * wide / far, p.y * wide / far, z)) for wide, z in ((0.90, -0.1), (0.84, -0.5)) for p, far in rim]
    ring = lambda k, i: (first + (k - 1) * sides if k else 0) + i % sides
    faces += [(ring(k, i + 1), ring(k, i), ring(k + 1, i), ring(k + 1, i + 1)) for k in range(4) for i in range(sides)]
    colours += [colours[i] if k < 2 and colours[i] != "groove" else "bark" for k in range(4) for i in range(sides)]
    thing("shell", verts, faces, "shell", colours=colours)
    # A belly in plates hangs lower than it.
    under, painted, around = [], [], 120
    belly = ((0.98, 0.35, "bark"), (0.92, 0.3, "bark"), (0.88, 0.0, "belly3"), (0.84, -0.55, "belly2"), (0.77, -1.08, "seam"), (0.75, -1.06, "belly"), (0.64, -1.5, "belly2"), (0.52, -1.76, "seam"), (0.50, -1.72, "belly"), (0.34, -1.9, "belly2"), (0.2, -1.95, ""))
    for wide, low, _ in belly:
        for i in range(around):
            a = TAU * i / around
            seam = 0.14 * (wide < 0.86) * max(1 - abs(math.sin(a * 5)) / 0.3, 0)
            under.append((SHELL[0] * wide * math.cos(a), SHELL[1] * wide * math.sin(a), low + seam + 0.12 * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, wide * 4)))))
    for k, (_, _, tone) in enumerate(belly[:-1]):
        for i in range(around):
            painted.append("seam" if k > 1 and abs(math.sin(TAU * (i + 0.5) / around * 5)) < 0.16 else tone)
    last = len(belly) - 1
    thing("belly", under, [(k * around + i, k * around + (i + 1) % around, (k + 1) * around + (i + 1) % around, (k + 1) * around + i) for k in range(last) for i in range(around)]
          + [tuple(range(last * around, last * around + around)), tuple(range(around))], "belly", colours=painted + ["belly3", "groove"])  # closed, so that it has an outside
    if not wood:
        pine(rng, (-1.2, -1.6, SHELL[2] - 0.2), 5.4)
        for x, y, size in ((2.2, 1.6, 1.5), (3.0, 0.6, 1.0), (1.5, 2.8, 0.9)):
            lathe("mushroom", [(0.3, 0), (0.26, size), (0.95, size * 1.05), (0.75, size * 1.5), (0.001, size * 1.75)], "red", (x, y, 5.6), 10, colours=["snowy", "snowy", "red", "red"])
        return
    # What grew on it while it slept: a wood, boulders, mushrooms, a birdhouse someone put up.
    def top(x, y):
        return SHELL[2] * max(1 - (x / SHELL[0]) ** 2 - (y / SHELL[1]) ** 2, 0.0) ** 0.43 * 1.03 - 0.3
    for x, y, tall in ((-2.6, -2.2, 4.4), (-1.0, -4.3, 5.2), (1.9, -3.2, 3.9), (3.3, -0.6, 3.2), (-3.9, 0.6, 3.4), (0.4, -6.2, 3.6), (-3.3, -5.0, 3.1), (3.0, -5.3, 4.5), (-0.6, -1.6, 3.0),
                       (-4.4, 3.3, 3.6), (-3.1, 4.4, 2.6), (4.6, 2.9, 3.8), (3.7, 4.3, 2.7), (5.2, 0.4, 3.1), (-5.6, 1.2, 2.8)):  # the last ones where one sees them from below
        pine(rng, (x, y, top(x, y)), tall)
    for x, y, size in ((1.9, 2.8, 0.55), (2.5, 2.3, 0.35), (-2.2, 3.7, 0.45)):
        shard(rng, (x, y, top(x, y) - 0.1), size, size * 1.1, "rock3", bevel=0.06)
    for k in range(9):
        a = rng.random() * TAU
        x, y = 0.9 + 0.5 * math.cos(a), 4.2 + 0.6 * math.sin(a)
        size = 0.18 + 0.22 * rng.random()
        lathe("mushroom", [(0.05, 0), (0.045, size), (0.16, size * 1.05), (0.13, size * 1.4), (0.001, size * 1.6)], "red", (x, y, top(x, y)), 10, colours=["snowy", "snowy", "red", "red"])
    x, y = 1.3, 3.9
    tube("birdhouse pole", [(x, y, top(x, y)), (x, y, top(x, y) + 1.5)], 0.05, "wood")
    box("birdhouse", (0.42, 0.42, 0.42), (x, y, top(x, y) + 1.65), "teal", 0.03)
    box("birdhouse roof", (0.4, 0.56, 0.05), (x + 0.15, y, top(x, y) + 1.95), "tile", 0.02, (0, 0.7, 0))
    box("birdhouse roof", (0.4, 0.56, 0.05), (x - 0.15, y, top(x, y) + 1.95), "tile", 0.02, (0, -0.7, 0))
    lathe("birdhouse door", [(0.09, 0), (0.09, 0.03)], "black", (x, y + 0.2, top(x, y) + 1.68), 12, (-math.pi / 2, 0, 0))


def skin(name, sections, sides=22, warts=0.0, seed=0):
    """A limb of hide through sections (place, breadth, depth), wrinkled across, scales on it."""
    verts, faces, colours = [], [], []
    for k, (place, wide, deep) in enumerate(sections):
        place = Vector(place)
        way = (Vector(sections[min(k + 1, len(sections) - 1)][0]) - Vector(sections[max(k - 1, 0)][0])).normalized()
        side = Vector((1, 0, 0))
        up = way.cross(side).normalized() * -1
        for i in range(sides):
            a = TAU * i / sides
            p = place + side * math.cos(a) * wide + up * math.sin(a) * deep
            verts.append(p + (p - place).normalized() * warts * noise.noise(p * 2.3 + Vector((seed, 0, 0))))
    for k in range(len(sections) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((k * sides + i, k * sides + j, (k + 1) * sides + j, (k + 1) * sides + i))
            p = verts[faces[-1][0]]
            colours.append("hide2" if noise.noise(p * 1.7 + Vector((seed, 5, 0))) > 0.18 else "hide3" if noise.noise(p * 3.3 + Vector((seed, 9, 0))) > 0.32 else "hide")
    faces += [tuple(range(sides)), tuple(range((len(sections) - 1) * sides, len(sections) * sides))]
    return thing(name, verts, faces, "hide", colours=colours + ["hide", "hide"])


def tortoise_head():
    """Its joint at the neck's end, looking to +y; the eyes are parts of their own."""
    skin("skull", [((0, -0.9, -0.1), 0.95, 0.85), ((0, -0.3, 0.05), 1.3, 1.14), ((0, 0.5, 0.2), 1.62, 1.42), ((0, 1.3, 0.22), 1.6, 1.4), ((0, 2.0, 0.02), 1.3, 1.1),
                   ((0, 2.7, -0.18), 1.04, 0.8), ((0, 3.3, -0.24), 0.86, 0.66), ((0, 3.62, -0.26), 0.56, 0.46), ((0, 3.76, -0.28), 0.16, 0.16)], 40, 0.035, 2)
    skin("chin", [((0, 1.0, -0.72), 0.9, 0.3), ((0, 2.0, -0.78), 0.98, 0.32), ((0, 2.9, -0.74), 0.8, 0.28), ((0, 3.45, -0.68), 0.46, 0.2)], 24, 0.02, 3)
    # The mouth's long line, up at its ends: it dreams well. Old skin: a fold above it and one below.
    tube("mouth", [(0.0, 3.78, -0.5), (0.42, 3.66, -0.53), (0.84, 3.2, -0.52), (1.1, 2.55, -0.42), (1.36, 1.95, -0.2), (1.5, 1.6, 0.06)], 0.075, "groove", 8, thin=0.04, mirrored=True)
    for up, out, thick, paint_name in ((0.17, 0.05, 0.13, "hide"), (-0.17, 0.02, 0.15, "hide3")):
        tube("brow", [(0.0, 3.73 + out, -0.5 + up), (0.42, 3.6 + out, -0.53 + up), (0.84 + out, 3.16, -0.52 + up), (1.1 + out, 2.52, -0.42 + up),
                      (1.36 + out, 1.92, -0.2 + up), (1.52 + out, 1.55, 0.06 + up)], thick, paint_name, 10, thin=0.06, mirrored=True)
    for side in (1, -1):
        ball("nostril", 0.13, (0.27 * side, 3.72, -0.02), "groove", (0.9, 0.6, 1), 12)
        skin("brow", [((0.72 * side, 1.35, 1.32), 0.14, 0.12), ((1.0 * side, 1.72, 1.2), 0.26, 0.2), ((1.28 * side, 1.86, 0.98), 0.25, 0.19), ((1.5 * side, 1.7, 0.7), 0.1, 0.09)], 14, 0.02, 4)
        # Two folds about each eye, and the creases behind it.
        middle, look = Vector((1.12 * side, 1.86, 0.62)), Vector((math.cos(0.62) * side, math.sin(0.62), 0))
        along = Vector((-look.y, look.x, 0))
        for wide, back, thick in ((0.58, 0.02, 0.10), (0.76, -0.12, 0.085)):
            tube("brow", [middle + look * (back + 0.10 * math.sin(a * 2)) + along * wide * math.cos(a) + Vector((0, 0, wide * 0.94 * math.sin(a))) for a in (TAU * k / 26 for k in range(26))], thick, "hide2" if back > 0 else "hide", 8, True)
        for k in range(3):
            tube("brow", [(1.5 * side, 1.35 - 0.24 * k, 0.55 - 0.1 * k), (1.62 * side, 1.12 - 0.26 * k, 0.1), (1.42 * side, 1.1 - 0.26 * k, -0.45)], 0.075, "hide2", 7, thin=0.03)
        ball("cheek", 0.5, (1.3 * side, 1.5, -0.2), "hide3", (0.5, 0.9, 0.6), 14)
    rng = random.Random(8)
    for k in range(16):
        x, y = rng.uniform(-0.8, 0.8), rng.uniform(-0.2, 1.6)
        ball("scale", 0.14 + 0.1 * rng.random(), (x, y, 1.24 + 0.24 * math.sin(max(y + 0.3, 0)) - 0.34 * x * x), "hide2" if k % 2 else "hide3", (1, 1, 0.4), 9)
    ball("tuft", 0.34, (0.1, 0.35, 1.52), "moss", (1.3, 1.5, 0.5), 10)
    for k in range(5):
        tube("stalk", [(0.1 + 0.13 * k - 0.3, 0.3 + 0.1 * (k % 3), 1.5), (0.14 + 0.16 * k - 0.35, 0.3 + 0.1 * (k % 3), 2.0 + 0.1 * (k % 2))], 0.02, "leaf2", 5)
        ball("flower", 0.13, (0.14 + 0.16 * k - 0.35, 0.3 + 0.1 * (k % 3), 2.04 + 0.1 * (k % 2)), "petal", (1, 1, 0.7), 8)


def turf(rng, at, size, blades):
    """A lump of what grows on a sleeper's face: moss, blades, a flower or two."""
    x, y, z = at
    lump = bmesh.new()
    bmesh.ops.create_icosphere(lump, subdivisions=4, radius=1)
    off = Vector((rng.random() * 9, rng.random() * 9, 0))
    for v in lump.verts:
        v.co *= 1 + 0.42 * noise.noise(v.co * 1.4 + off) + 0.2 * noise.noise(v.co * 3.9 + off)
        # Thin at its edge, so that it lies on what is under it.
        v.co = Vector((v.co.x * 1.25, v.co.y * 1.25, v.co.z * (0.42 if v.co.z > 0 else 0.9)))
    lump.verts.index_update()
    verts, faces = [v.co * size for v in lump.verts], [[v.index for v in f.verts] for f in lump.faces]
    lump.free()
    thing("ground", verts, faces, "moss", at, colours=["moss" if noise.noise(verts[face[0]] * 2.6 + off) > -0.05 else "leaf" for face in faces])
    for k in range(blades):
        a, far = rng.random() * TAU, size * 1.05 * math.sqrt(rng.random())
        foot = Vector((x + far * math.cos(a), y + far * math.sin(a), z + 0.2 * size))
        tube("blade", [foot, foot + Vector((0.06 * math.cos(a), 0.06 * math.sin(a), 0.22)), foot + Vector((0.2 * math.cos(a), 0.2 * math.sin(a), 0.4 + 0.25 * rng.random()))], 0.035, ("grass", "moss")[k % 2], 4, thin=0.005)
    for k in range(3):
        foot = Vector((x + rng.uniform(-0.5, 0.5) * size, y + rng.uniform(-0.5, 0.5) * size, z + 0.5 * size))
        ball("flower", 0.08, foot + Vector((0, 0, 0.16)), ("snowy", "petal", "brass")[k], (1, 1, 0.6), 7)


def moss_lid():
    """Grown over a shut eye; about the eye's middle, the outer side toward +x. It falls off when the eye opens."""
    turf(random.Random(3), (0.05, 0.05, 0.40), 0.40, 18)


def moss_nose():
    """Grown over the snout, in the head's own place."""
    rng = random.Random(6)
    turf(rng, (0.05, 2.9, 0.42), 0.34, 16)
    turf(rng, (-0.45, 1.2, 1.42), 0.42, 20)
    turf(rng, (0.55, 0.9, 1.45), 0.34, 14)


def clod():
    """Earth with grass on it, which falls from whoever gets up."""
    rng = random.Random(9)
    shard(rng, (0, 0, -0.25), 0.34, 0.42, "bark", bevel=0.05)
    turf(rng, (0, 0, 0.12), 0.3, 8)


def tortoise_eye():
    """The right one, about its middle, looking to +x."""
    ball("white", 0.42, (0, 0, 0), "cream", sides=20)
    ball("iris", 0.3, (0.2, 0.02, 0), "iris", (0.86, 1, 1), 18)
    ball("pupil", 0.17, (0.36, 0.025, 0), "black", (0.7, 1, 1.25), 14)
    ball("glint", 0.06, (0.44, 0.1, 0.13), "snowy", sides=8)


def tortoise_lid():
    """Over the right eye when shut, its hinge at the eye's middle: the game rolls it up and back."""
    verts, faces = [], []
    for r in range(9):
        up = math.pi * r / 8 - math.pi / 2
        for i in range(15):
            a = math.pi * i / 14 - math.pi / 2
            verts.append((0.475 * math.cos(up) * math.cos(a), 0.475 * math.cos(up) * math.sin(a), 0.475 * math.sin(up)))
    for r in range(8):
        for i in range(14):
            faces.append((r * 15 + i, r * 15 + i + 1, r * 15 + i + 16, r * 15 + i + 15))
    thing("lid", verts, faces, "hide2", solid=0.05)
    tube("lashes", [(0.49 * math.cos(math.pi * i / 14 - math.pi / 2), 0.49 * math.sin(math.pi * i / 14 - math.pi / 2), -0.08) for i in range(1, 14)], 0.035, "groove", 6)


def tortoise_neck():
    """From under the shell (0) to the head, four metres and a half, in folds."""
    skin("neck", [((0, 0.32 * k, 0), 1.15 - 0.016 * k + 0.07 * (k % 2), 1.02 - 0.012 * k + 0.07 * (k % 2)) for k in range(15)], 24, 0.04, 6)


def tortoise_leg():
    """The front right one, its hip at 0, three metres and a half to its sole."""
    skin("leg", [((-0.5, 0, 1.0), 1.0, 1.0), ((0, 0, 0.3), 1.5, 1.45), ((0.25, 0, -0.8), 1.5, 1.4), ((0.35, 0.1, -1.7), 1.28, 1.25), ((0.35, 0.15, -2.6), 1.25, 1.25), ((0.35, 0.2, -3.2), 1.45, 1.5), ((0.35, 0.2, -3.5), 1.4, 1.45)], 22, 0.09, 11)
    # Old skin sags over the knee and over the foot.
    for z, wide, thick, name in ((-0.95, 1.40, 0.15, "hide"), (-1.28, 1.36, 0.19, "hide3"), (-1.62, 1.25, 0.17, "hide"), (-1.92, 1.21, 0.10, "hide2"), (-2.62, 1.22, 0.11, "hide2"), (-2.86, 1.29, 0.15, "hide3")):
        tube("fold", [(0.33 + wide * math.cos(a), 0.1 + wide * math.sin(a), z - 0.16 * math.sin(a) + 0.07 * math.sin(3 * a + z * 5)) for a in (TAU * k / 28 for k in range(28))], thick, name, 8, True)
    for k in range(9):
        a = 0.3 + k * 0.33
        ball("scale", 0.2, (0.3 + 1.27 * math.cos(a), 0.12 + 1.27 * math.sin(a), -2.25 + 0.14 * (-1) ** k), "hide2" if k % 2 else "hide", (0.9, 0.9, 0.8), 8)
    for k in range(4):
        a = math.pi / 2 + (k - 1.5) * 0.52
        ball("claw", 0.34, (0.35 + 1.38 * math.cos(a), 0.2 + 1.42 * math.sin(a), -3.25), "claw", (0.8, 0.9, 0.95), 12)


def seed():
    """A dandelion's, which the sleeper breathes out."""
    tube("stem", [(0, 0, -0.16), (0, 0, 0)], 0.008, "bark", 5)
    ball("grain", 0.024, (0, 0, -0.18), "bark", (1, 1, 1.8), 6)
    for k in range(9):
        a = TAU * k / 9
        tube("hair", [(0, 0, 0), (0.11 * math.cos(a), 0.11 * math.sin(a), 0.07 + 0.02 * (k % 2))], 0.006, "snowy", 4)
        ball("tip", 0.017, (0.11 * math.cos(a), 0.11 * math.sin(a), 0.07 + 0.02 * (k % 2)), "snowy", sides=5)


def tortoise_tail():
    skin("tail", [((0, 0.6, 0.1), 0.9, 0.7), ((0, -0.4, 0), 0.75, 0.6), ((0, -1.5, -0.25), 0.45, 0.38), ((0, -2.4, -0.55), 0.2, 0.18), ((0, -2.9, -0.7), 0.05, 0.05)], 16, 0.04, 14)


# --- What grows -------------------------------------------------------------------------------

def broad_tree(seed):
    """An old tree of the meadow: a bent trunk, boughs, crowns in lumps of leaves."""
    rng = random.Random(seed)
    points = [Vector((0.25 * math.sin(k * 0.9 + seed), 0.2 * math.sin(k * 0.7), 0.62 * k - 0.2)) for k in range(6)]
    tube("trunk", points, 0.34, "bark", 10, thin=0.17)
    for k in range(5):
        a = TAU * k / 5 + rng.random()
        tube("root", [Vector((0.2 * math.cos(a), 0.2 * math.sin(a), 0.35)), Vector((0.62 * math.cos(a), 0.62 * math.sin(a), -0.08))], 0.13, "bark", 7, thin=0.05)
    for k in range(6):
        a = TAU * k / 6 + rng.random() * 0.7
        start = points[3 + k % 3]
        tip = start + Vector((math.cos(a) * 1.25, math.sin(a) * 1.25, 0.75 + 0.5 * rng.random()))
        tube("bough", [start, (start + tip) / 2 + Vector((0, 0, -0.08)), tip], 0.12, "bark", 7, thin=0.05)
        crown(rng, tip + Vector((0, 0, 0.3)), 0.95 + 0.4 * rng.random(), k)
    crown(rng, points[-1] + Vector((0, 0, 1.0)), 1.45, 1)


def crown(rng, at, size, k):
    lump = bmesh.new()
    bmesh.ops.create_icosphere(lump, subdivisions=3, radius=1)
    off = Vector((rng.random() * 9, rng.random() * 9, 0))
    for v in lump.verts:
        v.co *= 1 + 0.32 * noise.noise(v.co * 1.9 + off) + 0.13 * noise.noise(v.co * 4.6 + off)
        v.co.z *= 0.78
    lump.verts.index_update()
    verts, faces = [v.co * size for v in lump.verts], [[v.index for v in f.verts] for f in lump.faces]
    lump.free()
    thing("crown", verts, faces, ("leaf2", "grass", "leaf")[k % 3], at)


def stones(seed):
    rng = random.Random(seed)
    for k in range(4):
        a = rng.random() * TAU
        shard(rng, (0.9 * math.cos(a) * (k > 0), 0.9 * math.sin(a) * (k > 0), 0), 0.9 - 0.18 * k, 1.5 - 0.35 * k, ("rock3", "stone2", "rock")[k % 3], bevel=0.08)


def cairn():
    """Flat stones on one another by the way."""
    rng = random.Random(5)
    z = 0.0
    for k in range(6):
        size = 0.62 - 0.08 * k
        ball("stone", size, (rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), z + size * 0.32), ("stone", "stone3", "stone2")[k % 3], (1, 0.85, 0.42), 12)
        z += size * 0.62


# --- The high isle ----------------------------------------------------------------------------

def glowcap():
    """A mushroom to hop on, a unit wide to each side: its cap domed, gills beneath, a ring about its stem."""
    lathe("stem", [(0.30, 0), (0.24, 0.25), (0.19, 0.7), (0.21, 1.1), (0.26, 1.2)], "stem", sides=14)
    lathe("frill", [(0.2, 0.78), (0.34, 0.70), (0.37, 0.64), (0.2, 0.74)], "gill", sides=16)
    lathe("cap", [(0.22, 1.13), (0.6, 1.08), (0.93, 1.02), (1.0, 1.08), (0.96, 1.22), (0.78, 1.40), (0.5, 1.52), (0.22, 1.57), (0.001, 1.58)], "cap", sides=28,
          colours=["gill", "gill", "rim", "rim", "cap", "cap", "cap2", "cap2"])
    for k in range(20):
        a = TAU * k / 20
        c, s = math.cos(a), math.sin(a)
        thing("gill", [(0.24 * c, 0.24 * s, 1.14), (0.92 * c, 0.92 * s, 1.03), (0.62 * c, 0.62 * s, 0.98)], [(0, 1, 2)], "rim", solid=0.02)
    for a, far, size in ((0.3, 0.45, 0.12), (1.7, 0.6, 0.09), (2.9, 0.3, 0.1), (3.8, 0.68, 0.11), (5.2, 0.5, 0.13)):
        ball("spot", size, (far * math.cos(a), far * math.sin(a), 1.585 - 0.42 * far * far), "spot", (1, 1, 0.45), 10)


# --- The files --------------------------------------------------------------------------------

RAY = 12.0  # from its middle to the tip of a wing


def ray():
    """The one that sleeps in the fog, flying toward +y. The game (craft.gdshader) beats its wings and paints the stars along them and the meadow on its back."""
    across, along = 104, 30
    def edge(s):
        return 5.2 - 7.2 * s ** 1.5, -5.0 + 5.2 * s ** 0.8 - 2.2 * s ** 3
    def at(i, k, over):
        x = RAY * (2 * i / across - 1)
        s, v = abs(x) / RAY, k / along
        front, rear = edge(s)
        thick = (1.45 * (1 - s) ** 1.7 + 0.07) * max(math.sin(math.pi * v ** 0.62), 0.0) ** 0.75
        return Vector((x, front + (rear - front) * v, thick if over else -0.6 * thick)), s, v
    for over in (True, False):
        verts = [at(i, k, over)[0] for k in range(along + 1) for i in range(across + 1)]
        faces = []
        for k in range(along):
            for i in range(across):
                a = k * (across + 1) + i
                faces.append((a, a + 1, a + across + 2, a + across + 1) if not over else (a, a + across + 1, a + across + 2, a + 1))
        thing("ray", verts, faces, "night2" if over else "pale")
    for side in (1, -1):
        tube("lobe", [(1.7 * side, 4.4, 0.1), (2.15 * side, 5.6, 0.05), (2.1 * side, 6.7, -0.1), (1.6 * side, 7.5, -0.35)], 0.52, "night2", 12, thin=0.16)
        ball("lid", 0.52, (2.75 * side, 4.0, 0.42), "night2", (1, 1.1, 0.9), 16)
        ball("white", 0.40, (2.98 * side, 4.16, 0.46), "cream", sides=16)
        ball("iris", 0.29, (3.16 * side, 4.28, 0.48), "iris", (0.8, 0.9, 1), 14)
        ball("pupil", 0.16, (3.33 * side, 4.38, 0.50), "black", (0.7, 0.8, 1.2), 12)
        ball("glint", 0.06, (3.40 * side, 4.48, 0.62), "snowy", sides=8)
        for k in range(4):
            tube("gill", [((1.2 + 0.25 * k) * side, 2.6 - 0.62 * k, -0.86 + 0.06 * k), ((2.2 + 0.1 * k) * side, 2.2 - 0.62 * k, -0.62 + 0.05 * k)], 0.06, "night2", 6)
    tube("tail", [(0, -4.4, 0.18), (0, -7.0, 0.16), (0.15, -10.0, 0.0), (0, -13.5, -0.1)], 0.24, "night2", 9, thin=0.04)
    rng = random.Random(5)
    for k in range(13):
        a, far = rng.random() * TAU, rng.uniform(2.2, 3.4)
        x, y, size = far * math.cos(a) * 1.1, far * math.sin(a) * 0.95, rng.uniform(0.25, 0.6)
        lathe("mushroom", [(0.05, 0), (0.045, size), (0.2, size * 1.05), (0.16, size * 1.4), (0.001, size * 1.6)], "red", (x, y, 1.15 - 0.05 * far * far), 10, colours=["snowy", "snowy", "red", "red"])
    for x, y, size in ((-1.6, -2.6, 0.5), (2.0, -2.2, 0.36), (-2.7, 1.4, 0.32)):
        shard(rng, (x, y, 0.55), size, size * 1.1, "rock3", bevel=0.05)


def reefs():
    return {f"reef_{n}": (lambda n=n: reef(40 + n, (6, 5, 8, 4)[n], (1.7, 1.3, 2.4, 1.1)[n], (3.2, 4.2, 2.7, 3.4)[n])) for n in range(4)}


FILES = {"puffin": {"puffin_body": puffin_body, "puffin_head": puffin_head, "puffin_wing": puffin_wing, "puffin_foot": puffin_foot, "puffin_scarf": puffin_scarf},
         "tortoise": {"tortoise_shell": tortoise_shell, "tortoise_head": tortoise_head, "tortoise_eye": tortoise_eye, "tortoise_lid": tortoise_lid, "moss_lid": moss_lid, "moss_nose": moss_nose, "clod": clod, "tortoise_neck": tortoise_neck,
                      "tortoise_leg": tortoise_leg, "tortoise_tail": tortoise_tail, "seed": seed, "little_shell": lambda: tortoise_shell(66, 14, False)},
         "meadow": {"tree_0": lambda: broad_tree(1), "tree_1": lambda: broad_tree(5), "stones_0": lambda: stones(2), "stones_1": lambda: stones(9), "cairn": cairn},
         "boats": {"dinghy": dinghy, "trawler": trawler, "sloop": sloop},
         "coast": {"lighthouse": lighthouse, "lens": lens, "harbour": harbour, "hills": hills, "buoy": buoy, "gull": gull, "wing": wing},
         "reefs": reefs(),
         "valley": {"glowcap": glowcap, "ray": ray}}
ONLY = sys.argv[sys.argv.index("--") + 2:]
for name, models in FILES.items():
    if ONLY and name not in ONLY:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for column, (model, make) in enumerate(models.items()):
        into = bpy.data.collections.new(model)
        bpy.context.scene.collection.children.link(into)
        make()
    bpy.ops.wm.save_as_mainfile(filepath=f"{OUT}/{name}.blend", compress=True)
    print(f"MADE {name}.blend", len(bpy.data.objects), "objects")
