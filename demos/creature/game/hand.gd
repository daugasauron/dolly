# The hand on the clay, and the few large words it needs: what a stroke does while it is made, how it is kept, and what one can press.
class_name Hand
extends CanvasLayer

const YELLOW := Color("f2d45c")
const DARK := Color("0e0e0e")
const LIGHT := Color("ccc7b8")
const TOOLS := ["PULL", "SMOOTH", "COLOUR"]
const AT_ONCE := 150 # Dabs a picture while a whole list is worked.

var world: Node3D
var clay: Clay
var list: Array = [] # The creature's strokes.
var shaping := false
var tool := 0
var paint := 0
var both := true
var stroke: Strokes
var mode := "" # "touch" until the card has said whether the hand met the clay, then "work" or "turn"; "" without a hand.
var asked := 0
var fingers := {}
var touched := false
var todo := [] # Dabs of a list that is being worked.
var done := Callable() # What then.
var low := -1.14 # The clay's lowest place, on which it stands.
var buttons := {}
var bar := HBoxContainer.new()
var paints := HBoxContainer.new()
var side := Button.new()
var ways := HBoxContainer.new() # What there is to press while it walks.
var words := Label.new()
var room := Label.new()
var said := 0.0


func _ready() -> void:
	var look := Theme.new()
	look.default_font = load("res://iosevka.woff")
	look.default_font_size = 18
	for part: Control in [bar, paints, ways, words, room, side]:
		part.theme = look
		add_child(part)
	for row: HBoxContainer in [bar, paints, ways]:
		row.add_theme_constant_override("separation", 2)
	for i in TOOLS.size():
		button(bar, TOOLS[i], func() -> void: choose(i))
	button(bar, "UNDO", undo)
	button(bar, "WALK", func() -> void: world.let_go())
	button(ways, "SHAPE IT", func() -> void: world.shape())
	button(ways, "FRUIT", func() -> void: world.throw_fruit())
	button(ways, "NIGHT", func() -> void: world.turn_dark())
	for i in Strokes.COLOURS.size():
		var one := Button.new()
		one.focus_mode = Control.FOCUS_NONE
		one.custom_minimum_size = Vector2(48, 48)
		one.pressed.connect(func() -> void:
			paint = i
			show_choice())
		paints.add_child(one)
	style(side)
	side.pressed.connect(func() -> void:
		both = not both
		show_choice())
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label: Label in [words, room]:
		label.add_theme_color_override("font_color", LIGHT)
		label.add_theme_stylebox_override("normal", flat(Color(DARK, 0.85)))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.hide()
	choose(0)
	get_window().size_changed.connect(fit)
	fit()
	turn_to(false)


