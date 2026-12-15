extends Node
## Real furniture: the glTF models pieces name ("model"), from the app's catalog and the person's
## own (~/items/catalog.json). The `models` command brings each into ~/.cache/models, run once for
## each model the app lacks; one the catalog makes to measure (a counter, a fridge) is made at the
## piece's size. Each is loaded once, and the 3D view places copies, drawing a piece's generic shape
## until its model is here.

const ITEMS := "items/catalog.json"
var main: Node
var entries := {} # model id -> its catalog entry
var loaded := {} # key -> the loaded scene, which copies are made of
var bounds := {} # key -> AABB in metres in its scene's space: the base of its middle goes where the piece stands
var asked := {} # key -> the pid of its `models get`, 0 while it waits its turn, -1 once it failed
var arguments := {} # key -> its `models get`'s arguments
var making := "" # the key being made to measure: one at a time, the first bringing Blender in
var begun := {} # key -> when its `models get` started (msec), for the busy line
var tiles := {} # tile id -> its material for the 3D view
var waiting := 0.0


func _ready() -> void:
	read_catalogs()


func read_catalogs() -> void:
	for path: String in ["res://catalog.json", OS.get_environment("HOME").path_join(ITEMS)]:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			for entry: Dictionary in parsed.get("models", []):
				entry["own"] = path.ends_with(ITEMS) # the person's own, which the object view lists first
				entries[str(entry.get("id"))] = entry


## A model's catalog entry, the person's own read again for one added since.
func entry(id: String) -> Dictionary:
	if not entries.has(id):
		read_catalogs()
	return entries.get(id, {})


## Where a model is kept: by its id, or for one made to measure by its id and the piece's size.
func key(id: String, size_cm: Array) -> String:
	if not entry(id).has("generator"):
		return id
	return "%s@%dx%dx%d" % [id, roundi(float(size_cm[0])), roundi(float(size_cm[1])), roundi(float(size_cm[2]))]


func folder(of_key: String) -> String:
	return OS.get_environment("HOME").path_join(".cache/models").path_join(of_key)


## A copy of a model to place, or null while it is not here yet: the first ask fetches or makes it.
func copy(id: String, size_cm: Array) -> Node3D:
	var at := key(id, size_cm)
	if loaded.has(at):
		return loaded[at].duplicate()
	if not asked.has(at):
		asked[at] = 0
		arguments[at] = ["get", id, "%s,%s,%s" % size_cm.slice(0, 3)]
	return null


## The `models get`s waiting to start: a fetch at once, one piece made to measure at a time.
func start_waiting() -> void:
	if making != "" and not (asked.get(making, -1) > 0 and OS.is_process_running(asked[making])):
		making = ""
	for at: String in asked.keys():
		if asked[at] != 0:
			continue
		var made := at.contains("@")
		if made and making != "":
			continue
		asked[at] = OS.create_process("/usr/bin/models", arguments[at])
		begun[at] = Time.get_ticks_msec()
		if made:
			making = at


## The models on their way, for the busy line: each one brought or made, or waiting its turn.
func working() -> Array:
	var lines := []
	for at: String in asked.keys():
		if loaded.has(at) or tiles.has(at) or asked[at] == -1:
			continue
		var made := at.contains("@")
		var named := "%s at %s cm" % [at.get_slice("@", 0), at.get_slice("@", 1)] if made else at
		var doing := ("Making %s to measure" if made else "Bringing %s") % named
		if asked[at] == 0:
			lines.append({"text": doing + ": waiting its turn", "done": -1.0, "since": -1})
			continue
		if made and not FileAccess.file_exists("/usr/bin/blender"):
			doing = "Installing Blender (the first time, about a minute), then m" + doing.substr(1)
		lines.append({"text": doing, "done": -1.0, "since": begun.get(at, -1)})
	return lines


