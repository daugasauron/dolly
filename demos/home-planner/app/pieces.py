# Furniture made to measure, which no catalog has at every size: kitchen counters, a fridge, a
# washing machine, a flat TV, sofas, beds, wardrobes, a bathtub, a toilet, tables, curtains and
# trees (a conifer; decorated, a Christmas tree). blender -b
# --factory-startup --python pieces.py -- KIND WIDTH DEPTH HEIGHT OUT.glb [OPTION...], sizes in
# centimetres; a counter takes the options sink and hob, a TV stand, a sofa corner, seat=CM, wide
# (armrests) and headrests, a table round, half and shelf; doors shaker and knobs; a lamp floor,
# pendant or star; shutters shut. The glTF has the catalog's axes: metres, y up, its front towards +z, the base of
# its middle at 0.
import bpy, math, sys
from mathutils import Matrix, Vector

kind, width, depth, height, out, *options = sys.argv[sys.argv.index("--") + 1:]
W, D, H = (float(value) / 100 for value in (width, depth, height))
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, colour, roughness, metallic=0.0):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return made


WHITE = material("Lacquer", (0.86, 0.86, 0.84), 0.35)
WOOD = material("Oak", (0.42, 0.2, 0.07), 0.45)
STEEL = material("Steel", (0.75, 0.75, 0.76), 0.25, 1.0)
DARK = material("Dark glass", (0.02, 0.02, 0.025), 0.08)
PLINTH = material("Plinth", (0.12, 0.12, 0.12), 0.6)
RING = material("Ring", (0.25, 0.25, 0.26), 0.3, 1.0)


def box(centre, size, mat, bevel=0.002):
    """A box in glTF's axes (x across, y up, z towards the front), its edges bevelled a little."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(centre[0], -centre[2], centre[1]))
    made = bpy.context.object
    made.scale = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        modifier = made.modifiers.new("Bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
    made.data.materials.append(mat)
    return made


def cylinder(centre, radius, length, mat, axis="z", vertices=32):
    """A cylinder along glTF's axis, its middle at centre."""
    rotation = {"x": (0, math.pi / 2, 0), "y": (0, 0, 0), "z": (math.pi / 2, 0, 0)}[axis]
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=length,
                                        location=(centre[0], -centre[2], centre[1]), rotation=rotation)
    made = bpy.context.object
    made.data.materials.append(mat)
    return made


def handle(x, y, front, length, vertical=False):
    """A bar handle on two stand-offs, standing off a door's face at front; with knobs (the option)
    a round knob."""
    if "knobs" in options:
        cylinder((x, y, front + 0.011), 0.006, 0.022, STEEL, "z", 16)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.015, segments=16, ring_count=8, location=(x, -(front + 0.032), y))
        bpy.context.object.data.materials.append(STEEL)
        return
    size = (0.012, length, 0.012) if vertical else (length, 0.012, 0.012)
    box((x, y, front + 0.03), size, STEEL, 0.004)
    for offset in (-length / 2 + 0.01, length / 2 - 0.01):
        at = (x, y + offset, front + 0.015) if vertical else (x + offset, y, front + 0.015)
        box(at, (0.01, 0.01, 0.03), STEEL, 0)


def front(centre, size):
    """A door's front in a box: a flat slab; with shaker (the option) a frame of rails about 6 cm
    wide round a panel set back."""
    if "shaker" not in options:
        return box(centre, size, WHITE, 0.003)
    (x, y, z), (width, height, deep) = centre, size
    rail = min(0.06, width / 5, height / 5)
    box((x, y, z - deep / 4), (width - 2 * rail, height - 2 * rail, deep / 2), WHITE, 0.002)
    for side in (-1, 1):
        box((x + side * (width - rail) / 2, y, z), (rail, height, deep), WHITE, 0.002)
        box((x, y + side * (height - rail) / 2, z), (width - 2 * rail, rail, deep), WHITE, 0.002)


def paired(width, about):
    """Doors in pairs across a width, each about so wide: their middles and their width. Their
    handles go where each pair meets."""
    count = max(1, round(width / about))
    count += count % 2 if count > 1 else 0
    door = width / count
    return [-width / 2 + door * (index + 0.5) for index in range(count)], door


def meeting(index, x, door, count):
    """Where a door's handle goes: at the edge it shares with its pair, else its middle's side."""
    if count == 1:
        return x + door / 2 - 0.05
    return x + (door / 2 - 0.05) * (1 if index % 2 == 0 else -1)


