extends Control
## The plan from above. A drag moves what it starts on: a piece, a door or window along its wall,
## a wall's corner, a wall sideways; on nothing it moves the plan. The wheel or two fingers zoom.
## With the pen on, a drag draws a mark and a tap on a mark takes it away. While a thing is
## dragged, a bin shows to drop it in. The Objects view adds things (objects.gd).

const Look := preload("res://look.gd")
const Plan := preload("res://plan.gd")
const Furniture := preload("res://furniture.gd")
const WHEEL := 1.03 # nearer by this a line of the wheel: a notch (3 or 3.8 lines) about a tenth
const SNAP := 8.0 # centimetres within which a moved piece's side settles flush against a wall
const GUIDES := 400.0 # centimetres within which a moved piece shows how far it stands from a wall

var main: Node
var origin := Vector2(40, 40) # where the plan's 0, 0 is on the screen
var scale_px := 0.5 # pixels a centimetre

var drag := {} # what the pointer moves: kind, element, start points
var fingers := {} # touches: index -> where
var pinched := 0.0
var stroke: Array = [] # the mark being drawn
var pointer := Vector2.INF # where the eraser is, drawn as a square


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_default_cursor_shape = Control.CURSOR_ARROW


## The example's line, which opens the page's dialog for a plan: clear of the three buttons.
func example_line() -> Rect2:
	return Rect2(8, 8, minf(560.0, size.x - 290.0), 32)


## Drawn again, into the plan's picture (main.gd keeps it in a SubViewport drawn only when asked).
func redraw() -> void:
	queue_redraw()
	var port := get_viewport() as SubViewport
	if port != null:
		port.render_target_update_mode = SubViewport.UPDATE_ONCE


func to_screen(point: Vector2) -> Vector2:
	return origin + point * scale_px


func to_plan(point: Vector2) -> Vector2:
	return (point - origin) / scale_px


## The whole plan in view.
func frame() -> void:
	if size.x < 10 or size.y < 10:
		return
	var box: Rect2 = main.plan.bounds()
	scale_px = minf(size.x / box.size.x, size.y / box.size.y) * 0.92
	origin = size / 2.0 - box.get_center() * scale_px
	redraw()


func zoom_at(point: Vector2, factor: float) -> void:
	var before := to_plan(point)
	scale_px = clampf(scale_px * factor, 0.04, 8.0)
	origin = point - before * scale_px
	redraw()


# ---- Hits ----

func wall_line(wall: Dictionary) -> Array[Vector2]:
	return [Plan.v2(wall.get("from")), Plan.v2(wall.get("to"))]


func opening_middle(opening: Dictionary) -> Vector2:
	var wall: Dictionary = main.plan.wall_of(opening)
	if wall.is_empty():
		return Vector2.INF
	var ends := wall_line(wall)
	return ends[0] + (ends[1] - ends[0]).normalized() * Plan.number(opening, "at", 0.0)


func item_corners(item: Dictionary) -> PackedVector2Array:
	var at := Plan.v2(item.get("at"))
	var size_cm := Plan.v2(item.get("size", [60, 60, 60]))
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	var half := size_cm / 2.0
	var corners := PackedVector2Array()
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		corners.append(at + corner.rotated(turn))
	return corners


## Where an item's turning handle is, on the screen: past the middle of its back edge.
func turn_handle(item: Dictionary) -> Vector2:
	var at := Plan.v2(item.get("at"))
	var depth := Plan.v2(item.get("size", [60, 60, 60])).y
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	return to_screen(at) + Vector2(0, -(depth / 2.0) * scale_px - 18.0).rotated(turn)


## What is under a point of the screen: the kind of hit and the element.
func hit(point: Vector2) -> Dictionary:
	var at := to_plan(point)
	var reach := 9.0 / scale_px
	var selected: Dictionary = main.plan.find(main.selected)
	if main.plan.list_of(selected) == "items":
		if turn_handle(selected).distance_to(point) < 12.0:
			return {"kind": "turn", "element": selected}
		var corners := item_corners(selected)
		for index in corners.size():
			if to_screen(corners[index]).distance_to(point) < 9.0:
				return {"kind": "size", "element": selected, "fixed": corners[(index + 2) % 4]}
	for note: Dictionary in main.plan.list("notes"):
		if to_screen(Plan.v2(note.get("at"))).distance_to(point) < 10.0:
			return {"kind": "note", "element": note}
	for opening: Dictionary in main.plan.list("openings"):
		var middle := opening_middle(opening)
		if middle == Vector2.INF:
			continue
		var wall: Dictionary = main.plan.wall_of(opening)
		var ends := wall_line(wall)
		var along := (ends[1] - ends[0]).normalized()
		var off := at - middle
		if absf(off.dot(along)) < Plan.number(opening, "width", 80.0) / 2.0 and absf(off.dot(along.orthogonal())) < Plan.number(wall, "thickness", 10.0) / 2.0 + reach:
			return {"kind": "opening", "element": opening}
	var items: Array = main.plan.list("items")
	for index in range(items.size() - 1, -1, -1):
		if Geometry2D.is_point_in_polygon(at, item_corners(items[index])):
			return {"kind": "item", "element": items[index]}
	for wall: Dictionary in main.plan.list("walls"):
		for end: String in ["from", "to"]:
			if Plan.v2(wall.get(end)).distance_to(at) < reach * 1.4:
				return {"kind": "corner", "element": wall, "point": Plan.v2(wall.get(end))}
	var wall := wall_at(point)
	return {"kind": "wall", "element": wall} if not wall.is_empty() else {"kind": "nothing"}


