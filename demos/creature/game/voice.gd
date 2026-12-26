# A creature's voice, made from how it is built: a throat that hums, a mouth that opens. SIZE is its body's, 1 for the beast as it
# began: a large one is deep and slow. THIN goes from 0, short legs, a rough growl, to 1, long ones, a clear call.
const RATE := 22050


static func call_of(size: float, thin: float, seed: int, asks: bool) -> AudioStreamWAV:
	var chance := RandomNumberGenerator.new()
	chance.seed = seed
	var tone := 105.0 * pow(size, -1.1) * lerpf(0.8, 2.3, thin)
	var long := lerpf(1.25, 0.8, thin) * sqrt(size) * (0.75 if asks else 1.0)
	var count := int(long * RATE)
	var bend := chance.randf_range(0.12, 0.3) * (1.0 if asks else -1.0) # A question goes up, an answer down.
	var throat := pow(size, -0.8)
	var phase := 0.0
	var first := Vector2.ZERO
	var second := Vector2.ZERO
	var loudest := 0.001
	var sound := PackedFloat32Array()
	sound.resize(count)
	for i in count:
		var t := float(i) / count
		var now := tone * (1 + bend * (t * 2 - 1) + 0.18 * sin(PI * t) + 0.012 * sin(i * TAU * 5.5 / RATE))
		phase += now / RATE
		if phase >= 1:
			phase -= 1 + chance.randf_range(-0.05, 0.05) * (1 - thin) # Rough: no two beats alike.
		var beat := pow(1 - clampf(phase, 0, 1), 3) - 0.25 + chance.randf_range(-0.06, 0.06)
		var open := smoothstep(0.1, 0.45, t) * smoothstep(1.0, 0.7, t)
		first = ring(first, beat, lerpf(260, 640, open) * throat, 0.985)
		second = ring(second, beat, lerpf(800, 1250, open) * throat, 0.975)
		var rattle := 1 - (1 - thin) * 0.45 * (0.5 + 0.5 * sin(i * TAU * 27 / RATE))
		sound[i] = (first.x + second.x * 0.55) * rattle * smoothstep(0, 0.08, t) * smoothstep(1, 0.72, t)
		loudest = maxf(loudest, absf(sound[i]))
	return wave_of(sound, loudest)


static func wave_of(sound: PackedFloat32Array, loudest: float) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(sound.size() * 2)
	for i in sound.size():
		bytes.encode_s16(i * 2, int(sound[i] / loudest * 26000))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made


# A foot into shallow water: a short rush, and a few bubbles that ring as they close.
static func step_in_water() -> AudioStreamWAV:
	var chance := RandomNumberGenerator.new()
	chance.seed = 7
	var sound := PackedFloat32Array()
	sound.resize(int(0.4 * RATE))
	var rush := Vector2.ZERO
	var loudest := 0.001
	for i in sound.size():
		var t := float(i) / RATE
		rush = ring(rush, chance.randf_range(-1, 1), lerpf(1500, 600, t / 0.4), 0.93)
		sound[i] = rush.x * smoothstep(0, 0.012, t) * exp(-t * 14)
	for bubble in 6:
		var from := chance.randf_range(0.03, 0.25)
		var pitch := chance.randf_range(500, 1300)
		for i in range(int(from * RATE), sound.size()):
			var t := float(i) / RATE - from
			sound[i] += 0.12 * sin(TAU * pitch * t * (1 + 2 * t)) * exp(-t * 45)
	for value in sound:
		loudest = maxf(loudest, absf(value))
	return wave_of(sound, loudest)


# Wind in a ruin: six seconds that end as they begin.
static func wind() -> AudioStreamWAV:
	var chance := RandomNumberGenerator.new()
	chance.seed = 11
	var count := 6 * RATE
	var over := RATE # The second in which the end goes over into the beginning.
	var sound := PackedFloat32Array()
	sound.resize(count + over)
	var low := Vector2.ZERO
	var high := Vector2.ZERO
	var loudest := 0.001
	for i in sound.size():
		var t := float(i) / RATE
		var by := chance.randf_range(-1, 1)
		low = ring(low, by, 210 + 60 * sin(t * TAU / 3), 0.985)
		high = ring(high, by, 520 + 120 * sin(t * TAU / 2 + 1), 0.99)
		sound[i] = low.x * (1 + 0.4 * sin(t * TAU / 6)) + high.x * 0.35 * (1 + sin(t * TAU / 3 + 2))
	for i in over:
		var t := float(i) / over
		sound[i] = sound[i] * sqrt(t) + sound[count + i] * sqrt(1 - t)
	sound.resize(count)
	for value in sound:
		loudest = maxf(loudest, absf(value))
	var made := wave_of(sound, loudest)
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = count
	return made


# Crickets: three of them, each with its own pitch and beat; four seconds that end as they begin.
static func crickets() -> AudioStreamWAV:
	var sound := PackedFloat32Array()
	sound.resize(4 * RATE)
	for one in [[4300.0, 8, 0.0, 1.0], [4750.0, 6, 0.21, 0.5], [3900.0, 5, 0.37, 0.35]]:
		for i in sound.size():
			var t := float(i) / RATE
			var beat: float = fposmod(t * one[1] / 4.0 + one[2], 1.0) * 4.0 / one[1] # Seconds since its call began.
			if beat < 0.16:
				sound[i] += one[3] * sin(TAU * one[0] * t) * pow(sin(PI * fmod(beat, 0.04) / 0.04), 2)
	var made := wave_of(sound, 1.85)
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = sound.size()
	return made


# A resonance at PITCH: its last two values in, its new ones out.
static func ring(last: Vector2, by: float, pitch: float, holds: float) -> Vector2:
	return Vector2(by * (1 - holds) + 2 * holds * cos(TAU * pitch / RATE) * last.x - holds * holds * last.y, last.x)
