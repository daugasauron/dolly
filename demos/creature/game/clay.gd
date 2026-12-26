# The clay: a creature's hide on the graphics card, worked by strokes. Points, rings and colours lie in the card's memory; a dab is one round
# of clay.glsl over all of them, and what it did follows from the numbers it was given alone, so the same list makes the same creature.
class_name Clay
extends RefCounted

enum { PULL, ADD, CUT, SMOOTH, PAINT }
const WIDE := 512
const BALL := 0.105 # An eye's radius.
const STEPS := ["born", "pick", "aim", "work", "even", "settle", "show"]
const SIZES := {"places": 12, "colours": 4, "worn": 16}
const KEEPS := 4 # As many strokes can be taken back at once; for one before them the list is worked again.

var NOTHING := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]).to_byte_array()
var points := 0
var triangles := 0
var mesh := ArrayMesh.new()
var shown: Array[Texture2DRD] = [Texture2DRD.new(), Texture2DRD.new(), Texture2DRD.new()] # Places, normals, tints.
var card: RenderingDevice
var pipes := {}
var state: RID
var places: RID
var pictures: Array[RID] = []
var worn: RID
var kept := [] # {"many" (strokes before it), "places", "colours", "worn"}, the newest last.
var begun: Array[PackedByteArray] = [] # The body's places and colours, for a new start.
var colours: RID


func wear(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	points = file.get_32()
	triangles = file.get_32()
	var at := file.get_buffer(points * 12)
	var tints := file.get_buffer(points * 4)
	var faces := file.get_buffer(triangles * 12)
	var begins := file.get_buffer(points * 4 + 4)
	var rings := file.get_buffer(triangles * 12)
	begun = [at, tints]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at.to_vector3_array()
	arrays[Mesh.ARRAY_INDEX] = faces.to_int32_array()
	give_eyes(arrays)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	RenderingServer.call_on_render_thread(prepare.bind(at, tints, faces, begins, rings))


# Two eyes, which the shader puts where the clay's last two points are.
func give_eyes(arrays: Array) -> void:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ways := PackedVector3Array()
	var looks := PackedVector2Array() # On an eye: how near the middle of its look, and how high.
	var sides := PackedVector2Array() # Which it is, from the end.
	ways.resize(points)
	ways.fill(Vector3.UP)
	looks.resize(points)
	looks.fill(Vector2(-2, 0))
	sides.resize(points)
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 20
	var shell := ball.get_mesh_arrays()
	for side in 2:
		var look := Vector3((side * 2 - 1) * 0.8, 0.06, 0.8).normalized()
		var first := at.size()
		for n: Vector3 in shell[Mesh.ARRAY_NORMAL]:
			at.append(n * BALL)
			ways.append(n)
			looks.append(Vector2(n.dot(look), n.y))
			sides.append(Vector2(1 - side, 0))
		for corner in shell[Mesh.ARRAY_INDEX]:
			arrays[Mesh.ARRAY_INDEX].append(first + corner)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = ways
	arrays[Mesh.ARRAY_TEX_UV] = looks
	arrays[Mesh.ARRAY_TEX_UV2] = sides


func prepare(at: PackedByteArray, tints: PackedByteArray, faces: PackedByteArray, begins: PackedByteArray, rings: PackedByteArray) -> void:
	card = RenderingServer.get_rendering_device()
	places = card.storage_buffer_create(at.size(), at)
	var spare := card.storage_buffer_create(points * 16)
	colours = card.storage_buffer_create(tints.size(), tints)
	var empty := PackedByteArray()
	empty.resize(112)
	empty.encode_u32(0, 0xffffffff)
	state = card.storage_buffer_create(112, empty)
	var memory := [places, spare, colours, card.storage_buffer_create(faces.size(), faces), card.storage_buffer_create(begins.size(), begins), card.storage_buffer_create(rings.size(), rings), state]
	var uniforms: Array[RDUniform] = []
	for i in memory.size():
		uniforms.append(uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, i, memory[i]))
	for kind in [RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM]:
		var form := RDTextureFormat.new()
		form.format = kind
		form.width = WIDE
		form.height = (points + WIDE - 1) / WIDE
		form.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		if kind == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM: # Godot takes a second view of it, in sRGB.
			form.add_shareable_format(kind)
			form.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB)
		pictures.append(card.texture_create(form, RDTextureView.new()))
	worn = card.storage_buffer_create(points * 16)
	uniforms.append_array([null, null, null, uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 10, worn)])
	var code := FileAccess.get_file_as_string("res://clay.glsl.txt")
	# As this driver has them from an earlier run (it leaves them in user://), or translated now.
	var word: String = (code + RenderingServer.get_current_rendering_driver_name() + str(Engine.get_version_info().hash)).sha256_text()
	var ready: Dictionary = {}
	if FileAccess.file_exists("res://clay.steps"):
		ready = FileAccess.open("res://clay.steps", FileAccess.READ).get_var()
	if ready.get("word") != word:
		print("CLAY translates its steps")
		ready = {"word": word}
		for step in STEPS:
			var source := RDShaderSource.new()
			source.source_compute = "#version 450\n#define STEP_%s\n%s" % [step.to_upper(), code]
			var spirv := card.shader_compile_spirv_from_source(source)
			if spirv.compile_error_compute:
				print("SHADER ", step, " ", spirv.compile_error_compute)
			ready[step] = card.shader_compile_binary_from_spirv(spirv)
		FileAccess.open("user://clay.steps", FileAccess.WRITE).store_var(ready)
	for step in STEPS:
		var shader := card.shader_create_from_bytecode(ready[step])
		var used: Array[RDUniform] = []
		for i in {"born": [0, 4, 5, 10], "pick": [0, 3, 6], "aim": [0, 6], "work": [0, 2, 6, 10], "even": [0, 1, 2, 4, 5, 6, 10], "settle": [0, 1, 2, 6], "show": [0, 2, 4, 5, 6, 10]}[step]:
			used.append(uniforms[i])
		if step == "show":
			for i in 3:
				used.append(uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 7 + i, pictures[i]))
		pipes[step] = [card.compute_pipeline_create(shader), card.uniform_set_create(used, shader, 0)]
	run("born", points, NOTHING)
	for i in 3:
		shown[i].texture_rd_rid = pictures[i]
	print("CLAY %d points, %d triangles" % [points, triangles])


