# A creature: a skin from its file (demos/creature/README.md), and a walk that follows from how it is built.
class_name Creature
extends MeshInstance3D

const SCALE := 0.75
const SOLE := 48
const Voice := preload("res://voice.gd")

var world: Node3D
var alive := 1.0 # 0 while it is clay under somebody's hands.
var still := false # It is on its way there.
var hide := ShaderMaterial.new()
var place := Vector3.ZERO
var heading := PI
var speed := Vector3.ZERO
var stride := 0.0 # Steps so far.
var gait := 0.0 # How much it walks, 0 to 1.
var turning := 0.0
var goal := -1
var gaze := Vector2.ZERO
var neck := 0.0
var noticed := 0.0 # Seconds since it began to look at who touched it.
var doubts := 0.0 # Seconds for which it hangs back on its way and looks aside.
var calls := Vector3.INF # Where it was asked to come.
var rests := 0.0 # Seconds for which it stays where it came to.
var stuck := 0.0
var watched := 0.0 # Seconds for which it still looks at who touched it.
var blinks := 3.0 # Seconds until it blinks.
var posed := false # Held still for a picture.
var pairs := [] # Of legs, front to back: where along the body, and how deep the feet.
var stands := Vector2(-1.14, -1.14) # The front feet's depth and the hind ones'.
var grounded := stands # Where that is on its way to.
var sight := 1.3 # How high its eyes are over the ground.
var waist := -9.0 # Where its legs, if it has any, end.
var legs := 1.0 # Their length, 1 for the beast's as it began.
var thin := 0.0 # Its character, from its legs: 0 short ones, stout and rough; 1 long ones, light and clear.
var bulk := 1.0 # Its body's size, 1 for the beast's.
var size := SCALE
var heavy := 0.0 # Its head's weight beside its body's, 0 to 1: how far it hangs, and how slowly it follows.
var wide := 0.45 # Half its body's breadth, as it stands.
var nod := Vector2.ZERO # The head on its neck: how far it hangs behind, and how fast it swings.
var awe := 0.0 # How far it has sunk before a larger one.
var shoved := Vector3.ZERO # What others that ran into it gave it of their speed.
var soles := Image.create_empty(8 * SOLE, SOLE, false, Image.FORMAT_L8) # The outline of each foot, pair by pair, left and right.
var reach := PackedFloat32Array() # Half the breadth of each of these pictures.
var feet_at := PackedVector2Array() # And its middle: aside, along the body.
var mouth := AudioStreamPlayer3D.new()
var steps_heard := AudioStreamPlayer3D.new()
var calling: AudioStreamWAV
var answering: AudioStreamWAV
var silent := 0.0
var lamp := OmniLight3D.new() # By night, what shines on its skin lights what is round it.
var shines := 0.0
var partner: Creature # Whom it talks to, and for how many seconds more.
var talks := 0.0
var replies := 0.0 # Seconds until it answers.
var met := 0.0 # Seconds until it greets again.
var follows := 0.0 # Seconds for which it goes along with the one it met.
var does := "" # What it is at by itself: "drinks", "lies" or "shakes",
var doing := 0.0 # for so many seconds more.
var bored := randf_range(5, 14) # Seconds until it finds something to do.
var horns := 0.0 # How far they stand out of its head.
var tail := 0.0 # Its weight and length, 0 to 1.
var ends := Vector2(1, -1.2) # How far it reaches ahead and behind.
var deed := {} # What it does with a stone: {"kind", "stone", "spot", "way" (where the stone goes), "faces", "step", "time"}.
var ram := Vector2.ZERO # Its head, thrown down or up: where it is, and where it is going.
var sweep := Vector2.ZERO # And its tail, to a side.
var marvels := 0.0 # Seconds for which it looks at a stone that somebody threw.
var marvel := {}
var did := false # It has shown once what it does with a stone.
var poses := {"drinks": 0.0, "lies": 0.0, "shakes": 0.0}
var settled := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) # How far each foot goes up or down to the ground.