def counter():
    plinth, top = 0.1, 0.035
    body = H - plinth - top
    front_at = D / 2 - 0.02  # the doors' faces, under the worktop's overhang
    box((0, plinth / 2, -0.05), (W, plinth, D - 0.1), PLINTH, 0)
    box((0, plinth + body / 2, -0.01), (W, body, D - 0.04), WHITE)
    # Doors about 60 cm each, a gap between, a handle near each top.
    count = max(1, round(W / 0.6))
    door = W / count
    for index in range(count):
        x = -W / 2 + door * (index + 0.5)
        front((x, plinth + body / 2, front_at + 0.009), (door - 0.004, body - 0.006, 0.018))
        handle(meeting(index, x, door, count) if "knobs" in options else x, plinth + body - 0.06, front_at + 0.018, min(0.32, door * 0.6))
    box((0, H - top / 2, 0), (W, top, D), WOOD, 0.004)
    # The sink and the hob from left to right in the order the options name them (sink first by
    # default): the left one's middle a third in, the right one's a quarter from the right end.
    named = [option for option in options if option in ("sink", "hob")]
    left = named[0] if named else "sink"
    if "sink" in options:
        # A steel basin set into the worktop, its tap behind it.
        sink = min(0.75, W * 0.4)
        x = -W / 2 + max(sink / 2 + 0.1, W * 0.3) if left == "sink" else W / 2 - max(sink / 2 + 0.1, W * 0.25)
        box((x, H + 0.002, 0.02), (sink, 0.004, D * 0.55), STEEL, 0.006)
        box((x, H - 0.08, 0.02), (sink - 0.04, 0.16, D * 0.55 - 0.04), DARK, 0)
        cylinder((x, H + 0.13, -D / 2 + 0.1), 0.013, 0.26, STEEL, "y")
        cylinder((x, H + 0.255, -D / 2 + 0.17), 0.011, 0.15, STEEL, "z")
    if "hob" in options:
        # A black glass hob, four rings drawn on it.
        hob = min(0.6, W * 0.35)
        x = W / 2 - max(hob / 2 + 0.1, W * 0.25) if left == "sink" else -W / 2 + max(hob / 2 + 0.1, W * 0.3)
        box((x, H + 0.003, 0.0), (hob, 0.006, D * 0.85), DARK, 0.002)
        for dx in (-hob / 4, hob / 4):
            for dz in (-D * 0.2, D * 0.2):
                cylinder((x + dx, H + 0.0065, dz), 0.09, 0.001, RING, "y")
                cylinder((x + dx, H + 0.007, dz), 0.085, 0.001, DARK, "y")
        if "hood" in options:
            # A slim steel range hood over the hob, 65 cm up, against the wall behind.
            box((x, H + 0.7, -D / 2 + 0.25), (hob + 0.15, 0.1, 0.5), STEEL, 0.004)
            box((x, H + 0.64, -D / 2 + 0.25), (hob + 0.1, 0.012, 0.44), DARK, 0)


def fridge():
    front = D / 2 - 0.03
    box((0, H / 2, -0.015), (W, H, D - 0.03), WHITE, 0.01)
    split = H * 0.38  # the smaller freezer under, the fridge over
    for low, high in ((0.02, split - 0.006), (split + 0.006, H - 0.01)):
        box((0, (low + high) / 2, front + 0.015), (W - 0.01, high - low, 0.03), WHITE, 0.008)
    handle(W / 2 - 0.07, split + 0.3, front + 0.03, 0.4, vertical=True)
    handle(W / 2 - 0.07, split - 0.15, front + 0.03, 0.22, vertical=True)


def washer():
    front = D / 2
    box((0, H / 2, 0), (W, H, D), WHITE, 0.012)
    # The control strip along the top, a dial at its right, a drawer at its left.
    box((0, H - 0.07, front + 0.004), (W - 0.02, 0.1, 0.008), WHITE, 0.003)
    cylinder((W * 0.25, H - 0.07, front + 0.015), 0.03, 0.02, STEEL, "z")
    box((-W * 0.28, H - 0.07, front + 0.01), (W * 0.3, 0.07, 0.01), WHITE, 0.003)
    # The porthole: a chrome ring round dark glass.
    centre = (0, (H - 0.13) / 2 + 0.03)
    cylinder((centre[0], centre[1], front + 0.012), W * 0.32, 0.024, STEEL, "z", 48)
    cylinder((centre[0], centre[1], front + 0.026), W * 0.25, 0.01, DARK, "z", 48)


