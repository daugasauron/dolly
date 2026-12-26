# The bell that was shaped (bell.py), hung in the Abbey: it is swung by its rope or struck by a tap, and bell-voice rings it. What it is and
# how it rings stands in two files (README.md). The Abbey's walls, air, water and plants are main.gd's.
extends "res://main.gd"

const TONES := 8 # The lowest ones, whose swinging is drawn.
const OAK := Color(0.42, 0.27, 0.15)
var frame := Node3D.new()
var bell := Node3D.new() # Turns about the headstock's axis.
var clapper := Node3D.new()
var bronze := ShaderMaterial.new()
var form: TriangleMesh
var corners := PackedInt32Array()
var points := PackedVector3Array()
var moves := [] # Of each tone drawn: how far it moves each point.
var tones := [] # Of each: hertz, and by how much it fades in a second.
var loud := PackedFloat32Array()
var phase := PackedFloat32Array()
var swing := Vector2.ZERO # The bell's angle, and its speed.
var clap := Vector2.ZERO # The clapper's, both from the plumb line.
var reach := [0.0, 0.0] # How far the clapper swings in the bell before it meets metal, to either side; 0 where it meets none.
var meets := [0, 0] # And at which point.
var long := 0.0 # The clapper's length, 0 without one.
var arm := 0.8 # From the axis to the bell's middle.
var pulls := 0.0 # Seconds for which the rope is still pulled.
var rung := 0.0
var seen := Vector3.ZERO
var says: FileAccess
var rings := "" # The file of its tones.
var known := 0 # How many of them that has.
var solver := 0 # The program that reckons more, once the abbey stands.
var sized := 0 # When the page's size was read last.


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		var pair := word.split("=")
		asked[pair[0]] = pair[1] if pair.size() > 1 else "1"
	for way in JSON.parse_string(FileAccess.get_file_as_string("res://abbey/suns.json")):
		suns.append(Vector3(way[0], way[2], -way[1]).normalized())
	# No stones are thrown here, and none lie about: the pack is without them.
	props = props.filter(func(prop: Array) -> bool: return prop[0] != "rock_moss_set_01")
	var files := Array(FILES).filter(func(name: String) -> bool: return not name.contains("rock_moss"))
	for name in files:
		ResourceLoader.load_threaded_request(name)
	build_abbey()
	reached(0.2)
	build_air()
	build_water()
	ground = FileAccess.get_file_as_bytes("res://abbey/ground.bin").to_float32_array()
	drops.emitting = false
	add_child(drops)
	build_night()
	later = later.filter(func(what: Callable) -> bool: return what.get_method() not in ["gather", "build_stones"])
	hang(asked.get("bell", "/bells/bell"))
	reached(0.5)
	while later:
		if read.is_empty():
			read = files.map(ResourceLoader.load_threaded_get)
		later.pop_front().call()
	reached(0.7)
	touched = FileAccess.file_exists("/bells/touch")
	add_child(camera)
	fit()
	get_window().size_changed.connect(fit)
	camera.near = 0.05
	camera.far = 400
	camera.current = true
	var paper := CanvasLayer.new()
	add_child(paper)
	build_ways(paper)
	fit()
	level = int(asked.get("level", 1 if touched else 3))
	hour = float(asked.get("hour", hour))
	set_level()
	set_hour()
	look = Vector2(float(asked.get("from", 2.6)), 0.02)
	away = 2.6
	if asked.has("says"):
		says = FileAccess.open(asked.says, FileAccess.READ_WRITE)
		says.seek_end()
		tell("body " + rings)
		tell("room 10 14 44 3.6")


# In a small window the buttons keep 40 pixels.
func fit() -> void:
	super()
	if not touched and lights:
		var size := Vector2(get_window().size)
		get_window().content_scale_factor = maxf(1, 40 / lights.get_combined_minimum_size().y / minf(size.x / 1152, size.y / 648))


