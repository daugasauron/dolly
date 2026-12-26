extends MultiMeshInstance3D
## The small lights: they rest in the grass, on the water and on mushrooms, rise to whoever comes near and fly behind them from then on.
## They hang on nothing but their own springs, so they swing, bump into each other and ring.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")
const Sound := preload("res://sound.gd")

const NOTES: Array[float] = [1.0, 1.1225, 1.2599, 1.4983, 1.6818, 2.0] # five tones of the song, and the octave
const APART := 0.34
const NEAR := 6.0 # from where one rises
const JOINS := 2.6

enum { RESTS, RISES, FOLLOWS, HIDES }

var land: Land
var walker: Puffin
var sound: Sound
var places: Array[Vector3] = []
var speeds: Array[Vector3] = []
var homes: Array[Vector3] = []
var states: Array[int] = []
var since: Array[float] = []
var bright: Array[float] = []
var trail: Array[int] = [] # who follows, the nearest first
var runs := {} # who runs off when somebody comes, and where to
var freed := {} # who comes out of hiding, and in how long
var rang := 0.0
var hops := 0
var goal := Vector3.INF # where all of them circle for a while
var circles := 0.0
var wide := 2.0
var guide := Vector3.INF # what is next: the first of them waits on the way there
var leads := 0.0
var soars := 0.0 # 1: they fly over a wide back


