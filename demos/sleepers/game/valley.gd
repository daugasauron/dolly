extends Node3D
## The high isle's bowl: mushrooms that shine and ring under who hops on them, and in the middle an old lamp that has gone out.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")
const Models := preload("res://models.gd")
const Lights := preload("res://lights.gd")
const Sound := preload("res://sound.gd")

const CAP := 1.0 # the model's: how wide, and how high its top is
const HIGH := 1.55
const FIRST: Array[float] = [0.9, 0.85] # the lowest of a stair sits deep in the ground: who walks onto it flies
const HILL := Vector2(-25, -4) # some of them on the first island

var land: Land
var walker: Puffin
var lights: Lights
var sound: Sound
var caps: Array[Node3D] = []
var hit: Array[float] = [] # since somebody landed on it
var lamp: MeshInstance3D
var small: Array[Dictionary] = [] # lamps over three of the large ones, each with lights of its own: the old one burns with them
var lit := -1.0 # seconds since the lamp burns


func grow() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	# Stairs of them from the bowl's floor up to lights that hang high, and small ones about.
	for k in 5:
		var a := TAU * k / 5.0 + 0.6
		var out := Vector2.from_angle(a)
		for step in 3:
			plant(Land.VALLEY + out.rotated(0.34 * step) * (10.5 + 1.6 * step), [FIRST[0], 1.3, 2.1][step], random.randf() * TAU)
		var last := caps[-1].position
		if k % 2 == 0:
			var lens := Models.made("lens", self, last + Vector3(0, HIGH * 2.1 + 1.5, 0))
			lens.scale = Vector3.ONE * 0.8
			small.append({lens = lens, at = lens.position, burns = -1.0, stairs = caps.slice(-3),
				keeps = range(4).map(func(n: int) -> int: return lights.hide_at(lens.position + Vector3(0.15 * n - 0.2, 0.1, 0)))})
		else:
			lights.rest(last + Vector3(0, HIGH * 2.1 + 3.4, 0))
		lights.rest(caps[-3].position + Vector3(0, HIGH * FIRST[0] + 1.2, 0))
	for k in 34:
		var at := Land.VALLEY + Vector2.from_angle(random.randf() * TAU) * random.randf_range(6.0, 25.0)
		if caps.any(func(cap: Node3D) -> bool: return Vector2(cap.position.x, cap.position.z).distance_to(at) < 1.2 + cap.scale.x):
			continue
		plant(at, random.randf_range(0.18, 0.5), random.randf() * TAU)
	var middle := Vector3(Land.VALLEY.x, land.ground(Land.VALLEY.x, Land.VALLEY.y), Land.VALLEY.y)
	Models.made("cairn", self, middle).scale = Vector3.ONE * 1.5
	lamp = Models.made("lens", self, middle + Vector3(0, 3.3, 0), 0.5)
	lamp.scale = Vector3.ONE * 1.5
	land.lumps.append(Vector3(middle.x, middle.z, 1.3))
	# On the first island a few stand by themselves, for who finds them by day.
	for step in 3:
		plant(HILL + Vector2.from_angle(1.9 * step) * 2.9, [FIRST[1], 1.15, 1.7][step], step * 1.3)
		lights.rest(caps[-1].position + Vector3(0, HIGH * size(caps.size() - 1) + 1.8 + 0.8 * step, 0))
	land.walks.append(top)
	land.springs.append(throws)


func plant(at: Vector2, size: float, turn: float) -> void:
	var cap := Models.made("glowcap", self, Vector3(at.x, land.ground(at.x, at.y) - (HIGH * size - 0.45 if size in FIRST else 0.05), at.y), turn)
	cap.scale = Vector3.ONE * size
	cap.set_meta("size", size)
	caps.append(cap)
	hit.append(99.0)


func size(k: int) -> float:
	return caps[k].get_meta("size")


func on(x: float, z: float) -> int:
	if Vector2(x, z).distance_to(Land.VALLEY) > 28.0 and Vector2(x, z).distance_to(HILL) > 6.0:
		return -1
	for k in caps.size():
		if Vector2(x - caps[k].position.x, z - caps[k].position.z).length() < CAP * size(k) and size(k) > 0.6:
			return k
	return -1


