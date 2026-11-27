class_name MenuBackground
extends Control
## Fondo de las pantallas de menú: garaje/taller oscuro con focos, columnas, malla metálica, suelo con resplandor y franja de
## peligro, chispas que suben y un marco de placas con remaches. Dibujado con polígonos y texturas suaves (barato).
## Si existe assets/ui/bg_menu.png se usa esa imagen de fondo (arte propio) con el marco y las chispas por encima.

const CUSTOM_PATH := "res://assets/ui/bg_menu.png"

var _embers: CPUParticles2D
var _custom: Texture2D
var _t := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(CUSTOM_PATH):
		_custom = load(CUSTOM_PATH) as Texture2D


func _ready() -> void:
	_embers = CPUParticles2D.new()
	_embers.amount = 36
	_embers.lifetime = 5.0
	_embers.preprocess = 5.0
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.direction = Vector2(0.15, -1)
	_embers.spread = 20.0
	_embers.initial_velocity_min = 22.0
	_embers.initial_velocity_max = 60.0
	_embers.gravity = Vector2.ZERO
	_embers.scale_amount_min = 0.03
	_embers.scale_amount_max = 0.09
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.7, 0.2, 0.0))
	ramp.add_point(0.15, Color(1.0, 0.6, 0.15, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.25, 0.05, 0.0))
	_embers.color_ramp = ramp
	_embers.texture = UiKit.soft_texture()
	add_child(_embers)
	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if _embers != null:
		_embers.position = Vector2(size.x * 0.5, size.y + 10.0)
		_embers.emission_rect_extents = Vector2(size.x * 0.5, 4.0)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if _custom != null:
		draw_texture_rect(_custom, Rect2(Vector2.ZERO, size), false)
	else:
		_draw_scene(w, h)
	# Marco de placas
	var frame := 12.0
	var fc := Color(0.2, 0.21, 0.25)
	draw_rect(Rect2(0, 0, w, frame), fc)
	draw_rect(Rect2(0, h - frame, w, frame), fc)
	draw_rect(Rect2(0, 0, frame, h), fc)
	draw_rect(Rect2(w - frame, 0, frame, h), fc)
	draw_rect(Rect2(frame, frame, w - frame * 2.0, 2), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(0, 0, w, 2), Color(1, 1, 1, 0.18))
	for p in [Vector2(frame * 0.5, frame * 0.5), Vector2(w - frame * 0.5, frame * 0.5), Vector2(frame * 0.5, h - frame * 0.5), Vector2(w - frame * 0.5, h - frame * 0.5)]:
		draw_circle(p, 4.0, Color(0.06, 0.06, 0.08))
		draw_circle(p - Vector2(0.7, 0.7), 2.6, Color(0.7, 0.72, 0.78))
	# Viñeta
	var vg := UiKit.soft_texture()
	draw_texture_rect(vg, Rect2(-w * 0.25, -h * 0.25, w * 1.5, h * 1.5), false, Color(0, 0, 0, 0.0))
	var edge := Color(0, 0, 0, 0.5)
	draw_rect(Rect2(0, 0, w, h * 0.06), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(0, h * 0.94, w, h * 0.06), edge)


func _draw_scene(w: float, h: float) -> void:
	# Degradado base
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)])
	draw_polygon(poly, PackedColorArray([Color(0.03, 0.05, 0.08), Color(0.03, 0.05, 0.08), Color(0.12, 0.07, 0.05), Color(0.12, 0.07, 0.05)]))
	var glow := UiKit.soft_texture()
	# Focos: azulado arriba a la izquierda, ámbar abajo
	draw_texture_rect(glow, Rect2(-w * 0.1, -h * 0.35, w * 0.7, h * 0.9), false, Color(0.15, 0.45, 0.6, 0.30))
	draw_texture_rect(glow, Rect2(w * 0.45, h * 0.55, w * 0.9, h * 0.7), false, Color(1.0, 0.42, 0.08, 0.28))
	# Columnas / estructura del fondo
	for i in 7:
		var x := w * (0.04 + i * 0.155)
		var cw := w * 0.05
		draw_rect(Rect2(x, 0, cw, h * 0.86), Color(0.05, 0.065, 0.085, 0.85))
		draw_rect(Rect2(x, 0, 3, h * 0.86), Color(0.35, 0.45, 0.55, 0.12))
		for k in 6:
			draw_circle(Vector2(x + cw * 0.5, h * (0.1 + k * 0.14)), 2.2, Color(0.4, 0.45, 0.5, 0.25))
	# Vigas horizontales
	draw_rect(Rect2(0, h * 0.14, w, 10), Color(0.07, 0.08, 0.1, 0.9))
	draw_rect(Rect2(0, h * 0.14, w, 2), Color(0.5, 0.6, 0.7, 0.12))
	# Malla metálica (rombos) en los lados
	var step := 26.0
	var col := Color(0.55, 0.62, 0.7, 0.10)
	for side in 2:
		var x0 := 0.0 if side == 0 else w * 0.76
		var x1 := w * 0.24 if side == 0 else w
		var y := -step
		while y < h:
			draw_line(Vector2(x0, y), Vector2(x1, y + (x1 - x0)), col, 1.0)
			draw_line(Vector2(x0, y + (x1 - x0)), Vector2(x1, y), col, 1.0)
			y += step * 2.0
		# (las líneas cruzadas forman la malla)
	# Suelo oscuro con resplandor y franja de peligro
	draw_rect(Rect2(0, h * 0.86, w, h * 0.14), Color(0.06, 0.05, 0.05, 0.9))
	draw_texture_rect(glow, Rect2(w * 0.1, h * 0.8, w * 0.8, h * 0.3), false, Color(1.0, 0.5, 0.1, 0.22 + 0.03 * sin(_t * 1.6)))
	UiKit.draw_hazard(self, Rect2(12, h - 30, w - 24, 18), Color(0.95, 0.72, 0.1, 0.55), Color(0.08, 0.08, 0.1, 0.8), 18.0)
