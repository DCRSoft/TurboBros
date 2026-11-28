class_name ResultsScreen
extends CanvasLayer
## Pantalla de resultados al terminar la carrera: podio con retratos, tabla con medallas y puntos, puntaje por equipos y
## botones (Volver al lobby / Menú principal). Funciona con mando (A/Start = lobby, B = menú, arriba/abajo cambia) y teclado.

const LOBBY := "res://scenes/menu/lobby.tscn"
const MAIN_MENU := "res://scenes/menu/main_menu.tscn"

var _menu_in := MenuInput.new()
var _shown := false
var _content: Control
var _buttons: Array[Label] = []
var _sel := 0
var _opts: Array[StringName] = []
var _online := false
var _t0 := 0


func _ready() -> void:
	layer = 20
	visible = false


func show_results(manager: RaceManager) -> void:
	_online = NetSession.online
	for r in manager.results:   # estadísticas de los perfiles locales
		var rk: Kart = r.get("kart") if is_instance_valid(r.get("kart")) else null
		if rk != null:
			for pid in rk.profile_ids:
				PlayerProfiles.record_race(pid, String(manager.circuit.track.id), int(r["place"]), int(r["points"]),
						float(r["time"]) if r["finished"] else -1.0)
	if _content != null:
		_content.queue_free()
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	_content.add_child(UiKit.make_background())
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(dim)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 40
	root.offset_right = -40
	root.offset_top = 26
	root.offset_bottom = -26
	root.add_theme_constant_override("separation", 12)
	_content.add_child(root)

	var title := Label.new()
	title.text = "RESULTADOS  ·  %d vuelta(s)" % manager.laps
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.25))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	root.add_child(body)

	# Podio (3 primeros) a la izquierda
	var podium := HBoxContainer.new()
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.add_theme_constant_override("separation", 10)
	podium.custom_minimum_size = Vector2(620, 0)
	podium.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(podium)
	var order := [1, 0, 2]   # 2º, 1º, 3º: el primero en el centro y más alto
	for idx in order:
		if idx < manager.results.size():
			podium.add_child(_podium_slot(manager.results[idx], idx))

	# Tabla
	var table := PanelContainer.new()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(table)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	table.add_child(rows)
	var scale_f := 1.0 if manager.results.size() <= 6 else 0.82
	for r in manager.results:
		rows.add_child(_row(manager, r, scale_f))
	var scores := manager.team_scores()
	if not scores.is_empty():
		var sep := Label.new()
		sep.text = "EQUIPOS"
		sep.add_theme_font_size_override("font_size", int(20 * scale_f))
		sep.add_theme_color_override("font_color", Color(1.0, 0.8, 0.25))
		rows.add_child(sep)
		var ids := scores.keys()
		ids.sort_custom(func(a: int, b: int) -> bool: return scores[a] > scores[b])
		for id in ids:
			var l := Label.new()
			l.text = "Equipo %s   %d pts" % [GameSession.TEAM_NAMES[id], scores[id]]
			l.add_theme_font_size_override("font_size", int(20 * scale_f))
			l.add_theme_color_override("font_color", GameSession.TEAM_COLORS[id].lightened(0.3))
			rows.add_child(l)

	# Botones
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 20)
	root.add_child(bar)
	_opts.clear()
	_opts.append(&"lobby")
	if not _online:
		_opts.append(&"main")
	_buttons.clear()
	for id in _opts:
		var b := Label.new()
		b.text = "Volver a la sala" if (id == &"lobby" and _online) else ("Volver al lobby" if id == &"lobby" else "Menú principal")
		b.add_theme_font_size_override("font_size", 28)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(300, 0)
		bar.add_child(b)
		_buttons.append(b)
	var hint := Label.new()
	hint.text = "A / Enter / Start: elegir   ·   B: menú principal   ·   ↑ ↓ ← →: cambiar"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.8, 0.84, 0.94))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)
	_sel = 0
	_refresh()
	_menu_in = MenuInput.new()
	_t0 = Time.get_ticks_msec()
	visible = true
	_shown = true


