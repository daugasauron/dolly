# The plan as Blender sees it, rendered by Cycles: blender -b --factory-startup --python render.py --
# SCENE.json OUT.png. SCENE holds the plan, the 3D view's camera (metres, in the app's space: x right,
# y up, z down the plan) and the picture's size and samples. Floors and walls get plain materials,
# windows glass; a piece with a real model gets its glTF from ~/.cache/models, others a box.
import bpy, json, math, os, sys, time
from mathutils import Vector

scene_path, out = sys.argv[sys.argv.index("--") + 1:][:2]
setup = json.load(open(scene_path))
plan = setup["plan"]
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
        shader.inputs["Transmission Weight"].default_value = 1.0
        shader.inputs["Roughness"].default_value = 0.02
    return made


def box(name, centre, size, turn, mat):
    """A box in the app's space: centre and size in metres (x, y up, z), turned about y."""
    bpy.ops.mesh.primitive_cube_add(size=1)
    made = bpy.context.object
    made.name = name
    made.scale = (size[0], size[2], size[1])
    made.rotation_euler = (0, 0, turn)
    made.location = to_blender(*centre)
    made.data.materials.append(mat)
    return made


FLOOR = material("Floor", (0.55, 0.42, 0.3), 0.55)
WALL = material("Wall", (0.86, 0.84, 0.8), 0.9)
GLASS = material("Glass", (0.9, 0.95, 1.0), glass=True)
PIECE = material("Piece", (0.7, 0.68, 0.64), 0.7)

# Floors: each room's outline, or the plan's extent.
rooms = plan.get("rooms") or []
for room in rooms:
    points = [to_blender(x / 100, 0, y / 100) for x, y in room["points"]]
    mesh = bpy.data.meshes.new(room.get("name", "Room"))
    mesh.from_pydata(points, [], [list(range(len(points)))])
    floor = bpy.data.objects.new(room.get("name", "Room"), mesh)
    floor.data.materials.append(FLOOR)
    scene.collection.objects.link(floor)

# Walls: solid between and around their openings; windows hold glass. A wall between the eye and
# what it looks at is cut low, as the 3D view shows it faint, so that the rooms behind it show.
view = setup["camera"]
eye, aim = (view["position"][0], view["position"][2]), (view["target"][0], view["target"][2])
def between(a, b):
    across = (-(b[1] - a[1]), b[0] - a[0])
    side = lambda point: (point[0] - a[0]) * across[0] + (point[1] - a[1]) * across[1]
    return (side(eye) > 0) != (side(aim) > 0) and math.dist(eye, aim) > 0.3
for wall in plan.get("walls", []):
    (ax, ay), (bx, by) = wall["from"], wall["to"]
    length = math.hypot(bx - ax, by - ay) / 100
    if length < 0.01:
        continue
    height = 0.15 if between((ax / 100, ay / 100), (bx / 100, by / 100)) else wall.get("height", 240) / 100
    thick = wall.get("thickness", 10) / 100
    ux, uy = (bx - ax) / 100 / length, (by - ay) / 100 / length
    turn = math.atan2(uy, ux)  # about Blender's z, which is the app's y turned: plan y is Blender -y
    def piece(start, end, bottom, top, mat=WALL):
        if end - start < 0.005 or top - bottom < 0.005:
            return
        middle = (start + end) / 2
        centre = (ax / 100 + ux * middle, (bottom + top) / 2, ay / 100 + uy * middle)
        box(wall["id"], centre, (end - start, top - bottom, thick if mat is WALL else 0.01), -turn, mat)
    openings = sorted((o for o in plan.get("openings", []) if o.get("wall") == wall["id"]), key=lambda o: o.get("at", 0))
    start = 0.0
    for opening in openings:
        half = opening.get("width", 80) / 200
        left, right = opening.get("at", 0) / 100 - half, opening.get("at", 0) / 100 + half
        sill = opening.get("sill", 0) / 100
        top = min(height, sill + opening.get("height", 205) / 100)
        piece(start, left, 0, height)
        piece(left, right, 0, sill)
        piece(left, right, top, height)
        if opening.get("type") == "window":
            piece(left, right, sill, top, GLASS)
        start = max(start, right)
    piece(start, length, 0, height)

# Pieces: the real model at its real size, the base of its middle where it stands; others a box.
home = os.environ.get("HOME", "/home/dolly")
for item in plan.get("items", []):
    width, depth, tall = [v / 100 for v in (item.get("size") or [60, 60, 60])[:3]]
    x, y = item["at"][0] / 100, item["at"][1] / 100
    lift = item.get("elevation", 0) / 100
    turn = -math.radians(item.get("rotation", 0))
    folder = os.path.join(home, ".cache", "models", item.get("model") or "-")
    found = [name for name in os.listdir(folder) if name.endswith(".gltf")] if os.path.isdir(folder) else []
    if not found:
        box(item.get("name", "Piece"), (x, lift + tall / 2, y), (width, tall, depth), turn, PIECE)
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(folder, found[0]))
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
    # Its real size, keeping its proportions, times the piece's scale.
    holder.scale = (item.get("scale", 1),) * 3
    # The app turns a piece clockwise on the plan; on Blender's z, looking down, that is clockwise too.
    holder.rotation_euler = (0, 0, turn)
    holder.location = to_blender(x, lift, y)

# Daylight: the sky, and the sun from the windows' side, high and to the south.
world = bpy.data.worlds.new("Sky")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.75, 0.82, 0.95, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.2
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.5
sun.data.angle = math.radians(4)
sun.rotation_euler = (math.radians(48), 0, math.radians(30))
scene.collection.objects.link(sun)

# The camera where the 3D view's is.
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
camera.location = to_blender(*view["position"])
camera.rotation_euler = (to_blender(*view["target"]) - camera.location).to_track_quat("-Z", "Y").to_euler()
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
scene.render.resolution_x, scene.render.resolution_y = setup.get("size", [960, 540])
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
scene.view_settings.view_transform = "AgX"
scene.render.filepath = out
built = time.time()
bpy.ops.render.render(write_still=True)
print(f"render: scene in {built - started:.1f} s, Cycles in {time.time() - built:.1f} s, "
      f"{scene.render.resolution_x}x{scene.render.resolution_y}, {scene.cycles.samples} samples, "
      f"denoised {scene.cycles.use_denoising}")
