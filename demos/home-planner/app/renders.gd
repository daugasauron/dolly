extends TextureRect
## Blender's picture of the plan from the 3D view's camera. The Render button or `plan render` asks
## for one: the app writes the scene (the plan, the camera, the size) and runs render-scene, which
## brings Blender into the session the first time; the picture then covers the 3D view until clicked.

const Look := preload("res://look.gd")
const Plan := preload("res://plan.gd")
const REQUEST := "/tmp/home-planner/render.request" # "NUMBER PATH [from=… to=…]", which `plan render` waits for
const PLACE := "/tmp/home-planner/render"
const WIDE := 1280 # the picture's width; its height the 3D view's shape gives, which it fills
# Dolly's Blender has no denoiser: Blender's compositor blurs the grain along the surfaces. A
# lamp-lit room at 1280 by 506, natively on six threads: 32 samples 10 s of Cycles, the grain left
# 0.34 of a level over a 512-sample denoised render's; 64 samples 23 s, 0.16 (PSNR 37.0 to 40.2);
# 128 samples about 45 s, 0.08 (43.2). In Dolly Cycles is about four and a half times slower: 64
# samples about two minutes with the scene, final (twice) about four.
const SAMPLES := 64
# What OpenImageIO prints as Blender exits: its probe for an AVIF ("heif") reader, which Blender
# makes when it reads an image's format and this build has none of. Nothing failed: a failed
# render's last line is never these.
const HEIF_PROBE := ["OpenImageIO exited with a pending error message that was never",
	"retrieved via OIIO::geterror(). This was the error message:",
	"Image \"heif\" does not exist. Also, it is not the name of an image format that OpenImageIO recognizes."]

var main: Node
var running := -1 # the pid of render-scene while one runs
var target := ""
var started := 0
var served := ""
var looked := 0.0
# The pen on the picture: its strokes in the picture's pixels, each {colour, points}; the one drawn.
var strokes: Array = []
var stroke := {}
var erased_from := Vector2.ZERO # where the eraser's last event was, for the path it sweeps
var saved := true # whether the picture as drawn on is saved
var bar := HBoxContainer.new()
var question := Label.new()
var save_button := Button.new()
var back_button := Button.new()


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Its buttons at its bottom right: Save picture, and Back to 3D, which asks first when a drawing
	# on it would be lost.
	bar.add_theme_constant_override("separation", 6)
	question.add_theme_color_override("font_color", Look.YELLOW)
	question.visible = false
	bar.add_child(question)
	for made: Array in [[save_button, "Save picture", save_picture], [back_button, "Back to 3D", back]]:
		var button: Button = made[0]
		button.text = made[1]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(made[2])
		bar.add_child(button)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_right = -10.0
	bar.offset_bottom = -10.0


## A render from the 3D view's camera, or from a camera `plan render` names: "from=X,Y[,H]" and
## "to=X,Y[,H]", the plan's centimetres and heights (the eye's 160 cm, what it looks at 75 cm);
## "quality=final" takes twice the samples, for a picture to keep; "quality=draft" half, for a quick
## look.
func ask(to := "", named := PackedStringArray()) -> void:
	if running != -1:
		main.say("A render is running already: its line above the 3D view shows how far it is, and cancels it.")
		return
	DirAccess.make_dir_recursive_absolute(PLACE)
	target = to if to != "" else PLACE.path_join("render-%d.png" % Time.get_unix_time_from_system())
	var view: Node = main.view_3d
	# Each piece's model as the 3D view has it: its file, its scale and its turn; a lamp, lit.
	var models := {}
	for item: Dictionary in main.plan.list("items"):
		var model := str(item.get("model", ""))
		var file: String = main.models.path(model, item.get("size", [60, 60, 60])) if model != "" else ""
		if file != "":
			var entry: Dictionary = main.models.entry(model)
			models[str(item.get("id"))] = {"path": file, "turn": entry.get("turn", 0),
				"scale": float(item.get("scale", 1.0)) * float(entry.get("scale", 1.0)), "lamp": entry.get("category") == "lamp"}
	var camera := {"position": vector(view.camera.position), "target": vector(view.shown_target), "fov": view.camera.fov}
	for word: String in named:
		var point := word.get_slice("=", 1).split_floats(",")
		if point.size() >= 2 and word.begins_with("from="):
			camera["position"] = [point[0] / 100.0, (point[2] if point.size() > 2 else 160.0) / 100.0, point[1] / 100.0]
		elif point.size() >= 2 and word.begins_with("to="):
			camera["target"] = [point[0] / 100.0, (point[2] if point.size() > 2 else 75.0) / 100.0, point[1] / 100.0]
	var samples := SAMPLES * 2 if "quality=final" in named else int(SAMPLES * 0.5) if "quality=draft" in named else SAMPLES
	var size := [WIDE, roundi(WIDE * view.size.y / maxf(view.size.x, 1.0))]
	# By day, or in the evening by the lamps' light (`plan render light=evening`).
	var light := "evening" if "light=evening" in named else "day"
	var scene := {"plan": JSON.parse_string(main.plan.text()), "models": models, "size": size, "samples": samples, "camera": camera, "light": light}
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
		# The plan as its file has it now: `plan set … && plan render` renders the change.
		main.watch()
		ask(request.get_slice(" ", 1), request.split(" ").slice(2))
	if running == -1 or OS.is_process_running(running):
		return
	running = -1
	var seconds := (Time.get_ticks_msec() - started) / 1000
	if FileAccess.file_exists(target):
		texture = ImageTexture.create_from_image(Image.load_from_file(target))
		strokes.clear()
		saved = true
		asking(false)
		visible = true
		main.say("Rendered by Blender in %d s. Draw on it with the pen; Back to 3D at its bottom right." % seconds)
	else:
		var lines := Array(main.read_text(target + ".log").strip_edges().split("\n")).filter(func(line: String) -> bool: return not HEIF_PROBE.has(line))
		main.say("The render failed: %s" % lines[-1])
		var failed := FileAccess.open(target + ".failed", FileAccess.WRITE)
		if failed != null:
			failed.store_string(lines[-1])
			failed.close()


