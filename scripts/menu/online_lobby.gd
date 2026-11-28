extends Control
## Sala en línea: cada PC elige su vehículo y personaje(s) (1 jugador, o 2 = conductor + artillero) con las mismas
## tarjetas con arte que el modo local y se marca "listo". El anfitrión elige la pista en un selector con los mapas,
## ajusta bots/dificultad/vueltas/fuego amigo y da la salida cuando todos están listos.

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"

var _input := MenuInput.new()
var _roster_box: VBoxContainer
var _settings_label: Label
var _track_art: TextureRect
var _track_name: Label
var _track_desc: Label
var _cards: Array[SelectCard] = []
var _help: Label
var _info: Label
var _picker: TrackPicker
var _picking := false
var _dialog: ProfileDialog
var _veh_idx := 0
var _driver_idx := 0
var _gunner_idx := 1
var _seats := 1
var _ready_flag := false
var _vehicles: Array[VehicleData]
var _characters: Array[CharacterData]


func _ready() -> void:
	_vehicles = DataCatalog.vehicles()
	_characters = DataCatalog.characters()
	if not NetSession.online:
		get_tree().change_scene_to_file(MAIN_MENU)
		return
	_gunner_idx = 1 % _characters.size()
	var mem: Dictionary = GameSession.memory.get("online", {})   # la elección de la partida anterior
	for i in _characters.size():
		if String(_characters[i].id) == mem.get("driver", ""):
			_driver_idx = i
		if String(_characters[i].id) == mem.get("gunner", ""):
			_gunner_idx = i
	for i in _vehicles.size():
		if String(_vehicles[i].id) == mem.get("vehicle", ""):
			_veh_idx = i
	_seats = clampi(int(mem.get("seats", 1)), 1, 2)
	if _seats == 2 and InputManager.get_devices().size() < 2:
		_seats = 1
	add_child(UiKit.make_background())
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 14
	root.offset_bottom = -92
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var title := Label.new()
	title.text = "SALA EN LÍNEA"
	title.add_theme_font_size_override("font_size", 30)
	root.add_child(title)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 16)
	_info.modulate = Color(0.8, 0.85, 0.95)
	root.add_child(_info)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root.add_child(body)

	# Izquierda: quién está en la sala, opciones y pista
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(430, 0)
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override("separation", 6)
	left.add_child(_roster_box)
	_settings_label = Label.new()
	_settings_label.add_theme_font_size_override("font_size", 17)
	_settings_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_settings_label)
	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 10)
	left.add_child(track_row)
	_track_art = TextureRect.new()
	_track_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_track_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_track_art.custom_minimum_size = Vector2(150, 180)
	track_row.add_child(_track_art)
	var tinfo := VBoxContainer.new()
	tinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_row.add_child(tinfo)
	_track_name = Label.new()
	_track_name.add_theme_font_size_override("font_size", 22)
	tinfo.add_child(_track_name)
	_track_desc = Label.new()
	_track_desc.add_theme_font_size_override("font_size", 14)
	_track_desc.modulate = Color(0.75, 0.78, 0.88)
	_track_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tinfo.add_child(_track_desc)

	# Derecha: tu kart (1 tarjeta, o 2: conductor y artillero) con el mismo arte que el modo local
	var cards_row := HBoxContainer.new()
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 10)
	body.add_child(cards_row)
	for i in 2:
		var card := SelectCard.new()
		card.build(1, _characters, _vehicles)
		cards_row.add_child(card)
		_cards.append(card)

	_help = Label.new()
	_help.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_help.offset_top = -84
	_help.offset_left = 24
	_help.offset_right = -24
	_help.add_theme_font_size_override("font_size", 16)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.modulate = Color(0.78, 0.8, 0.88)
	add_child(_help)
	_picker = TrackPicker.new()
	_picker.visible = false
	add_child(_picker)
	NetSession.roster_changed.connect(_refresh)
	NetSession.host_lost.connect(_on_host_lost)
	NetSession.finish_race()  # al volver de una carrera deja todo "no listo"; también vale al entrar
	_push_choice()
	_refresh()


