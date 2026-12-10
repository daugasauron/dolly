extends VBoxContainer
## The agent, on the left: Pi in its RPC mode (pi --mode rpc), started by home-agent. The app
## appends Pi's commands, one JSON line each, to a file that `follow` feeds Pi's standard input,
## and reads Pi's events from the file its standard output goes to: Godot's pipes to a process
## fork, which Dolly has not. Each thing the person says goes with a picture of the plan and the
## 3D view as they see them, their pen marks on both.

const Look := preload("res://look.gd")
const TO_AGENT := "/tmp/home-planner/to-agent.jsonl"
const FROM_AGENT := "/tmp/home-planner/from-agent.jsonl"
const MODELS := {"/sonnet": "anthropic/claude-sonnet-5.5", "/opus": "anthropic/claude-opus-5.5"}
static var BOLD := RegEx.create_from_string("\\*\\*(.+?)\\*\\*")
static var CODE := RegEx.create_from_string("`([^`]+)`")
static var HEADING := RegEx.create_from_string("(?m)^#{1,4} +(.+)$")
static var BULLET := RegEx.create_from_string("(?m)^[-*] ")

var main: Node
var transcript := RichTextLabel.new()
var input := LineEdit.new()
var status := Label.new()
var entries: Array = [] # {who: you|agent|tool|note, text}
var shown_dirty := false
var pid := -1
var read_at := 0
var partial := PackedByteArray()
var busy := false
var model := "anthropic/claude-sonnet-5.5"
var sent := 0
var polled := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "  Agent"
	title.add_theme_color_override("font_color", Look.YELLOW)
	head.add_child(title)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.add_theme_color_override("font_color", Look.GREY)
	head.add_child(status)
	head.custom_minimum_size = Vector2(0, 30)
	add_child(head)
	transcript.size_flags_vertical = Control.SIZE_EXPAND_FILL
	transcript.bbcode_enabled = true
	transcript.scroll_following = true
	transcript.selection_enabled = true
	transcript.focus_mode = Control.FOCUS_CLICK
	transcript.add_theme_constant_override("line_separation", 3)
	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	margin.add_child(transcript)
	add_child(margin)
	input.custom_minimum_size = Vector2(0, 44)
	input.text_submitted.connect(submitted)
	input.keep_editing_on_text_submit = true
	add_child(input)
	if OS.get_environment("OPENROUTER_API_KEY") != "":
		start()
	else:
		input.secret = true
		input.placeholder_text = "Your OpenRouter key (not shown), then Enter"
		note("Paste your OpenRouter key below to start the agent. It stays in this tab.")
	input.call_deferred("grab_focus")


func note(text: String) -> void:
	entries.append({"who": "note", "text": text})
	shown_dirty = true


func start() -> void:
	input.secret = false
	input.placeholder_text = "Ask, or say what is wrong (draw it with the pen)"
	DirAccess.make_dir_recursive_absolute(TO_AGENT.get_base_dir())
	FileAccess.open(TO_AGENT, FileAccess.WRITE).close()
	FileAccess.open(FROM_AGENT, FileAccess.WRITE).close()
	read_at = 0
	partial.clear()
	pid = OS.create_process("/usr/bin/home-agent", [model])
	status.text = "starting…  " if pid > 0 else "the agent did not start  "
	if pid <= 0:
		note("The agent could not start: /usr/bin/home-agent.")


func submitted(text: String) -> void:
	text = text.strip_edges()
	input.clear()
	if text == "":
		return
	# The app's own undo, Ctrl+Z's, for a screen without keys.
	if text.to_lower() in ["undo", "/undo"]:
		main.undo()
		note("Undone: the plan as it was before the last change.")
		return
	if OS.get_environment("OPENROUTER_API_KEY") == "":
		if text.begins_with("sk-") or text.length() > 20:
			OS.set_environment("OPENROUTER_API_KEY", text)
			note("Key taken. Starting the agent… Draw with the Pen on the plan or in 3D to show it what you mean, then say it here.")
			start()
		else:
			note("That does not look like an OpenRouter key (sk-or-…).")
		return
	if pid <= 0:
		start()
	if MODELS.has(text):
		model = MODELS[text]
		command({"type": "set_model", "provider": "openrouter", "modelId": model})
		note("Model: %s" % model.get_slice("/", 1))
		return
	if text == "/stop":
		command({"type": "abort"})
		return
	entries.append({"who": "you", "text": text})
	shown_dirty = true
	var picture: PackedByteArray = await main.picture()
	var prompt := {"type": "prompt", "message": "%s\n\n(%s)" % [text, main.context()],
		"images": [{"type": "image", "data": Marshalls.raw_to_base64(picture), "mimeType": "image/png"}]}
	if busy:
		prompt["streamingBehavior"] = "steer"
	command(prompt)


