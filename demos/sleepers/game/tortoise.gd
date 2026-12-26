extends Node3D
## The first sleeper, a hill with a wood on it. Whoever stays by its head wakes it: it opens an eye, gets up, and the meadow blooms about it.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")
const View := preload("res://view.gd")
const Models := preload("res://models.gd")
const Lights := preload("res://lights.gd")

const SHELL := Vector3(8.6, 6.6, 10.4) # as make.py's
const GREAT := 1.35 # how much greater it is than its model
const CELL := 0.6 # of its shell's heights
const ACROSS := 36
const ALONG := 44
const NEEDS := 16 # lights, until it wakes
const FAST := 4.6 # with somebody on its back
const STANDS := 3.1 # how much higher it is on its legs

var land: Land
var walker: Puffin
var back := PackedFloat32Array() # the shell's heights (measure())
var view: View
var home: Vector3
var warmth := 0.0 # how much of its waking somebody has stayed for
var awake := -1.0 # seconds since it woke, before: -1
var stirs := 100.0 # since it last sighed in its sleep
var peeks := -1.0 # since it looked, asleep, at who comes near
var bloomed := 0.0
var gone := 0.0 # how far it has walked
var going := 0.0 # 1: it walks, 0: it stands
var turned := 0.0
var shell := Node3D.new()
var neck := Node3D.new()
var neck_part: MeshInstance3D
var head := Node3D.new()
var lids: Array[Node3D] = []
var face: Array[MeshInstance3D] = []
var eyes: Array[MeshInstance3D] = []
var legs: Array[MeshInstance3D] = []
var hips: Array[Vector3] = [Vector3(5.7, 0.2, 5.4), Vector3(-5.7, 0.2, 5.4), Vector3(5.6, 0.2, -5.6), Vector3(-5.6, 0.2, -5.6)]
var tail: MeshInstance3D
var parts: Array[MeshInstance3D] = []
var seeds: Array[MeshInstance3D] = []
var before := Transform3D.IDENTITY
var moss: Array[Node3D] = [] # what grew over its face: it falls off as it wakes
var clods: Array[Node3D] = [] # earth and grass that fall from its shell
var birds: Array[Node3D] = []
var plume: Array[MeshInstance3D] = [] # what goes up from its wood as it breathes out, asleep: one sees it from everywhere
var lights: Lights
var kneels := 0.0 # 1: it lies down for who wants on its back
var carries := 0.0 # for how long somebody has stood there
var there_yet := 0 # which of its two ends it is at: 0 the meadow, 1 the high isle
var leg_of := 1 # the next corner of its way
var crossed := false
var home_again := false # it has carried them over and back
var way_on := 1
var lost := 0.0 # for how long somebody has been out at sea, or far off
var settles := false # somebody on its rim is on their way up
var lump := -1 # its head among what one can't walk through


func _init() -> void:
	add_child(shell)
	parts.append(Models.made("tortoise_shell", shell))
	parts[-1].set_instance_shader_parameter("firs", 1.0)
	measure()
	Models.fur(parts[-1], 2600, func(at: Vector3, paint: Color) -> bool:
		return paint.g > paint.r * 1.12 and absf(at.y - SHELL.y * pow(maxf(1.0 - (at.x / SHELL.x) ** 2 - (at.z / SHELL.z) ** 2, 0.0), 0.43)) < 0.7)
	shell.add_child(neck)
	neck.position = Vector3(0, 0.9, 8.2)
	neck_part = Models.made("tortoise_neck", neck)
	add_child(head)
	face.append(Models.made("tortoise_head", head))
	for side: float in [1.0, -1.0]:
		var socket := Node3D.new()
		socket.position = Vector3(1.12 * side, 0.62, 1.86)
		socket.scale = Vector3(-1.2 * side, 1.2, 1.2)
		socket.rotation.y = -0.62 * side
		head.add_child(socket)
		eyes.append(Models.made("tortoise_eye", socket, Vector3.ZERO, 0.5))
		var lid := Node3D.new()
		lid.rotation_order = EULER_ORDER_XZY
		socket.add_child(lid)
		Models.made("tortoise_lid", lid)
		lids.append(lid)
		moss.append(Models.made("moss_lid", socket))
	moss.append(Models.made("moss_nose", head))
	for k in 4:
		var leg := Models.made("tortoise_leg", self)
		leg.scale.x = -signf(hips[k].x)
		legs.append(leg)
	tail = Models.made("tortoise_tail", shell, Vector3(0, 0.4, -10.0))
	for k in 14:
		seeds.append(Models.made("seed", self))
		seeds[k].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 36:
		plume.append(Models.made("seed", self))
		plume[k].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 30:
		clods.append(Models.made("clod", self))
	if Models.meshes.has("gull"):
		for k in 13:
			var bird := Node3D.new()
			add_child(bird)
			Models.made("gull", bird)
			for side: float in [1.0, -1.0]:
				Models.made("wing", bird).scale.x = side
			birds.append(bird)
	for part in find_children("*", "MeshInstance3D", true, false):
		parts.append(part)


