class_name ForkSigns
extends RefCounted
## Señales antes de cada bifurcación: del lado de la carretera normal un cartel verde (camino fácil: cara sonriente) y del
## lado del atajo un cartel de peligro (triángulo con admiración), cada uno con su flecha. También flechas pintadas en el
## asfalto de cada lado. Los dibujos se generan por código.

const BEFORE := 13          ## muestras antes de la salida donde van los carteles
const BOARD := Vector2(5.2, 3.4)

static var _textures := {}


static func build(c: Circuit) -> void:
	for i in c.alts.size():
		var a: Circuit.Alt = c.alts[i]
		var at := c.wrap_index(a.ia - BEFORE)
		# La flecha del camino fácil sigue recto (en los puentes, hacia donde se va la carretera); la del atajo, a su lado
		_sign(c, at, a.side, true, a.side)
		_sign(c, at, -a.side, false, -a.side if a.height > 0.0 else 0.0)
		_paint(c, a)


## side: lado de la carretera donde se planta; lean: hacia dónde apunta la flecha (-1 izquierda, 0 recto, +1 derecha).
static func _sign(c: Circuit, at: int, side: float, danger: bool, lean: float) -> void:
	var root := Node3D.new()
	root.name = "ForkSign%s" % ("Danger" if danger else "Easy")
	var hw := c.road_half_width
	var t := c.tangents[at]
	t.y = 0.0
	root.transform = Transform3D(Basis.looking_at(t.normalized(), Vector3.UP), c.points[at] + c.rights[at] * side * (hw - 0.6))
	var post := BoxMesh.new()
	post.size = Vector3(0.28, 4.2, 0.28)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.2, 0.2, 0.22)
	var pole := MeshInstance3D.new()
	pole.mesh = post
	pole.material_override = steel
	pole.position = Vector3(side * 1.4, 2.1, -0.25)   # el poste queda fuera del muro y detrás del cartel
	root.add_child(pole)
	var quad := QuadMesh.new()
	quad.size = BOARD
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = texture(danger, int(signf(lean)))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var board := MeshInstance3D.new()
	board.mesh = quad
	board.material_override = mat
	board.position = Vector3(side * 0.2, 3.4 + BOARD.y * 0.5, 0.0)
	root.add_child(board)
	var text := Label3D.new()
	text.text = "ATAJO" if danger else "FÁCIL"
	text.font_size = 96
	text.outline_size = 28
	text.pixel_size = 0.0085
	text.modulate = Color(1.0, 0.85, 0.2) if danger else Color(0.75, 1.0, 0.7)
	text.double_sided = false
	text.position = board.position + Vector3(0.0, -BOARD.y * 0.5 - 0.45, 0.3)
	root.add_child(text)
	c.add_child(root)


## Flechas pintadas en el asfalto antes de la salida: verdes en el lado normal, rojas en el del atajo.
static func _paint(c: Circuit, a: Circuit.Alt) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var hw := c.road_half_width
	for back in [11, 6, 1]:
		var i := c.wrap_index(a.ia - back)
		var t := Vector3(c.tangents[i].x, 0.0, c.tangents[i].z).normalized()
		var r := c.rights[i]
		for danger in [false, true]:
			var side: float = a.side if danger else -a.side
			var turn := 0.35 * side if (danger or a.height > 0.0) else 0.0
			var dir := (t + r * turn).normalized()
			var across := dir.cross(Vector3.UP).normalized()
			var o := c.points[i] + r * side * hw * 0.5 + Vector3.UP * 0.11
			var col := Color(0.95, 0.2, 0.12) if danger else Color(0.25, 0.9, 0.35)
			c._tri(verts, norms, cols, o + dir * 2.6, o - across * 1.8, o + across * 1.8, Vector3.UP, col)
			c._quad(verts, norms, cols, o - across * 0.65, o + across * 0.65, o + across * 0.65 - dir * 2.2, o - across * 0.65 - dir * 2.2,
					Vector3.UP, col)
	c.add_child(CircuitFeatures._mesh_node("ForkArrows", verts, norms, cols, true))


# --- Dibujo de los carteles ------------------------------------------------------------------

static func texture(danger: bool, lean: int) -> ImageTexture:
	var key := "%s%d" % [danger, lean]
	if _textures.has(key):
		return _textures[key]
	var w := 208
	var h := 136
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var back := Color(0.12, 0.08, 0.08) if danger else Color(0.07, 0.42, 0.2)
	var rim := Color(1.0, 0.78, 0.1) if danger else Color.WHITE
	_round_rect(img, Rect2(0, 0, w, h), 18.0, rim)
	_round_rect(img, Rect2(6, 6, w - 12, h - 12), 13.0, back)
	if danger:   # triángulo de peligro con admiración
		_polygon(img, [Vector2(56, 18), Vector2(102, 108), Vector2(10, 108)], Color(1.0, 0.8, 0.08))
		_polygon(img, [Vector2(56, 34), Vector2(89, 99), Vector2(23, 99)], Color(0.9, 0.16, 0.1))
		_round_rect(img, Rect2(51, 52, 10, 29), 4.0, Color.WHITE)
		_circle(img, Vector2(56, 90), 5.5, Color.WHITE)
	else:   # cara sonriente
		_circle(img, Vector2(56, 66), 45.0, Color(1.0, 0.86, 0.2))
		_circle(img, Vector2(41, 52), 7.0, Color(0.1, 0.12, 0.1))
		_circle(img, Vector2(71, 52), 7.0, Color(0.1, 0.12, 0.1))
		for k in 25:
			var ang := lerpf(0.18 * PI, 0.82 * PI, k / 24.0)
			_circle(img, Vector2(56, 64) + Vector2(cos(ang), sin(ang)) * 25.0, 4.5, Color(0.1, 0.12, 0.1))
	# Flecha: recta o inclinada hacia su lado
	var centre := Vector2(155, 68)
	var rot := lean * PI * 0.25
	var shape := [Vector2(0, -50), Vector2(34, -10), Vector2(13, -10), Vector2(13, 48), Vector2(-13, 48), Vector2(-13, -10),
			Vector2(-34, -10)]
	var arrow: Array = []
	for p: Vector2 in shape:
		arrow.append(centre + p.rotated(rot))
	_polygon(img, arrow, Color(1.0, 0.82, 0.12) if danger else Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


static func _polygon(img: Image, pts: Array, col: Color) -> void:
	var poly := PackedVector2Array(pts)
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	for y in range(maxi(int(box.position.y), 0), mini(int(box.end.y) + 1, img.get_height())):
		for x in range(maxi(int(box.position.x), 0), mini(int(box.end.x) + 1, img.get_width())):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly):
				img.set_pixel(x, y, col)


static func _circle(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(maxi(int(c.y - r), 0), mini(int(c.y + r) + 1, img.get_height())):
		for x in range(maxi(int(c.x - r), 0), mini(int(c.x + r) + 1, img.get_width())):
			if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, col)


static func _round_rect(img: Image, r: Rect2, radius: float, col: Color) -> void:
	var inner := r.grow(-radius)
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), int(r.end.x)):
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(p.clamp(inner.position, inner.end)) <= radius:
				img.set_pixel(x, y, col)