func uniform(type: int, binding: int, what: RID) -> RDUniform:
	var made := RDUniform.new()
	made.uniform_type = type
	made.binding = binding
	made.add_id(what)
	return made


# One dab where a ray meets the clay. PULL aims with its first and is then led by the rays that follow, in the plane it was taken in.
# `strokes` are [tool, first, from, way, ahead, radius, strength, colour, both sides]; runs on the render thread.
func work(strokes: Array) -> void:
	for one in strokes:
		var tool: int = one[0]
		var numbers := PackedFloat32Array([one[2].x, one[2].y, one[2].z, one[5], one[3].x, one[3].y, one[3].z, one[6], one[4].x, one[4].y, one[4].z, tool, one[7].r, one[7].g, one[7].b, (1 if one[1] else 0) + (2 if one[8] else 0)]).to_byte_array()
		if tool != PULL or one[1]:
			run("pick", triangles, numbers)
		run("aim", 1, numbers)
		if tool == PULL and one[1]:
			continue
		run("work", points, numbers)
		if tool != PAINT:
			for n in 4 if tool == SMOOTH else 5:
				run("even", points, numbers)
				run("settle", points, numbers)
	card.buffer_update(state, 96, 4, PackedByteArray([255, 255, 255, 255]))
	run("show", points, NOTHING)


func run(step: String, many: int, numbers: PackedByteArray) -> void:
	var list := card.compute_list_begin()
	card.compute_list_bind_compute_pipeline(list, pipes[step][0])
	card.compute_list_bind_uniform_set(list, pipes[step][1], 0)
	card.compute_list_set_push_constant(list, numbers, numbers.size())
	card.compute_list_dispatch(list, (many + 63) / 64, 1, 1)
	card.compute_list_end()


# What the last stroke met, and how many points it has moved since it was asked last.
func ask(answer: Callable) -> void:
	RenderingServer.call_on_render_thread(func() -> void: card.buffer_get_data_async(state, func(said: PackedByteArray) -> void: answer.call(said)))


# The body as it began.
func again() -> void:
	card.buffer_update(places, 0, begun[0].size(), begun[0])
	card.buffer_update(colours, 0, begun[1].size(), begun[1])
	run("born", points, NOTHING)
	kept.clear()


# As it is now, after `many` strokes, to come back to.
func keep(many: int) -> void:
	if kept and kept[-1].many == many:
		return
	var one: Dictionary = kept.pop_front() if kept.size() == KEEPS else {"places": card.storage_buffer_create(points * 12), "colours": card.storage_buffer_create(points * 4), "worn": card.storage_buffer_create(points * 16)}
	one.many = many
	for what: String in ["places", "colours", "worn"]:
		card.buffer_copy(get(what), one[what], 0, 0, points * SIZES[what])
	kept.append(one)


# As it was after `many` strokes, if that is still held.
func back(many: int) -> bool:
	var held := kept.filter(func(one: Dictionary) -> bool: return one.many == many)
	if held.is_empty():
		return false
	for what: String in ["places", "colours", "worn"]:
		card.buffer_copy(held[0][what], get(what), 0, 0, points * SIZES[what])
	kept = kept.filter(func(one: Dictionary) -> bool: return one.many <= many)
	return true


func read(answer: Callable) -> void:
	RenderingServer.call_on_render_thread(func() -> void:
		card.buffer_get_data_async(places, func(at: PackedByteArray) -> void:
			card.buffer_get_data_async(colours, func(tints: PackedByteArray) -> void: answer.call(at.to_vector3_array(), tints))))


# What it is now, in a word: the same after the same strokes.
func mark() -> String:
	return (card.buffer_get_data(places) + card.buffer_get_data(colours)).hex_encode().sha256_text().left(12)