func _init() -> void:
	var square := QuadMesh.new()
	square.size = Vector2(1, 1)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = square
	var material := ShaderMaterial.new()
	material.shader = preload("res://spark.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-500, -20, -500), Vector3(1000, 200, 1000))


func rest(at: Vector3) -> void:
	homes.append(at)
	places.append(at)
	speeds.append(Vector3.ZERO)
	states.append(RESTS)
	since.append(randf() * 9.0)
	bright.append(0.6)


## One that only something else sets free (free_later()): a glimmer until then.
func hide_at(at: Vector3) -> int:
	rest(at)
	states[-1] = HIDES
	return states.size() - 1


func free_later(k: int, seconds: float) -> void:
	freed[k] = seconds


## One that wants to be caught: from place to place, and at the last one it has friends.
func run(way: Array, friends: int) -> void:
	rest(way[0])
	var k := homes.size() - 1
	runs[k] = way.slice(1)
	for friend in friends:
		hide_at(way[-1] + Vector3(cos(friend * 2.5) * 0.5, -0.3, sin(friend * 2.5) * 0.5))
	runs[k].append(range(k + 1, k + 1 + friends))


func begin() -> void:
	multimesh.instance_count = homes.size()


func nearest(from: Vector3, within := 999.0) -> int:
	var best := -1
	for k in homes.size():
		if states[k] == RESTS and homes[k].distance_to(from) < within:
			within = homes[k].distance_to(from)
			best = k
	if best >= 0:
		return best
	for k in homes.size():
		if states[k] == HIDES and homes[k].distance_to(from) < within and not runs.values().any(func(way: Array) -> bool: return k in way[-1]):
			within = homes[k].distance_to(from)
			best = k
	return best


func note(k: int, loud: float) -> void:
	if rang > 0.07:
		rang = 0.0
		sound.once("chime", loud, NOTES[k % NOTES.size()] * (0.5 if k % 4 == 3 else 1.0))


## All that follow fly round a place for so long, then come back.
func circle(at: Vector3, seconds: float, far: float) -> void:
	goal = at
	circles = seconds
	wide = far


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	rang += delta
	circles = maxf(circles - delta, 0.0)
	var now := Time.get_ticks_msec() * 0.001
	var breast := walker.position + Vector3(0, 0.55, 0)
	# A hop throws them all up a little, one after the other.
	var kicked := walker.hops != hops
	hops = walker.hops
	for k: int in freed.keys():
		freed[k] -= delta
		if freed[k] < 0.0:
			freed.erase(k)
			states[k] = RISES
			since[k] = 0.0
			speeds[k] = Vector3(randf_range(-2, 2), 4.5, randf_range(-2, 2))
			note(k, 0.4)
	for k in homes.size():
		since[k] += delta
		var to := homes[k] + Vector3(0.10 * sin(now * 1.1 + k), 0.12 * sin(now * 1.7 + k * 2.0), 0.10 * cos(now * 0.9 + k))
		var pull := 14.0
		var drag := 5.0
		if states[k] == RESTS:
			var far := homes[k].distance_to(breast)
			bright[k] = lerpf(bright[k], 0.75 + 0.25 * sin(now * 2.0 + k * 1.7), 1.0 - exp(-delta * 3.0))
			var near := NEAR + 12.0 * soars
			if far < near and runs.has(k) and runs[k].size() > 1:
				homes[k] = runs[k].pop_front()
				bright[k] = 2.2
				speeds[k].y = 5.0
				note(k, 0.5)
			elif far < near:
				if runs.has(k):
					for friend: int in runs[k][0]:
						free_later(friend, randf_range(0.2, 0.8))
					runs.erase(k)
				states[k] = RISES
				since[k] = 0.0
				speeds[k] = Vector3(0, 3.4, 0)
				note(k, 0.22)
		elif states[k] == HIDES:
			bright[k] = 0.35 + 0.35 * maxf(sin(now * 1.4 + k), 0.0)
		if states[k] == RISES:
			# Up, a look round, and to them.
			to = homes[k] + Vector3(0.4 * sin(since[k] * 5.0), 1.5, 0.4 * cos(since[k] * 5.0))
			bright[k] = lerpf(bright[k], 1.5, 1.0 - exp(-delta * 5.0))
			if since[k] > 0.55:
				to = breast
				pull = 20.0
				drag = 4.0
			if (since[k] > 0.55 and places[k].distance_to(breast) < JOINS) or since[k] > 2.5:
				states[k] = FOLLOWS
				since[k] = 0.0
				trail.append(k)
				print("LIGHT %d" % trail.size())
				note(k, 0.55)
		elif states[k] == FOLLOWS:
			var turn := trail.find(k)
			if circles > 0.0:
				var a := now * 2.4 + TAU * turn / trail.size()
				to = goal + Vector3(cos(a), 0.5 * sin(a * 2.0 + turn), sin(a)) * wide
				pull = 9.0
				drag = 3.4
			elif turn == 0 and guide != Vector3.INF:
				to = waits(breast)
				pull = 7.0
				drag = 3.2
			else:
				# On both sides of them, the later the further out and back, where the view from behind sees them all.
				var side := 1.0 if turn % 2 else -1.0
				var row := (turn + 1) / 2
				var pace := clampf(walker.speed.length() / Puffin.RUN, 0.0, 1.6)
				var ahead := Vector3(sin(walker.facing), 0, cos(walker.facing))
				var right := Vector3(-ahead.z, 0, ahead.x)
				to = breast + right * side * (0.75 + 0.27 * row) * (1.0 + 1.6 * soars) + ahead * (1.5 * pace - 0.20 * row) + Vector3(0, 0.15 + 0.35 * sin(turn * 1.9), 0)
				# Who stands still has them about them, in slow rings.
				var still := smoothstep(1.5, 0.2, walker.speed.length())
				var a := now * (0.9 if turn % 2 else -0.7) + turn * 2.4
				var ring := 0.8 + 0.09 * turn
				to = to.lerp(breast + Vector3(cos(a) * ring, 0.35 + 0.55 * sin(turn * 1.9), sin(a) * ring), still)
				to += Vector3(sin(now * 1.9 + turn * 1.3), 0.8 * sin(now * 2.7 + turn * 2.1), cos(now * 1.6 + turn)) * 0.16
				pull = lerpf(46.0, 24.0, clampf(turn / 14.0, 0.0, 1.0))
				drag = 5.2
				if kicked:
					speeds[k].y += 3.4 - 0.12 * minf(turn, 14.0)
			bright[k] = lerpf(bright[k], 1.0, 1.0 - exp(-delta * 1.6))
		speeds[k] += (to - places[k]).limit_length(6.0) * pull * delta
		speeds[k] *= exp(-drag * delta)
		places[k] += speeds[k] * delta
		places[k].y = maxf(places[k].y, maxf(land.ground(places[k].x, places[k].z), 0.0) + 0.18)
	# They push each other apart; who bumps hard rings and shines.
	for i in trail.size():
		for j in range(i + 1, mini(i + 5, trail.size())):
			var a := trail[i]
			var b := trail[j]
			var off := places[a] - places[b]
			var far := off.length()
			if far < APART and far > 0.001:
				var way := off / far
				var hard := maxf(-(speeds[a] - speeds[b]).dot(way), 0.0)
				speeds[a] += way * (hard * 0.8 + 0.5)
				speeds[b] -= way * (hard * 0.8 + 0.5)
				if hard > 1.3:
					bright[a] = 1.8
					bright[b] = 1.8
					note(a, clampf(hard * 0.05, 0.05, 0.22))
	var last := Vector3.ZERO
	for turn in trail.size():
		if turn >= trail.size() / 2:
			last += places[trail[turn]] / (trail.size() - trail.size() / 2)
	for k in homes.size():
		multimesh.set_instance_transform(k, Transform3D(Basis(speeds[k], Vector3.UP, Vector3.BACK), places[k]))
		multimesh.set_instance_custom_data(k, Color(bright[k] * (1.0 if states[k] != FOLLOWS else lerpf(1.0, 0.6, clampf((trail.size() - 12) / 24.0, 0.0, 1.0))), 1.0 if states[k] in [RESTS, HIDES] else 0.0, fposmod(k * 0.37, 1.0), clampf(speeds[k].length() / 9.0, 0.0, 1.0)))
	var count := float(trail.size())
	RenderingServer.global_shader_parameter_set("tail", Vector4(last.x, last.y, last.z, clampf((count - 2.0) / 9.0, 0.0, 1.1)))


## The first of them is ahead on the way to what is next, comes back to who stays behind, and swings there and back before them.
func waits(breast: Vector3) -> Vector3:
	var way := (guide - breast) * Vector3(1, 0, 1)
	var now := Time.get_ticks_msec() * 0.001
	leads = lerpf(leads, 3.4 + 9.0 * soars + 0.9 * sin(now * 1.3), 0.05)
	var at := breast + way.limit_length(leads)
	# Round what stands in the way, so that who follows it comes past.
	for lump in land.lumps:
		var from := Vector2(at.x - lump.x, at.z - lump.y)
		if from.length() < lump.z + 1.2:
			from = from.normalized() * (lump.z + 1.2)
			at.x = lump.x + from.x
			at.z = lump.y + from.y
	at.y = maxf(land.under(at.x, at.z, breast.y + 3.0), 0.0) + 1.0 + 0.25 * sin(now * 2.3)
	if soars > 0.5:
		at.y = breast.y + 1.4 + 0.4 * sin(now * 2.3)
	elif way.length() < leads + 0.5:
		at.y = maxf(at.y, minf(guide.y, at.y + 3.0))
	return at + Vector3(cos(now * 2.1), 0, sin(now * 2.1)) * 0.3


func glow() -> float:
	return clampf(0.35 * minf(trail.size(), 1.0) + trail.size() / 16.0, 0.0, 1.35)
