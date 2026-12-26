# A creature's making as a list: each stroke is where it was looked at from, and the way of the hand as few points in that view. The same
# list gives the same creature, so it is what is kept, undone and sent as a link. What comes in a link is a stranger's: every number is
# read within its own bounds, and a list that has anything else in it is no list at all.
class_name Strokes

enum { PULL, SMOOTH, COLOUR }
const KINDS := [Clay.PULL, Clay.SMOOTH, Clay.PAINT]
const COLOURS: Array[Color] = [Color(0.75, 0.16, 0.08), Color(0.93, 0.62, 0.10), Color(0.10, 0.45, 0.50), Color(0.30, 0.16, 0.42), Color(0.92, 0.88, 0.78), Color(0.08, 0.07, 0.07)]
const VERSION := 1
const MOST := 120 # Strokes,
const LONGEST := 24 # points of one,
const MOST_DABS := 300.0
const ROOM := 6000 # and bytes of all: as a link 8,000 characters.
const FINE := 1024.0 # Of a view's unit, and FAR of the clay's.
const FAR := 512.0
const REACH := 0.26 # A dab's, seen from AWAY; nearer it is finer.
const AWAY := 4.6

var kind := PULL
var colour := 0
var both := true
var from := Vector3i.ZERO
var turned := 0 # Round and up, in 32768ths of half a turn.
var tilted := 0
var points: Array[Vector2i] = []


static func begin(kind_: int, colour_: int, both_: bool, eye: Vector3, way: Vector3) -> Strokes:
	var one := Strokes.new()
	one.kind = kind_
	one.colour = colour_
	one.both = both_
	one.from = Vector3i((eye * FAR).round()).clampi(-32767, 32767)
	one.turned = int(round(atan2(way.x, way.z) / PI * 32767))
	one.tilted = int(round(asin(clampf(way.y, -1, 1)) / PI * 32767))
	return one


# The view: aside, up and ahead.
func view() -> Basis:
	var round_ := turned / 32767.0 * PI
	var up := tilted / 32767.0 * PI
	var ahead := Vector3(sin(round_) * cos(up), sin(up), cos(round_) * cos(up))
	var aside := Vector3(-cos(round_), 0, sin(round_))
	return Basis(aside, aside.cross(ahead), ahead)


# A ray of the hand's as a point in the view.
func point(way: Vector3) -> Vector2i:
	var seen := way * view()
	return Vector2i((Vector2(seen.x, seen.y) / maxf(seen.z, 0.05) * FINE).round()).clampi(-32767, 32767)


func reach() -> float:
	return REACH * clampf((Vector3(from) / FAR).length() / AWAY, 0.35, 1.3)


# The dabs of its way from point `at` on, for Clay.work: one at each eighth of the reach.
func dabs(at := 0) -> Array:
	var made := []
	var seen := view()
	var eye := Vector3(from) / FAR
	var step := reach() / 8 / maxf(eye.length(), 0.5) * FINE
	if kind != PULL:
		step *= 2
	var long := 0.0
	for i in range(1, points.size()):
		long += points[i].distance_to(points[i - 1])
	step = maxf(step, long / MOST_DABS)
	for i in range(at, points.size()):
		var many := maxi(1, ceili(points[i].distance_to(points[i - 1]) / step)) if i else 1
		for k in range(1, many + 1):
			var place := Vector2(points[i - 1]).lerp(points[i], float(k) / many) if i else Vector2(points[0])
			var way := (seen * Vector3(place.x / FINE, place.y / FINE, 1)).normalized()
			made.append([KINDS[kind], i == 0, eye, way, seen.z, reach(), 0.5 if kind == SMOOTH else 0.55, COLOURS[colour], both])
	return made


# As few points as keep the hand's way (Douglas and Peucker), and never more than a stroke may have.
func thin() -> void:
	var loose := 2.0
	var kept := points
	while true:
		kept = thinned(points, loose)
		if kept.size() <= LONGEST:
			break
		loose *= 1.5
	points = kept