func reached(part: float) -> void:
	ready_by(part)
	print("PART %.1f %.2f" % [part, Time.get_unix_time_from_system()])


func tell(line: String) -> void:
	if says:
		says.store_line(line)
		says.flush()
	if asked.has("log"):
		print("SAYS ", line)


# The bell from its two files, in a frame of oak that stands in the water.
func hang(path: String) -> void:
	var file := FileAccess.open(path + ".body", FileAccess.READ)
	var count := file.get_32()
	var sides := file.get_32()
	var raw := file.get_buffer(count * 12).to_float32_array()
	corners = file.get_buffer(sides * 4).to_int32_array()
	points.resize(count)
	var top := -INF
	for i in count:
		# Turned so that who comes in sees the side that one saw on the bench.
		points[i] = Vector3(raw[3 * i], raw[3 * i + 2], -raw[3 * i + 1]).rotated(Vector3.UP, 2.25)
		top = maxf(top, points[i].y)
	# Its crown at the axis, 14 cm under it.
	var low := INF
	var wide := 0.0
	for i in count:
		points[i].y -= top + 0.14
		low = minf(low, points[i].y)
		wide = maxf(wide, absf(points[i].x))
	var normals := PackedVector3Array()
	normals.resize(count)
	for i in range(0, sides, 3):
		var a := corners[i]
		var b := corners[i + 1]
		var c := corners[i + 2]
		var n := (points[b] - points[a]).cross(points[c] - points[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
		# Godot's front is clockwise.
		corners[i + 1] = c
		corners[i + 2] = b
	for i in count:
		normals[i] = normals[i].normalized()
	rings = path + ".tones"
	read_tones(rings, count)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = corners
	for part in 2:
		var custom := PackedFloat32Array()
		custom.resize(count * 4)
		for n in 4:
			if part * 4 + n < moves.size():
				var move: PackedFloat32Array = moves[part * 4 + n]
				for i in count:
					custom[4 * i + n] = move[i]
		arrays[Mesh.ARRAY_CUSTOM0 + part] = custom
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	form = mesh.generate_triangle_mesh()
	bronze.shader = load("res://bronze.gdshader")
	bronze.set_shader_parameter("speckle", load("res://assets/cloud.jpg"))
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = bronze
	shown.layers = 2
	bell.add_child(shown)
	arm = -low * 0.55
	var high := maxf(1.15 - low, 1.7)
	frame.position = Vector3(0, high, -13)
	add_child(frame)
	frame.add_child(bell)
	var oak := StandardMaterial3D.new()
	oak.albedo_color = OAK
	# Its grain: a cloud drawn long along each beam.
	oak.albedo_texture = load("res://assets/cloud.jpg")
	oak.uv1_triplanar = true
	oak.uv1_scale = Vector3(5, 5, 0.35)
	oak.roughness = 0.85
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.09, 0.085, 0.08)
	iron.metallic = 0.7
	iron.roughness = 0.55
	var half := wide + 0.22
	beam(bell, Vector3(-half + 0.1, 0, 0), Vector3(half - 0.1, 0, 0), 0.2, oak)
	beam(bell, Vector3(-half - 0.14, 0, 0), Vector3(half + 0.14, 0, 0), 0.06, iron)
	for side: float in [-0.1, 0.1]:
		beam(bell, Vector3(side, 0.13, 0), Vector3(side, -0.16, 0), 0.035, iron)
	for side: float in [-1, 1]:
		for lean: float in [-1, 1]:
			beam(frame, Vector3(side * (half + 0.06), -0.02, lean * 0.02), Vector3(side * (half + 0.16), -high - 0.3, lean * (0.45 + wide * 0.6)), 0.15, oak)
		beam(frame, Vector3(side * (half + 0.12), -high + 0.5, -0.36 - wide * 0.5), Vector3(side * (half + 0.12), -high + 0.5, 0.36 + wide * 0.5), 0.11, oak)
	for lean: float in [-1, 1]:
		beam(frame, Vector3(-half - 0.14, -high + 0.22, lean * (0.42 + wide * 0.56)), Vector3(half + 0.14, -high + 0.22, lean * (0.42 + wide * 0.56)), 0.12, oak)
	hang_clapper(low, iron)
	# What opens upwards has no crown to hang by: a hoop of iron carries it.
	if long == 0:
		for side: float in [-1, 1]:
			beam(bell, Vector3(side * (wide + 0.03), 0, 0), Vector3(side * (wide + 0.03), low - 0.02, 0), 0.035, iron)
		beam(bell, Vector3(-wide - 0.03, low - 0.02, 0), Vector3(wide + 0.03, low - 0.02, 0), 0.035, iron)
	# What the bronze mirrors: the nave about it, once.
	var probe := ReflectionProbe.new()
	probe.size = Vector3(4, 5, 5)
	probe.position = Vector3(0, -0.3, 0)
	probe.max_distance = 80
	probe.cull_mask = 1
	probe.intensity = float(asked.get("mirror", 1.6))
	frame.add_child(probe)


func beam(to: Node3D, a: Vector3, b: Vector3, thick: float, of: Material) -> void:
	var wood := BoxMesh.new()
	wood.size = Vector3(thick, thick, a.distance_to(b))
	wood.material = of
	var shown := MeshInstance3D.new()
	shown.mesh = wood
	var way := (b - a).normalized()
	shown.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.8 else Vector3.RIGHT), (a + b) / 2)
	to.add_child(shown)