## The wall under a point of the screen, or {}.
func wall_at(point: Vector2) -> Dictionary:
	var at := to_plan(point)
	for wall: Dictionary in main.plan.list("walls"):
		var ends := wall_line(wall)
		var closest := Geometry2D.get_closest_point_to_segment(at, ends[0], ends[1])
		if closest.distance_to(at) < Plan.number(wall, "thickness", 10.0) / 2.0 + 9.0 / scale_px:
			return wall
	return {}


func mark_at(point: Vector2) -> Dictionary:
	return mark_along(point, point)


## The mark the eraser's path from one point to another touches.
func mark_along(from: Vector2, to: Vector2) -> Dictionary:
	for mark: Dictionary in main.plan.list("marks"):
		var points := PackedVector2Array((mark.get("points", []) as Array).map(func(at: Variant) -> Vector2: return to_screen(Plan.v2(at))))
		if mark.get("view") == "plan" and Plan.crosses(from, to, points):
			return mark
	return {}


## The eraser from one point to the next: the marks its path touches go, whole.
func erase_along(from: Vector2, to: Vector2) -> void:
	var mark := mark_along(from, to)
	while not mark.is_empty():
		main.plan.remove(mark)
		drag["erased"] = true
		mark = mark_along(from, to)
	redraw()


func trash_rect() -> Rect2:
	return Rect2(size - Vector2(84, 84), Vector2(64, 64))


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
						turn_by(drag["element"], -15.0 if up else 15.0)
				# Once a line of the wheel: on its press, not its release as well.
				elif button.pressed:
					zoom_at(button.position, pow(WHEEL, button.factor) if up else 1.0 / pow(WHEEL, button.factor))
			MOUSE_BUTTON_LEFT:
				# A double click on nothing brings the whole plan back in view.
				if button.double_click and not main.pen and hit(button.position)["kind"] == "nothing":
					drag = {}
					frame()
				elif button.pressed:
					press(button.position)
				else:
					release(button.position)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				drag = {"kind": "nothing", "last": button.position} if button.pressed else {}
		accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if not drag.is_empty():
			move(motion.position)
		else:
			hover(motion.position)
	elif event is InputEventMagnifyGesture:
		var magnify := event as InputEventMagnifyGesture
		zoom_at(magnify.position, magnify.factor)
	elif event is InputEventPanGesture:
		origin -= (event as InputEventPanGesture).delta * 8.0
		redraw()
	elif event is InputEventKey and event.pressed:
		keyed(event as InputEventKey)


func touched(event: InputEventScreenTouch) -> void:
	if event.pressed:
		fingers[event.index] = event.position
		if fingers.size() == 1:
			press(event.position)
		else:
			# A second finger: the first one's drag ends where it began, and the fingers zoom and move the plan.
			cancel()
			pinched = 0.0
	else:
		fingers.erase(event.index)
		if fingers.is_empty() and not drag.is_empty():
			release(event.position)


func dragged(event: InputEventScreenDrag) -> void:
	if fingers.size() >= 2:
		var before: Vector2 = (fingers.values()[0] + fingers.values()[1]) / 2.0
		fingers[event.index] = event.position
		var points: Array = fingers.values()
		var middle: Vector2 = (points[0] + points[1]) / 2.0
		var apart: float = (points[0] as Vector2).distance_to(points[1])
		origin += middle - before
		if pinched > 0.0 and apart > 1.0:
			zoom_at(middle, apart / pinched)
		pinched = apart
		redraw()
	else:
		fingers[event.index] = event.position
		move(event.position)


func keyed(key: InputEventKey) -> void:
	# The plan's picture has a focus of its own: keys typed into Pi's pane come here too.
	if main.typing():
		return
	var selected: Dictionary = main.plan.find(main.selected)
	match key.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			if not selected.is_empty():
				main.plan.remove(selected)
				main.select("")
				main.edited(true)
				accept_event()
		KEY_R:
			if main.plan.list_of(selected) == "items":
				selected["rotation"] = fposmod(Plan.number(selected, "rotation", 0.0) + 90.0, 360.0)
				main.edited(true)
				accept_event()
		# The arrows nudge a chosen piece a centimetre, or ten with Shift, for the last bit of a fit.
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if main.plan.list_of(selected) == "items":
				var way: Vector2 = {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}[key.keycode]
				selected["at"] = Plan.pair(Plan.v2(selected.get("at")) + way * (10.0 if key.shift_pressed else 1.0))
				main.edited(true)
				accept_event()


