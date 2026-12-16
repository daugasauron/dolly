extends Control
## The files the app sees, which the Files button shows: what is in ~/plans, a line each (plans,
## and what was uploaded: photos, videos, a sketch, a shop's 3D file of a thing the person may buy:
## its GLB, which IKEA's 3D viewer offers, or glTF, OBJ or FBX). Upload brings a new one in through
## the page's dialog. A plan's line shows that plan; a picture's shows it under the list; Save
## offers a file to the browser to keep (the page asks where).

const Look := preload("res://look.gd")
const ROW := 26.0
const WIDE := 320.0
const PICTURES := ["png", "jpg", "jpeg", "webp", "bmp", "gif", "tif", "tiff"]

var main: Node
var entries: Array = [] # [path, name, bytes], newest first
var preview: ImageTexture
var previewed := ""
var converting := [] # [ffmpeg's pid, the picture] while it makes a preview Godot can read
var unreadable := {} # pictures ffmpeg could not read either
var listed := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(func() -> void:
		if visible:
			refresh())


func _process(delta: float) -> void:
	if not visible:
		return
	if not converting.is_empty() and not OS.is_process_running(converting[0]):
		var picture: String = converting[1]
		converting = []
		if FileAccess.file_exists(beside(picture) + ".part"):
			DirAccess.rename_absolute(beside(picture) + ".part", beside(picture))
		else:
			unreadable[picture] = true
		if picture == previewed:
			show_preview(picture)
	listed += delta
	if listed > 1.0:
		refresh()


## What ~/plans holds, and a folder's files beside it (the frames of a video), newest first.
func refresh() -> void:
	listed = 0.0
	var found: Array = []
	var folders := [main.plans]
	for folder: String in DirAccess.get_directories_at(main.plans):
		if not folder.begins_with("."):
			folders.append(main.plans.path_join(folder))
	for folder: String in folders:
		for name in DirAccess.get_files_at(folder):
			if name.begins_with(".") or name.ends_with(".part"):
				continue
			var full: String = folder.path_join(name)
			var file := FileAccess.open(full, FileAccess.READ)
			var bytes := 0 if file == null else file.get_length()
			found.append([FileAccess.get_modified_time(full), full, full.trim_prefix(main.plans + "/"), bytes])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var next: Array = found.map(func(entry: Array) -> Array: return entry.slice(1))
	if next != entries:
		entries = next
		size = Vector2(WIDE, minf(ROW * (entries.size() + 1) + 16.0 + (200.0 if preview != null else 0.0), get_parent_area_size().y - 80.0))
		queue_redraw()


func upload_rect() -> Rect2:
	return Rect2(Vector2(8, 6), Vector2(WIDE - 16, ROW - 4))


func row_rect(index: int) -> Rect2:
	return Rect2(Vector2(8, 6 + ROW * (index + 1)), Vector2(WIDE - 16, ROW - 2))


func save_rect(index: int) -> Rect2:
	var row := row_rect(index)
	return Rect2(row.end - Vector2(44, row.size.y), Vector2(44, row.size.y))


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		if event is InputEventMouseMotion:
			queue_redraw()
		return
	accept_event()
	if upload_rect().has_point(button.position):
		OS.create_process("/bin/upload", [main.plans + "/"])
		main.say("Choose a file in the page's dialog: it goes into ~/plans.")
		return
	for index in entries.size():
		if not row_rect(index).has_point(button.position):
			continue
		var path: String = entries[index][0]
		if save_rect(index).has_point(button.position):
			OS.create_process("/bin/download", [path])
			main.say("The page offers %s, at its bottom left." % path.get_file())
		elif path.ends_with(".json"):
			main.show_plan(path)
		elif path.get_extension().to_lower() in PICTURES:
			show_preview(path)
		queue_redraw()
		return


## A picture under the list: as it is where Godot reads it (PNG, WebP), else as a PNG ffmpeg makes
## beside it once (".NAME.png", which the list leaves out): this Godot reads no JPEG.
func show_preview(path: String) -> void:
	previewed = path
	var png := beside(path)
	var image := Image.load_from_file(path) if path.get_extension().to_lower() in ["png", "webp"] else null
	if image == null and FileAccess.file_exists(png) and FileAccess.get_modified_time(png) >= FileAccess.get_modified_time(path):
		image = Image.load_from_file(png)
	if image == null and converting.is_empty() and not unreadable.has(path):
		converting = [OS.create_process("/usr/bin/ffmpeg", ["-loglevel", "error", "-y", "-i", path, "-frames:v", "1", "-vf", "scale='min(800,iw)':-2", "-f", "image2", "-c:v", "png", png + ".part"]), path]
	preview = null if image == null else ImageTexture.create_from_image(image)
	size.y = minf(ROW * (entries.size() + 1) + 16.0 + 200.0, get_parent_area_size().y - 80.0)
	queue_redraw()


func beside(path: String) -> String:
	return path.get_base_dir().path_join("." + path.get_file() + ".png")


func _draw() -> void:
	var font: Font = main.font
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.PANEL, 0.96))
	draw_rect(Rect2(Vector2.ZERO, size), Look.LINE, false, 1.0)
	var pointer := get_local_mouse_position()
	var upload := upload_rect()
	draw_rect(upload, Look.YELLOW if upload.has_point(pointer) else Look.GROUND)
	draw_rect(upload, Look.YELLOW, false, 1.0)
	draw_string(font, upload.position + Vector2(10, 16), "Upload: a plan, photos, a sketch, a shop's GLB", HORIZONTAL_ALIGNMENT_LEFT, upload.size.x - 20.0, 12,
		Look.GROUND if upload.has_point(pointer) else Look.YELLOW)
	var bottom := size.y - (210.0 if preview != null else 8.0)
	for index in entries.size():
		var row := row_rect(index)
		if row.end.y > bottom:
			break
		var entry: Array = entries[index]
		var shown: bool = entry[0] == main.path or entry[0] == previewed
		if row.has_point(pointer) or shown:
			draw_rect(row, Color(Look.YELLOW, 0.14))
		var bytes: int = entry[2]
		var amount := "%d KB" % ceili(bytes / 1024.0) if bytes < 1048576 else "%.1f MB" % (bytes / 1048576.0)
		draw_string(font, row.position + Vector2(6, 17), entry[1], HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 120.0, 12, Look.YELLOW if shown else Look.TEXT)
		draw_string(font, row.position + Vector2(row.size.x - 112, 17), amount, HORIZONTAL_ALIGNMENT_RIGHT, 60, 11, Look.GREY)
		var save := save_rect(index)
		draw_string(font, save.position + Vector2(0, 17), "Save", HORIZONTAL_ALIGNMENT_CENTER, save.size.x, 11,
			Look.YELLOW if save.has_point(pointer) else Look.GREY)
	if preview != null:
		var room := Rect2(Vector2(8, size.y - 206), Vector2(WIDE - 16, 198))
		var fit := minf(room.size.x / preview.get_width(), room.size.y / preview.get_height())
		var shown_size := Vector2(preview.get_width(), preview.get_height()) * fit
		draw_texture_rect(preview, Rect2(room.position + (room.size - shown_size) / 2.0, shown_size), false)
