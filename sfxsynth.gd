extends RefCounted
## The original sound pack (2026-11-30): every sound is made here from plain waves when the window starts, so
## the release ships no audio files and owes no licenses. 22,050 Hz mono, 16-bit. About 0.1 s to build.
## build() -> {event name: AudioStreamWAV}. Events are listed in sfx.gd.

const RATE := 22050
static var _rng := RandomNumberGenerator.new()


static func build() -> Dictionary:
	_rng.seed = 20261130
	var out := {}
	var b: PackedFloat32Array

	# Gate rings: three rising shimmer notes, a soft whoosh, sparkle pips (gate out: the same, falling)
	b = _buf(1.0)
	for i in 3:
		_tone(b, i * 0.11, 0.5, [523.0, 659.0, 784.0][i], [540.0, 680.0, 810.0][i], "sine", 0.22, 0.01, 0.01)
	_tone(b, 0.0, 0.55, 400.0, 3200.0, "lnoise", 0.14, 0.2)
	for i in 4:
		_tone(b, 0.38 + i * 0.1, 0.06, [2093.0, 2637.0, 3136.0, 2637.0][i], 0.0, "sine", 0.1, 0.002)
	out["gate_in"] = _wav(b)
	b = _buf(0.85)
	for i in 3:
		_tone(b, i * 0.1, 0.45, [784.0, 659.0, 523.0][i], [760.0, 630.0, 490.0][i], "sine", 0.2, 0.01, 0.01)
	_tone(b, 0.0, 0.55, 3200.0, 300.0, "lnoise", 0.13, 0.05)
	out["gate_out"] = _wav(b)

	# The monster's Rift Gate: a noise swell, a low warble, a few data glitches
	b = _buf(1.0)
	_tone(b, 0.0, 0.75, 180.0, 1600.0, "lnoise", 0.3, 0.3)
	_tone(b, 0.05, 0.8, 110.0, 70.0, "sine", 0.28, 0.05, 0.08, 9.0)
	for at in [0.52, 0.58, 0.67, 0.71]:
		_tone(b, at, 0.018, 1800.0, 1700.0, "square", 0.07, 0.001)
	out["spawn"] = _wav(b)

	# Moves: Ranger's shot, Attacker's slash, Claude's bolt, Healer's chant
	b = _buf(0.2)
	_tone(b, 0.0, 0.13, 260.0, 110.0, "saw", 0.3, 0.001)
	_tone(b, 0.0, 0.02, 3000.0, 1000.0, "noise", 0.3, 0.001)
	out["shot"] = _wav(b)
	b = _buf(0.22)
	_tone(b, 0.0, 0.16, 6500.0, 1400.0, "lnoise", 0.24, 0.003)
	_tone(b, 0.0, 0.08, 900.0, 380.0, "square", 0.06, 0.001)
	out["slash"] = _wav(b)
	b = _buf(0.2)
	_tone(b, 0.0, 0.14, 1400.0, 340.0, "square", 0.15, 0.001)
	_tone(b, 0.0, 0.05, 2200.0, 2100.0, "sine", 0.1, 0.001)
	out["bolt"] = _wav(b)
	b = _buf(0.55)
	_tone(b, 0.0, 0.5, 220.0, 222.0, "sine", 0.24, 0.09, 0.02, 5.0)
	_tone(b, 0.03, 0.47, 330.0, 333.0, "sine", 0.12, 0.1, 0.02, 5.5)
	out["chant"] = _wav(b)

	# Blows taken: a thud, and the crunch with a glitch when the monster hits back (an error)
	b = _buf(0.18)
	_tone(b, 0.0, 0.15, 110.0, 45.0, "sine", 0.55, 0.002)
	_tone(b, 0.0, 0.05, 800.0, 200.0, "lnoise", 0.2, 0.001)
	out["thud"] = _wav(b)
	b = _buf(0.32)
	_tone(b, 0.0, 0.22, 140.0, 60.0, "square", 0.22, 0.002)
	_tone(b, 0.0, 0.13, 1.0, 1.0, "noise", 0.3, 0.001)
	for at in [0.08, 0.15]:
		_tone(b, at, 0.016, 1900.0, 1900.0, "square", 0.09, 0.001)
	out["crunch"] = _wav(b)

	# Tests: heal chime / low buzz
	b = _buf(0.65)
	for i in 4:
		_tone(b, i * 0.08, 0.22, [523.0, 659.0, 784.0, 1047.0][i], 0.0, "tri", 0.24, 0.004)
	out["heal"] = _wav(b)
	b = _buf(0.36)
	_tone(b, 0.0, 0.3, 110.0, 108.0, "square", 0.14, 0.005)
	_tone(b, 0.0, 0.3, 116.0, 113.0, "square", 0.1, 0.005)
	out["buzz"] = _wav(b)

	# VICTORY fanfare / RETREAT fall
	b = _buf(1.35)
	for i in 3:
		_tone(b, i * 0.12, 0.13, [523.0, 659.0, 784.0][i], 0.0, "square", 0.13, 0.003)
	_tone(b, 0.38, 0.9, 1047.0, 0.0, "square", 0.13, 0.005, 0.008, 6.0)
	_tone(b, 0.38, 0.9, 784.0, 0.0, "tri", 0.12, 0.005)
	_tone(b, 0.38, 0.9, 523.0, 0.0, "tri", 0.1, 0.005)
	out["victory"] = _wav(b)
	b = _buf(0.75)
	_tone(b, 0.0, 0.26, 392.0, 0.0, "tri", 0.26, 0.005)
	_tone(b, 0.26, 0.45, 262.0, 250.0, "tri", 0.26, 0.005)
	out["retreat"] = _wav(b)

	# Data Siphon: a rising sweep, then a shatter
	b = _buf(1.55)
	_tone(b, 0.0, 1.1, 200.0, 1600.0, "sine", 0.2, 0.05, 0.02, 11.0)
	_tone(b, 0.0, 1.1, 300.0, 5000.0, "lnoise", 0.12, 0.5)
	_tone(b, 1.08, 0.35, 1.0, 1.0, "noise", 0.32, 0.001)
	for i in 5:
		_tone(b, 1.1 + i * 0.05, 0.05, 2600.0 + 400.0 * i, 0.0, "sine", 0.08, 0.001)
	out["drain"] = _wav(b)

	# +EXP coin, LEVEL UP fanfare
	b = _buf(0.26)
	_tone(b, 0.0, 0.07, 988.0, 0.0, "square", 0.13, 0.001)
	_tone(b, 0.07, 0.17, 1319.0, 0.0, "square", 0.13, 0.001)
	out["exp"] = _wav(b)
	b = _buf(1.7)
	for i in 6:
		_tone(b, i * 0.07, 0.11, [523.0, 659.0, 784.0, 1047.0, 1319.0, 1568.0][i], 0.0, "square", 0.15, 0.002)
	for f in [1047.0, 1319.0, 1568.0]:
		_tone(b, 0.48, 1.15, f, 0.0, "tri", 0.14, 0.01, 0.006, 5.0)
	out["levelup"] = _wav(b)

	# Needs you: a two-tone ping; the urgent one at 15 min, quicker and higher
	b = _buf(0.48)
	_tone(b, 0.0, 0.16, 880.0, 0.0, "sine", 0.32, 0.003)
	_tone(b, 0.17, 0.28, 1175.0, 0.0, "sine", 0.32, 0.003)
	out["needs"] = _wav(b)
	b = _buf(0.62)
	_tone(b, 0.0, 0.1, 1175.0, 0.0, "sine", 0.32, 0.002)
	_tone(b, 0.14, 0.1, 1175.0, 0.0, "sine", 0.32, 0.002)
	_tone(b, 0.28, 0.3, 1568.0, 0.0, "sine", 0.34, 0.002)
	out["needs_urgent"] = _wav(b)

	# Restored (a limit reset): an upward glissando into a bright chord, with sparkles
	b = _buf(1.45)
	_tone(b, 0.0, 0.6, 400.0, 1600.0, "sine", 0.15, 0.02)
	for f in [784.0, 988.0, 1175.0]:
		_tone(b, 0.5, 0.9, f, 0.0, "tri", 0.12, 0.01, 0.005, 5.0)
	for i in 6:
		_tone(b, 0.55 + i * 0.12, 0.05, [2349.0, 2794.0, 3136.0][i % 3], 0.0, "sine", 0.07, 0.002)
	out["restore"] = _wav(b)

	# UI: page click, mini toggle
	b = _buf(0.05)
	_tone(b, 0.0, 0.03, 1800.0, 1500.0, "sine", 0.16, 0.001)
	out["click"] = _wav(b)
	b = _buf(0.1)
	_tone(b, 0.0, 0.08, 1200.0, 1800.0, "sine", 0.15, 0.002)
	out["mini"] = _wav(b)

	# Campfire crackle: a 4 s loop of low rumble and random pops
	b = _buf(4.0)
	var brown := 0.0
	for i in b.size():
		brown = clampf(brown * 0.995 + _rng.randf_range(-1.0, 1.0) * 0.02, -1.0, 1.0)
		b[i] += brown * 0.25
	for p in 70:
		_tone(b, _rng.randf_range(0.0, 3.95), _rng.randf_range(0.004, 0.02), 1.0, 1.0, "noise", _rng.randf_range(0.1, 0.45), 0.0005)
	var amb := _wav(b)
	amb.loop_mode = AudioStreamWAV.LOOP_FORWARD
	amb.loop_end = b.size()
	out["crackle"] = amb
	return out


