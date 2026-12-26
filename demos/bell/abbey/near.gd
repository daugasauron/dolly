# The abbey for one who stays by the bell: its stone in full only as far as the camera comes near to, and its leaves in numbers that pack.
# godot --headless --script near.gd -- FOLDER, the folder with the whole abbey's meshes and beds (demos/godot/abbey/make).
extends SceneTree

const BELL := Vector3(0, 1.6, -13)
# From so many metres on, the stone's next coarser level.
const BANDS := [7.0, 12.0, 18.0]
const MOSS := 6 # Of the beds: tufts that are not drawn farther off than 11 m.
var ground: PackedFloat32Array
var stands: PackedVector3Array # Where the camera may be, one place for each metre.


func _init() -> void:
	var from := OS.get_cmdline_user_args()[0]
	ground = FileAccess.get_file_as_bytes(from + "/ground.bin").to_float32_array()
	places()
	for part in 24:
		thin(load("%s/part_%02d.res" % [from, part]), part)
	for kind in 7:
		pack(from, kind)
	quit()


func height(x: float, z: float) -> float:
	return ground[clampi(int((z + 47) / 0.15), 0, 329) * 160 + clampi(int((x + 12) / 0.15), 0, 159)]


# As bell.gd moves it: outwards until a wall stands in the way.
func places() -> void:
	var seen := {}
	for turn in 96:
		for lean in 14:
			var back := Basis.from_euler(Vector3(-1.2 + lean * 0.15, turn * TAU / 96, 0)) * Vector3(0, 0, 1)
			var free := 0.8
			while free < 9 and height(BELL.x + back.x * (free + 0.4), BELL.z + back.z * (free + 0.4)) < 9:
				free += 0.1
				seen[Vector3i((BELL + back * free).round())] = true
	for cell: Vector3i in seen:
		stands.append(Vector3(cell))
	print("STANDS ", stands.size())


# From how near the camera sees this place at most. It always looks at the bell, so what is behind it does not count.
func away(at: Vector3) -> float:
	var least := INF
	for stand in stands:
		var way := at - stand
		var far := way.length()
		if far < least and (far < 1.5 or way.dot(BELL - stand) > 0.45 * far * stand.distance_to(BELL)):
			least = far
	return least


func thin(whole: ArrayMesh, part: int) -> void:
	var arrays := whole.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var known := {}
	var bands: Array[PackedInt32Array] = []
	for band in BANDS.size() + 1:
		bands.append(PackedInt32Array())
	for i in range(0, corners.size(), 3):
		# By cells of 40 cm, which is near enough.
		var cell := Vector3i((points[corners[i]] * 2.5).round())
		if not known.has(cell):
			known[cell] = BANDS.filter(func(from: float) -> bool: return away(Vector3(cell) / 2.5) >= from).size()
		bands[known[cell]].append_array(corners.slice(i, i + 3))
	var format := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
	var made := ImporterMesh.new()
	var said := ""
	for band in bands.size():
		if not bands[band]:
			continue
		var kept := bands[band]
		if band:
			var levels := ImporterMesh.new()
			levels.add_surface(Mesh.PRIMITIVE_TRIANGLES, only(arrays, kept), [], {}, null, "", format)
			levels.generate_lods(60, 25, [])
			if levels.get_surface_lod_count(0):
				var own: Array = levels.get_surface_arrays(0)
				var coarse := only(own, levels.get_surface_lod_indices(0, mini(band, levels.get_surface_lod_count(0)) - 1))
				said += " %.0f m: %d of %d" % [BANDS[band - 1], coarse[Mesh.ARRAY_INDEX].size() / 3, kept.size() / 3]
				made.add_surface(Mesh.PRIMITIVE_TRIANGLES, coarse, [], {}, null, "", format)
				continue
		said += " in full: %d" % (kept.size() / 3)
		made.add_surface(Mesh.PRIMITIVE_TRIANGLES, only(arrays, kept), [], {}, null, "", format)
	made.generate_lods(60, 25, [])
	ResourceSaver.save(made.get_mesh(), "res://abbey/part_%02d.res" % part, ResourceSaver.FLAG_COMPRESS)
	print("PART %d%s" % [part, said])


# The arrays with these triangles and no other points.
func only(arrays: Array, corners: PackedInt32Array) -> Array:
	var place := {}
	var left := PackedInt32Array()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var lights: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	for corner in corners:
		if not place.has(corner):
			place[corner] = points.size()
			points.append(arrays[Mesh.ARRAY_VERTEX][corner])
			normals.append(arrays[Mesh.ARRAY_NORMAL][corner])
			for n in 2:
				lights[n].append_array(arrays[Mesh.ARRAY_CUSTOM0 + n].slice(corner * 4, corner * 4 + 4))
		left.append(place[corner])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_CUSTOM0] = lights[0]
	out[Mesh.ARRAY_CUSTOM1] = lights[1]
	out[Mesh.ARRAY_INDEX] = left
	return out


# A leaf's sixteen numbers: places to 2 mm, the rest to a thousandth.
func pack(from: String, kind: int) -> void:
	var beds: Dictionary = FileAccess.open("%s/beds_%d.bin" % [from, kind], FileAccess.READ).get_var()
	var all := 0
	var stay := 0
	for bed in beds:
		var numbers: PackedFloat32Array = beds[bed]
		var kept := PackedFloat32Array()
		all += numbers.size() / 16
		for i in range(0, numbers.size(), 16):
			if kind == MOSS and away(Vector3(numbers[i + 3], numbers[i + 7], numbers[i + 11])) > 11:
				continue
			for n in 16:
				kept.append(roundf(numbers[i + n] * 512) / 512 if n in [3, 7, 11] else roundf(numbers[i + n] * 1024) / 1024)
		beds[bed] = kept
		stay += kept.size() / 16
	FileAccess.open("res://abbey/beds_%d.bin" % kind, FileAccess.WRITE).store_var(beds)
	print("BEDS %d: %d of %d" % [kind, stay, all])
