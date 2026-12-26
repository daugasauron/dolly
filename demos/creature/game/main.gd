# The Creature: clay in a ruined church. One draws it into shape (hand.gd), lets go, and it gets up and walks by how it was built. Then W A S D
# and the mouse with its button held, or a thumb on each side; T holds the day, H shows the numbers. Left alone it strolls.
# The church comes in a pack of its own while the clay is worked, behind a mist that lifts once it stands.
# How richly it is drawn, pace.gd says.
extends Node3D

# The church comes after the first picture, by amy (Dollyfile-creature), and is read by other threads.
const ROOM := "/usr/share/creature/church.pck"
const COMES := "/tmp/church" # Says "here" once it is, or "fails".
const FILES := ["res://abbey/gothic_statue_0.res", "res://abbey/rock_moss_set_01_0.res", "res://abbey/rock_moss_set_01_2.res", "res://abbey/rock_moss_set_01_3.res", "res://abbey/rock_moss_set_01_4.res",
	"res://abbey/fern_02_0.res", "res://abbey/fern_02_1.res", "res://abbey/fern_02_2.res", "res://abbey/shrub_sorrel_01_0.res", "res://abbey/weed_plant_02_0.res", "res://abbey/nettle_plant_0.res"]
const PLANTS := [["fern_02", 1.0, 0.4], ["shrub_sorrel_01", 3.4, 0.06], ["weed_plant_02", 1.3, 0.07], ["nettle_plant", 2.6, 0.13], ["ivy", 1.0, 0.2], ["leaf", 1.0, 0.2], ["moss", 1.0, 0.03]]

var sun := DirectionalLight3D.new()
var camera := Camera3D.new()
var air := Environment.new()
var sky := ShaderMaterial.new()
var skin := ShaderMaterial.new()
var suns: Array[Vector3] = []
var hour := 1.6
var passing := not "still" in OS.get_cmdline_user_args()
var fields: Array[MultiMeshInstance3D] = []
var look := Vector2(0.5, -0.12)
var away := 4.6
var far := 9.0 # What of that the walls leave.
var ground := PackedFloat32Array()
var thumbs := {}
var walked := false
var stepped := false
var clay := Clay.new()
var hand := Hand.new()
var later := [] # What is put in place piece by piece, as much as a picture has time for.
var walls := 0 # Of the church, how many parts have been asked for;
var stands := false # it is all there;
var mist := 1.0 # and what hides it until then.
var shaped_here := false # It was let go before us, and has not passed yet.
var rises := -1.0 # Seconds since it was let go, until it walks.
var creatures: Array[Creature] = []
var mine: Creature # The one the camera follows and the keys walk.
var pressed := Vector2.ZERO
var pointer := Vector2.ZERO
var pointed := 0.0 # Seconds for which the pointer is still looked at.
var meeting := -1.0 # Seconds since a visitor came, while the camera stands still and the creature comes to it; less than 0, the camera follows.
var leaving := 1.0 # From 0 to 1, the camera on its way from where it stood to where it follows.
var young: Creature # Of the one that was shaped last.
var onward := Vector3.INF # Where the one that comes in is going, whomever it meets on the way.
var stood := Vector3.INF # Where the camera stands meanwhile.
var aim := Vector3.ZERO
var doubting := 0.0
var shaken := 0.0 # How much a heavy step shakes the picture.
var splash := Vector3.ZERO # Where the water was touched, and how long ago.
var litter: ShaderMaterial # The fallen leaves', which the rings lift.
var eased := 0.0 # From the near view on the clay to the one that shows where it walks.
var alone := 0.0 # Seconds since the one that came last came.
var fruits := [] # Thrown and not yet eaten: {"thing", "flies" (its speed, until it lies), "lies" (for how long)}.
var fruit := SphereMesh.new()
var stem := CylinderMesh.new()
var leaf := SphereMesh.new()
var splashes := Creature.Voice.step_in_water()
var plunge := AudioStreamPlayer3D.new() # A stone that falls.
var drops := CPUParticles3D.new() # The water off one that shakes itself.
var game := {} # A stone between two of them: {"stone", "from", "to" (whose turn it is), "left" (throws), "waits"}.
var between := Vector3.ZERO # From the one that is walked to the middle between the players.
var hidden := 0.0 # Seconds for which the camera keeps to the one that is walked, since a wall was before it.
var stones := [] # What lies about and can be pushed: {"thing", "place", "speed", "size"}.
var stone := ShaderMaterial.new()
var treads := PackedVector4Array() # The last footprints, for stone.gdshader, and how old each is.
var prints := PackedVector4Array()
var trodden := [0, 0, 0] # Prints so far: of the one that is walked, of its young, of the others.
var numbers := Label.new()
var touched := false # Fingers, says the page.
var night := 0.0 # 0 by day, 1 by night; on its way to `dark`.
var dark := 0.0
var drawn := 0 # When the picture before this one was, in milliseconds.
var fireflies := CPUParticles3D.new()
var chirps := AudioStreamPlayer.new()
var spent := 0.0
var frames := 0
var asked := {}


func _ready() -> void:
	print("BEGIN %.2f" % Time.get_unix_time_from_system())
	for word in OS.get_cmdline_user_args():
		var pair := word.split("=")
		asked[pair[0]] = pair[1] if pair.size() > 1 else "1"
	touched = asked.has("touch")
	get_window().content_scale_factor = clampf(float(asked.get("dots", 1)), 1, 4)
	for way in JSON.parse_string(FileAccess.get_file_as_string("res://abbey/suns.json")):
		suns.append(Vector3(way[0], way[2], -way[1]).normalized())
	ground = FileAccess.get_file_as_bytes("res://abbey/ground.bin").to_float32_array()
	stone.shader = load("res://stone.gdshader")
	build_air()
	build_water()
	AudioServer.add_bus()
	AudioServer.set_bus_name(1, "Nave")
	var nave := AudioEffectReverb.new()
	nave.room_size = 0.85
	nave.damping = 0.35
	nave.wet = 0.3
	AudioServer.add_bus_effect(1, nave)
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -1.5
	AudioServer.add_bus_effect(0, limit)
	var wind := AudioStreamPlayer.new()
	unheard(func() -> void: blow.call_deferred(Creature.Voice.wind()))
	wind.volume_db = -26
	wind.name = "Wind"
	add_child(wind)
	build_creatures()
	add_child(drops)
	plunge.stream = splashes
	plunge.unit_size = 7
	plunge.bus = "Nave"
	add_child(plunge)
	add_child(camera)
	camera.near = 0.08
	camera.far = 400
	camera.current = true
	var paper := CanvasLayer.new()
	add_child(paper)
	numbers.position = Vector2(16, 70)
	numbers.add_theme_color_override("font_color", Color("f2d45c"))
	paper.add_child(numbers)
	hand.world = self
	hand.clay = clay
	hand.touched = touched
	add_child(hand)
	measure(asked.has("numbers"))
	hour = float(asked.get("hour", hour))
	if touched:
		pace.least = 2
		pace.less = 5
		pace.plants = 0.6
	pace.less = int(asked.get("less", pace.less))
	grown_in = pace.plants
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	RenderingServer.directional_shadow_atlas_set_size(2048 if touched else 4096, true)
	all_shaders()
	draw_as(Pace.at(0))
	set_hour()
	var given := FileAccess.get_file_as_string(asked.given).strip_edges() if asked.has("given") and FileAccess.file_exists(asked.given) else ""
	hand.list = Strokes.from_text(given) if given else []
	if hand.list:
		# Somebody's creature: it is made behind the mist and comes in.
		mine.visible = false
		hand.rework(func() -> void: mine.learn(clay, func() -> void:
			mine_waits = not stands
			if stands:
				come_in()))
	else:
		shape()
		hand.rework()
		if given:
			keep("") # No link to go on with.
			hand.say("The link holds no creature that can be read. Here is a plain one: pull it into shape.", 14)
		else:
			hand.say("Pull the creature into shape. Drag beside it to turn it." if not touched else "Pull the creature into shape with a finger. Drag beside it to turn it.")
	if asked.has("still"): # The page's picture until the first one is drawn.
		hand.hide()
	print("READY %.2f" % Time.get_unix_time_from_system())


