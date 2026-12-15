# The plan as Blender sees it, rendered by Cycles: blender -b --factory-startup --python render.py --
# SCENE.json OUT.png [MATERIALS.json]. SCENE holds the plan, the 3D view's camera (metres, in the
# app's space: x right, y up, z down the plan), each piece's model (its file, scale and turn) and the
# picture's size and samples. Floors and walls get the catalog's textures, windows glass; a piece
# without a model, a box.
import bpy, json, math, re, sys, time
from mathutils import Matrix, Vector

arguments = sys.argv[sys.argv.index("--") + 1:]
scene_path, out = arguments[:2]
# The catalog's textures (models materials), by what they cover: floor, tiles, wall.
textures = json.load(open(arguments[2])) if len(arguments) > 2 else {}
setup = json.load(open(scene_path))
plan = setup["plan"]
# The light: daylight, or the evening ("light": "evening"): a dark sky and no sun, the rooms lit by
# their lamps and a warm fill under each ceiling.
evening = setup.get("light") == "evening"
started = time.time()

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def to_blender(x, y, z):
    """The app's space (x right, y up, z down the plan) as Blender's (z up)."""
    return Vector((x, -z, y))


def material(name, colour, roughness=0.8, glass=False):
    made = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1)
    shader.inputs["Roughness"].default_value = roughness
    if glass:
        # A thin pane: mostly see-through, as a cut-out is, which lets the sky's light through to the
        # room directly (Cycles' refracting glass would block it from all but bounced paths).
        shader.inputs["Alpha"].default_value = 0.12
        shader.inputs["Roughness"].default_value = 0.02
    return made


def box(name, centre, size, turn, mat):
    """A box in the app's space: centre and size in metres (x, y up, z), turned about y."""
    bpy.ops.mesh.primitive_cube_add(size=1)
    made = bpy.context.object
    made.name = name
    # Its size and turn in its mesh, its own axes the world's: a tile's box projection goes by the
    # mesh's own normals, which a turned object would turn away from the world's coordinates.
    made.data.transform(Matrix.Rotation(turn, 4, "Z") @ Matrix.Diagonal((size[0], size[2], size[1], 1)))
    made.location = to_blender(*centre)
    made.data.materials.append(mat)
    return made


def textured(name, texture, colour, roughness):
    """A material of photographed textures (Poly Haven's, or the person's own photo), laid in world
    space at their real size on every side; without them, a plain colour."""
    if not texture:
        return material(name, colour, roughness)
    made = material(name, colour, roughness)
    nodes, links = made.node_tree.nodes, made.node_tree.links
    shader = nodes["Principled BSDF"]
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (100 / texture["size"],) * 3
    links.new(nodes.new("ShaderNodeNewGeometry").outputs["Position"], mapping.inputs["Vector"])
    def image(path, colour_data):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(path)
        node.projection, node.projection_blend = "BOX", 0.2
        if not colour_data:
            node.image.colorspace_settings.name = "Non-Color"
        links.new(mapping.outputs["Vector"], node.inputs["Vector"])
        return node
    links.new(image(texture["diff"], True).outputs["Color"], shader.inputs["Base Color"])
    if texture.get("rough"):
        links.new(image(texture["rough"], False).outputs["Color"], shader.inputs["Roughness"])
    if texture.get("nor"):
        normal = nodes.new("ShaderNodeNormalMap")
        links.new(image(texture["nor"], False).outputs["Color"], normal.inputs["Color"])
        links.new(normal.outputs["Normal"], shader.inputs["Normal"])
    return made


SURFACES = {}
def surface(name, plain, roughness):
    """A tile's material: a paint's colour or #RRGGBB, a texture's maps, else plain."""
    if name not in SURFACES:
        cover = textures.get(name) or {}
        colour = str(name) if str(name).startswith("#") else cover.get("colour")
        if colour:
            srgb = [int(colour[index:index + 2], 16) / 255 for index in (1, 3, 5)]
            linear = tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb)
            made = SURFACES[name] = material(f"Tile {name}", linear, cover.get("roughness") or 0.85)
            # A metal's sheen (a mirror: metallic, smooth).
            made.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = cover.get("metallic") or 0
        else:
            SURFACES[name] = textured(f"Tile {name}", cover or None, plain, roughness)
    return SURFACES[name]


WALL = textured("Wall", textures.get("wall"), (0.86, 0.84, 0.8), 0.9)
# A room's floor is the tile it names; else tiles in a room whose name says it is wet, the wood
# floor in the rest.
WET = ("kitchen", "bath", "wash", "toilet", "wc", "shower", "laundry", "entrance", "genkan", "balcony", "utility")


def floor_of(room):
    name = room.get("floor") or ("tiles" if any(word in room.get("name", "").lower() for word in WET) else "floor")
    made = surface(name, (0.62, 0.55, 0.48) if name == "tiles" else (0.36, 0.23, 0.12), 0.45)
    turn = room.get("floor_turn", 0)
    if not turn or not made.node_tree.nodes.get("Mapping"):
        return made
    # Its "floor_turn" (degrees): the tile turned on the floor, planks the other way.
    if (name, turn) not in TURNED:
        TURNED[(name, turn)] = made.copy()
        TURNED[(name, turn)].node_tree.nodes["Mapping"].inputs["Rotation"].default_value = (0, 0, -math.radians(turn))
    return TURNED[(name, turn)]


