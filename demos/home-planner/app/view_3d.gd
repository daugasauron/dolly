extends Control
## The plan in 3D. A drag moves what it starts on: a piece over the floor, a door or window along
## its wall, a wall sideways, or a wall's height from its top. On nothing a drag turns the view
## round, the right button or two fingers move it, the wheel or a pinch go in and out, and W, A, S, D
## (or the arrows) move, Q and E down and up, all eased. With the pen on, a drag draws on what it
## passes over. Keys come here while the pointer is over the view or it has the focus.

const Look := preload("res://look.gd")
const Plan := preload("res://plan.gd")
const Furniture := preload("res://furniture.gd")
const TOP := 0.3 # the share of a wall's height, from its top, that a drag raises or lowers
const WHEEL := 0.955 # the distance's share left by a line of the wheel (a mouse's notch is 3 or 4)
static var UNIT := BoxMesh.new()
static var CONE := unit_cone()

var main: Node
var container := SubViewportContainer.new()
var viewport := SubViewport.new()
var overlay := Control.new()
var camera := Camera3D.new()
var building := Node3D.new()

# The view: what it looks at, from which way and how far; the shown values ease to them.
var target := Vector3.ZERO
var yaw := 0.0
var pitch := deg_to_rad(52.0)
var distance := 12.0
var shown_target := Vector3.ZERO
var shown_yaw := 0.0
var shown_pitch := deg_to_rad(52.0)
var shown_distance := 12.0
var velocity := Vector3.ZERO

var pickables: Array = [] # {kind, element, transform, half}
var wall_pieces: Array = [] # [wall, MeshInstance3D]
var faint := {} # wall id -> whether it is seen through now, which the pointer then passes too
var held := {} # physical keycode -> whether it is down
var materials := {}
var meshes := {}
# The scene in parts, one an element: a part is made again only when its element changes, so a
# drag remakes the one piece it moves. key -> {signature, nodes, pickables, pieces}
var parts := {}
var making := {} # the part being made
var built_plan: RefCounted # the plan the parts were made for: another one remakes them all
var drag := {}
var fingers := {}
var pinched := 0.0
var hovered := {}
var stroke: Array = []
var dirty := true


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	viewport.own_world_3d = true
	# WebGPU has one sample or four.
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(draw_overlay)
	add_child(overlay)
	camera.fov = 42.0
	camera.near = 0.05
	camera.far = 400.0
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-58.0), deg_to_rad(-32.0), 0.0)
	sun.light_energy = 0.85
	# No shadows: their passes drew every piece again and held gpu@0 to 44 frames a second with a
	# whole flat in the plan (60 without).
	viewport.add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Look.GROUND
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c9c4bb")
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	viewport.add_child(building)
	# A see-through speck under the floor from the start: its shader is ready before the first
	# window or faint wall needs it.
	var speck := MeshInstance3D.new()
	speck.mesh = UNIT
	speck.material_override = material(Color(Look.GLASS, 0.35))
	speck.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.DOWN)
	viewport.add_child(speck)


## The whole plan in view, from the south and above.
func frame() -> void:
	var box: Rect2 = main.plan.bounds()
	var middle := box.get_center() / 100.0
	target = Vector3(middle.x, 0.0, middle.y)
	yaw = 0.0
	pitch = deg_to_rad(52.0)
	# Back until every corner of the plan's box, walls' tops too, is in the view.
	var aspect := maxf(size.x / maxf(size.y, 1.0), 0.3)
	var reach := tan(deg_to_rad(camera.fov / 2.0)) * 0.9
	var high: float = main.plan.default_height() / 100.0
	distance = 3.0
	while distance < 150.0:
		var eye := target + eye_offset(yaw, pitch, distance)
		var ahead := (target - eye).normalized()
		var right := ahead.cross(Vector3.UP).normalized()
		var up := right.cross(ahead)
		var inside := true
		for corner: Vector3 in [Vector3(box.position.x, 0, box.position.y), Vector3(box.end.x, 0, box.position.y),
				Vector3(box.position.x, 0, box.end.y), Vector3(box.end.x, 0, box.end.y)]:
			for lift: float in [0.0, high]:
				var to := corner / 100.0 + Vector3.UP * lift - eye
				var depth := to.dot(ahead)
				if depth <= 0.0 or absf(to.dot(up) / depth) > reach or absf(to.dot(right) / depth) > reach * aspect:
					inside = false
		if inside:
			break
		distance *= 1.05
	shown_target = target
	shown_yaw = yaw
	shown_pitch = pitch
	shown_distance = distance