func come_in() -> void:
	mine.visible = true
	meet(0.0)
	hand.ways.show()
	hand.say("This creature came with the link. SHAPE IT makes it yours." if asked.has("linked") else mine.ways(), 16)


# Sounds are made once everything is seen, and on another thread: the pictures go on.
func unheard(sound: Callable) -> void:
	sounds.append(sound)


var sounds: Array[Callable] = []
var firsts: Array[Node] = [] # all_shaders'
var pace := Pace.new()
var grown_in := 1.0 # The share of the plants that is drawn.
var mine_waits := false # Somebody's creature is made, and comes in once the church stands.


func blow(sound: AudioStream) -> void:
	$Wind.stream = sound
	$Wind.play()


# The church's pack is there: its files are read by other threads, and put in place one after the other.
func open_room() -> void:
	if asked.get("room") != "here" and not ProjectSettings.load_resource_pack(ROOM, false):
		print("The church's pack cannot be read")
		lose()
		return
	stone.set_shader_parameter("speckle", load("res://assets/cloud.jpg"))
	print("ROOM %.2f" % Time.get_unix_time_from_system())
	for kind in ["block", "tile", "moss"]:
		for map in ["colour", "normal", "arm"]:
			bring("res://assets/%s_%s.jpg" % [kind, map], func(what: Texture2D) -> void: stone.set_shader_parameter("%s_%s" % [kind, map], what))
	while ResourceLoader.exists("res://abbey/part_%02d.res" % walls):
		bring("res://abbey/part_%02d.res" % walls, func(what: Mesh) -> void:
			var shown := MeshInstance3D.new()
			shown.mesh = what
			shown.material_override = stone
			add_child(shown))
		walls += 1
	for name in FILES:
		bring(name, func(_what: Resource) -> void: pass)
	later.append_array([build_props, build_stones])
	for kind in PLANTS.size():
		later.append(build_plants.bind(kind))
	later.append(func() -> void:
		stands = true
		for one: Node in firsts:
			one.queue_free()
		hand.show_choice()
		if mine_waits:
			mine_waits = false
			come_in()
		print("STANDS %.2f" % Time.get_unix_time_from_system()))


var lost := false # The church did not come.


func lose() -> void:
	lost = true
	hand.say("The church could not be fetched. Your creature is in this page's address: load the page again.", 1e6)


var brought := []
var idle := 1.0

func bring(name: String, place: Callable) -> void:
	brought.append([name, place, false])


func put_in_place() -> void:
	if asked.has("still"):
		return
	if walls == 0:
		if frames % 10 == 0 and not lost:
			var said := "here" if asked.get("room") == "here" else FileAccess.get_file_as_string(COMES).strip_edges() if FileAccess.file_exists(COMES) else ""
			if said == "here":
				open_room()
			elif said == "fails":
				lose()
		return
	# A new shader stops everything for a moment, which nobody sees who is not at work: never under the hand.
	idle = 0.0 if hand.mode else idle + minf(get_process_delta_time(), 0.1) if hand.shaping else 1.0
	if idle < 0.5:
		return
	var from := Time.get_ticks_msec()
	while brought and Time.get_ticks_msec() - from < 6:
		var one: Array = brought[0]
		if not one[2]:
			# One after the other: all at once they took the processors from the clay.
			ResourceLoader.load_threaded_request(one[0])
			one[2] = true
		if ResourceLoader.load_threaded_get_status(one[0]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		held.append(ResourceLoader.load_threaded_get(one[0]))
		one[1].call(held[-1])
		brought.pop_front()
	while brought.is_empty() and later and Time.get_ticks_msec() - from < 6:
		var one: Callable = later.pop_front()
		one.call()
		return # What it needs of the card shows in the next picture's time.


var held := [] # What was read stays, for whom it is read again.

func build_air() -> void:
	sun.shadow_enabled = true # Now: switched on later, every shader on the card would be made once more.
	sun.light_specular = 0.35 # Its glint on the still water would outshine who stands there.
	sun.light_angular_distance = 0.5
	sun.directional_shadow_max_distance = 60
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.light_volumetric_fog_energy = 2.2
	add_child(sun)
	air.background_mode = Environment.BG_SKY
	sky.shader = load("res://sky.gdshader")
	sky.set_shader_parameter("cloud", load("res://assets/cloud.jpg"))
	air.sky = Sky.new()
	air.sky.radiance_size = Sky.RADIANCE_SIZE_128
	air.sky.sky_material = sky
	air.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	air.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.tonemap_exposure = 1.25
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.volumetric_fog_density = 0.008
	air.volumetric_fog_albedo = Color(0.95, 0.96, 0.92)
	air.volumetric_fog_anisotropy = 0.62
	air.volumetric_fog_length = 56
	air.volumetric_fog_ambient_inject = 0.12
	air.volumetric_fog_sky_affect = 0.35
	air.ssao_radius = 0.7
	air.ssao_intensity = 2.2
	air.ssao_light_affect = 0.25
	air.fog_enabled = true
	air.fog_light_color = Color(0.70, 0.76, 0.80)
	air.fog_sun_scatter = 0.25
	air.fog_sky_affect = 1.0
	air.fog_density = 0.16
	air.glow_intensity = 0.45
	air.glow_bloom = 0.04
	air.glow_hdr_threshold = 1.1
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)


func build_water() -> void:
	var water := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(90, 120)
	water.mesh = sheet
	water.position = Vector3(0, 0, -22)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.shader = load("res://water.gdshader")
	skin.set_shader_parameter("ripple", load("res://assets/ripple.jpg"))
	water.material_override = skin
	add_child(water)


# Every plant of a kind and a stretch of the nave in one draw.
func build_plants(kind: int) -> void:
	if not str(kind) in asked.get("without", ""):
		var forms: Array[Mesh] = []
		match kind:
			4: forms = [sprig(1, 9), sprig(2, 9), sprig(3, 9)]
			5: forms = [sprig(4, 1), sprig(5, 1)]
			6: forms = [tuft(1), tuft(2), tuft(3)]
			_:
				while forms.size() < 3 and ResourceLoader.exists("res://abbey/%s_%d.res" % [PLANTS[kind][0], forms.size()]):
					forms.append(load("res://abbey/%s_%d.res" % [PLANTS[kind][0], forms.size()]))
		var leaf := ShaderMaterial.new()
		leaf.shader = load("res://" + ["leaf", "leaf", "leaf", "leaf", "ivy", "ivy", "ivy"][kind] + ".gdshader")
		if kind < 4:
			var maps: Array = forms[0].get_meta("skin")
			leaf.set_shader_parameter("colour", maps[0])
			leaf.set_shader_parameter("bumps", maps[1])
			leaf.set_shader_parameter("arm", maps[2])
			leaf.set_shader_parameter("tall", PLANTS[kind][2])
		else:
			leaf.set_shader_parameter("kind", kind - 4)
		if kind == 5:
			litter = leaf
		# Few and large ones (beds.gd).
		var beds: Dictionary = FileAccess.open("res://abbey/beds_%d.bin" % kind, FileAccess.READ).get_var()
		for bed: Vector2i in beds:
			later.push_front(plant.bind(kind, bed.y, forms[bed.y], leaf, beds[bed]))


func plant(kind: int, which: int, form: Mesh, leaf: Material, bed: PackedFloat32Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = form
	many.instance_count = bed.size() / 16
	many.buffer = bed
	many.visible_instance_count = int(many.instance_count * grown_in)
	var field := MultiMeshInstance3D.new()
	field.multimesh = many
	field.material_override = leaf
	field.visibility_range_end = [60, 34, 34, 34, 18, 30, 11][kind]
	if kind > 3:
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)
	fields.append(field)
	# Ivy far off, and all ivy's shadow: the same sprigs, a leaf of two triangles.
	if kind == 4:
		var distant := field.duplicate()
		distant.multimesh = MultiMesh.new()
		distant.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		distant.multimesh.use_custom_data = true
		distant.multimesh.instance_count = many.instance_count
		distant.multimesh.buffer = bed
		distant.multimesh.visible_instance_count = many.visible_instance_count
		distant.multimesh.mesh = sprig(which + 1, 9, [Vector2(0, -0.2), Vector2(0.55, 0.1), Vector2(0, 0.95)])
		distant.visibility_range_begin = 18
		distant.visibility_range_end = 60
		add_child(distant)
		fields.append(distant)
		var shade := distant.duplicate()
		shade.visibility_range_begin = 0
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(shade)