func _exit_tree() -> void:
	if NetSession.roster_changed.is_connected(_refresh):
		NetSession.roster_changed.disconnect(_refresh)
	if NetSession.host_lost.is_connected(_on_host_lost):
		NetSession.host_lost.disconnect(_on_host_lost)


func _on_host_lost(_reason: String) -> void:
	get_tree().change_scene_to_file(MAIN_MENU)


func _process(_delta: float) -> void:
	for e in _input.poll():
		if _dialog != null:   # el diálogo de perfil tiene el control (él lee su propio dispositivo)
			continue
		if _picking:   # el selector de pista tiene el control mientras está abierto
			match e["action"]:
				"left": _picker.move(-1, 0)
				"right": _picker.move(1, 0)
				"up": _picker.move(0, -1)
				"down": _picker.move(0, 1)
				"confirm", "start": _pick_track()
				"back": _close_picker()
				"swap": _host_mode()
			continue
		match e["action"]:
			"left": _change_driver(-1)
			"right": _change_driver(1)
			"lb": _change_gunner(-1)
			"rb": _change_gunner(1)
			"up": _change_vehicle(-1)
			"down": _change_vehicle(1)
			"swap": _toggle_seats()
			"confirm": _toggle_ready()
			"back":
				if _ready_flag:
					_set_ready(false)   # primero se quita el "listo"
				else:
					NetSession.leave()   # B otra vez: sale de la sala
					get_tree().change_scene_to_file(MAIN_MENU)
			"start": _try_start()
			"lt": _host_laps(-1)
			"rt": _host_laps(1)
			"select":
				if NetSession.is_host():
					_host_ff()
				else:
					_open_profile(int(e["kind"]), int(e["id"]))
			"track": _open_picker()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _dialog != null:
		return
	if _picking:
		match event.keycode:
			KEY_ESCAPE: _close_picker()
			KEY_ENTER, KEY_KP_ENTER: _pick_track()
		return
	match event.keycode:
		KEY_ESCAPE:
			NetSession.leave()
			get_tree().change_scene_to_file(MAIN_MENU)
		KEY_ENTER, KEY_KP_ENTER: _try_start()
		KEY_COMMA: _change_gunner(-1)
		KEY_PERIOD: _change_gunner(1)
		KEY_MINUS, KEY_KP_SUBTRACT: _host_bots(-1)
		KEY_EQUAL, KEY_KP_ADD: _host_bots(1)
		KEY_BRACKETLEFT: _host_laps(-1)
		KEY_BRACKETRIGHT: _host_laps(1)
		KEY_F: _host_ff()
		KEY_T: _open_picker()
		KEY_M: _host_mode()
		KEY_P: _open_profile(Seat.DeviceKind.KEYBOARD, 0)
		KEY_D:
			if NetSession.is_host():
				NetSession.set_host_difficulty(int(NetSession.roster.get("difficulty", 2)) + 1)


func _open_profile(kind: int, id: int) -> void:
	if _dialog != null:
		return
	_dialog = ProfileDialog.new()
	_dialog.open_for(kind as Seat.DeviceKind, id)
	add_child(_dialog)
	var close := func(_pid: String = "") -> void:
		_dialog.queue_free()
		_dialog = null
		_push_choice()   # el alias nuevo llega a los demás
	_dialog.done.connect(close)
	_dialog.cancelled.connect(close)


# --- Elecciones locales --------------------------------------------------------------------

func _locked() -> bool:
	return _ready_flag


func _change_driver(d: int) -> void:
	if not _locked():
		_driver_idx = posmod(_driver_idx + d, _characters.size())
		_push_choice()


func _change_gunner(d: int) -> void:
	if not _locked() and _seats == 2:
		_gunner_idx = posmod(_gunner_idx + d, _characters.size())
		_push_choice()


