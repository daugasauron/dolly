extends Node3D
## The Sleepers. It builds the island and what stands on it, and lets the evening go on as they wake.

const Land := preload("res://land.gd")
const Models := preload("res://models.gd")
const Puffin := preload("res://puffin.gd")
const View := preload("res://view.gd")
const Tortoise := preload("res://tortoise.gd")
const Little := preload("res://little.gd")
const Sound := preload("res://sound.gd")
const Lights := preload("res://lights.gd")
const Valley := preload("res://valley.gd")
const Finds := preload("res://finds.gd")
const Ray := preload("res://ray.gd")

const HARBOUR := Vector3(6, 0, 33)
const LITTLE := Vector2(2.4, -8.0) # where the small sleeper lies

var land: Land
var walker: Puffin
var view: View
var tortoise: Tortoise
var child: Little
var sound := Sound.new()
var lights := Lights.new()
var valley := Valley.new()
var finds := Finds.new()
var ray: Ray
var trees: Array[MeshInstance3D] = []
var trod := Image.create(128, 128, false, Image.FORMAT_RF) # when somebody last went where: 64 m, over and over
var trod_shown: ImageTexture
var trod_at := 0.0
var begins := Time.get_ticks_msec() # of the evening
var heard := {steps = 0, hops = 0, treads = 0, wing = 0.0, rose = false, lines = false, called = false, child = 0}
var sun := DirectionalLight3D.new()
var sky: MeshInstance3D
var hour := 0.0
var dawns := false
var told := 0.0
var ticked := 0 # when the last frame began; Godot itself says at most 150 ms
var frames: Array[float] = []
var recent: Array[float] = [] # the last pictures' times, which choose the ease
var ease := 0 # how much is left out for a slow machine, from 0 to 3
var eased := 0.0 # since that was chosen


func _ready() -> void:
	print("SCENE %d ms" % Time.get_ticks_msec())
	var from := Time.get_ticks_msec()
	for file in ["puffin", "tortoise", "meadow", "boats", "coast", "reefs", "valley"]:
		if FileAccess.file_exists("%s/%s.baked" % [Models.DIRECTORY, file]):
			Models.read(file)
	var read := Time.get_ticks_msec()
	land = Land.new()
	add_child(land)
	add_child(sound)
	print("READ %d ms, LAND %d ms" % [read - from, Time.get_ticks_msec() - read])
	air()
	coast()
	walker = Puffin.new()
	walker.land = land
	walker.position = Vector3(HARBOUR.x - 6.4, 0.92, HARBOUR.z - 5.0)
	add_child(walker)
	view = View.new()
	view.land = land
	view.walker = walker
	add_child(view)
	tortoise = Tortoise.new()
	tortoise.land = land
	tortoise.walker = walker
	tortoise.view = view
	view.solid = func(at: Vector3) -> bool: return land.crowned(at) or tortoise.holds(at)
	tortoise.lights = lights
	add_child(tortoise)
	tortoise.placed(Vector3(Land.SLEEPS.x, land.ground(Land.SLEEPS.x, Land.SLEEPS.y), Land.SLEEPS.y), 0.0)
	child = Little.new()
	child.land = land
	child.walker = walker
	child.great = tortoise
	child.view = view
	child.position = Vector3(LITTLE.x, 0, LITTLE.y)
	child.rotation.y = -2.2
	add_child(child)
	lights.land = land
	lights.walker = walker
	lights.sound = sound
	# The first one comes down from the pier's lantern; the others lie about the way to the giant.
	lights.rest(walker.position + Vector3(1.6, 2.6, -2.6))
	for at: Vector2 in [Vector2(0.5, 15), Vector2(9, 5), Vector2(-14, 1), Vector2(16, -9), Vector2(27, -4), Vector2(-9, -15), Vector2(-24, -13), Vector2(-31, -30), Vector2(-17, -31), Vector2(18, -29), Vector2(31, -32), Vector2(45, -22), Vector2(-44, -40), Vector2(27, 14)]:
		lights.rest(Vector3(at.x, maxf(land.ground(at.x, at.y), 0.0) + 0.75, at.y))
	valley.land = land
	valley.walker = walker
	valley.lights = lights
	valley.sound = sound
	add_child(valley)
	valley.grow()
	ray = Ray.new()
	ray.land = land
	ray.walker = walker
	ray.lights = lights
	ray.view = view
	ray.sound = sound
	add_child(ray)
	ray.placed()
	finds.land = land
	finds.walker = walker
	finds.lights = lights
	finds.sound = sound
	add_child(finds)
	finds.hide_in(trees)
	# Two that run: along the shore, and over the hills.
	for way: Array in [[Vector2(20, 20), Vector2(30, 9), Vector2(24, -2), Vector2(33, -14)], [Vector2(-20, 13), Vector2(-31, 4), Vector2(-35, -9), Vector2(-27, -21)]]:
		lights.run(way.map(func(at: Vector2) -> Vector3: return Vector3(at.x, maxf(land.ground(at.x, at.y), 0.0) + 0.9, at.y)), 3)
	add_child(lights)
	lights.begin()
	trod.fill(Color(-99, 0, 0))
	trod_shown = ImageTexture.create_from_image(trod)
	RenderingServer.global_shader_parameter_set("trod", trod_shown)
	# `-- at=X,Z,YAW` begins elsewhere, for a look.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("at="):
			var at := argument.trim_prefix("at=").split_floats(",")
			walker.position = Vector3(at[0], land.ground(at[0], at[1]), at[1])
			view.yaw = at[2]
			walker.facing = at[2] + PI
		elif argument.begins_with("hour="):
			hour = float(argument.trim_prefix("hour="))
	easier(1 if DisplayServer.is_touchscreen_available() else 0)
	print("READY %d ms" % Time.get_ticks_msec())