# A tuft of moss: thin blades leaning out from a point, seen from close by.
func tuft(seed: int) -> Mesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 14:
		var turn := Basis(Vector3.BACK, dice.randf() * TAU) * Basis(Vector3.RIGHT, dice.randf_range(0.1, 0.9))
		var root := Vector3(dice.randf_range(-0.045, 0.045), dice.randf_range(-0.045, 0.045), 0)
		var tall := dice.randf_range(0.018, 0.045)
		for corner in [Vector3(-0.0035, 0, 0), Vector3(0.0035, 0, 0), Vector3(0, 0, tall)]:
			made.set_normal((turn * Vector3(0, -0.4, 1)).normalized())
			made.set_uv(Vector2(0, corner.z / tall))
			made.add_vertex(root + turn * corner)
	return made.commit()


# A sprig of ivy hanging down a wall: leaves of five points, each folded along its middle, on a stem that is not drawn.
func sprig(seed: int, leaves: int, rim := [Vector2(0, -0.12), Vector2(0.42, -0.3), Vector2(0.36, 0.05), Vector2(0.62, 0.3), Vector2(0.24, 0.4), Vector2(0, 1.0)]) -> Mesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in leaves:
		var at := Vector3(dice.randf_range(-0.14, 0.14), -0.045 * n + 0.18, 0.02 + dice.randf_range(0, 0.05))
		var turn := Basis.from_euler(Vector3(dice.randf_range(-0.9, -0.2), dice.randf_range(-0.7, 0.7), PI + dice.randf_range(-0.9, 0.9)))
		var size := dice.randf_range(0.055, 0.095)
		if leaves == 1:
			at = Vector3(0, 0, 0.004)
			turn = Basis.from_euler(Vector3(dice.randf_range(-0.12, 0.12), dice.randf_range(-0.12, 0.12), 0))
		for side in [-1, 1]:
			for k in range(0, rim.size() - 1):
				for corner in ([Vector2(0, 0.1), rim[k], rim[k + 1]] if side > 0 else [Vector2(0, 0.1), rim[k + 1], rim[k]]):
					made.set_normal((turn * Vector3(side * 0.45, 0, 1)).normalized())
					made.set_uv(Vector2(corner.x * side * 0.8 + 0.5, corner.y))
					made.add_vertex(at + turn * Vector3(corner.x * side, corner.y, -absf(corner.x) * 0.35) * size)
	made.index()
	return made.commit()


# The saint at the choir's step, and stones about him, photographed ones.
func build_props() -> void:
	for prop in [["gothic_statue", 0, Vector3(0, 0.55, -36.5), 0.0, 1.7], ["rock_moss_set_01", 0, Vector3(-1.9, -0.25, -35.6), 0.7, 0.5], ["rock_moss_set_01", 3, Vector3(1.8, -0.2, -36.3), 2.1, 0.55], ["rock_moss_set_01", 4, Vector3(0.3, -0.35, -37.3), 0.2, 0.75], ["rock_moss_set_01", 2, Vector3(2.4, -0.3, -9.5), 1.2, 0.5]]:
		var form: Mesh = load("res://abbey/%s_%d.res" % [prop[0], prop[1]])
		var skin := ShaderMaterial.new()
		skin.shader = load("res://ivy.gdshader")
		skin.set_shader_parameter("kind", 3)
		skin.set_shader_parameter("colour", form.get_meta("skin")[0])
		skin.set_shader_parameter("bumps", form.get_meta("skin")[1])
		skin.set_shader_parameter("arm", form.get_meta("skin")[2])
		var shown := MeshInstance3D.new()
		shown.mesh = form
		shown.material_override = skin
		shown.position = prop[2]
		shown.basis = Basis(Vector3.UP, prop[3]).scaled(Vector3.ONE * prop[4])
		add_child(shown)


# The one that is shaped, and its young, which has its skin.
func build_creatures() -> void:
	clay.wear("res://beast.body")
	young = Creature.new()
	mine = Creature.new()
	for creature: Creature in [mine, young]:
		creature.world = self
		creature.steps_heard.stream = splashes
		creatures.append(creature)
		add_child(creature)
	mine.wear(clay)
	mine.place = Vector3(1, 0, -14) # In the sun, before the west door.
	mine.heading = 2.6
	young.wear(clay)
	young.visible = false


# What follows from how it was built: its young's build, and the prints of its feet.
func grown() -> void:
	young.young_of(mine)
	var sheet := Image.create_empty(8 * Creature.SOLE, creatures.size() * Creature.SOLE, false, Image.FORMAT_L8)
	for n in creatures.size():
		sheet.blit_rect(creatures[n].soles, Rect2i(0, 0, 8 * Creature.SOLE, Creature.SOLE), Vector2i(0, n * Creature.SOLE))
	stone.set_shader_parameter("soles", ImageTexture.create_from_image(sheet))
	stone.set_shader_parameter("rows", float(creatures.size()))


# It stands still and is clay again, where it is.
func shape() -> void:
	mine.still = true
	mine.calls = Vector3.INF
	mine.deed = {}
	mine.does = ""
	game = {}
	rises = -1.0
	meeting = -1.0
	hand.turn_to(true)
	hand.ways.hide()
	hand.words.hide()
	hand.settle()
	look = Vector2(mine.heading + 0.8, -0.12)
	away = 4.3 if get_window().size.y > get_window().size.x else 3.4
	print("SHAPE %.2f" % Time.get_unix_time_from_system())


func orbit(by: Vector2) -> void:
	look.x -= by.x * 0.006
	look.y = clampf(look.y - by.y * 0.005, -1.2, 0.05)


func nearer(by: float) -> void:
	away = clampf(away * by, 2.0, 7.0)


# The hand lets go: it closes its eyes, gathers itself, shakes the clay's dust off, and calls. Then it walks as it was built.
func let_go() -> void:
	if hand.todo or hand.mode:
		return
	if not stands:
		if lost:
			lose()
		else:
			hand.say("The church is still coming out of the mist. WALK lights up once it stands.")
		return
	print("WALK %.2f" % Time.get_unix_time_from_system())
	hand.turn_to(false)
	hand.words.hide()
	mine.learn(clay, func() -> void:
		mine.visible = true
		grown()
		mine.stands = Vector2(minf(mine.stands.x, 9), minf(mine.stands.y, 9))
		mine.still = false
		mine.rests = 1e3
		mine.bored = 100
		mine.did = false
		mine.begin("lies", 1.3)
		rises = 0.0
		hand.ways.show()
		print("RISES %.2f" % Time.get_unix_time_from_system()))


func rise(delta: float) -> void:
	var before := rises
	rises += delta
	if before < 2.9 and rises >= 2.9:
		mine.does = ""
		mine.watched = 1.3
		mine.silent = 0
		mine.say(mine.calling)
		hand.say(mine.ways())
	elif rises >= 4.3:
		rises = -1.0
		mine.rests = 0
		mine.bored = 6
		walked = false
		alone = 4.0
		shaped_here = true
		# It passes before us, from one side to the other, and then we go along.
		meeting = 3.0
		stood = camera.position
		aim = mine.place + Vector3(0, 1.25, 0)
		away = 4.6
		doubting = 0
		var best := -INF
		for n in 24:
			var side := Vector3(camera.basis.x.x, 0, camera.basis.x.z).normalized().rotated(Vector3.UP, n * TAU / 24)
			var good := absf(side.dot(camera.basis.x)) - 0.5 * absf(side.dot(Vector3(sin(mine.heading), 0, cos(mine.heading))) - 0.7)
			for part: float in [1.0, 2.0, 3.0, 4.0]:
				good += (0.2 if sunny(mine.place + side * part) else 0.0) - (3.0 if blocked(mine.place + side * part) else 0.0)
			if good > best:
				best = good
				onward = mine.place + side * 4.0
		if not young.visible:
			young.visible = true
			young.place = mine.place + Vector3(-sin(mine.heading), 0, -cos(mine.heading)) * 5.0
			young.place = young.place if not blocked(young.place) else mine.place + Vector3(1.5, 0, 0)
			young.heading = mine.heading
		print("WALKS %.2f" % Time.get_unix_time_from_system())