TURNED = {}


GLASS = material("Glass", (0.0, 0.0, 0.0), glass=True)  # no colour of its own: what is behind it, and its reflections
# Glass blocks': light through, nothing seen through.
FROSTED = material("Frosted glass", (0.86, 0.9, 0.9), 0.45)
# Half its light through, half scattered back as thick pressed glass does: pale by lamplight too.
FROSTED.node_tree.nodes["Principled BSDF"].inputs["Transmission Weight"].default_value = 0.5
FRAME = material("Window frame", (0.85, 0.85, 0.83), 0.4)
PIECE = material("Piece", (0.7, 0.68, 0.64), 0.7)
# A bulb's power (W), more in the evening, when the lamps light the rooms.
LAMP = 40 if evening else 25
# A lamp's glow, where one is seen: warm white light of its own.
GLOW = material("Glow", (1.0, 0.85, 0.65), 0.5)
GLOW.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (1.0, 0.85, 0.65, 1)
GLOW.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 8
LEAVES = material("Leaves", (0.1, 0.22, 0.08), 0.8)
POT = material("Pot", (0.45, 0.2, 0.12), 0.7)

# Floors: each room's outline, or the plan's extent.
rooms = plan.get("rooms") or []
for room in rooms:
    points = [to_blender(x / 100, 0, y / 100) for x, y in room["points"]]
    mesh = bpy.data.meshes.new(room.get("name", "Room"))
    mesh.from_pydata(points, [], [list(range(len(points)))])
    floor = bpy.data.objects.new(room.get("name", "Room"), mesh)
    floor.data.materials.append(floor_of(room))
    scene.collection.objects.link(floor)

def room_at(x, y):
    """The room whose floor holds a point (metres on the plan), or None."""
    for room in rooms:
        points, crossings = [(px / 100, py / 100) for px, py in room["points"]], 0
        for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
            if (ay > y) != (by > y) and x < ax + (y - ay) * (bx - ax) / (by - ay):
                crossings += 1
        if crossings % 2:
            return room
    return None


def in_room(x, y):
    return room_at(x, y) is not None


# An eye in a room, under the walls' tops, stands there: the picture is a photograph taken there.
# From elsewhere it is the 3D view's cutaway.
view = setup["camera"]
eye, aim = (view["position"][0], view["position"][2]), (view["target"][0], view["target"][2])
tops = max([wall.get("height", 240) for wall in plan.get("walls", [])] or [240]) / 100
inside = view["position"][1] < tops and in_room(*eye)

# Walls: solid between and around their openings; windows hold glass in their frames. From over the
# walls, a wall between the eye and what it looks at is cut low, as the 3D view cuts it, so the
# rooms behind show: all of it (its windows' sills too, its doors and what hangs on it go). From
# outside under a wall's top it stands whole: the house's outside, its windows glass.
def between(wall):
    (ax, ay), (bx, by) = [(p[0] / 100, p[1] / 100) for p in (wall["from"], wall["to"])]
    across = (-(by - ay), bx - ax)
    side = lambda point: (point[0] - ax) * across[0] + (point[1] - ay) * across[1]
    over = view["position"][1] >= wall.get("height", 240) / 100
    return not inside and over and (side(eye) > 0) != (side(aim) > 0) and math.dist(eye, aim) > 0.3


cut_walls = {wall["id"] for wall in plan.get("walls", []) if between(wall)}


def hung_on(item):
    """The wall a thin piece hangs on (15 cm deep or less, its back at the wall's face: a curtain, a
    shutter, a mirror), which goes with the wall when it is cut; else None."""
    width, depth = [v / 100 for v in (item.get("size") or [60, 60, 60])[:2]]
    if depth > 0.15:
        return None
    turn = math.radians(item.get("rotation", 0))
    ahead = (-math.sin(turn), math.cos(turn))
    bx, by = item["at"][0] / 100 - ahead[0] * depth / 2, item["at"][1] / 100 - ahead[1] * depth / 2
    for wall in plan.get("walls", []):
        (ax, ay), (cx, cy) = [(p[0] / 100, p[1] / 100) for p in (wall["from"], wall["to"])]
        span = math.hypot(cx - ax, cy - ay)
        if span < 0.01:
            continue
        ux, uy = (cx - ax) / span, (cy - ay) / span
        along, off = (bx - ax) * ux + (by - ay) * uy, abs((bx - ax) * uy - (by - ay) * ux)
        if abs(ahead[0] * ux + ahead[1] * uy) < 0.3 and -0.05 <= along <= span + 0.05 and off <= wall.get("thickness", 10) / 200 + 0.05:
            return wall["id"]
    return None


def finish(name):
    return surface(name, (0.86, 0.84, 0.8), 0.9)


