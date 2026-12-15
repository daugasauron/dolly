#!/usr/bin/env python3
# The home planner's catalog, app/catalog.json, written again: the Poly Haven models (CC0) of
# POLYHAVEN, each one's 1k glTF files with their SHA-256 and size, its authors, and its real size in
# centimetres from the glTF's bounds; then the pieces the app makes to measure (MADE). The files go
# to build/catalog-cache/ to be measured. Usage: python3 demos/home-planner/catalog.py
import hashlib, json, math, os, subprocess, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "..", "..", "build", "catalog-cache")

# ID:category:name:scale:turn:elevation, the last four optional: scale brings a model made in
# other units to its real size; turn (degrees about up) makes its front face +z, as a piece's
# does at rotation 0; elevation (cm) is how high a piece of it hangs (a ceiling lamp).
POLYHAVEN = ["sofa_02:sofa", "potted_plant_01:plant", "dining_chair_02:chair", "painted_wooden_chair_01:chair:White wooden chair",
             "metal_office_desk:desk:Metal office desk", "modern_wooden_cabinet:cabinet:Low wooden sideboard",
             "drawer_cabinet:cabinet:Shelf with drawers", "Shelf_01:shelf:Bookshelf", "wooden_display_shelves_01:shelf:Cube shelf::90",
             "steel_frame_shelves_01:shelf:Steel and wood shelf:0.1", "desk_lamp_arm_01:lamp:Desk lamp",
             "modern_ceiling_lamp_01:lamp:Ceiling lamp:::145", "potted_plant_02:plant", "potted_plant_04:plant:Small succulent",
             "modern_coffee_table_01:table:Coffee table::90", "coffee_table_round_01:table:Round coffee table",
             "side_table_01:table:Side table", "mid_century_lounge_chair:chair:Lounge chair", "modern_arm_chair_01:chair:Armchair",
             "Ottoman_01:seat:Ottoman"]
AGENT = {"User-Agent": "dolly-catalog-check"}
# IKEA's own 3D models (their viewer's GLB, Draco-compressed, WebP textures), at IKEA's URLs: ID, name,
# category, the size in cm (W, D, H, from the decoded model's bounds), the product page, the model.
# IKEA's server refuses another site's page (403 to a foreign Origin), so a session cannot fetch them:
# the package carries each file as IKEA serves it, staged from its URL (prepare-sources.sh).
IKEA = [("ikea_langfjall", "LÅNGFJÄLL office chair, Gunnared beige/white (IKEA)", "chair", [68, 65, 85],
         "https://www.ikea.com/jp/ja/p/langfjaell-conference-chair-gunnared-beige-white-s99252367/",
         "https://web-api.ikea.com/jp/ja/rotera/static/models/99252367-mini.glb"),
        ("ikea_rosentorp", "ROSENTORP chair, white (IKEA)", "chair", [44, 53, 91],
         "https://www.ikea.com/us/en/p/rosentorp-chair-white-80569998/",
         "https://web-api.ikea.com/us/en/rotera/static/models/80569998-mini.glb"),
        ("ikea_hemnes_8", "HEMNES 8-drawer dresser, white stain (IKEA)", "cabinet", [160, 51, 96],
         "https://www.ikea.com/us/en/p/hemnes-8-drawer-dresser-white-stain-10576191/",
         "https://web-api.ikea.com/us/en/rotera/static/models/10576191-mini.glb"),
        ("ikea_idasen", "IDÅSEN sit/stand desk, black/dark grey, 160x80, at its lowest (IKEA)", "desk", [160, 81, 62],
         "https://www.ikea.com/us/en/p/idasen-desk-sit-stand-black-dark-gray-s79280998/",
         "https://web-api.ikea.com/us/en/rotera/static/models/79280998-mini.glb")]


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60) as response:
        return response.read()


