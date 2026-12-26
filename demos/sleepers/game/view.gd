extends Node3D
## The camera behind the walker, and the hands that lead them: keys and mouse, or a thumb that walks, a drag that looks, a tap that hops.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")

const SEEN := 0.73 # how far from the middle of the picture the walker may get, of the way to its nearer edges
const LOOK := 0.0042 # a turn for a pixel of the mouse

var land: Land
var walker: Puffin
var camera := Camera3D.new()
var yaw := 0.0 # the view's way: 0 looks north
var pitch := 0.17
var held_height := 0.0
var quiet := 9.0 # since the view was last turned by hand
var far := 5.4
var wish := Vector3.ZERO
var hop := false
var touched := false
var stick := -1
var stick_from := Vector2.ZERO
var stick_to := Vector2.ZERO
var looks := {} # the other fingers: index -> [where, when it came down, how far it went]
var begun := false
var shake := 0.0
var toward := Vector3.INF # something to look at for a while, and how much
var toward_share := 0.0
var rides := 0.0 # 1: the walker is on a giant that goes, and the view has all of it
var rides_way := 0.0 # where that goes
var rides_by := 0.22 # how far from straight behind it the view stands then
var soars := 0.0 # 1: on the ray, in the air
var soars_way := 0.0
var lying := 0.0 # how far down that still is: the view looks from higher up, over the grass
var beside := 0.3 # how far beside the line to it the view stands
var swung := 0.0 # how far the view has turned by itself to look at that: who runs on runs straight on meanwhile
var aim := Vector3.INF # walks there by itself
var drift := Vector3.INF # or there, as long as no hand leads
var leads := false # a hand does
var solid := Callable() # says of a place whether something great is there
var lift := 0.0 # how far the view has gone up, over what stands behind the walker


func _ready() -> void:
	add_child(camera)
	camera.near = 0.15
	camera.far = 900.0
	held_height = walker.position.y