# The list as text, for the page to keep in its address.
func keep(text: String) -> void:
	if asked.has("keep"):
		var file := FileAccess.open(asked.keep + ".new", FileAccess.WRITE)
		file.store_string(text if text else "-")
		file.close()
		DirAccess.rename_absolute(asked.keep + ".new", asked.keep)


# A foot came down: its print stays for a while. What is heavy is felt: the water jumps, and so do we if we are near.
func tread(creature: Creature, foot: int, at: Vector3) -> void:
	if treads.is_empty():
		treads.resize(64)
		prints.resize(64)
	# The first two keep their last 24 each, however much the others walk.
	var who := 0 if creature == mine else 1 if creature == young else 2
	var slot: int = who * 24 + trodden[who] % (16 if who == 2 else 24)
	trodden[who] += 1
	treads[slot] = Vector4(at.x, at.z, sin(creature.heading), cos(creature.heading))
	prints[slot] = Vector4(creatures.find(creature) * 8 + foot, 1, creature.reach[foot] * creature.size, 0)
	shaken = maxf(shaken, smoothstep(1.15, 2.0, creature.bulk) * smoothstep(9, 2, camera.position.distance_to(at)))


# The prints fade; the stones roll, slide and lie still; who walks into a stone or into another shoves it as its weight allows.
func shove(delta: float) -> void:
	for i in prints.size():
		prints[i].y = maxf(0, prints[i].y - delta / 40)
	stone.set_shader_parameter("treads", treads)
	stone.set_shader_parameter("pressed", prints)
	shaken *= exp(-delta * 7)
	for creature in creatures:
		var way := Vector3(sin(creature.heading), 0, cos(creature.heading))
		for part: float in [0.5, -0.3]:
			var middle := creature.place + way * part
			for one: Dictionary in stones:
				var off: Vector3 = one.place - middle
				off.y = 0
				var over: float = creature.wide + one.size - off.length()
				if over > 0 and off.length() > 0.01:
					off = off.normalized()
					# Its weight beside the creature's: a small one stems itself against what a big one kicks away.
					var gives := pow(creature.bulk, 3) / (pow(creature.bulk, 3) + pow(one.size / 0.32, 3))
					var hit := maxf(0, (creature.speed - one.speed).dot(off))
					one.speed += off * hit * gives * 1.5
					one.place += off * over * gives
					creature.shoved -= off * hit * (1 - gives) * 0.5
					# Horns lift what they run into.
					if part > 0 and creature.horns and hit > 0.8 and gives > 0.3 and one.up == 0 and not creature.deed:
						creature.ram = Vector2(0.35, -0.6)
						one.up = 6.0 * gives
						one.speed *= 1.3
					if hit > 0.6 and one.place.y < 0.05:
						splash = Vector3(one.place.x, one.place.z, 0.01)
		for other in creatures:
			var off := other.place - creature.place
			off.y = 0
			var over := (creature.wide + other.wide) * 1.15 - off.length()
			if other != creature and over > 0 and off.length() > 0.01:
				var gives := pow(creature.bulk, 3) / (pow(creature.bulk, 3) + pow(other.bulk, 3))
				other.shoved += off.normalized() * (maxf(0, creature.speed.dot(off.normalized())) + over * 4) * gives * minf(1, delta * 12)
	for one: Dictionary in stones:
		for other: Dictionary in stones:
			var off: Vector3 = other.place - one.place
			var over: float = one.size + other.size - off.length()
			if other != one and over > 0:
				off.y = 0
				var gives := pow(one.size, 3) / (pow(one.size, 3) + pow(other.size, 3))
				other.place += off.normalized() * over * gives
				other.speed += off.normalized() * maxf(0, (one.speed - other.speed).dot(off.normalized())) * gives
		if one.up:
			fly(one, delta)
			continue
		var slope := Vector3(footing(one.place.x - 0.3, one.place.z) - footing(one.place.x + 0.3, one.place.z), 0, footing(one.place.x, one.place.z - 0.3) - footing(one.place.x, one.place.z + 0.3))
		if one.speed.length() > 0.05 or slope.length() > 0.35:
			one.speed += slope * 5 * delta
			one.speed *= exp(-delta * 1.6)
			var next: Vector3 = one.place + one.speed * delta
			if height(next.x + signf(one.speed.x) * one.size, next.z) > one.place.y + 0.5:
				one.speed.x *= -0.4
			elif height(next.x, next.z + signf(one.speed.z) * one.size) > one.place.y + 0.5:
				one.speed.z *= -0.4
			else:
				one.place = Vector3(next.x, one.place.y, next.z)
				var axis := Vector3(one.speed.z, 0, -one.speed.x)
				if axis.length() > 0.01:
					one.thing.basis = Basis(axis.normalized(), axis.length() * delta / one.size) * one.thing.basis
		else:
			one.speed = Vector3.ZERO
		one.place.y = lerpf(one.place.y, footing(one.place.x, one.place.z), 1 - exp(-delta * 8))
		one.thing.position = one.place + Vector3(0, one.size * 0.75, 0)


# A stone in the air, until it is on the ground again: heavier than water, so it stays there.
func fly(one: Dictionary, delta: float) -> void:
	one.up -= 9.8 * delta
	var next: Vector3 = one.place + Vector3(one.speed.x, one.up, one.speed.z) * delta
	if height(next.x + signf(one.speed.x) * one.size, next.z + signf(one.speed.z) * one.size) > next.y + 0.5:
		one.speed *= -0.3
		next = Vector3(one.place.x, next.y, one.place.z)
	one.place = next
	one.thing.basis = Basis(Vector3(one.speed.z, 0.3, -one.speed.x).normalized(), (2 + one.speed.length()) * 2 * delta) * one.thing.basis
	var under := footing(next.x, next.z)
	if next.y <= under and one.up < 0:
		var fell: float = -one.up
		one.up = 0.0
		one.place.y = under
		one.speed *= 0.45
		shaken = maxf(shaken, one.size * smoothstep(9, 2, camera.position.distance_to(next)))
		if under < 0.05 and fell > 1.5:
			splash = Vector3(next.x, next.z, 0.01)
			drops.position = Vector3(next.x, 0.1, next.z)
			drops.restart()
		plunge.position = next
		plunge.pitch_scale = clampf(0.16 / one.size, 0.35, 0.9)
		plunge.play()
	one.thing.position = one.place + Vector3(0, one.size * 0.75, 0)


# Who is nearest to a creature and can move this stone too.
func mate(creature: Creature, one: Dictionary) -> Creature:
	var best: Creature = null
	for other in creatures:
		if other != creature and other != young and other.moves(one) and other.place.distance_to(one.place) < 11 and (not best or other.place.distance_to(one.place) < best.place.distance_to(one.place)):
			best = other
	return best


# Whose turn it is looks at the stone until it lies still, then goes and does with it what its body is good for, towards the other.
func play(delta: float) -> void:
	if not game or game.to.deed:
		return
	var who: Creature = game.to
	var one: Dictionary = game.stone
	game.waits += delta
	who.marvel = one
	who.marvels = 0.5
	if game.waits > 25:
		game = {}
	elif one.up == 0 and one.speed.length() < 0.2 and game.waits > 0.6 and who.talks <= 0 and not (who == mine and (coming() or who.calls.is_finite() or walked and who.speed.length() > 0.3)):
		who.does = ""
		who.watched = 0
		who.calls = Vector3.INF
		# A wall behind the stone or before it: then at least somewhere.
		if not (who.find_deed(one, game.from) or who.find_deed(one)):
			game = {}