def multiply(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def node_matrix(node):
    if "matrix" in node:
        m = node["matrix"]  # column-major
        return [[m[c * 4 + r] for c in range(4)] for r in range(4)]
    tx, ty, tz = node.get("translation", [0, 0, 0])
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    sx, sy, sz = node.get("scale", [1, 1, 1])
    rotation = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    return [[rotation[r][0] * sx, rotation[r][1] * sy, rotation[r][2] * sz, [tx, ty, tz][r]] for r in range(3)] + [[0, 0, 0, 1]]


def bounds(gltf):
    low, high = [float("inf")] * 3, [float("-inf")] * 3
    def visit(index, parent):
        node = gltf["nodes"][index]
        world = multiply(parent, node_matrix(node))
        if "mesh" in node:
            for primitive in gltf["meshes"][node["mesh"]]["primitives"]:
                accessor = gltf["accessors"][primitive["attributes"]["POSITION"]]
                a, b = accessor["min"], accessor["max"]
                for corner in [(x, y, z) for x in (a[0], b[0]) for y in (a[1], b[1]) for z in (a[2], b[2])]:
                    point = [sum(world[r][c] * ([*corner, 1][c]) for c in range(4)) for r in range(3)]
                    for axis in range(3):
                        low[axis] = min(low[axis], point[axis])
                        high[axis] = max(high[axis], point[axis])
        for child in node.get("children", []):
            visit(child, world)
    identity = [[float(r == c) for c in range(4)] for r in range(4)]
    scene = gltf["scenes"][gltf.get("scene", 0)]
    for root in scene["nodes"]:
        visit(root, identity)
    return low, high


def entry(spec):
    asset, category, name, scale, turn, elevation = (spec.split(":") + [None] * 5)[:6]
    scale, turn = float(scale or 1), int(turn or 0)
    info = json.loads(get(f"https://api.polyhaven.com/info/{asset}"))
    files = json.loads(get(f"https://api.polyhaven.com/files/{asset}"))["gltf"]["1k"]["gltf"]
    listed = [(f"{asset}_1k.gltf", files["url"])] + [(path, item["url"]) for path, item in files["include"].items()]
    folder = os.path.join(CACHE, asset)
    made = []
    gltf = None
    for path, url in listed:
        target = os.path.join(folder, path)
        if not os.path.exists(target):
            os.makedirs(os.path.dirname(target), exist_ok=True)
            data = get(url)
            with open(target, "wb") as handle:
                handle.write(data)
        data = open(target, "rb").read()
        made.append({"path": path, "url": url, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)})
        if path.endswith(".gltf"):
            gltf = json.loads(data)
    low, high = bounds(gltf)
    # glTF: metres, y up, a model's front towards +z: width x, depth z, height y.
    size = [round((high[axis] - low[axis]) * 100 * scale) for axis in (0, 2, 1)]
    if turn % 180:
        size[0], size[1] = size[1], size[0]
    made_entry = {"id": asset, "name": name or info["name"], "category": category or info["categories"][0], "size": size}
    if scale != 1:
        made_entry["scale"] = scale
    if turn:
        made_entry["turn"] = turn
    if elevation:
        made_entry["elevation"] = int(elevation)
    return {**made_entry, "licence": "CC0-1.0", "author": ", ".join(info["authors"]),
            "source": f"https://polyhaven.com/a/{asset}", "files": made}


def made(id, name, category, size, generator, options=None):
    """A piece the app makes to measure with pieces.py, at the size of the piece that names it."""
    return {"id": id, "name": name, "category": category, "size": size, "generator": generator,
            **({"options": options} if options else {}), "licence": "CC0-1.0", "author": "Home planner (pieces.py)"}