func air() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.9, 0.6, 0.4)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 5.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.15
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_split_1 = 0.22
	sun.shadow_blur = 1.4
	sun.shadow_normal_bias = 2.5
	sun.shadow_bias = 0.12
	add_child(sun)
	var ball := SphereMesh.new()
	ball.radius = 700.0
	ball.height = 1400.0
	sky = land.add(ball, preload("res://sky.gdshader"))
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func coast() -> void:
	# The far goal: the lighthouse on its rock, across the water.
	if Models.meshes.has("harbour"):
		Models.made("lighthouse", self, Vector3(47, -0.2, -165), 0.5).scale = Vector3.ONE * 2.1
		Models.made("harbour", self, HARBOUR)
		land.walks.append(quay)
		for x in [-11.2, -15.0, -18.6, -22.3]:
			land.lumps.append(Vector3(HARBOUR.x + x, HARBOUR.z - 13.0, 1.8))
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for k in 17:
		var at := Vector2(random.randf_range(-34, 40), random.randf_range(-48, -6))
		if land.to_path(at) < 5.0 or land.to_way(at) < 17.0 or at.distance_to(Land.SLEEPS) < 26.0 or land.ground(at.x, at.y) < 1.8:
			continue
		var turned := random.randf() * TAU
		var size := random.randf_range(0.9, 1.35)
		# None before the view of the giant's face (face()).
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(10, -31), Vector2(21, -18))) < 7.0 or at.distance_to(Valley.HILL) < 8.0:
			continue
		var tree := Models.made("tree_%d" % (k % 2), self, Vector3(at.x, land.ground(at.x, at.y), at.y), turned)
		tree.scale = Vector3.ONE * size
		trees.append(tree)
		land.crowns.append(tree.global_transform * tree.get_aabb())
		land.lumps.append(Vector3(at.x, at.y, 0.4))
	for k in 14:
		var at := Vector2(random.randf_range(-44, 44), random.randf_range(-100, 0))
		if land.to_path(at) < 3.0 or land.to_way(at) < 15.0 or at.distance_to(Land.SLEEPS) < 23.0:
			continue
		Models.made("stones_%d" % (k % 2), self, Vector3(at.x, land.ground(at.x, at.y) - 0.1, at.y), random.randf() * TAU).scale = Vector3.ONE * random.randf_range(0.7, 1.5)
		land.lumps.append(Vector3(at.x, at.y, 1.1))
	Models.made("cairn", self, Vector3(-4.5, land.ground(-4.5, -11), -11))
	for k in 9:
		var at := Vector2.from_angle(random.randf() * TAU) * random.randf_range(66, 96) + Vector2(-4, -44)
		if land.ground(at.x, at.y) < -1.5:
			Models.made("reef_%d" % (k % 4), self, Vector3(at.x, -0.2, at.y), random.randf() * TAU)
	Models.made("dinghy", self, Vector3(7.0, 0, 29.5), 0.1)
	Models.made("trawler", self, Vector3(24, 0, 44), 2.4)
	Models.made("sloop", self, Vector3(-20, 0, 52), 0.9)


## The height of the quay and its three piers.
func quay(x: float, z: float) -> float:
	x -= HARBOUR.x
	z -= HARBOUR.z
	if x > -24.0 and x < 16.0 and z > -16.0 and z < -9.4:
		return 1.18
	for pier: float in [3.6, -1.4, -6.4]:
		if absf(x - pier) < 0.8 and z >= -9.5 and z < -2.5:
			return 0.92
	return -99.0


