class_name VoiceLibrary
extends RefCounted
## Voces de los personajes: gritos, quejas y celebraciones cortas sintetizadas por código (propias, sin licencias de
## terceros). Cada personaje tiene su tono y timbre, y cada tipo de reacción tiene 3 variantes.
## Para usar grabaciones reales basta con ponerlas en assets/audio/voices/<personaje>/<tipo>_<1..3>.wav (u .ogg):
## sustituyen a la voz sintetizada.

const KINDS: Array[StringName] = [&"hurt", &"taunt", &"boost", &"crash", &"complain", &"cheer"]
const VARIANTS := 3
const FILES := "res://assets/audio/voices/"
const GAP := 0.035

## personaje -> [tono base (Hz), tamaño de los formantes, timbre]
const VOICES := {
	&"drancr": [135.0, 1.0, "plain"], &"agnelopolus": [158.0, 1.06, "plain"], &"clarstar": [265.0, 1.18, "plain"],
	&"end": [238.0, 1.12, "plain"], &"ferchaos": [172.0, 0.98, "rough"], &"polewar": [112.0, 0.9, "rough"],
	&"brasa": [215.0, 1.05, "rough"], &"fungo": [300.0, 1.3, "plain"], &"gloop": [192.0, 0.85, "wobble"],
	&"grunk": [82.0, 0.74, "rough"], &"huesos": [122.0, 1.12, "rattle"], &"kraki": [102.0, 0.8, "wobble"],
	&"ojon": [325.0, 1.35, "wobble"], &"tornillo": [156.0, 1.0, "robot"], &"xyla": [288.0, 1.22, "plain"],
	&"zorp": [355.0, 1.42, "robot"], &"illidan": [118.0, 0.93, "rough"], &"hit0m1": [262.0, 1.04, "plain"],
	&"chanekill": [305.0, 1.3, "plain"], &"elcris": [94.0, 0.86, "plain"],
	&"elpetr": [150.0, 0.97, "plain"], &"bolizaur": [68.0, 0.66, "roar"],
}
const VOWELS := {"a": [800.0, 1250.0], "e": [500.0, 1900.0], "i": [320.0, 2350.0], "o": [480.0, 880.0], "u": [340.0, 720.0]}
## Cada sílaba: [vocal, duración (s), tono inicial, tono final] (multiplican el tono base).
const PHRASES := {
	&"hurt": [
		[["a", 0.24, 1.5, 0.9]],
		[["a", 0.1, 1.65, 1.45], ["u", 0.18, 1.25, 0.8]],
		[["e", 0.09, 1.5, 1.35], ["o", 0.24, 1.4, 0.75]]],
	&"taunt": [
		[["a", 0.09, 1.2, 1.12], ["a", 0.09, 1.3, 1.2], ["a", 0.15, 1.15, 0.88]],
		[["e", 0.12, 1.0, 1.25], ["e", 0.22, 1.38, 1.18]],
		[["o", 0.1, 1.08, 1.15], ["a", 0.24, 1.45, 1.0]]],
	&"boost": [
		[["i", 0.09, 1.1, 1.4], ["u", 0.36, 1.5, 1.8]],
		[["u", 0.1, 0.9, 1.3], ["o", 0.32, 1.5, 1.2]],
		[["a", 0.13, 1.1, 1.22], ["o", 0.3, 1.3, 1.6]]],
	&"crash": [
		[["u", 0.15, 1.15, 0.7]],
		[["a", 0.08, 1.3, 1.1], ["u", 0.12, 1.0, 0.72]],
		[["o", 0.19, 0.98, 0.62]]],
	&"complain": [
		[["o", 0.48, 1.22, 0.82]],
		[["o", 0.13, 0.95, 1.1], ["e", 0.28, 1.32, 0.88]],
		[["u", 0.15, 0.85, 0.9], ["e", 0.1, 0.9, 0.8], ["o", 0.24, 0.86, 0.68]]],
	&"cheer": [
		[["e", 0.15, 1.2, 1.4], ["i", 0.38, 1.5, 1.65]],
		[["a", 0.14, 1.2, 1.3], ["a", 0.1, 1.36, 1.42], ["o", 0.36, 1.62, 1.3]],
		[["a", 0.09, 1.3, 1.3], ["a", 0.09, 1.46, 1.4], ["e", 0.38, 1.66, 1.45]]],
}

