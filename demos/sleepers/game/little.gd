extends Node3D
## A small sleeper beside the path, a mossy stone to who passes. It wakes when somebody comes close, and trots beside them from then on.
## It has the great one's own head.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")
const Tortoise := preload("res://tortoise.gd")
const View := preload("res://view.gd")
const Models := preload("res://models.gd")

const SIZE := 0.1
const FAST := 7.0
const HEAD := 1.75 # its head is large, as a child's

var land: Land
var walker: Puffin
var great: Tortoise
var view: View
var awake := -1.0 # seconds since it woke, before: -1
var gone := 0.0
var pace := 0.0
var stays := 0.0 # for how long it stands where it was put
var leads := 0.0 # 1: it has run ahead and looks back
var beside := 1.0 # on which side of the walker it goes
var shell: MeshInstance3D
var neck: MeshInstance3D
var head := Node3D.new()
var lids: Array[Node3D] = []
var legs: Array[MeshInstance3D] = []
var hips: Array[Vector3] = [Vector3(6.4, 0.6, 5.0), Vector3(-6.4, 0.6, 5.0), Vector3(6.3, 0.6, -5.6), Vector3(-6.3, 0.6, -5.6)]


func _init() -> void:
	scale = Vector3.ONE * SIZE
	shell = Models.made("little_shell", self)
	Models.made("tortoise_tail", shell, Vector3(0, 0.4, -10.0))
	neck = Models.made("tortoise_neck", shell, Vector3(0, 1.2, 7.4))
	add_child(head)
	head.scale = Vector3.ONE * HEAD
	Models.made("tortoise_head", head)
	for side: float in [1.0, -1.0]:
		# As the great one's (tortoise.gd).
		var socket := Node3D.new()
		socket.position = Vector3(1.12 * side, 0.62, 1.86)
		socket.scale = Vector3(-1.2 * side, 1.2, 1.2)
		socket.rotation.y = -0.62 * side
		head.add_child(socket)
		Models.made("tortoise_eye", socket, Vector3.ZERO, 0.5)
		var lid := Node3D.new()
		lid.rotation_order = EULER_ORDER_XZY
		socket.add_child(lid)
		Models.made("tortoise_lid", lid)
		lids.append(lid)
	for hip in hips:
		var leg := Models.made("tortoise_leg", self)
		leg.scale = Vector3(-signf(hip.x), 1.05, 1.0)
		legs.append(leg)


func _process(delta: float) -> void:
	delta = minf(delta, 0.15)
	var there := (walker.position - position) * Vector3(1, 0, 1)
	if awake >= 0.0:
		awake += delta
		stays = maxf(stays - delta, 0.0)
		if awake < 3.4 and stays == 0.0:
			seen(there, delta)
		if awake > 2.6 and stays == 0.0:
			trots(delta)
	elif there.length() < 3.6:
		awake = 0.0
		print("CHILD %d ms" % Time.get_ticks_msec())
	yields(delta)
	position.y = land.ground(position.x, position.z)
	pose(there)


## The view steps aside, so that the walker doesn't stand before its face; a hand on the view wins.
func seen(there: Vector3, delta: float) -> void:
	if view.quiet < 1.0 or there.length() < 0.5:
		return
	var line := atan2(there.x, there.z)
	var now := angle_difference(line, view.yaw)
	var side := signf(now) if absf(now) > 0.05 else 1.0
	view.swing(clampf(angle_difference(view.yaw, line + side * 0.85) * (1.0 - exp(-delta * 3.0)), -delta * 1.2, delta * 1.2))


## It stands somewhere for a while, awake, and looks at the walker.
func stands(at: Vector3, seconds: float) -> void:
	position = Vector3(at.x, land.ground(at.x, at.z), at.z)
	rotation.y = atan2(walker.position.x - at.x, walker.position.z - at.z)
	awake = maxf(awake, 4.0)
	stays = seconds
	pace = 0.0
	leads = 0.0


## Beside the walker and a little ahead, where the view shows it; who stands still has it stand and look.
func trots(delta: float) -> void:
	var right := Vector3(-cos(walker.facing), 0, sin(walker.facing))
	var off := (position - walker.position) * Vector3(1, 0, 1)
	if absf(off.dot(right)) > 0.8:
		beside = signf(off.dot(right))
	# Every now and then it runs ahead and looks back for them.
	leads = move_toward(leads, 1.0 if fposmod(awake, 6.0) < 2.8 and walker.speed.length() > 2.0 else 0.0, delta * 2.0)
	var to := walker.position + right * beside * lerpf(1.9, 1.6, leads) + walker.speed * Vector3(1, 0, 1) * (0.34 + 0.38 * leads) - position
	to.y = 0.0
	# Near enough is near enough: it doesn't fuss about one who turns on the spot.
	var moves := to.length() > (0.4 if pace > 0.1 else 1.6) and not (off.length() < 3.4 and walker.speed.length() < 0.5)
	pace = move_toward(pace, clampf(to.length() * 4.0, 1.0, FAST) if moves else 0.0, delta * 14.0)
	if pace > 0.0 and to.length() > 0.05:
		var next := position + to.normalized() * minf(pace * delta, to.length())
		for lump in land.lumps:
			var from := Vector2(next.x - lump.x, next.z - lump.y)
			if lump.z > 0.0 and from.length() < lump.z + 0.8:
				from = from.normalized() * (lump.z + 0.8)
				next = Vector3(lump.x + from.x, 0, lump.y + from.y)
		# It does not swim: at the water it waits.
		if land.ground(next.x, next.z) > 0.5:
			position = next
			gone += pace * delta
		else:
			pace = 0.0
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * 7.0))
	elif off.length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-off.x, -off.z), 1.0 - exp(-delta * 2.0))