# ---- Building ----

static func unit_cone() -> CylinderMesh:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 0
	return cone


func rebuild() -> void:
	dirty = true


## Materials, the unit box and the floors are made once each and shared: a rebuild while
## something is dragged then makes no new GPU resources.
## What is selected or under the pointer is tinted yellow, not lit: a light of its own would be
## another shader, compiled on its first use (a second's stall on gpu@0).
func material(colour: Color, glow := false) -> StandardMaterial3D:
	var key := "%s %s" % [colour.to_html(), glow]
	if materials.has(key):
		return materials[key]
	var made := StandardMaterial3D.new()
	made.albedo_color = Color(colour.lerp(Look.YELLOW, 0.55), colour.a) if glow else colour
	made.roughness = 0.85
	if colour.a < 1.0:
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	materials[key] = made
	return made


## A box of a size in metres, placed by a transform; pickable as an element of the plan. Every box
## is the one unit cube, scaled.
func box(size_m: Vector3, place: Transform3D, colour: Color, kind: String, element: Dictionary, glow := false) -> MeshInstance3D:
	if size_m.x <= 0.001 or size_m.y <= 0.001 or size_m.z <= 0.001:
		return null
	var instance := shape(UNIT, size_m, place, colour, glow)
	if kind != "":
		making["pickables"].append({"kind": kind, "element": element, "transform": place, "half": size_m / 2.0})
	return instance


## One of the shared unit meshes, scaled to a size in metres and placed.
func shape(mesh: Mesh, size_m: Vector3, place: Transform3D, colour: Color, glow := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material(colour, glow)
	instance.transform = Transform3D(place.basis * Basis.from_scale(size_m), place.origin)
	add(instance)
	return instance


func add(node: Node3D) -> void:
	building.add_child(node)
	making["nodes"].append(node)


## The walls between the eye and what it looks at, faint, so that the rooms behind them show.
func see_through() -> void:
	var eye := Vector2(camera.position.x, camera.position.z)
	var aim := Vector2(shown_target.x, shown_target.z)
	for piece: Array in wall_pieces:
		var wall: Dictionary = piece[0]
		var a := Plan.v2(wall.get("from")) / 100.0
		var b := Plan.v2(wall.get("to")) / 100.0
		var across := (b - a).orthogonal()
		var between := signf((eye - a).dot(across)) != signf((aim - a).dot(across)) and eye.distance_to(aim) > 0.3
		faint[wall.get("id")] = between
		var instance: MeshInstance3D = piece[1]
		var colour: Color = piece[2]
		var wanted := material(Color(colour, 0.18)) if between else material(colour, piece[3])
		if instance.material_override != wanted:
			instance.material_override = wanted


func lit(element: Dictionary) -> bool:
	var id := str(element.get("id", ""))
	return id != "" and (id == main.selected or id == str(hovered.get("element", {}).get("id", "")))


func build() -> void:
	dirty = false
	if built_plan != main.plan:
		built_plan = main.plan
		for key: String in parts.keys():
			drop_part(key)
	var seen := {}
	var rooms: Array = main.plan.list("rooms")
	for index in rooms.size():
		var room: Dictionary = rooms[index]
		make_part("room %d" % index, Plan.inline(room), floor_of.bind(room, index), seen)
	if rooms.is_empty():
		var box_cm: Rect2 = main.plan.bounds()
		make_part("floor", str(box_cm), func() -> void:
			box(Vector3(box_cm.size.x / 100.0, 0.02, box_cm.size.y / 100.0),
				Transform3D(Basis(), Vector3(box_cm.get_center().x / 100.0, -0.01, box_cm.get_center().y / 100.0)), Look.FLOORS[0], "", {}), seen)
	for wall: Dictionary in main.plan.list("walls"):
		var openings := openings_of(wall)
		var signature := "%s %s %s" % [Plan.inline(wall), Plan.inline(openings), [lit(wall)] + openings.map(lit)]
		make_part("wall " + str(wall.get("id")), signature, wall_of.bind(wall, openings), seen)
	for item: Dictionary in main.plan.list("items"):
		make_part("item " + str(item.get("id")), "%s %s" % [Plan.inline(item), lit(item)], item_of.bind(item), seen)
	for key: String in parts.keys():
		if not seen.has(key):
			drop_part(key)
	pickables.clear()
	wall_pieces.clear()
	for part: Dictionary in parts.values():
		pickables.append_array(part["pickables"])
		wall_pieces.append_array(part["pieces"])


func make_part(key: String, signature: String, make: Callable, seen: Dictionary) -> void:
	seen[key] = true
	if parts.has(key) and parts[key]["signature"] == signature:
		return
	drop_part(key)
	making = {"signature": signature, "nodes": [], "pickables": [], "pieces": []}
	make.call()
	parts[key] = making
	making = {}


func drop_part(key: String) -> void:
	if not parts.has(key):
		return
	for node: Node3D in parts[key]["nodes"]:
		node.queue_free()
	parts.erase(key)


func openings_of(wall: Dictionary) -> Array:
	var openings: Array = []
	for opening: Dictionary in main.plan.list("openings"):
		if opening.get("wall") == wall.get("id"):
			openings.append(opening)
	openings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Plan.number(a, "at", 0.0) < Plan.number(b, "at", 0.0))
	return openings


