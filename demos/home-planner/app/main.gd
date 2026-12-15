extends Control
## Home planner: the agent on the left; on the right the plan from above and, under it, in 3D.
## The plan is a file, the newest plan in ~/plans: what the views change is written to it, and
## what changes it (the agent's commands, an upload) is shown at once. Three buttons: Files (what
## the app sees, and uploads), Objects (what can be placed) and the pen, in colours.
## The agent asks for a picture of both views through a file (`plan shot`), and each thing said to
## it goes with one (Pi's home-planner extension asks the same way).

const Look := preload("res://look.gd")
const Plan := preload("res://plan.gd")
const PlanView := preload("res://plan_view.gd")
const View3D := preload("res://view_3d.gd")
const Agent := preload("res://agent.gd")
const Objects := preload("res://objects.gd")
const Files := preload("res://files.gd")
const Models := preload("res://models.gd")
const Renders := preload("res://renders.gd")
const Busy := preload("res://busy.gd")
const Details := preload("res://details.gd")
const Tiles := preload("res://tiles.gd")
const SHOT_REQUEST := "/tmp/home-planner/shot.request"
const UNDO_REQUEST := "/tmp/home-planner/undo.request" # "undo" said to Pi, for a screen without keys
const PICK_REQUEST := "/tmp/home-planner/pick.request" # "ID X Y H ANSWER": `plan pick`, what a click there chooses

var plans := OS.get_environment("HOME").path_join("plans")
var plan := Plan.new()
var path := ""
var shown_text := ""
var history: Array[String] = []
var selected := ""
var flashed := {} # element id -> seconds it stays lit after another program changed it
var pen := false
var pen_colour := "red" # a name of Look.PENS
var tile := "" # the tile a click lays, chosen in the Tiles view
var swatches := VBoxContainer.new() # the pen's colours, under it while it is on
var font: Font
var hint := "Drag furniture to move it · drag the floor to slide the plan · wheel or two fingers to zoom · Objects to add"
var told := "" # what the app tells the person, over the plan for a few seconds
var told_for := 0.0
var hint3d := "Drag furniture to move it · right button to look round · W A S D to move · Q E lower and raise the eye · wheel to go in"

var plan_view := PlanView.new()
var plan_box := SubViewportContainer.new()
var sides := SplitContainer.new()
var agent_panel := PanelContainer.new()
var view_3d := View3D.new()
var agent := Agent.new()
var pen_button := Button.new()
var files_button := Button.new()
var objects_button := Button.new()
var objects := Objects.new()
var files := Files.new()
var models := Models.new()
var renders := Renders.new()
var busy := Busy.new()
var details := Details.new()
var tiles_panel := Tiles.new()
var tiles_button := Button.new()
var render_button := Button.new()
var watched := 0.0
var served_shot := ""
var served_pick := ""


