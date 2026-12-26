# The bench: a bell of bronze under Blender's sculpting, on a screen that fingers touch or with a mouse. A tap with STRIKE rings it where it
# is tapped. After each stroke of a tool the whole body goes to `bell-tones`, which says how it rings now, and `bell-voice` sounds it.
# `touch-fingers` says what points at the screen, a line each (demos/creature); it goes to Blender as the events of a mouse.
import collections, math, os, re, shutil, subprocess, time
import bmesh, blf, bpy, gpu
import numpy as np
from bpy_extras import view3d_utils
from gpu_extras.batch import batch_for_shader
from mathutils import Matrix, Quaternion, Vector

GROUND, LINE, YELLOW, TEXT, DIM = (0.055, 0.055, 0.055, 1), (0.21, 0.2, 0.17, 1), (0.95, 0.83, 0.36, 1), (0.8, 0.78, 0.72, 1), (0.5, 0.48, 0.42, 1)
BRUSHES = "brushes/essentials_brushes-mesh_sculpt.blend/Brush/"
# The bar: a label, and a brush with whether it cuts instead of adding, or what a tap does.
TOOLS = [("STRIKE", ("", False)), ("ADD", ("Clay", False)), ("CUT", ("Clay", True)), ("PULL", ("Snake Hook", False)), ("SMOOTH", ("Smooth", False)),
         ("DRILL", ("", False)), ("SIZE", "size"), ("UNDO", "undo"), ("NEW", "new"), ("HANG", "hang")]
FILE = os.environ.get("BELL_FILE", "/bells/bell.body")
# What one begins with, NEW after NEW: the wall outside and inside from the lip to the crown, in millimetres from the axis and up.
FORMS = [("church bell", [(500, 0), (487, 50), (445, 120), (385, 220), (335, 360), (300, 500), (275, 640), (255, 720), (210, 775), (120, 800), (60, 806), (0, 808)],
                         [(478, 0), (418, 50), (392, 120), (345, 220), (299, 360), (264, 500), (238, 640), (217, 700), (180, 738), (120, 755), (60, 760), (0, 762)]),
         ("temple bell", [(330, 0), (334, 60), (322, 130), (312, 300), (304, 500), (292, 700), (262, 810), (190, 880), (100, 910), (0, 918)],
                         [(262, 0), (264, 60), (272, 130), (270, 300), (262, 500), (248, 700), (218, 770), (160, 822), (90, 846), (0, 852)]),
         ("bowl", [(470, 420), (478, 360), (470, 280), (430, 180), (350, 90), (240, 34), (120, 8), (0, 0)],
                  [(440, 420), (446, 360), (440, 285), (402, 196), (328, 114), (226, 62), (114, 38), (0, 30)])]
SAYS = os.environ.get("BELL_SAYS", "/tmp/bell.says")
FINE = float(os.environ.get("BELL_SIZE", "0.07"))
FONT = blf.load(os.environ.get("BELL_FONT", "/usr/share/fonts/IosevkaTerm-SemiBold.ttf"))  # The page's; each letter is half as wide as high.
METRE = 2.2     # The bell's metres are drawn so much larger.
# Where each lamp is, its light and its shine, and how soft it is.
LAMPS = [((-0.8, 0.35, 0.5), (1.0, 0.86, 0.66), (1.0, 0.86, 0.62), 0.25), ((-0.5, -0.2, 0.8), (0.18, 0.17, 0.15), (0.75, 0.62, 0.42), 0.08),
         ((0.3, -0.9, 0.1), (0.1, 0.07, 0.04), (0.16, 0.1, 0.05), 1.0), ((0.9, 0.2, -0.5), (0.05, 0.07, 0.1), (0.3, 0.38, 0.5), 0.35)]
GRAIN = 0.008   # Metres from point to point of its skin.
# The abbey, Godot with it, is a package that is fetched while one is at the bench already; its record is there once all of it is.
ABBEY, COMES = os.environ.get("BELL_ABBEY", "/etc/dolly/files/bell-abbey"), "/tmp/bell-abbey.log"
FETCH = os.environ.get("BELL_FETCH", "amy install --progress bell-abbey").split(" ")
NOTES = ["C", "C#", "D", "E\u266d", "E", "F", "F#", "G", "A\u266d", "A", "B\u266d", "B"]
TABLE = 25      # How wide the tones' list is, in the height of its letters.