# What a creature does to its stone: how far it goes is a matter of the two weights. Who is near looks.
func throw(creature: Creature, deed: Dictionary) -> void:
	var one: Dictionary = deed.stone
	var force := clampf(pow(creature.bulk * 0.3 / one.size, 0.7), 0.5, 1.5)
	match deed.kind:
		"tosses":
			one.speed = deed.way * 2.6 * force
			one.up = 4.6 * force
			creature.say(creature.calling)
		"sweeps":
			one.speed = deed.way * 5.5 * force
			one.up = 1.4 * force
			spray(creature)
			drops.position = one.place
		"noses":
			one.speed = deed.way * 2.4 * force
	if not game or creature == mine or game.to == creature:
		var with: Creature = game.from if game and game.to == creature and game.from else mate(creature, one)
		var left: int = game.left - 1 if game and is_same(game.stone, one) else 5
		game = {"stone": one, "from": creature, "to": with, "left": left, "waits": 0.0} if with and left > 0 else {}
		if with:
			# Thrown at somebody it comes down just before them; what is only nosed rolls there.
			var to: Vector3 = with.place - one.place
			to.y = 0
			if to.normalized().dot(deed.way) > 0.8:
				one.up = 0.0 if deed.kind == "noses" else 4.6
				one.speed = deed.way * clampf((to.length() - 1.6) * (1.6 if deed.kind == "noses" else 1.0), 1.5, 6)
			if left <= 0:
				creature.talk_to(with, true)
				with.talk_to(creature, false)
	for other in creatures:
		if other != creature and other.place.distance_to(one.place) < 7 and not other.deed:
			other.marvel = one
			other.marvels = 2.5


func build_stones() -> void:
	for at in [[3, Vector2(1.6, -7.5), 0.3], [3, Vector2(-1.3, -10.5), 0.22], [3, Vector2(0.7, -12.8), 0.44], [3, Vector2(-2.2, -14.6), 0.18], [2, Vector2(1.9, -16), 0.27], [3, Vector2(-0.4, -30.5), 0.36], [3, Vector2(1.5, -32), 0.24]]:
		var form: Mesh = load("res://abbey/rock_moss_set_01_%d.res" % at[0])
		var coat := ShaderMaterial.new()
		coat.shader = load("res://ivy.gdshader")
		coat.set_shader_parameter("kind", 3)
		coat.set_shader_parameter("colour", form.get_meta("skin")[0])
		coat.set_shader_parameter("bumps", form.get_meta("skin")[1])
		coat.set_shader_parameter("arm", form.get_meta("skin")[2])
		var shown := MeshInstance3D.new()
		var box := form.get_aabb()
		# As round as a stone that rolls: each of its sides brought near the same length, about its middle.
		var form_scale: Vector3 = Vector3.ONE * at[2] * 2 / box.size
		form_scale = form_scale.lerp(Vector3.ONE * at[2] * 2 / box.get_longest_axis_size(), 0.3)
		shown.mesh = form
		shown.material_override = coat
		shown.transform = Transform3D(Basis().scaled(form_scale), -box.get_center() * form_scale)
		var thing := Node3D.new()
		thing.add_child(shown)
		add_child(thing)
		stones.append({"thing": thing, "place": Vector3(at[1].x, footing(at[1].x, at[1].y), at[1].y), "speed": Vector3.ZERO, "up": 0.0, "size": at[2]})


func height(x: float, z: float) -> float:
	var cell := Vector2i(int((x + 12) / 0.15), int((z + 47) / 0.15))
	return ground[clampi(cell.y, 0, 329) * 160 + clampi(cell.x, 0, 159)]


# The ground under a foot's breadth, without the walls.
func footing(x: float, z: float) -> float:
	var sum := 0.0
	var count := 0
	for i in range(-1, 2):
		for j in range(-1, 2):
			var h := height(x + i * 0.2, z + j * 0.2)
			if h > -2 and h < 9:
				sum += h
				count += 1
	return sum / count if count else -0.12


# Walls, and rocks higher than it lifts a foot.
func blocked(at: Vector3) -> bool:
	var here := footing(at.x, at.z)
	for turn in 8:
		var side := Vector3(0.62, 0, 0).rotated(Vector3.UP, turn * PI / 4)
		if height(at.x + side.x, at.z + side.z) > here + 0.6:
			return true
	return absf(at.x) > 9 or at.z > 1 or at.z < -42


func draw_as(now: Dictionary) -> void:
	air.volumetric_fog_enabled = now.fog
	skin.set_shader_parameter("steps", now.mirror)
	air.ssao_enabled = now.shade
	air.glow_enabled = now.glow
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if now.scale < 1 else Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = now.scale


# Of each field of plants as many as the pace says, a few more or fewer at a time.
func thin_out(delta: float) -> void:
	if grown_in == pace.plants:
		return
	grown_in = move_toward(grown_in, pace.plants, delta * 0.02)
	for field in fields:
		field.multimesh.visible_instance_count = int(field.multimesh.instance_count * grown_in)


# The card stands still for each shader's program that it does not have yet. So one triangle of all there will be is in the first pictures, too
# small to see, while the page still shows its own (first.gd): the church's, the plants', the fruit's, the night's.
func all_shaders() -> void:
	for file in DirAccess.get_files_at("res://first"):
		file = file.trim_suffix(".remap")
		var kind := file.get_slice("_", 0)
		var look_ := stone
		if kind != "stone":
			look_ = ShaderMaterial.new()
			look_.shader = load("res://%s.gdshader" % kind)
			look_.set_shader_parameter("kind", 3)
		first(load("res://first/" + file), look_, kind == "leaf")
	for form: Mesh in [sprig(1, 9), tuft(1)]:
		var green := ShaderMaterial.new()
		green.shader = load("res://ivy.gdshader")
		first(form, green, true)
	build_fruit()
	build_night()


func first(form: Mesh, look_: Material, many: bool) -> void:
	var one: GeometryInstance3D = MultiMeshInstance3D.new() if many else MeshInstance3D.new()
	if many:
		var field := MultiMesh.new()
		field.transform_format = MultiMesh.TRANSFORM_3D
		field.use_custom_data = true
		field.mesh = form
		field.instance_count = 1
		field.set_instance_transform(0, Transform3D())
		(one as MultiMeshInstance3D).multimesh = field
	else:
		(one as MeshInstance3D).mesh = form
	one.material_override = look_
	one.position.z = -2
	one.scale = Vector3.ONE * 0.0005
	camera.add_child(one)
	firsts.append(one)


func set_hour() -> void:
	var low := int(clampf(hour, 0, 5.999))
	var way := suns[low].slerp(suns[low + 1], hour - low)
	sun.look_at_from_position(way * 10, Vector3.ZERO)
	var high := smoothstep(0.12, 0.75, way.y)
	var colour := Color(1.0, 0.63, 0.34).lerp(Color(1.0, 0.94, 0.84), high)
	var strength := lerpf(2.6, 4.2, high)
	sun.light_color = colour
	sun.light_energy = strength
	var above := Color(0.55, 0.66, 0.86).lerp(Color(0.62, 0.77, 1.0), high) * lerpf(0.6, 1.0, high)
	sky.set_shader_parameter("top", Color(0.16, 0.27, 0.5).lerp(Color(0.13, 0.32, 0.66), high))
	sky.set_shader_parameter("low", Color(0.86, 0.66, 0.5).lerp(Color(0.66, 0.77, 0.88), high))
	sky.set_shader_parameter("bright", lerpf(0.75, 1.05, high))
	var bright := colour.srgb_to_linear() * strength
	# The moon stands where the sun stood, so the light baked for its place holds.
	colour = colour.lerp(Color(0.55, 0.7, 1.0), night)
	strength = lerpf(strength, 0.95, night)
	bright = bright.lerp(colour.srgb_to_linear() * strength, night)
	above = above.lerp(Color(0.07, 0.115, 0.25), night)
	sun.light_color = colour
	sun.light_energy = strength
	air.volumetric_fog_density = lerpf(0.008, 0.011, night)
	air.tonemap_exposure = lerpf(1.25, 2.1, night)
	air.volumetric_fog_sky_affect = lerpf(0.35, 0.05, night)
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("hour", hour)
	RenderingServer.global_shader_parameter_set("sun_light", Vector3(bright.r, bright.g, bright.b))
	RenderingServer.global_shader_parameter_set("sky_light", Vector3(above.r, above.g, above.b))


