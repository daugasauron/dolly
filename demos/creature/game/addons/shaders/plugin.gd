# The renderer's shaders as an earlier run in Dolly left them in its user folder (shader_cache), put where the engine reads a pack's
# own. Without them the engine compiles them at each start. One that has changed since is compiled as before.
@tool
extends EditorPlugin

var packs := Packs.new()


func _enter_tree() -> void:
	add_export_plugin(packs)


func _exit_tree() -> void:
	remove_export_plugin(packs)


class Packs extends EditorExportPlugin:
	func _get_name() -> String:
		return "Shaders"


	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if features.has("start"):
			add_all("res://shader_cache", "res://.godot/shader_cache")


	func add_all(from: String, to: String) -> void:
		for name in DirAccess.get_directories_at(from):
			add_all(from.path_join(name), to.path_join(name))
		for name in DirAccess.get_files_at(from):
			add_file(to.path_join(name), FileAccess.get_file_as_bytes(from.path_join(name)), false)
