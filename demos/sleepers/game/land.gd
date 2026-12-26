extends Node3D
## The island: its height at a place, a mesh and a texture of it, the sea about it.

const CORNER := Vector2(-160, -128)
const SIZE := Vector2i(252, 176) # in metres, a corner a metre
const PATH: Array[Vector2] = [Vector2(0, 19), Vector2(0, 8), Vector2(-3, -4), Vector2(2, -16), Vector2(4, -29), Vector2(4, -37)]

const VALLEY := Vector2(-112, -62) # the high isle's middle, a bowl full of fog
const WALKS: Array[Vector2] = [Vector2(4, -62), Vector2(-14, -52), Vector2(-40, -56), Vector2(-69, -62)] # the tortoise's way to it
const SLEEPS := Vector2(4, -62) # where the tortoise lies

var heights := PackedFloat32Array()
var masks := PackedColorArray()
var walks: Array[Callable] = [] # what else one walks on: each says its height at a place, or -99
var fields: Array[MultiMeshInstance3D] = [] # near grass, far grass, flowers
var lumps: Array[Vector3] = [] # what one can't walk through: a place and how wide
var springs: Array[Callable] = [] # what throws up who lands on it: each says how fast
var crowns: Array[AABB] = [] # of the trees: the view stays out


func bump(p: Vector2, at: Vector2, wide: float) -> float:
	return exp(-p.distance_squared_to(at) / (wide * wide))


## From -1 to 1, in no pattern one sees: Dolly's Godot is built without its noise.
func uneven(p: Vector2) -> float:
	return 0.45 * sin(p.x * 0.105 + 1.9 * sin(p.y * 0.061 + 2.0)) + 0.33 * sin(p.y * 0.173 + 1.6 * sin(p.x * 0.117 + 5.0)) + 0.22 * sin((p.x - p.y) * 0.29 + 1.3 * sin((p.x + p.y) * 0.21))


func to_path(p: Vector2) -> float:
	var nearest := 999.0
	for k in PATH.size() - 1:
		nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, PATH[k], PATH[k + 1])))
	return nearest


func to_way(p: Vector2) -> float:
	var nearest := 999.0
	for k in WALKS.size() - 1:
		nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, WALKS[k], WALKS[k + 1])))
	return nearest


## The high isle: cliffs all round, and within them a bowl.
func isle(p: Vector2) -> float:
	var far := p.distance_to(VALLEY)
	if far > 40.0:
		return -99.0
	far += uneven(p * 1.6) * 2.2
	return lerpf(-6.5, 5.6 + 0.8 * uneven(p * 3.0), smoothstep(32.0, 28.6, far)) - 4.4 * smoothstep(23.0, 12.0, far) + 0.35 * uneven(p * 5.0)


func shape(p: Vector2) -> float:
	var wave := uneven(p)
	# The island's edge, and the bay cut into it from the north-east.
	var inland := 1.0 - Vector2((p.x + 6.0) / 56.0, (p.y + 42.0) / 63.0).length() + wave * 0.16
	inland -= 0.75 * bump(p, Vector2(48, -76), 27.0)
	var h := lerpf(-6.5, 1.0, smoothstep(-0.22, 0.05, inland)) + 2.6 * smoothstep(0.05, 0.4, inland)
	h += smoothstep(0.06, 0.3, inland) * (9.5 * bump(p, Vector2(-31, -30), 15.0) + 6.0 * bump(p, Vector2(47, -22), 12.0) + 5.0 * bump(p, Vector2(-14, -96), 16.0)
		+ uneven(p * 2.7 + Vector2(90, 0)) * 1.5)
	# Level where the village stands, along the path, and where the tortoise lies.
	var level := maxf(maxf(bump(p, Vector2(4, 9), 11.0) * 1.2, smoothstep(6.0, 1.5, to_path(p)) * 0.75), smoothstep(27.0, 17.0, p.distance_to(SLEEPS)))
	level = maxf(level, smoothstep(17.0, 9.0, to_way(p)))
	h = lerpf(h, minf(h, 2.7), clampf(level, 0.0, 1.0)) if h > 0.6 else h
	# Where it wades the sea is no deeper than its legs.
	h = maxf(h, lerpf(-6.5, -1.9, smoothstep(15.0, 9.0, to_way(p))))
	return maxf(h, isle(p))