static var _cache := {}


static func profile(character: CharacterData) -> Array:
	if VOICES.has(character.id):
		return VOICES[character.id]
	var base: float = [135.0, 255.0, 190.0][character.gender]
	return [base, 1.0 if character.gender == CharacterData.Gender.MALE else 1.15, "plain"]


static func get_stream(character: CharacterData, kind: StringName, variant: int) -> AudioStream:
	var v := posmod(variant, VARIANTS)
	var key := "%s:%s:%d" % [character.id, kind, v]
	if not _cache.has(key):
		var file := _recorded(character.id, kind, v)
		_cache[key] = file if file != null else SfxLibrary._wav(synth(character, kind, v))
	return _cache[key]


static func _recorded(id: StringName, kind: StringName, v: int) -> AudioStream:
	for ext in ["wav", "ogg"]:
		var path := "%s%s/%s_%d.%s" % [FILES, id, kind, v + 1, ext]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


## Voz sintética: una fuente con armónicos (según el timbre) pasa por dos resonadores que imitan la vocal.
static func synth(character: CharacterData, kind: StringName, variant: int) -> PackedFloat32Array:
	var p := profile(character)
	var f0: float = p[0]
	var size: float = p[1]
	var timbre: String = p[2]
	var rate := float(SfxLibrary.RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s%s%d" % [character.id, kind, variant])
	var out := PackedFloat32Array()
	var phase := 0.0
	var t := 0.0
	var y := [0.0, 0.0, 0.0, 0.0]   # memoria de los dos resonadores
	for syl: Array in PHRASES[kind][variant]:
		var vowel: Array = VOWELS[syl[0]]
		var dur := float(syl[1]) * (1.35 if timbre == "roar" else 1.0)   # los rugidos se alargan
		var n := int(rate * dur)
		var r1 := exp(-PI * 110.0 / rate)
		var r2 := exp(-PI * 170.0 / rate)
		var c1 := 2.0 * r1 * cos(TAU * float(vowel[0]) * size / rate)
		var c2 := 2.0 * r2 * cos(TAU * float(vowel[1]) * size / rate)
		for i in n:
			var k := float(i) / n
			var f := f0 * lerpf(syl[2], syl[3], k) * (1.0 + 0.018 * sin(t * 37.0))
			if timbre == "roar":   # rugido: tono que tiembla despacio
				f *= 1.0 + 0.07 * sin(t * 31.0) + 0.04 * sin(t * 83.0)
			elif timbre == "wobble":
				f *= 1.0 + 0.11 * sin(t * 75.0)
			elif timbre == "robot":
				f = snappedf(f, f0 * 0.18)
			phase = fposmod(phase + f / rate, 1.0)
			var src := (1.0 - 2.0 * phase) * 0.8 + sin(phase * TAU) * 0.3
			if timbre == "robot":
				src = (1.0 if phase < 0.5 else -1.0) * (0.65 + 0.35 * sin(t * TAU * 55.0))
			elif timbre == "rough":
				src = src * (0.72 + 0.28 * sin(t * TAU * f0 * 0.5)) + rng.randf_range(-0.35, 0.35)
			elif timbre == "roar":
				src = src * (0.62 + 0.38 * sin(t * TAU * 31.0)) + rng.randf_range(-0.5, 0.5)
			elif timbre == "rattle":
				src *= 0.25 + 0.75 * absf(sin(t * TAU * 19.0))
			if k < 0.1:
				src += rng.randf_range(-0.7, 0.7) * (1.0 - k * 10.0)   # soplo inicial
			var a: float = src * (1.0 - r1) + c1 * y[0] - r1 * r1 * y[1]
			y[1] = y[0]
			y[0] = a
			var b: float = src * (1.0 - r2) + c2 * y[2] - r2 * r2 * y[3]
			y[3] = y[2]
			y[2] = b
			var env := minf(k * dur / 0.015, 1.0) * minf((1.0 - k) * dur / 0.05, 1.0)
			out.append((a + b * 0.6 + src * 0.03) * env)
			t += 1.0 / rate
		for i in int(rate * GAP):
			out.append(0.0)
	var peak := 0.0001
	for s in out:
		peak = maxf(peak, absf(s))
	for i in out.size():
		out[i] *= 0.72 / peak
	return out