func _podium_slot(r: Dictionary, idx: int) -> Control:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 4)
	var place := idx + 1
	var accent := RaceHud.place_color(place)
	var kart: Kart = r.get("kart") if is_instance_valid(r.get("kart")) else null
	var tex: Texture2D = null
	if kart != null and kart.character != null:
		tex = ArtLibrary.character(kart.character.id)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiKit.plate(accent.lerp(Color.WHITE, 0.35), 20))
	var inner := VBoxContainer.new()
	plate.add_child(inner)
	var h := 300.0 if place == 1 else (250.0 if place == 2 else 215.0)
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(190, h)
	inner.add_child(pic)
	var nm := Label.new()
	nm.text = kart.alias if (kart != null and kart.alias != "") else (kart.character.display_name if (kart != null and kart.character != null) else str(r["name"]))
	nm.add_theme_font_size_override("font_size", 18)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inner.add_child(nm)
	col.add_child(plate)
	var step := Label.new()   # escalón del podio con el número
	step.text = str(place)
	step.add_theme_font_size_override("font_size", 54 if place == 1 else 44)
	step.add_theme_color_override("font_color", accent.lightened(0.4))
	step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	step.add_theme_stylebox_override("normal", UiKit.plate(accent.lerp(Color(0.6, 0.6, 0.65), 0.4), 18))
	col.add_child(step)
	return col


func _row(manager: RaceManager, r: Dictionary, f: float) -> Control:
	var place := int(r["place"])
	var box := PanelContainer.new()
	var tint := RaceHud.place_color(place).lerp(Color(0.85, 0.87, 0.93), 0.5) if place <= 3 else Color(0.78, 0.8, 0.86)
	if r.get("human", false):
		tint = tint.lerp(Color(1.0, 0.7, 0.35), 0.45)
	box.add_theme_stylebox_override("panel", UiKit.plate(tint, 16))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	box.add_child(h)
	var kart: Kart = r.get("kart") if is_instance_valid(r.get("kart")) else null
	var num := Label.new()
	num.text = str(place)
	num.custom_minimum_size = Vector2(34, 0)
	num.add_theme_font_size_override("font_size", int(26 * f))
	num.add_theme_color_override("font_color", RaceHud.place_color(place).lightened(0.3) if place <= 3 else Color.WHITE)
	h.add_child(num)
	var dot := ColorRect.new()
	var team: int = r["team"]
	dot.color = GameSession.TEAM_COLORS[team] if team >= 0 else (kart.character.color if (kart != null and kart.character != null) else Color.GRAY)
	dot.custom_minimum_size = Vector2(10, 24 * f)
	h.add_child(dot)
	var nm := Label.new()
	nm.text = str(r["name"])
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.add_theme_font_size_override("font_size", int(22 * f))
	h.add_child(nm)
	var t := Label.new()
	t.text = manager.format_time(float(r["time"])) if r["finished"] else "—"
	t.custom_minimum_size = Vector2(110, 0)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	t.add_theme_font_size_override("font_size", int(20 * f))
	t.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	h.add_child(t)
	var pts := Label.new()
	pts.text = "+%d" % int(r["points"])
	pts.custom_minimum_size = Vector2(60, 0)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pts.add_theme_font_size_override("font_size", int(22 * f))
	pts.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	h.add_child(pts)
	return box


func _refresh() -> void:
	for i in _buttons.size():
		_buttons[i].add_theme_stylebox_override("normal", UiKit.item_style(i == _sel))
		_buttons[i].modulate = Color.WHITE if i == _sel else Color(0.75, 0.77, 0.85)


func _process(_delta: float) -> void:
	if not _shown:
		return
	for e in _menu_in.poll():
		match e["action"]:
			"left", "up": _move(-1)
			"right", "down": _move(1)
			"confirm", "start": _activate(_opts[_sel])
			"back": _activate(&"lobby" if _online else &"main")


func _input(event: InputEvent) -> void:
	# Respaldo directo del mando: A / Start vuelven al lobby aunque el sondeo de menús no haya registrado el flanco
	if _shown and event is InputEventJoypadButton and event.pressed \
			and (event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_START):
		_activate(_opts[_sel])


func _unhandled_key_input(event: InputEvent) -> void:
	if not (_shown and event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER: _activate(_opts[_sel])
		KEY_LEFT, KEY_UP: _move(-1)
		KEY_RIGHT, KEY_DOWN: _move(1)
		KEY_ESCAPE: _activate(&"lobby" if _online else &"main")


func _move(d: int) -> void:
	_sel = posmod(_sel + d, _opts.size())
	_refresh()


func _activate(id: StringName) -> void:
	if not _shown or Time.get_ticks_msec() - _t0 < 800:   # evita saltarla sin querer (se sigue pulsando A al acabar)
		return
	_shown = false
	AudioManager.stop_engines()
	if _online:
		NetSession.finish_race()  # se conserva la conexión: vuelta a la sala en línea
		get_tree().change_scene_to_file("res://scenes/menu/online_lobby.tscn")
	elif id == &"main":
		get_tree().change_scene_to_file(MAIN_MENU)
	else:
		get_tree().change_scene_to_file(LOBBY)