func _ready() -> void:
	font = Look.font()
	theme = make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ground := ColorRect.new()
	ground.color = Look.GROUND
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	sides.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sides)
	agent_panel.size_flags_stretch_ratio = 0.42
	agent_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	agent_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	models.main = self
	add_child(models)
	agent.main = self
	agent_panel.add_child(agent)
	sides.add_child(agent_panel)
	var right := VSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sides.add_child(right)
	get_viewport().size_changed.connect(arrange)
	arrange()
	for view: Control in [plan_view, view_3d]:
		view.set("main", self)
	# The plan is drawn into a picture of its own, again only when it changes (plan_view.redraw):
	# the page's frames then carry its one picture, not its every line and word.
	plan_box.stretch = true
	plan_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var plan_port := SubViewport.new()
	plan_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	plan_port.handle_input_locally = true
	plan_box.add_child(plan_port)
	plan_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plan_port.add_child(plan_view)
	right.add_child(plan_box)
	plan_box.resized.connect(plan_view.redraw)
	view_3d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(view_3d)
	renders.main = self
	view_3d.add_child(renders)
	busy.main = self
	view_3d.add_child(busy)
	render_button.pressed.connect(renders.ask)
	for made: Array in [[tiles_button, "Tiles", "Floors, walls and ceilings: wood, tiles, plaster, paint, your photos"],
			[render_button, "Render", "A realistic picture of the 3D view, rendered by Blender"],
			[files_button, "Files", "The files the app sees, and uploads"],
			[objects_button, "Objects", "What can be placed: drag one into the plan or the 3D view"],
			[pen_button, "Pen", "Draw on the plan and the 3D view to show the agent what is wrong"]]:
		var button: Button = made[0]
		button.text = made[1]
		button.tooltip_text = made[2]
		button.toggle_mode = button != render_button
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(80, 40)
		add_child(button)
	pen_button.toggled.connect(func(on: bool) -> void:
		pen = on
		swatches.visible = on
		plan_view.redraw())
	# One panel at a time under the buttons: Files, Objects or Tiles.
	var panels := [[files_button, files], [objects_button, objects], [tiles_button, tiles_panel]]
	for panel: Array in panels:
		var button: Button = panel[0]
		var shown: Control = panel[1]
		shown.set("main", self)
		shown.visible = false
		add_child(shown)
		button.toggled.connect(func(on: bool) -> void:
			shown.visible = on
			if on:
				for other: Array in panels:
					if other[0] != button:
						other[0].button_pressed = false
				# Files stands where a piece's card does.
				if shown == files:
					details.close())
	swatches.visible = false
	swatches.add_theme_constant_override("separation", 6)
	for colour: String in Look.PENS:
		var swatch := Button.new()
		swatch.name = colour
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.custom_minimum_size = Vector2(28, 28)
		swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		swatch.tooltip_text = "Draw in %s" % colour
		swatch.pressed.connect(func() -> void:
			pen_colour = colour
			paint_swatches())
		swatches.add_child(swatch)
	# The eraser takes away each mark the pen passes over; Clear all takes every mark (Ctrl+Z brings
	# them back, as any change).
	for made: Array in [["eraser", "Eraser", "Take away the marks you draw over, on the plan and in 3D"],
			["clear", "Clear all", "Take away every mark, on the plan and in 3D (Ctrl+Z undoes it)"]]:
		var button := Button.new()
		button.name = made[0]
		button.text = made[1]
		button.tooltip_text = made[2]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(72, 28)
		button.pressed.connect(func() -> void:
			if button.name == "clear":
				clear_marks()
			else:
				pen_colour = "eraser"
				paint_swatches())
		swatches.add_child(button)
	add_child(swatches)
	paint_swatches()
	details.main = self
	add_child(details)
	DirAccess.make_dir_recursive_absolute(plans)
	DirAccess.make_dir_recursive_absolute(SHOT_REQUEST.get_base_dir())
	watch()
	# Framed once the panes have their sizes: two frames, the window's scale settling first.
	await get_tree().process_frame
	await get_tree().process_frame
	plan_view.frame()
	view_3d.frame()


## On a screen wider than tall, the agent on the left; on an upright one (a phone), under the plan
## and the 3D view, everything drawn larger.
func arrange() -> void:
	var window := get_window()
	var upright := window.size.x < window.size.y
	var base := Vector2i(480, 800) if upright else Vector2i(1440, 900)
	if window.content_scale_size != base:
		window.content_scale_size = base
	sides.vertical = upright
	sides.move_child(agent_panel, 1 if upright else 0)
	agent_panel.custom_minimum_size = Vector2(0, 180) if upright else Vector2(300, 0)


## The pen's colours as squares of them, then the eraser and Clear all; the one in use framed yellow.
func paint_swatches() -> void:
	for swatch: Button in swatches.get_children():
		var box := StyleBoxFlat.new()
		box.bg_color = Look.pen(swatch.name) if swatch.name in Look.PENS else Look.PANEL
		box.border_color = Look.YELLOW if swatch.name == pen_colour else (Look.GROUND if swatch.name in Look.PENS else Look.LINE)
		box.set_border_width_all(3 if swatch.name == pen_colour or swatch.name in Look.PENS else 1)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			swatch.add_theme_stylebox_override(state, box)
		swatch.add_theme_color_override("font_color", Look.YELLOW)


