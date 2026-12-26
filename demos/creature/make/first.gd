# godot --headless --path game -s first.gd: one triangle of each kind of mesh the church has, for the first picture (main.gd, all_shaders): the card
# makes a shader's program for the way a mesh keeps its points, so a triangle kept the same way has it made before the mesh itself is there.
extends SceneTree


func _initialize() -> void:
	var kinds := {}
	for pair in [["stone", "part"], ["leaf", "fern"], ["leaf", "shrub"], ["leaf", "weed"], ["leaf", "nettle"], ["ivy", "gothic"], ["ivy", "rock"]]:
		for file in DirAccess.get_files_at("res://abbey"):
			if file.begins_with(pair[1]) and file.ends_with(".res"):
				var form: ArrayMesh = load("res://abbey/" + file)
				for surface in form.get_surface_count():
					kinds["%s_%d_%d" % [pair[0], form.surface_get_format(surface), form.surface_get_primitive_type(surface)]] = [form, surface]
	for name: String in kinds:
		var form: ArrayMesh = kinds[name][0]
		var surface: int = kinds[name][1]
		var arrays := form.surface_get_arrays(surface)
		var points: int = arrays[Mesh.ARRAY_VERTEX].size()
		for part in arrays.size():
			if arrays[part] != null and part != Mesh.ARRAY_INDEX:
				arrays[part] = arrays[part].slice(0, arrays[part].size() / points * 3)
		if arrays[Mesh.ARRAY_INDEX] != null:
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
		var small := ArrayMesh.new()
		small.add_surface_from_arrays(form.surface_get_primitive_type(surface), arrays, [], {}, form.surface_get_format(surface) & ~((1 << Mesh.ARRAY_MAX) - 1))
		print(name, " ", small.surface_get_format(0) == form.surface_get_format(surface), " ", error_string(ResourceSaver.save(small, "res://first/%s.res" % name)))
	quit()
