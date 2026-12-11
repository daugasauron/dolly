extends Control
## The object view, which the Objects button shows: everything that can be placed, a tile each,
## its shape from above. A tile dragged onto the plan or into the 3D view places one there, where
## it is let go; a door or a window on the wall nearest.

const Look := preload("res://look.gd")
const Furniture := preload("res://furniture.gd")
const CHOICES := ["Sofa", "Bed", "Table", "Chair", "Wardrobe", "Desk", "Counter", "Plant", "Box", "Door", "Window", "Wall"]
const TILE := Vector2(68, 60)
const GAP := 6.0
const COLUMNS := 2

var main: Node
var carried := "" # the choice dragged out of the view
var carried_at := Vector2.ZERO # where it is, in this view's own coordinates


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(COLUMNS * TILE.x + (COLUMNS + 1) * GAP, ceili(CHOICES.size() / float(COLUMNS)) * (TILE.y + GAP) + GAP)
	size = custom_minimum_size


func tile(index: int) -> Rect2:
	return Rect2(Vector2(GAP + (index % COLUMNS) * (TILE.x + GAP), GAP + (index / COLUMNS) * (TILE.y + GAP)), TILE)


func choice_at(point: Vector2) -> String:
	for index in CHOICES.size():
		if tile(index).has_point(point):
			return CHOICES[index]
	return ""


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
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
	if carried != "" and not Rect2(Vector2.ZERO, size).has_point(carried_at):
		draw_tile(Rect2(carried_at - TILE / 2.0, TILE), carried, true)


## A tile: the choice's shape from above, in proportion, and its name.
func draw_tile(box: Rect2, choice: String, chosen: bool) -> void:
	draw_rect(box, Color(Look.YELLOW, 0.25) if chosen else Look.GROUND)
	draw_rect(box, Look.YELLOW if chosen else Look.LINE, false, 1.0)
	var middle := box.position + Vector2(box.size.x / 2.0, 24.0)
	var kind := choice.to_lower()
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
			var size_cm: Array = Furniture.KINDS.get(kind, [60, 60, 75])
			var scale := 36.0 / maxf(float(size_cm[0]), float(size_cm[1]))
			var body := Vector2(float(size_cm[0]), float(size_cm[1])) * scale
			draw_rect(Rect2(middle - body / 2.0, body), Look.fill(choice))
			draw_rect(Rect2(middle - body / 2.0, body), Look.EDGE, false, 1.2)
			for outline in Furniture.from_above(kind, size_cm):
				var shown := PackedVector2Array()
				for point in outline:
					shown.append(middle + point * scale)
				draw_polyline(shown, Look.KIND, 1.0)
	draw_string(main.font, box.position + Vector2(0, box.size.y - 8), choice, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 12, Look.TEXT)