func unit() -> float:
	var size := get_viewport().get_visible_rect().size
	return minf(size.x, size.y)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or event.button_mask != 0):
		turn(event.relative * LOOK)
	elif event is InputEventMouseButton and event.pressed:
		begun = true
		touched = false
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			far = maxf(far * 0.92, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			far = minf(far * 1.08, 11.0)
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		begun = true
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_SPACE:
			hop = true
	elif event is InputEventScreenTouch:
		begun = true
		touched = true
		if event.pressed:
			if stick < 0 and (event.position.x < get_viewport().get_visible_rect().size.x * 0.6 or looks.size() > 0):
				stick = event.index
				stick_from = event.position
				stick_to = event.position
			looks[event.index] = [event.position, Time.get_ticks_msec(), 0.0]
		else:
			# A finger that came and went without going anywhere hops.
			if looks.has(event.index) and Time.get_ticks_msec() - looks[event.index][1] < 260 and looks[event.index][2] < unit() * 0.03:
				hop = true
			looks.erase(event.index)
			if event.index == stick:
				stick = -1
	elif event is InputEventScreenDrag and looks.has(event.index):
		looks[event.index][2] += event.relative.length()
		if event.index == stick:
			stick_to = event.position
			# The stick follows a thumb that goes further than it reaches.
			var reach := unit() * 0.16
			if stick_to.distance_to(stick_from) > reach:
				stick_from = stick_to + (stick_from - stick_to).limit_length(reach)
		else:
			turn(event.relative * 2.6 / unit())


func turn(by: Vector2) -> void:
	yaw -= by.x
	pitch = clampf(pitch + by.y, -0.35, 1.15)
	quiet = 0.0


func swing(by: float, straight_on := true) -> void:
	yaw += by
	if straight_on:
		swung += by
		if absf(swung) < 0.02 and toward_share == 0.0:
			swung = 0.0


func lead() -> void:
	var push := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	for pair: Array in [[KEY_A, Vector2.LEFT], [KEY_D, Vector2.RIGHT], [KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN]]:
		if Input.is_physical_key_pressed(pair[0]):
			push += pair[1]
	if aim != Vector3.INF:
		var way := (aim - walker.position) * Vector3(1, 0, 1)
		wish = way.limit_length(1.0)
		walker.held = false
		return
	if stick >= 0:
		var thumb := (stick_to - stick_from) / (unit() * 0.12)
		push = thumb if thumb.length() > 0.18 else Vector2.ZERO
	push = push.limit_length(1.0)
	if push == Vector2.ZERO:
		swung = 0.0
	wish = Basis(Vector3.UP, yaw - swung) * Vector3(push.x, 0, push.y)
	leads = push != Vector2.ZERO
	if not leads and drift != Vector3.INF:
		wish = ((drift - walker.position) * Vector3(1, 0, 1)).limit_length(0.6)
	walker.held = Input.is_physical_key_pressed(KEY_SPACE)


## How far back from a place the view gets before something great stands behind it. Who stands under it is seen from beyond it.
func room(from: Vector3, way: Vector3, back: float) -> float:
	var free: bool = not solid.call(from)
	for k in 12:
		if not solid.call(from + way * (back * (k + 1) / 12.0)):
			free = true
		elif free:
			return maxf(back * k / 12.0, 1.2)
	return back if free else 1.2


## As much of the way back as is open: what the walker stands in counts against it.
func clear(from: Vector3, tilted: float, turned: float, back: float) -> float:
	var way := Basis(Vector3.UP, yaw + turned) * Basis(Vector3.RIGHT, -minf(tilted, 1.3)) * Vector3(0, 0, 1)
	var open := room(from, way, back)
	for k in 12:
		if not solid.call(from + way * (back * k / 12.0)):
			break
		open -= back / 12.0
	return open


## How far up it has to look down from, so that nothing stands behind the walker: as little as does, or else where there is most room.
func lifted(from: Vector3, tilted: float, back: float) -> float:
	var most := -INF
	var best := 0.0
	for up: float in [0.0, 0.2, 0.45, 0.7, 0.95, 1.2]:
		var open := clear(from, tilted + up, 0.0, back)
		if open > most + 0.5:
			most = open
			best = up
		if open == back:
			break
	return best


## Whether the walker can be seen from a side, with so much room over what lies between.
func shown(side: float, back: float, room_over: float) -> bool:
	var feet := walker.position + Vector3(0, 0.5, 0)
	var way := Vector3(sin(side) * cos(0.45), sin(0.45), cos(side) * cos(0.45)) * back
	for k in 10:
		var p := feet + way * (k + 1) / 10.0
		if land.under(p.x, p.z, 999.0) + room_over * smoothstep(0.0, 0.4, k / 10.0) > p.y:
			return false
	return true


## Beside the line to what it looks at, on the side where nothing stands behind the walker.
func aside(from: Vector3, line: float, back: float) -> float:
	for by: float in [0.3, -0.3, 0.7, -0.7, 1.1, -1.1]:
		by *= signf(beside)
		if room(from, Basis(Vector3.UP, line + by) * Vector3(0, 0, 1), back) == back:
			return by
	return beside


func follow(delta: float) -> void:
	quiet += delta
	var flat := Vector3(walker.speed.x, 0, walker.speed.z)
	# While something great gets up the view goes round to it, its height beside the walker.
	var low := clampf(toward_share * 2.0, 0.0, 1.0)
	var there := toward - walker.position
	if low > 0.0 and quiet > 1.0 and Vector2(there.x, there.z).length() > 3.0:
		var line := atan2(-there.x, -there.z)
		beside = aside(walker.position + Vector3(0, 1.05, 0), line, far)
		swing(clampf(angle_difference(yaw, line + beside) * (1.0 - exp(-delta * 2.0 * low)), -delta, delta))
	# Left to itself the view comes round behind the way the walker goes, the slower the more it comes toward the eye.
	elif quiet > (0.5 if touched else 1.4) and flat.length() > 2.0:
		var behind := atan2(-flat.x, -flat.z)
		var off := angle_difference(yaw, behind)
		swing(off * (1.0 - exp(-delta * (1.7 if touched else 1.1) * maxf(cos(off * 0.55), 0.0) * clampf(flat.length() / 8.0, 0.0, 1.4))), swung != 0.0)
		pitch = lerpf(pitch, 0.17 + 0.16 * walker.sliding, 1.0 - exp(-delta * 0.8))
	if rides > 0.0 and quiet > 1.0:
		# From behind, or, where its hump would stand before the walker, from the nearest side that shows them.
		for by: float in [0.22, rides_by, 0.7, -0.7, 1.2, -1.2, 1.7, -1.7, 2.3, -2.3]:
			if shown(rides_way + PI + by, far * 1.7, 0.1 if by == rides_by else 0.4):
				rides_by = by
				break
		swing(angle_difference(yaw, rides_way + PI + rides_by) * (1.0 - exp(-delta * 1.4 * rides)), false)
	if soars > 0.0 and quiet > 0.8:
		swing(angle_difference(yaw, soars_way + PI) * (1.0 - exp(-delta * 1.9 * soars)), false)
	var ground := walker.position.y
	held_height = lerpf(held_height, ground, 1.0 - exp(-delta * (9.0 if walker.standing else 3.6)))
	held_height = clampf(held_height, ground - 1.6, ground + 1.6)
	var size := get_viewport().get_visible_rect().size
	var upright := size.y > size.x
	var back := far * (1.15 if upright else 1.0) * (1.0 + 0.16 * clampf(flat.length() / 14.0, 0.0, 1.0))
	var focus := Vector3(walker.position.x, held_height + (1.35 if upright else 1.05), walker.position.z) + flat * 0.07
	# It goes far back then, down to the grass, and looks up.
	back *= (1.0 + lerpf(1.5, 0.5, lying) * low) * (1.0 + 0.75 * rides) * (1.0 + 1.0 * soars)
	var tilted := lerpf(pitch, lerpf(minf(pitch, -0.06), 0.24, lying), low)
	tilted = lerpf(tilted, maxf(tilted, 0.24), rides)
	tilted = lerpf(tilted, clampf(tilted, 0.26, 0.9), soars)
	lift = lerpf(lift, lifted(focus, tilted, back), 1.0 - exp(-delta * 5.0))
	var way := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -minf(tilted + lift, 1.3))
	var wanted := back
	back = room(focus, way * Vector3(0, 0, 1), back)
	# Among trees no height is enough: it goes round to the nearest side with room, unless a hand holds it.
	if quiet > 0.6 and clear(focus, tilted + lift, 0.0, wanted) < wanted * 0.6:
		for by: float in [0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4]:
			if clear(focus, tilted + lift, by, wanted) > wanted * 0.8:
				swing(by * (1.0 - exp(-delta * 3.0)))
				break
	var eye := focus + way * Vector3(0, 0, back)
	# Never in the ground, nor behind what stands before it.
	# On the ground the back of something great is no floor to rise over.
	var floors := 999.0 if walker.position.y > land.ground(walker.position.x, walker.position.z) + 1.0 else focus.y + 1.0
	for k in 6:
		var p := focus.lerp(eye, (k + 1) / 6.0)
		eye.y = maxf(eye.y, land.under(p.x, p.z, floors) + lerpf(0.45, 1.1, low)) # over the grass
	# A rise between the two, and the grass on it, hides the walker: it looks over them.
	var feet := walker.position + Vector3(0, 0.5, 0)
	var over := eye.y
	for k in 12:
		var share := (k + 1) / 12.0
		var p := feet.lerp(eye, share)
		var blades := lerpf(0.3, 0.9, smoothstep(0.1, 0.4, share)) # those round the walker lie flat
		over = maxf(over, feet.y + (land.under(p.x, p.z, floors) + blades - feet.y) / share)
	eye.y = maxf(eye.y, minf(over, focus.y + back))
	eye.y = maxf(eye.y, lerpf(0.6, 1.3, low)) # and over the sea
	camera.position = eye if camera.position == Vector3.ZERO else camera.position.lerp(eye, 1.0 - exp(-delta * 22.0))
	# Never within something great either: who climbs onto it is seen from over it.
	for k in 30:
		if not solid.call(camera.position) and not solid.call(camera.position + Vector3(0, -0.7, 0)):
			break
		camera.position.y += 0.4
	var at := focus + way * Vector3(0, 0, -3.0) + Vector3(0, 0.2, 0)
	if toward_share > 0.0:
		# Only as far as it stands before the view, so that the walker stays in the picture.
		at = at.lerp(toward, toward_share * maxf((-way.z).dot(there.normalized()), 0.0))
	if shake > 0.0:
		var t := Time.get_ticks_msec() * 0.001
		camera.position += Vector3(sin(t * 47.0), sin(t * 53.0 + 1.0), sin(t * 41.0 + 2.0)) * 0.05 * shake
	# However close it was pushed: the walker stays in the picture.
	var sight := camera.position.direction_to(at)
	var walked := camera.position.direction_to(feet)
	var off_sight := sight.angle_to(walked)
	camera.fov = 68.0 if upright else 56.0
	var most := SEEN * atan(tan(deg_to_rad(camera.fov / 2.0)) * minf(size.x / size.y, 1.0))
	if off_sight > most:
		sight = walked.slerp(sight, most / off_sight)
	camera.look_at(camera.position + sight)