FABRIC = material("Fabric", (0.42, 0.42, 0.4), 0.9)
LEGS = material("Legs", (0.08, 0.07, 0.06), 0.5)


def cushion(centre, size):
    """A soft cushion: a box with deep, round edges."""
    made = box(centre, size, FABRIC, min(size) * 0.28)
    made.modifiers["Bevel"].segments = 4
    return made


def headrest(x, z, width, facing_x=False):
    """A headrest standing on a back cushion's top: a cushion on two thin bars down behind it."""
    across = (0.12, 0.2, width) if facing_x else (width, 0.2, 0.12)
    cushion((x, H + 0.08, z), across)
    for offset in (-width / 3, width / 3):
        at = (x, H - 0.08, z + offset) if facing_x else (x + offset, H - 0.08, z)
        cylinder(at, 0.006, 0.3, STEEL, "y", 8)


def sofa():
    # A sofa W long and H high. With the option corner, an L: its long side along its back and, at
    # its left, a part that comes forward to the piece's depth D, its seats SEAT deep (seat=CM, 92
    # by default); without, a straight sofa D deep, an arm at each end. Wide: flat-topped armrests
    # 22 cm wide; headrests: a headrest on each seat's back cushion.
    corner = "corner" in options
    depth = next((float(option.split("=")[1]) / 100 for option in options if option.startswith("seat=")), 0.92) if corner else D
    seat, back_depth, arm, legs = 0.44, 0.2, (0.22 if "wide" in options else 0.18), 0.1
    frame = seat - legs - 0.12
    left, right, back, front = -W / 2, W / 2, -D / 2, D / 2
    # The long part, from the corner (or the left arm) to the right arm: frame, seats, backs.
    start = left + (depth if corner else arm)
    box(((start + right - arm) / 2, legs + frame / 2, back + depth / 2), (right - arm - start, frame, depth), FABRIC, 0.02)
    count = max(1, round((right - arm - start) / 0.7))
    width = (right - arm - start) / count
    for index in range(count):
        x = start + width * (index + 0.5)
        cushion((x, seat - 0.06, back + back_depth + (depth - back_depth) / 2), (width - 0.01, 0.16, depth - back_depth))
        cushion((x, seat + (H - seat) / 2, back + back_depth / 2), (width - 0.01, H - seat, back_depth))
        if "headrests" in options:
            headrest(x, back + back_depth / 2, width - 0.12)
    for x in ([right - arm / 2] if corner else [right - arm / 2, left + arm / 2]):
        top = 0.54 if "wide" in options else H * 0.78
        box((x, legs + (top - legs) / 2, back + depth / 2), (arm, top - legs, depth), FABRIC, 0.015 if "wide" in options else 0.04)
    if corner:
        # The corner and the part coming forward: its seats, its back along the left.
        x = left + back_depth + (depth - back_depth) / 2
        box((left + depth / 2, legs + frame / 2, 0), (depth, frame, D), FABRIC, 0.02)
        cushion((x, seat - 0.06, back + back_depth + (depth - back_depth) / 2), (depth - back_depth, 0.16, depth - back_depth))
        cushion((x, seat - 0.06, (back + depth + front) / 2), (depth - back_depth, 0.16, front - back - depth - 0.01))
        cushion((left + depth / 2, seat + (H - seat) / 2, back + back_depth / 2), (depth, H - seat, back_depth))
        cushion((left + back_depth / 2, seat + (H - seat) / 2, (back + back_depth + front) / 2), (back_depth, H - seat, front - back - back_depth))
        if "headrests" in options:
            # On the part coming forward, a headrest a seat about 70 cm wide.
            reach = front - back - depth
            seats = max(1, round(reach / 0.7))
            for index in range(seats):
                headrest(left + back_depth / 2, back + depth + reach * (index + 0.5) / seats, reach / seats - 0.12, True)
    ends = [(left + 0.06, back + 0.06), (right - 0.06, back + 0.06), (right - 0.06, back + depth - 0.06)]
    ends += [(left + 0.06, front - 0.06), (left + depth - 0.06, front - 0.06)] if corner else [(left + 0.06, back + depth - 0.06)]
    for x, z in ends:
        cylinder((x, legs / 2, z), 0.02, legs, LEGS, "y", 12)


