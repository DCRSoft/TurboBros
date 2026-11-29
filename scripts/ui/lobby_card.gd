class_name LobbyCard
extends Control
## Tarjeta de un kart del lobby (estilo placa de metal): cabecera de color con "KART N", los jugadores con su icono de
## mando o teclado y su rol, y el equipo abajo. Vacía: pide unirse. Solo dibuja; el modelo es LobbyModel.

var slot := 0
var color := Color(0.5, 0.5, 0.55)
var members: Array[Dictionary] = []   ## [{"kind": Seat.DeviceKind, "name": String, "role": String}]
var team_text := ""                   ## "" = sin equipo
var team_color := Color(0.5, 0.5, 0.55)
var join_text := "Presiona [A] o [ESPACIO]\npara unirte"


func _ready() -> void:
	if TouchControls.enabled:
		join_text = "Toca UNIRSE
para jugar"


func _init() -> void:
	custom_minimum_size = Vector2(250, 250)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_data(p_color: Color, p_members: Array[Dictionary], p_team: String, p_team_color: Color) -> void:
	if p_color == color and p_members == members and p_team == team_text and p_team_color == team_color:
		return
	color = p_color
	members = p_members
	team_text = p_team
	team_color = p_team_color
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var occupied := not members.is_empty()
	var accent := color if occupied else Color(0.38, 0.4, 0.46)
	var r := Rect2(Vector2.ZERO, size)
	# Placa: marco oscuro con biselado
	UiKit.draw_plate(self, r, accent, 22.0)
	# Cabecera con corte diagonal
	var hh := 36.0
	var head := PackedVector2Array([Vector2(3, 3), Vector2(size.x * 0.62, 3), Vector2(size.x * 0.62 + 18, hh), Vector2(3, hh)])
	draw_colored_polygon(head, accent)
	draw_string(font, Vector2(14, hh - 10), "KART %d" % (slot + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	# Cuerpo
	var body := Rect2(10, hh + 8, size.x - 20, size.y - hh - 18 - (34 if occupied else 0))
	draw_rect(body, Color(accent.r * 0.16 + 0.04, accent.g * 0.16 + 0.04, accent.b * 0.16 + 0.05))
	draw_rect(body, Color(0, 0, 0, 0.55), false, 3.0)
	draw_rect(Rect2(body.position + Vector2(0, 0), Vector2(body.size.x, 18)), Color(1, 1, 1, 0.05))
	if not occupied:
		_draw_hatch(body)
		var cx := body.get_center().x
		DeviceIcon.draw_gamepad(self, Vector2(cx - 52, body.position.y + body.size.y * 0.32), 82.0, Color(1, 1, 1, 0.2))
		DeviceIcon.draw_keyboard(self, Vector2(cx + 52, body.position.y + body.size.y * 0.32), 84.0, Color(1, 1, 1, 0.2))
		var lines := join_text.split("\n")
		for i in lines.size():
			draw_string(font, Vector2(body.position.x, body.position.y + body.size.y * 0.6 + i * 22), lines[i], HORIZONTAL_ALIGNMENT_CENTER, body.size.x, 17, Color(0.85, 0.87, 0.92, 0.9))
	else:
		var n := members.size()
		var row_h := body.size.y / n
		for i in n:
			var m := members[i]
			var cy := body.position.y + row_h * (i + 0.5)
			var cx2 := body.get_center().x
			var icon_w := minf(body.size.x * 0.55, row_h * 0.62) if n == 1 else minf(body.size.x * 0.4, row_h * 0.55)
			var icon_c := Vector2(cx2, cy - row_h * 0.12)
			if int(m["kind"]) == Seat.DeviceKind.JOYPAD:
				DeviceIcon.draw_gamepad(self, icon_c, icon_w, Color(0.92, 0.93, 0.97))
			elif int(m["kind"]) == Seat.DeviceKind.TOUCH:
				DeviceIcon.draw_phone(self, icon_c, icon_w, Color(0.92, 0.93, 0.97))
			else:
				DeviceIcon.draw_keyboard(self, icon_c, icon_w, Color(0.92, 0.93, 0.97))
			var name_y := icon_c.y + icon_w * 0.42 + 30.0
			var alias: String = m.get("alias", "")
			var title: String = alias if alias != "" else String(m["name"])
			draw_string_outline(font, Vector2(body.position.x, name_y), title, HORIZONTAL_ALIGNMENT_CENTER, body.size.x, 26, 5, Color(0, 0, 0, 0.9))
			draw_string(font, Vector2(body.position.x, name_y), title, HORIZONTAL_ALIGNMENT_CENTER, body.size.x, 26, Color(1.0, 0.9, 0.5) if alias != "" else Color.WHITE)
			if alias != "" and n == 1:
				draw_string(font, Vector2(body.position.x, name_y + 56), String(m["name"]), HORIZONTAL_ALIGNMENT_CENTER, body.size.x, 14, Color(0.75, 0.78, 0.86))
			var role: String = m["role"]
			if role != "":
				var pill := Rect2(cx2 - 58, name_y + 8, 116, 24)
				var sb := StyleBoxFlat.new()
				sb.bg_color = accent.darkened(0.25)
				sb.set_corner_radius_all(7)
				draw_style_box(sb, pill)
				draw_string(font, pill.position + Vector2(0, 17), role, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 14, Color.WHITE)
		# Pie: equipo
		var pr := Rect2(size.x * 0.5 - 84, size.y - 42, 168, 30)
		var tb := StyleBoxFlat.new()
		tb.bg_color = team_color.darkened(0.45) if team_text != "" else Color(0.2, 0.21, 0.25)
		tb.border_color = team_color if team_text != "" else Color(0.45, 0.47, 0.52)
		tb.set_border_width_all(2)
		tb.set_corner_radius_all(10)
		draw_style_box(tb, pr)
		draw_string(font, pr.position + Vector2(0, 20), team_text if team_text != "" else "SIN EQUIPO", HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 15, Color.WHITE)


## Rayas diagonales suaves (casilla libre).
func _draw_hatch(rect: Rect2) -> void:
	var step := 22.0
	var x := rect.position.x - rect.size.y
	while x < rect.end.x:
		var a := Vector2(x, rect.end.y)
		var b := Vector2(x + rect.size.y, rect.position.y)
		# recorte a la caja
		var a2 := a
		var b2 := b
		if a2.x < rect.position.x:
			a2 = Vector2(rect.position.x, rect.end.y - (rect.position.x - a.x))
		if b2.x > rect.end.x:
			b2 = Vector2(rect.end.x, rect.position.y + (b.x - rect.end.x))
		if a2.y >= rect.position.y and b2.y <= rect.end.y and a2.x <= rect.end.x and b2.x >= rect.position.x:
			draw_line(a2, b2, Color(1, 1, 1, 0.045), 7.0)
		x += step
