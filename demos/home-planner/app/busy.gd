extends Control
## What the app is working on, over the top of the 3D view while it works: a line for each render
## and each model being brought or made, with how far it is where that is known and the seconds
## since it began; a render's line has Cancel. Hidden when nothing runs.

const Look := preload("res://look.gd")
const ROW := 26
const PAD := 8
const CANCEL := Vector2(72, 20)

var main: Node
var lines: Array = []
var rendering := false
var looked := 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)


func _process(delta: float) -> void:
	if visible:
		queue_redraw()
	looked += delta
	if looked < 0.25:
		return
	looked = 0.0
	var render: Dictionary = main.renders.working()
	rendering = not render.is_empty()
	lines = ([render] if rendering else []) + main.models.working()
	visible = not lines.is_empty()
	custom_minimum_size.y = PAD * 2 + ROW * lines.size()
	size.y = custom_minimum_size.y
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Look.PANEL)
	draw_rect(Rect2(Vector2.ZERO, size), Look.YELLOW, false, 1.0)
	var now := Time.get_ticks_msec()
	for index in lines.size():
		var line: Dictionary = lines[index]
		var top := PAD + ROW * index
		var text: String = line["text"]
		if int(line["since"]) >= 0:
			text += " · %d s" % ((now - int(line["since"])) / 1000)
		# A square that turns, so the line shows the app at work even while nothing else changes.
		var turn := (now / 150) % 4
		draw_rect(Rect2(Vector2(PAD + [0, 6, 6, 0][turn], top + 6 + [0, 0, 6, 6][turn]), Vector2(6, 6)), Look.YELLOW)
		draw_string(main.font, Vector2(PAD + 22, top + 17), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 4 - CANCEL.x - 22, 14, Look.TEXT)
		var done := float(line["done"])
		if done >= 0.0:
			var bar := Rect2(Vector2(PAD + 22, top + 21), Vector2(size.x - PAD * 4 - CANCEL.x - 22, 2))
			draw_rect(bar, Look.LINE)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(done, 0.0, 1.0), bar.size.y)), Look.YELLOW)
		if index == 0 and rendering:
			var box := cancel_box()
			draw_rect(box, Look.YELLOW, false, 1.0)
			draw_string(main.font, box.position + Vector2(12, 15), "Cancel", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Look.YELLOW)


func cancel_box() -> Rect2:
	return Rect2(Vector2(size.x - PAD - CANCEL.x, PAD + 3), CANCEL)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if cancel_box().has_point(event.position) and rendering:
			main.renders.cancel()
		accept_event()
