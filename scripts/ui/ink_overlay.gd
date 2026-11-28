class_name InkOverlay
extends Control
## Manchas de tinta en pantalla (ítem "tinta"): salpicaduras irregulares con gotas, que se extienden al empezar y se
## desvanecen al acabar el efecto o al limpiarlo un turbo grande (ítem o plataforma de la pista; no el de derrape).


var active := false
var _amount := 0.0      ## 0 = limpia, 1 = tapada del todo
var _alpha := 0.94
var _was_active := false
var _grow := 0.0        ## animación de salpicadura al empezar
var _splats: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_generate()
	set_process(true)


## Cada vez que te manchan sale un patrón distinto: a veces pocas manchas pequeñas (se ve bastante) y otras muchas y grandes.
func _generate() -> void:
	_splats.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var severity := rng.randf_range(0.35, 1.25)
	_alpha = rng.randf_range(0.8, 0.96)
	var count := clampi(roundi(lerpf(3.0, 9.0, (severity - 0.35) / 0.9)), 3, 9)
	for i in count:
		var pts := PackedVector2Array()
		var n := 36
		var h1 := rng.randf_range(2.0, 4.0)
		var h2 := rng.randf_range(5.0, 8.0)
		var p1 := rng.randf() * TAU
		var p2 := rng.randf() * TAU
		for k in n:
			var a := TAU * k / n
			var rad := 1.0 + 0.22 * sin(a * h1 + p1) + 0.12 * sin(a * h2 + p2) + rng.randf_range(-0.04, 0.04)
			pts.append(Vector2(cos(a), sin(a)) * rad)
		var drops: Array[Vector3] = []
		for d in rng.randi_range(4, 8):
			var a := rng.randf() * TAU
			drops.append(Vector3(cos(a) * rng.randf_range(1.3, 1.9), sin(a) * rng.randf_range(1.3, 1.9), rng.randf_range(0.05, 0.16)))
		_splats.append({
			"c": Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.12, 0.88)),
			"r": rng.randf_range(0.09, 0.2) * severity, "pts": pts, "drops": drops, "delay": rng.randf_range(0.0, 0.25),
		})


func _process(delta: float) -> void:
	if active and not _was_active:
		_generate()   # nuevo patrón en cada mancha
		_grow = 0.0
	_was_active = active
	if active:
		_grow = minf(_grow + delta * 3.0, 1.5)
		_amount = minf(_amount + delta * 6.0, 1.0)
	else:
		_amount = maxf(_amount - delta * 1.6, 0.0)   # se desvanece poco a poco
		if _amount <= 0.0:
			_grow = 0.0
	visible = _amount > 0.0
	queue_redraw()


func _draw() -> void:
	var view := size
	var base := minf(view.x, view.y)
	for sp in _splats:
		var g := clampf(_grow - float(sp["delay"]) * 2.0, 0.0, 1.0)
		var ease_g := 1.0 - pow(1.0 - g, 3.0)
		var rad: float = float(sp["r"]) * base * (0.35 + 0.65 * ease_g) * 1.15
		var c: Vector2 = Vector2(sp["c"].x * view.x, sp["c"].y * view.y)
		var col := Color(0.03, 0.02, 0.08, _alpha * _amount)
		var poly := PackedVector2Array()
		for p in sp["pts"]:
			poly.append(c + p * rad)
		draw_colored_polygon(poly, col)
		draw_polyline(poly + PackedVector2Array([poly[0]]), Color(0.12, 0.08, 0.25, 0.5 * _amount), 3.0)
		for d in sp["drops"]:
			var dc := c + Vector2(d.x, d.y) * rad
			draw_circle(dc, d.z * rad * ease_g, col)
		# brillo húmedo
		draw_circle(c + Vector2(-0.3, -0.35) * rad, rad * 0.12, Color(0.5, 0.45, 0.9, 0.25 * _amount))
