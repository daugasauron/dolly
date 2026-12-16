extends Control
## The plan in 3D. A drag moves what it starts on: a piece over the floor, a door or window along
## its wall, a wall sideways, or a wall's height from its top. On nothing a drag turns the view
## round, the right button or two fingers move it, the wheel or a pinch go in and out, and W, A, S, D
## (or the arrows) move, Q and E down and up, all eased. With the pen on, a drag draws on what it
## passes over. Keys come here while the pointer is over the view or it has the focus.

const Look := preload("res://look.gd")
const Plan := preload("res://plan.gd")
const Furniture := preload("res://furniture.gd")
const WHEEL := 0.97 # the distance's share a line of the wheel leaves: a notch (3 or 3.8 lines) about 0.9
const EYE_LOW := 0.3 # the eye's lowest, over the floor (m)
const EYE_HIGH := 30.0 # and highest, far over the walls
const CUT := 0.15 # how high a wall between the eye and the room stands, cut (m), as renders cut it
const CUT_FACE := Color("6e2f2a") # the cut's face, dark red as a plan's section
static var UNIT := BoxMesh.new()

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
# Overhead pieces (a beam, a pendant: their bottom 180 cm up or more), by part key: the height of
# their bottom (m). They show only while the eye is under them, as a cut-away from above.
var overhead := {}

var pickables: Array = [] # {kind, element, transform, half}
var wall_pieces: Array = [] # [wall, MeshInstance3D, its material, its faint material]
var faint := {} # wall id -> whether it is seen through now, which the pointer then passes too
var hung := {} # an item's part key -> the wall it hangs on (a thin piece at a wall's face)
var cut_hidden := {} # an item's part key -> whether it is gone with its wall, cut
var held := {} # physical keycode -> whether it is down
var materials := {}
var meshes := {}
var shapes := {} # a mesh's id -> its triangles as a collision shape: a piece's surfaces to the pointer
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
var pointer := Vector2.INF # where the eraser is, drawn as a square
var height_told := 0.0 # how long the eye's height shows yet, after Q or E
var dirty := true
var built := 0 # builds so far
var last_seen := [] # what the overlay and the faint walls were last made for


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
	# Specks under the floor from the start, one of each kind of mesh and material: their shaders
	# are ready before the first window, faint wall or selected piece needs one.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_box(tool, Vector3.ZERO, Vector3.ONE * 0.001, Transform3D.IDENTITY, Color.WHITE)
	var made := tool.commit()
	for pair: Array in [[UNIT, material(Color(Look.GLASS, 0.35))], [made, coloured(false)], [made, material(Color(Look.GROUND, 0.18))],
			[made, material(Look.GROUND)]]:
		var speck := MeshInstance3D.new()
		speck.mesh = pair[0]
		speck.material_override = pair[1]
		speck.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.DOWN)
		viewport.add_child(speck)
		get_tree().create_timer(3.0).timeout.connect(speck.hide)
	var name_speck := name_label("Ag", Look.YELLOW, Vector3.DOWN)
	name_speck.pixel_size = 0.00001
	viewport.add_child(name_speck)
	get_tree().create_timer(3.0).timeout.connect(name_speck.hide)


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


## The whole plan in view again, the eye easing there from where it is.
func reframe() -> void:
	var was := [shown_target, shown_yaw, shown_pitch, shown_distance]
	frame()
	shown_target = was[0]
	shown_yaw = was[1]
	shown_pitch = was[2]
	shown_distance = was[3]


# ---- Building ----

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


## A tile as a floor wears it: by the floor's own coordinates (its size and turn in them), not laid
## round every side as on walls.
func floor_tile(tile: Material) -> Material:
	var key := "floor %s" % tile.get_instance_id()
	if not materials.has(key):
		var made := tile.duplicate() as StandardMaterial3D
		made.uv1_triplanar = false
		made.uv1_world_triplanar = false
		made.uv1_scale = Vector3.ONE
		materials[key] = made
	return materials[key]


## The face of a wall's cut, flat and unlit, the same everywhere, as a plan's section is drawn.
func cut_face() -> StandardMaterial3D:
	if not materials.has("cut"):
		var made := StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.albedo_color = CUT_FACE
		materials["cut"] = made
	return materials["cut"]


## A material seen through: the walls between the eye and what it looks at.
func faint_of(shown: Material) -> Material:
	var key := "faint %s" % shown.get_instance_id()
	if not materials.has(key):
		var made := shown.duplicate() as StandardMaterial3D
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.albedo_color = Color(made.albedo_color, 0.1)
		materials[key] = made
	return materials[key]


## The material of the pieces of furniture, each one mesh whose parts carry their colours.
func coloured(glow: bool) -> StandardMaterial3D:
	var key := "pieces %s" % glow
	if not materials.has(key):
		var made := StandardMaterial3D.new()
		made.vertex_color_use_as_albedo = true
		made.albedo_color = Color(1.0, 0.93, 0.62) if glow else Color.WHITE
		made.roughness = 0.85
		materials[key] = made
	return materials[key]