func command(record: Dictionary) -> void:
	sent += 1
	record["id"] = "app-%d" % sent
	var file := FileAccess.open(TO_AGENT, FileAccess.READ_WRITE)
	if file == null:
		note("Could not write to the agent: %s" % error_string(FileAccess.get_open_error()))
		return
	file.seek_end()
	file.store_string(JSON.stringify(record) + "\n")
	file.close()


func _process(delta: float) -> void:
	# The agent's file and process ten times a second: each look is a few calls into the kernel.
	polled += delta
	if pid > 0 and polled > 0.1:
		polled = 0.0
		read_events()
		if not OS.is_process_running(pid):
			pid = 0
			busy = false
			status.text = "stopped  "
			note("The agent stopped: say something to start it again.")
	if shown_dirty:
		shown_dirty = false
		show_entries()


func read_events() -> void:
	var file := FileAccess.open(FROM_AGENT, FileAccess.READ)
	if file == null:
		return
	var length := file.get_length()
	if length <= read_at:
		return
	file.seek(read_at)
	partial.append_array(file.get_buffer(length - read_at))
	read_at = length
	file.close()
	while true:
		var end := partial.find(10)
		if end < 0:
			break
		var line := partial.slice(0, end).get_string_from_utf8()
		partial = partial.slice(end + 1)
		var record: Variant = JSON.parse_string(line)
		if record is Dictionary:
			event(record)


func last(who: String) -> Dictionary:
	if not entries.is_empty() and entries[-1]["who"] == who:
		return entries[-1]
	entries.append({"who": who, "text": ""})
	return entries[-1]


func event(record: Dictionary) -> void:
	match record.get("type", ""):
		"response":
			if not record.get("success", true):
				note("The agent: %s" % record.get("error", "refused"))
			elif record.get("command") == "get_state" or status.text.begins_with("starting"):
				status.text = "%s  " % model.get_slice("/", 1)
		"agent_start":
			busy = true
			status.text = "working…  "
		"agent_settled":
			busy = false
			status.text = "%s  " % model.get_slice("/", 1)
		"message_update":
			var update: Dictionary = record.get("assistantMessageEvent", {})
			if update.get("type") == "text_delta":
				last("agent")["text"] += str(update.get("delta", ""))
				shown_dirty = true
		"tool_execution_start":
			entries.append({"who": "tool", "text": tool_line(str(record.get("toolName", "")), record.get("args", {}))})
			shown_dirty = true
		"tool_execution_end":
			if record.get("isError", false):
				note("(that step failed)")
		"message_end":
			var message: Dictionary = record.get("message", {})
			if message.get("role") == "assistant" and message.get("stopReason") == "error":
				note("The model: %s" % str(message.get("errorMessage", "an error")))
	if status.text.begins_with("starting"):
		status.text = "%s  " % model.get_slice("/", 1)


func tool_line(name: String, args: Variant) -> String:
	if not args is Dictionary:
		return name
	match name:
		"bash":
			return "$ " + str(args.get("command", "")).strip_edges()
		"read", "write", "edit":
			return "%s %s" % [name, args.get("path", "")]
		"upload":
			return "upload: %s" % args.get("reason", "")
	return name


## The model's Markdown, as far as a reader beside the plan needs it: bold, code, headings, lists.
func marked_down(text: String) -> String:
	var yellow := Look.YELLOW.to_html(false)
	text = BOLD.sub(text, "[b]$1[/b]", true)
	text = CODE.sub(text, "[color=#%s]$1[/color]" % yellow, true)
	text = HEADING.sub(text, "[b]$1[/b]", true)
	return BULLET.sub(text, "• ", true)


func show_entries() -> void:
	var lines: PackedStringArray = []
	for entry: Dictionary in entries:
		var text := str(entry["text"]).replace("[", "[lb]")
		match entry["who"]:
			"you":
				lines.append("[color=#%s]› %s[/color]" % [Look.YELLOW.to_html(false), text])
			"agent":
				lines.append(marked_down(text.strip_edges()))
			"tool":
				lines.append("[color=#%s]  %s[/color]" % [Look.GREY.to_html(false), text.left(160)])
			"note":
				lines.append("[color=#%s]%s[/color]" % [Look.GREY.to_html(false), text])
	transcript.text = "\n\n".join(lines)