func read_tones(path: String, count: int) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return
	var many := file.get_32()
	if file.get_32() != count:
		return
	file.get_buffer(8)
	known = many
	var all := file.get_buffer(many * 16).to_float32_array()
	for n in mini(many, TONES):
		tones.append([all[4 * n], 6.9 / maxf(all[4 * n + 1], 0.05)])
		var raw := file.get_buffer(count * 2)
		var move := PackedFloat32Array()
		move.resize(count)
		for i in count:
			move[i] = raw.decode_s16(2 * i) / 32767.0
		moves.append(move)
	loud.resize(TONES)
	phase.resize(TONES)


# Where a line from a place first meets the bell. (TriangleMesh.intersect_ray finds nothing along an axis.)
func hits(from: Vector3, way: Vector3) -> Dictionary:
	return form.intersect_segment(from, from + way * 50)


# The clapper on a pin under the crown's inside, long enough to meet the lip, and where in a swing it meets it. A body with no hollow has none.
func hang_clapper(low: float, iron: Material) -> void:
	var crown := hits(Vector3(0.04, low - 0.5, 0.03), Vector3.UP)
	if asked.has("log"):
		print("CROWN ", crown, " low ", low)
	if not crown or crown.position.y - low < 0.2:
		return
	var pin: float = crown.position.y - 0.03
	long = pin - low - 0.05
	var ball := 0.045 + 0.05 * long
	clapper.position.y = pin
	for side in 2:
		var way := 1.0 if side else -1.0
		for step in range(2, 80):
			var at := Vector3(0, pin, 0) + Vector3(0, -cos(step * 0.015), way * sin(step * 0.015)) * long
			var wall := hits(at, Vector3(0, 0, way))
			if wall and absf(wall.position.z - at.z) < ball:
				reach[side] = step * 0.015
				meets[side] = corners[wall.face_index * 3]
				break
	beam(clapper, Vector3.ZERO, Vector3(0, -long - ball * 1.6, 0), 0.035, iron)
	var head := MeshInstance3D.new()
	head.mesh = SphereMesh.new()
	head.mesh.radius = ball
	head.mesh.height = ball * 2.3
	head.mesh.material = iron
	head.position.y = -long
	clapper.add_child(head)
	bell.add_child(clapper)


func strike(point: int, speed: float) -> void:
	tell("hit %d %.3f" % [point, speed])
	for n in moves.size():
		loud[n] = loud[n] * cos(phase[n]) + moves[n][point] * speed * 0.03 / (1 + n * 0.35)
		phase[n] = 0
	rung = 1
	splash = Vector3(frame.position.x, frame.position.z, 0.01)


