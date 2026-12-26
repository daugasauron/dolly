extends Node3D
## The walker: runs, hops, spreads its wings when it falls, and slides on its belly where it is steep.

const Land := preload("res://land.gd")
const Models := preload("res://models.gd")

const RUN := 5.0
const HOP := 7.6
const FALL := 19.0
const STEP := 0.8 # as high as it steps up
const SWIM := 4.2
const AFLOAT := -0.42 # where its feet are when it swims

var land: Land
var speed := Vector3.ZERO
var facing := PI
var standing := true
var sliding := 0.0
var swims := false
var wings := 0.0 # how far they are spread
var gait := 0.0
var squash := 0.0
var squash_speed := 0.0
var idle := 0.0
var held := false # the hop's key or finger
var away := 0.0 # since it last stood
var steps := 0 # counted, for the sounds
var hops := 0
var landed := 0.0

var tilt := Node3D.new() # all of it, about its feet
var hips := Node3D.new()
var neck := Node3D.new()
var body: MeshInstance3D
var head: MeshInstance3D
var wing: Array[MeshInstance3D] = []
var foot: Array[MeshInstance3D] = []
var ends: Array[Node3D] = []
var looks := 0.0
var tail_way := Vector2.ZERO


func _init() -> void:
	add_child(tilt)
	hips.position.y = 0.2
	tilt.add_child(hips)
	body = Models.made("puffin_body", hips)
	neck.position = Vector3(0, 0.56, -0.02)
	hips.add_child(neck)
	head = Models.made("puffin_head", neck)
	for side: float in [1.0, -1.0]:
		var arm := Models.made("puffin_wing", hips, Vector3(0.225 * side, 0.4, 0.0))
		arm.scale.x = -side
		wing.append(arm)
		foot.append(Models.made("puffin_foot", tilt, Vector3(0.115 * side, 0.2, 0.0)))
	var from: Node3D = hips
	for k in 3:
		var end := Node3D.new()
		end.position = Vector3(-0.12, 0.49, -0.13) if k == 0 else Vector3(0, 0, -0.125)
		from.add_child(end)
		Models.made("puffin_scarf", end)
		ends.append(end)
		from = end


## `wish` is where to, flat, no longer than 1.
func walk(wish: Vector3, hop: bool, delta: float) -> void:
	var flat := Vector3(speed.x, 0, speed.z)
	swims = standing and land.under(position.x, position.z, position.y + STEP) < AFLOAT
	var slope := Vector3.UP if swims else land.normal(position.x, position.z, position.y + STEP)
	var down := Vector3(slope.x, 0, slope.z)
	# On a steep slope, going down it, it lies down and slides.
	var steep := down.length()
	var wants := standing and not swims and steep > 0.27 and wish.length() > 0.3 and wish.dot(down) > 0.1 * steep and flat.length() > 3.0
	sliding = move_toward(sliding, 1.0 if wants or (sliding > 0.5 and standing and not swims and flat.length() > RUN * 0.9 and not hop) else 0.0, delta * 5.0)
	if swims:
		# Far out the sea carries it back, faster than it swims.
		var out := Vector3((position.x + 6.0) / 56.0, 0, (position.z + 42.0) / 63.0)
		var by_isle := Vector3(position.x - Land.VALLEY.x, 0, position.z - Land.VALLEY.y) / 38.0
		out = by_isle if by_isle.length() < out.length() else out
		flat = flat.lerp(wish * SWIM - out.normalized() * 6.0 * smoothstep(1.35, 1.6, out.length()), 1.0 - exp(-3.0 * delta))
	elif sliding > 0.5:
		flat += down * 27.0 * delta + wish * 9.0 * delta
		flat *= exp(-0.55 * delta)
		flat = flat.limit_length(17.0)
	else:
		var top := RUN if standing else RUN * 1.25
		var sharp := (19.0 if wish.length() > 0.1 else 10.0) if standing else 3.2
		flat = flat.lerp(wish * top, 1.0 - exp(-sharp * delta))
	speed.x = flat.x
	speed.z = flat.z
	if hop and (standing or away < 0.12) and speed.y < 2.0:
		speed.y = HOP
		standing = false
		away = 1.0
		hops += 1
		squash_speed = 5.0
	speed.y -= FALL * delta * (0.62 if held and speed.y > 0.0 else 1.0)
	wings = move_toward(wings, 1.0 if not standing and (speed.y < 1.5) else 0.0, delta * 6.0)
	if speed.y < 0.0:
		speed.y = maxf(speed.y, lerpf(-22.0, -2.1, wings))
	var to := position + speed * delta
	# It goes round what stands in its way, and along what is too high.
	for lump in land.lumps:
		var out := Vector2(to.x - lump.x, to.z - lump.y)
		if out.length() < lump.z + 0.25 and out.length() > 0.001:
			out = out.normalized() * (lump.z + 0.25)
			to.x = lump.x + out.x
			to.z = lump.y + out.y
	for walk_on in land.walks:
		if walk_on.call(to.x, to.z) > position.y + STEP and walk_on.call(position.x, position.z) <= position.y + STEP:
			if walk_on.call(position.x, to.z) <= position.y + STEP:
				to.x = position.x
			elif walk_on.call(to.x, position.z) <= position.y + STEP:
				to.z = position.z
			else:
				to.x = position.x
				to.z = position.z
	# No cliff is climbed.
	var ahead := Vector3(to.x - position.x, 0, to.z - position.z)
	if ahead.length() > 0.001:
		var further := position + ahead.normalized() * 0.5
		var here := maxf(land.ground(position.x, position.z), position.y)
		if land.ground(further.x, further.z) - here > 1.15:
			var up := land.normal(further.x, further.z, 99.0) * Vector3(1, 0, 1)
			ahead -= up.normalized() * minf(ahead.dot(up.normalized()), 0.0)
			if land.ground(position.x + ahead.x, position.z + ahead.z) - here > 0.5:
				ahead = Vector3.ZERO
			to.x = position.x + ahead.x
			to.z = position.z + ahead.z
	var ground := maxf(land.under(to.x, to.z, position.y + STEP), AFLOAT)
	if to.y <= ground or (standing and to.y - ground < 0.4 and speed.y <= 0.0):
		if not standing:
			landed = clampf(-speed.y / 12.0, 0.2, 1.0)
			squash_speed = -9.0 * landed
		var thrown := 0.0
		for spring in land.springs:
			thrown = maxf(thrown, spring.call(to))
		standing = true
		away = 0.0
		to.y = ground
		speed.y = thrown
		if thrown > 0.0:
			standing = false
			away = 1.0
			squash_speed = 7.0
	else:
		standing = false
		away += delta
	position = to
	if flat.length() > 0.6:
		facing = lerp_angle(facing, atan2(flat.x, flat.z), 1.0 - exp(-14.0 * delta))
	pose(delta, slope)