func hover(point: Vector2) -> void:
	# A note opens under the pointer.
	if not main.plan.list("notes").is_empty():
		redraw()
	if main.pen:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if main.erasing() else Control.CURSOR_CROSS
		if main.erasing():
			pointer = point
			redraw()
		return
	var under := hit(point)
	mouse_default_cursor_shape = {"nothing": Control.CURSOR_ARROW, "item": Control.CURSOR_MOVE, "opening": Control.CURSOR_HSIZE,
		"corner": Control.CURSOR_CROSS, "wall": Control.CURSOR_MOVE, "turn": Control.CURSOR_POINTING_HAND, "size": Control.CURSOR_FDIAGSIZE, "note": Control.CURSOR_MOVE}[under["kind"]]


func press(point: Vector2) -> void:
	grab_focus()
	main.get_viewport().gui_release_focus()
	if main.showing_example() and example_line().has_point(point):
		main.open_upload()
		return
	if main.erasing():
		drag = {"kind": "erase", "erased": false, "last": point}
		erase_along(point, point)
		return
	# A tile chosen: laid on the wall clicked, or on the room's floor or ceiling.
	if main.tile != "":
		main.lay_tile(wall_at(point), main.plan.room_at(to_plan(point)))
		return
	if main.pen:
		var mark := mark_at(point)
		drag = {"kind": "pen", "erase": mark, "last": point, "inked": point}
		stroke = [Plan.pair(to_plan(point))]
		return
	var under := hit(point)
	drag = under.duplicate()
	drag["start"] = to_plan(point)
	drag["last"] = point
	var element: Dictionary = under.get("element", {})
	main.select(str(element.get("id", "")))
	match under["kind"]:
		"item", "note":
			drag["was"] = Plan.v2(element.get("at"))
		"wall":
			drag["was"] = wall_line(element)
			drag["joined"] = joined(element)
		"corner":
			drag["moving"] = corner_walls(under["point"])


## The walls that meet at a point, each with the end that is there.
func corner_walls(point: Vector2) -> Array:
	var ends := []
	for wall: Dictionary in main.plan.list("walls"):
		for end: String in ["from", "to"]:
			if Plan.v2(wall.get(end)).distance_to(point) < 1.0:
				ends.append([wall, end])
	return ends


## The ends of other walls that meet a wall's two ends.
func joined(wall: Dictionary) -> Array:
	var ends := []
	for point in wall_line(wall):
		for pair: Array in corner_walls(point):
			if pair[0] != wall:
				ends.append([pair[0], pair[1], Plan.v2(pair[0].get(pair[1]))])
	return ends


func move(point: Vector2) -> void:
	var kind: String = drag.get("kind", "")
	if kind == "":
		return
	var at := to_plan(point)
	var shift: Vector2 = at - drag.get("start", at)
	match kind:
		"nothing":
			origin += point - drag["last"]
		"erase":
			pointer = point
			erase_along(drag["last"], point)
			drag["last"] = point
		"pen":
			# From the last point inked, not the last event's: a slow hand moves a pixel an event.
			if point.distance_to(drag["inked"]) > 3.0:
				stroke.append(Plan.pair(at))
				drag["inked"] = point
				drag["erase"] = {}
		"item":
			drag["element"]["at"] = Plan.pair(settled(drag["element"], drag["was"] + shift))
			main.edited(false)
		"note":
			drag["element"]["at"] = Plan.pair(drag["was"] + shift)
			main.edited(false)
		"turn":
			var item: Dictionary = drag["element"]
			var way := at - Plan.v2(item.get("at"))
			item["rotation"] = fposmod(snappedf(rad_to_deg(way.angle()) + 90.0, 15.0), 360.0)
			main.edited(false)
		"size":
			# The corner held follows the pointer; the opposite one stays.
			var item: Dictionary = drag["element"]
			var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
			var fixed: Vector2 = drag["fixed"]
			var span := (at - fixed).rotated(-turn)
			var size_cm: Array = (item.get("size", [60, 60, 60]) as Array).duplicate()
			size_cm[0] = maxf(snappedf(absf(span.x), 1.0), 10.0)
			size_cm[1] = maxf(snappedf(absf(span.y), 1.0), 10.0)
			item["size"] = size_cm
			item["at"] = Plan.pair(fixed + (Vector2(size_cm[0] * signf(span.x), size_cm[1] * signf(span.y)) / 2.0).rotated(turn))
			main.edited(false)
		"opening":
			slide(drag["element"], at)
			main.edited(false)
		"corner":
			var to := Plan.pair(at)
			for pair: Array in drag["moving"]:
				pair[0][pair[1]] = to
			main.edited(false)
		"wall":
			var ends: Array = drag["was"]
			var across: Vector2 = (ends[1] - ends[0]).normalized().orthogonal()
			var by := across * shift.dot(across)
			drag["element"]["from"] = Plan.pair(ends[0] + by)
			drag["element"]["to"] = Plan.pair(ends[1] + by)
			for end: Array in drag["joined"]:
				end[0][end[1]] = Plan.pair(end[2] + by)
			main.edited(false)
	drag["last"] = point
	redraw()


