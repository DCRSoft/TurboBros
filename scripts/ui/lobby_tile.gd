class_name LobbyTile
extends Control
## Casilla de opción del lobby (BOTS, VUELTAS, FUEGO AMIGO, PARRILLA): pista de control arriba, título de color, valor
## grande y subtítulo. Si "toggle" no es null muestra un interruptor (activado/desactivado).

var title := ""
var hint := ""
var value := ""
var sub := ""
var color := Color(0.6, 0.62, 0.68)
var toggle: Variant = null   ## null = sin interruptor; true/false = encendido/apagado


func _init() -> void:
	custom_minimum_size = Vector2(200, 150)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_data(p_title: String, p_hint: String, p_value: String, p_sub: String, p_color: Color, p_toggle: Variant = null) -> void:
	if p_title == title and p_hint == hint and p_value == value and p_sub == sub and p_color == color and p_toggle == toggle:
		return
	title = p_title
	hint = p_hint
	value = p_value
	sub = p_sub
	color = p_color
	toggle = p_toggle
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, 14), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color(0.78, 0.8, 0.86))
	var r := Rect2(0, 20, size.x, size.y - 20)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.13, 0.14, 0.17)
	plate.set_border_width_all(3)
	plate.border_color = Color(0.42, 0.44, 0.5)
	plate.set_corner_radius_all(10)
	draw_style_box(plate, r)
	var head := StyleBoxFlat.new()
	head.bg_color = color
	head.set_corner_radius_all(6)
	draw_style_box(head, Rect2(10, 26, size.x - 20, 26))
	draw_string(font, Vector2(10, 46), title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 20, 19, Color.WHITE)
	var well := StyleBoxFlat.new()
	well.bg_color = color.darkened(0.55)
	well.border_color = color.darkened(0.2)
	well.set_border_width_all(2)
	well.set_corner_radius_all(8)
	draw_style_box(well, Rect2(14, 58, size.x - 28, size.y - 70))
	var lines := value.split("\n")
	var top := 58.0
	var area := size.y - 70.0
	if lines.size() == 1:
		var by := top + area * (0.52 if sub == "" and toggle == null else 0.42)
		draw_string(font, Vector2(14, by), value, HORIZONTAL_ALIGNMENT_CENTER, size.x - 28, 32, Color.WHITE)
	else:
		for i in lines.size():
			draw_string(font, Vector2(14, top + area * 0.4 + i * 30), lines[i], HORIZONTAL_ALIGNMENT_CENTER, size.x - 28, 28, Color.WHITE)
	if sub != "":
		draw_string(font, Vector2(14, top + area - 12), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x - 28, 14, Color(0.85, 0.87, 0.92, 0.9))
	if toggle != null:
		var on: bool = toggle
		var pill := Rect2(size.x * 0.5 - 52, top + area - 30, 104, 22)
		var pb := StyleBoxFlat.new()
		pb.bg_color = Color(0.95, 0.55, 0.1) if on else Color(0.25, 0.26, 0.3)
		pb.set_corner_radius_all(11)
		draw_style_box(pb, pill)
		draw_string(font, pill.position + Vector2(0, 16), "ACTIVADO" if on else "APAGADO", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 13, Color.WHITE)
	for p in [Vector2(8, 28), Vector2(size.x - 8, 28), Vector2(8, size.y - 8), Vector2(size.x - 8, size.y - 8)]:
		draw_circle(p, 2.6, Color(0.5, 0.52, 0.58))
