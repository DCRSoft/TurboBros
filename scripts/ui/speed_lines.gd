class_name SpeedLines
extends Control
## Líneas de velocidad en los bordes de la pantalla: aparecen al ir muy rápido y con el turbo (solo calidad Media y Alta).

var kart: Kart

var _phase := PackedFloat32Array()
var _angle := PackedFloat32Array()
var _t := 0.0
var _intensity := 0.0

const LINES := 34


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in LINES:
		_phase.append(rng.randf())
		_angle.append(rng.randf() * TAU)


func _process(delta: float) -> void:
	if kart == null or not is_instance_valid(kart):
		return
	var ratio := absf(kart.forward_speed) / maxf(kart.stats.max_speed, 1.0)
	var target := clampf((ratio - 0.85) / 0.5, 0.0, 1.0)
	if kart.is_boosting():
		target = maxf(target, 0.8)
	_intensity = lerpf(_intensity, target, clampf(delta * 6.0, 0.0, 1.0))
	_t += delta
	if _intensity > 0.02:
		queue_redraw()
	elif _intensity > 0.0:
		_intensity = 0.0
		queue_redraw()


func _draw() -> void:
	if _intensity <= 0.02:
		return
	var c := size * 0.5
	var radius := size.length() * 0.5
	for i in LINES:
		var ph := fposmod(_t * 2.4 + _phase[i], 1.0)
		var dir := Vector2(cos(_angle[i]), sin(_angle[i]))
		var r0 := radius * (0.5 + 0.4 * ph)
		var r1 := r0 + radius * 0.14 * (0.4 + _intensity)
		draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, 0.34 * _intensity * (1.0 - ph)), 2.0)