func flat(colour: Color, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_content_margin_all(10)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.border_color = edge
	box.border_width_bottom = 3 if edge.a else 0
	return box


func style(one: Button) -> void:
	one.focus_mode = Control.FOCUS_NONE
	one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	one.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	light(one, false)


func light(one: Button, on: bool) -> void:
	for state in ["normal", "hover", "pressed"]:
		one.add_theme_stylebox_override(state, flat(Color(DARK, 0.85) if state != "hover" else Color(0.14, 0.14, 0.14, 0.92), YELLOW if on else Color.TRANSPARENT))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		one.add_theme_color_override(state, YELLOW if on else LIGHT)


func button(row: Container, text: String, does: Callable) -> void:
	var one := Button.new()
	one.text = text
	style(one)
	one.pressed.connect(does)
	row.add_child(one)
	buttons[text] = one


func choose(i: int) -> void:
	tool = i
	show_choice()


func show_choice() -> void:
	for i in TOOLS.size():
		light(buttons[TOOLS[i]], i == tool)
	paints.visible = shaping and tool == Strokes.COLOUR
	for i in paints.get_child_count():
		for state in ["normal", "hover", "pressed"]:
			paints.get_child(i).add_theme_stylebox_override(state, flat(Strokes.COLOURS[i], YELLOW if i == paint else DARK))
	side.text = "BOTH SIDES" if both else "ONE SIDE"
	light(side, both)
	var free := Strokes.left(list)
	room.visible = shaping and free <= 20 and said <= 0
	room.text = "%d STROKES LEFT" % free if free != 1 else "1 STROKE LEFT"
	# Lit once there is somewhere to walk.
	light(buttons.WALK, false)
	for state in ["normal", "hover", "pressed"] if world.stands else []:
		buttons.WALK.add_theme_stylebox_override(state, flat(YELLOW))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		buttons.WALK.add_theme_color_override(state, DARK if world.stands else Color(LIGHT, 0.35))
	buttons.UNDO.disabled = list.is_empty()
	buttons.UNDO.add_theme_stylebox_override("disabled", flat(Color(DARK, 0.85)))
	buttons.UNDO.add_theme_color_override("font_disabled_color", Color(LIGHT, 0.35))


# Everything in points of the page, whatever its pixels are.
func fit() -> void:
	var whole := get_viewport().get_visible_rect().size
	var wide := minf(whole.x - 16, 620)
	var tall := 60.0
	for row: Control in [bar, ways]:
		row.size = Vector2(wide, tall)
		row.position = Vector2((whole.x - wide) / 2, whole.y - tall - 10)
	paints.reset_size()
	paints.position = Vector2((whole.x - wide) / 2, whole.y - tall - 10 - 54)
	side.size = Vector2(124, 48)
	side.position = Vector2(8, 10) if whole.x < 700 else Vector2((whole.x + wide) / 2 - 124, whole.y - tall - 10 - 54)
	room.reset_size()
	room.position = Vector2((whole.x - wide) / 2, 64 if whole.x < 700 else 10)
	words.size = Vector2(minf(wide, 460), 0)
	words.position = Vector2((whole.x - words.size.x) / 2, 66 if whole.x < 700 else 14)


func turn_to(shaping_: bool) -> void:
	shaping = shaping_
	bar.visible = shaping
	side.visible = shaping
	show_choice()


func say(text: String, seconds := 9.0) -> void:
	words.text = text
	said = seconds
	room.hide()
	words.show()
	fit()


func on_card(what: Callable) -> void:
	RenderingServer.call_on_render_thread(what)


func _process(delta: float) -> void:
	if said > 0:
		said -= delta
		words.visible = said > 0
		if said <= 0:
			show_choice()
	if todo:
		var now := todo.slice(0, AT_ONCE)
		todo = todo.slice(AT_ONCE)
		on_card(func() -> void: clay.work(now))
		if todo.is_empty():
			settle()
			print("WORKED %.2f" % Time.get_unix_time_from_system())
			if done.is_valid():
				done.call()


# The whole list from the body as it began, a part each picture; `then` is called once it is there.
func rework(then := Callable()) -> void:
	done = then
	todo = []
	for one: Strokes in list:
		todo.append_array(one.dabs())
	on_card(func() -> void:
		clay.again()
		clay.work([]))
	settle()
	if todo.is_empty() and then.is_valid():
		then.call()


func undo() -> void:
	if list.is_empty() or mode or todo:
		return
	list.pop_back()
	var many := list.size()
	on_card(func() -> void:
		if clay.back(many):
			clay.work([])
			settle.call_deferred()
		else:
			rework.call_deferred())
	changed()


func changed() -> void:
	show_choice()
	world.keep(Strokes.to_text(list) if list else "")


# How low it reaches now: it is set on the ground.
func settle() -> void:
	clay.ask(func(state: PackedByteArray) -> void:
		var at := state.decode_u32(96)
		if at != 0xffffffff and at:
			low = at / 65536.0 - 16)


func ray(at: Vector2) -> Array:
	var inward: Transform3D = world.mine.global_transform.affine_inverse()
	return [inward * world.camera.project_ray_origin(at), (inward.basis * world.camera.project_ray_normal(at)).normalized(), (inward.basis * -world.camera.global_basis.z).normalized()]


func press(at: Vector2) -> void:
	if todo:
		return
	drop()
	if Strokes.left(list) <= 0:
		mode = "turn"
		say("This creature is full: %d strokes is what a link can carry. UNDO one, or let it WALK." % list.size())
		return
	mode = "touch"
	var mine := asked
	var sight := ray(at)
	var many := list.size()
	stroke = Strokes.begin(tool, paint, both, sight[0], sight[2])
	stroke.points = [stroke.point(sight[1])]
	var first := stroke.dabs()
	on_card(func() -> void:
		clay.keep(many)
		clay.work(first))
	clay.ask(func(state: PackedByteArray) -> void:
		if mine == asked and mode == "touch":
			mode = "work" if state.decode_u32(4) else "turn"
		elif mine == asked and mode == "tapped":
			mode = "work" if state.decode_u32(4) else ""
			release())


func move(at: Vector2, by: Vector2) -> void:
	if mode == "turn":
		world.orbit(by)
	elif mode:
		var next := stroke.point(ray(at)[1])
		if next.distance_to(stroke.points[-1]) < 1.5:
			return
		stroke.points.append(next)
		if mode == "work" and tool != Strokes.PULL and stroke.full():
			release()
			press(at)
			return
		var more := stroke.dabs(stroke.points.size() - 1)
		on_card(func() -> void: clay.work(more))


# The stroke is worked once more as it is kept, with few points, so that what one sees is what a link gives.
func release() -> void:
	var was := mode
	if was == "touch" and tool != Strokes.PULL: # So short that the card has not answered yet.
		mode = "tapped"
		return
	if was == "touch" or was == "work" and tool == Strokes.PULL and stroke.points.size() < 2:
		drop()
		return
	mode = ""
	asked += 1
	if was != "work":
		return
	stroke.thin()
	var many := list.size()
	var dabs := stroke.dabs()
	list.append(stroke)
	on_card(func() -> void:
		clay.back(many)
		clay.work(dabs))
	settle()
	said = minf(said, 2) if list.size() > 1 else said
	changed()


# What was begun is as if it had not been: a second finger came.
func drop() -> void:
	if mode in ["work", "touch", "tapped"]:
		var many := list.size()
		on_card(func() -> void:
			if clay.back(many):
				clay.work([]))
	mode = ""
	asked += 1


func input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return # A finger's, which comes as itself too.
	if event is InputEventScreenTouch:
		if event.pressed:
			fingers[event.index] = event.position
			if fingers.size() == 1:
				press(event.position)
			else:
				drop()
		else:
			fingers.erase(event.index)
			release()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		if fingers.size() == 1:
			move(event.position, event.relative)
		elif fingers.size() == 2:
			var other: Vector2 = fingers[fingers.keys().filter(func(k: int) -> bool: return k != event.index)[0]]
			world.nearer(fingers[event.index].distance_to(other) / maxf(20, event.position.distance_to(other)))
			world.orbit(event.relative / 2)
		fingers[event.index] = event.position
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				press(event.position)
			else:
				release()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			world.nearer(0.92 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.09)
		elif event.button_index == MOUSE_BUTTON_RIGHT and mode == "work":
			drop()
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			move(event.position, event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			world.orbit(event.relative)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_Z and event.is_command_or_control_pressed():
		undo()
