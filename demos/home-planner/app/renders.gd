extends TextureRect
## Blender's picture of the plan from the 3D view's camera. The Render button or `plan render` asks
## for one: the app writes the scene (the plan, the camera, the size) and runs render-scene, which
## brings Blender into the session the first time; the picture then covers the 3D view until clicked.

const REQUEST := "/tmp/home-planner/render.request" # "NUMBER PATH [from=… to=…]", which `plan render` waits for
const PLACE := "/tmp/home-planner/render"
const WIDE := 1280 # the picture's width; its height the 3D view's shape gives, which it fills
# Dolly's Blender has no denoiser: render-scene smooths the 32 samples' grain with ffmpeg. An
# eye-level room at 1280 by 508 took 17 s natively on four threads; at 48 samples, 39 s natively
# and 2 minutes in Dolly.
const SAMPLES := 32

var main: Node
var running := -1 # the pid of render-scene while one runs
var target := ""
var started := 0
var served := ""
var looked := 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## A render from the 3D view's camera, or from a camera `plan render` names: "from=X,Y[,H]" and
## "to=X,Y[,H]", the plan's centimetres and heights (the eye's 160 cm, what it looks at 75 cm);
## "quality=final" takes twice the samples, for a picture to keep.
func ask(to := "", named := PackedStringArray()) -> void:
	if running != -1:
		main.say("A render is running already: its line above the 3D view shows how far it is, and cancels it.")
		return
	DirAccess.make_dir_recursive_absolute(PLACE)
	target = to if to != "" else PLACE.path_join("render-%d.png" % Time.get_unix_time_from_system())
	var view: Node = main.view_3d
	# Each piece's model as the 3D view has it: its file, its scale and its turn.
	var models := {}
	for item: Dictionary in main.plan.list("items"):
		var model := str(item.get("model", ""))
		var file: String = main.models.path(model, item.get("size", [60, 60, 60])) if model != "" else ""
		if file != "":
			var entry: Dictionary = main.models.entry(model)
			models[str(item.get("id"))] = {"path": file, "turn": entry.get("turn", 0),
				"scale": float(item.get("scale", 1.0)) * float(entry.get("scale", 1.0))}
	var camera := {"position": vector(view.camera.position), "target": vector(view.shown_target), "fov": view.camera.fov}
	for word: String in named:
		var point := word.get_slice("=", 1).split_floats(",")
		if point.size() >= 2 and word.begins_with("from="):
			camera["position"] = [point[0] / 100.0, (point[2] if point.size() > 2 else 160.0) / 100.0, point[1] / 100.0]
		elif point.size() >= 2 and word.begins_with("to="):
			camera["target"] = [point[0] / 100.0, (point[2] if point.size() > 2 else 75.0) / 100.0, point[1] / 100.0]
	var samples := SAMPLES * (2 if "quality=final" in named else 1)
	var size := [WIDE, roundi(WIDE * view.size.y / maxf(view.size.x, 1.0))]
	var scene := {"plan": JSON.parse_string(main.plan.text()), "models": models, "size": size, "samples": samples, "camera": camera}
	var scene_path := PLACE.path_join("scene.json")
	var file := FileAccess.open(scene_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(scene))
	file.close()
	running = OS.create_process("/bin/slop", ["-c", "render-scene %s %s > %s.log 2>&1" % [scene_path, target, target]])
	started = Time.get_ticks_msec()
	main.say("Rendering with Blender's Cycles; the first render brings Blender into the session.")


static func vector(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


## The running render for the busy line: what it does, as render-scene's log last says ("busy: …"
## for its steps, "sample N of M" while Cycles renders), how far (0 to 1, or -1), and since when.
func working() -> Dictionary:
	if running == -1:
		return {}
	var doing := "Rendering: starting Blender"
	var done := -1.0
	for line: String in main.read_text(target + ".log").split("\n"):
		if line.begins_with("busy: "):
			doing = "Rendering: " + line.trim_prefix("busy: ")
			done = -1.0
		elif line.begins_with("sample "):
			var counts := line.trim_prefix("sample ").split(" of ")
			doing = "Rendering: sample %s of %s" % [counts[0], counts[-1]]
			done = float(counts[0]) / maxf(float(counts[-1]), 1.0)
	return {"text": doing, "done": done, "since": started}


## Stops the running render: render-scene and what it runs (Blender, ffmpeg), each by its PID from
## the process table, the deepest first. `plan render` then reads that it was cancelled.
func cancel() -> void:
	if running == -1:
		return
	var parents := {}
	for line: String in main.read_text("/proc/processes").split("\n"):
		var fields := line.split(" ", false)
		if fields.size() >= 2:
			parents[int(fields[0])] = int(fields[1])
	var doomed: Array[int] = []
	for pid: int in parents:
		var up: int = pid
		while parents.has(up) and up != running:
			up = parents[up]
		if up == running:
			doomed.append(pid)
	doomed.sort_custom(func(a: int, b: int) -> bool: return depth(a, parents) > depth(b, parents))
	for pid in doomed:
		OS.kill(pid)
	running = -1
	var failed := FileAccess.open(target + ".failed", FileAccess.WRITE)
	if failed != null:
		failed.store_string("cancelled")
		failed.close()
	main.say("The render was cancelled.")


static func depth(pid: int, parents: Dictionary) -> int:
	var count := 0
	while parents.has(pid) and count < 64:
		pid = parents[pid]
		count += 1
	return count


func _process(delta: float) -> void:
	looked += delta
	if looked < 0.5:
		return
	looked = 0.0
	var request: String = main.read_text(REQUEST).strip_edges()
	if request != "" and request != served:
		served = request
		ask(request.get_slice(" ", 1), request.split(" ").slice(2))
	if running == -1 or OS.is_process_running(running):
		return
	running = -1
	var seconds := (Time.get_ticks_msec() - started) / 1000
	if FileAccess.file_exists(target):
		texture = ImageTexture.create_from_image(Image.load_from_file(target))
		visible = true
		main.say("Rendered by Blender in %d s. Click the picture to go back to the 3D view." % seconds)
	else:
		var lines: PackedStringArray = main.read_text(target + ".log").strip_edges().split("\n")
		main.say("The render failed: %s" % lines[-1])
		var failed := FileAccess.open(target + ".failed", FileAccess.WRITE)
		if failed != null:
			failed.store_string(lines[-1])
			failed.close()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		visible = false
		accept_event()