for wall in plan.get("walls", []):
    (ax, ay), (bx, by) = wall["from"], wall["to"]
    length = math.hypot(bx - ax, by - ay) / 100
    if length < 0.01:
        continue
    height = 0.15 if wall["id"] in cut_walls else wall.get("height", 240) / 100
    thick = wall.get("thickness", 10) / 100
    ux, uy = (bx - ax) / 100 / length, (by - ay) / 100 / length
    turn = math.atan2(uy, ux)  # about Blender's z, which is the app's y turned: plan y is Blender -y
    # Each face its dressing: a finish ("finish": a tile or #RRGGBB) and bands over it ("bands":
    # [{"from": cm, "to": cm, "finish": …}], a later over an earlier: a dado, a splashback). The
    # wall's own where it has them, else those of the room the face looks into ("walls",
    # "wall_bands"); a wall whose faces differ is two halves, one for each.
    own = bool(wall.get("finish") or wall.get("bands"))
    def dressing(middle, side):
        # A face looking out of the house (into no room) is plain, the wall's own finish or not.
        room = room_at(ax / 100 + ux * middle - uy * side * (thick / 2 + 0.05), ay / 100 + uy * middle + ux * side * (thick / 2 + 0.05))
        owner = (wall if room else {}) if own else room or {}
        whole, bands = owner.get("finish" if own else "walls"), owner.get("bands" if own else "wall_bands", [])
        return (finish(whole) if whole else WALL), tuple((band.get("from", 0) / 100, band.get("to", 0) / 100, finish(band["finish"])) for band in bands if band.get("finish"))
    def layers(bottom, top, whole, bands):
        cuts = sorted({bottom, top} | {edge for low, high, _ in bands for edge in (low, high) if bottom < edge < top})
        for low, high in zip(cuts, cuts[1:]):
            yield low, high, ([used for b_low, b_high, used in bands if b_low <= low and high <= b_high] or [whole])[-1]
    def runs(start, end):
        """The stretches of a wall's piece along which its faces look into the same rooms: one long
        wall behind a kitchen and a toilet is dressed as each (sampled every 5 cm, each change found
        to the centimetre)."""
        faces = lambda at: (dressing(at, 1), dressing(at, -1))
        cut, last, at = start, faces(start + 0.005), start + 0.05
        while at < end - 0.005:
            if faces(at) != last:
                low, high = at - 0.05, at
                while high - low > 0.01:
                    low, high = ((low + high) / 2, high) if faces((low + high) / 2) == last else (low, (low + high) / 2)
                yield cut, high
                cut, last = high, faces(at)
            at += 0.05
        yield cut, end
    def piece(start, end, bottom, top, mat=WALL, deep=0.01):
        if end - start < 0.005 or top - bottom < 0.005:
            return
        middle = (start + end) / 2
        if mat is not WALL:
            centre = (ax / 100 + ux * middle, (bottom + top) / 2, ay / 100 + uy * middle)
            box(wall["id"], centre, (end - start, top - bottom, deep), -turn, mat)
            return
        for start, end in runs(start, end):
            middle = (start + end) / 2
            faces = [dressing(middle, 1), dressing(middle, -1)]
            for side, (whole, bands) in [(0, faces[0])] if faces[0] == faces[1] else [(1, faces[0]), (-1, faces[1])]:
                for low, high, used in layers(bottom, top, whole, bands):
                    if high - low >= 0.005:
                        off = side * thick / 4
                        centre = (ax / 100 + ux * middle - uy * off, (low + high) / 2, ay / 100 + uy * middle + ux * off)
                        box(wall["id"], centre, (end - start, high - low, thick / 2 if side else thick), -turn, used)
    openings = sorted((o for o in plan.get("openings", []) if o.get("wall") == wall["id"]), key=lambda o: o.get("at", 0))
    start = 0.0
    for opening in openings:
        half = opening.get("width", 80) / 200
        left, right = opening.get("at", 0) / 100 - half, opening.get("at", 0) / 100 + half
        sill = opening.get("sill", 0) / 100
        top = min(height, sill + opening.get("height", 205) / 100)
        piece(start, left, 0, height)
        piece(left, right, 0, min(sill, height))
        piece(left, right, top, height)
        if wall["id"] in cut_walls:
            pass  # cut low: no glass, no frame
        elif opening.get("type") == "window" and opening.get("blocks"):
            # Glass blocks ("blocks": their size in cm): frosted, in a grid of 1 cm joints.
            piece(left, right, sill, top, FROSTED, 0.08)
            size = opening["blocks"] / 100
            for index in range(1, int((right - left) / size + 0.5)):
                piece(left + index * size - 0.005, left + index * size + 0.005, sill, top, FRAME, 0.085)
            for index in range(1, int((top - sill) / size + 0.5)):
                piece(left, right, sill + index * size - 0.005, sill + index * size + 0.005, FRAME, 0.085)
        elif opening.get("type") == "window":
            piece(left, right, sill, top, GLASS)
            # Its frame, 5 cm wide around the pane, and a bar down the middle of a wide one: white,
            # or its "finish" (a dark bronze frame).
            framed = surface(opening["finish"], (0.86, 0.86, 0.84), 0.5) if opening.get("finish") else FRAME
            bars = [(left, left + 0.05), (right - 0.05, right)] + ([((left + right) / 2 - 0.025, (left + right) / 2 + 0.025)] if right - left > 1.2 else [])
            for a, b in bars:
                piece(a, b, sill + 0.05, top - 0.05, framed, 0.07)  # between the sill and the head, not into them
            piece(left, right, sill, sill + 0.05, framed, 0.07)
            piece(left, right, top - 0.05, top, framed, 0.07)
        start = max(start, right)
    piece(start, length, 0, height)

