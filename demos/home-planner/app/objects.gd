extends Control
## The object view, which the Objects button shows: everything that can be placed. On the right a
## tile each for the generic shapes, a door, a window and a wall, its shape from above; on the left
## the real models, the person's own first (marked) and then the catalog's, a line each, which the
## wheel scrolls. One
## dragged onto the plan or into the 3D view places one there, where it is let go; a door or a
## window on the wall nearest.

const Look := preload("res://look.gd")
const Furniture := preload("res://furniture.gd")
const CHOICES := ["Sofa", "Bed", "Table", "Chair", "Wardrobe", "Desk", "Counter", "Plant", "Box", "Door", "Window", "Wall"]
const TILE := Vector2(68, 60)
const GAP := 6.0
const COLUMNS := 2
const LIST := 230.0 # the models' column
const ROW := 22.0
const HEADING := 20.0

var main: Node
var carried := "" # the choice dragged out of the view: a shape's name, or "model:" and a model's id
var carried_at := Vector2.ZERO # where it is, in this view's own coordinates
var first := 0 # the first model's line shown


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Opened, it lists the person's own models too, those added since included.
	visibility_changed.connect(func() -> void:
		if visible:
			main.models.read_catalogs()
			queue_redraw())
	custom_minimum_size = Vector2(LIST + GAP + COLUMNS * TILE.x + (COLUMNS + 1) * GAP, ceili(CHOICES.size() / float(COLUMNS)) * (TILE.y + GAP) + GAP)
	size = custom_minimum_size


func tile(index: int) -> Rect2:
	return Rect2(Vector2(LIST + GAP + GAP + (index % COLUMNS) * (TILE.x + GAP), GAP + (index / COLUMNS) * (TILE.y + GAP)), TILE)


## The models, the person's own first, then by kind and name.
func models() -> Array:
	var listed: Array = main.models.entries.values().filter(func(entry: Dictionary) -> bool: return entry.get("category") != "material")
	listed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [0 if a.get("own", false) else 1, str(a.get("category")), str(a.get("name"))] < [0 if b.get("own", false) else 1, str(b.get("category")), str(b.get("name"))])
	return listed


func rows_shown() -> int:
	return floori((size.y - GAP - HEADING) / ROW)


func row(index: int) -> Rect2:
	return Rect2(Vector2(GAP, GAP + HEADING + (index - first) * ROW), Vector2(LIST - GAP, ROW - 2))


func choice_at(point: Vector2) -> String:
	for index in CHOICES.size():
		if tile(index).has_point(point):
			return CHOICES[index]
	var listed := models()
	for index in range(first, mini(listed.size(), first + rows_shown())):
		if row(index).has_point(point):
			return "model:%s" % listed[index].get("id")
	return ""


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var last := maxi(0, models().size() - rows_shown())
		first = clampi(first + (1 if button.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), 0, last)
		queue_redraw()
		accept_event()
	elif button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			carried = choice_at(button.position)
			carried_at = button.position
		elif carried != "":
			place(carried, get_global_transform() * button.position)
			carried = ""
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and carried != "":
		carried_at = (event as InputEventMouseMotion).position
		queue_redraw()
		accept_event()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			carried = choice_at(touch.position)
			carried_at = touch.position
		elif carried != "":
			place(carried, get_global_transform() * touch.position)
			carried = ""
		queue_redraw()
		accept_event()
	elif event is InputEventScreenDrag and carried != "":
		carried_at = (event as InputEventScreenDrag).position
		queue_redraw()
		accept_event()


