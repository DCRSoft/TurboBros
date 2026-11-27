class_name UiKit
extends RefCounted
## Estilo visual de los menús: placas de metal (acero cepillado con biselado y remaches), botones, fondo de escenario y un
## tema global para que Button/Label/PanelContainer salgan con ese aspecto sin tocar cada pantalla. Todo se genera por
## código (sin descargas). Si existe assets/ui/bg_menu.png se usa como fondo en vez del escenario dibujado.

static var _plate_tex: ImageTexture
static var _soft_tex: GradientTexture2D
static var _theme: Theme

const STEEL := Color(0.30, 0.31, 0.35)
const ORANGE := Color(1.0, 0.55, 0.12)


## Textura de placa (96x96, para 9 divisiones con margen 22): degradado, grano cepillado, bordes biselados y remaches.
static func plate_texture() -> ImageTexture:
	if _plate_tex != null:
		return _plate_tex
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var row_noise := PackedFloat32Array()
	for y in n:
		row_noise.append(rng.randf_range(-0.02, 0.02))
	for y in n:
		var t := float(y) / (n - 1)
		var base := lerpf(0.34, 0.15, t)
		for x in n:
			var v := base + row_noise[y] + rng.randf_range(-0.012, 0.012)
			var c := Color(v, v * 1.02, v * 1.08, 1.0)
			# Bordes: luz arriba/izquierda, sombra abajo/derecha, línea oscura interior
			var edge := mini(mini(x, n - 1 - x), mini(y, n - 1 - y))
			if edge < 2:
				c = c.lightened(0.28) if (x < 2 or y < 2) else c.darkened(0.55)
			elif edge == 2:
				c = c.darkened(0.45)
			elif edge == 3 and y < n / 2:
				c = c.lightened(0.08)
			img.set_pixel(x, y, c)
	# Remaches en las cuatro esquinas
	for p in [Vector2i(11, 11), Vector2i(n - 12, 11), Vector2i(11, n - 12), Vector2i(n - 12, n - 12)]:
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var d := Vector2(dx, dy).length()
				if d <= 4.2:
					var col := Color(0.07, 0.07, 0.09) if d > 3.0 else Color(0.62, 0.64, 0.7).lerp(Color(0.3, 0.31, 0.35), clampf((d + (dx + dy) * 0.08) / 3.0, 0.0, 1.0))
					img.set_pixel(p.x + dx, p.y + dy, col)
	img.generate_mipmaps()
	_plate_tex = ImageTexture.create_from_image(img)
	return _plate_tex


## Placa 9-slice tintada (modulate) con el acento indicado: blanco = acero neutro.
static func plate(tint := Color.WHITE, margin := 22) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = plate_texture()
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.content_margin_left = margin * 0.6
	sb.content_margin_right = margin * 0.6
	sb.content_margin_top = margin * 0.45
	sb.content_margin_bottom = margin * 0.45
	sb.modulate_color = tint
	return sb


## Estilo de un elemento de menú: normal (acero oscuro) o seleccionado (naranja encendido).
static func item_style(selected: bool) -> StyleBoxTexture:
	return plate(Color(1.9, 1.05, 0.45) if selected else Color(0.78, 0.8, 0.86), 20)


static func soft_texture() -> GradientTexture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(1.0, 0.5)
		_soft_tex.width = 128
		_soft_tex.height = 128
	return _soft_tex


## Rectángulo con las esquinas cortadas en diagonal (cut = tamaño del corte; las de arriba-derecha y abajo-izquierda).
static func chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		r.position + Vector2(0, 0), r.position + Vector2(r.size.x - cut, 0), r.position + Vector2(r.size.x, cut),
		r.position + Vector2(r.size.x, r.size.y), r.position + Vector2(cut, r.size.y), r.position + Vector2(0, r.size.y - cut)])


## Placa dibujada con polígonos: degradado vertical, borde de color, brillo superior y remaches. Para los widgets que se
## dibujan a mano (tarjetas y casillas del lobby).
static func draw_plate(ctl: CanvasItem, r: Rect2, accent: Color, cut := 14.0, lit := false) -> void:
	var poly := chamfer(r, cut)
	var top := Color(0.30, 0.31, 0.36)
	var bot := Color(0.12, 0.13, 0.16)
	if lit:
		top = accent.darkened(0.35)
		bot = accent.darkened(0.7)
	var cols := PackedColorArray()
	for p in poly:
		cols.append(top.lerp(bot, clampf((p.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)))
	ctl.draw_polygon(poly, cols)
	# Borde exterior oscuro y marco de color
	var outline := PackedVector2Array(poly)
	outline.append(poly[0])
	ctl.draw_polyline(outline, Color(0.03, 0.03, 0.05), 5.0)
	ctl.draw_polyline(outline, accent, 2.5)
	# Brillo del canto superior
	ctl.draw_line(r.position + Vector2(5, 4), r.position + Vector2(r.size.x - cut - 2, 4), Color(1, 1, 1, 0.22), 1.5)
	for p in [r.position + Vector2(9, 9), r.position + Vector2(r.size.x - cut - 6, 9), r.position + Vector2(9, r.size.y - cut - 2), r.position + Vector2(r.size.x - 9, r.size.y - 9)]:
		ctl.draw_circle(p, 3.6, Color(0.05, 0.05, 0.07))
		ctl.draw_circle(p - Vector2(0.6, 0.6), 2.3, Color(0.66, 0.68, 0.74))


## Franja de peligro (rayas diagonales) recortada al rectángulo.
static func draw_hazard(ctl: CanvasItem, r: Rect2, a: Color, b: Color, stripe := 16.0) -> void:
	ctl.draw_rect(r, b)
	var x := r.position.x - r.size.y
	var clip := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
	while x < r.end.x:
		var quad := PackedVector2Array([Vector2(x, r.end.y), Vector2(x + stripe, r.end.y), Vector2(x + stripe + r.size.y, r.position.y), Vector2(x + r.size.y, r.position.y)])
		for piece in Geometry2D.intersect_polygons(quad, clip):
			ctl.draw_colored_polygon(piece, a)
		x += stripe * 2.0


## Fondo de escenario para pantallas de menú.
static func make_background() -> Control:
	return MenuBackground.new()


## Tema global: botones, etiquetas y paneles con el estilo de placa. Se instala una vez en la ventana raíz.
static func install_theme(win: Window) -> void:
	if _theme == null:
		_theme = Theme.new()
		_theme.set_stylebox("normal", "Button", item_style(false))
		_theme.set_stylebox("hover", "Button", plate(Color(1.4, 0.9, 0.55), 20))
		_theme.set_stylebox("pressed", "Button", item_style(true))
		_theme.set_stylebox("focus", "Button", plate(Color(1.6, 1.0, 0.5), 20))
		_theme.set_color("font_color", "Button", Color.WHITE)
		_theme.set_font_size("font_size", "Button", 24)
		_theme.set_stylebox("panel", "PanelContainer", plate(Color(0.85, 0.87, 0.93), 20))
		_theme.set_color("font_outline_color", "Label", Color(0.03, 0.03, 0.05))
		_theme.set_constant("outline_size", "Label", 4)
		_theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
		_theme.set_constant("shadow_offset_x", "Label", 1)
		_theme.set_constant("shadow_offset_y", "Label", 2)
	if win != null and win.theme != _theme:
		win.theme = _theme