static func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	return b


## Adds one tone to b, starting t0 s in. f0 -> f1 slides exponentially (f1 0 = hold). Waves: sine, square, saw, tri,
## noise (white), lnoise (noise through a low-pass whose cutoff slides f0 -> f1). Envelope: attack, then a decay
## to silence at the end. vib: vibrato depth (fraction of the pitch) at vib_hz.
static func _tone(b: PackedFloat32Array, t0: float, dur: float, f0: float, f1: float, wave: String, vol: float, attack: float, vib := 0.0, vib_hz := 6.0) -> void:
	var n0 := int(t0 * RATE)
	var n := int(dur * RATE)
	var ph := 0.0
	var lp := 0.0
	var end_f := f1 if f1 > 0.0 else f0
	for i in n:
		var idx := n0 + i
		if idx >= b.size():
			break
		var k := float(i) / float(n)
		var f := f0 * pow(end_f / f0, k)
		if vib > 0.0:
			f *= 1.0 + vib * sin(TAU * vib_hz * float(i) / RATE)
		ph = fmod(ph + f / RATE, 1.0)
		var v := 0.0
		match wave:
			"sine":
				v = sin(TAU * ph)
			"square":
				v = 1.0 if ph < 0.5 else -1.0
			"saw":
				v = 2.0 * ph - 1.0
			"tri":
				v = 4.0 * absf(ph - 0.5) - 1.0
			"noise":
				v = _rng.randf_range(-1.0, 1.0)
			"lnoise":
				var a := 1.0 - exp(-TAU * f / RATE)
				lp += a * (_rng.randf_range(-1.0, 1.0) - lp)
				v = lp * 2.0
		var env := minf(1.0, float(i) / maxf(1.0, attack * RATE)) * pow(1.0 - k, 1.6)
		b[idx] += v * vol * env


## Float samples -> a 16-bit AudioStreamWAV, scaled down if it would clip.
static func _wav(b: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.0
	for x in b:
		peak = maxf(peak, absf(x))
	var g := 0.9 / peak if peak > 0.9 else 1.0
	var bytes := PackedByteArray()
	bytes.resize(b.size() * 2)
	for i in b.size():
		bytes.encode_s16(i * 2, int(clampf(b[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w