# Doors' leaves as the plan has them: open (square to the wall, to the side the plan draws its
# swing) or shut ("open": false); a sliding one ("sliding") in its opening or slid beside it; a
# folding one ("folding") in leaves about 45 cm wide, folded against its side when open;
# panelled ("panels": 2, 4 or 6) or flush. Each with lever handles, its opening lined, and
# architraves round it on both faces of the wall.
DOOR = material("Door", (0.86, 0.86, 0.84), 0.35)
HANDLE = material("Handle", (0.75, 0.74, 0.72), 0.3)
HANDLE.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 1.0


def profiled(made, width):
    """A piece's edges bevelled into a profile, as a door's raised panel or an architrave is."""
    bevel = made.modifiers.new("Profile", "BEVEL")
    bevel.width, bevel.segments, bevel.limit_method = width, 3, "ANGLE"
    return made


def panels(count, width, height):
    """A panelled door's panels ("panels": 2, 4 or 6, as doors are made), each (left, right, bottom,
    top) in metres on its leaf from its bottom corner at the hinge: in two columns (one for 1 or
    3), the rows' heights as a six-panel door's (a short top, a tall middle) or a four-panel's."""
    count = int(count)  # the app's JSON writes every number as a float
    columns = 1 if count in (1, 3) else 2
    rows = max(1, count // columns)
    weights = {3: [1.6, 2.2, 1.0], 2: [1.0, 1.7]}.get(rows, [1.0] * rows)
    stile, rail, bottom_rail, top_rail = 0.11, 0.09, 0.2, 0.11
    across = (width - 2 * stile - (columns - 1) * rail) / columns
    tall = height - bottom_rail - top_rail - (rows - 1) * rail
    made, low = [], bottom_rail
    for weight in weights:
        high = low + tall * weight / sum(weights)
        made += [(stile + column * (across + rail), stile + column * (across + rail) + across, low, high) for column in range(columns)]
        low = high + rail
    return made


def leaf(hinge, way, width, bottom, top, count, made, handles=True, knob=False):
    """A door's leaf from its hinge along `way`, of its material: its panels raised on both faces
    with a bevelled profile, a lever handle (or a round knob) on each face near its free edge."""
    turn = -math.atan2(way[1], way[0])
    at = lambda along, up, off: (hinge[0] + way[0] * along - way[1] * off, bottom + up, hinge[1] + way[1] * along + way[0] * off)
    profiled(box("Door", at(width / 2, (top - bottom) / 2, 0), (width, top - bottom, 0.04), turn, made), 0.003)
    for left, right, low, high in panels(count, width, top - bottom) if count else []:
        for face in (1, -1):
            profiled(box("Panel", at((left + right) / 2, (low + high) / 2, face * 0.022), (right - left, high - low, 0.008), turn, made), 0.012)
    for face in (1, -1) if handles else ():
        if knob:
            box("Handle", at(width - 0.07, 1.0, face * 0.026), (0.016, 0.016, 0.01), turn, HANDLE)
            profiled(box("Handle", at(width - 0.07, 1.0, face * 0.052), (0.05, 0.05, 0.042), turn, HANDLE), 0.02)
        else:
            box("Handle", at(width - 0.07, 1.0, face * 0.028), (0.05, 0.05, 0.012), turn, HANDLE)
            box("Handle", at(width - 0.12, 1.0, face * 0.05), (0.13, 0.02, 0.02), turn, HANDLE)


def arch(ax, ay, ux, uy, at, half, top, wall, rise):
    """An arched head over an opening ("arch": its rise in cm): voussoirs of the wall's finish (brick)
    along a segmental arch springing over the architraves' corners, on both faces of the wall."""
    span = 2 * half + 0.14
    rise = min(max(rise, 0.02), span / 2)
    radius = (span * span / 4 + rise * rise) / (2 * rise)
    centre = top + 0.07 + rise - radius
    sweep = 2 * math.asin(span / 2 / radius)
    count = max(5, round((radius + 0.11) * sweep / 0.075))
    mat = surface(wall["finish"] if wall.get("finish") else "#9a5a44", (0.6, 0.35, 0.27), 0.85)
    thick, turn = wall.get("thickness", 10) / 100, -math.atan2(uy, ux)
    for face in (1, -1):
        off = face * (thick / 2 + 0.012)
        for index in range(count):
            angle = -sweep / 2 + sweep * (index + 0.5) / count
            along, up = at + (radius + 0.11) * math.sin(angle), centre + (radius + 0.11) * math.cos(angle)
            made = box("Voussoir", (ax + ux * along - uy * off, up, ay + uy * along + ux * off), ((radius + 0.11) * sweep / count - 0.01, 0.22, 0.024), turn, mat)
            made.data.transform(Matrix.Rotation(angle, 4, Vector((uy, ux, 0))))  # radial: about the wall's normal


def lining(ax, ay, ux, uy, at, half, sill, top, thick, made):
    """A door's opening lined, and architraves round it on both faces of the wall: 7 cm wide, in
    the door's own finish (a steel door's frame steel)."""
    turn = -math.atan2(uy, ux)
    nx, ny = -uy, ux
    point = lambda along, off: (ax + ux * along + nx * off, ay + uy * along + ny * off)
    # The lining inside the opening, clear of the wall's own pieces (overlapping faces render black).
    for along in (at - half + 0.01, at + half - 0.01):
        x, y = point(along, 0)
        box("Lining", (x, (sill + top - 0.02) / 2, y), (0.02, top - 0.02 - sill, thick), turn, made)
    x, y = point(at, 0)
    box("Lining", (x, top - 0.01, y), (2 * half, 0.02, thick), turn, made)
    for face in (1, -1):
        off = face * (thick / 2 + 0.008)
        for along in (at - half - 0.035, at + half + 0.035):
            x, y = point(along, off)
            profiled(box("Architrave", (x, (sill + top) / 2, y), (0.07, top - sill, 0.016), turn, made), 0.005)
        x, y = point(at, off)
        profiled(box("Architrave", (x, top + 0.035, y), (2 * half + 0.14, 0.07, 0.016), turn, made), 0.005)


def notched(width, depth, notch):
    """A piece's footprint as boxes (their middles across and ahead, their widths and depths):
    whole, or an L where its "notch" [w, d] (cm) is cut from a front corner, the right one as one
    faces it (a negative w the left one)."""
    if not notch or len(notch) < 2:
        return [(0, 0, width, depth)]
    w, d = min(abs(notch[0]) / 100, width), min(notch[1] / 100, depth)
    side = 1 if notch[0] > 0 else -1
    return [(0, -d / 2, width, depth - d), (-side * w / 2, (depth - d) / 2, width - w, d)]


walls_by_id = {wall["id"]: wall for wall in plan.get("walls", [])}
for opening in plan.get("openings", []):
    wall = walls_by_id.get(opening.get("wall"))
    # A door, or an opening with a "finish": a doorway framed in dark oak.
    if opening.get("type", "door") not in ("door", "opening") or not wall or opening.get("type") == "opening" and not opening.get("finish"):
        continue
    if wall["id"] in cut_walls:
        continue  # cut low with its wall
    (ax, ay), (bx, by) = [(point[0] / 100, point[1] / 100) for point in (wall["from"], wall["to"])]
    length = math.hypot(bx - ax, by - ay)
    if length < 0.01:
        continue
    ux, uy = (bx - ax) / length, (by - ay) / length
    nx, ny = -uy, ux  # across the wall, as the 3D view's
    half, at = opening.get("width", 80) / 200, opening.get("at", 0) / 100
    sill = opening.get("sill", 0) / 100
    top = sill + opening.get("height", 205) / 100
    open_ = opening.get("open", True) is not False
    # How far it stands open: "open" true square to the wall, a number that many degrees.
    angle = math.radians(min(180, max(0, opening["open"])) if not isinstance(opening.get("open", True), bool) else 90 if open_ else 0)
    # Its leaf white, or its "finish" (a tile or #RRGGBB: a steel front door, an oak one).
    made = surface(opening["finish"], (0.86, 0.86, 0.84), 0.5) if opening.get("finish") else DOOR
    lining(ax, ay, ux, uy, at, half, sill, top, wall.get("thickness", 10) / 100, made)
    if opening.get("arch"):
        arch(ax, ay, ux, uy, at, half, top, wall, opening["arch"] / 100)
    if opening.get("type") == "opening":
        continue
    if opening.get("sliding") and opening.get("leaves", 1) > 1:
        # Its leaves ("leaves"), each on its own track across the wall, where each stands ("slid"):
        # shut in its own place, slid to the start, or the end ("stack": "end"), behind the one there.
        count = int(opening["leaves"])
        stack = count - 1 if opening.get("stack") == "end" else 0
        slid = opening.get("slid") if isinstance(opening.get("slid"), list) else [open_] * count
        each = 2 * half / count
        for index in range(count):
            place = stack if (slid[index] if index < len(slid) else open_) else index
            start, track = at - half + each * place, (index - (count - 1) / 2) * 0.045
            leaf((ax + ux * start + nx * track, ay + uy * start + ny * track), (ux, uy), each, sill, top, opening.get("panels", 0), made, False)
        continue
    if opening.get("sliding"):
        aside, front = (2 * half if open_ else 0), wall.get("thickness", 10) / 200 + 0.03
        start = at - half - aside
        leaf((ax + ux * start + nx * front, ay + uy * start + ny * front), (ux, uy), 2 * half, sill, top, opening.get("panels", 0), made)
        continue
    side = 1 if opening.get("side", "left") == "left" else -1
    knob = opening.get("handle") == "knob"
    # Hung at the opening's start, or at its end ("hinge": "end"), the leaf reaching back from it.
    end = opening.get("hinge") == "end"
    hinge = (ax + ux * (at + half if end else at - half), ay + uy * (at + half if end else at - half))
    if end:
        ux, uy = -ux, -uy
    if opening.get("folding"):
        # Leaves about 45 cm wide: shut, side by side in the opening; open, folded in a zigzag
        # against its hinge's side, 30 degrees off the wall each way.
        count = max(2, round(2 * half / 0.45))
        each = 2 * half / count
        swing = math.radians(60 if open_ else 0)
        x, y = hinge
        for index in range(count):
            angle = swing if index % 2 == 0 else -swing
            way = (ux * math.cos(angle) - nx * side * math.sin(angle), uy * math.cos(angle) - ny * side * math.sin(angle))
            leaf((x, y), way, each, sill, top, max(1, int(opening.get("panels", 0)) // 2) if opening.get("panels") else 0, made, index == count - 1, knob)
            x, y = x + way[0] * each, y + way[1] * each
        continue
    way = (ux * math.cos(angle) - nx * side * math.sin(angle), uy * math.cos(angle) - ny * side * math.sin(angle))
    leaf(hinge, way, 2 * half, sill, top, opening.get("panels", 0), made, True, knob)

# Pieces: the real model (the app names its file, scale and turn) at its real size, the base of
# its middle where it stands; others a box.
for item in plan.get("items", []):
    if hung_on(item) in cut_walls:
        continue  # it goes with the wall it hangs on, cut low
    width, depth, tall = [v / 100 for v in (item.get("size") or [60, 60, 60])[:3]]
    x, y = item["at"][0] / 100, item["at"][1] / 100
    lift = item.get("elevation", 0) / 100
    # Overhead pieces (beams, pendants: 180 cm up or more) only from under them, as the 3D view
    # shows them: from above they would hide the rooms.
    if lift >= 1.8 and view["position"][1] >= lift:
        continue
    turn = -math.radians(item.get("rotation", 0))
    model = setup.get("models", {}).get(item["id"])
    if not model and item.get("kind") == "plant":
        # A plant without a model: green, a cone on a pot, as the 3D view draws it.
        bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=min(width, depth) / 2, depth=tall * 0.8,
                                        location=to_blender(x, lift + tall * 0.6, y))
        bpy.context.object.data.materials.append(LEAVES)
        box("Pot", (x, lift + tall * 0.1, y), (min(width, depth) * 0.6, tall * 0.2, min(width, depth) * 0.6), turn, POT)
        continue
    # A piece without a model: a box, of its "finish" (a tile or #RRGGBB: a beam, a shelf) or plain;
    # a lamp's (kind lamp: a downlight, a fitting) glows, and lights the room under it.
    if not model:
        lamp = item.get("kind") == "lamp"
        across, ahead = (math.cos(-turn), math.sin(-turn)), (-math.sin(-turn), math.cos(-turn))  # its right and front on the plan
        for lx, lz, w, d in notched(width, depth, item.get("notch")):
            box(item.get("name", "Piece"), (x + lx * across[0] + lz * ahead[0], lift + tall / 2, y + lx * across[1] + lz * ahead[1]), (w, tall, d), turn,
                GLOW if lamp else surface(item["finish"], (0.6, 0.6, 0.6), 0.8) if item.get("finish") else PIECE)
        if lamp:
            bulb = bpy.data.objects.new("Bulb", bpy.data.lights.new("Bulb", "POINT"))
            bulb.data.energy, bulb.data.shadow_soft_size, bulb.data.color = LAMP, 0.03, (1.0, 0.8, 0.58)
            bulb.location = to_blender(x, lift - 0.03, y)
            scene.collection.objects.link(bulb)
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=model["path"])
    parts = [o for o in bpy.data.objects if o not in before]
    corners = [o.matrix_world @ Vector(c) for o in parts if o.type == "MESH" for c in o.bound_box]
    low = Vector([min(c[i] for c in corners) for i in range(3)])
    high = Vector([max(c[i] for c in corners) for i in range(3)])
    holder = bpy.data.objects.new(item.get("name", "Piece"), None)
    scene.collection.objects.link(holder)
    for part in parts:
        if part.parent is None:
            part.parent = holder
            part.location -= Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
    # Its real size, keeping its proportions; turned as the plan turns the piece, clockwise looking
    # down, after the model's own turn to face the way a piece does.
    # Its "finish" (a tile: a printed fabric from a photo) dresses a made piece's main material.
    if item.get("finish"):
        for part in parts:
            for slot in part.material_slots if part.type == "MESH" else []:
                if slot.material and slot.material.name.startswith("Main"):
                    slot.material = surface(item["finish"], (0.6, 0.6, 0.6), 0.8)
    holder.scale = (model.get("scale", 1),) * 3
    holder.rotation_euler = (0, 0, turn - math.radians(model.get("turn", 0)))
    holder.location = to_blender(x, lift, y)
    # A lamp is lit: a warm bulb in its shade, near the top of one that stands, near the bottom of
    # one that hangs from the ceiling (its top there).
    if model.get("lamp"):
        height = (high.z - low.z) * model.get("scale", 1)
        hanging = lift + height >= tops - 0.05
        bulb = bpy.data.objects.new("Bulb", bpy.data.lights.new("Bulb", "POINT"))
        bulb.data.energy, bulb.data.shadow_soft_size, bulb.data.color = LAMP, 0.03, (1.0, 0.8, 0.58)
        bulb.location = to_blender(x, lift + (min(0.12, height * 0.3) if hanging else height * 0.8), y)
        scene.collection.objects.link(bulb)

# The photograph's light: ceilings over the rooms, daylight coming in through the windows (each a
# portal, which leads the sky's light in) and a soft warm fill under each ceiling.
if inside:
    CEILING = material("Ceiling", (0.9, 0.9, 0.88), 0.9)
    for room in rooms:
        if room.get("outdoors"):
            continue  # a balcony: the sky over it, no lamplight
        # Its height at each of its points ("ceiling_heights", cm): a ceiling that slopes, under a
        # stair or a roof; else level at the walls' top.
        heights = [h / 100 for h in room.get("ceiling_heights", [])]
        heights = heights if len(heights) == len(room["points"]) else [tops] * len(room["points"])
        points = [to_blender(x / 100, high, y / 100) for (x, y), high in zip(room["points"], heights)]
        mesh = bpy.data.meshes.new("Ceiling")
        mesh.from_pydata(points, [], [list(reversed(range(len(points))))])
        ceiling = bpy.data.objects.new("Ceiling", mesh)
        ceiling.data.materials.append(surface(room["ceiling"], (0.9, 0.9, 0.88), 0.9) if room.get("ceiling") else CEILING)
        scene.collection.objects.link(ceiling)
        xs, ys = [x for x, _ in room["points"]], [y for _, y in room["points"]]
        # By day it shines down from the ceiling; in the evening a soft glow in the room's middle
        # lights its ceiling too, as lamps' light does off the floor and the walls.
        lamp = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "POINT" if evening else "AREA"))
        if evening:
            lamp.data.shadow_soft_size = 0.4
        else:
            lamp.data.size = max(0.5, min(max(xs) - min(xs), max(ys) - min(ys)) / 200)
        lamp.data.energy = (10 if evening else 6) * (max(xs) - min(xs)) * (max(ys) - min(ys)) / 10000
        lamp.data.color = (1.0, 0.82, 0.62) if evening else (1.0, 0.93, 0.85)
        lamp.location = to_blender((min(xs) + max(xs)) / 200, tops * (0.6 if evening else 1) - 0.02, (min(ys) + max(ys)) / 200)
        scene.collection.objects.link(lamp)
    walls = {wall["id"]: wall for wall in plan.get("walls", [])}
    for opening in plan.get("openings", []):
        wall = walls.get(opening.get("wall"))
        if opening.get("type") != "window" or not wall:
            continue
        (ax, ay), (bx, by) = [(p[0] / 100, p[1] / 100) for p in (wall["from"], wall["to"])]
        length = math.hypot(bx - ax, by - ay)
        ux, uy = (bx - ax) / length, (by - ay) / length
        at = opening.get("at", 0) / 100
        cx, cy = ax + ux * at, ay + uy * at
        nx, ny = -uy, ux
        if not in_room(cx + nx * 0.3, cy + ny * 0.3):
            nx, ny = -nx, -ny  # the room's side
        sill, high = opening.get("sill", 0) / 100, opening.get("height", 140) / 100
        portal = bpy.data.objects.new("Window light", bpy.data.lights.new("Window light", "AREA"))
        portal.data.shape, portal.data.size, portal.data.size_y = "RECTANGLE", opening.get("width", 100) / 100, high
        portal.data.cycles.is_portal = True
        portal.location = to_blender(cx - nx * 0.1, sill + high / 2, cy - ny * 0.1)
        # An area light shines down its own -z: turned to face into the room.
        portal.rotation_euler = to_blender(nx, 0, ny).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(portal)

