# The list of strokes as text and back: godot --headless --path . --script test/strokes.gd
extends SceneTree

var wrong := 0


func ask(what: String, right: bool) -> void:
	if not right:
		wrong += 1
		print("WRONG ", what)


func hand(dice: RandomNumberGenerator) -> Strokes:
	var one := Strokes.begin(dice.randi() % 3, dice.randi() % Strokes.COLOURS.size(), dice.randi() % 2 == 0, Vector3(dice.randfn(), 0.3, 1).normalized() * dice.randf_range(2, 7), Vector3(dice.randfn(), dice.randf_range(-1, 0.2), -1).normalized())
	var at := Vector2(dice.randf_range(-600, 600), dice.randf_range(-600, 600))
	for i in dice.randi_range(1, 200):
		at = (at + Vector2(dice.randfn(), dice.randfn()) * 30).clampf(-1500, 1500)
		one.points.append(Vector2i(at))
	one.thin()
	return one


func _init() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var seen := one_view(dice)
	ask("a ray comes back from its point", seen)
	for trial in 50:
		var list := []
		for i in dice.randi_range(1, 60):
			var one := hand(dice)
			ask("few points", one.points.size() <= Strokes.LONGEST)
			ask("few dabs", one.dabs().size() <= Strokes.MOST_DABS + Strokes.LONGEST)
			if Strokes.left(list):
				list.append(one)
		var text := Strokes.to_text(list)
		ask("a link of at most 8,000 characters, not %d" % text.length(), text.length() <= 8000)
		var back := Strokes.from_text(text)
		ask("as many strokes", back.size() == list.size())
		ask("the same text", Strokes.to_text(back) == text)
		ask("the same dabs", str(back.map(func(one: Strokes) -> Array: return one.dabs())) == str(list.map(func(one: Strokes) -> Array: return one.dabs())))
		# A stranger's: any sign changed, cut or added gives a whole list within the bounds, or none.
		for k in 60:
			var other := text
			match k % 3:
				0: other = text.left(dice.randi() % text.length())
				1: other[dice.randi() % text.length()] = "ABCxyz019-_"[dice.randi() % 11]
				2: other += "AAAA"
			for one: Strokes in Strokes.from_text(other):
				ask("within its bounds", one.kind <= 2 and one.colour < Strokes.COLOURS.size() and one.points.size() <= Strokes.LONGEST and one.points.size() > 0 and one.dabs().size() <= Strokes.MOST_DABS + Strokes.LONGEST)
				for dab: Array in one.dabs():
					ask("a dab of numbers", dab[2].is_finite() and dab[3].is_finite() and dab[5] > 0.05 and dab[5] < 0.4)
	var many := []
	for i in 200:
		many.append(hand(dice))
	ask("no more than there is room for", Strokes.from_text(Strokes.to_text(many)).is_empty())
	for text: String in ["", "A", "AQ", "?", "AQAA", "javascript", "%41", "AQ==", "A".repeat(20000), "ü".repeat(40), "_".repeat(8000)]:
		ask("nothing from %s" % text.left(20), Strokes.from_text(text).is_empty())
	print("STROKES %s" % ("right" if wrong == 0 else "%d wrong" % wrong))
	quit(mini(wrong, 1))


func one_view(dice: RandomNumberGenerator) -> bool:
	for i in 200:
		var ahead := Vector3(dice.randfn(), dice.randf_range(-1, 1), dice.randfn()).normalized()
		var one := Strokes.begin(0, 0, true, Vector3(0, 0, 4), ahead)
		var way := (ahead + Vector3(dice.randf_range(-0.3, 0.3), dice.randf_range(-0.3, 0.3), dice.randf_range(-0.3, 0.3))).normalized()
		one.points = [one.point(way)]
		if one.dabs()[0][3].angle_to(way) > 0.002:
			return false
	return true