## A door or window along its wall, or onto another wall it is brought to.
func slide(opening: Dictionary, at: Vector2) -> void:
	var host: Dictionary = main.plan.wall_of(opening)
	var nearest := host
	var distance := INF
	for wall: Dictionary in main.plan.list("walls"):
		var ends := wall_line(wall)
		var off := Geometry2D.get_closest_point_to_segment(at, ends[0], ends[1]).distance_to(at)
		if off < distance - (0.0 if wall == host else 25.0):
			nearest = wall
			distance = off
	var ends := wall_line(nearest)
	var length := ends[0].distance_to(ends[1])
	var half := minf(Plan.number(opening, "width", 80.0) / 2.0, length / 2.0)
	opening["wall"] = nearest["id"]
	opening["at"] = snappedf(clampf((at - ends[0]).dot((ends[1] - ends[0]).normalized()), half, length - half), 1.0)


func release(point: Vector2) -> void:
	var kind: String = drag.get("kind", "")
	match kind:
		"erase":
			if drag["erased"]:
				main.edited(true)
		"pen":
			if stroke.size() > 1:
				main.plan.add("marks", {"view": "plan", "colour": main.pen_colour, "points": stroke})
				main.edited(true)
			elif not (drag["erase"] as Dictionary).is_empty():
				main.plan.remove(drag["erase"])
				main.edited(true)
			stroke = []
		"item", "opening", "wall", "corner", "turn", "size", "note":
			if trash_rect().has_point(point) and kind not in ["turn", "size"]:
				main.plan.remove(drag["element"])
				main.select("")
			elif kind == "item" and to_plan(point).distance_to(drag["start"]) < 2.0:
				# A click on a piece, not a drag: its card.
				main.details.show_piece(drag["element"])
			elif kind == "opening" and to_plan(point).distance_to(drag["start"]) < 2.0:
				# A click on a door, not a drag: it opens or shuts; on a sliding door of several
				# leaves, the leaf whose place it is slides.
				main.toggle_door(drag["element"], leaf_at(drag["element"], to_plan(point)))
			main.edited(true)
	drag = {}
	redraw()


func cancel() -> void:
	if drag.get("kind") in ["item", "opening", "wall", "corner", "turn", "size", "note"]:
		main.reload()
	drag = {}
	stroke = []
	redraw()


# ---- Adding ----

func nearest_wall(at: Vector2) -> Dictionary:
	var nearest := {}
	var distance := 200.0
	for wall: Dictionary in main.plan.list("walls"):
		var ends := wall_line(wall)
		var off := Geometry2D.get_closest_point_to_segment(at, ends[0], ends[1]).distance_to(at)
		if off < distance:
			nearest = wall
			distance = off
	return nearest


func add(choice: String, at: Vector2) -> void:
	var added := {}
	# A real model ("model:" and its id): its name and real size, its kind for the outline.
	if choice.begins_with("model:"):
		var entry: Dictionary = main.models.entry(choice.trim_prefix("model:"))
		var piece := {"name": entry.get("name", "Model"), "model": entry.get("id"), "at": Plan.pair(at),
			"size": entry.get("size", [60, 60, 60]).duplicate(), "rotation": 0}
		if Furniture.KINDS.has(entry.get("category")):
			piece["kind"] = entry.get("category")
		if entry.has("elevation"):
			piece["elevation"] = entry.get("elevation")
		added = main.plan.add("items", piece)
	match choice:
		"Sofa", "Bed", "Table", "Chair", "Wardrobe", "Desk", "Counter", "Plant":
			added = main.plan.add("items", {"name": choice, "kind": choice.to_lower(), "at": Plan.pair(at),
				"size": Furniture.KINDS[choice.to_lower()].duplicate(), "rotation": 0})
		"Box":
			added = main.plan.add("items", {"name": "Box", "at": Plan.pair(at), "size": [60, 60, 75], "rotation": 0})
		"Wall":
			added = main.plan.add("walls", {"from": Plan.pair(at), "to": Plan.pair(at + Vector2(200, 0)),
				"height": main.plan.default_height(), "thickness": 10})
		"Door", "Window":
			var wall := nearest_wall(at)
			if wall.is_empty():
				main.say("A door or a window goes on a wall: let it go nearer one.")
				return
			added = {"type": choice.to_lower(), "wall": wall["id"], "at": 0, "width": 80 if choice == "Door" else 120,
				"height": 205 if choice == "Door" else 120, "sill": 0 if choice == "Door" else 90}
			added = main.plan.add("openings", added)
			slide(added, at)
	main.select(str(added.get("id", "")))
	main.edited(true)


# ---- Drawing ----