func _init() -> void:
	hide.shader = load("res://creature.gdshader")
	hide.set_shader_parameter("speckle", load("res://assets/cloud.jpg"))
	hide.set_shader_parameter("scales", load("res://scales.png"))
	material_override = hide
	extra_cull_margin = 1.0
	mouth.unit_size = 7
	mouth.volume_db = -4
	mouth.max_db = -2
	mouth.bus = "Nave"
	add_child(mouth)
	steps_heard.unit_size = 5
	steps_heard.volume_db = -13
	steps_heard.bus = "Nave"
	steps_heard.max_polyphony = 3
	add_child(steps_heard)
	lamp.omni_range = 4.5
	lamp.omni_attenuation = 1.4
	lamp.light_energy = 0
	lamp.light_volumetric_fog_energy = 1.5
	add_child(lamp)


func wear(what: Clay) -> void:
	mesh = what.mesh
	for i in 3:
		hide.set_shader_parameter(["places", "normals", "tints"][i], what.shown[i])
	hide.set_shader_parameter("count", what.points)
	hide.set_shader_parameter("ball", Clay.BALL)
	hide.set_shader_parameter("lid", Vector3(0.62, 0.58, 0.40))
	# Its own colour by night; it lights little beside paint.
	hide.set_shader_parameter("own", Vector3(0.15, 1.0, 0.85))
	lamp.light_color = Color(0.15, 1.0, 0.85)
	shines = 0.45


# How it walks, from the clay as it is now; `answer` is called once that is known.
func learn(what: Clay, answer: Callable) -> void:
	what.read(func(points: PackedVector3Array, colours: PackedByteArray) -> void:
		var eye := points[-1]
		points.resize(points.size() - 2)
		WorkerThreadPool.add_task(func() -> void:
			var low := points[0].y
			for i in range(0, points.size(), 5):
				low = minf(low, points[i].y)
			sight = maxf(0.3, (eye.y - low) * SCALE)
			light_from(colours)
			build_of(points)
			answer.call_deferred()))


# The colour and strength of the lamp in it: the mean of the strong colours on its skin, as creature.gdshader tells them.
func light_from(colours: PackedByteArray) -> void:
	var sum := Vector3.ZERO
	var seen := 0
	for i in range(0, colours.size(), 4 * 97):
		seen += 1
		var at := Vector3(colours[i], colours[i + 1], colours[i + 2])
		var most: float = at[at.max_axis_index()]
		if colours[i + 3] < 128 and most > 5:
			sum += at / most * smoothstep(0.55, 0.66, (most - at[at.min_axis_index()]) / most)
	var most: float = sum[sum.max_axis_index()]
	if 6 * most / seen > shines:
		lamp.light_color = Color(sum.x / most, sum.y / most, sum.z / most)
		shines = minf(1, 6 * most / seen)