func _process(delta: float) -> void:
	put_in_place()
	if sounds and shown > 20:
		WorkerThreadPool.add_task(sounds.pop_front())
	var moment := Time.get_ticks_msec()
	if moment - drawn > 100 and drawn > 0:
		print("STOOD %.2f s at %.2f" % [(moment - drawn) / 1000.0, Time.get_unix_time_from_system()])
	drawn = moment
	if mist > 0 and stands:
		mist = maxf(0, mist - delta / 2.5)
		air.fog_density = 0.16 * mist * mist
		air.fog_enabled = mist > 0
		air.fog_sky_affect = mist
	if night != dark:
		night = move_toward(night, dark, delta / 3)
		(fireflies.mesh as SphereMesh).radius = 0.014 * night
		(fireflies.mesh as SphereMesh).height = 0.028 * night
		chirps.volume_db = linear_to_db(0.05 * night)
		set_hour()
	if passing and not hand.shaping:
		hour = fmod(hour + delta * 0.05, 6.0)
		set_hour()
	var own := Time.get_ticks_usec()
	walk(delta)
	own_time += Time.get_ticks_usec() - own
	if frames % 20 == 0 and FileAccess.file_exists("/tmp/page-size"):
		turned()
	shown += 1
	drops.visible = shown < 3 or told # Its shader is made by then, and nobody sees it.
	# The first two pictures have all shaders made, for all and for little.
	if shown == 1:
		draw_as(Pace.at(Pace.GIVEN_UP.size() / 2))
	elif shown == 2:
		draw_as(pace.now())
	# Somebody's creature is not to be seen before it can come in.
	if shown >= 5 and not told and (hand.shaping or stands):
		told = true
		drops.emitting = false
		drops.one_shot = true
		print("SHOWN %.2f" % Time.get_unix_time_from_system())
		if asked.has("shown"):
			FileAccess.open(asked.shown, FileAccess.WRITE)
	frames += 1
	spent += delta
	if stands and not mist:
		thin_out(delta)
		if hand.shaping:
			pace.seen.clear()
		elif not asked.has("less") and pace.picture(delta * 1000):
			draw_as(pace.now())
			print("PACE less %d plants %.1f" % [pace.less, pace.plants])
	if spent >= 1.0:
		numbers.text = report()
		if asked.has("log"):
			print(report())
		frames = 0
		spent = 0
		own_time = 0


var shown := 0
var told := false
var own_time := 0 # Microseconds since the last report.


# The graphics card's time, asked for only while the numbers are shown: in Dolly each frame then waits for the card.
func measure(on: bool) -> void:
	numbers.visible = on
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)


func report() -> String:
	var view := get_viewport().get_viewport_rid()
	return "%d fps  walk %.1f ms  GPU %.2f ms  CPU %.2f ms  %dx%d at %d%%  %.2f M triangles  %d draws  %d MB on the card  less %d, plants %.2f" % [
		Engine.get_frames_per_second(), own_time / 1000.0 / maxi(1, frames),
		RenderingServer.viewport_get_measured_render_time_gpu(view),
		RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu(),
		get_viewport().size.x, get_viewport().size.y, int(get_viewport().scaling_3d_scale * 100),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576, pace.less, grown_in]


# The one walked goes where it is told and the others stroll, as it does when nobody tells it; the camera follows it.
func walk(delta: float) -> void:
	var waders := PackedVector4Array()
	var lamps := PackedVector4Array()
	var colours := PackedColorArray()
	if rises >= 0:
		rise(delta)
	for creature in creatures:
		var wish := creature.stroll() if (creature != mine or not walked or creature.calls.is_finite()) and not creature.still and creature.visible and mine.visible else Vector3.ZERO
		if creature == mine and walked and not mine.still and rises < 0:
			var way := Vector2.ZERO
			for key in [[KEY_A, Vector2.LEFT], [KEY_D, Vector2.RIGHT], [KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN]]:
				if Input.is_physical_key_pressed(key[0]):
					way += key[1]
			for thumb in thumbs.values():
				if thumb.walks:
					way += ((thumb.at - thumb.from) / 90.0).limit_length()
			if way:
				follow()
				mine.calls = Vector3.INF
				wish = (Basis(Vector3.UP, look.x) * Vector3(way.x, 0, way.y)).limit_length()
		creature.walk(delta, wish, creature == mine and walked and wish != Vector3.ZERO and not creature.calls.is_finite())
		if waders.size() < 4:
			waders.append(Vector4(creature.place.x, creature.place.z, clampf(creature.gait, 0, 1) * smoothstep(0.35, 0.0, creature.place.y), 0))
			lamps.append(Vector4(creature.place.x, creature.place.z, creature.shines * night, 0))
			colours.append(creature.lamp.light_color)
	if hand.shaping:
		# While nobody's hand is on it, it is set on the ground again.
		if not hand.mode:
			mine.stands = Vector2.ONE * hand.low
	else:
		play(delta)
		mingle(delta)
	shove(delta)
	feed(delta)
	if splash.z > 0:
		splash.z += delta
		pointed = maxf(pointed, 2 - splash.z)
		waders.resize(mini(waders.size(), 3))
		waders.append(Vector4(splash.x, splash.y, 1.4 * exp(-splash.z * 1.2), 0))
	skin.set_shader_parameter("waders", waders)
	skin.set_shader_parameter("lamps", lamps)
	skin.set_shader_parameter("colours", colours)
	if litter:
		litter.set_shader_parameter("waders", waders)
	if thumbs.is_empty(): # A finger that lies still is still there.
		pointed = maxf(0, pointed - delta)
	if meeting >= 0:
		welcome(delta)
		# Its game may lead it far from where we stand.
		if meeting > 45 and not walked or game and mine in [game.from, game.to] and game.left < 5 and not coming():
			follow()
	elif not walked and not hand.shaping and rises < 0:
		var t := Time.get_ticks_msec() / 1000.0
		look = Vector2(lerp_angle(look.x, mine.heading + 0.55 + 0.8 * sin(t * 0.13), 1 - exp(-delta * 0.5)), -0.12 + 0.12 * sin(t * 0.17))
		away = 4.4 + 1.0 * sin(t * 0.11)
	# In a game both are in the picture, and nobody stands before the other.
	var gap := Vector3.ZERO
	if game and mine in [game.from, game.to]:
		gap = (game.to if game.from == mine else game.from).place - mine.place
	hidden = maxf(0, hidden - delta) if clear(mine.place + Vector3(0, 1, 0), camera.position) else 3.0
	between = between.lerp((gap / 2).limit_length(3) if hidden == 0 else Vector3.ZERO, 1 - exp(-delta * 1.2))
	if gap and meeting < 0 and not walked:
		var across := atan2(gap.z, -gap.x)
		across += PI if cos(across - look.x) < 0 else 0.0
		look.x = lerp_angle(look.x, across, 1 - exp(-delta * 1.5))
	var target := mine.place + between + Vector3(0, lerpf(0.78, 1.0, mine.alive), 0)
	var back := Basis.from_euler(Vector3(look.y, look.x, 0)) * Vector3(0, 0, 1)
	# As far as nothing stands between, and beside it in a space that widens as the view does: at once nearer, slowly away again.
	var free := 1.2
	var aside := Vector3(back.z, 0, -back.x).normalized()
	while free < maxf(away, between.length() * 2 + 2.5 * minf(1, between.length())):
		var broad := 0.25 * free if free > 2.4 else 0.0
		if [-broad, 0.0, broad].any(func(by: float) -> bool: return height(target.x + aside.x * by + back.x * (free + 0.4), target.z + aside.z * by + back.z * (free + 0.4)) >= 9):
			break
		free += 0.15
	far = minf(free, far + delta * 2.5)
	camera.position = target + back * far
	camera.position.y = maxf(camera.position.y, maxf(footing(camera.position.x, camera.position.z), 0.0) + 0.3)
	target.y += 0.25 * mine.alive
	var high := get_window().size.y > get_window().size.x
	camera.fov = lerpf(62 if high else 46, 84 if high else 68, smoothstep(0, 1, eased))
	eased = move_toward(eased, 0.0 if hand.shaping or rises >= 0 else 1.0, delta / 2.5)
	if meeting >= 0:
		if not stood.is_finite():
			stood = camera.position
			aim = target
		camera.position = stood
		aim = aim.lerp(target, 1 - exp(-delta * 2))
		target = aim
	elif leaving < 1:
		leaving = minf(1, leaving + delta / 1.5)
		camera.position = stood.lerp(camera.position, smoothstep(0, 1, leaving))
	camera.look_at(target)
	camera.position.y += 0.035 * shaken * sin(Time.get_ticks_msec() * 0.06)