func _draw() -> void:
	var font: Font = main.font
	draw_rect(Rect2(Vector2.ZERO, size), Look.GROUND)
	draw_grid()
	var rooms: Array = main.plan.list("rooms")
	for index in rooms.size():
		var points := PackedVector2Array()
		for point: Variant in rooms[index].get("points", []):
			points.append(to_screen(Plan.v2(point)))
		if points.size() >= 3 and not Geometry2D.triangulate_polygon(points).is_empty():
			draw_colored_polygon(points, Look.FLOORS[index % Look.FLOORS.size()])
	for wall: Dictionary in main.plan.list("walls"):
		draw_wall(wall)
	for opening: Dictionary in main.plan.list("openings"):
		draw_opening(opening)
	# Like with like, fills, then lines, then words: each run is one batch for the GPU.
	var items: Array = main.plan.list("items")
	for item: Dictionary in items:
		draw_item_fill(item)
	for item: Dictionary in items:
		draw_item_lines(item)
	for mark: Dictionary in main.plan.list("marks"):
		if mark.get("view") == "plan":
			draw_stroke(mark.get("points", []), mark.get("colour"))
	draw_stroke(stroke, main.pen_colour)
	if main.erasing() and pointer != Vector2.INF:
		draw_rect(Rect2(pointer - Vector2(10, 10), Vector2(20, 20)), Look.YELLOW, false, 2.0)
	for index in rooms.size():
		draw_room_name(rooms[index], font)
	for item: Dictionary in items:
		draw_item_name(item, font)
	# A note is its "?"; its text shows while it is selected or the pointer is on it.
	for note: Dictionary in main.plan.list("notes"):
		var at := to_screen(Plan.v2(note.get("at")))
		var open: bool = main.lit(note.get("id")) or at.distance_to(get_local_mouse_position()) < 10.0
		draw_rect(Rect2(at - Vector2(8, 8), Vector2(16, 16)), Look.YELLOW if open else Look.PANEL)
		draw_rect(Rect2(at - Vector2(8, 8), Vector2(16, 16)), Look.YELLOW, false, 1.5)
		draw_string(font, at + Vector2(-4, 5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Look.GROUND if open else Look.YELLOW)
		if open:
			var lines := font.get_multiline_string_size(str(note.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, 300, 13)
			var box := Rect2(at + Vector2(12, -8), lines + Vector2(12, 8))
			draw_rect(box, Color(Look.PANEL, 0.95))
			draw_rect(box, Look.YELLOW, false, 1.0)
			draw_multiline_string(font, box.position + Vector2(6, 17), str(note.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, 300, 13, -1, Look.YELLOW)
	draw_selection(font)
	if main.view_3d.moving().get("kind") == "item":
		draw_guides(main.view_3d.moving()["element"], font)
	if drag.get("kind") == "item":
		draw_guides(drag["element"], font)
	if drag.get("kind") in ["item", "opening", "wall", "corner", "note"]:
		var bin := trash_rect()
		var over := bin.has_point(drag.get("last", Vector2.ZERO))
		draw_rect(bin, Color(Look.pen("red"), 0.35) if over else Color(Look.PANEL, 0.85))
		draw_rect(bin, Look.pen("red") if over else Look.GREY, false, 1.5)
		draw_string(font, bin.position + Vector2(0, 38), "remove", HORIZONTAL_ALIGNMENT_CENTER, bin.size.x, 12, Look.TEXT)
	if main.hint != "":
		draw_string(font, Vector2(14, size.y - 14), main.hint, HORIZONTAL_ALIGNMENT_LEFT, size.x - 120, 13, Look.GREY)
	if main.told != "":
		var wide := minf(font.get_string_size(main.told, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 20.0, size.x - 120.0)
		var box := Rect2(Vector2(8, size.y - 64), Vector2(wide, 26))
		draw_rect(box, Color(Look.PANEL, 0.92))
		draw_string(font, box.position + Vector2(10, 18), main.told, HORIZONTAL_ALIGNMENT_LEFT, wide - 20.0, 13, Look.YELLOW)
	if main.showing_example():
		draw_rect(example_line(), Color(Look.PANEL, 0.9))
		draw_string(font, example_line().position + Vector2(10, 21), "An example plan: click here to open yours, or ask the agent",
			HORIZONTAL_ALIGNMENT_LEFT, example_line().size.x - 20, 14, Look.YELLOW)


func draw_grid() -> void:
	var step := 100.0 * scale_px
	while step < 14.0:
		step *= 5.0
	var first := Vector2(fposmod(origin.x, step), fposmod(origin.y, step))
	var lines := PackedVector2Array()
	var x := first.x
	while x < size.x:
		lines.append_array([Vector2(x, 0), Vector2(x, size.y)])
		x += step
	var y := first.y
	while y < size.y:
		lines.append_array([Vector2(0, y), Vector2(size.x, y)])
		y += step
	draw_multiline(lines, Look.LINE, 1.0)


## A wall as a band of its thickness, with gaps where its doors and windows are.
func draw_wall(wall: Dictionary) -> void:
	var ends := wall_line(wall)
	var length := ends[0].distance_to(ends[1])
	if length < 0.5:
		return
	var along := (ends[1] - ends[0]) / length
	var half := along.orthogonal() * Plan.number(wall, "thickness", 10.0) / 2.0
	var gaps: Array = []
	for opening: Dictionary in main.plan.list("openings"):
		if opening.get("wall") == wall.get("id"):
			var at := Plan.number(opening, "at", 0.0)
			var width := Plan.number(opening, "width", 80.0)
			gaps.append(Vector2(at - width / 2.0, at + width / 2.0))
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var start := 0.0
	var colour := Look.YELLOW if main.lit(wall.get("id")) else Look.TEXT
	for gap: Vector2 in gaps + [Vector2(length, length)]:
		if gap.x > start:
			var a := ends[0] + along * start
			var b := ends[0] + along * minf(gap.x, length)
			draw_colored_polygon(PackedVector2Array([to_screen(a + half), to_screen(b + half), to_screen(b - half), to_screen(a - half)]), colour)
		start = maxf(start, gap.y)


## Which of a sliding door's leaves has its place under a point of the plan (in leaves' widths from
## the opening's start); -1 for another door.
func leaf_at(opening: Dictionary, at: Vector2) -> int:
	var count := int(Plan.number(opening, "leaves", 1.0))
	var wall: Dictionary = main.plan.wall_of(opening)
	if count < 2 or wall.is_empty():
		return -1
	var ends := wall_line(wall)
	var along := (ends[1] - ends[0]).normalized()
	var width := Plan.number(opening, "width", 80.0)
	var from := (at - (opening_middle(opening) - along * width / 2.0)).dot(along)
	return clampi(int(floor(from / width * count)), 0, count - 1)


func draw_opening(opening: Dictionary) -> void:
	var wall: Dictionary = main.plan.wall_of(opening)
	if wall.is_empty():
		return
	var ends := wall_line(wall)
	var along := (ends[1] - ends[0]).normalized()
	var middle := opening_middle(opening)
	var width := Plan.number(opening, "width", 80.0)
	var half := along.orthogonal() * Plan.number(wall, "thickness", 10.0) / 2.0
	var a := middle - along * width / 2.0
	var b := middle + along * width / 2.0
	var chosen: bool = main.lit(opening.get("id"))
	match opening.get("type", "door"):
		"window":
			var colour := Look.YELLOW if chosen else Look.GLASS
			draw_line(to_screen(a + half), to_screen(b + half), colour, 1.5)
			draw_line(to_screen(a - half), to_screen(b - half), colour, 1.5)
			draw_line(to_screen(a), to_screen(b), colour, 1.0)
		"door":
			var colour := Look.YELLOW if chosen else Look.GREY
			var angle := Plan.opened(opening)
			var open := angle > 0.0
			if opening.get("sliding", false) and int(Plan.number(opening, "leaves", 1.0)) > 1:
				# Its leaves, each on its own track across the wall, where each stands.
				var places := Plan.leaf_places(opening)
				var each := width / places.size()
				for index in places.size():
					var track := along.orthogonal() * (index - (places.size() - 1) / 2.0) * 4.5
					var from := a + along * each * float(places[index]) + track
					draw_line(to_screen(from), to_screen(from + along * each), colour, 3.0)
			elif opening.get("sliding", false):
				# Its panel in front of the wall, in the opening or slid beside it.
				var aside := along * (width if open else 0.0)
				draw_line(to_screen(a - aside - half * 1.6), to_screen(b - aside - half * 1.6), colour, 3.0)
			else:
				var swing := along.orthogonal() * width * (1.0 if opening.get("side", "left") == "left" else -1.0)
				# Hung at the opening's start, or at its end ("hinge": "end"), the leaf reaching back.
				var reach := along
				if opening.get("hinge", "") == "end":
					reach = -along
					var other := a
					a = b
					b = other
				# Open, its leaf square to the wall and its swing; shut, the leaf in the opening.
				draw_line(to_screen(a), to_screen(a + reach * width * cos(angle) + swing * sin(angle)), colour, 1.5 if open else 3.0)
				var arc := PackedVector2Array()
				for step in 13:
					var turn := step / 12.0 * PI / 2.0
					arc.append(to_screen(a + (reach * width).rotated(turn * signf(reach.cross(swing)))))
				draw_polyline(arc, colour if open else Color(colour, 0.35), 1.0)
		_:
			draw_line(to_screen(a), to_screen(b), Look.GREY if not chosen else Look.YELLOW, 1.0)


func draw_room_name(room: Dictionary, font: Font) -> void:
	var points: Array = room.get("points", [])
	if points.size() < 3:
		return
	var polygon := PackedVector2Array()
	for point: Variant in points:
		polygon.append(Plan.v2(point))
	var area := 0.0
	for index in polygon.size():
		area += polygon[index].cross(polygon[(index + 1) % polygon.size()])
	# In the room's top left corner, smaller where the room is narrow, as far as it fits.
	var box := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		box = box.expand(point)
	var wide := box.size.x * scale_px - 8.0
	var name := str(room.get("name", ""))
	var size := 13 if font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x < wide else 10
	if wide < 24.0 or box.size.y * scale_px < 30.0:
		return
	var at := to_screen(box.position) + Vector2(5, size + 4)
	draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, wide, size, Color(Look.TEXT, 0.8))
	draw_string(font, at + Vector2(0, 13), "%.1f m²" % (absf(area) / 20000.0), HORIZONTAL_ALIGNMENT_LEFT, wide, 10, Look.GREY)


func item_outline(item: Dictionary) -> PackedVector2Array:
	var screen := PackedVector2Array()
	var notch: Array = item.get("notch", []) if item.get("notch") is Array else []
	if notch.size() < 2:
		for corner in item_corners(item):
			screen.append(to_screen(corner))
		return screen
	# An L: its "notch" (width, depth) cut from a front corner, the right one as one faces it (a
	# negative width the left one).
	var half := Plan.v2(item.get("size", [60, 60, 60])) / 2.0
	var w := minf(absf(float(notch[0])), half.x * 2.0)
	var d := minf(float(notch[1]), half.y * 2.0)
	var points := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y - d), Vector2(half.x - w, half.y - d),
		Vector2(half.x - w, half.y), Vector2(-half.x, half.y)]
	if float(notch[0]) < 0.0:
		points = [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x + w, half.y),
			Vector2(-half.x + w, half.y - d), Vector2(-half.x, half.y - d)]
	var at := Plan.v2(item.get("at"))
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	for point: Vector2 in points:
		screen.append(to_screen(at + point.rotated(turn)))
	return screen