func pose(delta: float, slope: Vector3) -> void:
	var pace := Vector2(speed.x, speed.z).length()
	var run := clampf(pace / RUN, 0.0, 1.0) * (1.0 - sliding)
	var turn := angle_difference(rotation.y, facing)
	rotation.y = facing
	idle = 0.0 if pace > 0.3 or not standing else idle + delta
	var before := gait
	gait += delta * (5.0 + 12.0 * run) * (1.0 if standing and run > 0.04 else 0.0)
	if floorf(before / PI) != floorf(gait / PI):
		steps += 0 if swims else 1
	squash_speed += (-squash * 260.0 - squash_speed * 17.0) * delta
	squash = clampf(squash + squash_speed * delta, -0.35, 0.35)
	var swing := sin(gait)
	var lift := absf(cos(gait))
	# The body rolls over the foot it stands on, as a puffin's does, and bounces.
	var ahead := Basis(Vector3.UP, rotation.y).inverse() * slope
	tilt.rotation = Vector3(lerpf(0.10 * run, 1.36 + ahead.z * 0.8, sliding) + (1.0 if not standing else 0.0) * 0.42 * wings, 0, lerpf(swing * 0.20 * run, 0.0, sliding) - clampf(turn * 1.1, -0.5, 0.5) * (0.4 + sliding))
	tilt.position.y = 0.09 * lift * run + 0.15 * sliding if not swims else 0.05 * sin(Time.get_ticks_msec() * 0.0021)
	var breath := sin(Time.get_ticks_msec() * 0.0024)
	hips.scale = Vector3(1.0 - squash * 0.6, 1.0 + squash, 1.0 - squash * 0.6) * (1.0 + 0.008 * breath)
	for k in 2:
		var side := 1.0 if k == 0 else -1.0
		var phase := sin(gait + PI * k)
		foot[k].position = Vector3(0.115 * side, 0.2 + maxf(cos(gait + PI * k), 0.0) * 0.12 * run, phase * 0.15 * run - 0.12 * sliding)
		foot[k].rotation.x = -phase * 0.75 * run + 1.25 * sliding + (0.7 if not standing else 0.0)
		var beat := sin(Time.get_ticks_msec() * 0.030) * 0.55 * wings
		var out := 0.10 + 0.55 * run * (0.75 + 0.25 * lift) + 1.35 * wings + beat + 0.95 * sliding
		wing[k].rotation = Vector3(0.35 * run + 0.6 * sliding, 0, side * out)
	# The head keeps level, and looks about when nothing happens.
	var glance := sin(idle * 0.7) * sin(idle * 0.31 + 1.0) * smoothstep(0.8, 2.0, idle) * 1.1
	looks = lerpf(looks, glance + clampf(turn * 2.5, -0.7, 0.7), 1.0 - exp(-7.0 * delta))
	neck.rotation = Vector3(-tilt.rotation.x * 0.85 - 0.05 + 0.10 * lift * run, looks, -tilt.rotation.z * 0.8)
	neck.position.y = 0.56 + 0.035 * sin(gait * 2.0) * run
	# The scarf streams behind.
	var stream := Vector2(clampf(pace / 9.0 + absf(speed.y) * 0.05, 0.0, 1.0), sin(Time.get_ticks_msec() * 0.011))
	for k in 3:
		ends[k].rotation = Vector3((lerpf(-1.45, 0.05, stream.x) if k == 0 else 0.06) + 0.22 * sin(Time.get_ticks_msec() * 0.012 - k * 1.1) * (0.15 + stream.x), 0.0, 0.12 * sin(Time.get_ticks_msec() * 0.009 - k))