# How it is built, which is how it walks: its legs, pair by pair from the front, are what hangs lower at its sides than between them; its
# belly is the lowest of its middle; what is before the legs is its head, what is behind them its tail.
func build_of(points: PackedVector3Array) -> void:
	var low := Vector3.INF
	var top := -Vector3.INF
	for i in range(0, points.size(), 5):
		low = low.min(points[i])
		top = top.max(points[i])
	var sides := PackedFloat32Array() # How low its sides hang, and its middle, slice by slice from the tail.
	var bellies := PackedFloat32Array()
	sides.resize(80)
	bellies.resize(80)
	sides.fill(9)
	bellies.fill(9)
	for i in range(0, points.size(), 5):
		var p := points[i]
		var slice := clampi(int((p.z + 2.5) / 0.0625), 0, 79)
		if absf(p.x) < 0.08:
			bellies[slice] = minf(bellies[slice], p.y)
		else:
			sides[slice] = minf(sides[slice], p.y)
	var found := []
	var last := -9
	for slice in 80:
		if sides[slice] < minf((bellies[slice] + low.y) / 2, low.y + (top.y - low.y) * 0.3) - 0.03:
			if slice - last > 2:
				found.append([slice, slice, 9.0, 0]) # From, to, how deep, and on which sides: 1 left, 2 right.
			found[-1][1] = slice
			found[-1][2] = minf(found[-1][2], sides[slice])
			last = slice
	for i in range(0, points.size(), 5):
		var p := points[i]
		for pair in found:
			var slice := clampi(int((p.z + 2.5) / 0.0625), 0, 79)
			if slice >= pair[0] and slice <= pair[1] and absf(p.x) >= 0.08 and p.y < pair[2] + 0.2:
				pair[3] |= 1 if p.x < 0 else 2
	# On one leg one hops.
	if found.size() == 1 and found[0][3] != 3:
		found.clear()
	found.reverse()
	var feet := PackedVector2Array()
	for pair in found.slice(0, 4):
		feet.append(Vector2((pair[0] + pair[1] + 1) / 2.0 * 0.0625 - 2.5, pair[2]))
	var belly := low.y
	if feet.size():
		belly = 9.0
		for bin in range(int((feet[-1].x + 2.5) / 0.0625), int((feet[0].x + 2.5) / 0.0625) + 1):
			belly = minf(belly, bellies[bin])
	if belly > top.y:
		belly = lerpf(low.y, top.y, 0.45) # Nothing between its legs.
	var hip := belly + minf(0.4, (top.y - belly) * 0.4)
	legs = 1.0
	if feet.size():
		legs = 0.0
		for foot in feet:
			legs += (hip - foot.y) / 1.19 / feet.size()
	pairs = feet
	while feet.size() < 4:
		feet.append(Vector2(0, low.y) if feet.is_empty() else feet[-1])
	var middle := (low.z + top.z) / 2
	var length := (top.z - low.z) / maxf(0.1, top.y - low.y)
	var long := pairs.is_empty() and length > 2
	var front: float = pairs[0].x - 0.1 if pairs.size() else middle + 0.2
	var back: float = pairs[-1].x - 0.2 if pairs.size() else middle - 0.2
	stands = Vector2(feet[0].y, feet[maxi(pairs.size() - 1, 0)].y)
	hide.set_shader_parameter("pairs", pairs.size())
	hide.set_shader_parameter("legs", feet)
	hide.set_shader_parameter("worm", smoothstep(1.6, 2.6, length))
	hide.set_shader_parameter("body", Vector2(hip, belly))
	waist = hip if pairs else -9.0
	hide.set_shader_parameter("head_from", Vector2(front, front + (top.z - front) * 0.6 if long else front + minf(0.45, (top.z - front) * 0.6)))
	hide.set_shader_parameter("tail_from", Vector2(back, minf(low.z, back - 0.3)))
	thin = smoothstep(0.8, 1.4, legs) if pairs else 0.0
	hide.set_shader_parameter("thin", thin)
	weigh(points)
	arm(points)
	ends = Vector2(top.z, low.z) * SCALE
	press(points)
	bulk = clampf(pow((top.x - low.x) * (top.y - belly) * (top.z - low.z) / 11.0, 1.0 / 3), 0.35, 2.2)
	find_voice(points.size())
	print("BUILD %d pairs of legs %s, length %.2f, hips %.2f, belly %.2f, bulk %.2f, thin %.2f, head %.2f, half as broad as %.2f" % [pairs.size(), pairs, legs, hip, belly, bulk, thin, heavy, wide])


# The young of another: the same skin on half the size, so there is nothing to load.
func young_of(old: Creature) -> void:
	mesh = old.mesh
	hide = old.hide.duplicate()
	material_override = hide
	for same in ["pairs", "stands", "waist", "legs", "thin", "heavy", "soles", "reach", "feet_at", "horns", "tail"]:
		set(same, old.get(same))
	size = old.size * 0.5
	sight = old.sight * 0.5
	wide = old.wide * 0.5
	ends = old.ends * 0.5
	bulk = old.bulk * 0.5
	shines = old.shines * 0.5
	lamp.light_color = old.lamp.light_color
	find_voice(7)


# What its build makes of its walk, for who shaped it: at most two things, the plainest first.
func ways() -> String:
	var said := []
	if best_at() == "tosses":
		said.append("Horns: it tosses the stones it finds.")
	elif best_at() == "sweeps":
		said.append("A heavy tail: it sweeps stones out of its way.")
	if pairs.is_empty():
		said.append("No legs: it hops or crawls.")
	if heavy > 0.3:
		said.append("A heavy head: it hangs and holds it back.")
	if bulk > 1.15:
		said.append("Much weight: the ground feels its steps.")
	elif bulk < 0.75:
		said.append("Small: quick, and shy of the large ones.")
	if thin > 0.4:
		said.append("Long legs: it strides.")
	elif pairs and legs < 0.75:
		said.append("Short legs: it paddles.")
	if pairs.size() > 2:
		said.append("%d legs: it ripples along." % (pairs.size() * 2))
	return "\n".join(said.slice(0, 2)) if said else "Evenly built: it trots. Longer legs or a larger head change that."