MADE = [
    made("kitchen_counter", "Kitchen counter", "counter", [240, 60, 90], "counter"),
    made("kitchen_counter_sink", "Kitchen counter with a sink", "counter", [240, 60, 90], "counter", ["sink"]),
    made("kitchen_counter_hob", "Kitchen counter with a hob", "counter", [240, 60, 90], "counter", ["hob"]),
    made("kitchen_counter_sink_hob", "Kitchen counter with a sink and a hob", "counter", [240, 60, 90], "counter", ["sink", "hob"]),
    made("fridge", "Fridge", "fridge", [65, 65, 180], "fridge"),
    made("washing_machine", "Washing machine", "washer", [60, 60, 85], "washer"),
    made("tv", "Flat TV", "tv", [123, 25, 77], "tv"),
    made("tv_on_stand", "Flat TV on a floor stand", "tv", [123, 45, 140], "tv", ["stand"]),
    made("corner_sofa", "Corner sofa (L, the long side at its back)", "sofa", [250, 200, 82], "sofa", ["corner"]),
    made("sofa_to_measure", "Sofa", "sofa", [210, 90, 80], "sofa"),
    made("double_bed", "Double bed", "bed", [160, 210, 100], "bed"),
    made("single_bed", "Single bed", "bed", [90, 205, 90], "bed"),
    made("wardrobe", "Wardrobe or built-in closet", "wardrobe", [100, 60, 210], "wardrobe"),
    made("bathtub", "Bathtub", "tub", [150, 75, 55], "tub"),
    made("toilet", "Toilet", "toilet", [40, 70, 80], "toilet"),
    made("table_to_measure", "Table, any size", "table", [120, 75, 75], "table"),
    made("round_table", "Round table, any size", "table", [60, 60, 70], "table", ["round"]),
    made("curtain", "Curtain, any size", "curtain", [70, 12, 230], "curtain"),
    made("toilet_tankless", "Toilet, tankless", "toilet", [40, 70, 55], "toilet", ["tankless"]),
    made("washbasin", "Washbasin on its cabinet", "basin", [60, 45, 85], "basin"),
    made("cabinet_to_measure", "Cabinet, any size", "cabinet", [80, 40, 90], "cabinet"),
    made("wall_cabinet", "Wall cabinet", "cabinet", [90, 35, 70], "cabinet", ["wall"]),
    made("wall_cabinet_glass", "Wall cabinet with glass doors", "cabinet", [90, 35, 70], "cabinet", ["wall", "glass"]),
    made("kitchen_counter_hob_sink_hood", "Kitchen counter with a hob, a sink and a range hood", "counter", [240, 60, 90], "counter", ["hob", "sink", "hood"]),
    made("console_table", "Console table, half-round, a shelf below", "table", [80, 40, 78], "table", ["half", "shelf"]),
    made("coffee_table", "Coffee table, a shelf below", "table", [50, 50, 45], "table", ["shelf"]),
    made("monitor", "Computer monitor on its foot", "tv", [61, 20, 42], "tv"),
    made("table_lamp", "Table lamp, a drum shade", "lamp", [30, 30, 55], "lamp"),
    made("floor_lamp", "Floor lamp, a drum shade", "lamp", [40, 40, 160], "lamp", ["floor"]),
    made("pendant_drum", "Pendant lamp, a drum shade on a cord", "lamp", [40, 40, 60], "lamp", ["pendant"]),
    made("pendant_star", "Pendant lamp, a paper star on a cord", "lamp", [30, 12, 50], "lamp", ["star"]),
    made("conifer", "Conifer, any size", "plant", [60, 60, 150], "tree"),
    made("christmas_tree", "Christmas tree, decorated, any size", "plant", [60, 60, 135], "tree", ["decorated"]),
    made("corner_sofa_headrests", "Corner sofa with headrests and wide armrests", "sofa", [260, 190, 83], "sofa", ["corner", "seat=98", "wide", "headrests"]),
    made("armchair", "Armchair", "sofa", [80, 85, 80], "sofa"),
    made("desk_black", "Desk, black", "desk", [160, 75, 73], "table", ["colour=#1c1c1c", "material=lacquer"]),
    made("kitchen_counter_shaker", "Kitchen counter, shaker doors and knobs", "counter", [120, 60, 90], "counter", ["shaker", "knobs"]),
    made("kitchen_counter_shaker_hob_sink_hood", "Kitchen counter, shaker doors and knobs, a hob, a sink and a range hood", "counter", [240, 60, 90], "counter", ["hob", "sink", "hood", "shaker", "knobs"]),
    made("wall_cabinet_shaker", "Wall cabinet, shaker doors", "cabinet", [100, 35, 65], "cabinet", ["wall", "shaker"]),
    made("shutters", "Louvred shutters, louvres open", "window", [137, 4, 160], "shutters"),
    made("shutters_shut", "Louvred shutters, louvres shut", "window", [137, 4, 160], "shutters", ["shut"]),
]

# Tiles: the surfaces a floor, a wall, a band of one or a ceiling takes (Poly Haven's textures, CC0):
# the 1k JPEGs of its colour, normal (OpenGL) and roughness, and the size in cm one copy covers.
# ID:surface:name[:use]; a use makes it the default of those surfaces (rooms' floors, wet rooms'
# tiles, walls) where the plan names none.
TEXTURES = ["laminate_floor_02:floor:Light oak floor:floor", "interior_tiles:floor:Beige tiles:tiles",
            "painted_plaster_wall:wall:Painted plaster:wall", "herringbone_parquet:floor:Herringbone parquet",
            "dark_wooden_planks:floor:Dark wood planks", "oak_veneer_01:floor:Oak boards", "marble_01:any:Beige stone slabs",
            "terracotta_floor_tiles:floor:Terracotta tiles", "grey_plaster:wall:Grey plaster", "brick_wall_02:wall:Red brick",
            "wooden_floor_01:floor:Golden oak planks"]
# Paints: a colour, for any surface; with a metal's sheen and gloss, a mirror.
PAINTS = [("paint_white", "White", "#f1efe9"), ("paint_warm_white", "Warm white", "#e9e2d4"),
          ("paint_greige", "Greige", "#cfc6b8"), ("paint_sage", "Sage green", "#b0bea5"),
          ("paint_pale_blue", "Pale blue", "#c5d3de"), ("paint_charcoal", "Charcoal", "#3d3d3d"),
          ("mirror", "Mirror", "#eef0f2", {"metallic": 1, "roughness": 0.02})]