## Whether a piece is overhead (a beam, a pendant: its bottom 180 cm up or more), which the plan
## draws faint and dashed, as plans draw what is above the head.
static func overhead(item: Dictionary) -> bool:
	return Plan.number(item, "elevation", 0.0) >= 180.0


func draw_item_fill(item: Dictionary) -> void:
	if not overhead(item):
		draw_colored_polygon(item_outline(item), Look.fill(str(item.get("name", ""))))


func draw_item_lines(item: Dictionary) -> void:
	var screen := item_outline(item)
	var chosen: bool = main.lit(item.get("id"))
	screen.append(screen[0])
	if overhead(item) and not chosen:
		for index in screen.size() - 1:
			draw_dashed_line(screen[index], screen[index + 1], Color(Look.EDGE, 0.35), 1.0, 4.0)
		return
	draw_polyline(screen, Look.YELLOW if chosen else Look.EDGE, 2.0 if chosen else 1.2)
	draw_kind(item)


func draw_item_name(item: Dictionary, font: Font) -> void:
	if overhead(item):
		return
	var size_cm := Plan.v2(item.get("size", [60, 60, 60]))
	# Its name where it fits across the piece as it lies.
	var across := size_cm.x * scale_px if fposmod(Plan.number(item, "rotation", 0.0) + 45.0, 180.0) < 90.0 else size_cm.y * scale_px
	var name := str(item.get("name", ""))
	if minf(size_cm.x, size_cm.y) * scale_px > 14.0 and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x < across - 4.0:
		var at := to_screen(Plan.v2(item.get("at")))
		draw_string(font, at + Vector2(-across / 2.0, 4), name, HORIZONTAL_ALIGNMENT_CENTER, across, 11, Look.TEXT)