## A door opened or shut, by a click on it (its "open"; a click on a window leaves it). A sliding
## door of several leaves: the leaf clicked slides, open or shut ("slid"); the one that stays where
## they stack, or the opening, slides them all.
func toggle_door(opening: Dictionary, leaf := -1) -> void:
	if opening.get("type", "door") != "door":
		return
	var count := int(Plan.number(opening, "leaves", 1.0))
	if count < 2:
		opening["open"] = Plan.opened(opening) == 0.0
		say("The door is %s now." % ("open" if opening["open"] else "shut"))
		return
	var places := Plan.leaf_places(opening)
	var stack := count - 1 if opening.get("stack", "") == "end" else 0
	var slid := []
	for index in count:
		slid.append(places[index] != index or index == stack)
	if leaf >= 0 and leaf < count and leaf != stack:
		slid[leaf] = not slid[leaf]
	else:
		var all_open := true
		for index in count:
			all_open = all_open and (index == stack or places[index] != index)
		for index in count:
			slid[index] = not all_open or index == stack
	opening["slid"] = slid
	say("%d of its %d leaves slid open." % [slid.count(true) - 1, count - 1])


## The chosen tile laid where a click was, as the Tiles view's target is: on the room's floor or
## ceiling there, on its walls (every face that looks into it), or on the one wall there (both its
## faces); on walls, whole or the band between the heights given.
func lay_tile(wall: Dictionary, room: Dictionary) -> void:
	var target: String = tiles_panel.target()
	var called: String = models.entry(tile).get("name", tile)
	var band: Array = tiles_panel.band()
	var owner: Dictionary = wall if target == "wall" else room
	if owner.is_empty():
		say("For %s, click %s." % [target, "a wall" if target == "wall" else "inside a room"])
		return
	var keys := {"wall": ["finish", "bands"], "walls": ["walls", "wall_bands"]}
	if target in keys and not band.is_empty():
		var bands: Array = owner.get(keys[target][1], [])
		bands.append({"from": band[0], "to": band[1], "finish": tile})
		owner[keys[target][1]] = bands
	else:
		owner[keys[target][0] if target in keys else target] = tile
	edited(true)
	var band_said := "" if band.is_empty() or target not in keys else ", from %d to %d cm" % [band[0], band[1]]
	say("%s: the %s of %s%s." % [called, target, owner.get("name", owner.get("id")), band_said])


## Whether the pen takes marks away instead of drawing.
func erasing() -> bool:
	return pen and pen_colour == "eraser"


func clear_marks() -> void:
	# The rendered picture's drawing goes too, while it shows.
	var drawn := renders.clear_strokes() if renders.visible else 0
	var marks: Array = plan.list("marks")
	if marks.is_empty():
		say("Cleared the picture's drawing." if drawn > 0 else "There are no marks to clear.")
		return
	for mark: Dictionary in marks.duplicate():
		plan.remove(mark)
	edited(true)
	say("Cleared %d marks. Ctrl+Z brings them back." % marks.size())


