# How richly it draws, for cards and hours of several kinds: godot --headless --path . --script test/pace.gd
extends SceneTree

var wrong := 0


func ask(what: String, right: bool, pace: Pace) -> void:
	if not right:
		wrong += 1
	print("right " if right else "WRONG ", what, "  (less %d, plants %.1f)" % [pace.less, pace.plants])


# `cost` says what a picture takes with what is drawn now.
func run(pace: Pace, seconds: float, cost: Callable) -> void:
	var spent := 0.0
	var n := 0
	while spent < seconds * 1000:
		var ms: float = maxf(pace.beat, cost.call(pace)) if n % 90 else 900.0 # And a stop now and then.
		pace.picture(ms)
		spent += ms
		n += 1


func _init() -> void:
	var one := Pace.new()
	run(one, 60, func(_p: Pace) -> float: return 6.0)
	ask("a fast card keeps all, whatever stops there are", one.less == 0 and one.plants == 1, one)
	run(one, 60, func(_p: Pace) -> float: return 26.0)
	run(one, 60, func(_p: Pace) -> float: return 6.0)
	ask("busy processors for a minute, then all is back", one.less == 0 and one.plants == 1, one)
	one = Pace.new()
	run(one, 300, func(_p: Pace) -> float: return 26.0)
	ask("where giving up does not help the plants stay", one.plants == 1 and one.less <= 4, one)
	one = Pace.new()
	run(one, 60, func(p: Pace) -> float: return 38.0 if p.less == 0 else 34.0)
	ask("nor where the first thing helped a little", one.plants == 1 and one.less == 0, one)
	one = Pace.new()
	var began := {"ms": 60.0}
	run(one, 60, func(_p: Pace) -> float:
		began.ms = maxf(36, began.ms - 0.05)
		return began.ms)
	ask("nor where the PC only got less busy meanwhile", one.plants == 1 and one.less == 0, one)
	one = Pace.new()
	run(one, 60, func(p: Pace) -> float: return 6 + 24 * p.now().scale * p.now().scale)
	ask("a slower card gives up what nobody sees", one.less > 0 and one.less < 7 and one.plants == 1, one)
	one = Pace.new()
	run(one, 120, func(p: Pace) -> float: return 100 * p.now().scale * p.now().scale * p.plants)
	ask("a weak one gives up plants too, last", one.less == Pace.GIVEN_UP.size() and one.plants < 1 and one.plants >= Pace.FEWEST, one)
	one = Pace.new()
	one.least = 2
	one.less = 5
	run(one, 200, func(_p: Pace) -> float: return 5.0)
	ask("a phone's best", one.less == 2, one)
	print("PACE wrong: %d" % wrong)
	quit(1 if wrong else 0)
