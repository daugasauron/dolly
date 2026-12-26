# How richly the church is drawn. It begins with all of it (a phone with less) and gives up one thing after the other where the pictures come too
# late, first what nobody sees. It judges by the middle picture of some seconds in which nothing is loaded and no hand works, so a stop counts
# for nothing. What it gave up comes back once there is room, or when giving it up did not help: then it was not the card that was late.
class_name Pace

const ALL := {"scale": 1.0, "mirror": 44, "shade": true, "fog": true, "glow": true}
const GIVEN_UP := [["scale", 0.85], ["mirror", 32], ["scale", 0.75], ["mirror", 20], ["shade", false], ["scale", 0.6], ["glow", false], ["mirror", 0], ["fog", false], ["scale", 0.5]]
const SECONDS := 3.0 # Of pictures that are judged together.
const FEWEST := 0.3 # Of the plants, which go last, and slowly.

var beat := 1000.0 / 60 # Milliseconds a picture may take.
var least := 0 # Things a phone never gets back.
var less := 0
var plants := 1.0
var seen := PackedFloat32Array()
var before := 0.0 # The middle picture when something last helped, or was first given up,
var vain := 0 # and how many things have changed nothing since.
var low := 0.0 # The middle picture just before all was given back to see what that costs,
var held := 0 # and how much had been given up that did help.
var helps := false # That was asked, and it costs too much.
var rest := 0.0 # Seconds until more is tried again.
var pause := 15.0
var blind := 0.0 # Seconds in which nothing is given up, since that did not help.


func now() -> Dictionary:
	return at(less)


static func at(many: int) -> Dictionary:
	var drawn := ALL.duplicate()
	for i in many:
		drawn[GIVEN_UP[i][0]] = GIVEN_UP[i][1]
	return drawn


# A picture of `ms`. True when something is to be drawn otherwise.
func picture(ms: float) -> bool:
	seen.append(ms)
	rest -= ms / 1000
	blind -= ms / 1000
	if seen.size() < 20 or total() < SECONDS * 1000:
		return false
	seen.sort()
	var middle := seen[seen.size() / 2]
	seen.clear()
	if middle > beat * 1.25:
		return blind <= 0 and fewer(middle)
	before = 0
	vain = 0
	low = 0
	helps = helps and less > least
	if middle < beat * 1.08 and rest <= 0:
		return more()
	return false


func total() -> float:
	var sum := 0.0
	for ms in seen:
		sum += ms
	return sum


func fewer(middle: float) -> bool:
	if low:
		helps = middle > low * 1.2
		less = held if helps else least
		low = 0
		rest = 30
		blind = 0.0 if helps and less == GIVEN_UP.size() else 300.0
		return helps
	if not before or middle < before * 0.93:
		before = middle
		vain = 0
	# Also before the first plant goes.
	if vain == 4 or less == GIVEN_UP.size() and not helps:
		low = middle
		held = less - vain if vain == 4 else less
		less = least
		before = 0
		vain = 0
		return true
	vain += 1
	rest = pause
	pause = minf(pause * 1.5, 120)
	if less < GIVEN_UP.size():
		less += 1
	elif plants > FEWEST:
		plants = maxf(FEWEST, plants - 0.1)
	else:
		return false
	return true


func more() -> bool:
	if plants < 1:
		plants = minf(1, plants + 0.1)
	elif less > least:
		less -= 1
	else:
		return false
	return true