func placed(at: Vector3, facing: float) -> void:
	home = at
	position = at
	rotation.y = facing
	turned = facing
	scale = Vector3.ONE * GREAT
	land.walks.append(top)
	lump = land.lumps.size()
	land.lumps.append(Vector3.ZERO)
	pose(0.0)
	before = shell.global_transform


## The shell's own height in each cell, from its corners. What stands far above a smooth shell is a tree.
func measure() -> void:
	back.resize(ACROSS * ALONG)
	back.fill(-99.0)
	for corner: Vector3 in Models.meshes["tortoise_shell"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var round_it := 1.0 - (corner.x / SHELL.x) ** 2 - (corner.z / SHELL.z) ** 2
		if corner.y < SHELL.y * pow(maxf(round_it, 0.0), 0.43) + 1.5:
			var cell := (int(corner.z / CELL + ALONG * 0.5)) * ACROSS + int(corner.x / CELL + ACROSS * 0.5)
			back[cell] = maxf(back[cell], corner.y)
	# No steeper than one climbs, from a low edge round the rim inward.
	var beside: Array[int] = [-1, 1, -ACROSS, ACROSS]
	var bare := back.duplicate()
	for cell in range(ACROSS, ACROSS * (ALONG - 1)):
		if bare[cell] < -90.0:
			for by in beside:
				if bare[cell + by] > -90.0:
					back[cell] = -1.0
	for round in 6:
		for cell in range(ACROSS, ACROSS * (ALONG - 1)):
			for by in beside:
				if back[cell + by] > -90.0:
					back[cell] = minf(back[cell], back[cell + by] + CELL * 2.4)


## The height of its shell at a place, for whoever walks on it.
func top(x: float, z: float) -> float:
	var p := shell.global_transform.affine_inverse() * Vector3(x, shell.global_position.y, z)
	var u := p.x / CELL + ACROSS * 0.5 - 0.5
	var v := p.z / CELL + ALONG * 0.5 - 0.5
	if u < 0.0 or v < 0.0 or u >= ACROSS - 1 or v >= ALONG - 1:
		return -99.0
	var i := int(v) * ACROSS + int(u)
	# Past the edge round the rim.
	if minf(minf(back[i], back[i + 1]), minf(back[i + ACROSS], back[i + ACROSS + 1])) < -90.0:
		return -99.0
	u = fmod(u, 1.0)
	v = fmod(v, 1.0)
	return (shell.global_transform * Vector3(p.x, lerpf(lerpf(back[i], back[i + 1], u), lerpf(back[i + ACROSS], back[i + ACROSS + 1], u), v), p.z)).y


func nose() -> Vector3:
	return head.global_transform * Vector3(0, 0.0, 3.2)


## Whether the walker is on its back.
func ridden() -> bool:
	var back_there := top(walker.position.x, walker.position.z)
	return back_there > -90.0 and walker.position.y < back_there + 4.0 and walker.position.y > back_there - 1.0 and walker.position.y > land.ground(walker.position.x, walker.position.z) + 1.0


## From where one sees its whole face.
func face_place() -> Vector3:
	return global_transform * Vector3(2.0, 0, 21.0)


## Whether it gets up before the eyes of somebody who isn't on its back: for these seconds they stand and look.
func meets() -> bool:
	return awake > 0.0 and awake < 6.0 and not ridden() and walker.position.distance_to(face_place()) < 30.0


## Whoever is before it or beneath it, and not on its back: it stands still for them.
func in_its_way() -> bool:
	var at := global_transform.affine_inverse() * walker.position
	return absf(at.x) < 9.0 and at.z > -11.0 and at.z < 23.0 and not ridden()


## Whether a place is inside its shell or, once it is up, its head or a leg: the camera stays out.
func holds(at: Vector3) -> bool:
	if at.distance_squared_to(global_position) > 900.0:
		return false
	if awake > 3.0 and at.distance_to(head.global_transform * Vector3(0, 0.3, 1.4)) < 2.7 * GREAT:
		return true
	for leg in legs:
		if leg.visible and leg.get_aabb().grow(0.25).has_point(leg.global_transform.affine_inverse() * at):
			return true
	return not ridden() and at.y < top(at.x, at.z) + 0.4 and at.y > shell.global_position.y - 0.6


func _process(delta: float) -> void:
	var there := walker.position.distance_to(nose()) < 14.0 or (walker.standing and top(walker.position.x, walker.position.z) > walker.position.y - 0.3)
	lost = lost + delta if awake < 0.0 and (walker.swims or (walker.position.z < 0.0 and walker.position.distance_to(global_position) > 60.0)) else 0.0
	if awake < 0.0:
		stirs += delta
		# It sighs soon after somebody has come ashore, and every now and then.
		if view.begun and stirs > 38.0:
			stirs = 0.0
		if peeks >= 0.0 or walker.position.distance_to(nose()) < 24.0:
			peeks = maxf(peeks, 0.0) + delta
	if awake < 0.0:
		# Who slides down the hill past its head is there for a second only, but loud.
		var loud := maxf(Vector2(walker.speed.x, walker.speed.z).length() / Puffin.RUN, 1.0)
		# With too few lights its lines only begin to shine, as far as they reach.
		var most := 1.0 if lights.trail.size() >= NEEDS else 0.12 + 0.75 * lights.trail.size() / NEEDS
		if there and warmth < most:
			warmth = minf(warmth + delta * loud / 2.4, most)
		elif not there:
			warmth = maxf(warmth - delta / 12.0, 0.0)
		if there and most == 1.0 and lights.circles == 0.0 and warmth > 0.3:
			lights.circle(head.global_position + Vector3(0, 1.6, 0), 6.0, 3.6)
		if warmth >= 1.0:
			awake = 0.0
			print("AWAKE %d ms" % Time.get_ticks_msec())
	else:
		awake += delta
	var rides := walker.standing and ridden()
	pose(delta)
	# Who stands on it goes with it, also as it breathes: a picture may take a second.
	if rides:
		var own := before.affine_inverse() * walker.position
		walker.position = shell.global_transform * own
		walker.facing += angle_difference(before.basis.get_euler().y, shell.global_transform.basis.get_euler().y)
	# Nobody is under it while it lies, however late a picture was.
	if awake < 0.0 and top(walker.position.x, walker.position.z) > walker.position.y + Puffin.STEP:
		walker.position.y = top(walker.position.x, walker.position.z)
	before = shell.global_transform
	# Who was taken up at its rim, or under its neck, and does nothing walks up beside the birdhouse, to where one sees over it.
	view.drift = Vector3.INF
	if rides and awake > 9.0:
		var stands_at := (before.affine_inverse() * walker.position)
		if stands_at.y < 5.4 or view.leads:
			settles = stands_at.y < 5.4
		var goal := Vector3(1.6, stands_at.y, 4.8)
		settles = settles and stands_at.distance_to(goal) > 0.6
		if settles:
			view.drift = before * (Vector3(4.2 if stands_at.x > 0.0 else -4.2, 0, 7.6) if absf(stands_at.x) < 3.0 and stands_at.z > 7.0 else goal)
	# Its first breath takes whoever woke it before its face.
	if meets():
		var way := (face_place() - walker.position) * Vector3(1, 0, 1)
		walker.position += way.limit_length(delta * 9.0 * smoothstep(0.2, 1.0, awake))
		var look := nose() - walker.position
		walker.facing = lerp_angle(walker.facing, atan2(look.x, look.z), 1.0 - exp(-6.0 * delta))
	# Nobody stands in its legs: they push aside whoever is in the way.
	for leg in legs:
		if not leg.visible or ridden():
			continue
		var around := leg.get_aabb()
		var from := (walker.position - leg.global_transform * around.get_center()) * Vector3(1, 0, 1)
		var wide := around.size
		var close := maxf(wide.x, wide.z) * 0.5 * GREAT + 0.5
		if from.length() < close:
			walker.position += (from.normalized() if from.length() > 0.01 else Vector3.RIGHT) * minf(close - from.length(), delta * 4.0)


func pose(delta: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var breath := sin(now * 0.95)
	var asleep := 1.0 - smoothstep(0.0, 2.0, awake)
	var sigh := sin(PI * clampf(stirs / 6.0, 0.0, 1.0)) ** 2 * asleep
	var up := smoothstep(3.4, 7.6, awake) * (1.0 - smoothstep(0.0, 1.0, kneels))
	var strain := smoothstep(3.0, 3.6, awake) * (1.0 - smoothstep(6.8, 7.8, awake))
	var ends := land.WALKS.size() - 1
	var goes_on := awake > 10.5 and carries > 1.0 and leg_of >= 0 and leg_of <= ends and kneels < 0.02
	going = move_toward(going, 1.0 if goes_on else 0.0, delta * 0.45)
	carries = carries + delta if ridden() and walker.standing else maxf(carries - delta * 2.0, 0.0) if not ridden() else carries
	carries = minf(carries, 1.6)
	var under_it := top(walker.position.x, walker.position.z) > walker.position.y + 1.0
	var at_end := (leg_of > ends or leg_of < 0)
	# It lies down only for who is lower than its rim and near.
	var wanted := awake > 9.5 and not ridden() and walker.position.y < shell.global_position.y - 1.0 + 3.0 * kneels and walker.position.distance_to(global_position) < 42.0
	if wanted and under_it:
		# Its rim pushes aside who stands beneath.
		var out := (walker.position - global_position) * Vector3(1, 0, 1)
		walker.position += (out.normalized() if out.length() > 0.1 else Vector3.BACK) * delta * 9.0
	kneels = move_toward(kneels, 1.0 if wanted and not (under_it and kneels > 0.3) else 0.0, delta * 0.5)
	if at_end and not ridden() and walker.standing:
		# Who comes back to it is carried the other way.
		crossed = true
		home_again = home_again or leg_of < 0
		there_yet = 1 if leg_of > ends else 0
	if at_end and crossed and carries > 1.0:
		leg_of = ends - 1 if there_yet == 1 else 1
		way_on = -1 if there_yet == 1 else 1
		crossed = false
	var go := smoothstep(0.0, 1.0, going)
	if go > 0.0:
		var to_there := Vector2(land.WALKS[clampi(leg_of, 0, ends)]) - Vector2(position.x, position.z)
		var pace := FAST * go
		if to_there.length() < 4.0 and goes_on:
			leg_of += way_on
			print("LEG %d" % leg_of)
		turned = rotate_toward(turned, atan2(to_there.x, to_there.y), delta * 0.42 * go)
		pace *= clampf(1.15 - absf(angle_difference(turned, atan2(to_there.x, to_there.y))), 0.15, 1.0)
		gone += pace * delta
		position += Vector3(sin(turned), 0, cos(turned)) * pace * delta
		rotation.y = turned
	var stride := gone * 0.48
	position.y = lerpf(position.y, land.ground(position.x, position.z), 1.0 if delta == 0.0 else 1.0 - exp(-delta * 1.5))
	shell.position.y = lerpf(-0.55 + 0.34 * breath * asleep + 0.9 * sigh, STANDS, up) + strain * 0.05 * sin(now * 31.0) + go * 0.10 * sin(stride * 2.0)
	shell.scale = Vector3(1.0 + 0.012 * breath, 1.0 + 0.035 * breath * asleep + 0.06 * sigh, 1.0 + 0.012 * breath)
	shell.rotation = Vector3(0.035 * sin(awake * 1.4) * strain * 2.0 + 0.012 * breath, 0, 0.055 * sin(stride) * go + 0.05 * sin(awake * 2.1) * strain)
	# The head lies on the grass; then it is lifted, and looks for who woke it.
	var lies := Vector3(0, 0.25 + 0.07 * breath + 0.12 * sigh, 13.2)
	var lifted := Vector3(1.1 * sin(now * 0.35) * go, STANDS + 2.9 + 0.12 * breath, 14.0)
	var rise := smoothstep(2.2, 4.4, awake) * 0.35 + up * 0.65
	head.position = lies.lerp(lifted, rise)
	var to := global_transform.affine_inverse() * (walker.position + Vector3(0, 0.6, 0)) - head.position
	var side := clampf(atan2(to.x, to.z), -0.75, 0.75) if to.z > -4.0 else 0.0
	var nod := clampf(atan2(-to.y, Vector2(to.x, to.z).length()), -0.3, 0.75)
	var minds := smoothstep(2.4, 4.0, awake) * (1.0 - 0.6 * go)
	head.rotation = Vector3(nod * minds + 0.03 * breath, side * minds, 0.16 * smoothstep(8.0, 9.0, awake) * (1.0 - smoothstep(10.0, 11.0, awake)))
	# The neck from the shell to the head's joint.
	var joint := shell.transform.affine_inverse() * (head.position - head.basis * Vector3(0, 0.05, 0.7))
	var reach := joint - neck.position
	neck.basis = Basis.looking_at(-reach.normalized(), Vector3.UP).scaled_local(Vector3(1, 1, reach.length() / 4.5))
	# One eye first, then it closes again, then both.
	var peek := smoothstep(0.2, 1.0, awake) * (1.0 - smoothstep(1.4, 1.8, awake)) * 0.55
	# Asleep it looks once at who comes near, through a slit.
	var slit := smoothstep(0.0, 0.7, peeks) * (1.0 - smoothstep(2.3, 2.7, peeks)) * 0.4 * asleep
	var wide := smoothstep(2.0, 2.9, awake)
	var blink := smoothstep(0.93, 1.0, sin(now * 0.9)) * wide
	for k in 2:
		var open := clampf(maxf(maxf(peek, slit) if k == 0 else 0.0, wide) - blink, 0.0, 1.0)
		# Lower at their outer ends, which looks kind.
		lids[k].rotation = Vector3(-0.5 * open, 0.0, -open * 2.15)
	for k in 4:
		var phase := stride + (PI if k == 1 or k == 2 else 0.0)
		var hip := shell.transform * hips[k]
		legs[k].position = Vector3(hip.x, hip.y - lerpf(1.0, 0.0, up), hip.z + 1.7 * sin(phase) * go)
		legs[k].rotation.x = -0.34 * sin(phase) * go
		legs[k].position.y += maxf(cos(phase), 0.0) * 0.55 * go
		legs[k].visible = up > 0.01
	tail.rotation = Vector3(0.25 * asleep, 0.25 * sin(now * 1.3) * up, 0)
	# It glows slowly while it sleeps, the more the longer somebody stays.
	var shines := (0.05 + 0.10 * (0.5 + 0.5 * breath)) * asleep + warmth * 0.4 * asleep
	for part in parts:
		part.set_instance_shader_parameter("glow", Vector4(1.0, 0.62, 0.22, shines))
	# Lines of light run over it from its brow: how far says how many lights are still wanting.
	var runs := (1.5 + 24.0 * (warmth if warmth > 0.02 else 0.0)) * asleep + (26.0 if awake >= 0.0 else 0.0) * (0.35 + 0.65 * (1.0 - smoothstep(3.0, 14.0, awake)))
	parts[0].set_instance_shader_parameter("veins", Vector4(0, 2.0, 11.0, runs if warmth > 0.02 or awake >= 0.0 else 0.0))
	# Its brow shines first: that is where they are to go.
	for part in face:
		part.set_instance_shader_parameter("veins", Vector4(0, 1.3, 1.9, (0.9 + 0.35 * sin(now * 1.6) + 4.5 * warmth) * asleep))
	RenderingServer.global_shader_parameter_set("wader", Vector4(global_position.x, 1.0 if land.ground(position.x, position.z) < -0.2 else 0.0, global_position.z, 12.6))
	view.rides = move_toward(view.rides, 1.0 if carries > 0.8 and awake > 9.0 and ridden() else 0.0, delta * 0.6)
	view.rides_way = rotation.y
	view.shake = strain
	sheds()
	view.toward = head.global_position + Vector3(0, 0.5, 0)
	# Who stands before its face goes on looking up at it.
	var watched := awake > 0.0 and in_its_way() and (global_transform.affine_inverse() * walker.position).z > 11.0 and walker.speed.length() < 1.0 and view.quiet > 1.0
	# The view goes to its eye just before that opens, unless a hand turns the view.
	var stirred := awake < 0.0 and warmth > 0.35 and not ridden() and view.quiet > 1.0
	view.lying = 1.0 - smoothstep(1.5, 5.0, awake)
	view.toward_share = move_toward(view.toward_share, 0.5 if view.quiet > 1.0 and (stirred or (awake > 0.0 and awake < 13.0) or watched) else 0.0, delta * 0.7)
	if awake > 6.5:
		bloomed = minf(bloomed + delta * (4.0 + bloomed * 0.35), 130.0)
	var middle := global_position
	RenderingServer.global_shader_parameter_set("bloom", Vector4(home.x if awake > 0.0 else middle.x, 0, home.z if awake > 0.0 else middle.z, bloomed))
	# What it breathes out: seeds of dandelions, over the grass and up.
	var out := fposmod(now * 0.95 - PI / 2.0, TAU) / TAU # 0 as it begins to breathe out
	for k in seeds.size():
		var age := fposmod(out - 0.035 * (k / 2) / 1.0, 1.0)
		var side_of := 1.0 if k % 2 == 0 else -1.0
		var far := 5.5 * (1.0 - exp(-age * 3.0)) + age * 2.0
		seeds[k].position = head.position + head.basis * Vector3((0.27 + 0.32 * far) * side_of * (0.6 + 0.4 * sin(k * 2.4)), -0.05 + 0.9 * age * age + 0.22 * sin(age * 9.0 + k * 1.7), 3.9 + far)
		seeds[k].rotation = Vector3(age * 5.0 + k, age * 3.0, k)
		seeds[k].scale = Vector3.ONE * smoothstep(0.0, 0.06, age) * smoothstep(0.9, 0.5, age) * (0.55 + 0.25 * sin(k * 5.1))
		seeds[k].visible = asleep > 0.5 and seeds[k].scale.x > 0.02
	for k in plume.size():
		var rises := fposmod(now * 0.95 / TAU * 0.5 - PI / 2.0 / TAU * 0.5 - 0.16 * k / plume.size(), 1.0) # two breaths until one is gone
		var spread := 1.2 + 7.0 * rises * rises
		plume[k].position = Vector3(spread * sin(k * 2.4 + rises * 2.5) + 5.0 * rises, 8.0 + 25.0 * (1.0 - exp(-rises * 2.2)), -2.0 + spread * cos(k * 2.4 + rises * 2.5))
		plume[k].rotation = Vector3(rises * 4.0 + k, rises * 3.0, k)
		plume[k].scale = Vector3.ONE * smoothstep(0.0, 0.08, rises) * smoothstep(1.0, 0.55, rises) * (2.6 + 1.2 * sin(k * 5.1))
		plume[k].set_instance_shader_parameter("glow", Vector4(1.0, 0.70, 0.30, 0.9 * (1.0 - rises)))
		plume[k].visible = asleep > 0.5 and plume[k].scale.x > 0.05


## What it loses as it wakes: the boulder's look, the moss from its eyes, earth from its rim, the birds from its wood.
func sheds() -> void:
	var stone := 1.0 if awake < 0.0 else 1.0 - smoothstep(0.4, 3.2, awake)
	for part in head.find_children("*", "MeshInstance3D", true, false):
		if not part in moss:
			part.set_instance_shader_parameter("stone", stone)
	neck_part.set_instance_shader_parameter("stone", stone)
	for k in moss.size():
		# The first eye's falls first.
		var since := awake - [0.15, 1.7, 2.6][k] as float
		moss[k].visible = since < 1.6
		if k == 0 and since < 0.0: # Its brow goes up with the slit.
			moss[k].position = Vector3(0, 0.42, -0.1) * smoothstep(0.0, 0.7, peeks) * (1.0 - smoothstep(2.3, 2.7, peeks))
		if since > 0.0:
			var side: float = [0.6, 0.6, 2.4][k]
			moss[k].position = Vector3(side * since * 1.6, 1.1 * since - 5.5 * since * since, -0.5 * since)
			moss[k].scale = Vector3.ONE * smoothstep(1.3, 0.7, since)
			moss[k].rotation = Vector3(1.2 * since, 0, -2.4 * since)
	for k in clods.size():
		var since := awake - 3.6 - 0.11 * k
		clods[k].visible = since > 0.0 and since < 1.5
		if clods[k].visible:
			var a := k * 2.4
			var out := Vector3(sin(a), 0, cos(a))
			clods[k].position = shell.position + Vector3(out.x * 8.9, 0.4, out.z * 10.7) + out * 1.4 * since + Vector3(0, 0.8 * since - 4.0 * since * since, 0)
			clods[k].rotation = Vector3(since * 3.0, k, since * 2.0)
			clods[k].scale = Vector3.ONE * (0.8 + 0.6 * sin(k * 1.7) ** 2)
	for k in birds.size():
		if awake < 0.0 and k >= birds.size() - 5:
			leads(k)
			continue
		var since := (awake - 3.3 if awake >= 0.0 else stirs - 1.4) - 0.07 * k
		birds[k].visible = since > 0.0 and since < 14.0
		if birds[k].visible:
			var a := k * 1.9
			var way := Vector3(sin(a * 0.35 + 0.5) * 6.0, 2.6 + 0.4 * sin(k * 3.1), 5.0 + 1.5 * cos(a))
			birds[k].position = Vector3(2.6 * sin(a), 9.5 + sin(k * 5.0), -2.5 + 2.5 * cos(a)) + way * since + Vector3(sin(since * 1.3 + k), 0, cos(since * 1.1 + k)) * 1.2
			birds[k].rotation.y = atan2(way.x, way.z)
			var beat := sin(since * (13.0 + 1.5 * sin(k * 2.0))) * 0.75 + 0.15
			for side in 2:
				birds[k].get_child(1 + side).rotation.z = beat if side == 1 else -beat
	var at := head.global_position
	land.lumps[lump] = Vector3(at.x, at.z, 2.0) if awake < 3.0 else Vector3(999, 999, 0)


## Five of its birds circle over its wood while it sleeps. To who has gone far off they come, and fly home before them, again and again.
func leads(k: int) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var a := now * 0.55 + k * TAU / 5.0
	var home_at := global_position + Vector3(9.0 * cos(a), 17.0 + 1.5 * sin(k * 2.0 + now * 0.4), 9.0 * sin(a))
	var way := Vector3(-sin(a), 0, cos(a))
	var at := home_at
	if lost > 2.5:
		var part := fposmod((lost - 2.5) / 9.0, 1.0)
		var near := walker.position + Vector3(1.6 * cos(k * 2.5), 2.6 + 0.5 * sin(k * 3.0), 1.6 * sin(k * 2.5)) + (home_at - walker.position).normalized() * 3.0
		at = near.lerp(home_at, part * part)
		way = home_at - near
	birds[k].visible = true
	birds[k].global_position = at
	birds[k].global_rotation = Vector3(0, atan2(way.x, way.z), 0)
	var beat := sin(now * (9.0 + 1.5 * sin(k * 2.0))) * 0.7 + 0.15
	for side in 2:
		birds[k].get_child(1 + side).rotation.z = beat if side == 1 else -beat