func turn(by: Vector2) -> void:
	follow()
	walked = true
	look.x -= by.x
	look.y = clampf(look.y - by.y, -1.2, 0.3)


func turned() -> void:
	# The page has another size, a turned phone's (creature-keep size): the engine does not see it by itself.
	var sides := FileAccess.get_file_as_string("/tmp/page-size").split_floats(" ")
	if sides.size() == 2 and get_window().size != Vector2i(int(sides[0]), int(sides[1])):
		get_window().size = Vector2i(int(sides[0]), int(sides[1]))


func turn_dark() -> void:
	build_night()
	dark = 1.0 - dark
	if dark > 0 and not chirps.playing:
		chirps.play()
	hand.buttons.NIGHT.text = "DAY" if dark else "NIGHT"


# Fireflies over the water and the crickets, there from the start and too small to see and hear by day.
func build_night() -> void:
	if fireflies.mesh:
		return
	var one := SphereMesh.new()
	one.radius = 0.00001
	one.height = 0.00002
	one.radial_segments = 6
	one.rings = 3
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = Color(2.6, 1.35, 0.12)
	one.material = light
	fireflies.mesh = one
	fireflies.amount = 130
	fireflies.lifetime = 7
	fireflies.preprocess = 7
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(6, 0.9, 13)
	fireflies.position = Vector3(0, 1.3, -8)
	fireflies.gravity = Vector3.ZERO
	fireflies.spread = 180
	fireflies.initial_velocity_min = 0.08
	fireflies.initial_velocity_max = 0.3
	fireflies.tangential_accel_min = -0.12
	fireflies.tangential_accel_max = 0.12
	# Each lights up a few times.
	var glows := Curve.new()
	for at in [[0.0, 0.0], [0.12, 1.0], [0.3, 0.1], [0.45, 1.0], [0.62, 0.05], [0.8, 0.9], [1.0, 0.0]]:
		glows.add_point(Vector2(at[0], at[1]))
	fireflies.scale_amount_curve = glows
	add_child(fireflies)
	unheard(func() -> void: chirps.set_deferred("stream", Creature.Voice.crickets()))
	chirps.volume_db = -80
	chirps.bus = "Nave"
	add_child(chirps)


# Someone comes in: the creature stands far off with its back to them, notices, and comes through the water. One just made comes at once.
func meet(since: float) -> void:
	meeting = since
	alone = 0.0
	grown()
	young.visible = true
	mine.still = false
	mine.alive = 1.0
	mine.place = Vector3(-2.2, 0, -11.5)
	mine.heading = 3.3
	# Its young waits on its way, and has not seen it for a while.
	young.place = Vector3(-0.3, 0, -8.7)
	young.heading = 0.4
	# It has been about already: its steps come from the right over the silt to where it stands.
	for step in 11:
		var part := step / 11.0
		var on := Vector3(1.5, 0, -5.3).bezier_interpolate(Vector3(0.3, 0, -5.0), Vector3(-1.1, 0, -6.4), young.place, part)
		var to := Vector3(1.5, 0, -5.3).bezier_interpolate(Vector3(0.3, 0, -5.0), Vector3(-1.1, 0, -6.4), young.place, part + 0.02) - on
		var turned_by := Basis(Vector3.UP, atan2(to.x, to.z))
		for foot in young.feet_at.size():
			if (foot / 2 + foot + step) % 2 == 0:
				young.heading = atan2(to.x, to.z)
				tread(young, foot, on + turned_by * Vector3(young.feet_at[foot].x, 0, young.feet_at[foot].y) * young.size)
	young.heading = 0.4
	young.calls = Vector3.INF
	young.rests = 1e3
	young.talks = 0
	young.met = 0
	young.follows = 0
	young.does = ""
	young.bored = 100
	onward = Vector3.INF
	mine.calls = Vector3.INF
	mine.rests = 1e3
	mine.bored = 3 # Once it was greeted it finds a stone.
	mine.did = false
	mine.deed = {}
	look = Vector2(0.12, -0.3)
	away = 8
	stood = Vector3.INF


# The place of the Nth of the others about the one that is walked, as the camera sees it: at its sides, then behind it.
func beside(n: int) -> Vector3:
	var right := Vector3(camera.basis.x.x, 0, camera.basis.x.z).normalized()
	var behind := Vector3(-camera.basis.z.x, 0, -camera.basis.z.z).normalized()
	var way: float = [0.05, PI - 0.05, 0.9, PI - 0.9][n % 4]
	var far := 2.7 + 1.3 * (n / 2)
	var there := mine.place + (right * cos(way) + behind * sin(way)) * far
	return mine.place + (behind * sin(way) - right * cos(way)) * far if blocked(there) else there


# The others come to see who is new, one after the other; each talks with it, and goes along for a while.
func mingle(delta: float) -> void:
	alone += delta
	var others := creatures.filter(func(creature: Creature) -> bool: return creature != mine)
	for n in others.size():
		var other: Creature = others[n]
		other.met -= delta
		if other.deed or game and game.to == other:
			continue
		var spot := beside(n)
		if other.follows > 0 and other.talks <= 0:
			other.follows -= delta
			other.rests = 1.0
			if other.place.distance_to(spot) > 1.6:
				other.calls = spot
		elif other.met <= 0 and (other == young and mine.calls.is_finite() and other.place.distance_to(mine.place) < 2.2 or alone > (12 if other == young else 14 + n * 6)) and mine.talks <= 0 and not mine.deed:
			if other.place.distance_to(spot) < 0.7 or other.place.distance_to(mine.place) < 2.4:
				other.met = 75.0
				other.follows = 1e9 if other == young else 45.0
				other.talk_to(mine, true)
				mine.talk_to(other, false)
				print("MET %.2f" % Time.get_unix_time_from_system())
			else:
				other.calls = spot


# It looks round, turns, comes, and hangs back once on its way.
func welcome(delta: float) -> void:
	var before := meeting
	meeting += delta
	var here := Vector3(stood.x, 0, stood.z)
	var way := here - mine.place
	way.y = 0
	if not stood.is_finite():
		meeting = before
	elif before < 1.5 and meeting >= 1.5:
		mine.watched = 1.2
		onward = Vector3(0.9, 0, -6.4) # Over the silt before us, which keeps its steps.
		doubting = way.length() * 0.6
	# What it finds first is a stone, so that one sees what its shape is good for.
	elif before < 2.8 and meeting >= 2.8 and mine.find_deed():
		doubting = 0
	elif onward.is_finite() and mine.place.distance_to(onward) <= 0.8 or shaped_here and meeting > 12:
		onward = Vector3.INF
		if shaped_here:
			shaped_here = false
			follow()
	elif coming() and not mine.deed and not mine.calls.is_finite() and mine.talks <= 0 and mine.watched <= 0:
		mine.calls = onward
	elif mine.calls.is_finite() and doubting > way.length():
		doubting = 0
		mine.doubts = 1.6


func coming() -> bool:
	return meeting >= 0 and meeting < 30 and onward.is_finite() and mine.place.distance_to(onward) > 0.8


# Whether no wall is between two places.
func clear(from: Vector3, to: Vector3) -> bool:
	for n in range(1, 20):
		var at := from.lerp(to, n / 20.0)
		if height(at.x, at.z) > at.y:
			return false
	return true


# Whether the sun reaches this place, over the walls as the ground's map knows them.
func sunny(at: Vector3) -> bool:
	var way := sun.basis.z
	if way.y < 0.05:
		return false
	var from := at + Vector3(0, 0.6, 0)
	while from.y < 9:
		from += way * 0.3
		if height(from.x, from.z) > from.y:
			return false
	return true


