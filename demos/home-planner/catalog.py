#!/usr/bin/env python3
# The home planner's catalog, app/catalog.json, written again: the Poly Haven models (CC0) of
# POLYHAVEN, each one's 1k glTF files with their SHA-256 and size, its authors, and its real size in
# centimetres from the glTF's bounds; then the pieces the app makes to measure (MADE). The files go
# to build/catalog-cache/ to be measured. Usage: python3 demos/home-planner/catalog.py
import hashlib, json, os, urllib.request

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
]

# Textures for renders (Poly Haven, CC0), by what each covers: a floor, tiles, a wall. The 1k JPEGs
# of its colour, normal (OpenGL) and roughness, and the size in cm that one copy of it covers.
TEXTURES = ["laminate_floor_02:floor:Light oak floor", "interior_tiles:tiles:Beige tiles", "painted_plaster_wall:wall:Painted plaster"]


def texture(spec):
    asset, use, name = spec.split(":")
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
    return {"id": asset, "name": name, "category": "material", "use": use, "size": [round(info["dimensions"][0] / 10)] * 2,
            "licence": "CC0-1.0", "author": ", ".join(info["authors"]), "source": f"https://polyhaven.com/a/{asset}", "files": made}
models = [entry(spec) for spec in POLYHAVEN] + MADE + [texture(spec) for spec in TEXTURES]
with open(os.path.join(HERE, "app", "catalog.json"), "w") as catalog:
    catalog.write('{"models": [\n' + ",\n".join(json.dumps(model) for model in models) + "\n]}\n")