class Bench:
    def __init__(self):
        self.tool = 0
        self.size = FINE            # The brush's radius over the screen's width.
        self.fingers = {}           # id: [x, y] in the window's pixels from its bottom left
        self.mode = None            # What the fingers on the screen do: sculpt, orbit, move, size, tap
        self.before = None
        self.pending = b""
        self.spin = Vector((0.0, 0.0))
        self.held, self.hover, self.rested = 0, None, None
        # The frame at which HANG was pressed, at which nothing was waited for any more, and at which its last words went.
        self.stale = self.leaving = self.going = self.silent = None
        self.tones, self.pairs, self.reckoning, self.first, self.where = [], {}, None, True, None  # What it rings; the program that reckons it; the last place worked at.
        self.sounding = self.trouble = None  # The points its tones are said for.
        self.was, self.voiced = None, "now"  # What it rang before the last stroke, and which of the two is sounded.
        self.alone = None           # The tone heard alone, whose still places are shown.
        self.form = 0               # Of FORMS, the one begun with.
        self.rings = []             # Where it was struck, and when.
        self.past = collections.deque(maxlen=12)
        self.touch = os.path.exists(os.path.join(os.path.dirname(FILE), "touch"))  # Fingers, says the page.
        self.framed = None          # The size of the view the bell was last framed for.
        self.beside = None          # Where a finger came down beside the bell.
        self.coming, self.failed, self.tried = None, False, False  # The program that fetches the abbey; whether it came to nothing.
        self.gone = None            # When it said that it leaves.
        self.drawn, self.shown = 0, os.environ.get("BELL_SHOWN")
        self.shaped = 0             # Strokes so far: the first ones are told what to do.
        os.makedirs(os.path.dirname(FILE), exist_ok=True)
        command = os.environ.get("BELL_FINGERS", "fingers")
        self.hand = subprocess.Popen(command.split(" "), stdout=subprocess.PIPE)
        self.source = self.hand.stdout
        os.set_blocking(self.source.fileno(), False)

    # The view: its area, its region and the region's view.
    def view(self):
        self.window = bpy.context.window_manager.windows[0]
        self.area = max((area for area in self.window.screen.areas if area.type == "VIEW_3D"), key=lambda area: area.width * area.height)
        self.region = next(region for region in self.area.regions if region.type == "WINDOW")
        return self.area.spaces.active.region_3d

    def context(self):
        return bpy.context.temp_override(window=self.window, area=self.area, region=self.region)

    # The bar: the width and height of a cell and how many are in a row, two rows on an upright screen and one on a wide one.
    def bar(self):
        width, height = self.region.width, self.region.height
        return (width / 5, width / 5 * 0.72, 5) if height > width else (width / 10, height * 0.145, 10) if self.touch else (min(width / 10, max(height, 480) * 0.16), max(height * 0.1, 50), 10)

    # The bar's cell at a place in the region, or -1.
    def cell(self, x, y):
        wide, high, row = self.bar()
        column = int((x - (self.region.width - wide * row) / 2) // wide)
        rows = len(TOOLS) // row
        return (rows - 1 - int(y // high)) * row + column if y < rows * high and 0 <= column < row else -1

    def pick(self, index):
        self.tool = index
        name = TOOLS[index][1][0]
        if name:
            with self.context():
                bpy.ops.brush.asset_activate(asset_library_type="ESSENTIALS", relative_asset_identifier=BRUSHES + name)
        self.brush()

    def brush(self):
        settings, brush = bpy.context.scene.tool_settings, bpy.context.scene.tool_settings.sculpt.brush
        size = int(self.size * min(self.region.width, self.region.height) * (2 if TOOLS[self.tool][0] == "PULL" else 1))
        settings.sculpt.show_brush = settings.sculpt.show_brush_on_surface = False
        settings.sculpt.unified_paint_settings.size = size
        brush.size = size
        # What is pulled stays at the finger; what is added or cut in one stroke is heard.
        settings.sculpt.unified_paint_settings.strength = brush.strength = {"SMOOTH": 0.6, "PULL": 1}.get(TOOLS[self.tool][0], 0.75)
        brush.use_pressure_strength = brush.use_pressure_size = False
        # A tool on the outside leaves the inside alone, which is what makes the wall thicker or thinner; what is pulled takes the whole wall along.
        brush.use_frontface = TOOLS[self.tool][0] != "PULL"

    def event(self, kind, value, x, y, **keys):
        self.window.event_simulate(type=kind, value=value, x=int(x), y=int(y), **keys)

    def hits(self, x, y):
        view, at = self.view(), Vector((x - self.region.x, y - self.region.y))
        start = view3d_utils.region_2d_to_origin_3d(self.region, view, at)
        way = view3d_utils.region_2d_to_vector_3d(self.region, view, at)
        self.met = self.solid.ray_cast(start, way)
        return self.met[0] is not None

    # The skin for the test of a finger on it, made again after each stroke.
    def feel(self):
        from mathutils.bvhtree import BVHTree
        mesh = bpy.data.objects["Bell"].data
        self.points = np.empty((len(mesh.vertices), 3), np.float32)
        mesh.vertices.foreach_get("co", self.points.ravel())
        self.floor = Floor(self.points)
        self.solid = BVHTree.FromObject(bpy.data.objects["Bell"], bpy.context.evaluated_depsgraph_get())

    def down(self, id, x, y):
        self.fingers[id] = [x, y]
        view = self.view()
        self.spin = Vector((0.0, 0.0))
        if len(self.fingers) == 1:
            cell = self.cell(x - self.region.x, y - self.region.y)
            self.at = Vector((x, y))
            line, word = (part(x - self.region.x, y - self.region.y) for part in (self.line, self.word))
            if word:
                self.listen(word)
                self.mode = "tap"
            elif line is not None:
                self.hear(line)
                self.mode = "tap"
            elif cell >= 0:
                what = TOOLS[cell][1]
                if isinstance(what, tuple):
                    self.pick(cell)
                else:
                    self.do(what)
                self.mode = "size" if what == "size" else "tap"
            elif self.hits(x, y) and TOOLS[self.tool][0] == "STRIKE":
                self.strike(self.met[0])
                self.mode = "orbit"
            elif self.hits(x, y) and TOOLS[self.tool][0] == "DRILL":
                self.drill()
                self.mode = "tap"
            elif self.hits(x, y):
                self.where = self.met[0]
                # The stroke waits a moment: a second finger makes it a move of the view.
                self.mode, self.since, self.path = "touching", time.monotonic(), [(x, y)]
            else:
                self.mode, self.beside = "orbit", (x, y)
        elif len(self.fingers) == 2 and self.mode in ("touching", "orbit", "move"):
            self.mode, self.before = "move", None

    def begin(self):
        self.mode = "sculpt"
        self.colour(None)
        self.keep()
        self.cut = TOOLS[self.tool][1][1]
        x, y = self.path[0]
        self.event("MOUSEMOVE", "NOTHING", x, y)
        self.event("LEFTMOUSE", "PRESS", x, y, ctrl=self.cut)
        for x, y in self.path[1:]:
            self.event("MOUSEMOVE", "NOTHING", x, y, ctrl=self.cut)

    def move(self, id, x, y):
        if id not in self.fingers:
            return
        last, self.fingers[id] = self.fingers[id], [x, y]
        view = self.view()
        if self.mode == "touching":
            self.path.append((x, y))
        elif self.mode == "sculpt":
            self.event("MOUSEMOVE", "NOTHING", x, y, ctrl=self.cut)
        elif self.mode == "orbit":
            self.spin = Vector((x - last[0], y - last[1])) / min(self.region.width, self.region.height) * 4
            self.turn(self.spin)
        elif self.mode == "size":
            self.size = min(0.4, max(0.03, self.size + (x - last[0]) / self.region.width * 0.5))
            self.brush()
        elif self.mode == "move" and len(self.fingers) == 2:
            one, two = (Vector(at) for at in self.fingers.values())
            now = ((one + two) / 2, (two - one).length, math.atan2(two.y - one.y, two.x - one.x))
            if self.before:
                middle, spread, angle = self.before
                scale = max(0.5, min(2, now[1] / max(spread, 1)))
                view.view_distance = min(12, max(1.0, view.view_distance / scale))
                depth = view.view_distance / self.region.width * 1.15
                view.view_location -= view.view_rotation @ Vector((now[0].x - middle.x, now[0].y - middle.y, 0)) * depth
                view.view_rotation = view.view_rotation @ Quaternion((0, 0, 1), -(now[2] - angle))
            self.before = now

    def turn(self, by):
        # About the bell, which stays where it is on the screen.
        view, middle = self.view(), Vector((0, 0, float(self.points[:, 2].min() + self.points[:, 2].max()) / 2))
        off = view.view_rotation.inverted() @ (middle - view.view_location)
        view.view_rotation = Quaternion((0, 0, 1), -by.x) @ view.view_rotation @ Quaternion((1, 0, 0), by.y)
        view.view_location = middle - view.view_rotation @ off

    def up(self, id):
        at = self.fingers.pop(id, None)
        if self.mode == "touching":
            self.begin()
        if self.mode == "orbit" and at and self.beside and (Vector(at) - Vector(self.beside)).length < 6:
            self.frame()  # A tap beside it shows it whole.
        self.beside = None
        if self.mode == "sculpt" and at:
            self.event("LEFTMOUSE", "RELEASE", *at, ctrl=self.cut)
            self.spin, self.stale = Vector((0.0, 0.0)), time.monotonic()
        if not self.fingers:
            self.mode = None
        elif self.mode == "move":
            self.mode = "rest"

    def worked(self):
        self.shaped += 1
        if len(self.tones) and self.sounding is not None:
            shutil.copyfile(FILE[:-5] + ".tones", FILE[:-5] + ".was.tones")
            self.was = self.tones, self.shapes, self.sounding
        self.stale = None
        self.even()
        self.feel()
        self.save()
        self.reckon()

    # Where the skin is drawn long it gets more points; everywhere else it stays as it is.
    def even(self, cut=None):
        mesh = bpy.data.objects["Bell"].data
        ends = np.empty(len(mesh.edges) * 2, np.int32)
        mesh.edges.foreach_get("vertices", ends)
        points = np.empty((len(mesh.vertices), 3), np.float32)
        mesh.vertices.foreach_get("co", points.ravel())
        long = GRAIN * METRE * 1.9
        if not cut and np.count_nonzero(np.linalg.norm(points[ends[::2]] - points[ends[1::2]], axis=1) > long) < 20:
            return
        bpy.ops.object.mode_set(mode="OBJECT")
        skin = bmesh.new()
        skin.from_mesh(mesh)
        for halved in range(7):  # A few slivers never get short.
            bmesh.ops.triangulate(skin, faces=[face for face in skin.faces if len(face.verts) > 3])
            split = [edge for edge in skin.edges if edge.calc_length() > long]
            if len(split) < 20 or halved == 6 or len(skin.verts) > 400000:
                break
            made = bmesh.ops.subdivide_edges(skin, edges=split, cuts=1)["geom_inner"]
            if not cut:
                bmesh.ops.smooth_vert(skin, verts=[part for part in made if isinstance(part, bmesh.types.BMVert)], factor=0.3, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        if cut:  # The hole's rim is broken, as a file would.
            place, way, wide = cut
            rim = [point for point in skin.verts if ((off := point.co - place) - way * off.dot(way)).length < wide * 1.12 + 0.006 and abs(off.dot(way)) < 0.5]
            for _ in range(4):
                bmesh.ops.smooth_vert(skin, verts=rim, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        skin.to_mesh(mesh)
        skin.free()
        mesh.polygons.foreach_set("use_smooth", np.ones(len(mesh.polygons), bool))
        mesh.update()
        bpy.ops.object.mode_set(mode="SCULPT")

    # What it was before a stroke, to go back to.
    def keep(self):
        self.past.append(body())

    def say(self, line):
        with open(SAYS, "a") as file: file.write(line + "\n")

    # The lowest tones first, which is quick; then, while nothing else is done, more of them.
    def reckon(self, many=24):
        self.halt()
        self.begun, self.first = time.monotonic(), many == 24
        self.reckoning = subprocess.Popen(["bell-tones", FILE, FILE[:-5] + ".tones", os.environ.get("BELL_CUBE", "0.08"), str(many)], stdout=subprocess.DEVNULL)

    def halt(self):
        if self.reckoning and self.reckoning.poll() is None:
            self.reckoning.kill()
            self.reckoning.wait()
        self.reckoning = None

    # The tones are there: they are read for the list, and the bell is struck where it was worked at.
    def reckoned(self):
        good, self.reckoning = self.reckoning.returncode == 0, None
        if good:
            self.take()
            self.paired()
        elif self.first:
            self.tones, self.trouble = [], "This body does not ring: is there a wall left?"
        if good and self.first:
            self.strike(self.where or self.bow())
            self.reckon(64)

    def take(self):
        with open(FILE[:-5] + ".tones", "rb") as file:
            count, points = np.fromfile(file, np.int32, 2)
            self.weight, _ = np.fromfile(file, np.float32, 2)
            self.tones = np.fromfile(file, np.float32, count * 4).reshape(-1, 4)
            self.shapes = np.fromfile(file, np.int16, count * points).reshape(count, points)
        self.trouble, self.voiced = None, "now"
        self.sounding = self.points if len(self.points) == points else None
        self.say("body " + FILE[:-5] + ".tones")
        print(f"TONES {time.monotonic() - self.begun:.2f} s", count, " ".join(f"{tone[0]:.1f}" for tone in self.tones[:12]), flush=True)

    # Which of its tones was which before the stroke: the one that moves the same places. For each line now, the line then or None.
    def paired(self):
        self.pairs = {}
        if not self.was or self.sounding is None:
            return
        tones, shapes, points = self.was
        some = np.arange(0, len(points), max(1, len(points) // 250))
        far = np.array([((self.sounding - points[at]) ** 2).sum(1) for at in some])
        there, near = far.argmin(1), far.min(1) < 0.05 ** 2
        def moves(shapes, places):
            found = shapes[:, places[near]].astype(np.float32)
            return found / np.maximum(1e-6, np.linalg.norm(found, axis=1))[:, None]
        alike = (moves(self.shapes, there) @ moves(shapes, some).T) ** 2
        before = self.lines(tones)
        for line in self.lines():
            score, best = max(((alike[np.ix_(line[5], other[5])].sum(1).mean(), number) for number, other in enumerate(before)), default=(0, 0))
            if score > 0.5:
                self.pairs[line[0]] = before[best]

    # Either sound again at the place last worked at: what it was, or what it is.
    def listen(self, which):
        self.colour(None)
        if which == "was":
            place = np.array(self.where or self.bow(), np.float32)
            self.voiced = "was"
            self.say("body " + FILE[:-5] + ".was.tones")
            self.say(f"hit {np.argmin(((self.was[2] - place) ** 2).sum(1))} 1")
        else:
            self.strike(self.where or self.bow())

    def voice(self):
        if self.voiced != "now":
            self.voiced = "now"
            self.say("body " + FILE[:-5] + ".tones")

    # Where a clapper would strike: low on the outside, towards the eye.
    def bow(self):
        way = self.view().view_rotation @ Vector((0, 0, 1))
        low, high = self.points[:, 2].min(), self.points[:, 2].max()
        near = np.abs(self.points[:, 2] - (low + (high - low) * 0.12)) < GRAIN * METRE
        at = np.flatnonzero(near)[np.argmax(self.points[near] @ np.array(way))] if near.any() else 0
        return Vector(self.points[at])

    def strike(self, place, speed=1.0):
        self.colour(None)
        self.where = Vector(place)
        self.rings.append((self.where.copy(), time.monotonic()))
        if len(self.tones) and self.sounding is not None:
            self.voice()
            self.say(f"hit {np.argmin(((self.sounding - np.array(place, np.float32)) ** 2).sum(1))} {speed}")

    # The list's tones, lowest first: two that lie so near that one hears them as one beating are one line.
    def lines(self, tones=None):
        found = []
        for index, (hertz, seconds, air, _) in enumerate(self.tones if tones is None else tones):
            if found and hertz / found[-1][1] < 1.03 and found[-1][3] == 1:
                found[-1][2], found[-1][3] = hertz - found[-1][1], 2
                found[-1][5].append(index)
            elif air > 0.004:
                found.append([index, hertz, 0, 1, seconds, [index]])
        return found[:(5 if self.region.height > self.region.width else 7) if tones is None else 14]

    def line(self, x, y):
        size, top = self.type()
        if len(self.tones) == 0 or x > size * TABLE: return None
        at = (self.region.height - top - y) / (size * 1.75) - 0.25
        return int(at) if 0 <= at < len(self.lines()) else None

    # The two words over the columns: what is touched there.
    def word(self, x, y):
        size, top = self.type()
        if not self.was or not len(self.tones) or abs(self.region.height - top - y + size * 0.35) > size * 0.9 or x > size * 9.5: return None
        return "was" if x < size * 5 else "now"

    # One tone alone, and where the bell stands still in it.
    def hear(self, line):
        index = self.lines()[line][0]
        self.alone = None if self.alone == index else index
        self.colour(self.alone)
        self.voice()
        self.say("still" if self.alone is None else f"one {index} 0.35")

    def colour(self, tone):
        mesh = bpy.data.objects["Bell"].data
        if tone is None:
            if self.alone is None: return
            self.alone = None
        skin = mesh.color_attributes.get("Skin") or mesh.color_attributes.new("Skin", "BYTE_COLOR", "POINT")
        mesh.color_attributes.active_color = skin
        if tone is None or self.sounding is None or len(self.shapes[tone]) != len(mesh.vertices):
            shown = np.ones(len(mesh.vertices) * 4, np.float32)
        else:
            moves = np.abs(self.shapes[tone] / 32767.0)
            high = np.clip(moves / max(1e-6, np.percentile(moves, 97)), 0, 1)
            shown = np.stack([0.05 + 0.95 * high, 0.09 + 0.81 * high, 0.16 + 0.24 * high, np.ones_like(high)], 1).astype(np.float32).ravel()
        skin.data.foreach_set("color_srgb", shown)
        # Under sculpting, and in the bronze's light, Blender shows no colours.
        self.area.spaces.active.shading.color_type = "MATERIAL" if tone is None else "VERTEX"
        bpy.ops.object.mode_set(mode="SCULPT" if tone is None else "OBJECT")

    # A hole through the wall that was met, as wide as the brush.
    def drill(self):
        self.colour(None)
        self.keep()
        place, normal = self.met[0], self.met[1].normalized()
        self.where = place.copy()
        inner = self.solid.ray_cast(place - normal * 0.002, -normal)
        deep = (inner[0] - place).length if inner[0] is not None else 0.1
        view = self.view()
        wide = max(0.02, self.size * min(self.region.width, self.region.height) * view.view_distance / max(self.region.width, self.region.height) * 0.72)
        bpy.ops.object.mode_set(mode="OBJECT")
        rod = bpy.data.meshes.new("Rod")
        turn, half, turns = normal.to_track_quat("Z", "Y"), deep / 2 + 0.04, 40
        round_ = [(wide * math.cos(i / turns * math.tau), wide * math.sin(i / turns * math.tau)) for i in range(turns)]
        rod.from_pydata([place - normal * deep / 2 + turn @ Vector((*at, z)) for z in (-half, half) for at in round_], [],
                        [tuple(range(turns))[::-1], tuple(range(turns, 2 * turns))] + [(i, (i + 1) % turns, turns + (i + 1) % turns, turns + i) for i in range(turns)])
        thing, bell = bpy.data.objects.new("Rod", rod), bpy.data.objects["Bell"]
        bpy.context.collection.objects.link(thing)
        bore = bell.modifiers.new("Bore", "BOOLEAN")
        bore.operation, bore.object, bore.solver = "DIFFERENCE", thing, "FLOAT"
        bpy.context.view_layer.objects.active = bell
        bpy.ops.object.modifier_apply(modifier="Bore")
        bpy.data.objects.remove(thing)
        bpy.ops.object.mode_set(mode="SCULPT")
        self.even((place, normal, wide))
        self.stale = time.monotonic()

    # The mouse has rested on HANG for half a second.
    def over_hang(self):
        if not self.hover or self.held:
            return False
        self.view()
        on = self.cell(self.hover[0] - self.region.x, self.hover[1] - self.region.y) == len(TOOLS) - 1
        self.rested = (self.rested or time.monotonic()) if on else None
        return on and time.monotonic() - self.rested > 0.5

    # The mouse where it does what no finger does; its left button is a finger.
    def mouse(self, phase, x, y, button):
        self.hover = (x, y)
        if phase == "D" and button:
            self.view()
            self.spin = Vector((0.0, 0.0))
            self.held, self.last = button, (x, y)
        elif phase == "U" and button:
            self.held = 0
        elif self.held:
            view, by = self.view(), Vector((x - self.last[0], y - self.last[1]))
            self.last = (x, y)
            if self.held == 2:
                self.turn(by / min(self.region.width, self.region.height) * 4)
            else:
                view.view_location -= view.view_rotation @ Vector((*by, 0)) * view.view_distance / max(self.region.width, self.region.height) * 1.15
        return button or self.held

    def wheel(self, lines):
        view = self.view()
        view.view_distance = min(12, max(1.0, view.view_distance * 1.1 ** max(-4, min(4, lines))))

    def key(self, name, modifiers):
        self.view()
        if name.lower() == "z" and modifiers & 2:
            self.do("undo")
        elif name in "123456":
            self.pick(int(name) - 1)
        elif name in "[]":
            self.size = min(0.4, max(0.03, self.size * (0.87 if name == "[" else 1.15)))
            self.brush()
        elif name.lower() in "fng":
            self.do({"f": "whole", "n": "new", "g": "hang"}[name.lower()])

    def do(self, what):
        if what == "whole":
            self.frame()
        elif what == "hang":
            if self.silent is not None: return
            self.save()
            self.going, self.leaving = None, None if self.leaving else self.drawn  # Touched again while the abbey is still coming, one stays.
            if self.leaving:
                self.fetch()
        elif what in ("undo", "new") and (what == "new" or self.past):
            if what == "new":
                self.keep()
                self.was, self.tones = None, []
            self.colour(None)
            bpy.ops.object.mode_set(mode="OBJECT")
            self.form = (self.form + 1) % len(FORMS) if what == "new" else self.form
            skin(*(turned(*FORMS[self.form][1:]) if what == "new" else self.past.pop()))
            bpy.ops.object.mode_set(mode="SCULPT")
            self.where, self.stale = None, time.monotonic()
            if what == "new":
                self.frame()

    # The bell's file: how many points and corners, the places in metres, the corners (demos/bell/README.md).
    def save(self):
        points, faces = body()
        with open(FILE + ".new", "wb") as file:
            np.array([len(points), faces.size], np.int32).tofile(file)
            points.tofile(file)
            faces.tofile(file)
        os.rename(FILE + ".new", FILE)

    # The bell whole in the view, over the bar, as large as it goes.
    def frame(self):
        view = self.view()
        points = np.empty(len(bpy.data.objects["Bell"].data.vertices) * 3, np.float32)
        bpy.data.objects["Bell"].data.vertices.foreach_get("co", points)
        points = points.reshape(-1, 3)[::97]
        wide, high, row = self.bar()
        bar, width, height = high * len(TOOLS) / row, self.region.width, self.region.height
        free = height - bar - (width * 0.75 if row == 5 else 0)  # Upright, under the words; wide, beside them.
        left = 0 if row == 5 else self.type()[0] * (TABLE + 2.5)
        self.framed = width, height
        for _ in range(20):
            view.update()
            seen = np.array([view3d_utils.location_3d_to_region_2d(self.region, view, point) or (0, 0) for point in points])
            low, top = seen.min(0), seen.max(0)
            middle = (low + top) / 2 - ((left + width) / 2, bar + free / 2)
            view.view_location += view.view_rotation @ Vector((*middle, 0)) * view.view_distance / max(width, height) * 0.9  # Not the whole way (1.44): near ones would swing past.
            view.view_distance *= (max((top[0] - low[0]) / (width - left), (top[1] - low[1]) / free) / 0.86) ** 0.7

    def read(self):
        try:
            got = os.read(self.source.fileno(), 65536)
        except BlockingIOError:
            got = b""
        lines = (self.pending + got).split(b"\n")
        self.pending = lines.pop()
        # Of a finger's moves since the last look, all: a stroke goes where it went.
        for line in lines:
            words = line.decode().split(" ")
            if words[0] in ("wheel", "key"):
                self.wheel(float(words[1])) if words[0] == "wheel" else self.key(words[1], int(words[2]))
                continue
            id, phase, x, y, button = words
            if id == "mouse" and self.mouse(phase, int(x), self.window.height - 1 - int(y), int(button)):
                continue
            y = self.window.height - 1 - int(y)
            {"D": self.down, "M": self.move}[phase](id, int(x), y) if phase in "DM" else self.up(id)

    def tick(self):
        try:
            view = self.view()
            # The bell is on the screen once it was drawn a few times: until then Blender's own window may be.
            if self.drawn > 9 and self.shown:
                open(self.shown, "w").close()
                self.shown = None
                if not len(self.tones):
                    self.reckon()
            self.read()
            if self.mode is None and self.framed != (self.region.width, self.region.height):
                self.frame()  # The phone was turned.
                self.brush()
            if self.mode == "touching" and time.monotonic() - self.since > 0.07:
                self.begin()
            # A stroke may end long after the finger left: Blender works through its path first.
            if self.mode is None and self.stale and time.monotonic() - self.stale > 0.1 and not self.window.modal_operators:
                self.worked()
            if self.reckoning and self.reckoning.poll() is not None:
                self.reckoned()
            # The abbey is twice what the bench is: nobody pays for it who does not reach for HANG.
            if self.mode is None and not self.tried and self.over_hang():
                self.fetch()
            if self.coming and self.coming.poll() is not None:
                self.fetched()
            # The abbey may still be coming: the bell stays, to be shaped on.
            if self.leaving and self.going is None and self.mode is None and not self.stale and not (self.reckoning and self.first) and self.ready() == 1:
                self.going = self.drawn
            if self.leaving and self.going is not None and self.silent is None and self.drawn > self.going + 2:
                self.halt()
                self.map()
                self.silent = self.drawn
            if self.silent is not None and self.drawn > self.silent + 2:
                # In turns the page takes the bell's picture first, by now without the hints, to stand there until the next program draws.
                if os.environ.get("BELL_TURNS") and not self.gone:
                    os.remove(os.environ["BELL_SHOWN"])
                    self.gone = time.monotonic()
                if self.gone and time.monotonic() - self.gone < 0.6:
                    return 1 / 60
                print(f"LEAVE {time.time():.2f}", flush=True)
                # Left alone it would still take the next key or move, which is the next program's.
                self.hand.terminate()
                self.hand.wait(2)
                os._exit(0)
            if self.mode is None and self.spin.length > 0.002:
                self.spin *= 0.93
                self.turn(self.spin)
            self.area.tag_redraw()
        except Exception:
            import traceback
            traceback.print_exc()
        return 1 / 60

    # Which of the bell's points is where on the picture that stays while Godot starts, so that it rings meanwhile (bell-keep hits).
    def map(self):
        columns, rows = 48, 27
        with open("/tmp/bell.map", "w") as file:
            print(columns, rows, file=file)
            for row in range(rows):
                for column in range(columns):
                    met = self.hits(self.region.x + (column + 0.5) / columns * self.region.width, self.region.y + (1 - (row + 0.5) / rows) * self.region.height)
                    print(np.argmin(((self.sounding - np.array(self.met[0], np.float32)) ** 2).sum(1)) if met and self.sounding is not None else -1, end=" ", file=file)

    # The size of the words and how far under the top the first line stands: upright, under the page's own button.
    def type(self):
        width, high = self.region.width, self.region.height
        return (width / 26, width / 26 * 3.6) if high > width else (small := max(min(high * 0.026, width / 40), min(12, width / 52)), small * 2)

    def write(self, blf):
        size, top = self.type()
        blf.size(FONT, size)
        high, row = self.region.height, 0
        def say(words, colour, x=1.0, y=None):
            blf.color(FONT, *colour)
            blf.position(FONT, size * x, high - top - size * 1.75 * (row if y is None else y), 0)
            blf.draw(FONT, words)
        shown = self.lines() if len(self.tones) else []
        was = self.was and not (self.reckoning and self.first)
        # What HANG waits for stands in the place of the hints.
        waits = ["The abbey did not come. No network?", "HANG tries again; shaping goes on without."] if self.failed else \
            [] if not self.leaving else ["It is taken to the abbey."] if self.going is not None else \
            [f"The abbey is on its way: {self.ready() * 100:.0f}%." if self.ready() < 1 else "The abbey is there. Its tones first.", "Then it is hung. HANG again: stay here."]
        hints = [] if waits or self.shaped >= 3 or self.reckoning and self.first else \
            ["Tap the bell: it rings there.", "Tap a tone: see where it stands still.", "ADD, CUT, PULL, DRILL: hear the change."][:2 if high > self.region.width else 3]
        if self.silent is not None:
            waits = hints = []
        # Its own ground: the window may be behind it.
        lines = (len(shown) + 1 if shown else 0) + 1.6 + len(waits) + len(hints)
        gpu.state.blend_set("ALPHA")
        rect(0, high - top - size * 1.75 * (lines - 0.6), size * (TABLE + 1.6) if was or high > self.region.width else size * 22, top + size * 1.75 * lines, (*GROUND[:3], 0.95))
        gpu.state.blend_set("NONE")
        most = max([20] + [abs(1200 * math.log2(line[1] / self.pairs[line[0]][1])) for line in shown if line[0] in self.pairs]) if was else 0
        if shown:
            if was:
                say("BEFORE", YELLOW if self.voiced == "was" else TEXT)
            say("NOW", YELLOW if was and self.voiced == "now" else TEXT if was else DIM, 5.7)
            for name, x in [("NOTE", 9.5), ("RINGS", 13.5), ("BEATS", 17)] + ([("CENTS", 20.5)] if was else []):
                say(name, DIM, x)
            row += 1
        for index, hertz, beats, many, seconds, _ in shown:
            note, then = 69 + 12 * math.log2(hertz / 440), self.pairs.get(index) if was else None
            colour = YELLOW if index == self.alone else TEXT
            if then:
                say(f"{then[1]:4.0f}", DIM)
            say(f"{hertz:4.0f} Hz", colour, 5)
            say(f"{NOTES[round(note) % 12]}{round(note) // 12 - 1}", colour, 9.5)
            say(f"{(note - round(note)) * 100:+.0f}", DIM, 11.3)
            say(f"{seconds:3.0f} s", colour, 13.5)
            if 0.15 < beats < 20:
                say(f"{beats:.1f}", colour, 17.5)
            if was:
                cents = 1200 * math.log2(hertz / then[1]) if then else None
                say("new" if cents is None else f"{cents:+.0f}" if abs(cents) >= 0.5 else "0", colour if cents is None or abs(cents) >= 5 else DIM, 20.5)
                # How far it went, beside each other: down to the left, up to the right.
                if cents is not None:
                    middle, low = size * 24.4, high - top - size * 1.75 * row
                    rect(middle - 1, low - size * 0.3, 2, size * 1.3, LINE)
                    long = max(-1, min(1, cents / most)) * size * 1.6
                    rect(min(middle, middle + long), low + size * 0.05, abs(long), size * 0.6, YELLOW)
            row += 1
        row += 0.4
        if self.reckoning and self.first:
            say(f"Working out its tones: {time.monotonic() - self.begun:.1f} s", YELLOW)
            row += 1
        elif len(self.tones):
            say(f"{self.weight:.0f} kg of bronze", TEXT)
            row += 1
        elif getattr(self, "trouble", None):
            say(self.trouble, TEXT)
        for words in waits:
            say(words, YELLOW)
            row += 1
        for words in hints:
            say(words, TEXT)
            row += 1

    def fetch(self):
        self.tried = True
        if self.coming or os.path.exists(ABBEY):
            return
        self.failed = False
        with open(COMES, "w") as says: self.coming = subprocess.Popen(FETCH, stdout=subprocess.DEVNULL, stderr=says)

    def fetched(self):
        self.coming, status = None, self.coming.returncode
        if not os.path.exists(ABBEY):
            self.failed, self.leaving = True, None
            with open(COMES) as said: print("NO ABBEY", status, said.read().replace("\r", "\n")[-600:], flush=True)

    # How much of the abbey is here: of its two packages the scene comes first, then Godot.
    def ready(self):
        if os.path.exists(ABBEY) and not self.coming: return 1
        try:
            with open(COMES) as said: parts = re.findall(r"fetching (\S+) from \S+: ([\d.]+)/([\d.]+) MB", said.read())
        except OSError: return 0
        if not parts or not self.coming: return 0
        name, have, whole = parts[-1]
        return min(0.99, (0 if name == "bell-abbey" else 0.55) + float(have) / max(1, float(whole)) * (0.55 if name == "bell-abbey" else 0.44))

    def room(self):
        eye = self.area.spaces.active.region_3d.view_matrix.inverted().translation
        self.floor.draw(eye)

    def draw(self):
        self.drawn += 1
        width = self.region.width
        wide, bar, row = self.bar()
        rect(0, 0, width, len(TOOLS) // row * bar, GROUND)
        for index, (label, what) in enumerate(TOOLS):
            left, low = (width - wide * row) / 2 + wide * (index % row), bar * (len(TOOLS) // row - 1 - index // row)
            on = index == self.tool or what == "size" and self.mode == "size" or what == "hang" and self.leaving and self.ready() > 0.3
            if what == "hang" and self.coming and not self.leaving:
                rect(left, low, wide * self.ready(), 4, YELLOW)
            if what == "hang" and self.leaving:
                rect(left, low, wide, bar, LINE)
                rect(left, low, wide, bar * self.ready(), YELLOW)
            elif on:
                rect(left, low, wide, bar, YELLOW)
            rect(left, low + bar - 2, wide, 2, LINE)
            rect(left, low, 2, bar, LINE)
            ink = GROUND if on else TEXT
            blf.size(FONT, max(10, bar * (0.22 if self.touch else 0.19)))
            long = blf.dimensions(FONT, label)[0]
            blf.color(FONT, *ink)
            blf.position(FONT, left + (wide - long) / 2, low + bar * 0.18, 0)
            blf.draw(FONT, label)
            icon(label, left + wide / 2, low + bar * 0.62, bar * 0.2, ink, self)
        self.write(blf)
        for place, when in self.rings:
            age, at = time.monotonic() - when, view3d_utils.location_3d_to_region_2d(self.region, self.area.spaces.active.region_3d, place)
            if at: ring(at.x, at.y, (0.02 + age * 0.35) * min(width, self.region.height), (*YELLOW[:3], max(0, 1 - age / 0.6)), 3)
        self.rings = [struck for struck in self.rings if time.monotonic() - struck[1] < 0.6]
        if self.mode in ("sculpt", "size", "touching") or self.mode is None and self.hover:
            x, y = (next(iter(self.fingers.values())) if self.fingers else self.hover) if self.mode != "size" else (self.region.x + width / 2, self.region.y + self.region.height / 2)
            ring(x - self.region.x, y - self.region.y, self.size * min(width, self.region.height), YELLOW, 3)


# The workshop: a floor of flagstones, four walls, a window on the left whose light falls on the floor, and in it the bell's shadow.
# All of it is coloured points, for the light moves only when the bell is another. Lengths as Blender's.
WIDE, HIGH, SUN = 6.6, 7.0, Vector((-0.8, 0.35, 0.5))
PANE = (0.7, 4.7), (2.3, 6.1)   # The window, along the wall and up it.


class Floor:
    def __init__(self, points):
        self.low = float(points[:, 2].min()) - 0.22
        beams = [(side * 0.62 * float(np.abs(points[:, 0]).max()), 0.13, float(np.abs(points[:, 1]).max()) * 1.15) for side in (-1, 1)]
        self.parts = [self.ground(points, beams)] + self.walls() + [self.beam(*beam) for beam in beams]

    # Whether the sun meets a place, through the window's six panes.
    def lit(self, x, y, z):
        way = (x + WIDE) / -SUN.x
        along, up = y + SUN.y * way, z + SUN.z * way
        inside = lambda at, ends, panes: np.clip(np.minimum(at - ends[0], ends[1] - at) / 0.3, 0, 1) * np.clip((np.abs((at - ends[0]) / (ends[1] - ends[0]) * panes % 1 - 0.5) - 0.5) * -9, 0, 1)
        return inside(along, PANE[0], 2) * inside(up, PANE[1], 3)

    def ground(self, points, beams):
        stone, joint = 1.1, 0.035
        steps = np.concatenate([[0, joint], np.linspace(joint + 0.02, stone - 0.02, 17)])
        line = np.concatenate([-WIDE + n * stone + steps for n in range(round(2 * WIDE / stone))] + [[WIDE]])
        y, x = np.meshgrid(line, line, indexing="ij")
        chance = np.random.default_rng(5)
        flags = chance.normal(0, 0.11, (13, 13))[np.clip(((y + WIDE) // stone).astype(int), 0, 12), np.clip(((x + WIDE) // stone).astype(int), 0, 12)]
        light = 0.12 * np.exp(-(x ** 2 + y ** 2) / 26) * (1 + flags + chance.normal(0, 0.05, x.shape))
        # The shadow: the bell's points along the sun's way on a map, and under it what keeps the room's light away.
        cells = 132
        def fallen(places, soft):
            at = ((places + WIDE) / (2 * WIDE) * cells).astype(int)
            at = at[((at >= 0) & (at < cells)).all(1)]
            shade = np.zeros((cells, cells), np.float32)
            shade[at[:, 1], at[:, 0]] = 1
            for _ in range(soft):
                for axis in (0, 1):
                    shade = (np.roll(shade, 1, axis) + shade * 2 + np.roll(shade, -1, axis)) / 4
            row, column = (np.clip((side + WIDE) / (2 * WIDE) * cells - 0.5, 0, cells - 1.001) for side in (y, x))
            r, c = row.astype(int), column.astype(int)
            a, b = row - r, column - c
            return shade[r, c] * (1 - a) * (1 - b) + shade[r + 1, c] * a * (1 - b) + shade[r, c + 1] * (1 - a) * b + shade[r + 1, c + 1] * a * b
        some = points[::3]
        wood = np.array([(side + across, along, self.low + up) for side, thick, long in beams for across in np.arange(-thick, thick + 0.01, 0.05) for along in np.arange(-long, long, 0.05) for up in (0.0, 0.11, 0.22)])
        over = np.concatenate([some, wood])
        rise = (over[:, 2:] - self.low) / SUN.z
        shadow = np.clip(fallen(over[:, :2] - rise * np.array([[SUN.x, SUN.y]]), 3) * 1.25, 0, 1)
        close = fallen(over[over[:, 2] < self.low + 1.4][:, :2], 14)
        sun = self.lit(x, y, np.zeros_like(x)) * (1 - shadow) * (1 + flags * 0.8 + chance.normal(0, 0.04, x.shape))
        light = light * (1 - 0.75 * np.clip(close * 1.4, 0, 1))
        dark = np.where((((x + WIDE) % stone) < joint) | (((y + WIDE) % stone) < joint), 0.45, 1.0)
        colour = (light[..., None] * np.array([1.0, 0.93, 0.82]) + sun[..., None] * np.array([0.52, 0.4, 0.25])) * dark[..., None]
        return grid(np.stack([x, y, np.full_like(x, self.low)], 2), colour), (0, 0, self.low), (0, 0, 1)

    # The walls: plaster, darker towards the corners and the roof, the left one with the window in it.
    def walls(self):
        made = []
        chance = np.random.default_rng(7)
        for way, side in ((0, -1), (0, 1), (1, -1), (1, 1)):
            along, up = np.linspace(-WIDE, WIDE, 97), np.linspace(0, HIGH, 57)
            b, a = np.meshgrid(up, along, indexing="ij")
            glow = 0.13 * np.exp(-((b - 1.2) / 3.4) ** 2) * (1 - 0.65 * (np.abs(a) / WIDE) ** 4) * (0.5 if (way, side) == (0, -1) else 1.25 if (way, side) == (0, 1) else 0.85)
            colour = glow[..., None] * np.array([1.0, 0.92, 0.8]) * (1 + chance.normal(0, 0.035, a.shape))[..., None]
            if (way, side) == (0, -1):
                nothing = np.full_like(a, -WIDE)
                colour += self.lit(nothing, a, b)[..., None] * np.array([0.6, 0.5, 0.36])
            fixed = np.full_like(a, side * WIDE)
            made.append((grid(np.stack([fixed, a, b + self.low] if way == 0 else [a, fixed, b + self.low], 2), colour),
                         (side * WIDE, 0, 0) if way == 0 else (0, side * WIDE, 0), (-side, 0, 0) if way == 0 else (0, -side, 0)))
        return made

    # One of the two timbers it stands on.
    def beam(self, x, thick, long):
        ends = [np.array([x - thick, -long, self.low]), np.array([x + thick, long, self.low + 0.22])]
        places, colours, faces = [], [], []
        for axis, side, light in ((2, 1, 0.2), (0, 0, 0.42), (0, 1, 0.05), (1, 0, 0.09), (1, 1, 0.16)):
            one, two = [other for other in range(3) if other != axis]
            first = len(places)
            for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)):
                place = np.empty(3)
                place[axis], place[one], place[two] = ends[side][axis], ends[u][one], ends[v][two]
                places.append(place)
                colours.append((light, light * 0.66, light * 0.36, 1))
            faces += [(first, first + 1, first + 2), (first, first + 2, first + 3)]
        return colours_batch(np.array(places), np.array(colours), np.array(faces)), (0, 0, self.low), (0, 0, 1)

    def draw(self, eye):
        shader = gpu.shader.from_builtin("SMOOTH_COLOR")
        gpu.state.depth_test_set("LESS_EQUAL")
        gpu.state.depth_mask_set(True)
        for batch, place, way in self.parts:
            if (eye - Vector(place)).dot(Vector(way)) > 0:  # From behind, a wall is not in the way, nor the timbers from below.
                batch.draw(shader)
        gpu.state.depth_mask_set(False)
        gpu.state.depth_test_set("NONE")


def colours_batch(places, colours, faces):
    return batch_for_shader(gpu.shader.from_builtin("SMOOTH_COLOR"), "TRIS", {"pos": places.astype(np.float32), "color": colours.astype(np.float32)}, indices=faces.astype(np.int32))


def grid(places, colours):
    rows, columns = places.shape[:2]
    first = (np.arange(rows - 1)[:, None] * columns + np.arange(columns - 1)).ravel()
    faces = np.concatenate([np.stack([first, first + 1, first + columns + 1], 1), np.stack([first, first + columns + 1, first + columns], 1)])
    return colours_batch(places.reshape(-1, 3), np.concatenate([np.clip(colours, 0, 1), np.ones((rows, columns, 1))], 2).reshape(-1, 4), faces)


def shape(kind, points, colour, line=0):
    shader = gpu.shader.from_builtin("UNIFORM_COLOR")
    shader.uniform_float("color", colour)
    batch_for_shader(shader, kind, {"pos": points}).draw(shader)


def rect(x, y, w, h, colour):
    shape("TRIS", [(x, y), (x + w, y), (x + w, y + h), (x, y), (x + w, y + h), (x, y + h)], colour)


# A line of a width, as triangles: WebGPU's own are a pixel wide.
def stroke(points, colour, wide):
    triangles = []
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        side = (b - a).orthogonal().normalized() * wide / 2 if (b - a).length else Vector((0, 0))
        triangles += [a - side, b - side, b + side, a - side, b + side, a + side]
    shape("TRIS", triangles, colour)


def ring(x, y, radius, colour, wide):
    stroke([(x + math.cos(i / 24 * math.pi) * radius, y + math.sin(i / 24 * math.pi) * radius) for i in range(49)], colour, wide)


def icon(name, x, y, r, ink, bench):
    wide = max(2, r * 0.16)
    arc = lambda start, stop, high=1.0, lift=0.0: [(x + math.cos(math.pi * (start + (stop - start) * i / 12)) * r, y + lift * r + math.sin(math.pi * (start + (stop - start) * i / 12)) * r * high) for i in range(13)]
    if name == "ADD":
        stroke([(x - r * 1.6, y - r * 0.4), (x - r, y - r * 0.4)] + arc(1, 0, 1.0, -0.4) + [(x + r * 1.6, y - r * 0.4)], ink, wide)
    elif name == "CUT":
        stroke([(x - r * 1.6, y + r * 0.4), (x - r, y + r * 0.4)] + arc(1, 2, 1.0, 0.4) + [(x + r * 1.6, y + r * 0.4)], ink, wide)
    elif name == "PULL":
        stroke([(x - r * 1.6, y - r * 0.8), (x - r * 0.5, y - r * 0.6), (x - r * 0.2, y + r), (x + r * 0.2, y + r), (x + r * 0.5, y - r * 0.6), (x + r * 1.6, y - r * 0.8)], ink, wide)
    elif name == "STRIKE":
        ring(x - r * 0.9, y - r * 0.5, r * 0.42, ink, wide)
        stroke([(x - r * 0.6, y - r * 0.2), (x + r * 0.5, y + r * 0.9)], ink, wide)
        for turn in (-0.2, 0.1, 0.4):
            way = Vector((math.cos(turn * math.pi - 1.0), math.sin(turn * math.pi - 1.0)))
            stroke([Vector((x + r * 0.1, y - r * 0.4)) + way * r * 0.45, Vector((x + r * 0.1, y - r * 0.4)) + way * r * 0.95], ink, wide)
    elif name == "DRILL":
        ring(x, y, r * 0.35, ink, wide)
        stroke([(x - r * 1.6, y + r * 0.8), (x + r * 1.6, y + r * 0.8)], ink, wide)
        stroke([(x - r * 1.6, y - r * 0.8), (x + r * 1.6, y - r * 0.8)], ink, wide)
    elif name in ("NEW", "HANG"):
        bell = [(-1, -0.7), (-0.75, -0.35), (-0.6, 0.3), (-0.35, 0.75), (0, 0.85), (0.35, 0.75), (0.6, 0.3), (0.75, -0.35), (1, -0.7), (-1, -0.7)]
        low = r * 0.35 if name == "HANG" else 0
        stroke([(x + a * r, y + b * r - low) for a, b in bell], ink, wide)
        if name == "HANG":
            stroke([(x, y + r * 0.5), (x, y + r * 1.2)], ink, wide)
            stroke([(x - r * 1.5, y + r * 1.2), (x + r * 1.5, y + r * 1.2)], ink, wide)
    elif name == "SMOOTH":
        stroke([(x + (i / 12 - 1) * r * 1.6, y + math.sin(i / 12 * math.pi * 2) * r * 0.45) for i in range(25)], ink, wide)
    elif name == "SIZE":
        ring(x, y, r * (0.3 + bench.size * 2.2), ink, wide)
    elif name == "UNDO":
        stroke(arc(-0.5, 0.75), ink, wide)
        stroke([(x - r * 1.25, y + r * 1.1), (x - r * 0.75, y + r * 0.65), (x - r * 0.15, y + r * 1.05)], ink, wide)


def read(path):
    with open(path, "rb") as file:
        count, corners = np.fromfile(file, np.int32, 2)
        return np.fromfile(file, np.float32, count * 3).reshape(-1, 3), np.fromfile(file, np.int32, corners).reshape(-1, 3)


# A line of points evenly along the smooth curve through others.
def along(through):
    p = np.array([through[0], *through, through[-1]], float)
    t = np.linspace(0, 1, 40, endpoint=False)[:, None]
    fine = np.concatenate([((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (-a + 3 * b - 3 * c + d) * t ** 3) / 2 for a, b, c, d in zip(p, p[1:], p[2:], p[3:])] + [p[-1:]])
    far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
    want = np.linspace(0, far[-1], round(far[-1] / 1000 / GRAIN) + 1)
    return np.stack([np.interp(want, far, fine[:, axis]) for axis in (0, 1)], 1) / 1000


# The body between an outer and an inner line, turned round.
def turned(outer, inner):
    outer, inner = along(outer), along(inner)[::-1]
    lip = np.linspace(inner[-1], outer[0], max(2, round(np.linalg.norm(outer[0] - inner[-1]) / GRAIN) + 1))[1:-1]
    line = np.concatenate([inner, lip, outer])
    turns = round(math.tau * 0.4 / GRAIN)
    angle = np.arange(turns) * math.tau / turns
    rows = line[1:-1]
    points = np.concatenate([np.stack([rows[:, :1] * np.cos(angle), rows[:, :1] * np.sin(angle), np.repeat(rows[:, 1:], turns, 1)], 2).reshape(-1, 3), [[0, 0, line[0, 1]], [0, 0, line[-1, 1]]]])
    a = (np.arange(len(rows) - 1)[:, None] * turns + np.arange(turns)).ravel()
    b = (np.arange(len(rows) - 1)[:, None] * turns + (np.arange(turns) + 1) % turns).ravel()
    first, last, top = np.arange(turns), np.arange(turns) + (len(rows) - 1) * turns, len(points) - 2
    after = (first + 1) % turns
    faces = np.concatenate([np.stack([a, b, b + turns], 1), np.stack([a, b + turns, a + turns], 1), np.stack([np.full(turns, top), after, first], 1), np.stack([np.full(turns, top + 1), last, last - first + after], 1)])
    x, y, z = (points[faces[:, corner]] for corner in range(3))
    outwards = (x * np.cross(y, z)).sum() > 0
    return points.astype(np.float32), (faces if outwards else faces[:, ::-1]).astype(np.int32)


# The bell as it is: its places in metres and its triangles.
def body():
    mesh = bpy.data.objects["Bell"].data
    points = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get("co", points.ravel())
    mesh.calc_loop_triangles()
    faces = np.empty((len(mesh.loop_triangles), 3), np.int32)
    mesh.loop_triangles.foreach_get("vertices", faces.ravel())
    return points / METRE, faces


# Another skin for the bell.
def skin(points, faces):
    mesh = bpy.data.meshes.new("Bell")
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", (points * METRE).ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(0, faces.size, 3, dtype=np.int32))
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    mesh.update(calc_edges=True)
    mesh.color_attributes.new("Skin", "BYTE_COLOR", "POINT").data.foreach_set("color_srgb", np.ones(len(points) * 4, np.float32))
    bell = bpy.data.objects.get("Bell")
    if bell:
        old, bell.data = bell.data, mesh
        bpy.data.meshes.remove(old)
    else:
        bell = bpy.data.objects.new("Bell", mesh)
        bpy.context.collection.objects.link(bell)
    bell.data.use_mirror_x = False
    bronze = bpy.data.materials.get("Bronze") or bpy.data.materials.new("Bronze")
    bronze.diffuse_color, bronze.metallic, bronze.roughness = (0.42, 0.22, 0.075, 1), 0.9, 0.3
    bell.data.materials.append(bronze)
    bpy.context.view_layer.objects.active = bell
    bell.select_set(True)
    return bell


# The bench's light: a window on the left, what the floor gives back, a little sky from behind; it stands in the room, not with the eye.
def lamps(shading):
    system = bpy.context.preferences.system
    system.use_studio_light_edit = True
    system.light_ambient = (0.035, 0.03, 0.03)
    for lamp, (way, colour, shine, smooth) in zip(system.solid_lights, LAMPS):
        lamp.use, lamp.smooth = True, smooth
        lamp.direction, lamp.diffuse_color, lamp.specular_color = Vector(way).normalized(), colour, shine
    shading.light = "STUDIO"
    shading.use_world_space_lighting = True
    shading.studiolight_rotate_z = 0
    shading.color_type = "MATERIAL"
    shading.show_specular_highlight = True


def start():
    try:
        window = bpy.context.window_manager.windows[0]
        area = max(window.screen.areas, key=lambda area: area.width * area.height)
        area.type = "VIEW_3D"
        with bpy.context.temp_override(window=window, area=area, region=area.regions[-1]):
            for thing in list(bpy.data.objects):
                bpy.data.objects.remove(thing)
            skin(*(read(FILE) if os.path.exists(FILE) else turned(*FORMS[0][1:])))
            loaded(0.7)
            bpy.ops.object.mode_set(mode="SCULPT")
            bpy.ops.screen.screen_full_area(use_hide_panels=True)
        app = bpy.app.driver_namespace["bell"] = Bench()
        view = app.view()
        space = app.area.spaces.active
        space.overlay.show_overlays = False
        space.show_gizmo = space.overlay.show_cursor = False
        space.show_region_toolbar = space.show_region_ui = space.show_region_header = space.show_region_tool_header = False
        space.show_region_asset_shelf = False
        space.shading.type = "SOLID"
        lamps(space.shading)
        space.shading.show_cavity = True
        space.shading.cavity_type = "BOTH"
        space.shading.background_type = "VIEWPORT"
        space.shading.background_color = (0.0045, 0.0045, 0.0045)
        view.view_perspective = "PERSP"
        # Upright, more from the front; wide, more from the side.
        view.view_rotation = Quaternion((0, 0, 1), math.radians(20)) @ Quaternion((1, 0, 0), math.radians(78))
        view.view_distance, view.view_location = 7, (0, 0, 0.9)
        app.frame()
        app.pick(0)
        app.feel()
        app.save()
        # The church bell comes with its tones (Dollyfile-bell). One that was kept is reckoned once Blender is on the screen.
        app.begun = time.monotonic()
        if os.path.exists(FILE[:-5] + ".tones"):
            app.take()
        elif not app.shown:
            app.reckon()
        loaded(0.85)
        bpy.types.SpaceView3D.draw_handler_add(app.draw, (), "WINDOW", "POST_PIXEL")
        bpy.types.SpaceView3D.draw_handler_add(app.room, (), "WINDOW", "POST_VIEW")
        bpy.app.timers.register(app.tick, persistent=True)
        print(f"SHOWN {time.time():.2f}", flush=True)
        print("BENCH", app.region.width, app.region.height, len(app.points), flush=True)
    except Exception:
        import traceback
        traceback.print_exc()


# How much of its start is done, for the page's bar (creature-keep screen).
def loaded(part):
    with open("/tmp/loading", "w") as file: file.write(str(part))


print(f"PYTHON {time.time():.2f}", flush=True)
loaded(0.5)
# Its first picture of the default scene would compile what the bench never shows.
for area in (area for screen in bpy.data.screens for area in screen.areas if area.type == "VIEW_3D"):
    area.spaces.active.overlay.show_overlays = False
bpy.context.preferences.view.show_splash = False  # Now: when `start` runs it would have been seen.
bpy.app.timers.register(start)