## Nobody stands in it: it gives way.
func yields(delta: float) -> void:
	var off := (position - walker.position) * Vector3(1, 0, 1)
	if awake > 1.0 and off.length() < 1.7:
		var next := position + (off.normalized() if off.length() > 0.01 else Vector3.RIGHT) * minf(1.7 - off.length(), delta * 8.0)
		if land.ground(next.x, next.z) > 0.5:
			position = next


func pose(there: Vector3) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var near := smoothstep(11.0, 5.0, there.length())
	# Asleep it stirs as somebody comes, and a slit of an eye shows. Then the head shoots out, and it stands.
	var stir := maxf(sin(now * 2.1), 0.0) ** 6 * near if awake < 0.0 else 0.0
	var out := smoothstep(0.15, 0.5, awake)
	var up := smoothstep(1.0, 1.5, awake)
	var sprung := sin(clampf((awake - 1.0) / 0.9, 0.0, 1.0) * PI * 3.0) * (1.0 - clampf((awake - 1.0) / 0.9, 0.0, 1.0))
	var go := clampf(pace / 2.0, 0.0, 1.0)
	var stride := gone * 3.4
	var breath := sin(now * 1.7)
	shell.position.y = lerpf(-0.4 + 0.25 * breath, 3.3, up) + 1.2 * sprung + 0.5 * absf(sin(stride)) * go
	shell.rotation = Vector3(0, 0, 0.10 * stir * sin(now * 38.0) + 0.09 * sin(stride) * go)
	head.position = Vector3(0, lerpf(0.4, 5.6, out * 0.4 + up * 0.6) + 3.4 * leads + 0.15 * breath + 0.6 * sprung, lerpf(6.0, 10.6, out) + 0.4 * stir)
	# It looks up at the walker, and at the great one when that gets up.
	var at := walker.position + Vector3(0, 0.5, 0)
	if great.awake > 2.5 and great.awake < 9.0:
		at = great.nose()
	var to := global_transform.affine_inverse() * at - head.position
	var side := clampf(atan2(to.x, to.z), -0.95 - 1.3 * leads, 0.95 + 1.3 * leads)
	head.position.x += 2.4 * sin(side) * leads
	var nod := clampf(atan2(-to.y, Vector2(to.x, to.z).length()), -0.6, 0.4)
	head.rotation = Vector3(nod * out, side * out, 0.22 * sin(now * 0.7) * up * (1.0 - go))
	var joint := shell.transform.affine_inverse() * (head.position - head.basis * Vector3(0, 0.05, 0.4))
	var reach := joint - neck.position
	neck.basis = Basis.looking_at(-reach.normalized(), Vector3.UP).scaled_local(Vector3(1, 1, maxf(reach.length(), 0.5) / 4.5))
	var wide := smoothstep(0.45, 0.8, awake)
	var blink := smoothstep(0.95, 1.0, sin(now * 1.3)) * wide
	for k in 2:
		var open := clampf(maxf(0.35 * near if k == 0 and awake < 0.0 else 0.0, wide) - blink, 0.0, 1.0)
		lids[k].rotation = Vector3(-0.5 * open, 0.0, -open * 2.15)
	for k in 4:
		var phase := stride + (PI if k == 1 or k == 2 else 0.0)
		legs[k].position = shell.transform * hips[k] + Vector3(0, maxf(cos(phase), 0.0) * 0.7 * go, 1.5 * sin(phase) * go)
		legs[k].rotation.x = -0.4 * sin(phase) * go
		legs[k].visible = up > 0.01
	var stone := 1.0 - smoothstep(0.1, 1.0, awake)
	for part in head.find_children("*", "MeshInstance3D", true, false):
		part.set_instance_shader_parameter("stone", stone)
	neck.set_instance_shader_parameter("stone", stone)
	shell.set_instance_shader_parameter("glow", Vector4(1.0, 0.62, 0.22, 0.25 * near * (0.5 + 0.5 * breath) if awake < 0.0 else 0.0))