# Bell and clapper, each a pendulum; the clapper's pin moves with the bell. In steps short enough for the blow.
func swings(delta: float) -> void:
	for step in 8:
		var by := delta / 8
		var push := 0.0
		if pulls > 0:
			pulls -= by
			# As a ringer pulls: along with the swing, until it goes high enough.
			push = signf(swing.y if absf(swing.y) > 0.01 else 1.0) * (1.6 if absf(swing.x) < 0.75 else 0.0)
		var faster := -9.8 / (arm * 1.25) * sin(swing.x) - swing.y * 0.06 + push
		swing.y += faster * by
		swing.x += swing.y * by
		if long == 0:
			continue
		var pin := -clapper.position.y
		clap.y += (-9.8 / long * sin(clap.x) - faster * pin / long * cos(clap.x - swing.x) - clap.y * 0.05) * by
		clap.x += clap.y * by
		var side := 1 if clap.x > swing.x else 0
		var limit: float = reach[side]
		var over := absf(clap.x - swing.x) - limit
		if limit > 0 and over > 0:
			var hit := (clap.y - swing.y) * (1.0 if side else -1.0)
			clap.x = swing.x + (limit if side else -limit)
			if hit > 0:
				clap.y = swing.y - (clap.y - swing.y) * 0.25
				if hit * long > 0.12:
					strike(meets[side], hit * long)
	bell.rotation.x = -swing.x
	clapper.rotation.x = -(clap.x - swing.x)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	warm += 1
	if warm <= 12:
		print("FRAME %d %.2f" % [warm, Time.get_unix_time_from_system()])
	if warm == 12:
		ready_by(1)
		if asked.has("shown"):
			FileAccess.open(asked.shown, FileAccess.WRITE)
		print("SHOWN %.2f" % Time.get_unix_time_from_system())
		ring()
	if night != dark:
		night = move_toward(night, dark, delta / 3)
		(fireflies.mesh as SphereMesh).radius = 0.014 * night
		(fireflies.mesh as SphereMesh).height = 0.028 * night
		chirps.volume_db = linear_to_db(0.05 * night)
		set_hour()
	if pulls <= 0 and asked.has("rings"):
		pulls = 1
	if warm == 90 and known < 64 and asked.has("solver"):
		solver = OS.create_process(asked.solver, [asked.bell + ".body", rings, "0.08", "64"])
	if solver and warm % 30 == 0 and not OS.is_process_running(solver):
		solver = 0
		tell("body " + rings)
	swings(delta)
	for n in tones.size():
		loud[n] *= exp(-delta * tones[n][1] * 0.5)
		phase[n] += delta * TAU * tones[n][0] / 160
	var now := PackedFloat32Array()
	now.resize(TONES)
	for n in tones.size():
		now[n] = loud[n] * cos(phase[n])
	bronze.set_shader_parameter("low", Vector4(now[0], now[1], now[2], now[3]))
	bronze.set_shader_parameter("high", Vector4(now[4], now[5], now[6], now[7]))
	rung *= exp(-delta * 0.35)
	splash.z += delta
	skin.set_shader_parameter("waders", PackedVector4Array([Vector4(splash.x, splash.y, 1.2 * rung, 0)]))
	var middle := frame.position + Vector3(0, -arm, 0)
	var back := Basis.from_euler(Vector3(look.y, look.x, 0)) * Vector3(0, 0, 1)
	var free := 0.8
	while free < away and height(middle.x + back.x * (free + 0.4), middle.z + back.z * (free + 0.4)) < 9:
		free += 0.1
	far = minf(free, far + delta * 2.5)
	var at := middle + back * far
	at.y = maxf(at.y, maxf(footing(at.x, at.z), 0.0) + 0.25)
	camera.position = at
	camera.look_at(middle)
	if says and at.distance_to(seen) > 0.05:
		seen = at
		tell("ear %.2f 0" % at.distance_to(middle))
	frames += 1
	spent += delta
	if Time.get_ticks_msec() - sized >= 100: # By the clock: a slow machine would wait seconds for a number of frames.
		sized = Time.get_ticks_msec()
		if FileAccess.file_exists("/tmp/page-size"):
			turned()
	if asked.has("picture") and warm in [60, 200, 330]:
		get_viewport().get_texture().get_image().save_png("%s-%d.png" % [asked.picture, warm])
		print("PICTURE %d swing %.2f clap %.2f reach %s" % [warm, swing.x, clap.x, reach])
		if warm == 330:
			get_tree().quit()