LINEN = material("Linen", (0.8, 0.79, 0.76), 0.95)
DUVET = material("Duvet", (0.55, 0.6, 0.66), 0.95)


def bed():
    # A bed W wide and D long, its headboard H high at its back: a frame on low legs, a mattress, a
    # duvet over its foot, pillows at its head.
    legs, frame, mattress = 0.08, 0.2, 0.22
    back, front = -D / 2, D / 2
    box((0, legs + frame / 2, 0.04), (W, frame, D - 0.08), FABRIC, 0.015)
    box((0, H / 2, back + 0.04), (W + 0.04, H, 0.08), FABRIC, 0.03)
    top = legs + frame
    box((0, top + mattress / 2, 0.05), (W - 0.06, mattress, D - 0.16), LINEN, 0.05)
    duvet = (D - 0.16) * 0.66
    box((0, top + mattress + 0.03, front - 0.08 - duvet / 2 + 0.03), (W - 0.02, 0.08, duvet + 0.06), DUVET, 0.035)
    pillows = 2 if W > 1.2 else 1
    for index in range(pillows):
        x = (index + 0.5 - pillows / 2) * (W - 0.2) / pillows
        cushion((x, top + mattress + 0.07, back + 0.24), ((W - 0.3) / pillows, 0.14, 0.4))
    for x in (-W / 2 + 0.06, W / 2 - 0.06):
        for z in (back + 0.12, front - 0.06):
            cylinder((x, legs / 2, z), 0.025, legs, LEGS, "y", 12)


def wardrobe():
    # A wardrobe or a built-in closet: tall doors about 50 cm each, a handle near each one's middle
    # edge, on a plinth.
    plinth = 0.08
    box((0, plinth / 2, -0.02), (W - 0.02, plinth, D - 0.06), PLINTH, 0)
    box((0, plinth + (H - plinth) / 2, -0.01), (W, H - plinth, D - 0.02), WHITE, 0.004)
    middles, door = paired(W, 0.5)
    for index, x in enumerate(middles):
        front((x, plinth + (H - plinth) / 2, D / 2 - 0.01), (door - 0.004, H - plinth - 0.01, 0.02))
        handle(meeting(index, x, door, len(middles)), plinth + (H - plinth) * 0.5, D / 2, 0.3, vertical=True)


def tub():
    # A bathtub: its basin cut out of a rounded white shell.
    shell = box((0, H / 2, 0), (W, H, D), WHITE, 0.04)
    shell.modifiers["Bevel"].segments = 4
    basin = box((0, H / 2 + 0.06, 0), (W - 0.14, H, D - 0.14), WHITE, 0.08)
    basin.modifiers["Bevel"].segments = 6
    bpy.context.view_layer.objects.active = basin
    bpy.ops.object.modifier_apply(modifier="Bevel")
    cut = shell.modifiers.new("Basin", "BOOLEAN")
    cut.operation = "DIFFERENCE"
    cut.object = basin
    bpy.context.view_layer.objects.active = shell
    bpy.ops.object.modifier_apply(modifier="Bevel")
    bpy.ops.object.modifier_apply(modifier="Basin")
    bpy.data.objects.remove(basin)
    cylinder((-W / 2 + 0.15, H - 0.03, -D / 2 + 0.04), 0.012, 0.1, STEEL, "z")


def rounded(centre, size, mat, radius):
    """A box rounded on every edge (radius in metres), smooth-shaded: a basin's, a toilet's."""
    made = box(centre, size, mat, radius)
    made.modifiers["Bevel"].segments = 6
    bpy.ops.object.shade_smooth()
    return made


def oval(centre, width, depth, height, mat, soft):
    """An upright oval disc (width across, depth to the front), its edges rounded by soft metres."""
    made = cylinder(centre, width / 2, height, mat, "y", 48)
    made.scale = (1, depth / width, 1)
    bpy.ops.object.transform_apply(scale=True)
    bevel = made.modifiers.new("Soft", "BEVEL")
    bevel.width, bevel.segments, bevel.limit_method = soft, 4, "ANGLE"
    bpy.ops.object.shade_smooth()
    return made