func _process(delta: float) -> void:
	view.lead()
	if tortoise.meets():
		view.wish = Vector3.ZERO
	# A late picture takes more steps, not a longer one, so that nobody falls through anything.
	var parts := clampi(ceili(delta / 0.034), 1, 6)
	if ray.carries():
		walker.standing = true
		walker.speed = Vector3.ZERO
		walker.pose(delta, Vector3.ZERO)
	else:
		for k in parts:
			walker.walk(view.wish, view.hop, minf(delta / parts, 0.034))
			view.hop = view.hop and ray.state == Ray.LIES
	view.soars = move_toward(view.soars, 1.0 if ray.state == Ray.FLIES else 0.0, delta * 0.6)
	view.soars_way = ray.heading
	lights.soars = view.soars
	view.follow(minf(delta, 0.15))
	lights.guide = next()
	treads(delta)
	hear(delta)
	evening(delta)
	var up := lerpf(0.25, 0.09, smoothstep(0.0, 0.5, hour)) if hour < 0.5 else lerpf(0.10, 0.62, smoothstep(0.6, 0.9, hour)) # the moon's, then
	var way := Vector3(-0.62, up, -0.78).lerp(Vector3(0.96, up, 0.12), smoothstep(0.62, 0.52, hour) if dawns else 0.0).normalized()
	sun.look_at_from_position(way * 10.0, Vector3.ZERO)
	var light := Color(1.0, 0.74, 0.46).lerp(Color(1.0, 0.36, 0.22), smoothstep(0.0, 0.5, hour)).lerp(Color(0.42, 0.58, 0.95), smoothstep(0.5, 1.0, hour))
	sun.light_color = light
	sun.light_energy = lerpf(lerpf(3.4, 2.2, smoothstep(0.0, 0.5, hour)), 0.42, smoothstep(0.5, 1.0, hour)) * (smoothstep(0.0, 0.05, absf(hour - 0.57)) if dawns else 1.0)
	RenderingServer.global_shader_parameter_set("sun_way", way)
	RenderingServer.global_shader_parameter_set("hour", hour)
	RenderingServer.global_shader_parameter_set("walker", Vector4(walker.position.x, walker.position.y, walker.position.z, lights.glow()))
	sky.position = view.camera.position
	suit(delta)
	var now := Time.get_ticks_usec()
	if ticked:
		frames.append((now - ticked) / 1000.0)
	ticked = now
	told += delta
	if told > 5.0:
		frames.sort()
		print("FRAMES %d, middle %.1f ms, worst %s ms, the scripts' most %.1f ms, ease %d, at %s" % [frames.size(), frames[frames.size() / 2],
			frames.slice(-4).map(func(length): return roundi(length)), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, ease, walker.position])
		frames.clear()
		told = 0.0


## A machine that is late draws fewer pixels and less grass; one that is early gets them back.
func suit(delta: float) -> void:
	eased += delta
	recent.append(delta)
	if eased < 3.0 or recent.size() < 30:
		return
	recent.sort()
	var middle := recent[recent.size() / 2]
	var early := middle < 0.012 and eased > 12.0
	if middle > 0.024 and ease < 3:
		easier(ease + 1)
	elif early and ease > 0:
		easier(ease - 1)
	elif eased < 12.0:
		return
	recent.clear()
	eased = 0.0


func easier(to: int) -> void:
	ease = to
	var size := get_window().size
	get_viewport().scaling_3d_scale = minf(sqrt(1.6e6 / maxf(size.x * size.y, 1.0)), 1.0) * [1.0, 0.85, 0.7, 0.55][ease]
	for field in land.fields:
		field.multimesh.visible_instance_count = int(field.multimesh.instance_count * [1.0, 0.75, 0.5, 0.35][ease])


## What is next, from anywhere: a light that waits, a giant that breathes, the lamp in the fog.
func next() -> Vector3:
	var on_isle := walker.position.distance_to(Vector3(Land.VALLEY.x, 2, Land.VALLEY.y)) < 36.0
	if valley.lit >= 0.0:
		if ray.state == Ray.WAITING:
			return valley.lamp.position
		if ray.burns < 0.0 and ray.state in [Ray.FLIES, Ray.LIES]:
			return ray.way() if ray.state == Ray.FLIES else ray.seat()
		return Vector3.INF
	if on_isle:
		return valley.way(walker.position)
	if tortoise.awake >= 0.0:
		return tortoise.global_position + Vector3(0, 8, 0) if not tortoise.ridden() else tortoise.nose()
	if lights.trail.size() >= Tortoise.NEEDS:
		return tortoise.nose()
	var rests := lights.nearest(walker.position)
	return lights.homes[rests] if rests >= 0 else tortoise.nose()


