extends Control
## Estadísticas de los perfiles (desde el menú principal): lista de perfiles a la izquierda y, del elegido, totales, copas
## ganadas, personaje y kart más usados, y mejor tiempo y victorias por pista. ↑ ↓ perfil · LB/RB o ← → página de pistas ·
## B / Esc volver.

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
const TRACKS_PER_PAGE := 16   ## dos columnas de 8

var index := 0
var page := 0
var _ids: Array[String] = []
var _input := MenuInput.new()
var _list: VBoxContainer
var _detail: VBoxContainer


func _ready() -> void:
	add_child(UiKit.make_background())
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 14
	root.offset_bottom = -14
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	_line(root, "ESTADÍSTICAS DE JUGADORES", 30, Color(1.0, 0.8, 0.25))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root.add_child(body)
	var left := PanelContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	body.add_child(left)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	left.add_child(_list)
	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	right.add_child(_detail)
	_line(root, "↑ ↓ elegir perfil   ·   LB / RB o ← →: más pistas   ·   B / Esc: volver", 16, Color(0.85, 0.87, 0.95))
	for p in PlayerProfiles.all():
		_ids.append(str(p["id"]))
	var last := PlayerProfiles.last_used()
	index = maxi(_ids.find(last), 0)
	refresh()


func _line(parent: Node, text: String, size_px: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _enter_tree() -> void:
	TouchControls.set_menu(self, {"back": "ATRÁS", "lb": "◄ PÁGINA", "rb": "PÁGINA ►"})


func _process(_delta: float) -> void:
	for e in _input.poll():
		match e["action"]:
			"up": move(-1)
			"down": move(1)
			"left", "lb": turn_page(-1)
			"right", "rb": turn_page(1)
			"back": go_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE: go_back()
		KEY_UP: move(-1)
		KEY_DOWN: move(1)
		KEY_LEFT: turn_page(-1)
		KEY_RIGHT: turn_page(1)


func go_back() -> void:
	set_process(false)
	get_tree().change_scene_to_file(MAIN_MENU)


func move(d: int) -> void:
	if _ids.is_empty():
		return
	index = posmod(index + d, _ids.size())
	refresh()


func page_count() -> int:
	return maxi(1, ceili(float(DataCatalog.tracks().size()) / TRACKS_PER_PAGE))


func turn_page(d: int) -> void:
	page = posmod(page + d, page_count())
	refresh()


## Clave con el mayor contador de un diccionario {clave: veces} ("" si está vacío).
static func most_used(counts: Dictionary) -> String:
	var best := ""
	var n := 0
	for k in counts:
		if int(counts[k]) > n:
			n = int(counts[k])
			best = str(k)
	return best


static func time_text(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, t - (int(t) / 60) * 60.0]


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func refresh() -> void:
	_clear(_list)
	_clear(_detail)
	if _ids.is_empty():
		_line(_list, "Sin perfiles", 22)
		_line(_detail, "Todavía no hay perfiles.", 24)
		_line(_detail, "Créalos en el lobby: únete y pulsa A / Espacio otra vez.", 18, Color(0.82, 0.86, 0.95))
		return
	var first := clampi(index - 7, 0, maxi(_ids.size() - 14, 0))
	for i in range(first, mini(first + 14, _ids.size())):
		var l := _line(_list, PlayerProfiles.alias_of(_ids[i]), 22)
		l.add_theme_stylebox_override("normal", UiKit.item_style(i == index))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var p := PlayerProfiles.find(_ids[index])
	_line(_detail, str(p["alias"]), 34, Color(1.0, 0.85, 0.4))
	var totals := HBoxContainer.new()
	totals.add_theme_constant_override("separation", 8)
	_detail.add_child(totals)
	for item in [["CARRERAS", "races"], ["VICTORIAS", "wins"], ["PODIOS", "podiums"], ["PUNTOS", "points"], ["CON EQUIPO", "team_wins"]]:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		tile.add_child(v)
		_line(v, str(int(p.get(item[1], 0))), 34).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_line(v, "VICTORIAS EN EQUIPO" if item[1] == "team_wins" else str(item[0]), 13, Color(0.82, 0.86, 0.95)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		totals.add_child(tile)
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 14)
	_detail.add_child(mid)
	_favorite(mid, "PERSONAJE MÁS USADO", most_used(p.get("characters", {})), p.get("characters", {}), true)
	_favorite(mid, "KART MÁS USADO", most_used(p.get("vehicles", {})), p.get("vehicles", {}), false)
	var cups := VBoxContainer.new()
	cups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(cups)
	_line(cups, "COPAS GANADAS", 18, Color(1.0, 0.8, 0.25))
	var won: Dictionary = p.get("cups", {})
	if won.is_empty():
		_line(cups, "Ninguna todavía", 18, Color(0.7, 0.73, 0.82))
	for name in won:
		_line(cups, "🏆 %s  ×%d" % [name, int(won[name])], 18)
	# Pistas
	_line(_detail, "PISTAS  ·  página %d de %d" % [page + 1, page_count()], 18, Color(1.0, 0.8, 0.25))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 0)
	_detail.add_child(grid)
	var tracks := DataCatalog.tracks()
	var best: Dictionary = p.get("best", {})
	var wins: Dictionary = p.get("track_wins", {})
	for i in range(page * TRACKS_PER_PAGE, mini((page + 1) * TRACKS_PER_PAGE, tracks.size())):
		var id := String(tracks[i].id)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(row)
		var known := best.has(id)
		var color := Color.WHITE if known else Color(0.62, 0.65, 0.74)
		var nm := _line(row, "%d. %s" % [i + 1, tracks[i].display_name], 16, color)
		nm.custom_minimum_size = Vector2(300, 0)
		var t := _line(row, time_text(float(best[id])) if known else "—", 16, color)
		t.custom_minimum_size = Vector2(80, 0)
		_line(row, "%d vict." % int(wins.get(id, 0)), 16, color)


func _favorite(parent: Node, heading: String, id: String, counts: Dictionary, is_character: bool) -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(220, 0)
	parent.add_child(box)
	_line(box, heading, 18, Color(1.0, 0.8, 0.25))
	if id == "":
		_line(box, "—", 18, Color(0.7, 0.73, 0.82))
		return
	var art := TextureRect.new()
	art.texture = ArtLibrary.character(StringName(id)) if is_character else ArtLibrary.vehicle(StringName(id))
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2(200, 110)
	box.add_child(art)
	var name := DataCatalog.character(StringName(id)).display_name if is_character else DataCatalog.vehicle(StringName(id)).display_name
	_line(box, "%s  (%d carreras)" % [name, int(counts[id])], 17)
