extends Node
## Who plays the game in sleepers-browser.mjs. It touches nothing: ten times a second it writes to /tmp/way where one would go now
## (how far left of the view, how far off, how many hops so far), and the test presses the keys for it. What has happened is printed.

const ISLE := Vector3(-112, 2, -62) # the high isle's middle

var now := 0.0
var told := 0.0
var hops := 0
var stuck := 0.0 # since it last got on
var nearest := 999.0 # to its goal, so far, and since when no nearer
var no_nearer := 0.0
var round_until := 0.0 # goes round what stands in its way
var left := false
var last := Vector3.ZERO
var said := {}


func say(what: String) -> void:
	if not said.has(what):
		said[what] = now
		print("PLAYED %s, %.0f s" % [what, now])


func flat(way: Vector3) -> Vector3:
	return way * Vector3(1, 0, 1)


func _process(delta: float) -> void:
	var game := get_tree().current_scene
	if game == null or not game.is_node_ready():
		return
	now += delta
	var at: Vector3 = game.walker.position
	var aim := goal(game, at)
	var carried: bool = game.tortoise.ridden() or game.ray.carries()
	var off := flat(aim - at)
	stuck = stuck + delta if at.distance_to(last) < 0.9 * delta and off.length() > 1.5 and not carried else 0.0
	last = at
	if stuck > 0.4:
		hops += 1
		stuck = 0.0
	if off.length() < 1.5 or carried or off.length() < nearest - 0.7 or off.length() > nearest + 6.0:
		nearest = off.length()
		no_nearer = 0.0
	else:
		no_nearer += delta
	if no_nearer > 1.6:
		no_nearer = 0.0
		nearest = off.length()
		left = not left
		round_until = now + 1.3
	if now < round_until:
		off = off.normalized().rotated(Vector3.UP, 1.4 if left else -1.4) * 4.0
	told += delta
	if told > 0.1:
		told = 0.0
		var way := FileAccess.open("/tmp/way", FileAccess.WRITE)
		way.store_line("%.2f %.1f %d" % [angle_difference(game.view.yaw - game.view.swung, atan2(-off.x, -off.z)), off.length(), hops])
	if game.tortoise.awake > 0.5: say("wakes")
	if game.tortoise.leg_of == 3: say("rides")
	if game.valley.lit > 0.0: say("lights")
	if game.ray.state == game.ray.FLIES: say("flies")
	if game.ray.burns > 1.0: say("lighthouse")
	if game.ray.burns > 33.0: say("morning")
	if said.has("morning") and game.ray.state == game.ray.LIES: say("lands")


## Where it goes next: where the game leads, and where the game leaves it to the player, what a player would do.
func goal(game: Node, at: Vector3) -> Vector3:
	var next: Vector3 = game.next()
	var giant: Node3D = game.tortoise
	if game.ray.burns > 34.0 and game.ray.state == game.ray.FLIES:
		return at - Vector3(sin(game.ray.heading), 0, cos(game.ray.heading)) * 9.0
	if next == Vector3.INF:
		return at
	if game.valley.lit >= 0.0:
		return next
	if giant.awake >= 0.0 and (giant.awake < 9.0 or giant.ridden()) and at.distance_to(ISLE) > 30.0:
		if giant.ridden() and giant.leg_of > 3:
			return ISLE + Vector3(8, 3, 0)
		return at
	if game.lights.trail.size() < (0 if at.x < -80.0 else 16):
		# Lights over a mushroom: from the smaller to the larger.
		var best := Vector3.INF
		for k in game.valley.caps.size():
			var cap: Vector3 = game.valley.caps[k].position
			var over := range(game.lights.homes.size()).any(func(l): return game.lights.states[l] == game.lights.RESTS and flat(game.lights.homes[l] - cap).length() < 1.0)
			if over and game.valley.size(k) >= 0.7 and cap.distance_to(at) < minf(best.distance_to(at), 12.0):
				best = cap
		if best != Vector3.INF:
			return best
	return next
