class_name DeviceIcon
extends RefCounted
## Iconos vectoriales de mando y teclado (se dibujan en cualquier Control con sus propias llamadas _draw).


## Mando centrado en "c", de ancho "w".
static func draw_gamepad(ctl: CanvasItem, c: Vector2, w: float, col: Color) -> void:
	var h := w * 0.62
	var dark := Color(col.r * 0.25, col.g * 0.25, col.b * 0.28, col.a)
	# Cuerpo y agarres
	ctl.draw_circle(c + Vector2(-w * 0.34, h * 0.18), h * 0.36, col)
	ctl.draw_circle(c + Vector2(w * 0.34, h * 0.18), h * 0.36, col)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(h * 0.3))
	ctl.draw_style_box(sb, Rect2(c + Vector2(-w * 0.44, -h * 0.42), Vector2(w * 0.88, h * 0.7)))
	# Cruceta
	var dp := c + Vector2(-w * 0.27, -h * 0.02)
	ctl.draw_rect(Rect2(dp + Vector2(-w * 0.075, -w * 0.02), Vector2(w * 0.15, w * 0.04)), dark)
	ctl.draw_rect(Rect2(dp + Vector2(-w * 0.02, -w * 0.075), Vector2(w * 0.04, w * 0.15)), dark)
	# Palanca derecha y botones
	ctl.draw_circle(c + Vector2(w * 0.12, h * 0.16), w * 0.06, dark)
	var bc := c + Vector2(w * 0.28, -h * 0.06)
	for o in [Vector2(0, -0.1), Vector2(0, 0.1), Vector2(-0.1, 0), Vector2(0.1, 0)]:
		ctl.draw_circle(bc + o * w * 0.5, w * 0.035, dark)
	ctl.draw_circle(c + Vector2(-w * 0.12, h * 0.16), w * 0.06, dark)


## Teléfono apaisado centrado en "c", de ancho "w".
static func draw_phone(ctl: CanvasItem, c: Vector2, w: float, col: Color) -> void:
	var h := w * 0.54
	var dark := Color(col.r * 0.25, col.g * 0.25, col.b * 0.28, col.a)
	var body := StyleBoxFlat.new()
	body.bg_color = col
	body.set_corner_radius_all(int(h * 0.16))
	var rect := Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	ctl.draw_style_box(body, rect)
	ctl.draw_rect(rect.grow_individual(-w * 0.1, -h * 0.09, -w * 0.1, -h * 0.09), dark)
	ctl.draw_circle(c + Vector2(-w * 0.2, h * 0.1), w * 0.075, col)
	ctl.draw_circle(c + Vector2(w * 0.2, h * 0.12), w * 0.05, col)
	ctl.draw_circle(c + Vector2(w * 0.29, -h * 0.06), w * 0.035, col)


## Teclado centrado en "c", de ancho "w".
static func draw_keyboard(ctl: CanvasItem, c: Vector2, w: float, col: Color) -> void:
	var h := w * 0.52
	var dark := Color(col.r * 0.25, col.g * 0.25, col.b * 0.28, col.a)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(h * 0.12))
	var rect := Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	ctl.draw_style_box(sb, rect)
	var cols := 9
	var rows := 3
	var pad := w * 0.06
	var kw := (w - pad * 2.0) / cols
	var kh := (h - pad * 2.0) / (rows + 0.6)
	for r in rows:
		for k in cols:
			ctl.draw_rect(Rect2(rect.position + Vector2(pad + k * kw + kw * 0.12, pad + r * kh + kh * 0.14), Vector2(kw * 0.76, kh * 0.72)), dark)
	# Barra espaciadora
	ctl.draw_rect(Rect2(rect.position + Vector2(pad + kw * 2.0, pad + rows * kh + kh * 0.1), Vector2(kw * 5.0, kh * 0.5)), dark)
