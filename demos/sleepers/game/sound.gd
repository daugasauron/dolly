extends Node
## What one hears: the wind and the sea, the walker's feet and wings, and the song, a voice more for each sleeper that is awake.
## The files are sounds/make.py's. It begins with the first key, click or finger.

const DIRECTORY := "/usr/share/sleepers/baked"

var loops := {}
var begun := false
var turn := 0


func start() -> void:
	begun = true
	for name in ["sea", "wind", "ground", "tortoise", "flowers"]:
		var stream := read(name)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = stream.data.size() / 2
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = -60.0
		add_child(player)
		loops[name] = player
	# All at once, so that the voices stay one song.
	for name: String in loops:
		loops[name].play()


func read(name: String) -> AudioStreamWAV:
	var file := FileAccess.get_file_as_bytes("%s/%s.wav" % [DIRECTORY, name])
	if file.is_empty():
		OS.crash("%s.wav cannot be read" % name)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = file.decode_u32(24)
	stream.data = file.slice(44)
	return stream


func loud(name: String, wanted: float, delta: float, slow := 1.5) -> void:
	if begun:
		var now := db_to_linear(loops[name].volume_db)
		loops[name].volume_db = linear_to_db(maxf(lerpf(now, wanted, 1.0 - exp(-delta / slow)), 0.001))


var kept := {}


func once(name: String, how_loud := 1.0, pitch := 1.0) -> void:
	if not begun:
		return
	if not kept.has(name):
		kept[name] = read(name)
	var player := AudioStreamPlayer.new()
	player.stream = kept[name]
	player.volume_db = linear_to_db(how_loud)
	player.pitch_scale = pitch
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