func turn(by: Vector2) -> void:
	look.x -= by.x
	look.y = clampf(look.y - by.y, -1.2, 0.75) # From below one looks into it.


func touch(at: Vector2) -> void:
	var back := bell.global_transform.affine_inverse()
	var from := back * camera.project_ray_origin(at)
	var met := hits(from, back.basis * camera.project_ray_normal(at))
	if met:
		strike(corners[met.face_index * 3], 1.2)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed = event.position
		elif event.position.distance_to(pressed) < 12:
			touch(event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn(event.relative * 0.004)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		away = clampf(far * pow(0.94 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.06, maxf(1, event.factor)), 0.9, 9.0)


# What has no clapper is struck from outside, where one stands.
func ring() -> void:
	pulls = 6 if long else 0.0
	if not long:
		touch(camera.unproject_position(bell.global_transform * Vector3(0, -arm, 0)))


func again() -> void:
	if solver:
		OS.kill(solver)
	tell("still")
	map()
	if asked.has("shown"):
		DirAccess.remove_absolute(asked.shown)
	if asked.has("turns"):
		FileAccess.open(asked.turns, FileAccess.WRITE).store_string("bench")
	await get_tree().create_timer(0.4).timeout
	OS.kill(OS.get_process_id())


# Which of the bell's points is where on the picture that stays while Blender starts, so that it rings meanwhile (bell-keep hits).
func map() -> void:
	var size := get_viewport().get_visible_rect().size
	var back := bell.global_transform.affine_inverse()
	var places := PackedStringArray(["48 27\n"])
	for row in 27:
		for column in 48:
			var at := size * Vector2((column + 0.5) / 48, (row + 0.5) / 27)
			var met := hits(back * camera.project_ray_origin(at), back.basis * camera.project_ray_normal(at))
			places.append(str(corners[met.face_index * 3]) if met else "-1")
	FileAccess.open("/tmp/bell.map", FileAccess.WRITE).store_string(" ".join(places))


func build_ways(paper: CanvasLayer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE if touched else Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 0 if touched else 16)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	paper.add_child(row)
	var letters := FontFile.new()
	letters.load_dynamic_font(asked.get("font", "/usr/share/fonts/IosevkaTerm-SemiBold.ttf"))
	for way in [["RING IT", ring], ["LET IT BE", func() -> void: tell("still"); loud.fill(0); swing *= 0.1; clap = swing; pulls = 0], ["SHAPE IT", again], ["NIGHT", turn_dark]]:
		var cell := Button.new()
		cell.text = way[0]
		cell.add_theme_font_override("font", letters)
		if touched:
			cell.custom_minimum_size = Vector2(96, 60)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.focus_mode = Control.FOCUS_NONE
		for state in ["normal", "hover", "pressed"]:
			cell.add_theme_stylebox_override(state, flat(Color("f2d45c") if state == "pressed" else Color(0.055, 0.055, 0.055, 0.85)))
		cell.add_theme_color_override("font_color", Color("ccc7b8"))
		cell.add_theme_color_override("font_hover_color", Color("f2d45c"))
		cell.add_theme_color_override("font_pressed_color", Color("0e0e0e"))
		cell.pressed.connect(way[1])
		lights = cell
		row.add_child(cell)
