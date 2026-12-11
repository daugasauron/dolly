extends RefCounted
## Generic furniture: a piece of a kind is a few boxes and maybe a cone, in its own space in metres:
## x across its width, y up from the floor, z across its depth, its back at -depth/2 and its front
## at +depth/2. The 3D view draws them; the plan draws, from above, the ones marked for it.

## Each kind with its usual size in centimetres: width, depth, height.
const KINDS := {
	"sofa": [210, 90, 80], "bed": [160, 200, 50], "table": [140, 80, 75], "chair": [45, 50, 90],
	"wardrobe": [100, 60, 200], "desk": [120, 60, 75], "counter": [180, 60, 90], "plant": [50, 50, 120],
}
const FABRIC := Color("8d9aa8")
const WOOD := Color("a98a64")
const WHITE := Color("d9d4c8")
const DARK := Color("4a4540")
const LEAVES := Color("6f8f5a")
const POT := Color("a8674a")


## The parts of a piece: [mesh ("box" or "cone"), from, to, colour, drawn in the plan].
static func parts(kind: String, size: Vector3, colour: Color) -> Array:
	var w := size.x / 2.0
	var d := size.z / 2.0
	var h := size.y
	match kind:
		"sofa":
			var arm := size.x * 0.1
			var back := -d + size.z * 0.22
			return [["box", Vector3(-w, 0, -d), Vector3(w, h * 0.42, d), FABRIC, false],
				["box", Vector3(-w, h * 0.42, -d), Vector3(w, h, back), FABRIC, true],
				["box", Vector3(-w, h * 0.42, -d), Vector3(-w + arm, h * 0.68, d), FABRIC, true],
				["box", Vector3(w - arm, h * 0.42, -d), Vector3(w, h * 0.68, d), FABRIC, true],
				["box", Vector3(-w + arm, h * 0.42, back), Vector3(w - arm, h * 0.55, d), FABRIC.lightened(0.15), false]]
		"bed":
			var pillows: Array = [["box", Vector3(-w + 0.08, h, -d + 0.1), Vector3(-0.04, h + 0.12, -d + 0.45), WHITE, true],
				["box", Vector3(0.04, h, -d + 0.1), Vector3(w - 0.08, h + 0.12, -d + 0.45), WHITE, true]] if size.x > 1.2 \
				else [["box", Vector3(-w + 0.08, h, -d + 0.1), Vector3(w - 0.08, h + 0.12, -d + 0.45), WHITE, true]]
			return [["box", Vector3(-w, 0, -d), Vector3(w, h * 0.55, d), WOOD, false],
				["box", Vector3(-w + 0.03, h * 0.55, -d + 0.06), Vector3(w - 0.03, h, d - 0.02), WHITE, false],
				["box", Vector3(-w, 0, -d), Vector3(w, maxf(h * 1.9, 0.9), -d + 0.06), WOOD, true],
				["box", Vector3(-w + 0.03, h, -d + 0.55), Vector3(w - 0.03, h + 0.03, d - 0.02), FABRIC, true]] + pillows
		"table":
			return [["box", Vector3(-w, h - 0.04, -d), Vector3(w, h, d), WOOD, false]] + legs(w, d, h - 0.04, 0.05)
		"chair":
			var seat := h * 0.48
			return [["box", Vector3(-w, seat, -d), Vector3(w, seat + 0.04, d), WOOD, false],
				["box", Vector3(-w, seat, -d), Vector3(w, h, -d + 0.04), WOOD, true]] + legs(w, d, seat, 0.035)
		"wardrobe":
			return [["box", Vector3(-w, 0, -d), Vector3(w, h, d), WHITE, false],
				["box", Vector3(-0.005, h * 0.03, d), Vector3(0.005, h * 0.97, d + 0.01), DARK, true],
				["box", Vector3(-0.06, h * 0.45, d), Vector3(-0.03, h * 0.55, d + 0.025), DARK, false],
				["box", Vector3(0.03, h * 0.45, d), Vector3(0.06, h * 0.55, d + 0.025), DARK, false]]
		"desk":
			return [["box", Vector3(-w, h - 0.035, -d), Vector3(w, h, d), WOOD, false],
				["box", Vector3(-w, 0, -d + 0.02), Vector3(-w + 0.03, h - 0.035, d - 0.02), DARK, true],
				["box", Vector3(w - 0.03, 0, -d + 0.02), Vector3(w, h - 0.035, d - 0.02), DARK, true]]
		"counter":
			return [["box", Vector3(-w, 0.08, -d), Vector3(w, h - 0.04, d - 0.03), WHITE, false],
				["box", Vector3(-w, 0, -d), Vector3(w, 0.08, d - 0.06), DARK, false],
				["box", Vector3(-w, h - 0.04, -d), Vector3(w, h, d), WOOD, false],
				["box", Vector3(-w, h - 0.04, d - 0.04), Vector3(w, h, d), WOOD.darkened(0.2), true]]
		"plant":
			var pot := minf(w, d) * 0.6
			return [["box", Vector3(-pot, 0, -pot), Vector3(pot, h * 0.22, pot), POT, false],
				["cone", Vector3(-w, h * 0.18, -d), Vector3(w, h, d), LEAVES, true]]
	return [["box", Vector3(-w, 0, -d), Vector3(w, h, d), colour, false]]


static func legs(w: float, d: float, top: float, thick: float) -> Array:
	var made := []
	for x: float in [-w + 0.03, w - 0.03 - thick]:
		for z: float in [-d + 0.03, d - 0.03 - thick]:
			made.append(["box", Vector3(x, 0, z), Vector3(x + thick, top, z + thick), DARK, false])
	return made


## A piece from above, as the plan and the object view draw it: the outlines of its parts marked
## for the plan (a sofa's back and arms, a bed's pillows, a plant's leaves), in centimetres about
## its middle, its front down.
static func from_above(kind: String, size_cm: Array) -> Array[PackedVector2Array]:
	var size_m := Vector3(float(size_cm[0]), float(size_cm[2]) if size_cm.size() > 2 else 60.0, float(size_cm[1])) / 100.0
	var outlines: Array[PackedVector2Array] = []
	for part: Array in parts(kind, size_m, Color.WHITE):
		if not part[4]:
			continue
		var from: Vector2 = Vector2(part[1].x, part[1].z) * 100.0
		var to: Vector2 = Vector2(part[2].x, part[2].z) * 100.0
		var outline := PackedVector2Array()
		if part[0] == "cone":
			for step in 13:
				outline.append((from + to) / 2.0 + Vector2.RIGHT.rotated(step / 12.0 * TAU) * (to - from) / 2.0)
		else:
			outline.append_array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y), from])
		outlines.append(outline)
	return outlines