static func thinned(way: Array[Vector2i], loose: float) -> Array[Vector2i]:
	if way.size() < 3:
		return way
	var worst := 0.0
	var at := 0
	for i in range(1, way.size() - 1):
		var off := Geometry2D.get_closest_point_to_segment(way[i], way[0], way[-1]).distance_to(way[i])
		if off > worst:
			worst = off
			at = i
	if worst <= loose:
		return [way[0], way[-1]]
	var first := thinned(way.slice(0, at + 1), loose)
	first.pop_back()
	first.append_array(thinned(way.slice(at), loose))
	return first


# Whether the hand's way still fits: a longer one goes on as another stroke.
func full() -> bool:
	return points.size() > 40 and thinned(points, 2.0).size() >= LONGEST


func bytes() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(12)
	out[0] = kind | colour << 2 | int(both) << 5
	for k in 3:
		out.encode_s16(1 + k * 2, from[k])
	out.encode_s16(7, turned)
	out.encode_s16(9, tilted)
	out[11] = points.size()
	var last := Vector2i.ZERO
	for p in points:
		for part: int in [p.x - last.x, p.y - last.y]:
			var left := part << 1 if part >= 0 else (-part << 1) - 1
			while left > 127:
				out.append(left & 127 | 128)
				left >>= 7
			out.append(left)
		last = p
	return out


static func size_of(list: Array) -> int:
	return list.reduce(func(sum: int, one: Strokes) -> int: return sum + one.bytes().size(), 1)


# How many more strokes there is room for: a long one takes the room of several.
static func left(list: Array) -> int:
	return clampi(mini(MOST - list.size(), (ROOM - size_of(list)) / 50), 0, MOST)


static func to_text(list: Array) -> String:
	var all := PackedByteArray([VERSION])
	for one: Strokes in list:
		all.append_array(one.bytes())
	return Marshalls.raw_to_base64(all).replace("+", "-").replace("/", "_").replace("=", "")


# Nothing where the text is not a whole list that this could have written.
static func from_text(text: String) -> Array:
	if text.length() > ROOM * 4 / 3 + 200 or text.length() % 4 == 1:
		return []
	for sign_ in text.to_utf32_buffer().to_int32_array():
		if not (sign_ >= 48 and sign_ <= 57 or sign_ >= 65 and sign_ <= 90 or sign_ >= 97 and sign_ <= 122 or sign_ == 45 or sign_ == 95):
			return []
	var all := Marshalls.base64_to_raw(text.replace("-", "+").replace("_", "/") + "==".left(posmod(-text.length(), 4)))
	if all.size() < 2 or all[0] != VERSION:
		return []
	var list := []
	var at := 1
	while at < all.size():
		if at + 12 > all.size() or list.size() >= MOST:
			return []
		var one := Strokes.new()
		one.kind = all[at] & 3
		one.colour = all[at] >> 2 & 7
		one.both = all[at] >> 5 & 1
		one.from = Vector3i(all.decode_s16(at + 1), all.decode_s16(at + 3), all.decode_s16(at + 5))
		one.turned = all.decode_s16(at + 7)
		one.tilted = all.decode_s16(at + 9)
		var many := all[at + 11]
		if one.kind > COLOUR or one.colour >= COLOURS.size() or all[at] > 63 or many < 1 or many > LONGEST or absi(one.tilted) > 16384 or one.from.length() > 12 * FAR or one.from.length() < FAR / 2:
			return []
		at += 12
		var last := Vector2i.ZERO
		for i in many:
			for axis in 2:
				var part := 0
				for k in 3:
					if at >= all.size():
						return []
					part |= (all[at] & 127) << 7 * k
					at += 1
					if all[at - 1] < 128:
						break
					if k == 2:
						return []
				last[axis] += part >> 1 if part & 1 == 0 else -(part >> 1) - 1
			if absi(last.x) > 4 * FINE or absi(last.y) > 4 * FINE:
				return []
			one.points.append(last)
		list.append(one)
	return list