func _init() -> void:
	var wide := SIZE.x + 1
	heights.resize(wide * (SIZE.y + 1))
	masks.resize(heights.size())
	for z in SIZE.y + 1:
		for x in wide:
			heights[z * wide + x] = shape(CORNER + Vector2(x, z))
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	points.resize(heights.size())
	normals.resize(heights.size())
	var image := Image.create(wide, SIZE.y + 1, false, Image.FORMAT_RGBAF)
	for z in SIZE.y + 1:
		for x in wide:
			var at := z * wide + x
			var p := CORNER + Vector2(x, z)
			var h := heights[at]
			var slope := Vector3(heights[maxi(at - 1, 0)] - heights[mini(at + 1, heights.size() - 1)], 2.0, heights[maxi(at - wide, 0)] - heights[mini(at + wide, heights.size() - 1)]).normalized()
			var grass := smoothstep(0.75, 1.5, h + uneven(p * 4.0) * 0.6) * smoothstep(0.66, 0.80, slope.y)
			var wood := smoothstep(20.0, 12.0, p.distance_to(Vector2(-36, -74)))
			masks[at] = Color(0, grass, wood)
			points[at] = Vector3(p.x, h, p.y)
			normals[at] = slope
			image.set_pixel(x, z, Color(h, grass * (1.0 - wood), 0))
	var indices := PackedInt32Array()
	for z in SIZE.y:
		for x in SIZE.x:
			var a := z * wide + x
			if maxf(maxf(heights[a], heights[a + 1]), maxf(heights[a + wide], heights[a + wide + 1])) < -4.5:
				continue
			indices.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = masks
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	image.convert(Image.FORMAT_RGBAH)
	RenderingServer.global_shader_parameter_set("heights", ImageTexture.create_from_image(image))
	# The ground throws no shadow: under so low a sun it would draw stripes on itself.
	add(mesh, preload("res://land.gdshader")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sea := PlaneMesh.new()
	sea.size = Vector2(1400, 1400)
	sea.subdivide_width = 160
	sea.subdivide_depth = 160
	add(sea, preload("res://sea.gdshader")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The grass's budget: whole tufts near, single broad blades beyond them.
	grow(tuft(5, 1.0), 9000, 12.0, 0.0)
	grow(tuft(2, 2.1), 17000, 27.0, 0.0)
	grow(flower(), 3000, 30.0, 1.0)


func path_parts() -> PackedVector4Array:
	var parts := PackedVector4Array()
	for k in PATH.size() - 1:
		parts.append(Vector4(PATH[k].x, PATH[k].y, PATH[k + 1].x, PATH[k + 1].y))
	return parts


func field() -> Vector4:
	# The texture's texels stand on the corners.
	return Vector4(CORNER.x - 0.5, CORNER.y - 0.5, SIZE.x + 1, SIZE.y + 1)


func add(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("field", field())
	material.set_shader_parameter("path_parts", path_parts())
	part.mesh = mesh
	part.material_override = material
	add_child(part)
	return part


static func corner(tool: SurfaceTool, p: Vector3, up: float, colour: Color) -> void:
	tool.set_color(colour)
	tool.set_uv(Vector2(0, up))
	tool.add_vertex(p)


## Blades of grass out of one root.
static func tuft(count: int, broad: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in count:
		var a := TAU * k / count + 0.4
		var root := Vector3(cos(a), 0, sin(a)) * (0.08 + 0.05 * (k % 3)) * broad
		var side := Vector3(-sin(a * 1.7), 0, cos(a * 1.7)) * 0.027 * broad
		var tip := root * 2.2 + Vector3(0, 0.44 + 0.12 * (k % 3), 0)
		if broad > 1.0:
			for p: Array in [[root - side, 0.0], [root + side, 0.0], [tip, 1.0]]:
				corner(tool, p[0], p[1], Color.WHITE)
			continue
		var middle := root * 1.35 + Vector3(0, 0.3, 0)
		for p: Array in [[root - side, 0.0], [root + side, 0.0], [middle - side * 0.7, 0.55], [middle - side * 0.7, 0.55], [root + side, 0.0], [middle + side * 0.7, 0.55], [middle - side * 0.7, 0.55], [middle + side * 0.7, 0.55], [tip, 1.0]]:
			corner(tool, p[0], p[1], Color.WHITE)
	tool.index()
	return tool.commit()


## A stalk, five petals and a heart.
func flower() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in [[Vector3(-0.02, 0, 0), 0.0], [Vector3(0.02, 0, 0), 0.0], [Vector3(0, 0.46, 0), 0.9]]:
		corner(tool, p[0], p[1], Color(0, 0, 0))
	for k in 5:
		var a := TAU * k / 5
		var out := Vector3(cos(a), 0.35, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var heart := Vector3(0, 0.46, 0)
		for p: Vector3 in [heart, heart + out * 0.09 + side * 0.055, heart + out * 0.15, heart, heart + out * 0.15, heart + out * 0.09 - side * 0.055]:
			corner(tool, p, 1.0, Color(0, 1, 0))
		corner(tool, heart + Vector3(0, 0.035, 0), 1.0, Color(1, 1, 0))
		corner(tool, heart + Vector3(cos(a), 0.4, sin(a)) * 0.045, 1.0, Color(1, 1, 0))
		corner(tool, heart + Vector3(cos(a + TAU / 5), 0.4, sin(a + TAU / 5)) * 0.045, 1.0, Color(1, 1, 0))
	tool.index()
	return tool.commit()


func grow(mesh: ArrayMesh, count: int, reach: float, flowers: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_custom_data(i, Color(random.randf(), random.randf(), random.randf(), random.randf()))
	var part := MultiMeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://grass.gdshader")
	material.set_shader_parameter("field", field())
	material.set_shader_parameter("path_parts", path_parts())
	material.set_shader_parameter("reach", reach)
	material.set_shader_parameter("flowers", flowers)
	part.multimesh = many
	part.material_override = material
	part.custom_aabb = AABB(Vector3(-500, -20, -500), Vector3(1000, 80, 1000))
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	fields.append(part)


func ground(x: float, z: float) -> float:
	var u := clampf(x - CORNER.x, 0.0, SIZE.x - 0.001)
	var v := clampf(z - CORNER.y, 0.0, SIZE.y - 0.001)
	var i := int(v) * (SIZE.x + 1) + int(u)
	u = fmod(u, 1.0)
	v = fmod(v, 1.0)
	return lerpf(lerpf(heights[i], heights[i + 1], u), lerpf(heights[i + SIZE.x + 1], heights[i + SIZE.x + 2], u), v)


## Whether a place is in a tree's crown, or right beside it.
func crowned(at: Vector3) -> bool:
	for crown in crowns:
		if at.y > crown.position.y + crown.size.y * 0.35 and crown.has_point(at):
			return true
	return false


## What one stands on at a place, from no higher than `from`.
func under(x: float, z: float, from: float) -> float:
	var h := ground(x, z)
	for walk in walks:
		var other: float = walk.call(x, z)
		if other <= from:
			h = maxf(h, other)
	return h


func normal(x: float, z: float, from: float) -> Vector3:
	return Vector3(under(x - 0.4, z, from) - under(x + 0.4, z, from), 0.8, under(x, z - 0.4, from) - under(x, z + 0.4, from)).normalized()