func floor_of(room: Dictionary, index: int) -> void:
	var points := PackedVector2Array()
	for point: Variant in room.get("points", []):
		points.append(Plan.v2(point) / 100.0)
	var key := "%s %d" % [points, index % 3]
	if not meshes.has(key):
		var triangles := Geometry2D.triangulate_polygon(points)
		if triangles.is_empty():
			return
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for corner in triangles:
			tool.add_vertex(Vector3(points[corner].x, 0.002 * (index % 3), points[corner].y))
		meshes[key] = tool.commit()
	var instance := MeshInstance3D.new()
	instance.mesh = meshes[key]
	var colour: Color = Look.FLOORS[index % Look.FLOORS.size()]
	instance.material_override = material(colour.lightened(0.18))
	(instance.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	add(instance)
	var middle := Vector2.ZERO
	for point in points:
		middle += point
	middle /= points.size()
	var label := Label3D.new()
	label.text = str(room.get("name", ""))
	label.font = main.font
	label.font_size = 40
	label.pixel_size = 0.004
	label.modulate = Color(Look.GROUND, 0.75)
	label.outline_size = 0
	label.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	label.position = Vector3(middle.x, 0.01, middle.y)
	add(label)


## Where along a wall, in 3D: its start, the way along it and the turn of a box laid along it.
func wall_frame(wall: Dictionary) -> Dictionary:
	var a := Plan.v2(wall.get("from")) / 100.0
	var b := Plan.v2(wall.get("to")) / 100.0
	var length := a.distance_to(b)
	var along := (b - a) / maxf(length, 0.0001)
	return {"start": Vector3(a.x, 0.0, a.y), "along": Vector3(along.x, 0.0, along.y), "length": length,
		"basis": Basis(Vector3.UP, atan2(-along.y, along.x)), "across": Vector3(-along.y, 0.0, along.x)}


func wall_of(wall: Dictionary, openings: Array) -> void:
	var frame_of := wall_frame(wall)
	var length: float = frame_of["length"]
	if length < 0.005:
		return
	var height := Plan.number(wall, "height", 240.0) / 100.0
	var thick := maxf(Plan.number(wall, "thickness", 10.0) / 100.0, 0.02)
	var chosen := lit(wall)
	var colour := Color("bdb5a6")
	var piece := func(from: float, to: float, bottom: float, top: float, kind: String, element: Dictionary, tint: Color) -> void:
		if to - from < 0.005 or top - bottom < 0.005:
			return
		var middle: Vector3 = frame_of["start"] + frame_of["along"] * (from + to) / 2.0 + Vector3.UP * (bottom + top) / 2.0
		var made := box(Vector3(to - from, top - bottom, thick), Transform3D(frame_of["basis"], middle), tint, kind, element, chosen and kind == "wall")
		if made != null:
			making["pieces"].append([wall, made, tint, chosen and kind == "wall"])
	var start := 0.0
	for opening: Dictionary in openings:
		var at := Plan.number(opening, "at", 0.0) / 100.0
		var half := Plan.number(opening, "width", 80.0) / 200.0
		var sill := Plan.number(opening, "sill", 0.0) / 100.0
		var top := minf(sill + Plan.number(opening, "height", 205.0) / 100.0, height)
		piece.call(start, at - half, 0.0, height, "wall", wall, colour)
		piece.call(at - half, at + half, 0.0, sill, "wall", wall, colour)
		piece.call(at - half, at + half, top, height, "wall", wall, colour)
		var bright := lit(opening)
		if opening.get("type") == "window":
			var middle: Vector3 = frame_of["start"] + frame_of["along"] * at + Vector3.UP * (sill + top) / 2.0
			box(Vector3(half * 2.0, top - sill, 0.02), Transform3D(frame_of["basis"], middle),
				Color(Look.YELLOW, 0.5) if bright else Color(Look.GLASS, 0.35), "opening", opening)
		else:
			# A door: a faint pane in the gap, pickable as the door, and its leaf open square to the
			# wall from its hinge, as the plan draws its swing.
			var middle: Vector3 = frame_of["start"] + frame_of["along"] * at + Vector3.UP * (sill + top) / 2.0
			box(Vector3(half * 2.0, top - sill, 0.01), Transform3D(frame_of["basis"], middle),
				Color(Look.YELLOW, 0.35) if bright else Color(0.55, 0.45, 0.32, 0.18), "opening", opening)
			if opening.get("type", "door") == "door":
				var swing: Vector3 = -frame_of["across"] * (1.0 if opening.get("side", "left") == "left" else -1.0)
				var hinge: Vector3 = frame_of["start"] + frame_of["along"] * (at - half)
				shape(UNIT, Vector3(half * 2.0, top - sill, 0.035), Transform3D(Basis(Vector3.UP, atan2(-swing.z, swing.x)),
					hinge + swing * half + Vector3.UP * (sill + top) / 2.0), Furniture.WHITE, bright)
		start = maxf(start, at + half)
	piece.call(start, length, 0.0, height, "wall", wall, colour)
	# The top, to raise or lower it: the whole wall's length.
	making["pickables"].append({"kind": "top", "element": wall,
		"transform": Transform3D(frame_of["basis"], frame_of["start"] + frame_of["along"] * length / 2.0 + Vector3.UP * height * (1.0 - TOP / 2.0)),
		"half": Vector3(length / 2.0, height * TOP / 2.0, thick / 2.0 + 0.01)})


func item_of(item: Dictionary) -> void:
	var size_cm: Array = item.get("size", [60, 60, 60])
	var size_m := Vector3(float(size_cm[0]), float(size_cm[2]) if size_cm.size() > 2 else 60.0, float(size_cm[1])) / 100.0
	var at := Plan.v2(item.get("at")) / 100.0
	var lift := Plan.number(item, "elevation", 0.0) / 100.0
	var turn := Basis(Vector3.UP, -deg_to_rad(Plan.number(item, "rotation", 0.0)))
	var origin := Vector3(at.x, lift, at.y)
	var chosen := lit(item)
	for part: Array in Furniture.parts(str(item.get("kind", "box")), size_m, Look.piece(str(item.get("name", "")))):
		var from: Vector3 = part[1]
		var to: Vector3 = part[2]
		shape(CONE if part[0] == "cone" else UNIT, (to - from).abs(), Transform3D(turn, origin + turn * ((from + to) / 2.0)), part[3], chosen)
	making["pickables"].append({"kind": "item", "element": item, "transform": Transform3D(turn, origin + Vector3.UP * size_m.y / 2.0), "half": size_m / 2.0})
	var label := Label3D.new()
	label.text = str(item.get("name", ""))
	label.font = main.font
	label.font_size = 44
	label.pixel_size = 0.0045
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Look.YELLOW if chosen else Look.TEXT
	label.outline_modulate = Look.GROUND
	label.outline_size = 8
	label.position = Vector3(at.x, lift + size_m.y + 0.12, at.y)
	add(label)


# ---- The view ----

func eye_offset(of_yaw: float, of_pitch: float, of_distance: float) -> Vector3:
	return Vector3(sin(of_yaw) * cos(of_pitch), sin(of_pitch), cos(of_yaw) * cos(of_pitch)) * of_distance


## A key this view takes: its own while it has the focus, and those main.gd passes it while the
## pointer is over it and no text field has the focus. A key let go always comes.
func key_event(event: InputEventKey) -> void:
	if not event.echo:
		held[event.physical_keycode] = event.pressed


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_EXIT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		held.clear()


func _process(delta: float) -> void:
	if dirty:
		build()
	var wish := Vector3.ZERO
	var key := func(keys: Array) -> float: return 1.0 if keys.any(func(one: Key) -> bool: return held.get(one, false)) else 0.0
	wish.z = key.call([KEY_S, KEY_DOWN]) - key.call([KEY_W, KEY_UP])
	wish.x = key.call([KEY_D, KEY_RIGHT]) - key.call([KEY_A, KEY_LEFT])
	wish.y = key.call([KEY_E, KEY_PAGEUP, KEY_SPACE]) - key.call([KEY_Q, KEY_PAGEDOWN, KEY_SHIFT])
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var speed := clampf(distance * 0.45, 1.0, 12.0)
	var wanted := (forward * -wish.z + right * wish.x + Vector3.UP * wish.y).limit_length(1.0) * speed
	velocity = velocity.lerp(wanted, 1.0 - exp(-delta * 7.0))
	if velocity.length() > 0.001:
		target += velocity * delta
		target.y = clampf(target.y, 0.0, 20.0)
	var ease := 1.0 - exp(-delta * 12.0)
	shown_target = shown_target.lerp(target, ease)
	shown_yaw = lerp_angle(shown_yaw, yaw, ease)
	shown_pitch = lerpf(shown_pitch, pitch, ease)
	shown_distance = lerpf(shown_distance, distance, 1.0 - exp(-delta * 9.0))
	camera.position = shown_target + eye_offset(shown_yaw, shown_pitch, shown_distance)
	camera.look_at(shown_target, Vector3.UP)
	see_through()
	overlay.queue_redraw()


## In and out: nearer than a metre and a half, it goes on into the plan.
func zoom_by(factor: float) -> void:
	var nearer := distance * factor
	if nearer < 1.5 and factor < 1.0:
		var ahead := (target - camera.position).normalized()
		target += Vector3(ahead.x, 0.0, ahead.z).normalized() * (distance - nearer) * 2.0
		target.y = clampf(target.y, 0.0, 20.0)
	distance = clampf(nearer, 1.5, 150.0)


func turn(by: Vector2) -> void:
	yaw -= by.x * 0.006
	pitch = clampf(pitch + by.y * 0.005, deg_to_rad(4.0), deg_to_rad(89.0))


func pan(by: Vector2) -> void:
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var per_pixel := distance * 1.1 / maxf(size.y, 1.0)
	target += (-right * by.x + forward * by.y) * per_pixel


# ---- Picking ----

func ray(point: Vector2) -> Array[Vector3]:
	var scale_by := Vector2(viewport.size) / size
	var at := point * scale_by
	return [camera.project_ray_origin(at), camera.project_ray_normal(at)]


## The nearest pickable a point of the view shows, with where the ray met it (in metres).
func pick(point: Vector2, kinds: Array) -> Dictionary:
	var rays := ray(point)
	var best := {}
	var nearest := INF
	for pickable: Dictionary in pickables:
		if not kinds.has(pickable["kind"]):
			continue
		var element: Dictionary = pickable["element"]
		if faint.get(element.get("id") if pickable["kind"] != "opening" else element.get("wall"), false):
			continue
		var place: Transform3D = pickable["transform"]
		var inverse := place.affine_inverse()
		var half: Vector3 = pickable["half"]
		var met: Variant = AABB(-half, half * 2.0).intersects_ray(inverse * rays[0], inverse.basis * rays[1])
		if met == null:
			continue
		var world: Vector3 = place * (met as Vector3)
		var far := world.distance_to(rays[0])
		# The top of a wall is chosen before the wall it is part of.
		if pickable["kind"] == "top":
			far -= 0.05
		if far < nearest:
			nearest = far
			best = pickable.duplicate()
			best["at"] = world
	return best


func floor_at(point: Vector2, height := 0.0) -> Vector3:
	var rays := ray(point)
	if absf(rays[1].y) < 0.0001:
		return Vector3.INF
	var along := (height - rays[0].y) / rays[1].y
	return rays[0] + rays[1] * along if along > 0.0 else Vector3.INF


## Where a ray meets the upright plane of a wall, for its height.
func wall_plane_at(point: Vector2, wall: Dictionary) -> Vector3:
	var frame_of := wall_frame(wall)
	var across: Vector3 = frame_of["across"]
	var rays := ray(point)
	var facing := rays[1].dot(across)
	if absf(facing) < 0.02:
		return Vector3.INF
	return rays[0] + rays[1] * ((frame_of["start"] as Vector3) - rays[0]).dot(across) / facing


## A point of the plan's surfaces under the pen, in centimetres: plan x, plan y, height.
func surface_point(point: Vector2) -> Array:
	var met := pick(point, ["wall", "item", "opening"])
	var at: Vector3 = met.get("at", floor_at(point))
	if at == Vector3.INF:
		return []
	return [snappedf(at.x * 100.0, 1.0), snappedf(at.z * 100.0, 1.0), snappedf(at.y * 100.0, 1.0)]


# ---- Input ----

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touched(event)
	elif event is InputEventScreenDrag:
		dragged(event)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom_by(pow(WHEEL, button.factor))
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_by(1.0 / pow(WHEEL, button.factor))
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					press(button.position, button.shift_pressed)
				else:
					release()
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if button.pressed:
					grab_focus()
					drag = {"kind": "pan", "last": button.position}
				else:
					drag = {}
		accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if drag.is_empty():
			hover(motion.position)
		else:
			move(motion.position, motion.relative)
	elif event is InputEventMagnifyGesture:
		zoom_by(1.0 / (event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		pan((event as InputEventPanGesture).delta * -8.0)
	elif event is InputEventKey:
		key_event(event)
		accept_event()


func touched(event: InputEventScreenTouch) -> void:
	if event.pressed:
		fingers[event.index] = event.position
		if fingers.size() == 1:
			press(event.position, false)
		else:
			if drag.get("kind") in ["item", "opening", "wall", "top"]:
				main.reload()
			drag = {}
			stroke = []
			pinched = 0.0
	else:
		fingers.erase(event.index)
		if fingers.is_empty():
			release()


func dragged(event: InputEventScreenDrag) -> void:
	if fingers.size() >= 2:
		var points: Array = fingers.values()
		var before: Vector2 = (points[0] + points[1]) / 2.0
		fingers[event.index] = event.position
		points = fingers.values()
		var middle: Vector2 = (points[0] + points[1]) / 2.0
		var apart: float = (points[0] as Vector2).distance_to(points[1])
		pan(middle - before)
		if pinched > 0.0 and apart > 1.0:
			zoom_by(pinched / apart)
		pinched = apart
	else:
		fingers[event.index] = event.position
		move(event.position, event.relative)


func hover(point: Vector2) -> void:
	var met := {} if main.pen else pick(point, ["top", "wall", "item", "opening"])
	var was: Dictionary = hovered.get("element", {})
	hovered = met
	if met.get("element", {}) != was:
		rebuild()
	mouse_default_cursor_shape = Control.CURSOR_CROSS if main.pen else {"": Control.CURSOR_ARROW, "top": Control.CURSOR_VSIZE,
		"wall": Control.CURSOR_MOVE, "item": Control.CURSOR_MOVE, "opening": Control.CURSOR_HSIZE}[met.get("kind", "")]


func press(point: Vector2, shift: bool) -> void:
	grab_focus()
	if main.pen:
		drag = {"kind": "pen", "last": point, "erase": mark_at(point)}
		var first := surface_point(point)
		stroke = [] if first.is_empty() else [first]
		return
	var met := {} if shift else pick(point, ["top", "wall", "item", "opening"])
	if met.is_empty():
		drag = {"kind": "pan" if shift else "turn", "last": point}
		return
	var element: Dictionary = met["element"]
	main.select(str(element.get("id", "")))
	drag = met
	drag["last"] = point
	match met["kind"]:
		"item":
			drag["was"] = Plan.v2(element.get("at"))
			drag["from"] = floor_at(point, (met["at"] as Vector3).y)
		"top":
			drag["was"] = Plan.number(element, "height", 240.0)
		"wall":
			drag["was"] = [Plan.v2(element.get("from")), Plan.v2(element.get("to"))]
			drag["from"] = floor_at(point, (met["at"] as Vector3).y)
			drag["joined"] = main.plan_view.joined(element)


func move(point: Vector2, relative: Vector2) -> void:
	match drag.get("kind", ""):
		"turn":
			turn(relative)
		"pan":
			pan(relative)
		"pen":
			if point.distance_to(drag["last"]) > 3.0:
				var here := surface_point(point)
				if not here.is_empty():
					stroke.append(here)
				drag["last"] = point
				drag["erase"] = {}
		"item":
			var now := floor_at(point, (drag["at"] as Vector3).y)
			if now != Vector3.INF and drag["from"] != Vector3.INF:
				var by: Vector3 = (now - drag["from"]) * 100.0
				drag["element"]["at"] = Plan.pair(drag["was"] + Vector2(by.x, by.z))
				main.edited(false)
		"top":
			var met := wall_plane_at(point, drag["element"])
			var grabbed: Vector3 = drag["at"]
			var height: float = drag["was"]
			if met != Vector3.INF:
				height = drag["was"] + (met.y - grabbed.y) * 100.0
			else:
				drag["was"] -= relative.y * distance * 0.2
				height = drag["was"]
			drag["element"]["height"] = clampf(snappedf(height, 1.0), 10.0, 800.0)
			main.edited(false)
		"wall":
			var now := floor_at(point, (drag["at"] as Vector3).y)
			if now != Vector3.INF and drag["from"] != Vector3.INF:
				var ends: Array = drag["was"]
				var across: Vector2 = ((ends[1] as Vector2) - ends[0]).normalized().orthogonal()
				var shift := Vector2(now.x - drag["from"].x, now.z - drag["from"].z) * 100.0
				var by := across * shift.dot(across)
				drag["element"]["from"] = Plan.pair(ends[0] + by)
				drag["element"]["to"] = Plan.pair(ends[1] + by)
				for end: Array in drag["joined"]:
					end[0][end[1]] = Plan.pair(end[2] + by)
				main.edited(false)
		"opening":
			var met := wall_plane_at(point, main.plan.wall_of(drag["element"]))
			if met != Vector3.INF:
				main.plan_view.slide(drag["element"], Vector2(met.x, met.z) * 100.0)
				main.edited(false)


func release() -> void:
	match drag.get("kind", ""):
		"pen":
			if stroke.size() > 1:
				main.plan.add("marks", {"view": "3d", "points": stroke})
				main.edited(true)
			elif not (drag["erase"] as Dictionary).is_empty():
				main.plan.remove(drag["erase"])
				main.edited(true)
			stroke = []
		"item", "top", "wall", "opening":
			main.edited(true)
	drag = {}


# ---- What is drawn over the view ----

## The mark of the 3D view drawn under a point of it, for the pen's tap to take away.
func mark_at(point: Vector2) -> Dictionary:
	for mark: Dictionary in main.plan.list("marks"):
		if mark.get("view") != "3d":
			continue
		var points: Array = mark.get("points", [])
		for index in points.size() - 1:
			var here := to_view(points[index])
			var there := to_view(points[index + 1])
			if here != Vector2.INF and there != Vector2.INF and Geometry2D.get_closest_point_to_segment(point, here, there).distance_to(point) < 10.0:
				return mark
	return {}


func to_view(point: Array) -> Vector2:
	var at := Vector3(float(point[0]), float(point[2]), float(point[1])) / 100.0
	if camera.is_position_behind(at):
		return Vector2.INF
	return camera.unproject_position(at) * size / Vector2(viewport.size)


func draw_overlay() -> void:
	for mark: Dictionary in main.plan.list("marks"):
		if mark.get("view") == "3d":
			draw_mark(mark.get("points", []))
	draw_mark(stroke)
	var top: Dictionary = drag if drag.get("kind") == "top" else hovered if hovered.get("kind") == "top" else {}
	if not top.is_empty():
		var wall: Dictionary = top["element"]
		var height := Plan.number(wall, "height", 240.0)
		var from := Plan.v2(wall.get("from"))
		var to := Plan.v2(wall.get("to"))
		var a := to_view([from.x, from.y, height])
		var b := to_view([to.x, to.y, height])
		if a != Vector2.INF and b != Vector2.INF:
			overlay.draw_line(a, b, Look.YELLOW, 3.0, true)
			var middle := (a + b) / 2.0
			overlay.draw_string(main.font, middle + Vector2(-60, -10), "%d cm high" % roundi(height), HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Look.YELLOW)
	if main.hint3d != "":
		overlay.draw_string(main.font, Vector2(14, size.y - 14), main.hint3d, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, 13, Look.GREY)


func draw_mark(points: Array) -> void:
	var line := PackedVector2Array()
	for point: Variant in points:
		var at := to_view(point)
		if at == Vector2.INF:
			if line.size() > 1:
				overlay.draw_polyline(line, Look.PEN, 3.0, true)
			line = PackedVector2Array()
			continue
		line.append(at)
	if line.size() > 1:
		overlay.draw_polyline(line, Look.PEN, 3.0, true)
