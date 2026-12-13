extends Node
## Real furniture: the glTF models pieces name ("model"). The `models` command brings each into
## ~/.cache/models, run once for each model the app lacks; each is loaded once, and the 3D view
## places copies of it, drawing a piece's generic shape until its model is here.

var main: Node
var loaded := {} # model id -> the loaded scene, which copies are made of
var bounds := {} # model id -> AABB in metres in its scene's space: the base of its middle goes where the piece stands
var asked := {} # model id -> the pid of its `models get`, or -1 once it failed
var waiting := 0.0


func folder(id: String) -> String:
	return OS.get_environment("HOME").path_join(".cache/models").path_join(id)


## A copy of a model to place, or null while it is not here yet: the first ask fetches it.
func copy(id: String) -> Node3D:
	if loaded.has(id):
		return loaded[id].duplicate()
	if not asked.has(id):
		asked[id] = OS.create_process("/usr/bin/models", ["get", id])
	return null


func _process(delta: float) -> void:
	waiting -= delta
	if waiting > 0.0:
		return
	waiting = 0.25
	for id: String in asked.keys():
		if loaded.has(id) or asked[id] == -1:
			continue
		var place := folder(id)
		# Whether it runs, before whether it is done: one that ends between the two is not a failure.
		var running := OS.is_process_running(asked[id])
		if FileAccess.file_exists(place.path_join("ready")):
			open(id)
		elif FileAccess.file_exists(place.path_join("failed")) or not running:
			asked[id] = -1
			var why := FileAccess.get_file_as_string(place.path_join("failed")).strip_edges()
			main.say("The model %s did not come%s" % [id, ": " + why if why != "" else "."])


func open(id: String) -> void:
	var place := folder(id)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var found := Array(DirAccess.get_files_at(place)).filter(func(name: String) -> bool: return name.ends_with(".gltf"))
	if found.is_empty() or document.append_from_file(place.path_join(found[0]), state, 0, place) != OK:
		asked[id] = -1
		main.say("The model %s could not be read." % id)
		return
	var scene := document.generate_scene(state) as Node3D
	loaded[id] = scene
	bounds[id] = measure(scene, scene.transform.affine_inverse())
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