func build_fruit() -> void:
	if fruit.material:
		return
	fruit.radius = 0.2
	fruit.height = 0.37
	var peel := StandardMaterial3D.new()
	peel.albedo_color = Color(0.95, 0.03, 0.42) # Nothing else in the ruin is pink.
	peel.roughness = 0.35
	peel.emission_enabled = true
	peel.emission = Color(0.42, 0.005, 0.16)
	fruit.material = peel
	var green := StandardMaterial3D.new()
	green.emission_enabled = true # The peel's shader, so there is one to compile.
	green.albedo_color = Color(0.25, 0.5, 0.08)
	stem.top_radius = 0.012
	stem.bottom_radius = 0.018
	stem.height = 0.12
	stem.material = green
	leaf.radius = 0.09
	leaf.height = 0.03
	leaf.material = green
	# One too small to see from the start: a thrown one then finds its shaders ready.
	var first := a_fruit()
	first.position.z = -2
	first.scale = Vector3.ONE * 0.0005
	camera.add_child(first)
	var drop := SphereMesh.new()
	drop.radius = 0.024
	drop.height = 0.048
	drop.radial_segments = 6
	drop.rings = 3
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.75, 0.85, 0.9)
	water.roughness = 0.1
	water.emission_enabled = true # The peel's shader again.
	drop.material = water
	drops.mesh = drop
	drops.amount = 140
	drops.lifetime = 0.9
	drops.explosiveness = 0.35
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.45
	drops.direction = Vector3.UP
	drops.spread = 85
	drops.initial_velocity_min = 1.5
	drops.initial_velocity_max = 3.6
	drops.position = Vector3(0, 0.6, -14)
	drops.emitting = true # Behind the page's cover, which has its shader made.


func spray(creature: Creature) -> void:
	drops.one_shot = true
	drops.position = creature.place + Vector3(0, creature.sight * 0.7, 0)
	drops.restart()


func a_fruit() -> MeshInstance3D:
	var thing := MeshInstance3D.new()
	thing.mesh = fruit
	for part in [[stem, Vector3(0, 0.22, 0), Vector3(0, 0, 0.25)], [leaf, Vector3(0.09, 0.25, 0), Vector3(0, 0, 0.5)]]:
		var green := MeshInstance3D.new()
		green.mesh = part[0]
		green.position = part[1]
		green.rotation = part[2]
		thing.add_child(green)
	return thing


# A fruit, from us into the middle of what we see, some way from everyone.
func throw_fruit() -> void:
	build_fruit()
	var seen := get_viewport().get_visible_rect().size
	var to := mine.place
	var best := -INF
	for trial in 60:
		var at := seen * Vector2(randf_range(0.25, 0.75), randf_range(0.5, 0.8))
		var from := camera.project_ray_origin(at)
		var way := camera.project_ray_normal(at)
		if way.y > -0.02:
			continue
		var there := from - way * from.y / way.y
		if blocked(there) or footing(there.x, there.z) > 0.25:
			continue
		var near := INF
		for creature in creatures:
			near = minf(near, creature.place.distance_to(there))
		# Two and a half metres from the nearest is far enough; then rather near us.
		var good := minf(near, 2.5) * 3 - there.distance_to(camera.position) * 0.5
		if good > best:
			best = good
			to = there
	to.y = maxf(footing(to.x, to.z), 0.0) + 0.1
	var thing := a_fruit()
	thing.position = camera.position + camera.basis * Vector3(0.5, -0.3, -1.0)
	add_child(thing)
	var time := 1.3
	fruits.append({"thing": thing, "to": to, "flies": (to - thing.position) / time + Vector3(0, 4.9 * time, 0), "lies": -time})
	print("FRUIT %.2f" % Time.get_unix_time_from_system())


# It falls, floats, and is the first one's that gets there; the others come and look.
func feed(delta: float) -> void:
	for one: Dictionary in fruits.duplicate():
		var thing: MeshInstance3D = one.thing
		var before: float = one.lies
		one.lies += delta
		if one.lies < 0:
			thing.position += one.flies * delta
			one.flies.y -= 9.8 * delta
			thing.rotate_x(delta * 7)
			continue
		if before < 0:
			thing.position = one.to
			thing.rotation = Vector3(0.15, randf_range(0, TAU), 0)
			splash = Vector3(one.to.x, one.to.z, 0.01)
			for creature in creatures:
				creature.calls = one.to
				creature.watched = 0
				creature.talks = 0
				creature.met = maxf(creature.met, 15)
				creature.doubts = randf_range(0, 0.7)
				creature.bored = maxf(creature.bored, 6)
				walked = true
		thing.position.y = one.to.y + 0.015 * sin(one.lies * 2.5)
		for creature in creatures:
			if creature.talks <= 0 and Vector2(creature.place.x - one.to.x, creature.place.z - one.to.z).length() < 1.05:
				creature.calls = Vector3.INF
				creature.begin("drinks", 1.8)
				creature.say(creature.answering)
				one.eater = creature
				print("EATEN")
				break
		if one.has("eater") or one.lies > 40:
			fruits.erase(one)
			create_tween().tween_property(thing, "scale", Vector3.ONE * 0.01, 0.9).finished.connect(thing.queue_free)
			# Too late: they stop where they are and look at the one that has it.
			for creature in creatures:
				if one.has("eater") and creature != one.eater and creature.calls == one.to:
					creature.calls = Vector3.INF
					creature.partner = one.eater
					creature.talks = 2.5
					creature.rests = 8


# The camera follows again, from where it stood.
func follow() -> void:
	if meeting < 0:
		return
	meeting = -1.0
	leaving = 0.0
	stood = camera.position
	var back := camera.position - mine.place - Vector3(0, 1.0, 0)
	away = clampf(back.length(), 3.5, 9.0)
	look = Vector2(atan2(back.x, back.z), clampf(-asin(back.y / back.length()), -1.2, 0.3))
	mine.rests = 0


# What it looks at: the touched water for a while, else where the pointer is, a little nearer to us than the creature.
func seen_at(head: Vector3) -> Vector3:
	if splash.z < 2 and splash.z > 0:
		return Vector3(splash.x, 0, splash.y)
	return camera.project_position(pointer, maxf(0.5, camera.position.distance_to(head) - 1.2))


# A tap or a click on a creature: it looks round, and is the one that walks from now on. On the ground: it comes there.
func touch(at: Vector2) -> void:
	var from := camera.project_ray_origin(at)
	var way := camera.project_ray_normal(at)
	for one: Dictionary in stones:
		var middle: Vector3 = one.thing.position
		if mine.moves(one) and Geometry3D.get_closest_point_to_segment_uncapped(middle, from, from + way).distance_to(middle) < one.size + 0.15:
			game = {"stone": one, "from": mate(mine, one), "to": mine, "left": 6, "waits": 0.0}
			onward = Vector3.INF
			mine.calls = Vector3.INF
			mine.doubts = 0
			mine.talks = 0
			follow()
			walked = true
			for creature in creatures:
				if creature == mine or creature.deed and is_same(creature.deed.stone, one):
					creature.deed = {}
			return
	for creature in creatures:
		var body := creature.place + Vector3(0, 0.9, 0)
		if Geometry3D.get_closest_point_to_segment_uncapped(body, from, from + way).distance_to(body) < 1.0:
			creature.watched = 5.0
			mine = creature
			return
	if way.y < -0.02:
		var there := from - way * from.y / way.y
		mine.calls = there
		mine.watched = 0
		mine.doubts = 0
		splash = Vector3(there.x, there.z, 0.01)
		walked = true


func _unhandled_input(event: InputEvent) -> void:
	if hand.shaping:
		if mine.alive == 0:
			hand.input(event)
		return
	if rises >= 0 or not mine.visible:
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		pointer = event.position
		pointed = 0.4 if event is InputEventScreenTouch and not event.pressed else 4.0
	if event is InputEventScreenTouch or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed = event.position
		elif event.position.distance_to(pressed) < 12:
			touch(event.position)
	if event is InputEventScreenTouch:
		if event.pressed:
			thumbs[event.index] = {"walks": event.position.x < get_viewport().get_visible_rect().size.x / 2, "from": event.position, "at": event.position}
		else:
			thumbs.erase(event.index)
	elif event is InputEventScreenDrag and thumbs.has(event.index):
		thumbs[event.index].at = event.position
		walked = true
		if not thumbs[event.index].walks:
			turn(event.relative * 0.005)
	elif event is InputEventMouseMotion and thumbs.is_empty() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn(event.relative * 0.003)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		follow()
		away = clampf(away * pow(0.94 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.06, maxf(1, event.factor)), 2.0, 12.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		walked = walked or event.physical_keycode in [KEY_W, KEY_A, KEY_S, KEY_D]
		if event.keycode == KEY_T:
			passing = not passing
		elif event.keycode == KEY_H:
			measure(not numbers.visible)
