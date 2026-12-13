extends Control
## The agent, on the left: Pi itself, its own terminal (/login, /model and the rest), as in
## Dolly's Pi images. pi-pane runs Pi on a pseudo-terminal and draws its screen as Dolly's
## terminal does (Ghostty's terminal library and the page's display driver); this pane shows its
## frames and gives it the pane's size, keys and pointer, a record a line in a file pi-pane reads
## (Godot's pipes to a process fork, which Dolly has not). Pi's home-planner extension sends a
## picture of both views with each thing the person says.

const PANE := "/tmp/home-planner/pane"
## Browser key codes (KeyboardEvent.code) of Godot's physical keys, as the terminal knows them.
const CODES := {
	KEY_ENTER: "Enter", KEY_KP_ENTER: "NumpadEnter", KEY_ESCAPE: "Escape", KEY_BACKSPACE: "Backspace",
	KEY_TAB: "Tab", KEY_SPACE: "Space", KEY_UP: "ArrowUp", KEY_DOWN: "ArrowDown", KEY_LEFT: "ArrowLeft",
	KEY_RIGHT: "ArrowRight", KEY_HOME: "Home", KEY_END: "End", KEY_PAGEUP: "PageUp",
	KEY_PAGEDOWN: "PageDown", KEY_DELETE: "Delete", KEY_INSERT: "Insert", KEY_MINUS: "Minus",
	KEY_EQUAL: "Equal", KEY_BRACKETLEFT: "BracketLeft", KEY_BRACKETRIGHT: "BracketRight",
	KEY_BACKSLASH: "Backslash", KEY_SEMICOLON: "Semicolon", KEY_APOSTROPHE: "Quote",
	KEY_QUOTELEFT: "Backquote", KEY_COMMA: "Comma", KEY_PERIOD: "Period", KEY_SLASH: "Slash",
	KEY_SHIFT: "ShiftLeft", KEY_CTRL: "ControlLeft", KEY_ALT: "AltLeft", KEY_META: "MetaLeft",
}
## Browser key names (KeyboardEvent.key) of the keys that type no character.
const NAMES := {
	KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter", KEY_ESCAPE: "Escape", KEY_BACKSPACE: "Backspace",
	KEY_TAB: "Tab", KEY_UP: "ArrowUp", KEY_DOWN: "ArrowDown", KEY_LEFT: "ArrowLeft",
	KEY_RIGHT: "ArrowRight", KEY_HOME: "Home", KEY_END: "End", KEY_PAGEUP: "PageUp",
	KEY_PAGEDOWN: "PageDown", KEY_DELETE: "Delete", KEY_INSERT: "Insert", KEY_SHIFT: "Shift",
	KEY_CTRL: "Control", KEY_ALT: "Alt", KEY_META: "Meta",
}

var main: Node
var pid := -1
var texture: ImageTexture
var frame := PackedByteArray()
var frame_size := Vector2i.ZERO
var sequence := -1
var told_size := Vector2i.ZERO
var held := 0 # the browser's number of the mouse button down over the pane, plus one
var copying := 0.0 # seconds left to look for a selection made by the last drag
var copied := ""


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	clip_contents = true
	DirAccess.make_dir_recursive_absolute(PANE)
	start()
	call_deferred("grab_focus")


## Pi in the pane, again after it ended: a key or a click there starts it.
func start() -> void:
	FileAccess.open(PANE + "/input", FileAccess.WRITE).close()
	told_size = Vector2i.ZERO
	pid = OS.create_process("/usr/bin/pi-pane", [PANE, "/usr/bin/home-agent"])


func running() -> bool:
	return pid > 0 and OS.is_process_running(pid)