## A piece's kind from above, as its 3D parts marked for the plan show it: a sofa's back and arms,
## a bed's pillows, a plant's leaves.
func draw_kind(item: Dictionary) -> void:
	var at := Plan.v2(item.get("at"))
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	for outline in Furniture.from_above(str(item.get("kind", "box")), item.get("size", [60, 60, 60])):
		var screen := PackedVector2Array()
		for point in outline:
			screen.append(to_screen(at + point.rotated(turn)))
		draw_polyline(screen, Look.KIND, 1.0)


func draw_stroke(points: Array, colour: Variant) -> void:
	if points.size() < 2:
		return
	var screen := PackedVector2Array()
	for point: Variant in points:
		screen.append(to_screen(Plan.v2(point)))
	draw_polyline(screen, Look.pen(colour), 3.0, true)


## A piece held in a drag turns by the wheel, 15° a notch, in the plan and in 3D.
func turn_by(item: Dictionary, degrees: float) -> void:
	item["rotation"] = fposmod(snappedf(Plan.number(item, "rotation", 0.0) + degrees, 15.0), 360.0)
	main.edited(false)


## A piece's half extents along the plan's walls: how far it reaches along a unit direction.
func reach(item: Dictionary, along: Vector2) -> float:
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	var size_cm: Array = item.get("size", [60, 60, 60])
	return absf(float(size_cm[0]) / 2.0 * Vector2.RIGHT.rotated(turn).dot(along)) + \
		absf(float(size_cm[1]) / 2.0 * Vector2.DOWN.rotated(turn).dot(along))


