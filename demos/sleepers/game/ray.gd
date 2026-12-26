extends Node3D
## The second sleeper: the fog of the high isle was its breath. It comes once the old lamp burns, waits over it, and who comes beneath it
## is carried up by their own lights. From then on they lead it: left and right it turns, ahead it hurries, back it sinks and at last lies
## down on the land, and a hop is a beat of its wings.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")
const Lights := preload("res://lights.gd")
const Models := preload("res://models.gd")
const View := preload("res://view.gd")
const Sound := preload("res://sound.gd")

const WING := 12.0
const WAITS := 8.6 # how high it waits
const PACE := 14.0
const HIGH := 21.0 # where it flies when nobody says otherwise
const WORLD := 185.0 # from the middle of all islands: there it turns back
const TOWER := Vector3(47, 26.1, -165) # the lighthouse's lamp

# Lights in the air, three at each place: down over the water, past the boats, round the island and up to the lighthouse.
const STARS: Array[Vector3] = [Vector3(-98, 15, -8), Vector3(-74, 9, 28), Vector3(-38, 6, 58), Vector3(4, 7, 66), Vector3(46, 11, 48), Vector3(76, 17, 8), Vector3(84, 25, -42), Vector3(74, 33, -92)]

enum { AWAY, COMES, WAITING, LIFTS, FLIES, LIES }

var land: Land
var walker: Puffin
var lights: Lights
var view: View
var sound: Sound
var body: MeshInstance3D
var state := AWAY
var since := 0.0
var heading := 0.0
var pace := 0.0
var climb := 0.0
var bank := 0.0
var beats := 0.0 # the wings' phase
var push := 0.0 # what is left of a beat asked for
var lifted_from := Vector3.ZERO
var stood := 0.0
var left_it := true # since it lay down
var star := 0 # the place that is next
var near_it := 999.0 # how near it has been
var flame: MeshInstance3D # the lighthouse's
var burns := -1.0 # seconds since the lighthouse has its light


func _init() -> void:
	body = Models.made("ray", self)
	Models.fur(body, 700, func(at: Vector3, paint: Color) -> bool:
		return paint.b > paint.r * 1.5 and at.y > 0.25 and Vector2(at.x / 4.6, (at.z - 0.2) / 4.0).length() < 0.86)
	visible = false


func placed() -> void:
	flame = Models.made("lens", get_parent(), TOWER - Vector3(0, 1.2, 0))
	flame.scale = Vector3.ONE * 2.6
	land.walks.append(top)


## The height of its back at a place.
func top(x: float, z: float) -> float:
	if state in [AWAY, COMES]:
		return -99.0
	var p := global_transform.affine_inverse() * Vector3(x, position.y, z)
	var s := absf(p.x) / WING
	if s > 0.95:
		return -99.0
	var front := 5.2 - 7.2 * pow(s, 1.5)
	var rear := -5.0 + 5.2 * pow(s, 0.8) - 2.2 * s ** 3
	var v := (front - p.z) / (front - rear)
	if v < 0.0 or v > 1.0:
		return -99.0
	var thick := (1.45 * pow(1.0 - s, 1.7) + 0.07) * pow(maxf(sin(PI * pow(v, 0.62)), 0.0), 0.75)
	return (global_transform * Vector3(p.x, thick, p.z)).y


func seat() -> Vector3:
	return global_transform * Vector3(0, 1.36, 0.9)


func carries() -> bool:
	return state == LIFTS or state == FLIES


func comes() -> void:
	state = COMES
	since = 0.0
	visible = true
	for at in STARS:
		for k in 3:
			lights.rest(at + Vector3(cos(k * TAU / 3), 0.6 * k - 0.6, sin(k * TAU / 3)) * 3.0)
	lights.begin()
	sound.once("call", 0.8, 1.7)


## The next lights in the air; then the lighthouse.
func way() -> Vector3:
	return STARS[star] if star < STARS.size() else TOWER