## One of a choice where it is let go: on the plan, or on the floor the 3D view shows there.
func place(choice: String, point: Vector2) -> void:
	if get_global_rect().has_point(point):
		# Let go where it was taken, a model shows its card.
		if choice.begins_with("model:"):
			main.details.show_model(choice.trim_prefix("model:"))
		return
	var plan_box: Control = main.plan_box
	if plan_box.get_global_rect().has_point(point):
		main.plan_view.add(choice, main.plan_view.to_plan(point - plan_box.global_position))
		return
	var view: Control = main.view_3d
	if view.get_global_rect().has_point(point):
		var floor: Vector3 = view.floor_at(point - view.global_position)
		if floor != Vector3.INF:
			main.plan_view.add(choice, Vector2(floor.x, floor.z) * 100.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.PANEL, 0.94))
	draw_rect(Rect2(Vector2.ZERO, size), Look.LINE, false, 1.0)
	for index in CHOICES.size():
		draw_tile(tile(index), CHOICES[index], CHOICES[index] == carried)
	var listed := models()
	draw_string(main.font, Vector2(GAP, GAP + 14), "Real models (%d)" % listed.size(), HORIZONTAL_ALIGNMENT_LEFT, LIST, 13, Look.YELLOW)
	for index in range(first, mini(listed.size(), first + rows_shown())):
		var entry: Dictionary = listed[index]
		var box := row(index)
		var chosen := carried == "model:%s" % entry.get("id")
		draw_rect(box, Color(Look.YELLOW, 0.25) if chosen else Look.GROUND)
		if entry.get("own", false):
			draw_rect(Rect2(box.position, Vector2(3, box.size.y)), Look.YELLOW)
		draw_string(main.font, box.position + Vector2(6, 15), str(entry.get("name")), HORIZONTAL_ALIGNMENT_LEFT, LIST - 72, 12, Look.TEXT)
		var size_cm: Array = entry.get("size", [])
		draw_string(main.font, box.position + Vector2(LIST - 70, 15), "%dx%d" % [size_cm[0], size_cm[1]] if size_cm.size() > 1 else "",
			HORIZONTAL_ALIGNMENT_RIGHT, 60, 11, Look.GREY)
	if carried != "" and not Rect2(Vector2.ZERO, size).has_point(carried_at):
		draw_tile(Rect2(carried_at - TILE / 2.0, TILE), carried, true)


## A tile: the choice's shape from above, in proportion, and its name; a model's footprint and name.
func draw_tile(box: Rect2, choice: String, chosen: bool) -> void:
	draw_rect(box, Color(Look.YELLOW, 0.25) if chosen else Look.GROUND)
	draw_rect(box, Look.YELLOW if chosen else Look.LINE, false, 1.0)
	var middle := box.position + Vector2(box.size.x / 2.0, 24.0)
	var name := choice
	var kind := choice.to_lower()
	var size_cm: Array = Furniture.KINDS.get(kind, [60, 60, 75])
	if choice.begins_with("model:"):
		var entry: Dictionary = main.models.entry(choice.trim_prefix("model:"))
		name = str(entry.get("name", ""))
		kind = str(entry.get("category", ""))
		size_cm = entry.get("size", size_cm)
	match choice:
		"Door":
			draw_line(middle + Vector2(-16, 10), middle + Vector2(16, 10), Look.TEXT, 3.0)
			draw_arc(middle + Vector2(-16, 10), 26.0, -PI / 2.0, 0.0, 12, Look.GREY, 1.0)
		"Window":
			draw_line(middle + Vector2(-20, 6), middle + Vector2(20, 6), Look.GLASS, 2.0)
			draw_line(middle + Vector2(-20, 10), middle + Vector2(20, 10), Look.GLASS, 2.0)
		"Wall":
			draw_rect(Rect2(middle + Vector2(-24, 4), Vector2(48, 7)), Look.TEXT)
		_:
			# As the plan draws the piece: its fill, its edge, its kind's parts.
			var scale := 36.0 / maxf(float(size_cm[0]), float(size_cm[1]))
			var body := Vector2(float(size_cm[0]), float(size_cm[1])) * scale
			draw_rect(Rect2(middle - body / 2.0, body), Look.fill(name))
			draw_rect(Rect2(middle - body / 2.0, body), Look.EDGE, false, 1.2)
			for outline in Furniture.from_above(kind, size_cm):
				var shown := PackedVector2Array()
				for point in outline:
					shown.append(middle + point * scale)
				draw_polyline(shown, Look.KIND, 1.0)
	draw_string(main.font, box.position + Vector2(0, box.size.y - 8), name, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 12, Look.TEXT)