func make_theme() -> Theme:
	var made := Theme.new()
	made.default_font = font
	made.default_font_size = 15
	var flat := func(colour: Color, border: Color, width := 0) -> StyleBoxFlat:
		var box := StyleBoxFlat.new()
		box.bg_color = colour
		box.border_color = border
		box.set_border_width_all(width)
		box.set_content_margin_all(8)
		return box
	made.set_stylebox("panel", "PanelContainer", flat.call(Look.PANEL, Look.LINE, 0))
	made.set_stylebox("normal", "LineEdit", flat.call(Color("181817"), Look.LINE, 1))
	made.set_stylebox("focus", "LineEdit", flat.call(Color("181817"), Look.YELLOW, 1))
	made.set_color("font_color", "LineEdit", Look.TEXT)
	made.set_color("font_placeholder_color", "LineEdit", Look.GREY)
	made.set_color("caret_color", "LineEdit", Look.YELLOW)
	made.set_color("selection_color", "LineEdit", Color(Look.YELLOW, 0.35))
	made.set_color("default_color", "RichTextLabel", Look.TEXT)
	made.set_color("selection_color", "RichTextLabel", Color(Look.YELLOW, 0.35))
	made.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	made.set_color("font_color", "Label", Look.TEXT)
	made.set_stylebox("normal", "Button", flat.call(Look.PANEL, Look.YELLOW, 1))
	made.set_stylebox("hover", "Button", flat.call(Color("2f2d2a"), Look.YELLOW, 1))
	made.set_stylebox("pressed", "Button", flat.call(Look.YELLOW, Look.YELLOW, 1))
	made.set_stylebox("hover_pressed", "Button", flat.call(Look.YELLOW, Look.YELLOW, 1))
	made.set_color("font_color", "Button", Look.YELLOW)
	made.set_color("font_hover_color", "Button", Look.YELLOW)
	made.set_color("font_pressed_color", "Button", Look.GROUND)
	made.set_color("font_hover_pressed_color", "Button", Look.GROUND)
	for split: String in ["SplitContainer", "VSplitContainer"]:
		made.set_constant("separation", split, 3)
		made.set_constant("minimum_grab_thickness", split, 10)
	return made


func _process(delta: float) -> void:
	# The buttons in a row at the plan's top right; the pen's colours under it, a panel under them.
	var corner := plan_box.get_global_rect().position + Vector2(plan_box.size.x - 12, 12)
	for button: Button in [pen_button, objects_button, files_button, render_button, tiles_button]:
		corner.x -= button.size.x
		if button.position != corner:
			button.position = corner
		corner.x -= 6
	var under := pen_button.position + Vector2((pen_button.size.x - swatches.size.x) / 2.0, pen_button.size.y + 6)
	under.x = minf(under.x, plan_box.get_global_rect().end.x - 12 - swatches.size.x)
	if swatches.position != under:
		swatches.position = under
	var beside := objects.position.x - 6 - details.size.x if objects.visible else plan_box.get_global_rect().end.x - 12 - details.size.x
	var card := Vector2(beside, plan_box.get_global_rect().position.y + 58)
	if details.position != card:
		details.position = card
	for panel: Control in [files, objects, tiles_panel]:
		var below := plan_box.get_global_rect().position + Vector2(plan_box.size.x - 12 - pen_button.size.x - 6 - panel.size.x, 58)
		if panel.position != below:
			panel.position = below
	fade(delta)
	if told_for > 0.0:
		told_for -= delta
		if told_for <= 0.0:
			told = ""
			plan_view.redraw()
	watched += delta
	if watched > 0.4:
		watched = 0.0
		watch()
		serve_shot()
		serve_pick()
		if FileAccess.file_exists(UNDO_REQUEST):
			DirAccess.remove_absolute(UNDO_REQUEST)
			undo()
			say("Undone: the plan as it was before the last change.")


## The 3D view's keys while the pointer is over it, unless Pi's pane has them; every key let go.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or view_3d.has_focus():
		return
	var over := view_3d.get_global_rect().has_point(view_3d.get_global_mouse_position())
	if not key.pressed or (over and not typing()):
		view_3d.key_event(key)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and key.keycode == KEY_Z and key.ctrl_pressed:
		undo()


# ---- The plan's file ----

func read_text(file_path: String) -> String:
	var file := FileAccess.open(file_path, FileAccess.READ)
	return "" if file == null else file.get_as_text()