# Its head's weight and its body's breadth: each slice counts as a tube as wide and as high as the clay is there, the legs left out.
func weigh(points: PackedVector3Array) -> void:
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	from.resize(80)
	to.resize(80)
	from.fill(Vector3.INF)
	to.fill(-Vector3.INF)
	for i in range(0, points.size(), 5):
		var slice := clampi(int((points[i].z + 2.5) / 0.0625), 0, 79)
		if points[i].y > waist - 0.25:
			from[slice] = from[slice].min(points[i])
			to[slice] = to[slice].max(points[i])
	var chest: float = pairs[0].x + 0.12 if pairs else 9.0
	var head := 0.0
	var body := 0.0
	wide = 0.0
	for slice in 80:
		if to[slice].x < from[slice].x:
			continue
		var size := to[slice] - from[slice]
		var z := slice * 0.0625 - 2.5
		if z > chest:
			head += size.x * size.y * (1 + z - chest) # Further out it weighs more on the neck.
		else:
			body += size.x * size.y
			wide = maxf(wide, size.x / 2)
	wide = clampf(wide * SCALE, 0.2, 0.7)
	var rear: float = pairs[-1].x - 0.2 if pairs else -0.6
	var behind := 0.0
	for slice in 80:
		if slice * 0.0625 - 2.5 < rear and to[slice].x > from[slice].x:
			behind += (to[slice].x - from[slice].x) * (to[slice].y - from[slice].y) * (0.5 + rear - slice * 0.0625 + 2.5)
	tail = smoothstep(0.08, 0.4, behind / maxf(body, 0.01))
	heavy = smoothstep(0.17, 0.5, head / maxf(body, 0.01))
	hide.set_shader_parameter("heavy", heavy)


# Its horns: from the point that stands out furthest on each side of its head inwards, as far as what is there stays slender.
func arm(points: PackedVector3Array) -> void:
	var from: float = pairs[0].x + 0.05 if pairs else 0.4
	var head := PackedVector3Array()
	var skull := Vector3.ZERO
	for i in range(0, points.size(), 7):
		if points[i].z > from and points[i].y > waist:
			head.append(points[i])
			skull += points[i]
	horns = 0.0
	if head.is_empty():
		return
	skull /= head.size()
	var short := 9.0
	for side in [-1, 1]:
		var tip := skull
		for p in head:
			if p.x * side > 0.02 and p.y > skull.y and p.distance_to(skull) > tip.distance_to(skull):
				tip = p
		var sums := []
		var rings := []
		for n in 12:
			sums.append(Vector3.ZERO)
			rings.append(PackedVector3Array())
		for p in head:
			var n := int(p.distance_to(tip) / 0.1)
			if n < 12 and p.x * side > 0:
				sums[n] += p
				rings[n].append(p)
		var long := 0
		while long < 12 and rings[long]:
			var middle: Vector3 = sums[long] / rings[long].size()
			var broad := 0.0
			for p: Vector3 in rings[long]:
				broad += p.distance_to(middle) / rings[long].size()
			if broad > 0.15:
				break
			long += 1
		short = minf(short, long * 0.1)
	horns = short if short > 0.25 else 0.0
	print("ARMS horns %.1f, tail %.2f" % [short, tail])