func send(fields: Array) -> void:
	var file := FileAccess.open(PANE + "/input", FileAccess.READ_WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_string("\t".join(fields.map(func(field: Variant) -> String: return str(field))) + "\n")


## The window's pixels to one of the pane's units: the pane's frames are drawn at the screen's
## own size, so their letters are sharp.
func scale() -> float:
	var window := get_window()
	var base := Vector2(window.content_scale_size)
	return minf(window.size.x / base.x, window.size.y / base.y) if base.x > 0.0 and base.y > 0.0 else 1.0


func _process(delta: float) -> void:
	var pixels := Vector2i((size * scale()).round())
	if running() and pixels != told_size and pixels.x > 0 and pixels.y > 0:
		told_size = pixels
		send(["size", pixels.x, pixels.y])
	read_frame()
	if copying > 0.0:
		copying -= delta
		copy()


## Text selected in the pane goes on the clipboard, as selecting copies in X's terminals.
func copy() -> void:
	var file := FileAccess.open(PANE + "/selection", FileAccess.READ)
	var text := "" if file == null else file.get_as_text()
	if text.strip_edges() == "" or text == copied:
		return
	copied = text
	copying = 0.0
	DisplayServer.clipboard_set(text)
	main.say("Copied what you selected in Pi's pane.")


## pi-pane's newest frame, when it is one not shown yet: the rows from the first that changed when
## the frame before it is the one shown, else all of them.
func read_frame() -> void:
	var file := FileAccess.open(PANE + "/frame", FileAccess.READ)
	if file == null or file.get_length() < 20:
		return
	var header := file.get_buffer(20)
	var width := header.decode_u32(0)
	var height := header.decode_u32(4)
	var number := header.decode_u32(8)
	if number == sequence or width == 0 or height == 0 or file.get_length() < 20 + width * height * 4:
		return
	var first := mini(header.decode_u32(12), height)
	if Vector2i(width, height) != frame_size or header.decode_u32(16) != sequence:
		first = 0
	sequence = number
	var stride := width * 4
	file.seek(20 + first * stride)
	var rows := file.get_buffer((height - first) * stride)
	frame = rows if first == 0 else frame.slice(0, first * stride) + rows
	var image := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, frame)
	if texture == null or Vector2i(width, height) != frame_size:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)
	frame_size = Vector2i(width, height)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("262626"))
	if texture != null:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, Vector2(frame_size) / scale()), false)


func modifiers(event: InputEventWithModifiers) -> int:
	return int(event.shift_pressed) | int(event.ctrl_pressed) << 1 | int(event.alt_pressed) << 2 | int(event.meta_pressed) << 3


func _gui_input(event: InputEvent) -> void:
	if not running():
		if (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed):
			start()
			accept_event()
		return
	var key := event as InputEventKey
	if key != null:
		if not pasting(key):
			typed(key)
		elif key.pressed and not key.echo:
			send(["paste", DisplayServer.clipboard_get().to_utf8_buffer().hex_encode()])
		accept_event()
		return
	var button := event as InputEventMouseButton
	if button != null:
		grab_focus()
		var at := (button.position * scale()).round()
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					var lines := 3000.0 * maxf(button.factor, 1.0)
					send(["wheel", roundi(-lines if button.button_index == MOUSE_BUTTON_WHEEL_UP else lines), at.x, at.y])
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				var number: int = {MOUSE_BUTTON_LEFT: 0, MOUSE_BUTTON_MIDDLE: 1, MOUSE_BUTTON_RIGHT: 2}[button.button_index]
				held = number + 1 if button.pressed else 0
				send(["pointer", 1 if button.pressed else 0, number, modifiers(button), at.x, at.y])
				if not button.pressed and number == 0:
					copying = 1.0
		accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and held > 0:
		var at := (motion.position * scale()).round()
		send(["pointer", 2, held - 1, modifiers(motion), at.x, at.y])
		accept_event()


## A paste's chord: Ctrl+Shift+V, Ctrl+V or Shift+Insert. The page puts what the browser pasted on
## the clipboard (clipboard@0) and sends the program the chord alone, so the pane pastes the
## clipboard to Pi; as a key, Pi's prompts would get nothing (an API key saved empty).
func pasting(key: InputEventKey) -> bool:
	var physical := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	return (physical == KEY_V and key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed) or \
		(physical == KEY_INSERT and key.shift_pressed and not key.ctrl_pressed and not key.alt_pressed)


## A key as the browser would have named it, for the terminal to encode as Pi asked; a character
## with no key (pasted, or composed) as text.
func typed(key: InputEventKey) -> void:
	var physical := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if physical == KEY_NONE:
		if key.pressed and key.unicode > 0:
			send(["text", String.chr(key.unicode).to_utf8_buffer().hex_encode()])
		return
	var code: String = CODES.get(physical, "")
	if code == "" and physical >= KEY_A and physical <= KEY_Z:
		code = "Key" + OS.get_keycode_string(physical)
	elif code == "" and physical >= KEY_0 and physical <= KEY_9:
		code = "Digit" + OS.get_keycode_string(physical)
	elif code == "" and physical >= KEY_F1 and physical <= KEY_F12:
		code = OS.get_keycode_string(physical)
	var name: String = NAMES.get(physical, "")
	if name == "":
		if key.unicode > 0:
			name = String.chr(key.unicode)
		elif code.begins_with("Key"):
			name = code.substr(3) if key.shift_pressed else code.substr(3).to_lower()
		elif code == "Space":
			name = " "
		else:
			name = code
	var action := 0 if not key.pressed else 2 if key.echo else 1
	send(["key", action, modifiers(key), name, code])
