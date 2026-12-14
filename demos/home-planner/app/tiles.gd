extends PanelContainer
## The tiles: the surfaces of floors, walls and ceilings (textures, drawn tiles, paints, the
## person's own photos), from the catalog and the person's items (category material). One chosen,
## a click in 3D or on the plan lays it on what the target says: a room's floor, its walls, one
## wall or its ceiling; on walls between the heights given (a band: a dado, a splashback), else
## over the whole height.

const Look := preload("res://look.gd")
const WIDE := 330.0

var main: Node
var targets := {} # floor, wall, ceiling -> its button
var list := ItemList.new()
var from_cm := LineEdit.new()
var to_cm := LineEdit.new()
var shown_ids: Array = []
var icons_made := {} # tile id -> whether its icon is its texture yet


func _ready() -> void:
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	# What a click lays it on: a room's floor, its walls (each face looking into it), one wall (both
	# its faces), a room's ceiling.
	for target: String in ["floor", "walls", "wall", "ceiling"]:
		var button := Button.new()
		button.text = {"floor": "Floor", "walls": "Walls", "wall": "A wall", "ceiling": "Ceiling"}[target]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.button_pressed = target == "floor"
		button.pressed.connect(choose_target.bind(target))
		targets[target] = button
		row.add_child(button)
	column.add_child(row)
	var band := HBoxContainer.new()
	var label := Label.new()
	label.text = "Band (cm)"
	band.add_child(label)
	for field: LineEdit in [from_cm, to_cm]:
		field.placeholder_text = "from" if field == from_cm else "to"
		field.custom_minimum_size = Vector2(70, 0)
		band.add_child(field)
	column.add_child(band)
	list.custom_minimum_size = Vector2(WIDE - 20, 300)
	list.fixed_icon_size = Vector2i(24, 24)
	list.focus_mode = Control.FOCUS_NONE
	list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = Color(Look.YELLOW, 0.18)
	chosen.border_color = Look.YELLOW
	chosen.set_border_width_all(1)
	for state: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		list.add_theme_stylebox_override(state, chosen)
	list.add_theme_color_override("font_color", Look.TEXT)
	list.add_theme_color_override("font_selected_color", Look.YELLOW)
	list.item_selected.connect(func(index: int) -> void:
		main.tile = str(shown_ids[index])
		main.models.tile(main.tile)
		main.say("%s: click where it goes, in 3D or on the plan." % list.get_item_text(index)))
	column.add_child(list)
	var hint := Label.new()
	hint.text = "A photo of yours becomes one: ask the agent."
	hint.add_theme_color_override("font_color", Look.GREY)
	hint.add_theme_font_size_override("font_size", 12)
	column.add_child(hint)
	visibility_changed.connect(func() -> void:
		if visible:
			fill()
		else:
			main.tile = ""
			list.deselect_all())


func choose_target(target: String) -> void:
	for each: String in targets:
		targets[each].button_pressed = each == target


func target() -> String:
	for each: String in targets:
		if targets[each].button_pressed:
			return each
	return "floor"


## The band given, in cm, or [] for the whole wall.
func band() -> Array:
	if from_cm.text.strip_edges() == "" or to_cm.text.strip_edges() == "":
		return []
	return [float(from_cm.text), float(to_cm.text)]


## The tiles, the person's own first, each with its swatch: a paint's colour, a texture once here.
func fill() -> void:
	main.models.read_catalogs()
	var entries: Array = main.models.entries.values().filter(func(entry: Dictionary) -> bool: return entry.get("category") == "material")
	# The person's own first, then the paints (at once), then the rest (brought when chosen); each
	# group in the catalog's order.
	var rank := func(entry: Dictionary) -> Array:
		return [0 if entry.get("own", false) else (1 if entry.has("colour") else 2), entries.find(entry)]
	var ranked := entries.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) < rank.call(b))
	entries = ranked
	list.clear()
	shown_ids.clear()
	icons_made.clear()
	for entry: Dictionary in entries:
		shown_ids.append(entry.get("id"))
		list.add_item(str(entry.get("name", entry.get("id"))), swatch(Color(str(entry.get("colour", entry.get("swatch", "#77736c"))))))


func _process(_delta: float) -> void:
	if not visible:
		return
	# Each texture's swatch once its maps are here.
	for index in shown_ids.size():
		var id := str(shown_ids[index])
		if icons_made.get(id, false):
			continue
		var made: StandardMaterial3D = main.models.tiles.get(id) as StandardMaterial3D
		if made != null and made.albedo_texture != null:
			list.set_item_icon(index, made.albedo_texture)
			icons_made[id] = true


static func swatch(colour: Color) -> Texture2D:
	var image := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(colour)
	return ImageTexture.create_from_image(image)