def toilet():
    # A toilet, its front the bowl's: an oval foot widening to the oval bowl, the seat and the
    # closed lid on it, a low tank at its back; tankless (the option), a rounded back instead, as a
    # one-piece.
    seat, back = 0.4, (0.0 if "tankless" in options else 0.17)
    middle = 0.03 if back else 0.04
    oval((0, 0.15, middle - 0.03), W * 0.62, D * 0.55, 0.3, WHITE, 0.04)
    oval((0, seat - 0.08, middle), W, D * 0.8, 0.16, WHITE, 0.05)
    oval((0, seat + 0.012, middle + 0.01), W * 0.96, D * 0.76, 0.024, WHITE, 0.01)
    oval((0, seat + 0.04, middle + 0.01), W * 0.92, D * 0.72, 0.03, WHITE, 0.012)
    if back:
        rounded((0, (seat + H) / 2, -D / 2 + back / 2), (W, H - seat + 0.12, back), WHITE, 0.03)
    else:
        rounded((0, seat + 0.02, -D / 2 + 0.12), (W * 0.9, 0.24, 0.24), WHITE, 0.08)


def basin():
    # A washbasin on its cabinet: two doors (handles where they meet), a top with an oval bowl let
    # into it, a steel tap behind the bowl.
    plinth, top = 0.08, 0.03
    box((0, plinth / 2, -0.03), (W - 0.02, plinth, D - 0.06), PLINTH, 0)
    box((0, plinth + (H - plinth - top) / 2, -0.01), (W, H - plinth - top, D - 0.02), WHITE, 0.003)
    middles, door = paired(W, 0.45)
    for index, x in enumerate(middles):
        front((x, plinth + (H - plinth - top) / 2, D / 2 - 0.01), (door - 0.004, H - plinth - top - 0.01, 0.02))
        handle(meeting(index, x, door, len(middles)), H - top - 0.12, D / 2, 0.12, vertical=True)
    box((0, H - top / 2, 0), (W, top, D), WHITE, 0.006)
    bowl = cylinder((0, H - 0.06, 0.03), min(W, D) * 0.32, 0.12, WHITE, "y", 48)
    bowl.scale = (1.25, 0.85, 1)
    cylinder((0, H + 0.002, 0.03), min(W, D) * 0.28, 0.006, DARK, "y", 48).scale = (1.25, 0.85, 1)
    cylinder((0, H + 0.08, -D / 2 + 0.08), 0.014, 0.16, STEEL, "y")
    cylinder((0, H + 0.155, -D / 2 + 0.13), 0.011, 0.11, STEEL, "z")


GLASS = material("Glass", (0.9, 0.95, 0.96), 0.03)
GLASS.node_tree.nodes["Principled BSDF"].inputs["Transmission Weight"].default_value = 1.0


def cabinet():
    # A cabinet, standing or on a wall: doors in pairs, about 40 cm each, their knobs where each
    # pair meets; with glass (the option), each door a frame round a pane and shelves behind.
    box((0, H / 2, -0.01), (W, H, D - 0.02), WHITE, 0.003)
    middles, door = paired(W, 0.4)
    face = D / 2 - 0.01
    for index, x in enumerate(middles):
        if "glass" in options:
            rail = 0.05
            for dx, width in ((-door / 2 + rail / 2, rail), (door / 2 - rail / 2, rail)):
                box((x + dx, H / 2, face), (width, H - 0.01, 0.02), WHITE, 0.002)
            for y in (rail / 2, H - rail / 2):
                box((x, y, face), (door - 2 * rail, rail, 0.02), WHITE, 0.002)
            box((x, H / 2, face - 0.004), (door - 2 * rail, H - 2 * rail, 0.004), GLASS, 0)
        else:
            front((x, H / 2, face), (door - 0.004, H - 0.006, 0.02))
        knob = meeting(index, x, door, len(middles))
        cylinder((knob, H * (0.15 if "wall" in options else 0.85), face + 0.025), 0.012, 0.03, STEEL, "z", 16)
    if "glass" in options:
        for y in (H / 3, 2 * H / 3):
            box((0, y, -0.02), (W - 0.04, 0.015, D - 0.08), WHITE, 0)