func _gui_input(event: InputEvent) -> void:
	# A click leaves the picture; the pen draws on it, the eraser takes a stroke away.
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if button != null and button.button_index == MOUSE_BUTTON_LEFT and main.pen:
		if button.pressed and main.erasing():
			erased_from = button.position
			erase_along(button.position, button.position)
		elif button.pressed:
			stroke = {"colour": main.pen_colour, "points": [to_picture(button.position)]}
		elif not stroke.is_empty():
			if (stroke["points"] as Array).size() > 1:
				strokes.append(stroke)
				saved = false
			stroke = {}
		queue_redraw()
	elif motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT and main.pen:
		if main.erasing():
			erase_along(erased_from, motion.position)
			erased_from = motion.position
		elif not stroke.is_empty():
			stroke["points"].append(to_picture(motion.position))
		queue_redraw()
	accept_event()


## Where the picture shows in this rectangle, its shape kept, and its scale.
func shown_rect() -> Rect2:
	if texture == null:
		return Rect2(Vector2.ZERO, size)
	var picture := Vector2(texture.get_size())
	var scale_by := minf(size.x / picture.x, size.y / picture.y)
	return Rect2((size - picture * scale_by) / 2.0, picture * scale_by)


func to_picture(point: Vector2) -> Vector2:
	var shown := shown_rect()
	return (point - shown.position) / shown.size * Vector2(texture.get_size())


func to_screen(point: Vector2) -> Vector2:
	var shown := shown_rect()
	return shown.position + point / Vector2(texture.get_size()) * shown.size


## The eraser from one point to the next: the strokes its path touches go, whole.
func erase_along(from: Vector2, to: Vector2) -> void:
	for each: Dictionary in strokes.duplicate():
		if Plan.crosses(from, to, PackedVector2Array((each["points"] as Array).map(to_screen))):
			strokes.erase(each)
			saved = false


## Every stroke on the picture away (Clear all); how many there were.
func clear_strokes() -> int:
	var count := strokes.size()
	strokes.clear()
	queue_redraw()
	return count


func _draw() -> void:
	for each: Dictionary in strokes + ([stroke] if not stroke.is_empty() else []):
		var points := PackedVector2Array((each["points"] as Array).map(to_screen))
		if points.size() > 1:
			draw_polyline(points, Look.pen(each["colour"]), 4.0, true)


## The picture with its drawing, as a PNG in ~/plans, offered by the page to keep.
func save_picture() -> void:
	var image := Image.load_from_file(target)
	image.convert(Image.FORMAT_RGBA8)
	var thick := maxi(3, roundi(4.0 * image.get_width() / maxf(shown_rect().size.x, 1.0)))
	for each: Dictionary in strokes:
		var points: Array = each["points"]
		for index in points.size() - 1:
			var from: Vector2 = points[index]
			var to: Vector2 = points[index + 1]
			for step in maxi(1, ceili(from.distance_to(to))):
				var at := from.lerp(to, step / maxf(from.distance_to(to), 1.0))
				image.fill_rect(Rect2i(Vector2i(at) - Vector2i(thick / 2, thick / 2), Vector2i(thick, thick)), Look.pen(each["colour"]))
	var path: String = main.plans.path_join("render-%s.png" % Time.get_datetime_string_from_system().replace(":", "-"))
	image.save_png(path)
	OS.create_process("/bin/download", [path])
	saved = true
	asking(false)
	main.say("Saved as %s; the page offers it, at its bottom left." % path.get_file())


## Back to the 3D view: at once, or after asking when the drawing on the picture is not saved.
func back() -> void:
	if not saved and not strokes.is_empty() and not question.visible:
		asking(true)
		return
	asking(false)
	strokes.clear()
	visible = false


func asking(on: bool) -> void:
	question.text = "Close the render? Your drawing on it will be lost." if on else ""
	question.visible = on
	back_button.text = "Close it" if on else "Back to 3D"