func top(x: float, z: float) -> float:
	var k := on(x, z)
	if k < 0:
		return -99.0
	var far := Vector2(x - caps[k].position.x, z - caps[k].position.z).length() / size(k)
	return caps[k].position.y + (HIGH - 0.45 * far * far) * size(k)


## How fast it throws up who lands on it: the larger the higher.
func throws(at: Vector3) -> float:
	var k := on(at.x, at.z)
	if k < 0 or at.y < top(at.x, at.z) - 0.3:
		return 0.0
	hit[k] = 0.0
	sound.once("chime", 0.9, 1.6 / (0.6 + size(k)))
	return 9.5 + 2.0 * size(k)


func burning() -> int:
	return small.filter(func(one: Dictionary) -> bool: return one.burns > 1.0).size()


## Where to from here: the lamps, each up its stairs, then the old one.
func way(from: Vector3) -> Vector3:
	var best: Dictionary = {}
	for one in small:
		if one.burns < 0.0 and (best.is_empty() or one.at.distance_to(from) < best.at.distance_to(from)):
			best = one
	if best.is_empty():
		return lamp.position
	var high: float = from.y - best.stairs[0].position.y
	if high > 4.0:
		return best.at
	var step := 1 if high > 2.4 else 0
	return best.stairs[step].position + Vector3(0, HIGH * [FIRST[0], 1.3][step], 0)


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for lamp_too in small:
		var by: float = walker.position.distance_to(lamp_too.lens.position)
		if lamp_too.burns < 0.0 and by < 2.9 and lights.circles == 0.0:
			lamp_too.burns = 0.0
			lights.circle(lamp_too.lens.position, 2.2, 1.0)
			sound.once("opens", 0.6, 1.5)
			for n in 4:
				lights.free_later(lamp_too.keeps[n], 1.3 + 0.3 * n)
			# It goes through all that stand about, the nearest first.
			for k in caps.size():
				hit[k] = -0.09 * caps[k].position.distance_to(lamp_too.lens.position)
		elif lamp_too.burns >= 0.0:
			lamp_too.burns += delta
		lamp_too.lens.position = lamp_too.at + Vector3(0, 0.15 * sin(now * 1.2 + lamp_too.at.x), 0)
		lamp_too.lens.rotation.y += delta * (0.3 if lamp_too.burns < 0.0 else 1.6)
		lamp_too.lens.set_instance_shader_parameter("glow", Vector4(1.0, 0.72, 0.36, 0.10 + 0.08 * sin(now * 1.9) + 2.5 * smoothstep(0.6, 2.2, lamp_too.burns)))
	for k in caps.size():
		if caps[k].position.distance_to(walker.position) > 90.0:
			continue
		hit[k] += delta
		var near := smoothstep(7.0 + 4.0 * lights.glow(), 1.5, walker.position.distance_to(caps[k].position))
		var ring := exp(-hit[k] * 2.2) if hit[k] > 0.0 else 0.0
		var shines := 0.05 + 0.03 * sin(now * 0.8 + k) + 0.34 * near + 1.2 * ring + (0.25 if lit > 0.0 else 0.0)
		caps[k].set_instance_shader_parameter("glow", Vector4(0.18, 0.85, 0.80, shines))
		var press := ring * cos(hit[k] * 17.0) * 0.22
		caps[k].basis = Basis(Vector3.UP, k * 2.4) * Basis.from_scale(Vector3(1.0 + press * 0.6, 1.0 - press, 1.0 + press * 0.6) * float(caps[k].get_meta("size")))
	if lit < 0.0:
		var by := walker.position.distance_to(lamp.position) < 6.5
		lamp.set_instance_shader_parameter("glow", Vector4(1.0, 0.62, 0.25, 0.12 * burning()))
		if by and burning() == small.size():
			lit = 0.0
			lights.circle(lamp.position, 7.0, 1.6)
			sound.once("opens", 0.9)
			print("LIT %d" % Time.get_ticks_msec())
	else:
		lit += delta
		lamp.rotation.y += delta * 1.4
		lamp.set_instance_shader_parameter("glow", Vector4(1.0, 0.75, 0.40, 6.0 * smoothstep(0.5, 4.0, lit)))