func turn_to(to: int) -> void:
	state = to
	since = 0.0
	if to == LIES:
		walker.speed = Vector3.ZERO
	print("RAY %s" % ["away", "comes", "waits", "lifts", "flies", "lies"][to])


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	since += delta
	if burns >= 0.0:
		burns += delta
		flame.set_instance_shader_parameter("glow", Vector4(1.0, 0.78, 0.45, 5.0 * smoothstep(0.5, 4.0, burns)))
	if state == AWAY:
		return
	var middle := Vector3(Land.VALLEY.x, land.ground(Land.VALLEY.x, Land.VALLEY.y), Land.VALLEY.y)
	var now := Time.get_ticks_msec() * 0.001
	var was := position
	match state:
		COMES:
			# Out of the sea, once round the isle, and in over the lamp.
			var share := smoothstep(0.0, 1.0, since / 11.0)
			var a := lerpf(0.5, 0.5 + TAU * 1.25, share)
			var far := lerpf(78.0, 0.0, share ** 1.6)
			position = middle + Vector3(cos(a) * far, lerpf(-12.0, WAITS, minf(share * 1.8, 1.0)) + 13.0 * sin(PI * share), sin(a) * far)
			if since > delta and was.distance_to(position) > 0.01:
				var flown := position - was
				heading = rotate_toward(heading, atan2(flown.x, flown.z), delta * 2.5) if since > 0.3 else atan2(flown.x, flown.z)
			bank = lerpf(bank, -0.45 * (1.0 - share), 1.0 - exp(-delta * 2.0))
			if share >= 1.0:
				turn_to(WAITING)
		WAITING:
			position = position.lerp(middle + Vector3(0, WAITS + 0.4 * sin(now * 0.9), 0), 1.0 - exp(-delta))
			heading += delta * 0.08
			bank = lerpf(bank, 0.0, 1.0 - exp(-delta))
			if Vector2(walker.position.x - position.x, walker.position.z - position.z).length() < 7.5 and since > 1.0:
				lifted_from = walker.position
				lights.circle(walker.position + Vector3(0, 1, 0), 2.6, 1.3)
				sound.once("opens", 0.7, 1.2)
				turn_to(LIFTS)
		LIFTS:
			var share := smoothstep(0.3, 2.2, since)
			walker.position = lifted_from.lerp(seat(), share) + Vector3(0, 3.0 * sin(PI * share), 0)
			walker.speed = Vector3.ZERO
			lights.goal = walker.position
			walker.wings = 1.0 - share
			if share >= 1.0:
				turn_to(FLIES)
				pace = 3.0
		FLIES:
			flies(delta)
		LIES:
			lies(delta)
	rotation = Vector3(clampf(-climb * 0.035, -0.4, 0.4) if state == FLIES else 0.0, heading, bank)
	var works := clampf(0.35 + climb * 0.08 + push, 0.18, 1.0) if state != LIES else 0.05
	beats += delta * (1.5 + 2.6 * works)
	for part: GeometryInstance3D in [body, body.get_node("fur")]:
		part.set_instance_shader_parameter("flaps", Vector4(beats, works, 0, 0))
	if state == FLIES:
		walker.position = seat()
		walker.speed = Vector3(sin(heading), 0, cos(heading)) * minf(pace, 9.0)
		walker.facing = heading
		# Low over the water its wings draw rings.
		var low := position.y - maxf(land.ground(position.x, position.z), 0.0)
		if low < 6.0 and land.ground(position.x, position.z) < 0.0:
			RenderingServer.global_shader_parameter_set("wader", Vector4(position.x, 1.0 - low / 6.0, position.z, 5.0))