## A box between two corners, its faces wound clockwise as Godot's front faces are.
static func add_box(tool: SurfaceTool, from: Vector3, to: Vector3, place: Transform3D, colour: Color) -> void:
	var middle := (from + to) / 2.0
	var half := (to - from).abs() / 2.0
	tool.set_color(colour)
	# Each face: its normal and two axes along it whose cross product is the normal.
	for face: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
			[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
			[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]:
		var centre: Vector3 = middle + face[0] * half
		var u: Vector3 = face[1] * half
		var v: Vector3 = face[2] * half
		var corners := [centre - u - v, centre - u + v, centre + u + v, centre + u - v]
		tool.set_normal((place.basis * face[0]).normalized())
		for index: int in [0, 1, 2, 0, 2, 3]:
			tool.add_vertex(place * corners[index])


## A cone of eight sides standing in a box between two corners.
static func add_cone(tool: SurfaceTool, from: Vector3, to: Vector3, colour: Color) -> void:
	var middle := (from + to) / 2.0
	var radius := absf(to.x - from.x) / 2.0
	var top := Vector3(middle.x, maxf(from.y, to.y), middle.z)
	var bottom := minf(from.y, to.y)
	var slope := radius / maxf(top.y - bottom, 0.001)
	tool.set_color(colour)
	for side in 8:
		var a := side / 8.0 * TAU
		var b := (side + 1) / 8.0 * TAU
		var m := (a + b) / 2.0
		tool.set_normal(Vector3(cos(m), slope, -sin(m)).normalized())
		tool.add_vertex(Vector3(middle.x + cos(a) * radius, bottom, middle.z - sin(a) * radius))
		tool.add_vertex(top)
		tool.add_vertex(Vector3(middle.x + cos(b) * radius, bottom, middle.z - sin(b) * radius))


## The unit cube, scaled to a size in metres and placed.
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


## The walls between the eye and what it looks at, the eye over them, shown cut, 15 cm of them
## standing with the cut's face dark and the rest a faint ghost, so that the rooms behind them show;
## their doors, windows and what hangs on them too.
func see_through() -> void:
	var eye := Vector2(camera.position.x, camera.position.z)
	var aim := Vector2(shown_target.x, shown_target.z)
	for piece: Array in wall_pieces:
		var wall: Dictionary = piece[0]
		var a := Plan.v2(wall.get("from")) / 100.0
		var b := Plan.v2(wall.get("to")) / 100.0
		var across := (b - a).orthogonal()
		# From over the wall only: from outside under its top it stands whole, the house's outside.
		var over := camera.position.y >= Plan.number(wall, "height", 240.0) / 100.0
		var between := over and signf((eye - a).dot(across)) != signf((aim - a).dot(across)) and eye.distance_to(aim) > 0.3
		faint[wall.get("id")] = between
		var instance: MeshInstance3D = piece[1]
		if piece[2] == null:
			# The wall cut low, its cut's face dark; what is mounted in it (a door, a frame, glass)
			# gone with it.
			instance.visible = between != (piece.size() > 4)
			continue
		var wanted: Material = piece[3] if between else piece[2]
		if instance.material_override != wanted:
			instance.material_override = wanted
	# What hangs on a cut wall (a curtain, a shutter, a mirror) goes with it.
	for part_key: String in hung:
		var gone: bool = faint.get(hung[part_key], false)
		cut_hidden[part_key] = gone
		if not overhead.has(part_key):
			for node: Node3D in parts.get(part_key, {}).get("nodes", []):
				node.visible = not gone


func lit(element: Dictionary) -> bool:
	var id := str(element.get("id", ""))
	return id != "" and (main.lit(id) or id == str(hovered.get("element", {}).get("id", "")))


func build() -> void:
	dirty = false
	built += 1
	if built_plan != main.plan:
		built_plan = main.plan
		for key: String in parts.keys():
			drop_part(key)
	var seen := {}
	var rooms: Array = main.plan.list("rooms")
	if not rooms.is_empty():
		var floors_here := rooms.map(func(room: Dictionary) -> bool: return main.models.tile(str(room.get("floor", ""))) != null)
		make_part("floors", Plan.inline(rooms) + str(floors_here), floors_of.bind(rooms), seen)
	else:
		var box_cm: Rect2 = main.plan.bounds()
		make_part("floor", str(box_cm), func() -> void:
			shape(UNIT, Vector3(box_cm.size.x / 100.0, 0.02, box_cm.size.y / 100.0),
				Transform3D(Basis(), Vector3(box_cm.get_center().x / 100.0, -0.01, box_cm.get_center().y / 100.0)), Look.FLOORS[0]), seen)
	for wall: Dictionary in main.plan.list("walls"):
		var openings := openings_of(wall)
		# Its faces may wear the rooms' walls: a change to a room's, or a tile come, makes it again.
		var finishes: Array = [wall.get("finish", "")] + (wall.get("bands", []) as Array).map(func(band: Dictionary) -> Variant: return band.get("finish", ""))
		for room: Dictionary in main.plan.list("rooms"):
			finishes += [room.get("walls", "")] + (room.get("wall_bands", []) as Array).map(func(band: Dictionary) -> Variant: return band.get("finish", ""))
		var tiles_here := finishes.map(func(id: Variant) -> bool: return main.models.tile(str(id)) != null)
		var signature := "%s %s %s %s %s" % [Plan.inline(wall), Plan.inline(openings), [lit(wall)] + openings.map(lit), finishes, tiles_here]
		make_part("wall " + str(wall.get("id")), signature, wall_of.bind(wall, openings), seen)
	overhead.clear()
	hung.clear()
	for item: Dictionary in main.plan.list("items"):
		var on := hung_on(item)
		if on != "":
			hung["item " + str(item.get("id"))] = on
		if Plan.number(item, "elevation", 0.0) >= 180.0:
			overhead["item " + str(item.get("id"))] = Plan.number(item, "elevation", 0.0) / 100.0
		var model_here: bool = item.has("model") and main.models.loaded.has(main.models.key(str(item.get("model")), item.get("size", [60, 60, 60])))
		var finish_here: bool = main.models.tile(str(item.get("finish", ""))) != null
		make_part("item " + str(item.get("id")), "%s %s %s %s" % [Plan.inline(item), lit(item), model_here, finish_here], item_of.bind(item), seen)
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


## Each room's floor: its tile, where it names one and the tile is here; else its colour.
func floors_of(rooms: Array) -> void:
	for index in rooms.size():
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		var points := PackedVector2Array()
		for point: Variant in rooms[index].get("points", []):
			points.append(Plan.v2(point) / 100.0)
		var triangles := Geometry2D.triangulate_polygon(points)
		var colour: Color = Look.FLOORS[index % Look.FLOORS.size()]
		tool.set_color(colour.lightened(0.18))
		# The tile laid as renders lay it, at its real size from the plan's corner, turned by the
		# room's "floor_turn" (degrees: planks the other way).
		var tile: Material = main.models.tile(str(rooms[index].get("floor", "")))
		var across := 100.0 / maxf(float((main.models.entry(str(rooms[index].get("floor", ""))).get("size", [100]) as Array)[0]), 1.0)
		var turned := -deg_to_rad(Plan.number(rooms[index], "floor_turn", 0.0))
		for corner in range(0, triangles.size(), 3):
			var a := points[triangles[corner]]
			var b := points[triangles[corner + 1]]
			var c := points[triangles[corner + 2]]
			# Clockwise seen from above, y down the plan: a positive cross product.
			if (b - a).cross(c - a) < 0.0:
				var swap := b
				b = c
				c = swap
			for at: Vector2 in [a, b, c]:
				tool.set_uv(Vector2(at.x, -at.y).rotated(turned) * across)
				tool.add_vertex(Vector3(at.x, 0.002 * (index % 3), at.y))
		var instance := MeshInstance3D.new()
		instance.mesh = tool.commit()
		instance.material_override = floor_tile(tile) if tile != null else coloured(false)
		add(instance)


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
	# The wall's solid pieces, around its doors and windows, one mesh for each tile they wear. Each
	# face is dressed in a finish and bands (from a height to a height) over it: the wall's own
	# where it has them, else those of the room it looks into ("walls", "wall_bands"); a wall whose
	# faces differ is two halves, one each. Each piece is pickable.
	var own := str(wall.get("finish", "")) != "" or not (wall.get("bands", []) as Array).is_empty()
	var dressing := func(at: float, side: float) -> Array:
		# A face looking out of the house (into no room) is plain, the wall's own finish or not.
		var point: Vector3 = frame_of["start"] + frame_of["along"] * at + frame_of["across"] * side * (thick / 2.0 + 0.05)
		var room: Dictionary = main.plan.room_at(Vector2(point.x, point.z) * 100.0)
		var owner: Dictionary = (wall if not room.is_empty() else {}) if own else room
		return [str(owner.get("finish" if own else "walls", "")), (owner.get("bands" if own else "wall_bands", []) as Array).map(func(band: Dictionary) -> Array:
			return [Plan.number(band, "from", 0.0) / 100.0, Plan.number(band, "to", 0.0) / 100.0, str(band.get("finish", ""))])]
	# The stretches of a piece along which its faces look into the same rooms: one long wall behind a
	# kitchen and a toilet is dressed as each (sampled every 5 cm, each change found to the cm).
	var faces_at := func(at: float) -> Array:
		return [dressing.call(at, 1.0), dressing.call(at, -1.0)]
	var runs := func(from: float, to: float) -> Array:
		var found := []
		var cut := from
		var last: Array = faces_at.call(from + 0.005)
		var at := from + 0.05
		while at < to - 0.005:
			if faces_at.call(at) != last:
				var low := at - 0.05
				var high := at
				while high - low > 0.01:
					var mid := (low + high) / 2.0
					if faces_at.call(mid) == last:
						low = mid
					else:
						high = mid
				found.append([cut, high])
				cut = high
				last = faces_at.call(at)
			at += 0.05
		found.append([cut, to])
		return found
	var tools := {}
	# Its cut: the pieces that stand on the floor, 15 cm of them and the cut's face, shown while the
	# wall is between the eye and what it looks at (see_through).
	var stub_tool := SurfaceTool.new()
	stub_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cut_tool := SurfaceTool.new()
	cut_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stubbed := [0]
	var stub := func(from: float, to: float, top: float) -> void:
		var low := minf(top, CUT)
		var place := Transform3D(frame_of["basis"], frame_of["start"])
		add_box(stub_tool, Vector3(from, 0.0, -thick / 2.0), Vector3(to, low, thick / 2.0), place, colour)
		add_box(cut_tool, Vector3(from, low, -thick / 2.0), Vector3(to, low + 0.012, thick / 2.0), place, CUT_FACE)
		stubbed[0] += 1
	var lay := func(from: float, to: float, bottom: float, top: float) -> void:
		var faces: Array = faces_at.call((from + to) / 2.0)
		for side: Array in ([[0.0, faces[0]]] if faces[0] == faces[1] else [[1.0, faces[0]], [-1.0, faces[1]]]):
			var bands: Array = side[1][1]
			var cuts := [bottom, top]
			for band: Array in bands:
				for edge: float in [band[0], band[1]]:
					if edge > bottom and edge < top and not cuts.has(edge):
						cuts.append(edge)
			cuts.sort()
			for index in cuts.size() - 1:
				var low: float = cuts[index]
				var high: float = cuts[index + 1]
				var finish: String = side[1][0]
				for band: Array in bands:
					if band[0] <= low and high <= band[1]:
						finish = band[2]
				if not tools.has(finish):
					tools[finish] = SurfaceTool.new()
					tools[finish].begin(Mesh.PRIMITIVE_TRIANGLES)
				var middle: Vector3 = frame_of["start"] + frame_of["along"] * (from + to) / 2.0 + Vector3.UP * (low + high) / 2.0 + frame_of["across"] * float(side[0]) * thick / 4.0
				var size_m := Vector3(to - from, high - low, thick / 2.0 if side[0] != 0.0 else thick)
				var place := Transform3D(frame_of["basis"], middle)
				add_box(tools[finish], -size_m / 2.0, size_m / 2.0, place, colour)
				making["pickables"].append({"kind": "wall", "element": wall, "transform": place, "half": size_m / 2.0})
	var piece := func(from: float, to: float, bottom: float, top: float) -> void:
		if to - from < 0.005 or top - bottom < 0.005:
			return
		for run: Array in runs.call(from, to):
			lay.call(run[0], run[1], bottom, top)
		if bottom < 0.005:
			stub.call(from, to, top)
	var start := 0.0
	for opening: Dictionary in openings:
		var at := Plan.number(opening, "at", 0.0) / 100.0
		var half := Plan.number(opening, "width", 80.0) / 200.0
		var sill := Plan.number(opening, "sill", 0.0) / 100.0
		var top := minf(sill + Plan.number(opening, "height", 205.0) / 100.0, height)
		piece.call(start, at - half, 0.0, height)
		piece.call(at - half, at + half, 0.0, sill)
		piece.call(at - half, at + half, top, height)
		var bright := lit(opening)
		var gap := Vector3(half * 2.0, top - sill, 0.02)
		var middle := Transform3D(frame_of["basis"], frame_of["start"] + frame_of["along"] * at + Vector3.UP * (sill + top) / 2.0)
		# The gap is pickable as the opening; a window's glass shows in it, and any opening's while
		# it is selected or under the pointer.
		making["pickables"].append({"kind": "opening", "element": opening, "transform": middle, "half": gap / 2.0})
		if opening.get("type") == "window" or bright:
			var pane := shape(UNIT, gap, middle, Color(Look.YELLOW, 0.5) if bright else Color(Look.GLASS, 0.35))
			making["pieces"].append([wall, pane, null, null, "mounted"])
		# A door's leaf as the plan has it ("open": true unless false, or degrees): open, square to the
		# wall from its hinge (or as far as its degrees), to the side the plan draws its swing; shut,
		# in its opening. A sliding one
		# ("sliding") in front of the wall, in its opening or slid beside it; a folding one
		# ("folding") in leaves about 45 cm wide, folded in a zigzag against its side when open.
		# Panelled and handled as in renders, architraves round it on both faces of the wall.
		if opening.get("type", "door") == "door":
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var angle := Plan.opened(opening)
			var open := angle > 0.0
			var count := int(Plan.number(opening, "panels", 0.0))
			# Hung at the opening's start, or at its end ("hinge": "end"), the leaf reaching back.
			var reach: Vector3 = frame_of["along"] * (-1.0 if opening.get("hinge", "") == "end" else 1.0)
			var knob: bool = opening.get("handle", "") == "knob"
			if opening.get("sliding", false) and int(Plan.number(opening, "leaves", 1.0)) > 1:
				# Each leaf on its own track across the wall, where it stands; each its own target.
				var places := Plan.leaf_places(opening)
				var each := half * 2.0 / places.size()
				for index in places.size():
					var track: Vector3 = frame_of["across"] * (index - (places.size() - 1) / 2.0) * 0.045
					door_leaf(tool, frame_of["start"] + frame_of["along"] * (at - half + each * float(places[index])) + track, frame_of["along"], each, sill, top, count, false, false, opening, index)
			elif opening.get("sliding", false):
				var aside: float = half * 2.0 if open else 0.0
				var front: Vector3 = frame_of["across"] * (thick / 2.0 + 0.03)
				door_leaf(tool, frame_of["start"] + frame_of["along"] * (at - half - aside) + front, frame_of["along"], half * 2.0, sill, top, count, true, knob, opening)
			elif opening.get("folding", false):
				var side := 1.0 if opening.get("side", "left") == "left" else -1.0
				var leaves := maxi(2, roundi(half * 2.0 / 0.45))
				var each := half * 2.0 / leaves
				var swing := deg_to_rad(60.0) if open else 0.0
				var hinge: Vector3 = frame_of["start"] + frame_of["along"] * at - reach * half
				for index in leaves:
					var fold := swing if index % 2 == 0 else -swing
					var way: Vector3 = reach * cos(fold) - (frame_of["across"] as Vector3) * side * sin(fold)
					door_leaf(tool, hinge, way, each, sill, top, maxi(1, count / 2) if count > 0 else 0, index == leaves - 1, knob, opening)
					hinge += way * each
			else:
				var swing: Vector3 = -frame_of["across"] * (1.0 if opening.get("side", "left") == "left" else -1.0)
				var hinge: Vector3 = frame_of["start"] + frame_of["along"] * at - reach * half
				door_leaf(tool, hinge, reach * cos(angle) + swing * sin(angle), half * 2.0, sill, top, count, true, knob, opening)
			# Architraves round the opening, 7 cm wide, on both faces of the wall.
			for face: float in [1.0, -1.0]:
				var off: Vector3 = frame_of["across"] * face * (thick / 2.0 + 0.008)
				var place := Transform3D(frame_of["basis"], frame_of["start"] + off)
				for along: float in [at - half - 0.07, at + half]:
					add_box(tool, Vector3(along, sill, -0.008), Vector3(along + 0.07, top, 0.008), place, Furniture.WHITE)
				add_box(tool, Vector3(at - half - 0.07, top, -0.008), Vector3(at + half + 0.07, top + 0.07, 0.008), place, Furniture.WHITE)
			var door := MeshInstance3D.new()
			door.mesh = tool.commit()
			door.material_override = coloured(bright)
			add(door)
			making["pieces"].append([wall, door, null, null, "mounted"])
		elif opening.get("type") == "opening" and str(opening.get("finish", "")) != "":
			# A doorway with a "finish" framed in it, its architraves on both faces of the wall.
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for face: float in [1.0, -1.0]:
				var place := Transform3D(frame_of["basis"], frame_of["start"] + frame_of["across"] * face * (thick / 2.0 + 0.008))
				for along: float in [at - half - 0.07, at + half]:
					add_box(tool, Vector3(along, sill, -0.008), Vector3(along + 0.07, top, 0.008), place, Furniture.WHITE)
				add_box(tool, Vector3(at - half - 0.07, top, -0.008), Vector3(at + half + 0.07, top + 0.07, 0.008), place, Furniture.WHITE)
			var frame := MeshInstance3D.new()
			frame.mesh = tool.commit()
			var tile: Material = main.models.tile(str(opening["finish"]))
			frame.material_override = tile if tile != null and not bright else coloured(bright)
			add(frame)
			making["pieces"].append([wall, frame, null, null, "mounted"])
		if Plan.number(opening, "arch", 0.0) > 0.0:
			arch_of(wall, frame_of, at, half, top, thick, Plan.number(opening, "arch", 0.0) / 100.0)
		start = maxf(start, at + half)
	piece.call(start, length, 0.0, height)
	for finish: String in tools:
		var tile: Material = main.models.tile(finish)
		var shown: Material = material(colour, chosen) if chosen or tile == null else tile
		var instance := MeshInstance3D.new()
		instance.mesh = tools[finish].commit()
		instance.material_override = shown
		add(instance)
		making["pieces"].append([wall, instance, shown, faint_of(shown)])
	if stubbed[0] > 0:
		for made: Array in [[stub_tool, coloured(false)], [cut_tool, cut_face()]]:
			var cut := MeshInstance3D.new()
			cut.mesh = (made[0] as SurfaceTool).commit()
			cut.material_override = made[1]
			cut.visible = false
			add(cut)
			making["pieces"].append([wall, cut, null, null])


## An arched head over an opening ("arch": its rise), as renders lay it: voussoirs of the wall's
## finish (brick) along a segmental arch over the architraves' corners, on both faces of the wall.
func arch_of(wall: Dictionary, frame_of: Dictionary, at: float, half: float, top: float, thick: float, rise: float) -> void:
	var span := half * 2.0 + 0.14
	rise = clampf(rise, 0.02, span / 2.0)
	var radius := (span * span / 4.0 + rise * rise) / (2.0 * rise)
	var centre := top + 0.07 + rise - radius
	var sweep := 2.0 * asin(span / 2.0 / radius)
	var count := maxi(5, roundi((radius + 0.11) * sweep / 0.075))
	var wide := (radius + 0.11) * sweep / count - 0.01
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [1.0, -1.0]:
		for index in count:
			var angle := -sweep / 2.0 + sweep * (index + 0.5) / count
			var middle := Vector3(at + (radius + 0.11) * sin(angle), centre + (radius + 0.11) * cos(angle), face * (thick / 2.0 + 0.012))
			# In the wall's frame (x along it, y up, z across), each one turned about z: radial.
			var place := Transform3D(frame_of["basis"], frame_of["start"]) * Transform3D(Basis(Vector3.BACK, -angle), middle)
			add_box(tool, Vector3(-wide / 2.0, -0.11, -0.012), Vector3(wide / 2.0, 0.11, 0.012), place, Color("9a5a44"))
	var voussoirs := MeshInstance3D.new()
	voussoirs.mesh = tool.commit()
	var tile: Material = main.models.tile(str(wall.get("finish", "")))
	voussoirs.material_override = tile if tile != null else coloured(false)
	add(voussoirs)
	making["pieces"].append([wall, voussoirs, null, null, "mounted"])


## A door's leaf into a mesh: from its hinge along `way`, so wide, between two heights; its panels
## raised on both faces as render.py lays them (a six-panel door's rows), a lever handle (or a knob)
## on each face near its free edge. The leaf is its door's to the pointer: a click on it opens or
## shuts the door.
func door_leaf(tool: SurfaceTool, hinge: Vector3, way: Vector3, width: float, bottom: float, top: float, count: int, handles: bool, knob := false, opening := {}, leaf := -1) -> void:
	var place := Transform3D(Basis(Vector3.UP, atan2(-way.z, way.x)), hinge + Vector3.UP * bottom)
	var tall := top - bottom
	if not opening.is_empty():
		making["pickables"].append({"kind": "opening", "element": opening, "transform": place * Transform3D(Basis(), Vector3(width / 2.0, tall / 2.0, 0.0)),
			"half": Vector3(width / 2.0, tall / 2.0, 0.04), "leaf": leaf})
	add_box(tool, Vector3(0.0, 0.0, -0.02), Vector3(width, tall, 0.02), place, Furniture.WHITE)
	if count > 0:
		var columns := 1 if count in [1, 3] else 2
		var rows := maxi(1, count / columns)
		var weights: Array = {3: [1.6, 2.2, 1.0], 2: [1.0, 1.7]}.get(rows, [])
		while weights.size() < rows:
			weights.append(1.0)
		var total := 0.0
		for weight: float in weights:
			total += weight
		var across := (width - 0.22 - (columns - 1) * 0.09) / columns
		var panelled := tall - 0.31 - (rows - 1) * 0.09
		var low := 0.2
		for weight: float in weights:
			var high := low + panelled * weight / total
			for column in columns:
				var left := 0.11 + column * (across + 0.09)
				for face: float in [1.0, -1.0]:
					add_box(tool, Vector3(left, low, face * 0.02), Vector3(left + across, high, face * 0.028), place, Furniture.WHITE.darkened(0.04))
			low = high + 0.09
	if handles:
		for face: float in [1.0, -1.0]:
			if knob:
				add_box(tool, Vector3(width - 0.095, 0.975, face * 0.03), Vector3(width - 0.045, 1.025, face * 0.073), place, Color("8d8c88"))
			else:
				add_box(tool, Vector3(width - 0.18, 0.98, face * 0.04), Vector3(width - 0.06, 1.0, face * 0.06), place, Color("8d8c88"))


func item_of(item: Dictionary) -> void:
	var size_cm: Array = item.get("size", [60, 60, 60])
	var size_m := Vector3(float(size_cm[0]), float(size_cm[2]) if size_cm.size() > 2 else 60.0, float(size_cm[1])) / 100.0
	var at := Plan.v2(item.get("at")) / 100.0
	var lift := Plan.number(item, "elevation", 0.0) / 100.0
	var turn := Basis(Vector3.UP, -deg_to_rad(Plan.number(item, "rotation", 0.0)))
	var origin := Vector3(at.x, lift, at.y)
	var chosen := lit(item)
	var pickable := {"kind": "item", "element": item, "transform": Transform3D(turn, origin + Vector3.UP * size_m.y / 2.0), "half": size_m / 2.0}
	making["pickables"].append(pickable)
	# A real model at its real size, keeping its proportions (times the piece's scale), the base of
	# its middle where the piece stands; selected, a faint yellow box round it.
	var model := str(item.get("model", ""))
	var copy: Node3D = main.models.copy(model, size_cm) if model != "" else null
	if copy != null:
		# The catalog's scale brings a model made in other units to its real size; its turn makes
		# its front face the way a piece's does.
		var entry: Dictionary = main.models.entry(model)
		var box: AABB = main.models.bounds[main.models.key(model, size_cm)]
		var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
		var scale := Plan.number(item, "scale", 1.0) * Plan.number(entry, "scale", 1.0)
		var own := Basis(Vector3.UP, -deg_to_rad(Plan.number(entry, "turn", 0.0)))
		copy.transform = Transform3D(turn * own * Basis.from_scale(Vector3.ONE * scale), origin) * Transform3D(Basis(), -base)
		add(copy)
		for mesh_node: Node in copy.find_children("*", "MeshInstance3D", true, false):
			collide(mesh_node as MeshInstance3D, pickable)
		# Its "finish" (a tile: a printed fabric from a photo) on a made piece's main material.
		var dressed: Material = main.models.tile(str(item.get("finish", "")))
		if dressed != null:
			for mesh_node: Node in copy.find_children("*", "MeshInstance3D", true, false):
				var shown_mesh := mesh_node as MeshInstance3D
				for index in shown_mesh.mesh.get_surface_count():
					var own_material := shown_mesh.mesh.surface_get_material(index)
					if own_material != null and own_material.resource_name.begins_with("Main"):
						shown_mesh.set_surface_override_material(index, dressed)
		if chosen:
			shape(UNIT, size_m, Transform3D(turn, origin + Vector3.UP * size_m.y / 2.0), Color(Look.YELLOW, 0.22))
			add(name_label(str(item.get("name", "")), Look.YELLOW, Vector3(at.x, lift + size_m.y + 0.12, at.y)))
		return
	var kind := str(item.get("kind", "box"))
	var colour := Look.piece(str(item.get("name", "")))
	var notch: Array = item.get("notch", []) if item.get("notch") is Array else []
	var key := "%s %s %s %s" % [kind, size_m, colour.to_html(), notch]
	if not meshes.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		# An L (its "notch", cm, cut from a front corner: the right one as one faces it, a negative
		# width the left), as renders and the plan show it.
		var parts: Array = Furniture.parts(kind, size_m, colour)
		if notch.size() >= 2:
			var w := minf(absf(float(notch[0])) / 100.0, size_m.x)
			var d := minf(float(notch[1]) / 100.0, size_m.z)
			var half := size_m / 2.0
			var side := 1.0 if float(notch[0]) > 0.0 else -1.0
			var left := -half.x + (w if side < 0.0 else 0.0)
			var right := half.x - (w if side > 0.0 else 0.0)
			parts = [["box", Vector3(-half.x, 0.0, -half.z), Vector3(half.x, size_m.y, half.z - d), colour, false],
				["box", Vector3(left, 0.0, half.z - d), Vector3(right, size_m.y, half.z), colour, false]]
		for part: Array in parts:
			if part[0] == "cone":
				add_cone(tool, part[1], part[2], part[3])
			else:
				add_box(tool, part[1], part[2], Transform3D.IDENTITY, part[3])
		meshes[key] = tool.commit()
	var piece := MeshInstance3D.new()
	piece.mesh = meshes[key]
	# Its "finish" (a tile: a beam, a shelf) where it has one and the tile is here.
	var tile: Material = main.models.tile(str(item.get("finish", ""))) if not chosen else null
	piece.material_override = tile if tile != null else coloured(chosen)
	piece.transform = Transform3D(turn, origin)
	add(piece)
	collide(piece, pickable)
	# Its name over it while it is selected or under the pointer.
	if not chosen:
		return
	add(name_label(str(item.get("name", "")), Look.YELLOW, Vector3(at.x, lift + size_m.y + 0.12, at.y)))


## The wall a thin piece hangs on (15 cm deep or less, its back at the wall's face: a curtain, a
## shutter, a mirror), which goes with the wall when it is cut, as renders leave it out; else "".
func hung_on(item: Dictionary) -> String:
	var size_cm: Array = item.get("size", [60, 60, 60])
	var depth := float(size_cm[1]) / 100.0 if size_cm.size() > 1 else 0.6
	if depth > 0.15:
		return ""
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	var ahead := Vector2(-sin(turn), cos(turn))
	var back := Plan.v2(item.get("at")) / 100.0 - ahead * depth / 2.0
	for wall: Dictionary in main.plan.list("walls"):
		var a := Plan.v2(wall.get("from")) / 100.0
		var b := Plan.v2(wall.get("to")) / 100.0
		var span := a.distance_to(b)
		if span < 0.01:
			continue
		var way := (b - a) / span
		var along := (back - a).dot(way)
		if absf(ahead.dot(way)) < 0.3 and along >= -0.05 and along <= span + 0.05 and absf((back - a).cross(way)) <= Plan.number(wall, "thickness", 10.0) / 200.0 + 0.05:
			return str(wall.get("id"))
	return ""


## A piece's own surfaces to the pointer: a body of its mesh's triangles under its mesh, so that a
## click picks what is under it, not the box round it (an L-shaped sofa's empty corner).
func collide(node: MeshInstance3D, pickable: Dictionary) -> void:
	if node == null or node.mesh == null:
		return
	var key := node.mesh.get_instance_id()
	if not shapes.has(key):
		shapes[key] = node.mesh.create_trimesh_shape()
	var body := StaticBody3D.new()
	var outline := CollisionShape3D.new()
	outline.shape = shapes[key]
	body.add_child(outline)
	body.set_meta("pickable", pickable)
	node.add_child(body)


## A piece's name over it, facing the eye.
func name_label(text: String, colour: Color, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = main.font
	label.font_size = 44
	label.pixel_size = 0.0045
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = colour
	label.outline_modulate = Look.GROUND
	label.outline_size = 8
	label.position = at
	return label


# ---- The view ----

func eye_offset(of_yaw: float, of_pitch: float, of_distance: float) -> Vector3:
	return Vector3(sin(of_yaw) * cos(of_pitch), sin(of_pitch), cos(of_yaw) * cos(of_pitch)) * of_distance


## A key this view takes: its own while it has the focus, and those main.gd passes it while the
## pointer is over it and Pi's pane has not the keys. A key let go always comes.
func key_event(event: InputEventKey) -> void:
	if not event.echo:
		held[event.physical_keycode] = event.pressed
	# E raises the eye and Q lowers it, 10 cm a press and a repeat of the key held.
	if event.pressed and event.physical_keycode in [KEY_E, KEY_Q]:
		raise_eye(0.1 if event.physical_keycode == KEY_E else -0.1)


## The eye up or down, its view's direction kept: from 30 cm over the floor to far over the walls.
func raise_eye(by: float) -> void:
	var rise := distance * sin(pitch)
	target.y = clampf(target.y + rise + by, EYE_LOW, EYE_HIGH) - rise
	height_told = 1.5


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
	wish.y = key.call([KEY_PAGEUP, KEY_SPACE]) - key.call([KEY_PAGEDOWN, KEY_SHIFT])
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var speed := clampf(distance * 0.7, 1.6, 18.0)
	var wanted := (forward * -wish.z + right * wish.x + Vector3.UP * wish.y).limit_length(1.0) * speed
	velocity = velocity.lerp(wanted, 1.0 - exp(-delta * 7.0))
	if velocity.length() > 0.001:
		target += velocity * delta
		raise_eye(0.0)
	var ease := 1.0 - exp(-delta * 12.0)
	shown_target = shown_target.lerp(target, ease)
	shown_yaw = lerp_angle(shown_yaw, yaw, ease)
	shown_pitch = lerpf(shown_pitch, pitch, ease)
	shown_distance = lerpf(shown_distance, distance, 1.0 - exp(-delta * 9.0))
	var wished := shown_target + eye_offset(shown_yaw, shown_pitch, shown_distance)
	# Kept in the room it stands in, the one it looks into; one outside it (come down outside the
	# house, over the walls) stays there, the house's outside before it.
	var standing: Dictionary = main.plan.room_at(Vector2(camera.position.x, camera.position.z) * 100.0)
	var looking: Dictionary = main.plan.room_at(Vector2(shown_target.x, shown_target.z) * 100.0)
	camera.position = clear_of_walls(shown_target, wished) if standing == looking else wished
	camera.look_at(shown_target, Vector3.UP)
	for part_key: String in overhead:
		var under: bool = camera.position.y < overhead[part_key] and not cut_hidden.get(part_key, false)
		for node: Node3D in parts.get(part_key, {}).get("nodes", []):
			if node.visible != under:
				node.visible = under
	# What depends on the eye is done again only when it moved or the scene changed.
	height_told -= delta
	var seen := [camera.transform, size, stroke.size(), drag.get("kind", ""), hovered.get("kind", ""), main.plan.list("marks").size(), main.hint3d, built,
		height_told > 0.0, pointer]
	if seen != last_seen:
		last_seen = seen
		see_through()
		overlay.queue_redraw()


## The eye kept in front of the walls: under a wall's top (standing in a room) it stops 20 cm short of
## the first wall it would go behind; over the walls it goes on, and the walls between it and what it
## looks at show cut (see_through).
func clear_of_walls(aim: Vector3, eye: Vector3) -> Vector3:
	var flat := Vector2(eye.x - aim.x, eye.z - aim.z)
	var span := flat.length()
	if span < 0.31:
		return eye
	var from := Vector2(aim.x, aim.z)
	var beyond := Vector2(eye.x, eye.z) + flat / span * 0.35
	var share := 1.0
	for wall: Dictionary in main.plan.list("walls"):
		if eye.y >= Plan.number(wall, "height", 240.0) / 100.0:
			continue
		var met: Variant = Geometry2D.segment_intersects_segment(from, beyond, Plan.v2(wall.get("from")) / 100.0, Plan.v2(wall.get("to")) / 100.0)
		if met == null:
			continue
		var keep := Plan.number(wall, "thickness", 10.0) / 200.0 + 0.2
		share = minf(share, maxf(((met as Vector2).distance_to(from) - keep) / span, 0.3 / span))
	return aim + (eye - aim) * share


## In and out: nearer than a metre and a half, it goes on into the plan.
func zoom_by(factor: float) -> void:
	var nearer := distance * factor
	if nearer < 1.5 and factor < 1.0:
		var ahead := (target - camera.position).normalized()
		target += Vector3(ahead.x, 0.0, ahead.z).normalized() * (distance - nearer) * 2.0
	distance = clampf(nearer, 1.5, 150.0)


## Turned by the right button or a finger: round, and up or down, from looking almost straight
## down to looking up at a ceiling; the eye kept over the floor.
func turn(by: Vector2) -> void:
	yaw -= by.x * 0.006
	pitch = clampf(pitch + by.y * 0.005, deg_to_rad(-75.0), deg_to_rad(89.0))
	raise_eye(0.0)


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


## The nearest pickable a point of the view shows, with where the ray met it (in metres): walls,
## doors and windows by their boxes, pieces by their own surfaces.
func pick(point: Vector2, kinds: Array) -> Dictionary:
	var rays := ray(point)
	var best := {}
	var nearest := INF
	for pickable: Dictionary in pickables:
		if not kinds.has(pickable["kind"]) or pickable["kind"] == "item":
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
		if far < nearest:
			nearest = far
			best = pickable.duplicate()
			best["at"] = world
	if not kinds.has("item"):
		return best
	# The nearest piece the ray meets on its surfaces, past hidden ones (an overhead piece seen from
	# above is not there to the pointer either).
	var space := camera.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(rays[0], rays[0] + rays[1] * 500.0)
	var skip: Array[RID] = []
	for attempt in 16:
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var body := hit["collider"] as Node3D
		var met: Dictionary = body.get_meta("pickable", {}) if body != null else {}
		if met.is_empty() or not body.is_visible_in_tree():
			skip.append(hit["rid"])
			continue
		var far: float = (hit["position"] as Vector3).distance_to(rays[0])
		if far < nearest:
			best = met.duplicate()
			best["at"] = hit["position"]
		break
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
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var up := button.button_index == MOUSE_BUTTON_WHEEL_UP
				if drag.get("kind") == "item":
					# Once a notch: the wheel's press, not its release.
					if button.pressed:
						main.plan_view.turn_by(drag["element"], -15.0 if up else 15.0)
				# Once a line of the wheel: on its press, not its release as well.
				elif button.pressed:
					zoom_by(pow(WHEEL, button.factor) if up else 1.0 / pow(WHEEL, button.factor))
			MOUSE_BUTTON_LEFT:
				# A double click on nothing brings the whole plan back in view, eased.
				if button.double_click and not main.pen and pick(button.position, ["wall", "item", "opening"]).is_empty():
					drag = {}
					reframe()
				elif button.pressed:
					press(button.position, false)
				else:
					release()
			# The right button turns the view, the middle one (or Shift with the right) slides it.
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if button.pressed:
					grab_focus()
					var slides := button.button_index == MOUSE_BUTTON_MIDDLE or button.shift_pressed
					drag = {"kind": "pan" if slides else "turn", "last": button.position}
				elif drag.get("kind") in ["pan", "turn"]:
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
			press(event.position, true)
		else:
			if drag.get("kind") in ["item", "opening"]:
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
	var met := {} if main.pen else movable(pick(point, ["wall", "item", "opening"]))
	var was: Dictionary = hovered.get("element", {})
	hovered = met
	if met.get("element", {}) != was:
		rebuild()
	if main.erasing():
		pointer = point
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if main.erasing() else Control.CURSOR_CROSS if main.pen else {"": Control.CURSOR_ARROW,
		"item": Control.CURSOR_MOVE, "opening": Control.CURSOR_POINTING_HAND if met.get("element", {}).get("type", "door") == "door" else Control.CURSOR_HSIZE}[met.get("kind", "")]


## What a drag in 3D moves: a piece, or a door or window along its wall. A wall in front hides
## what is behind it; walls are moved in the plan.
func movable(met: Dictionary) -> Dictionary:
	return {} if met.get("kind") == "wall" else met


## The left button or a finger: the pen draws; on a piece, or a door or window, it is chosen and
## moved. A finger on nothing turns the view, which the mouse's right button does.
func press(point: Vector2, finger: bool) -> void:
	grab_focus()
	if main.erasing():
		drag = {"kind": "erase", "erased": false, "last": point}
		erase_along(point, point)
		return
	# A tile chosen: laid on the wall clicked, or on the room's floor or ceiling clicked.
	# A tile chosen: laid on the wall clicked, or on the room there (where the click met a wall, the
	# room on this side of it).
	if main.tile != "":
		var met := pick(point, ["wall"])
		var here: Vector3 = floor_at(point) if met.is_empty() else met["at"] + (camera.global_position - met["at"]).normalized() * 0.1
		main.lay_tile(met.get("element", {}), main.plan.room_at(Vector2(here.x, here.z) * 100.0) if here != Vector3.INF else {})
		return
	if main.pen:
		drag = {"kind": "pen", "last": point, "erase": mark_at(point)}
		var first := surface_point(point)
		stroke = [] if first.is_empty() else [first]
		return
	var met := pick(point, ["wall", "item", "opening"])
	main.select(str(met.get("element", {}).get("id", "")))
	met = movable(met)
	if met.is_empty():
		drag = {"kind": "turn", "last": point} if finger else {}
		return
	var element: Dictionary = met["element"]
	main.select(str(element.get("id", "")))
	drag = met
	drag["last"] = point
	match met["kind"]:
		"item":
			drag["was"] = Plan.v2(element.get("at"))
			drag["from"] = floor_at(point, (met["at"] as Vector3).y)


func move(point: Vector2, relative: Vector2) -> void:
	match drag.get("kind", ""):
		"turn":
			turn(relative)
		"pan":
			pan(relative)
		"erase":
			pointer = point
			erase_along(drag["last"], point)
			drag["last"] = point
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
				drag["element"]["at"] = Plan.pair(main.plan_view.settled(drag["element"], drag["was"] + Vector2(by.x, by.z)))
				drag["moved"] = drag.get("moved", false) or by.length() > 2.0
				main.edited(false)
		"opening":
			var met := wall_plane_at(point, main.plan.wall_of(drag["element"]))
			if met != Vector3.INF:
				main.plan_view.slide(drag["element"], Vector2(met.x, met.z) * 100.0)
				drag["moved"] = drag.get("moved", false) or point.distance_to(drag["last"]) > 3.0
				main.edited(false)


func release() -> void:
	match drag.get("kind", ""):
		"erase":
			if drag["erased"]:
				main.edited(true)
		"pen":
			if stroke.size() > 1:
				main.plan.add("marks", {"view": "3d", "colour": main.pen_colour, "points": stroke})
				main.edited(true)
			elif not (drag["erase"] as Dictionary).is_empty():
				main.plan.remove(drag["erase"])
				main.edited(true)
			stroke = []
		"item", "opening":
			# A click on a piece, not a drag: its card.
			if drag["kind"] == "item" and not drag.get("moved", false):
				main.details.show_piece(drag["element"])
			# A click on a door, not a drag: it opens or shuts.
			elif drag["kind"] == "opening" and not drag.get("moved", false):
				main.toggle_door(drag["element"], int(drag.get("leaf", -1)))
			main.edited(true)
	drag = {}


# ---- What is drawn over the view ----

## The eraser from one point to the next: the marks its path touches go, whole.
func erase_along(from: Vector2, to: Vector2) -> void:
	var mark := mark_along(from, to)
	while not mark.is_empty():
		main.plan.remove(mark)
		drag["erased"] = true
		mark = mark_along(from, to)
	overlay.queue_redraw()


## The mark of the 3D view drawn under a point of it, for the pen's tap to take away.
func mark_at(point: Vector2) -> Dictionary:
	return mark_along(point, point)


## The mark of the 3D view the eraser's path from one point to another touches.
func mark_along(from: Vector2, to: Vector2) -> Dictionary:
	for mark: Dictionary in main.plan.list("marks"):
		var points := PackedVector2Array((mark.get("points", []) as Array).map(to_view))
		if mark.get("view") == "3d" and points.size() > 1 and Plan.crosses(from, to, points):
			return mark
	return {}


func to_view(point: Array) -> Vector2:
	var at := Vector3(float(point[0]), float(point[2]), float(point[1])) / 100.0
	if camera.is_position_behind(at):
		return Vector2.INF
	return camera.unproject_position(at) * size / Vector2(viewport.size)


## What a drag of this view moves now, for the plan to show the same guides.
func moving() -> Dictionary:
	return drag if drag.get("kind") in ["item", "opening"] else {}


func draw_overlay() -> void:
	for mark: Dictionary in main.plan.list("marks"):
		if mark.get("view") == "3d":
			draw_mark(mark.get("points", []), mark.get("colour"))
	draw_mark(stroke, main.pen_colour)
	# A piece moved shows how far it stands from the walls, at its floor.
	if drag.get("kind") == "item":
		var lift := Plan.number(drag["element"], "elevation", 0.0) + 2.0
		for guide: Array in main.plan_view.guides(drag["element"]):
			var from := to_view([guide[0].x, guide[0].y, lift])
			var to := to_view([guide[1].x, guide[1].y, lift])
			if from == Vector2.INF or to == Vector2.INF:
				continue
			overlay.draw_line(from, to, Look.YELLOW, 2.0, true)
			var middle := (from + to) / 2.0
			overlay.draw_rect(Rect2(middle - Vector2(17, 9), Vector2(34, 17)), Color(Look.PANEL, 0.9))
			overlay.draw_string(main.font, middle + Vector2(-17, 4), "%d" % roundi((guide[0] as Vector2).distance_to(guide[1])), HORIZONTAL_ALIGNMENT_CENTER, 34, 12, Look.YELLOW)
	if main.hint3d != "":
		overlay.draw_string(main.font, Vector2(14, size.y - 14), main.hint3d, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, 13, Look.GREY)
	if main.erasing() and pointer != Vector2.INF:
		overlay.draw_rect(Rect2(pointer - Vector2(10, 10), Vector2(20, 20)), Look.YELLOW, false, 2.0)
	# The eye's height for a moment after Q or E, in the corner.
	if height_told > 0.0:
		var box := Rect2(Vector2(size.x - 132, size.y - 64), Vector2(118, 26))
		overlay.draw_rect(box, Look.PANEL)
		overlay.draw_rect(box, Look.YELLOW, false, 1.0)
		overlay.draw_string(main.font, box.position + Vector2(10, 18), "Eye %.2f m" % camera.position.y, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Look.YELLOW)


func draw_mark(points: Array, colour: Variant) -> void:
	var line := PackedVector2Array()
	for point: Variant in points:
		var at := to_view(point)
		if at == Vector2.INF:
			if line.size() > 1:
				overlay.draw_polyline(line, Look.pen(colour), 3.0, true)
			line = PackedVector2Array()
			continue
		line.append(at)
	if line.size() > 1:
		overlay.draw_polyline(line, Look.pen(colour), 3.0, true)