func _change_vehicle(d: int) -> void:
	if not _locked():
		_veh_idx = posmod(_veh_idx + d, _vehicles.size())
		_push_choice()


func _toggle_seats() -> void:
	if _locked():
		return
	if _seats == 1 and InputManager.get_devices().size() < 2:
		return  # hacen falta dos dispositivos (p. ej. dos mandos, o mando y teclado)
	_seats = 2 if _seats == 1 else 1
	_push_choice()


func _toggle_ready() -> void:
	_set_ready(not _ready_flag)


func _set_ready(v: bool) -> void:
	_ready_flag = v
	_push_choice()


func _push_choice() -> void:
	GameSession.memory["online"] = {"driver": String(_characters[_driver_idx].id), "gunner": String(_characters[_gunner_idx].id),
			"vehicle": String(_vehicles[_veh_idx].id), "seats": _seats}
	NetSession.set_choice({"seats": _seats, "vehicle": String(_vehicles[_veh_idx].id),
			"driver": String(_characters[_driver_idx].id), "gunner": String(_characters[_gunner_idx].id),
			"ready": _ready_flag, "alias": PlayerProfiles.alias_of(PlayerProfiles.last_used())})
	_refresh()


# --- Opciones del anfitrión ------------------------------------------------------------------

func _host_bots(d: int) -> void:
	if NetSession.is_host():
		NetSession.set_host_config(NetSession.roster["laps"], int(NetSession.roster["bots"]) + d, NetSession.roster["friendly_fire"])


func _host_laps(d: int) -> void:
	if NetSession.is_host():
		NetSession.set_host_config(int(NetSession.roster["laps"]) + d, NetSession.roster["bots"], NetSession.roster["friendly_fire"])


func _open_picker() -> void:
	if not NetSession.is_host() or _picking:
		return
	_picking = true
	_picker.set_current(StringName(NetSession.roster.get("track", "")))
	_picker.visible = true


func _close_picker() -> void:
	_picking = false
	_picker.visible = false


func _pick_track() -> void:
	NetSession.set_host_track(String(_picker.current_id()))
	_close_picker()


func _host_ff() -> void:
	if NetSession.is_host():
		NetSession.set_host_config(NetSession.roster["laps"], NetSession.roster["bots"], not NetSession.roster["friendly_fire"])


func _host_mode() -> void:
	if NetSession.is_host():
		NetSession.set_host_mode(int(NetSession.roster.get("mode", 0)) + 1)


func _try_start() -> void:
	if NetSession.is_host() and NetSession.can_start():
		NetSession.start_race()


# --- Pantalla ----------------------------------------------------------------------------------