func flies(delta: float) -> void:
	# What the hand says, as seen from behind it.
	var says := Basis(Vector3.UP, view.yaw - view.swung).inverse() * view.wish
	var back := smoothstep(0.55, 0.95, says.z)
	# As on foot it goes where they point.
	var turn := 0.0
	if view.wish.length() > 0.1 and back == 0.0:
		turn = clampf(angle_difference(heading, atan2(view.wish.x, view.wish.z)) * 1.6, -1.0, 1.0) * minf(view.wish.length() * 1.2, 1.0)
	var ahead := maxf(-says.z, 0.0) * (1.0 - absf(turn))
	# At the world's end it comes round by itself.
	var home := Vector3(-35, 0, -75) - position
	if Vector2(home.x, home.z).length() > WORLD:
		turn = clampf(angle_difference(heading, atan2(home.x, home.z)) * 2.0, -1.0, 1.0)
	# Held back over the sea it goes down on the way to the nearer isle.
	var at_sea := back > 0.5 and land.ground(position.x, position.z) < 0.8
	if at_sea:
		var here := Vector2(position.x, position.z)
		var isle := Land.VALLEY if here.distance_to(Land.VALLEY) < here.length() else Vector2.ZERO
		turn = clampf(angle_difference(heading, atan2(isle.x - here.x, isle.y - here.y)) * 1.6, -1.0, 1.0)
	# Nor into the lighthouse.
	var tower := (TOWER - position) * Vector3(1, 0, 1)
	if tower.length() < 34.0 and position.y < 34.0:
		var off := angle_difference(atan2(tower.x, tower.z), heading)
		if absf(off) < 1.3:
			turn = (1.0 if off >= 0.0 else -1.0) * (1.0 - tower.length() / 60.0)
	bank = lerpf(bank, -turn * 0.55, 1.0 - exp(-delta * 2.6))
	heading += -bank / 0.55 * delta * 1.25
	pace = lerpf(pace, PACE + 7.0 * ahead - (0.0 if at_sea else 7.0) * back, 1.0 - exp(-delta * 0.9))
	if view.hop:
		view.hop = false
		push = 1.0
		sound.once("wing", 0.9, 0.5)
	push = maxf(push - delta * 0.9, 0.0)
	# Flown past is flown past: it need not go back for any.
	if star < STARS.size():
		var off := Vector2(STARS[star].x - position.x, STARS[star].z - position.z).length()
		near_it = minf(near_it, off)
		if near_it < 12.0 or (near_it < 45.0 and off > near_it + 8.0):
			star += 1
			near_it = 999.0
	var under := -99.0
	for ahead_by: float in [0.0, 9.0, 18.0, 27.0]:
		var at := position + Vector3(sin(heading), 0, cos(heading)) * ahead_by
		under = maxf(under, maxf(land.ground(at.x, at.z), 0.0))
	var floor_ := under + 3.2
	var high := maxf(way().y - 1.0, floor_) if burns < 0.0 else under + HIGH
	var wanted := clampf((high - position.y) * 0.3, -5.0, 5.0) * (1.0 - back) - 8.5 * back + 13.0 * push
	if position.y < floor_:
		wanted = maxf(wanted, (floor_ - position.y) * 1.6)
	if position.y > 62.0:
		wanted = minf(wanted, 0.0)
	climb = lerpf(climb, wanted, 1.0 - exp(-delta * 1.8))
	position += Vector3(sin(heading) * pace, climb, cos(heading) * pace) * delta
	# Who holds it back low over the land wants to go down.
	stood = stood + delta if back > 0.5 and position.y < floor_ + 1.2 and land.ground(position.x, position.z) > 0.8 else 0.0
	if stood > 0.7:
		turn_to(LIES)
		stood = 0.0
		left_it = false
	if burns < 0.0 and tower.length() < 46.0:
		burns = 0.0
		lights.circle(TOWER, 6.0, 4.5)
		sound.once("opens", 1.0, 1.0)
		print("TOWER %d" % Time.get_ticks_msec())


func lies(delta: float) -> void:
	pace = lerpf(pace, 0.0, 1.0 - exp(-delta * 1.6))
	bank = lerpf(bank, 0.0, 1.0 - exp(-delta * 2.0))
	climb = 0.0
	var before := global_transform
	position += Vector3(sin(heading), 0, cos(heading)) * pace * delta
	# On the highest ground under its middle.
	var ground := 0.0
	for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		for z in [-3.0, 0.0, 3.0]:
			var at := global_transform * Vector3(x, 0, z)
			ground = maxf(ground, land.ground(at.x, at.z))
	position.y = lerpf(position.y, ground + 0.45, 1.0 - exp(-delta * 1.4))
	var on_it := walker.position.y > top(walker.position.x, walker.position.z) - 1.2 and top(walker.position.x, walker.position.z) > -90.0
	if on_it:
		walker.position += position - before.origin
		walker.position.y = maxf(walker.position.y, top(walker.position.x, walker.position.z))
	elif walker.standing:
		left_it = true
	# Who comes back to its middle flies on, also who hops there.
	stood = stood + delta if on_it and since > 2.5 and (left_it or view.hop) and Vector2(walker.position.x - position.x, walker.position.z - position.z).length() < 3.5 else 0.0
	if stood > 0.7 or (stood > 0.0 and view.hop):
		stood = 0.0
		push = 1.0
		pace = 5.0
		view.hop = false
		turn_to(FLIES)