# The sole of each foot, seen from below: what lies within a finger's breadth of its lowest point.
func press(points: PackedVector3Array) -> void:
	soles.fill(Color.BLACK)
	reach = PackedFloat32Array()
	feet_at = PackedVector2Array()
	var near := [] # Each foot's points.
	for foot in pairs.size() * 2:
		near.append(PackedVector3Array())
	for i in range(0, points.size(), 2):
		var p := points[i]
		if p.y < waist - 0.2 and absf(p.x) > 0.08:
			for pair in pairs.size():
				if p.y < pairs[pair].y + 0.35 and absf(p.z - pairs[pair].x) < 0.42:
					near[pair * 2 + int(p.x > 0)].append(p)
	for foot in pairs.size() * 2:
		var on := PackedVector2Array()
		var low := 9.0
		for p: Vector3 in near[foot]:
			low = minf(low, p.y)
		for p: Vector3 in near[foot]:
			if p.y < low + 0.09:
				on.append(Vector2(p.x, p.z))
		var box := Rect2(on[0], Vector2.ZERO) if on else Rect2()
		for p in on:
			box = box.expand(p)
		var half := maxf(0.08, maxf(box.size.x, box.size.y) / 2 * 1.35)
		feet_at.append(box.get_center() if on else Vector2(0.4 * (foot % 2 * 2 - 1), pairs[foot / 2].x))
		reach.append(half)
		for p in on:
			var at := (p - feet_at[foot]) / half * SOLE / 2 + Vector2.ONE * SOLE / 2
			soles.fill_rect(Rect2i(foot * SOLE + int(at.x) - 1, int(at.y) - 1, 3, 3), Color.WHITE)
	# Soft at its edge, which is where the ground slopes.
	soles.resize(8 * SOLE / 2, SOLE / 2, Image.INTERPOLATE_TRILINEAR)
	soles.resize(8 * SOLE, SOLE, Image.INTERPOLATE_CUBIC)


func find_voice(seed: int) -> void:
	world.unheard(func() -> void:
		set_deferred("calling", Voice.call_of(bulk, thin, seed, true))
		set_deferred("answering", Voice.call_of(bulk, thin, seed + 1, false)))


func say(sound: AudioStreamWAV) -> void:
	if silent <= 0 and sound:
		mouth.stream = sound
		mouth.play()
		silent = 2.5


# Two that meet stop and look at each other; one calls, the other answers.
func talk_to(other: Creature, first: bool) -> void:
	partner = other
	talks = 4.5
	calls = Vector3.INF
	if first:
		say(calling)
	else:
		replies = 1.7


func begin(what: String, time: float) -> void:
	does = what
	doing = time
	print("DOES %s %s" % ["young" if world.young == self else "mine", what])


# Left to itself it drinks where there is water, lies down in the sun, and shakes the water off when it gets up.
func idle(delta: float) -> void:
	if does:
		doing -= delta
		if does != "shakes" and (calls.is_finite() or talks > 0 or watched > 0 or speed.length() > 0.3):
			doing = minf(doing, 0)
		if doing <= 0:
			if does == "lies":
				begin("shakes", 1.3)
				world.spray(self)
			else:
				does = ""
				bored = randf_range(7, 16)
	elif speed.length() < 0.15 and not calls.is_finite() and talks <= 0 and watched <= 0 and not deed and not (world.mine == self and world.coming()):
		bored -= delta
		if bored <= 0:
			if (not did or randf() < 0.6) and find_deed():
				bored = randf_range(9, 20)
			elif world.sunny(place) and randf() < 0.6:
				begin("lies", randf_range(9, 16))
			elif place.y < 0.02 and pairs:
				begin("drinks", randf_range(3, 5))
			else:
				begin("shakes", 1.3)
				world.spray(self)
	for what: String in poses:
		poses[what] = lerpf(poses[what], 1.0 if does == what else 0.0, 1 - exp(-delta * (2.2 if what == "lies" else 3.5 if what == "drinks" else 12.0)))
		# The small one sinks before one much larger.
		var awed := 0.35 if what == "lies" and talks > 0 and partner and partner.bulk > bulk * 1.35 else 0.0
		awe = lerpf(awe, awed, 1 - exp(-delta * 3)) if what == "lies" else awe
		hide.set_shader_parameter(what, maxf(poses[what], awe if what == "lies" else 0.0))


# What of it is longest and heaviest is what it uses.
func best_at() -> String:
	return "tosses" if horns > 0.7 * tail else "sweeps" if tail > 0.4 else "noses"


func moves(one: Dictionary) -> bool:
	return one.size <= 0.42 * bulk


