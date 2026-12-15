extends RefCounted
## A home's plan, as its file has it: centimetres, x to the right and y down the plan, heights up.
## walls: {id, from: [x, y], to: [x, y], height, thickness}
## openings: {id, type: door|window|opening, wall, at (from the wall's start to the middle), width, height, sill}
## rooms: {id, name, points: [[x, y], ...]}
## items: {id, name, kind, at: [x, y], size: [width, depth, height], rotation (degrees), elevation};
##   kind is one of furniture.gd's generic shapes, or a box without one
## notes: {id, at: [x, y], text}
## marks: {id, view: plan|3d, points: [[x, y], ...] or [[x, y, z], ...]}: the person's pen

const LISTS := ["walls", "openings", "rooms", "items", "notes", "marks"]
const PREFIX := {"walls": "w", "openings": "o", "rooms": "r", "items": "i", "notes": "n", "marks": "m"}

var data := {}


func _init() -> void:
	for name: String in LISTS:
		data[name] = []


## Reads a plan's text: false if it is not one (a file half written, or another file).
func read(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or not (parsed as Dictionary).get("walls") is Array:
		return false
	data = parsed
	for name: String in LISTS:
		if not data.get(name) is Array:
			data[name] = []
	return true


## The room whose floor holds a point (cm), or {}.
func room_at(point: Vector2) -> Dictionary:
	for room: Dictionary in data["rooms"]:
		var outline := PackedVector2Array((room.get("points", []) as Array).map(func(at: Variant) -> Vector2: return v2(at)))
		if outline.size() >= 3 and Geometry2D.is_point_in_polygon(point, outline):
			return room
	return {}


func list(name: String) -> Array:
	return data[name]


func find(id: String) -> Dictionary:
	for name: String in LISTS:
		for element: Dictionary in data[name]:
			if element.get("id") == id:
				return element
	return {}


func list_of(element: Dictionary) -> String:
	for name: String in LISTS:
		if (data[name] as Array).has(element):
			return name
	return ""


func new_id(list_name: String) -> String:
	var prefix: String = PREFIX[list_name]
	var highest := 0
	for name: String in LISTS:
		for element: Dictionary in data[name]:
			var id := str(element.get("id", ""))
			if id.begins_with(prefix) and id.substr(prefix.length()).is_valid_int():
				highest = maxi(highest, id.substr(prefix.length()).to_int())
	return "%s%d" % [prefix, highest + 1]


func add(list_name: String, element: Dictionary) -> Dictionary:
	var added := {"id": new_id(list_name)}
	added.merge(element)
	(data[list_name] as Array).append(added)
	return added


## Takes an element out, and a wall's openings with it.
func remove(element: Dictionary) -> void:
	var name := list_of(element)
	if name == "":
		return
	(data[name] as Array).erase(element)
	if name == "walls":
		for opening: Dictionary in (data["openings"] as Array).duplicate():
			if opening.get("wall") == element.get("id"):
				(data["openings"] as Array).erase(opening)


static func v2(value: Variant) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


## Whether the eraser's path from one pointer event to the next passes within 10 px of a line
## through points (on the screen; Vector2.INF where one is not shown). Godot gives a moving
## pointer one event a frame, so on a slow frame a quick hand's events are far apart.
static func crosses(from: Vector2, to: Vector2, points: PackedVector2Array) -> bool:
	for index in points.size():
		var here := points[index]
		var there := points[mini(index + 1, points.size() - 1)]
		if here == Vector2.INF or there == Vector2.INF:
			continue
		var closest := Geometry2D.get_closest_points_between_segments(from, to, here, there)
		if closest[0].distance_to(closest[1]) < 10.0:
			return true
	return false


static func pair(point: Vector2) -> Array:
	return [snappedf(point.x, 1.0), snappedf(point.y, 1.0)]


static func number(element: Dictionary, key: String, otherwise: float) -> float:
	var value: Variant = element.get(key)
	return float(value) if value is float or value is int else otherwise


## How far a door stands open, in radians: "open" true (or none) square to the wall, false shut, a
## number that many degrees (up to 180, flat against the wall it swings to).
static func opened(opening: Dictionary) -> float:
	var value: Variant = opening.get("open", true)
	if value is bool:
		return PI / 2.0 if value else 0.0
	return deg_to_rad(clampf(number(opening, "open", 90.0), 0.0, 180.0))


## A sliding door's leaves ("leaves": how many, each on its own track): where each stands, in leaves'
## widths from the opening's start: shut in its own place, slid ("slid": true or false for each,
## else the door's "open") to the start, or to the end ("stack": "end"), behind the one there.
static func leaf_places(opening: Dictionary) -> Array:
	var count := maxi(1, int(number(opening, "leaves", 1.0)))
	var stack := count - 1 if opening.get("stack", "") == "end" else 0
	var slid: Variant = opening.get("slid", [])
	var places := []
	for index in count:
		var open: bool = (slid as Array)[index] == true if slid is Array and index < (slid as Array).size() else opened(opening) > 0.0
		places.append(stack if open else index)
	return places


func wall_of(opening: Dictionary) -> Dictionary:
	for wall: Dictionary in data["walls"]:
		if wall.get("id") == opening.get("wall"):
			return wall
	return {}


func default_height() -> float:
	var highest := 0.0
	for wall: Dictionary in data["walls"]:
		highest = maxf(highest, number(wall, "height", 0.0))
	return highest if highest > 0.0 else 240.0


## What the plan covers: its walls, rooms and items.
func bounds() -> Rect2:
	var points: Array[Vector2] = []
	for wall: Dictionary in data["walls"]:
		points.append(v2(wall.get("from")))
		points.append(v2(wall.get("to")))
	for room: Dictionary in data["rooms"]:
		for point: Variant in room.get("points", []):
			points.append(v2(point))
	for item: Dictionary in data["items"]:
		points.append(v2(item.get("at")))
	if points.is_empty():
		return Rect2(0, 0, 500, 400)
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points:
		box = box.expand(point)
	return box.grow(30.0)


## The file's text: each element on a line of its own.
func text() -> String:
	var lines := ["{"]
	var keys: Array = []
	for key: Variant in data:
		if not LISTS.has(key):
			keys.append(key)
	keys.append_array(LISTS)
	for index in keys.size():
		var key: String = keys[index]
		var value: Variant = data[key]
		var line := "  %s: " % JSON.stringify(key)
		if value is Array and LISTS.has(key):
			var elements: PackedStringArray = []
			for element: Variant in value:
				elements.append("    " + inline(element))
			line += "[]" if elements.is_empty() else "[\n" + ",\n".join(elements) + "\n  ]"
		else:
			line += inline(value)
		lines.append(line + ("," if index < keys.size() - 1 else ""))
	lines.append("}")
	return "\n".join(lines) + "\n"


## One value as JSON on one line, whole numbers without a fraction.
static func inline(value: Variant) -> String:
	if value is Dictionary:
		var parts: PackedStringArray = []
		for key: Variant in value:
			parts.append("%s: %s" % [JSON.stringify(str(key)), inline(value[key])])
		return "{" + ", ".join(parts) + "}"
	if value is Array:
		var parts: PackedStringArray = []
		for element: Variant in value:
			parts.append(inline(element))
		return "[" + ", ".join(parts) + "]"
	if value is float:
		var rounded := snappedf(value, 0.1)
		return str(int(rounded)) if is_equal_approx(rounded, roundf(rounded)) else str(rounded)
	return JSON.stringify(value)
