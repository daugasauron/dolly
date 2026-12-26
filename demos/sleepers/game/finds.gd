extends Node3D
## What hides on the first island and gives its lights to who finds out how: trees to run against, a bell at sea to swim to.

const Land := preload("res://land.gd")
const Puffin := preload("res://puffin.gd")
const Lights := preload("res://lights.gd")
const Models := preload("res://models.gd")
const Sound := preload("res://sound.gd")

var land: Land
var walker: Puffin
var lights: Lights
var sound: Sound
var trees: Array[MeshInstance3D] = []
var kept: Array = [] # each tree's lights, the bell's last
var shook: Array[float] = [] # since it was run against
var bell: Node3D
var pace := 0.0 # the walker's of just now: a trunk stops them before it is asked


func hide_in(grown: Array[MeshInstance3D]) -> void:
	for tree in grown:
		if trees.size() == 4 or trees.any(func(other: Node3D) -> bool: return other.position.distance_to(tree.position) < 15.0):
			continue
		trees.append(tree)
		kept.append(range(2).map(func(k: int) -> int: return lights.hide_at(tree.position + Vector3(1.3 - 2.6 * k, 3.1, 0.9) * tree.scale.x)))
		shook.append(99.0)
	# The bell swims where the ground is deep enough, off the meadow's sunny side.
	var at := Vector2(34, -8)
	while land.ground(at.x, at.y) > -1.4:
		at.x += 0.5
	bell = Models.made("buoy", self, Vector3(at.x + 2.0, 0, at.y))
	kept.append(range(4).map(func(k: int) -> int: return lights.hide_at(bell.position + Vector3(0.2 * cos(k * 1.6), 1.1, 0.2 * sin(k * 1.6)))))
	shook.append(99.0)


func _process(delta: float) -> void:
	pace = maxf(pace - delta * 14.0, Vector2(walker.speed.x, walker.speed.z).length())
	for k in kept.size():
		shook[k] += delta
		var it: Node3D = trees[k] if k < trees.size() else bell
		var off := (it.position - walker.position) * Vector3(1, 0, 1)
		var bell_rings := it == bell
		if off.length() < (2.3 if bell_rings else 1.5) and shook[k] > 1.2 and pace > (0.6 if bell_rings else 2.5):
			shook[k] = 0.0
			sound.once("land", 0.5)
			sound.once("chime", 0.8, 0.5 if bell_rings else 0.75)
			for turn in kept[k].size():
				lights.free_later(kept[k][turn], 0.25 + 0.22 * turn)
			kept[k].clear()
		var swings := exp(-shook[k] * 1.7) * sin(shook[k] * (6.0 if bell_rings else 15.0))
		if bell_rings:
			var now := Time.get_ticks_msec() * 0.001
			it.position.y = 0.10 * sin(now * 1.3)
			it.rotation = Vector3(0.07 * sin(now * 1.1) + 0.5 * swings, 0, 0.06 * sin(now * 0.8))
		elif shook[k] < 5.0:
			it.rotation.x = 0.055 * swings
			it.rotation.z = 0.04 * swings
