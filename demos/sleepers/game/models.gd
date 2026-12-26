## What Blender made (models/*.blend, baked by bake.py), read from DIRECTORY as the game starts: a file baked again there shows on the next start.

const DIRECTORY := "/usr/share/sleepers/baked"

static var meshes := {}
static var craft: ShaderMaterial


static func read(name: String) -> void:
	var file := FileAccess.open("%s/%s.baked" % [DIRECTORY, name], FileAccess.READ)
	if file == null:
		OS.crash("%s.baked cannot be read" % name)
	while file.get_position() < file.get_length():
		var line := file.get_line().split(" ")
		var corners := int(line[1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(corners * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(corners * 12).to_vector3_array()
		arrays[Mesh.ARRAY_COLOR] = file.get_buffer(corners * 16).to_color_array()
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(int(line[2]) * 4).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes[line[0]] = mesh


static func made(name: String, parent: Node, at := Vector3.ZERO, turn := 0.0) -> MeshInstance3D:
	if craft == null:
		craft = ShaderMaterial.new()
		craft.shader = preload("res://craft.gdshader")
	var part := MeshInstance3D.new()
	part.name = name
	part.mesh = meshes[name]
	part.material_override = craft
	part.position = at
	part.rotation.y = turn
	parent.add_child(part)
	return part


## Grass on a giant: COUNT tufts where its PART is green, lies flat and GROWS says so.
static func fur(part: MeshInstance3D, count: int, grows: Callable) -> void:
	var arrays := part.mesh.surface_get_arrays(0)
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ups: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var paints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var spots := {} # one corner for each place of 0.3 m: a mesh's own corners lie closer in some parts than in others
	for k in corners.size():
		if ups[k].y > 0.6 and grows.call(corners[k], paints[k]):
			spots[Vector2i(roundi(corners[k].x / 0.3), roundi(corners[k].z / 0.3))] = k
	var green := spots.values()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = preload("res://land.gd").tuft(5, 1.0)
	many.instance_count = count
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in count:
		var k: int = green[random.randi() % green.size()]
		var slope := Vector2(-ups[k].x, -ups[k].z) / ups[k].y
		var off := Vector2(random.randfn(0.0, 0.16), random.randfn(0.0, 0.16))
		var at := corners[k] + Vector3(off.x, slope.dot(off) - 0.03, off.y)
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(0.45, 0.85)), at))
		many.set_instance_custom_data(i, Color(random.randf(), at.x, at.z))
	var grass := MultiMeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://fur.gdshader")
	grass.name = "fur"
	grass.multimesh = many
	grass.material_override = material
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.visibility_range_end = 70.0
	part.add_child(grass)