# Tiles and boards drawn by `models get`: ID, name, a tile's width and height (cm), its bond
# (running, stack or checker), colours and grout.
PATTERNS = [("tiles_white_subway", "White subway tiles", [15, 7.5], "running", "#f2f1ec", None, "#cdc9c0"),
            ("tiles_white_square", "White square tiles", [10, 10], "stack", "#f0efea", None, "#bdb9b0"),
            ("tiles_grey_large", "Large grey tiles", [60, 30], "stack", "#9c9a95", None, "#7c7a75"),
            ("tiles_black_white", "Black and white checker", [30, 30], "checker", "#ece9e2", "#2a2a2a", "#9a968e"),
            ("boards_white_shiplap", "White shiplap boards", [120, 15], "running", "#efede7", None, "#b9b5ac"),
            ("boards_white_beadboard", "White beadboard", [10, 120], "stack", "#f1efe9", None, "#c4c0b7")]


def pattern(spec):
    id, name, tile, bond, colour, colour2, grout = spec
    # The square it repeats in: a whole number of tiles each way (a running bond's rows in pairs, a
    # checker's tiles too), a metre or more, so that the tiles' shades do not repeat in stripes.
    across, down = round(tile[0] * 10) * (2 if bond == "checker" else 1), round(tile[1] * 10) * (1 if bond == "stack" else 2)
    period = math.lcm(across, down)
    side = period * math.ceil(1000 / period) / 10
    side = int(side) if side == int(side) else side
    return {"id": id, "name": name, "category": "material", "surface": "any", "swatch": colour, "size": [side, side],
            "pattern": {"tile": tile, "bond": bond, "colour": colour, **({"colour2": colour2} if colour2 else {}), "grout": grout},
            "licence": "CC0-1.0", "author": "Home planner", "files": [{"path": "pattern.png", "map": "diff"}, {"path": "pattern_rough.png", "map": "rough"}]}


def paint(spec):
    id, name, colour, *sheen = spec
    return {"id": id, "name": name if sheen else f"Paint, {name.lower()}", "category": "material", "surface": "any", "colour": colour,
            **(sheen[0] if sheen else {}), "size": [100, 100], "licence": "CC0-1.0", "author": "Home planner", "files": []}


def texture(spec):
    asset, surface, name, *use = spec.split(":")
    info = json.loads(get(f"https://api.polyhaven.com/info/{asset}"))
    files = json.loads(get(f"https://api.polyhaven.com/files/{asset}"))
    made = []
    for key, part in (("Diffuse", "diff"), ("nor_gl", "nor"), ("Rough", "rough")):
        url = files[key]["1k"]["jpg"]["url"]
        target = os.path.join(CACHE, asset, os.path.basename(url))
        if not os.path.exists(target):
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with open(target, "wb") as handle:
                handle.write(get(url))
        data = open(target, "rb").read()
        made.append({"path": os.path.basename(url), "url": url, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data), "map": part})
    # Its swatch: the colour photo's mean colour, which the Tiles view shows until the maps are here.
    mean = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(CACHE, asset, made[0]["path"]), "-vf", "scale=1:1:flags=area",
                           "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
    return {"id": asset, "name": name, "category": "material", "surface": surface, **({"use": use[0]} if use else {}),
            "swatch": "#%02x%02x%02x" % tuple(mean[:3]),
            "size": [round(info["dimensions"][0] / 10)] * 2, "licence": "CC0-1.0", "author": ", ".join(info["authors"]),
            "source": f"https://polyhaven.com/a/{asset}", "files": made}
def ikea(spec):
    """One of IKEA's models: its file pinned, in the package beside the catalog (ikea/); `models get`
    decodes it in the session (draco)."""
    id, name, category, size, page, url = spec
    data = get(url)
    return {"id": id, "name": name, "category": category, "size": size, "licence": "IKEA's 3D model, redistribution permitted (docs/licences.md)",
            "author": "IKEA", "source": page, "files": [{"path": "ikea/" + os.path.basename(url), "from": url, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}]}


models = [entry(spec) for spec in POLYHAVEN] + [ikea(spec) for spec in IKEA] + MADE + [texture(spec) for spec in TEXTURES] + [pattern(spec) for spec in PATTERNS] + [paint(spec) for spec in PAINTS]
with open(os.path.join(HERE, "app", "catalog.json"), "w") as catalog:
    catalog.write('{"models": [\n' + ",\n".join(json.dumps(model) for model in models) + "\n]}\n")