## Where a piece moved to `at` settles: a side within SNAP of a wall's face goes flush against it,
## and in a corner against both walls, as furniture stands in a room. Pushed into a wall, it stops
## at the face, until its middle is past the wall: then it stands on the other side.
func settled(item: Dictionary, at: Vector2) -> Vector2:
	var first := Vector2.ZERO
	for pass_index in 2:
		var best := {}
		for wall: Dictionary in main.plan.list("walls"):
			var ends := wall_line(wall)
			var length := ends[0].distance_to(ends[1])
			if length < 1.0:
				continue
			var along := (ends[1] - ends[0]) / length
			var across := along.orthogonal()
			if pass_index == 1 and absf(across.dot(first)) > 0.5:
				continue
			var on := (at - ends[0]).dot(along)
			var beside := reach(item, along)
			if on + beside < 0.0 or on - beside > length:
				continue
			var side := (at - ends[0]).dot(across)
			var gap := absf(side) - Plan.number(wall, "thickness", 10.0) / 2.0 - reach(item, across)
			if gap < SNAP and gap > -reach(item, across) and absf(gap) < best.get("gap", INF):
				best = {"gap": absf(gap), "by": across * signf(side) * -gap, "across": across}
		if best.is_empty():
			break
		at += best["by"]
		first = best["across"]
	return at


## How far a piece stands from the walls on each of its four sides, up to GUIDES: lines in the
## plan's centimetres, [from, to], for the plan and the 3D view to draw while it moves.
func guides(item: Dictionary) -> Array:
	var found := []
	var at := Plan.v2(item.get("at"))
	var turn := deg_to_rad(Plan.number(item, "rotation", 0.0))
	for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var way := side.rotated(turn)
		var start := at + way * reach(item, way)
		var nearest := GUIDES
		for wall: Dictionary in main.plan.list("walls"):
			var ends := wall_line(wall)
			var met: Variant = Geometry2D.segment_intersects_segment(start, start + way * GUIDES * 2.0, ends[0], ends[1])
			var facing := absf(way.dot((ends[1] - ends[0]).normalized().orthogonal()))
			if met == null or facing < 0.3:
				continue
			var far := start.distance_to(met) - Plan.number(wall, "thickness", 10.0) / 2.0 / facing
			if far > -1.0 and far < nearest:
				nearest = far
		if nearest < GUIDES:
			found.append([start, start + way * maxf(nearest, 0.0)])
	return found


## The guides as lines with their centimetres, in the plan.
func draw_guides(item: Dictionary, font: Font) -> void:
	for guide: Array in guides(item):
		var from := to_screen(guide[0])
		var to := to_screen(guide[1])
		draw_line(from, to, Look.YELLOW, 1.0)
		var label := "%d" % roundi((guide[0] as Vector2).distance_to(guide[1]))
		var middle := (from + to) / 2.0
		draw_rect(Rect2(middle - Vector2(17, 9), Vector2(34, 17)), Color(Look.PANEL, 0.9))
		draw_string(font, middle + Vector2(-17, 4), label, HORIZONTAL_ALIGNMENT_CENTER, 34, 12, Look.YELLOW)


func draw_selection(font: Font) -> void:
	var selected: Dictionary = main.plan.find(main.selected)
	var kind: String = main.plan.list_of(selected)
	var label := ""
	var at := Vector2.ZERO
	match kind:
		"items":
			var handle := turn_handle(selected)
			draw_line(to_screen(Plan.v2(selected.get("at"))), handle, Look.YELLOW, 1.0)
			draw_circle(handle, 6.0, Look.YELLOW)
			for corner in item_corners(selected):
				draw_rect(Rect2(to_screen(corner) - Vector2(4, 4), Vector2(8, 8)), Look.YELLOW)
			var size_cm: Array = selected.get("size", [0, 0, 0])
			label = "%s  %s × %s × %s cm" % [selected.get("name", ""), Plan.inline(size_cm[0]), Plan.inline(size_cm[1]), Plan.inline(size_cm[2] if size_cm.size() > 2 else 0)]
			at = to_screen(Plan.v2(selected.get("at")))
		"walls":
			var ends := wall_line(selected)
			label = "wall %s  %d cm long, %d cm high" % [selected.get("id"), roundi(ends[0].distance_to(ends[1])), roundi(Plan.number(selected, "height", 0.0))]
			at = to_screen((ends[0] + ends[1]) / 2.0)
		"openings":
			label = "%s %s  %d cm wide" % [selected.get("type", ""), selected.get("id"), roundi(Plan.number(selected, "width", 0.0))]
			at = to_screen(opening_middle(selected))
	if label != "":
		var wide := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0
		var box := Rect2(at + Vector2(-wide / 2.0, 22), Vector2(wide, 20))
		draw_rect(box, Color(Look.PANEL, 0.9))
		draw_string(font, box.position + Vector2(6, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Look.YELLOW)