func _refresh() -> void:
	if _roster_box == null:
		return
	if NetSession.is_host():
		_info.text = "Eres el anfitrión · tu IP: %s · puerto %d" % [_local_ips(), NetSession.DEFAULT_PORT]
	else:
		_info.text = "Conectado al anfitrión"
	_rebuild_roster()
	var track := DataCatalog.track(StringName(NetSession.roster.get("track", "")))
	var mode := int(NetSession.roster.get("mode", 0))
	var mode_text := GameSession.MODE_NAMES[mode]
	if mode == GameSession.Mode.CUP:
		var all := DataCatalog.tracks()
		for i in all.size():
			if all[i].id == track.id:
				mode_text = "%s completa (4 pistas)" % Cups.title(i / Cups.SIZE)
	_settings_label.text = "Modo: %s  [anfitrión: M, o Y en el selector de pista]\nBots: %d (%s)  ·  Vueltas: %d  ·  Fuego amigo: %s" % [mode_text, NetSession.roster["bots"],
			BotProfile.level_name(int(NetSession.roster.get("difficulty", 2))), NetSession.roster["laps"],
			"sí" if NetSession.roster["friendly_fire"] else "no"]
	_track_art.texture = ArtLibrary.track(track.id)
	_track_name.text = track.display_name
	_track_desc.text = "%s\n%.1f km" % [track.description, track.length_m() / 1000.0]

	# Tus tarjetas (con arte): conductor / jugador solo y, si son 2 en esta PC, el artillero
	var drv := _characters[_driver_idx]
	var veh := _vehicles[_veh_idx]
	var gun: CharacterData = _characters[_gunner_idx] if _seats == 2 else null
	var body := veh.body_color
	var key := "%s:%s:%s" % [veh.id, drv.id, gun.id if gun else ""]
	var delta := KartBuild.combine(veh, drv, gun)
	_cards[0].show_state({
		"character": drv, "vehicle": veh, "driver": drv, "gunner": gun, "body_color": body, "bar_color": drv.color,
		"header": "Tu kart" + (" · Conductor" if _seats == 2 else ""), "ready": _ready_flag,
		"char_idx": _driver_idx, "veh_idx": _veh_idx, "veh_locked": false, "delta": delta,
		"synergy": _synergy(drv, veh), "preview_key": key,
	})
	_cards[1].visible = _seats == 2
	if gun != null:
		_cards[1].show_state({
			"character": gun, "vehicle": veh, "driver": drv, "gunner": gun, "body_color": body, "bar_color": gun.color,
			"header": "Artillero (2.º jugador)", "ready": _ready_flag,
			"char_idx": _gunner_idx, "veh_idx": _veh_idx, "veh_locked": true, "delta": delta,
			"synergy": "", "preview_key": key,
		})
	var can := NetSession.is_host() and NetSession.can_start()
	_help.text = "◀ ▶ personaje · ▲ ▼ vehículo · LB/RB o , . artillero · Y/E/;: 1 ↔ 2 jugadores en esta PC · A: listo · B: quitar listo / salir · P (o Select): perfil · Esc: salir\n" \
		+ ("ANFITRIÓN: T / X elegir pista · -/+ bots · [ ] vueltas · F fuego amigo · D dificultad · Start/Enter: dar la salida %s" % ("(¡todos listos!)" if can else "(faltan listos o jugadores)")
			if NetSession.is_host() else "Esperando a que el anfitrión dé la salida…")


func _synergy(c: CharacterData, v: VehicleData) -> String:
	if c.likes.has(v.id):
		return "★ %s se siente a gusto en este vehículo" % c.display_name
	if c.dislikes.has(v.id):
		return "✗ %s no se lleva bien con este vehículo" % c.display_name
	return ""


## Lista visual de la sala: retrato del conductor, vehículo, nombre y estado de cada equipo.
func _rebuild_roster() -> void:
	for c in _roster_box.get_children():
		c.queue_free()
	var ids: Array = NetSession.roster["peers"].keys()
	ids.sort()
	var me := NetSession.my_id()
	for id in ids:
		var p: Dictionary = NetSession.roster["peers"][id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var driver := DataCatalog.character(StringName(p.get("driver", "")))
		var vehicle := DataCatalog.vehicle(StringName(p.get("vehicle", "")))
		row.add_child(_art_rect(ArtLibrary.character(driver.id), Vector2(86, 62)))
		row.add_child(_art_rect(ArtLibrary.vehicle(vehicle.id), Vector2(86, 62)))
		if int(p.get("seats", 1)) == 2:
			row.add_child(_art_rect(ArtLibrary.character(DataCatalog.character(StringName(p.get("gunner", ""))).id), Vector2(86, 62)))
		var txt := Label.new()
		txt.add_theme_font_size_override("font_size", 16)
		txt.text = "%s%s\n%s en %s\n%s" % [p.get("name", "?"), " (tú)" if id == me else "", driver.display_name, vehicle.display_name,
				"✔ LISTO" if p.get("ready", false) else "eligiendo…"]
		txt.modulate = Color(0.4, 1.0, 0.5) if p.get("ready", false) else Color.WHITE
		row.add_child(txt)
		_roster_box.add_child(row)


func _art_rect(tex: Texture2D, size_px: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = size_px
	return t


func _local_ips() -> String:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return ", ".join(out) if not out.is_empty() else "?"