# A stone near it that it can move, and does what its body is good for: horns toss it, a heavy tail sweeps it away, else it noses it along.
# ONLY is the stone it has to be, TOWARD whom it goes.
func find_deed(only := {}, toward: Creature = null) -> bool:
	var kind := best_at()
	var turned := atan2(toward.place.x - only.place.x, toward.place.z - only.place.z) if toward else 0.0
	var best := 0.0
	for one: Dictionary in world.stones:
		var to: Vector3 = one.place - place
		to.y = 0
		if only and not is_same(only, one) or not moves(one) or to.length() > (15 if only else 7) or not only and world.creatures.any(func(other: Creature) -> bool: return other.deed and is_same(other.deed.stone, one)):
			continue
		var stand: float = one.size + 0.12 + (maxf(ends.x * 0.9, 0.5 + wide) if kind != "sweeps" else maxf(-ends.y * 0.8, 0.35 + wide))
		for n in 12:
			var way := Vector3(sin(turned + n * TAU / 12), 0, cos(turned + n * TAU / 12))
			for side in [-1, 1] if kind == "sweeps" else [0]:
				# With its tail it stands beside the stone's way, its back to the stone.
				var faces: Vector3 = way if side == 0 else Vector3(-way.z, 0, way.x) * side
				var spot: Vector3 = one.place + (faces * stand if side else -way * stand)
				var free: bool = not world.blocked(spot)
				# What is tossed goes over low rubble.
				for part in [0.8, 1.6] if only else [0.8, 1.6, 2.4, 3.2]:
					free = free and world.height(one.place.x + way.x * part, one.place.z + way.z * part) < one.place.y + (1.0 if kind == "tosses" else 0.4)
				# Across the picture, and not round the stone first.
				var good: float = 2 + (2 * cos(n * TAU / 12) if toward else absf(way.dot(world.camera.basis.x))) - (0.05 if only else 0.25) * to.length() + 0.8 * (one.place - spot).normalized().dot(to.normalized())
				if free and good > best:
					best = good
					deed = {"kind": kind, "stone": one, "spot": Vector3(spot.x, 0, spot.z), "way": way, "faces": atan2(faces.x, faces.z), "side": side, "step": "goes", "time": 0.0}
	if best > 0:
		calls = deed.spot
	return best > 0


# Goes there, turns, draws back, strikes, looks after it.
func act(delta: float, told: bool) -> Vector3:
	var told_else: bool = told or talks > 0 or watched > 0 or calls.is_finite() and calls != deed.spot
	if told_else and deed.step != "strikes":
		deed = {}
		ram.y = 0
		sweep.y = 0
		return Vector3.INF
	deed.time += delta
	var fore := Vector3(sin(heading), 0, cos(heading))
	match deed.step:
		"goes":
			if not calls.is_finite():
				if place.distance_to(Vector3(deed.spot.x, place.y, deed.spot.z)) > 0.6:
					deed = {}
				else:
					next_step("turns")
			return Vector3.INF
		"turns":
			if absf(wrapf(deed.faces - heading, -PI, PI)) < 0.12:
				next_step("aims")
				ram.y = 0.0 if deed.kind == "sweeps" else 0.6
				sweep.y = -0.7 * deed.side
			elif deed.time > 4:
				deed = {}
		"aims":
			if deed.time > (0.5 if deed.kind == "noses" else 0.9):
				next_step("strikes")
				if deed.kind != "sweeps":
					ram.y = -0.4 if deed.kind == "tosses" else 0.5
				sweep.y = 1.1 * deed.side
				deed.hits = 0.16 if deed.kind == "sweeps" else 0.22
		"strikes":
			if deed.hits > 0 and deed.time > deed.hits:
				deed.hits = 0.0
				world.throw(self, deed)
			if deed.time > 0.75:
				next_step("looks")
				ram.y = 0
				sweep.y = 0
				marvel = deed.stone
				marvels = 2.5
			elif deed.kind != "sweeps":
				return fore * (1.6 if deed.kind == "tosses" else 1.0)
		"looks":
			if deed.time > 2.5:
				deed = {}
	return Vector3.ZERO


func next_step(step: String) -> void:
	deed.step = step
	deed.time = 0.0
	if step == "strikes":
		did = true
		print("DEED %s %s %.2f" % ["young" if world.young == self else "mine", deed.kind, Time.get_unix_time_from_system()])