def half_round(y, thick, mat):
    """A half-round slab W wide and D deep, its straight edge at the back, its top at y."""
    ring = [(W / 2 * math.cos(math.pi * step / 24), -D / 2 + D * math.sin(math.pi * step / 24)) for step in range(25)]
    points = [(x, -z, y - thick) for x, z in ring] + [(x, -z, y) for x, z in ring]
    count = len(ring)
    faces = [list(reversed(range(count))), list(range(count, 2 * count))]
    faces += [[index, (index + 1) % count, (index + 1) % count + count, index + count] for index in range(count)]
    mesh = bpy.data.meshes.new("Half round")
    mesh.from_pydata(points, [], faces)
    made = bpy.data.objects.new("Half round", mesh)
    bpy.context.collection.objects.link(made)
    made.data.materials.append(mat)


def table():
    # A table: its top on four legs set in from its corners; round (the option) on one pedestal;
    # half (a console against a wall) half-round on three legs; shelf a shelf low between the legs.
    top = 0.03
    low = 0.15 if "shelf" in options else None
    if "half" in options:
        half_round(H, top, WHITE)
        half_round(H - top, 0.08, WHITE)  # the apron
        if low:
            half_round(low + 0.02, 0.02, WHITE)
        for x, z in ((-W / 2 + 0.04, -D / 2 + 0.04), (W / 2 - 0.04, -D / 2 + 0.04), (0, D / 2 - 0.05)):
            cylinder((x, (H - top) / 2, z), 0.022, H - top, WHITE, "y", 16)
        return
    if "round" in options:
        cylinder((0, H - top / 2, 0), W / 2, top, WHITE, "y", 48).scale = (1, D / W, 1)
        cylinder((0, (H - top) / 2, 0), 0.035, H - top, WHITE, "y", 16)
        cylinder((0, 0.01, 0), min(W, D) * 0.3, 0.02, WHITE, "y", 32)
        return
    box((0, H - top / 2, 0), (W, top, D), WHITE, 0.003)
    box((0, H - top - 0.04, 0), (W - 0.12, 0.08, D - 0.12), WHITE, 0.002)
    if low:
        box((0, low + 0.01, 0), (W - 0.08, 0.02, D - 0.08), WHITE, 0.002)
    for x in (-W / 2 + 0.05, W / 2 - 0.05):
        for z in (-D / 2 + 0.05, D / 2 - 0.05):
            box((x, (H - top) / 2, z), (0.045, H - top, 0.045), WHITE, 0.002)


CLOTH = material("Curtain", (0.72, 0.68, 0.6), 0.95)


def curtain():
    # A curtain W wide gathered in soft folds about 12 cm apart, D deep, hanging H from its rod.
    folds = max(2, round(W / 0.12))
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=folds * 8, y_subdivisions=2, size=1)
    cloth = bpy.context.object
    for vertex in cloth.data.vertices:
        across, up = vertex.co.x + 0.5, vertex.co.y + 0.5
        # Blender's axes: x across, -y towards the front, z up.
        vertex.co = (W * (across - 0.5), -(D / 2 - 0.01) * math.sin(2 * math.pi * folds * across), (H - 0.03) * up)
    cloth.modifiers.new("Cloth", "SOLIDIFY").thickness = 0.004
    bpy.ops.object.shade_smooth()
    cloth.data.materials.append(CLOTH)
    cylinder((0, H - 0.015, 0), 0.012, W + 0.06, STEEL, "x", 16)


def tv():
    # A flat panel W wide at 16:9; on a floor stand (the option stand) H is the whole height, else it
    # stands on a small foot, on whatever it stands on.
    panel_height = W * 9 / 16 + 0.02
    bottom = H - panel_height if "stand" in options else 0.06
    box((0, bottom + panel_height / 2, 0), (W, panel_height, 0.045), DARK, 0.004)
    box((0, bottom + panel_height / 2, 0.0226), (W - 0.02, panel_height - 0.02, 0.002), DARK, 0)
    if "stand" in options:
        box((0, 0.015, 0), (min(W * 0.45, 0.6), 0.03, D), DARK, 0.006)
        box((0, (bottom + 0.15) / 2, -0.04), (0.08, bottom + 0.15, 0.05), STEEL, 0.004)
    else:
        box((0, 0.03, 0), (W * 0.3, 0.06, min(D, 0.22)), DARK, 0.004)


SHADE = material("Shade", (0.92, 0.88, 0.8), 0.9)
SHADE.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (1.0, 0.78, 0.5, 1)
SHADE.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.6


