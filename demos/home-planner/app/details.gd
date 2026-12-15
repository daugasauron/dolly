extends PanelContainer
## A model's card: a click on one in the Objects view, or on a piece in the plan or the 3D view,
## shows it turning in a small view of its own (brought or made first, which the busy line shows),
## with its name, kind, real size, source, licence and author. A model is added to the plan from
## here (one made to measure at the size typed); a piece is swapped for another model, turned or
## taken away.

const Look := preload("res://look.gd")
const WIDE := 300.0

var main: Node
var entry := {} # the model's catalog entry
var piece := {} # the piece shown, or {} for a model from the Objects view
var swapping := "" # the piece whose model the next click in the Objects view replaces
var port := SubViewport.new()
var turner := Node3D.new()
var camera := Camera3D.new()
var shown := "" # the model's key in the small view
var title := Label.new()
var lines := Label.new()
var sizes: Array[LineEdit] = []
var size_row := HBoxContainer.new()
var buttons := HBoxContainer.new()


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(WIDE, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Look.PANEL
	box.border_color = Look.YELLOW
	box.set_border_width_all(1)
	box.set_content_margin_all(10)
	add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	# Its actions first, where they stay as the text under them grows.
	buttons.add_theme_constant_override("separation", 6)
	column.add_child(buttons)
	# The small view: its own world, a light from over the shoulder, the model turning.
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size = Vector2(WIDE - 20, 150)
	port.own_world_3d = true
	port.transparent_bg = false
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Look.GROUND
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.75, 0.75, 0.78)
	port.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	port.add_child(sun)
	port.add_child(turner)
	port.add_child(camera)
	frame.add_child(port)
	column.add_child(frame)
	title.add_theme_color_override("font_color", Look.YELLOW)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = WIDE - 20 # a width to wrap at, without which a wrapped label stands tall
	column.add_child(title)
	lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.custom_minimum_size.x = WIDE - 20
	lines.add_theme_font_size_override("font_size", 13)
	column.add_child(lines)
	# A piece made to measure: its size, typed before it is added.
	var label := Label.new()
	label.text = "Size (cm)"
	size_row.add_child(label)
	for axis in ["W", "D", "H"]:
		var field := LineEdit.new()
		field.placeholder_text = axis
		field.custom_minimum_size = Vector2(58, 0)
		sizes.append(field)
		size_row.add_child(field)
	column.add_child(size_row)


## The card of a model from the Objects view.
func show_model(id: String) -> void:
	if swapping != "":
		swap(id)
		return
	piece = {}
	open(main.models.entry(id))


## The card of a piece placed: its model's, or its own for a piece without one.
func show_piece(element: Dictionary) -> void:
	piece = element
	open(main.models.entry(str(element.get("model", ""))))


func open(of: Dictionary) -> void:
	entry = of
	var size_cm: Array = piece.get("size", entry.get("size", [60, 60, 60]))
	title.text = str(piece.get("name", entry.get("name", "A piece")))
	var said := PackedStringArray()
	said.append("%s · %d × %d × %d cm (W × D × H)" % [str(entry.get("category", piece.get("kind", "piece"))), size_cm[0], size_cm[1], size_cm[2]])
	if entry.get("own", false):
		said.append("Your item, from %s" % ", ".join(entry.get("files", []).map(func(file: Dictionary) -> String: return str(file.get("path")))))
	elif entry.has("generator"):
		said.append("Made to measure by Blender (%s%s)" % [entry["generator"], ", " + ", ".join(entry["options"]) if entry.has("options") else ""])
	if entry.has("licence"):
		said.append("%s · %s" % [entry["licence"], entry.get("author", "")])
	if entry.has("source"):
		said.append(str(entry["source"]))
	if entry.is_empty():
		said.append("No model: the plan's simple shape for its kind.")
	lines.text = "\n".join(said)
	size_row.visible = piece.is_empty() and entry.has("generator")
	for axis in 3:
		sizes[axis].text = str(roundi(float(size_cm[axis])))
	# Out of the row at once, so that the card's size below is that of the new ones.
	for old in buttons.get_children():
		buttons.remove_child(old)
		old.queue_free()
	var actions := [["Add to plan", add_to_plan], ["Close", close]] if piece.is_empty() else \
		[["Swap model", begin_swap], ["Rotate", rotate_piece], ["Delete", delete_piece], ["Close", close]]
	for action: Array in actions:
		var button := Button.new()
		button.text = action[0]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(action[1])
		buttons.add_child(button)
	for old in turner.get_children():
		old.queue_free()
	shown = ""
	visible = true
	reset_size()


## The size it is shown and added at: a piece's, the typed one for a model made to measure.
func size_cm() -> Array:
	if not piece.is_empty():
		return piece.get("size", [60, 60, 60])
	if entry.has("generator"):
		return sizes.map(func(field: LineEdit) -> float: return maxf(float(field.text), 1.0))
	return entry.get("size", [60, 60, 60])


func _process(delta: float) -> void:
	if not visible:
		return
	turner.rotate_y(delta * 0.6)
	if entry.is_empty() or shown != "":
		return
	var copy: Node3D = main.models.copy(str(entry.get("id")), size_cm())
	if copy == null:
		return
	shown = main.models.key(str(entry.get("id")), size_cm())
	var bounds: AABB = main.models.bounds[shown]
	var scale_by := float(entry.get("scale", 1.0)) * float(piece.get("scale", 1.0))
	copy.position = -bounds.get_center() * scale_by
	copy.scale = Vector3.ONE * scale_by
	turner.add_child(copy)
	var reach := bounds.size.length() * scale_by
	camera.position = Vector3(0, reach * 0.35, reach * 1.1)
	camera.look_at(Vector3.ZERO)


func add_to_plan() -> void:
	var at: Vector2 = main.plan_view.to_plan(main.plan_box.size / 2.0)
	main.plan_view.add("model:%s" % entry.get("id"), at)
	if entry.has("generator"):
		var added: Dictionary = main.plan.find(main.selected)
		added["size"] = size_cm()
		main.edited(true)
	main.say("%s added in the middle of the plan's view: drag it where it goes." % entry.get("name", "The model"))
	close()


func begin_swap() -> void:
	swapping = str(piece.get("id"))
	main.objects_button.button_pressed = true
	main.say("Choose its new model in the Objects view.")


func swap(id: String) -> void:
	var element: Dictionary = main.plan.find(swapping)
	swapping = ""
	if element.is_empty():
		return
	var chosen: Dictionary = main.models.entry(id)
	element["model"] = id
	if not chosen.has("generator"):
		element["size"] = chosen.get("size", element.get("size")).duplicate()
	main.edited(true)
	main.objects_button.button_pressed = false
	show_piece(element)


func rotate_piece() -> void:
	piece["rotation"] = int(float(piece.get("rotation", 0)) + 90.0) % 360
	main.edited(true)


func delete_piece() -> void:
	main.plan.remove(piece)
	main.select("")
	main.edited(true)
	close()


func close() -> void:
	visible = false
	piece = {}
	swapping = ""
