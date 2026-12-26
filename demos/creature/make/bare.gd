# godot --headless --path game -s bare.gd: takes the plain materials out of the church's plants and stones. The game draws them with its own shaders;
# with a material left in the mesh, Godot would have the card make that one's programs too, seconds of standing still for something never seen.
extends SceneTree


func bare(form: ArrayMesh, path: String) -> void:
	var plain: BaseMaterial3D = form.surface_get_material(0)
	if plain:
		form.set_meta("skin", [plain.albedo_texture, plain.normal_texture, plain.roughness_texture])
		for surface in form.get_surface_count():
			form.surface_set_material(surface, null)
	print(path, " ", form.get_meta("skin").map(func(map: Texture2D) -> String: return map.resource_path), " ", error_string(ResourceSaver.save(form, path, ResourceSaver.FLAG_COMPRESS)))


func _initialize() -> void:
	for plant in ["fern_02", "shrub_sorrel_01", "weed_plant_02", "nettle_plant"]:
		var n := 0
		while FileAccess.file_exists("res://abbey/%s_%d.res" % [plant, n]):
			bare(load("res://abbey/%s_%d.res" % [plant, n]), "res://abbey/%s_%d.res" % [plant, n])
			n += 1
	for thing in ["gothic_statue", "rock_moss_set_01"]:
		if FileAccess.file_exists("res://assets/%s/%s.gltf" % [thing, thing]):
			var forms: Array[Node] = load("res://assets/%s/%s.gltf" % [thing, thing]).instantiate().find_children("*", "MeshInstance3D", true, false)
			for n in forms.size():
				bare(forms[n].mesh, "res://abbey/%s_%d.res" % [thing, n])
	quit()
