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
		main.say("A render is running already.")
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
			camera["exact"] = true # its heights as named, not a standing person's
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