## The evening goes on with what they do: gold, red as the giant gets up, night on its back, and morning once the lamp burns.
func evening(delta: float) -> void:
	var to := 0.0
	if tortoise.awake > 7.0:
		to = 0.40
	if tortoise.gone > 12.0:
		to = 0.62
	if walker.position.distance_to(Vector3(Land.VALLEY.x, 2, Land.VALLEY.y)) < 34.0:
		to = 0.95
	if valley.lit > 5.0 and ray.state == Ray.AWAY:
		ray.comes()
	if ray.burns > 6.0:
		dawns = true
	hour = move_toward(hour, 0.0 if dawns else maxf(to, hour), delta * (0.018 if dawns and hour < 0.4 else 0.045 if dawns else 0.03))
	RenderingServer.global_shader_parameter_set("now", (Time.get_ticks_msec() - begins) * 0.001)
	RenderingServer.global_shader_parameter_set("mist", (1.0 - 0.13 * valley.burning()) * (1.0 - 0.85 * smoothstep(2.0, 9.0, valley.lit)))
	# The lighthouse answers the lamp: it burns, its beam comes round, and stays as long as it is night.
	var a := ray.burns * 0.55 + 1.2
	RenderingServer.global_shader_parameter_set("beam", Vector4(cos(a), sin(a), 0, smoothstep(1.0, 5.0, ray.burns) * (0.15 + 0.85 * smoothstep(0.2, 0.6, hour)) * 0.8))
	if ray.state == Ray.COMES and view.quiet > 1.0:
		view.toward = ray.position
		view.toward_share = move_toward(view.toward_share, 0.6, delta * 0.8)
		view.lying = 1.0


## Where the walker goes the grass lies down, and at night it shines there: the ground remembers when.
func treads(delta: float) -> void:
	trod_at += delta
	if trod_at < 0.05:
		return
	trod_at = 0.0
	var time := (Time.get_ticks_msec() - begins) * 0.001
	if walker.position.y < maxf(land.ground(walker.position.x, walker.position.z), -0.5) + 0.5 and walker.speed.length() > 0.5:
		for z in range(-1, 2):
			for x in range(-1, 2):
				var later := 0.0 if x == 0 and z == 0 else 1.6
				var at := Vector2i(posmod(int(floorf(walker.position.x * 2.0)) + x, 128), posmod(int(floorf(walker.position.z * 2.0)) + z, 128))
				trod.set_pixelv(at, Color(maxf(trod.get_pixelv(at).r, time - later), 0, 0))
		trod_shown.update(trod)


func hear(delta: float) -> void:
	if view.begun and not sound.begun:
		sound.start()
	var pace := Vector2(walker.speed.x, walker.speed.z).length()
	var by_sea := clampf(1.0 - (walker.position.y - 1.0) / 6.0, 0.12, 1.0)
	sound.loud("sea", 0.30 * by_sea, delta)
	sound.loud("wind", 0.16 + 0.30 * clampf((pace - 6.0) / 10.0, 0.0, 1.0) + 0.25 * walker.wings, delta, 0.3)
	sound.loud("ground", 0.42, delta, 4.0)
	# Its voice, faint in its sleep, the clearer the nearer.
	var near := clampf(1.0 - walker.position.distance_to(tortoise.nose()) / 42.0, 0.0, 1.0)
	sound.loud("tortoise", (0.10 + 0.16 * clampf(1.0 - walker.position.distance_to(tortoise.nose()) / 95.0, 0.0, 1.0) + 0.45 * near * near) if tortoise.awake < 0.0 else 0.62, delta)
	sound.loud("flowers", 0.0 if tortoise.awake < 9.0 else 0.5, delta, 3.0)
	if walker.steps != heard.steps:
		heard.steps = walker.steps
		sound.once("step_%d" % (randi() % 3), 0.22, randf_range(0.9, 1.15))
	if walker.hops != heard.hops:
		heard.hops = walker.hops
		sound.once("hop", 0.4, randf_range(0.95, 1.1))
	if walker.landed > 0.0:
		sound.once("land", 0.5 * walker.landed)
		walker.landed = 0.0
	heard.wing += delta * walker.wings
	if heard.wing > 0.21:
		heard.wing = 0.0
		sound.once("wing", 0.35, randf_range(0.9, 1.1))
	if tortoise.awake >= 0.0 and not heard.lines:
		heard.lines = true
		sound.once("opens", 0.8, 0.75)
	if tortoise.awake > 3.0 and not heard.rose:
		heard.rose = true
		sound.once("rise", 0.9)
	if tortoise.awake > 8.3 and not heard.called:
		heard.called = true
		sound.once("call", 0.9)
	# The small one calls as it wakes, and answers the great one.
	if (child.awake > 0.5 and heard.child == 0) or (child.awake > 0.0 and tortoise.awake > 11.5 and heard.child == 1):
		heard.child += 1
		sound.once("call", 0.4, 2.6)
	var treads := int(tortoise.gone * 0.48 / PI)
	if treads != heard.treads:
		heard.treads = treads
		sound.once("tread", 0.75 * clampf(1.2 - walker.position.distance_to(tortoise.position) / 60.0, 0.1, 1.0), randf_range(0.9, 1.05))