## A tile's material for the 3D view (a floor's, a wall's): a paint's colour or #RRGGBB at once, a
## texture's maps once `models get` has brought them (PNG beside its JPEGs); null before, or for none.
## A use's name (tiles, floor, wall) is the tile the catalog gives it.
func tile(id: String) -> Material:
	if id == "" or tiles.has(id):
		return tiles.get(id)
	var found := {} if id.begins_with("#") else entry(id)
	for each: Dictionary in entries.values():
		if found.is_empty() and each.get("use") == id:
			found = each
	var colour := id if id.begins_with("#") else str(found.get("colour", ""))
	if colour != "":
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(colour)
		paint.roughness = float(found.get("roughness", 0.85))
		# A metal's sheen (a mirror) only where there is something to reflect: the 3D view has no
		# reflections, so there a mirror is its pale colour, glossy, not a black metal.
		paint.metallic = 0.0
		tiles[id] = paint
		return paint
	if found.get("category") != "material":
		tiles[id] = null
		return null
	var at := str(found.get("id"))
	if at != id:
		var made := tile(at)
		if made != null:
			tiles[id] = made
		return made
	if not asked.has(at):
		asked[at] = 0
		arguments[at] = ["get", at]
	return null


func make_tile(at: String) -> void:
	var found := entry(at)
	var made := StandardMaterial3D.new()
	made.roughness = 0.8
	for file: Dictionary in found.get("files", []):
		var png := folder(at).path_join(str(file.get("path")).get_basename() + ".png")
		var image := Image.load_from_file(png) if FileAccess.file_exists(png) else null
		if image == null:
			continue
		var texture := ImageTexture.create_from_image(image)
		match str(file.get("map")):
			"diff":
				made.albedo_texture = texture
			"nor":
				made.normal_enabled = true
				made.normal_texture = texture
			"rough":
				made.roughness = 1.0
				made.roughness_texture = texture
	# Laid in the world at its real size, on every side.
	made.uv1_triplanar = true
	made.uv1_world_triplanar = true
	made.uv1_scale = Vector3.ONE * 100.0 / maxf(float((found.get("size", [100]) as Array)[0]), 1.0)
	tiles[at] = made
	main.view_3d.rebuild()


## The model's file, for Blender, once it is here; "" before.
func path(id: String, size_cm: Array) -> String:
	var at := key(id, size_cm)
	return model_file(folder(at)) if loaded.has(at) else ""


## Its glTF or GLB, in its folder or one below (a person's item keeps its file in a folder of its own).
static func model_file(place: String) -> String:
	for name in DirAccess.get_files_at(place):
		if name.ends_with(".gltf") or name.ends_with(".glb"):
			return place.path_join(name)
	for inner in DirAccess.get_directories_at(place):
		for name in DirAccess.get_files_at(place.path_join(inner)):
			if name.ends_with(".glb"):
				return place.path_join(inner).path_join(name)
	return ""


func _process(delta: float) -> void:
	waiting -= delta
	if waiting > 0.0:
		return
	waiting = 0.25
	start_waiting()
	for at: String in asked.keys():
		if loaded.has(at) or tiles.has(at) or asked[at] <= 0:
			continue
		var place := folder(at)
		# Whether it runs, before whether it is done: one that ends between the two is not a failure.
		var running := OS.is_process_running(asked[at])
		if FileAccess.file_exists(place.path_join("ready")):
			if entry(at).get("category") == "material":
				make_tile(at)
			else:
				open(at)
		elif FileAccess.file_exists(place.path_join("failed")) or not running:
			asked[at] = -1
			var why := FileAccess.get_file_as_string(place.path_join("failed")).strip_edges()
			main.say("The model %s did not come%s" % [at, ": " + why if why != "" else "."])


func open(at: String) -> void:
	var place := folder(at)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var file := model_file(place)
	if file == "" or document.append_from_file(file, state, 0, place) != OK:
		asked[at] = -1
		main.say("The model %s could not be read." % at)
		return
	var scene := document.generate_scene(state) as Node3D
	loaded[at] = scene
	bounds[at] = measure(scene, scene.transform.affine_inverse())
	main.view_3d.rebuild()


## The box round every mesh under a node, in the node's parent's space.
static func measure(node: Node, place: Transform3D) -> AABB:
	var here := place * (node as Node3D).transform if node is Node3D else place
	var box := AABB()
	var found := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = here * (node as MeshInstance3D).mesh.get_aabb()
		found = true
	for child in node.get_children():
		var inner := measure(child, here)
		if inner.size != Vector3.ZERO:
			box = inner if not found else box.merge(inner)
			found = true
	return box