# Up the nave and back, by itself.
func stroll() -> Vector3:
	if calls.is_finite():
		var way := calls - place
		way.y = 0
		if way.length() < 0.25 or stuck > 1.5:
			calls = Vector3.INF
			rests = 25.0
			return Vector3.ZERO
		return way.limit_length(1.4 if deed and world.game else 0.9)
	if rests > 0 or does or deed:
		return Vector3.ZERO
	if place.z < -33:
		goal = 1
	elif place.z > -5:
		goal = -1
	return Vector3(0.7 * sin(place.z * 0.35) - place.x * 0.3, 0, goal).normalized() * 0.75


func walk(delta: float, wish: Vector3, told := false) -> void:
	alive = move_toward(alive, 0.0 if still else 1.0, delta * 2.5)
	hide.set_shader_parameter("alive", smoothstep(0, 1, alive))
	grounded = grounded.lerp(stands, 1 - exp(-delta * 6))
	if deed:
		var own := act(delta, told)
		wish = own if own.is_finite() else wish
	marvels = maxf(0, marvels - delta)
	# Down slowly, up at once.
	ram.x = lerpf(ram.x, ram.y, 1 - exp(-delta * (18.0 if ram.y < 0 else 5.0)))
	sweep.x = lerpf(sweep.x, sweep.y, 1 - exp(-delta * (14.0 if deed and deed.step == "strikes" else 4.0)))
	hide.set_shader_parameter("sweep", sweep.x)
	if ram.y < 0 and not deed:
		ram.y = 0
	# Touched, it turns its head to who did, and round after it if that is behind. The one that is walked looks where the pointer or finger is,
	# the others at it as it passes.
	watched = maxf(0, watched - delta)
	rests = maxf(0, rests - delta)
	doubts = maxf(0, doubts - delta)
	noticed = noticed + delta if watched > 0 else 0.0
	if noticed > 0.5 and noticed - delta <= 0.5:
		say(calling)
	silent -= delta
	idle(delta)
	talks = maxf(0, talks - delta)
	if replies > 0:
		replies -= delta
		if replies <= 0:
			say(answering)
	var other: Creature = world.mine
	var near := other != self and place.distance_to(other.place) < 3.5
	var led: bool = other == self and world.pointed > 0
	var greets: bool = other == self and rests > 0 and not (world.meeting >= 0 and world.meeting < 1.5) # Standing, it looks at us.
	var head := place + Vector3(0, sight, 0)
	var eye: Vector3 = partner.place + Vector3(0, partner.sight, 0) - head if talks > 0 else world.camera.position - head if watched > 0 else marvel.place - head if marvels > 0 else Vector3(cos(heading), -0.1, -sin(heading)) if doubts > 0 else world.seen_at(head) - head if led else world.camera.position - head if greets else other.place - place
	var looks := talks > 0 or marvels > 0 or watched > 0 or doubts > 0 or led or greets or near
	var toward := wrapf(atan2(eye.x, eye.z) - heading, -PI, PI) if looks else 0.0
	gaze = gaze.lerp(Vector2(clampf(toward, -1.25, 1.25), clampf(atan2(eye.y, Vector2(eye.x, eye.z).length()), -0.6, 0.5) if looks else 0.0), 1 - exp(-delta * 5))
	neck = lerpf(neck, gaze.x * 0.75, 1 - exp(-delta * 2))
	if watched > 0 or talks > 0:
		wish = Vector3.ZERO
	elif doubts > 0:
		wish *= 0.1
	# Long legs carry it faster, a heavy head slows it; what weighs much starts and stops slowly.
	var was := speed
	speed = speed.lerp(wish * 1.7 * sqrt(legs) * (1 - 0.3 * heavy), 1 - exp(-delta * 4 / clampf(bulk, 0.6, 1.8)))
	shoved *= exp(-delta * 3)
	# The head on its neck is a weight on a spring: it stays behind when the body starts, swings on when it stops.
	var pull := (speed - was).dot(Vector3(sin(heading), 0, cos(heading))) / maxf(delta, 0.001)
	var firm := lerpf(9.0, 4.2, heavy)
	nod.y += (-firm * firm * nod.x - 0.5 * firm * nod.y + pull * lerpf(0.5, 1.6, heavy)) * minf(delta, 0.03)
	nod.x = clampf(nod.x + nod.y * minf(delta, 0.03), -0.35, 0.35)
	hide.set_shader_parameter("nod", nod.x + ram.x)
	var next := place + (speed + shoved) * delta
	if world.blocked(next) and not world.blocked(place):
		next = Vector3(next.x, 0, place.z) if not world.blocked(Vector3(next.x, 0, place.z)) else Vector3(place.x, 0, next.z) if not world.blocked(Vector3(place.x, 0, next.z)) else place
	var gone := Vector2(next.x - place.x, next.z - place.z).length()
	stuck = stuck + delta if calls.is_finite() and watched == 0 and doubts == 0 and gone < 0.2 * delta else 0.0
	if not world.stepped and gone > 0.005:
		world.stepped = true
		print("STEP %.2f" % Time.get_unix_time_from_system())
	var steps := floorf(stride * 2)
	var last := stride
	stride += gone / (1.04 * size * legs * lerpf(1, 1.35, thin)) + absf(turning) * delta * 0.5
	if floorf(stride * 2) > steps and gait > 0.2 and place.y < 0.05:
		steps_heard.pitch_scale = randf_range(0.8, 1.25) / sqrt(bulk)
		steps_heard.play()
	if not posed:
		gait = lerpf(gait, clampf(gone / maxf(delta, 0.001) / 0.8 + absf(turning) * 0.6, 0, 1), 1 - exp(-delta * 6))
	var to := heading
	if (noticed > 0.8 or talks > 0) and absf(toward) > (0.35 if talks > 0 else 0.9):
		to = heading + toward
	elif deed and deed.step != "goes":
		to = deed.faces
	elif speed.length() > 0.1:
		to = atan2(speed.x, speed.z)
	var by := wrapf(to - heading, -PI, PI) * (1 - exp(-delta * 3))
	heading += by
	turning = lerpf(turning, clampf(by / maxf(delta, 0.001), -1, 1), 1 - exp(-delta * 4))
	place.x = next.x
	place.z = next.z
	var ahead := Vector3(sin(heading), 0, cos(heading)) * 0.6 * size
	var fore: float = world.footing(place.x + ahead.x, place.z + ahead.z)
	var hind: float = world.footing(place.x - ahead.x, place.z - ahead.z)
	var under := (fore + hind) / 2
	place.y = lerpf(place.y, under, 1.0 if posed else 1 - exp(-delta * 9))
	basis = Basis.from_euler(Vector3(-atan2(fore - hind + (grounded.y - grounded.x) * size * alive, 1.2 * size) * 0.8, heading, 0)).scaled(Vector3.ONE * size)
	position = place + Vector3(0, -((grounded.x + grounded.y) / 2 + 0.08) * size, 0)
	for i in pairs.size():
		for side in 2:
			var there := transform * Vector3(0.45 * (side * 2 - 1), pairs[i].y, pairs[i].x)
			settled[i][side] = lerpf(settled[i][side], clampf((world.footing(there.x, there.z) - there.y - 0.03) / size, -0.35, 0.45), 1.0 if posed else 1 - exp(-delta * 10))
	if gait > 0.25 and not posed:
		for foot in pairs.size() * 2:
			var phase := foot % 2 * 0.5 + foot / 2 * (0.5 if pairs.size() > 2 else -0.25)
			if floorf(stride + phase) > floorf(last + phase):
				var fore_of: float = (waist - pairs[foot / 2].y) * sin(lerpf(0.38, 0.36, thin) * gait)
				world.tread(self, foot, transform * Vector3(feet_at[foot].x, pairs[foot / 2].y, feet_at[foot].y + fore_of))
	hide.set_shader_parameter("lifts", settled)
	hide.set_shader_parameter("stride", stride)
	lamp.light_energy = 2.2 * shines * world.night
	lamp.visible = lamp.light_energy > 0
	hide.set_shader_parameter("gait", gait)
	hide.set_shader_parameter("turning", turning)
	hide.set_shader_parameter("gaze", gaze)
	hide.set_shader_parameter("neck", neck)
	blinks -= delta
	if blinks < 0:
		blinks = randf_range(0.3, 6)
	hide.set_shader_parameter("blink", 0.0 if posed else maxf(smoothstep(0.14, 0.05, absf(blinks - 0.14)), smoothstep(0.6, 1.0, poses.lies)))