# Daylight: the sky, and the sun from the windows' side, high and to the south.
world = bpy.data.worlds.new("Sky")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.12, 0.16, 0.3, 1) if evening else (0.75, 0.82, 0.95, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.05 if evening else 1.2
if inside:
    # Seen through a window, the outside: a blue sky over a hazy horizon and the ground below it,
    # darker than the light it gives the room, so the window shows more than white.
    nodes, links = world.node_tree.nodes, world.node_tree.links
    height = nodes.new("ShaderNodeSeparateXYZ")
    links.new(nodes.new("ShaderNodeTexCoord").outputs["Generated"], height.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.47, (0.16, 0.17, 0.14, 1)
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.75, (0.18, 0.32, 0.65, 1)
    horizon = ramp.color_ramp.elements.new(0.505)
    horizon.color = (0.62, 0.7, 0.8, 1)
    remap = nodes.new("ShaderNodeMath")
    remap.operation, remap.inputs[1].default_value, remap.inputs[2].default_value = "MULTIPLY_ADD", 0.5, 0.5
    links.new(height.outputs["Z"], remap.inputs[0])
    links.new(remap.outputs["Value"], ramp.inputs["Fac"])
    outside = nodes.new("ShaderNodeBackground")
    links.new(ramp.outputs["Color"], outside.inputs["Color"])
    outside.inputs["Strength"].default_value = 0.04 if evening else 0.8
    mix = nodes.new("ShaderNodeMixShader")
    links.new(nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], mix.inputs["Fac"])
    links.new(nodes["Background"].outputs["Background"], mix.inputs[1])
    links.new(outside.outputs["Background"], mix.inputs[2])
    links.new(mix.outputs["Shader"], nodes["World Output"].inputs["Surface"])
if not evening:
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.data.angle = math.radians(4)
    sun.rotation_euler = (math.radians(48), 0, math.radians(30))
    scene.collection.objects.link(sun)

# The camera where the 3D view's is, at its eye's height (Q and E there lower and raise it).
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
eye, aim = list(view["position"]), list(view["target"])
camera.location = to_blender(*eye)
camera.rotation_euler = (to_blender(*aim) - camera.location).to_track_quat("-Z", "Y").to_euler()
if inside:
    camera.data.lens = 20  # a full frame's 20 mm across the pane's wide picture: a small room whole
else:
    camera.data.sensor_fit = "VERTICAL"
    camera.data.angle = math.radians(view.get("fov", 42))
camera.data.clip_end = 400

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = setup.get("samples", 16)
# Upstream's lite build, which Dolly's Blender is, has no OpenImageDenoise: there, samples alone.
import _cycles
scene.cycles.use_denoising = setup.get("denoise", True) and _cycles.with_openimagedenoise
scene.cycles.sample_clamp_indirect = 10
# A room needs few bounces: light from a window, off a wall or two, through a pane. After the
# first, ambient occlusion stands for the rest (Cycles' fast GI), and no caustics: an eye-level
# room at 32 samples in about a third of the time 48 took, and as clean once smoothed.
scene.cycles.max_bounces, scene.cycles.diffuse_bounces, scene.cycles.glossy_bounces = 6, 3, 2
scene.cycles.transmission_bounces, scene.cycles.transparent_max_bounces = 4, 4
scene.cycles.use_fast_gi, scene.cycles.fast_gi_method, scene.cycles.ao_bounces_render = True, "REPLACE", 1
world.light_settings.distance = 3.0
scene.cycles.caustics_reflective = scene.cycles.caustics_refractive = False
scene.render.resolution_x, scene.render.resolution_y = setup.get("size", [960, 540])
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
scene.view_settings.view_transform = "AgX"
# A room a little darker than its windows by day; by lamplight brighter, as a phone takes it.
scene.view_settings.exposure = (0.2 if evening else -0.3) if inside else 0.0
# The grain of few samples: this Blender has no denoiser (no OpenImageDenoise), so Blender's
# compositor blurs each pixel with its neighbours of the same surface (an edge-aware blur guided
# by the surfaces' normals and colours), which keeps edges and textures. Against a 512-sample
# denoised render of a lamp-lit room: 34.6 dB PSNR at 32 samples, where ffmpeg's smoothing gave
# 28.8, at no cost in time.
if not scene.cycles.use_denoising:
    layer = scene.view_layers[0]
    layer.use_pass_normal = layer.use_pass_diffuse_color = True
    tree = bpy.data.node_groups.new("Grain", "CompositorNodeTree")
    tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    layers = tree.nodes.new("CompositorNodeRLayers")
    guide = tree.nodes.new("ShaderNodeMix")
    guide.data_type, guide.blend_type = "RGBA", "ADD"
    guide.inputs["Factor"].default_value = 1.0
    blur = tree.nodes.new("CompositorNodeBilateralblur")
    blur.inputs["Size"].default_value, blur.inputs["Threshold"].default_value = 3, 0.05
    result = tree.nodes.new("NodeGroupOutput")
    tree.links.new(layers.outputs["Normal"], guide.inputs[6])
    tree.links.new(layers.outputs["Diffuse Color"], guide.inputs[7])
    tree.links.new(layers.outputs["Image"], blur.inputs["Image"])
    tree.links.new(guide.outputs[2], blur.inputs["Determinator"])
    tree.links.new(blur.outputs["Image"], result.inputs[0])
    scene.compositing_node_group = tree
scene.render.filepath = out
built = time.time()
# Its progress, a line each sample, for the app's busy line: "sample 12 of 32".
shown = [""]
def progress(stats):
    found = re.search(r"Sample (\d+)/(\d+)", stats)
    if found and found[0] != shown[0]:
        shown[0] = found[0]
        print(f"sample {found[1]} of {found[2]}", flush=True)
bpy.app.handlers.render_stats.append(progress)
bpy.ops.render.render(write_still=True)
print(f"render: scene in {built - started:.1f} s, Cycles in {time.time() - built:.1f} s, "
      f"{scene.render.resolution_x}x{scene.render.resolution_y}, {scene.cycles.samples} samples"
      + (", denoised" if scene.cycles.use_denoising else ""))