def lamp():
    # A lamp under a drum shade, its shade lit from inside: on a table (a base and a stem), on the
    # floor (the option floor: a taller stem), or hanging from the ceiling on its cord (pendant, H
    # the cord and the shade); star (the option) a paper star hanging on its cord.
    if "star" in options:
        radius = min(W, H) / 2
        star(radius, radius, D / 2)
        cylinder((0, (H + radius * 1.8) / 2, 0), 0.003, H - radius * 1.8, DARK, "y", 8)
        return
    shade = min(H * (0.3 if "floor" in options else 0.45), W)
    if "pendant" in options:
        cylinder((0, shade + (H - shade) / 2, 0), 0.004, H - shade, DARK, "y", 8)
        drum(shade / 2, W / 2, shade)
        return
    cylinder((0, 0.012, 0), W * 0.3, 0.024, STEEL, "y", 32)
    cylinder((0, (H - shade * 0.6) / 2, 0), 0.008, H - shade * 0.6, STEEL, "y", 12)
    drum(H - shade / 2, W / 2, shade)


def drum(y, radius, tall):
    """A drum shade open top and bottom, its middle at y."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=radius, depth=tall, end_fill_type="NOTHING", location=(0, 0, y))
    shade = bpy.context.object
    shade.modifiers.new("Thickness", "SOLIDIFY").thickness = 0.003
    shade.data.materials.append(SHADE)


def star(y, radius, deep):
    """A paper star of five points, its middle at y, its faces raised to a point front and back."""
    ring = [(radius * (1 if index % 2 == 0 else 0.45) * math.sin(math.pi * index / 5),
             radius * (1 if index % 2 == 0 else 0.45) * math.cos(math.pi * index / 5)) for index in range(10)]
    points = [(x, 0, y + z) for x, z in ring] + [(0, -deep, y), (0, deep, y)]
    faces = [[index, (index + 1) % 10, 10] for index in range(10)] + [[(index + 1) % 10, index, 11] for index in range(10)]
    mesh = bpy.data.meshes.new("Star")
    mesh.from_pydata(points, [], faces)
    made = bpy.data.objects.new("Star", mesh)
    bpy.context.collection.objects.link(made)
    made.data.materials.append(SHADE)


NEEDLES = material("Needles", (0.035, 0.09, 0.04), 0.8)
BARK = material("Bark", (0.16, 0.09, 0.05), 0.9)
BAUBLES = [material("Bauble red", (0.5, 0.02, 0.03), 0.2, 0.3), material("Bauble gold", (0.75, 0.5, 0.12), 0.25, 1.0),
           material("Bauble silver", (0.8, 0.8, 0.82), 0.2, 1.0)]


def tree():
    # A conifer in a stand: a trunk, then tiers of branches narrowing to its tip, each a cone whose
    # rim is spiked like a fir's boughs; decorated (the option), baubles around each tier and a
    # gold star on the tip, as a Christmas tree.
    stand = H * 0.1
    cylinder((0, stand / 2, 0), min(W, D) * 0.16, stand, PLINTH, "y", 16)
    cylinder((0, stand + 0.04, 0), 0.025, 0.08, BARK, "y", 8)
    tiers, bottom, top = 7, stand + 0.06, H - (0.08 if "decorated" in options else 0)
    for tier in range(tiers):
        low = bottom + (top - bottom) * tier / tiers * 0.82
        high = min(top, low + (top - bottom) * 0.3)
        radius = min(W, D) / 2 * (1 - 0.86 * tier / tiers)
        bpy.ops.mesh.primitive_cone_add(vertices=28, radius1=radius, radius2=0, depth=high - low, location=(0, 0, (low + high) / 2))
        cone = bpy.context.object
        rim = [vertex for vertex in cone.data.vertices if vertex.co.z < 0]
        for index, vertex in enumerate(rim):
            if index % 2:
                vertex.co.x, vertex.co.y = vertex.co.x * 0.72, vertex.co.y * 0.72
        cone.data.materials.append(NEEDLES)
        if "decorated" in options:
            for index in range(9 - tier):
                turn = index * 2 * math.pi / (9 - tier) + tier * 0.7
                at = low + (high - low) * 0.18
                bpy.ops.mesh.primitive_uv_sphere_add(radius=0.022, segments=12, ring_count=8,
                                                     location=(math.cos(turn) * radius * 0.82, math.sin(turn) * radius * 0.82, at))
                bpy.context.object.data.materials.append(BAUBLES[(index + tier) % len(BAUBLES)])
    if "decorated" in options:
        bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.05, radius2=0, depth=0.012, location=(0, 0, H - 0.05), rotation=(math.pi / 2, 0, 0))
        bpy.context.object.data.materials.append(BAUBLES[1])


SHUTTER = material("Shutter white", (0.86, 0.86, 0.84), 0.45)


def shutters():
    # Louvred shutters filling a window W wide and H high, D deep: stiles and rails 5 cm wide round
    # louvres 7 cm apart, open nearly level (light between them) or, with the option shut, tilted
    # 12 degrees from upright, each lapping the one below; a middle stile on one over 120 cm, a
    # tilt rod down each section, in front.
    frame, depth = 0.05, min(D, 0.04)
    slat, tilt, lap = 0.07, math.radians(12 if "shut" in options else 80), 1.3 if "shut" in options else 0.95
    def part(x, y, size, turn=0.0, z=0.0):
        made = box((x, y, z), size, SHUTTER, 0.002)
        # Turned about its own middle (box() leaves its mesh in place, its origin the world's).
        middle = Vector((x, -z, y))
        made.data.transform(Matrix.Translation(middle) @ Matrix.Rotation(turn, 4, "X") @ Matrix.Translation(-middle))
    part(-W / 2 + frame / 2, H / 2, (frame, H, depth))
    part(W / 2 - frame / 2, H / 2, (frame, H, depth))
    part(0, frame / 2, (W - 2 * frame, frame, depth))
    part(0, H - frame / 2, (W - 2 * frame, frame, depth))
    middles = [0.0] if W > 1.2 else []
    for x in middles:
        part(x, H / 2, (frame, H - 2 * frame, depth))
    edges = [-W / 2 + frame] + [x for m in middles for x in (m - frame / 2, m + frame / 2)] + [W / 2 - frame]
    for left, right in zip(edges[::2], edges[1::2]):
        for index in range(int((H - 2 * frame) / slat)):
            part((left + right) / 2, frame + slat * (index + 0.5), (right - left - 0.002, slat * lap, 0.008), tilt)
        part((left + right) / 2, H / 2, (0.012, H - 2 * frame - 0.02, 0.008), 0.0, slat * lap / 2 * abs(math.sin(tilt)) + 0.01)


# A thing seen in photos: colour=#RRGGBB and material=fabric, leather, wood, metal or lacquer give
# the piece's main material (a counter's doors, a sofa's or a bed's fabric) its colour and its
# finish; script=PATH is Blender Python run after it is built, with these functions and W, D and H
# at hand, for what sets the thing apart (its legs, its arms, buttoned cushions).
FINISHES = {"fabric": (0.9, 0.0), "leather": (0.45, 0.0), "wood": (0.5, 0.0), "metal": (0.25, 1.0), "lacquer": (0.35, 0.0)}
given = dict(option.split("=", 1) for option in options if "=" in option)
main = {"counter": WHITE, "fridge": WHITE, "washer": WHITE, "tv": DARK, "sofa": FABRIC, "bed": FABRIC,
        "wardrobe": WHITE, "tub": WHITE, "toilet": WHITE, "table": WHITE, "curtain": CLOTH, "tree": NEEDLES,
        "basin": WHITE, "cabinet": WHITE, "lamp": SHADE, "shutters": SHUTTER}[kind]
# Named Main, that a piece's "finish" (a tile) in the 3D view and renders dresses it.
main.name = "Main " + main.name
shader = main.node_tree.nodes["Principled BSDF"]
if "colour" in given:
    value = given["colour"].lstrip("#")
    # The photo's colour, in sRGB, as the linear colour Blender's shader takes.
    srgb = [int(value[index:index + 2], 16) / 255 for index in (0, 2, 4)]
    shader.inputs["Base Color"].default_value = (*[c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb], 1)
if given.get("material") in FINISHES:
    shader.inputs["Roughness"].default_value, shader.inputs["Metallic"].default_value = FINISHES[given["material"]]
{"counter": counter, "fridge": fridge, "washer": washer, "tv": tv, "sofa": sofa, "bed": bed,
 "wardrobe": wardrobe, "tub": tub, "toilet": toilet, "table": table, "curtain": curtain, "tree": tree,
 "basin": basin, "cabinet": cabinet, "lamp": lamp, "shutters": shutters}[kind]()
if "script" in given:
    exec(open(given["script"]).read(), globals())
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True, export_yup=True)
print(f"pieces: {kind} {width}x{depth}x{height} {' '.join(options)} -> {out}")