## The newest plan in ~/plans; the example when there is none.
func watch() -> void:
	if plan_view.drag.get("kind", "") not in ["", "nothing"] or view_3d.drag.get("kind", "") not in ["", "turn", "pan"]:
		return
	var found: Array = []
	for name in DirAccess.get_files_at(plans):
		if name.ends_with(".json"):
			var full := plans.path_join(name)
			found.append([FileAccess.get_modified_time(full), full])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] == path))
	for entry: Array in found:
		var text := read_text(entry[1])
		if entry[1] == path and text == shown_text:
			return
		var next := Plan.new()
		if next.read(text):
			var moved: bool = entry[1] != path
			if not moved:
				flash(plan, next)
			plan = next
			path = entry[1]
			shown_text = text
			remember(text)
			if moved:
				selected = ""
				plan_view.frame()
				view_3d.frame()
				say("Showing %s" % path.replace(OS.get_environment("HOME"), "~"))
			plan_view.redraw()
			view_3d.rebuild()
			return
		if entry[1] == path:
			return # being written: the next look reads it whole
	if found.is_empty() or path == "":
		var example := read_text("res://example.json")
		if example != "" and not FileAccess.file_exists(plans.path_join("example.json")):
			write(plans.path_join("example.json"), example)


func write(file_path: String, text: String) -> void:
	var part := file_path + ".part"
	var file := FileAccess.open(part, FileAccess.WRITE)
	if file == null:
		say("Could not save %s: %s" % [file_path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(text)
	file.close()
	DirAccess.rename_absolute(part, file_path)


func remember(text: String) -> void:
	if history.is_empty() or history[-1] != text:
		history.append(text)
		if history.size() > 80:
			history.pop_front()


func save() -> void:
	if path == "":
		path = plans.path_join("plan.json")
	var text := plan.text()
	if text == shown_text:
		return
	write(path, text)
	shown_text = text
	remember(text)


func undo() -> void:
	if history.size() < 2:
		return
	history.pop_back()
	var text: String = history[-1]
	var previous := Plan.new()
	if previous.read(text):
		plan = previous
		write(path, text)
		shown_text = text
		plan_view.redraw()
		view_3d.rebuild()


## A view changed the plan: the other is drawn again, and at the drag's end the file is written.
func edited(final: bool) -> void:
	hint = ""
	plan_view.redraw()
	view_3d.rebuild()
	if final:
		save()


## The plan as the file has it, for a drag let go of.
func reload() -> void:
	var again := Plan.new()
	if again.read(shown_text):
		plan = again
	plan_view.redraw()
	view_3d.rebuild()


func select(id: String) -> void:
	selected = id
	if id == "" and not details.piece.is_empty():
		details.close()
	plan_view.redraw()
	view_3d.rebuild()


## Whether an element shows lit: selected, or just changed by another program (the agent).
func lit(id: Variant) -> bool:
	return id != null and str(id) != "" and (str(id) == selected or flashed.has(str(id)))


## The elements another program changed or added, lit for two seconds.
func flash(before: RefCounted, after: RefCounted) -> void:
	for name: String in Plan.LISTS:
		if name == "marks":
			continue
		for element: Dictionary in after.list(name):
			var id := str(element.get("id", ""))
			var was: Dictionary = before.find(id)
			if id != "" and (was.is_empty() or Plan.inline(was) != Plan.inline(element)):
				flashed[id] = 2.0


func fade(delta: float) -> void:
	if flashed.is_empty():
		return
	for id: String in flashed.keys():
		flashed[id] -= delta
		if flashed[id] <= 0.0:
			flashed.erase(id)
			plan_view.redraw()
			view_3d.rebuild()


## A plan chosen in the files: written again, it is the newest, which the app and `plan` show.
func show_plan(file_path: String) -> void:
	var text := read_text(file_path)
	if not Plan.new().read(text):
		say("%s is not a plan the app reads." % file_path.get_file())
		return
	write(file_path, text)
	watch()


func say(text: String) -> void:
	told = text
	told_for = 5.0
	plan_view.redraw()


## Whether the keys go to the agent's pane (or a text field).
func typing() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused == agent or focused is LineEdit or focused is TextEdit


func showing_example() -> bool:
	return path.get_file() == "example.json"


## The page's dialog for a plan of the person's: it lands in ~/plans, the newest, and shows.
func open_upload() -> void:
	OS.create_process("/bin/upload", [plans + "/"])
	say("Choose your plan (a .json file) in the page's dialog.")


## What goes with the person's words: the plan's file, what is selected, the marks.
func context() -> String:
	var said := "The picture shows the plan (top) and the 3D view (bottom) as I see them; the plan is %s" % path.replace(OS.get_environment("HOME"), "~")
	if showing_example():
		said += ", the app's example, not mine (mine comes with the upload tool)"
	var chosen: Dictionary = plan.find(selected)
	if not chosen.is_empty():
		said += "; selected: %s %s" % [plan.list_of(chosen).trim_suffix("s"), selected]
		if chosen.has("name"):
			said += " (%s)" % chosen["name"]
	var marks: Array = plan.list("marks")
	if not marks.is_empty():
		said += "; my pen marks: %s" % ", ".join(marks.map(func(mark: Dictionary) -> String:
			return "%s %s" % [mark.get("id"), mark.get("colour", "red")]))
	return said


# ---- Pictures for the agent ----

## Both views as the person sees them, marks and all: a PNG.
func picture() -> PackedByteArray:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var ratio := Vector2(image.get_size()) / get_viewport_rect().size
	var top := plan_box.get_global_rect()
	var bottom := view_3d.get_global_rect()
	var area := top.merge(bottom)
	var pixels := Rect2i(Vector2i(area.position * ratio), Vector2i(area.size * ratio)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	image = image.get_region(pixels)
	if image.get_width() > 1280:
		image.resize(1280, roundi(image.get_height() * 1280.0 / image.get_width()), Image.INTERPOLATE_BILINEAR)
	return image.save_png_to_buffer()


## `plan shot` writes "NUMBER PATH" to the request file and waits for the picture at PATH.
## `plan pick X,Y[,H]`: where that point of the plan (cm, H over the floor) shows in the 3D view, and
## what a click there chooses, as the 3D view picks (a piece by its own surfaces).
func serve_pick() -> void:
	var request := read_text(PICK_REQUEST).strip_edges()
	if request == "" or request == served_pick:
		return
	served_pick = request
	var words := request.split(" ")
	if words.size() < 5:
		return
	var at := Vector3(float(words[1]), float(words[3]), float(words[2])) / 100.0
	var answer := "behind the eye"
	if not view_3d.camera.is_position_behind(at):
		var point: Vector2 = view_3d.camera.unproject_position(at)
		var met: Dictionary = view_3d.pick(point, ["wall", "item", "opening"])
		var element: Dictionary = met.get("element", {})
		var page := view_3d.get_global_rect().position + point
		answer = "%d,%d in the 3D view (%d,%d on the page): %s" % [point.x, point.y, page.x, page.y,
			"nothing" if met.is_empty() else "%s %s (%s)" % [met.get("kind"), element.get("id", ""), element.get("name", element.get("type", ""))]]
	var part := words[4] + ".part"
	var file := FileAccess.open(part, FileAccess.WRITE)
	if file != null:
		file.store_string(answer + "\n")
		file.close()
		DirAccess.rename_absolute(part, words[4])


func serve_shot() -> void:
	var request := read_text(SHOT_REQUEST).strip_edges()
	if request == "" or request == served_shot:
		return
	served_shot = request
	var target := request.get_slice(" ", 1)
	if target == "":
		return
	var png: PackedByteArray = await picture()
	# What goes with the picture, for Pi's extension to say with the person's words.
	var said := FileAccess.open(target + ".txt", FileAccess.WRITE)
	if said != null:
		said.store_string(context())
		said.close()
	var part := target + ".part"
	var file := FileAccess.open(part, FileAccess.WRITE)
	if file != null:
		file.store_buffer(png)
		file.close()
		DirAccess.rename_absolute(part, target)
