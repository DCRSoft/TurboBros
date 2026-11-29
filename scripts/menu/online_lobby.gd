extends Control
## Sala en línea en tres fases, que marca el anfitrión (roster "phase"):
##  1. "wait"   — esperando jugadores: el anfitrión elige el tipo de partida (modo, bots, dificultad, vueltas, fuego
##     amigo) y todos ven quién se ha conectado. El tipo de partida viaja en la sala desde el principio, así un futuro
##     explorador de partidas podrá mostrarlo antes de unirse.
##  2. "select" — cada equipo elige personaje y kart (con acompañante, o con un 2.º jugador en la misma PC como
##     artillero) y se marca listo.
##  3. "track"  — el anfitrión elige la pista (o la copa) y da la salida; los demás ven por dónde va eligiendo.

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
const ONLINE_MENU := "res://scenes/menu/online_menu.tscn"
const AUTO_ADVANCE := 0.8
const OPTIONS: Array[String] = ["mode", "bots", "difficulty", "laps", "ff", "go"]
const PHASES := {"wait": "1 · Sala", "select": "2 · Personajes y karts", "track": "3 · Pista"}
const MODE_HELP: Array[String] = [
	"Una carrera en la pista que elija el anfitrión.",
	"Cuatro carreras seguidas de una copa; gana quien sume más puntos.",
	"Cada vuelta quedan fuera los últimos hasta que solo quede uno.",
]

var _input := MenuInput.new()
var _info: Label
var _steps: Label
var _roster_box: VBoxContainer
var _wait_panel: VBoxContainer
var _mode_title: Label
var _mode_help: Label
var _option_rows: Array[Label] = []
var _cards_row: HBoxContainer
var _cards: Array[SelectCard] = []
var _track_panel: VBoxContainer
var _track_art: TextureRect
var _track_name: Label
var _track_desc: Label
var _help: Label
var _root: VBoxContainer
var _picker: TrackPicker
var _dialog: ProfileDialog
var _option := 0
var _veh_idx := 0
var _driver_idx := 0
var _gunner_idx := 1
var _companion := -1          ## personaje que acompaña cuando juega una sola persona (-1 = va solo)
var _seats := 1
var _ready_flag := false
var _phase := ""
var _primary := {}            ## dispositivo del primer jugador {"kind", "id"}
var _second := {}             ## dispositivo del segundo jugador (artillero)
var _advance_t := 0.0
var _vehicles: Array[VehicleData]
var _characters: Array[CharacterData]


func _ready() -> void:
	_vehicles = DataCatalog.vehicles()
	_characters = DataCatalog.characters()
	if not NetSession.online:
		get_tree().change_scene_to_file(MAIN_MENU)
		return
	_restore_memory()
	_build_ui()
	NetSession.roster_changed.connect(_refresh)
	NetSession.host_lost.connect(_on_host_lost)
	NetSession.finish_race()  # al volver de una carrera deja todo "no listo" y regresa a la sala
	_push_choice()
	_refresh()


func _restore_memory() -> void:
	_gunner_idx = 1 % _characters.size()
	var mem: Dictionary = GameSession.memory.get("online", {})   # la elección de la partida anterior
	for i in _characters.size():
		var id := String(_characters[i].id)
		if id == mem.get("driver", ""):
			_driver_idx = i
		if id == mem.get("gunner", ""):
			_gunner_idx = i
		if id == mem.get("companion", ""):
			_companion = i
	for i in _vehicles.size():
		if String(_vehicles[i].id) == mem.get("vehicle", ""):
			_veh_idx = i
	_primary = mem.get("primary", {})
	_second = mem.get("second", {})
	_seats = clampi(int(mem.get("seats", 1)), 1, 2)
	if _seats == 2 and (_second.is_empty() or InputManager.get_devices().size() < 2):
		_seats = 1
		_second = {}


# --- Construcción ------------------------------------------------------------------------------

func _label(parent: Node, size_px: int, color := Color.WHITE, wrap := false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _build_ui() -> void:
	add_child(UiKit.make_background())
	var root := VBoxContainer.new()
	_root = root
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 14
	root.offset_bottom = -92
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	_label(root, 30).text = "SALA EN LÍNEA"
	_steps = _label(root, 18, Color(1.0, 0.85, 0.4))
	_info = _label(root, 16, Color(0.8, 0.85, 0.95))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root.add_child(body)

	# Izquierda: quién está en la sala
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(430, 0)
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	_label(left, 20, Color(0.75, 0.9, 1.0)).text = "Jugadores"
	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override("separation", 6)
	left.add_child(_roster_box)

	# Fase 1: tipo de partida y opciones
	_wait_panel = VBoxContainer.new()
	_wait_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wait_panel.add_theme_constant_override("separation", 12)
	body.add_child(_wait_panel)
	_label(_wait_panel, 18, Color(0.75, 0.78, 0.88)).text = "TIPO DE PARTIDA"
	_mode_title = _label(_wait_panel, 52, Color(1.0, 0.82, 0.25))
	_mode_help = _label(_wait_panel, 18, Color(0.85, 0.87, 0.95), true)
	for i in OPTIONS.size():
		_option_rows.append(_label(_wait_panel, 26))

	# Fase 2: tus tarjetas (conductor / jugador solo y, si son 2 en esta PC, el artillero)
	_cards_row = HBoxContainer.new()
	_cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_row.add_theme_constant_override("separation", 10)
	body.add_child(_cards_row)
	for i in 2:
		var card := SelectCard.new()
		card.build(1, _characters, _vehicles)
		_cards_row.add_child(card)
		_cards.append(card)

	# Fase 3 (invitados): la pista que está mirando el anfitrión
	_track_panel = VBoxContainer.new()
	_track_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_panel.add_theme_constant_override("separation", 10)
	body.add_child(_track_panel)
	_label(_track_panel, 22, Color(1.0, 0.85, 0.4)).text = "El anfitrión está eligiendo la pista…"
	_track_art = TextureRect.new()
	_track_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_track_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_track_art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_track_panel.add_child(_track_art)
	_track_name = _label(_track_panel, 26)
	_track_desc = _label(_track_panel, 16, Color(0.75, 0.78, 0.88), true)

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


func _exit_tree() -> void:
	if NetSession.roster_changed.is_connected(_refresh):
		NetSession.roster_changed.disconnect(_refresh)
	if NetSession.host_lost.is_connected(_on_host_lost):
		NetSession.host_lost.disconnect(_on_host_lost)


func _on_host_lost(_reason: String) -> void:
	get_tree().change_scene_to_file(ONLINE_MENU)   # allí se muestra el motivo


# --- Entrada ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	for e in _input.poll():
		if _dialog != null:   # el diálogo de perfil tiene el control (él lee su propio dispositivo)
			continue
		handle_action(int(e["kind"]), int(e["id"]), String(e["action"]))
	# El anfitrión pasa solo a la pista cuando todos están listos
	if _phase == "select" and NetSession.is_host() and NetSession.can_start():
		_advance_t += delta
		if _advance_t >= AUTO_ADVANCE:
			_go_phase("track")
	else:
		_advance_t = 0.0


## Una acción de menú de un dispositivo, según la fase.
func handle_action(kind: int, id: int, action: String) -> void:
	var dev := {"kind": kind, "id": id}
	match _phase:
		"wait": _input_wait(dev, action)
		"select": _input_select(dev, action)
		"track": _input_track(action)


func _input_wait(dev: Dictionary, action: String) -> void:
	_primary = dev
	if _second == dev:
		_second = {}
		_seats = 1
	match action:
		"up": _option = posmod(_option - 1, OPTIONS.size())
		"down": _option = posmod(_option + 1, OPTIONS.size())
		"left": _change_option(-1)
		"right": _change_option(1)
		"confirm":
			if OPTIONS[_option] == "go":
				_go_phase("select")
			else:
				_change_option(1)
		"start": _go_phase("select")
		"back": _leave()
		"select": _open_profile(int(dev["kind"]), int(dev["id"]))
	_refresh()


func _input_select(dev: Dictionary, action: String) -> void:
	if _primary.is_empty():
		_primary = dev
	if dev != _primary:
		_input_second(dev, action)
		return
	match action:
		"left": _change_driver(-1)
		"right": _change_driver(1)
		"up": _change_vehicle(-1)
		"down": _change_vehicle(1)
		"swap": _toggle_companion()
		"lb": _change_mate(-1)
		"rb": _change_mate(1)
		"confirm": _set_ready(not _ready_flag)
		"start":
			if NetSession.is_host() and NetSession.can_start():
				_go_phase("track")
			else:
				_set_ready(true)
		"back":
			if _ready_flag:
				_set_ready(false)   # primero se quita el "listo"
			elif NetSession.is_host():
				_go_phase("wait")
			else:
				_leave()
		"select": _open_profile(int(dev["kind"]), int(dev["id"]))


## Otro dispositivo de esta PC: con A se sube al kart como artillero, elige su personaje y con B se baja.
func _input_second(dev: Dictionary, action: String) -> void:
	if _ready_flag:
		return
	if _seats == 1:
		if action == "confirm":
			_second = dev
			_seats = 2
			if _companion >= 0:
				_gunner_idx = _companion
			_push_choice()
		return
	if dev != _second:
		return
	match action:
		"left", "lb": _change_gunner(-1)
		"right", "rb": _change_gunner(1)
		"back":
			_second = {}
			_seats = 1
			_push_choice()


func _input_track(action: String) -> void:
	if not NetSession.is_host():
		if action == "back":
			_leave()
		return
	match action:
		"left": _move_track(-1, 0)
		"right": _move_track(1, 0)
		"up": _move_track(0, -1)
		"down": _move_track(0, 1)
		"confirm", "start": _try_start()
		"back": _go_phase("select")


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or _dialog != null:
		return
	var host := NetSession.is_host()
	match event.keycode:
		KEY_ESCAPE:
			if host and _phase == "track":
				_go_phase("select")
			elif host and _phase == "select":
				_go_phase("wait")
			else:
				_leave()
		KEY_ENTER, KEY_KP_ENTER:
			if _phase == "wait":
				_go_phase("select")
			elif _phase == "select":
				if host and NetSession.can_start():
					_go_phase("track")
				else:
					_set_ready(not _ready_flag)
			else:
				_try_start()
		KEY_P: _open_profile(Seat.DeviceKind.KEYBOARD, 0)
		KEY_M:
			if _phase == "wait":
				_host_mode(1)


func _leave() -> void:
	NetSession.leave()
	get_tree().change_scene_to_file(MAIN_MENU)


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

func _change_driver(d: int) -> void:
	if not _ready_flag:
		_driver_idx = posmod(_driver_idx + d, _characters.size())
		_push_choice()


func _change_gunner(d: int) -> void:
	if not _ready_flag and _seats == 2:
		_gunner_idx = posmod(_gunner_idx + d, _characters.size())
		_push_choice()


func _toggle_companion() -> void:
	if _ready_flag or _seats == 2:
		return
	_companion = -1 if _companion >= 0 else SelectModel.default_companion(_characters, _driver_idx)
	_push_choice()


func _change_mate(d: int) -> void:
	if _seats == 2:
		_change_gunner(d)
	elif not _ready_flag and _companion >= 0:
		_companion = posmod(_companion + d, _characters.size())
		_push_choice()


func _change_vehicle(d: int) -> void:
	if not _ready_flag:
		_veh_idx = posmod(_veh_idx + d, _vehicles.size())
		_push_choice()


func _set_ready(v: bool) -> void:
	_ready_flag = v
	_push_choice()


func _id_of(i: int) -> String:
	return String(_characters[i].id) if i >= 0 else ""


func _push_choice() -> void:
	GameSession.memory["online"] = {"driver": _id_of(_driver_idx), "gunner": _id_of(_gunner_idx), "companion": _id_of(_companion),
			"vehicle": String(_vehicles[_veh_idx].id), "seats": _seats, "primary": _primary, "second": _second}
	var devices: Array[Dictionary] = []
	if not _primary.is_empty():
		devices.append(_primary)
		if _seats == 2 and not _second.is_empty():
			devices.append(_second)
	NetSession.local_devices = devices
	NetSession.set_choice({"seats": _seats, "vehicle": String(_vehicles[_veh_idx].id), "driver": _id_of(_driver_idx),
			"gunner": _id_of(_gunner_idx), "companion": _id_of(_companion) if _seats == 1 else "", "ready": _ready_flag,
			"alias": PlayerProfiles.alias_of(PlayerProfiles.last_used())})
	_refresh()


# --- Opciones del anfitrión ------------------------------------------------------------------

func _change_option(d: int) -> void:
	if not NetSession.is_host():
		return
	var r: Dictionary = NetSession.roster
	match OPTIONS[_option]:
		"mode": _host_mode(d)
		"bots": NetSession.set_host_config(r["laps"], int(r["bots"]) + d, r["friendly_fire"])
		"difficulty": NetSession.set_host_difficulty(int(r.get("difficulty", 2)) + d)
		"laps": NetSession.set_host_config(int(r["laps"]) + d, r["bots"], r["friendly_fire"])
		"ff": NetSession.set_host_config(r["laps"], r["bots"], not r["friendly_fire"])


func _host_mode(d: int) -> void:
	if NetSession.is_host():
		NetSession.set_host_mode(int(NetSession.roster.get("mode", 0)) + d)


func _go_phase(phase: String) -> void:
	if NetSession.is_host():
		NetSession.set_host_phase(phase)


func _move_track(dx: int, dy: int) -> void:
	_picker.move(dx, dy)
	NetSession.set_host_track(String(_picker.current_id()))


func _try_start() -> void:
	if NetSession.is_host() and NetSession.can_start():
		NetSession.start_race()


# --- Pantalla ----------------------------------------------------------------------------------

## Cambio de fase: al entrar en la sala o en la selección hay que volver a marcarse listo.
func _enter_phase(phase: String) -> void:
	var was := _phase
	_phase = phase
	_advance_t = 0.0
	if phase == "wait" or (phase == "select" and was != ""):
		if _ready_flag:
			_ready_flag = false
			_push_choice.call_deferred()
	if phase == "track" and NetSession.is_host():
		_picker.set_current(StringName(NetSession.roster.get("track", "")))
		NetSession.set_host_track.call_deferred(String(_picker.current_id()))


func _refresh() -> void:
	if _roster_box == null or NetSession.roster.is_empty():
		return
	var phase := String(NetSession.roster.get("phase", "wait"))
	if phase != _phase:
		_enter_phase(phase)
	var host := NetSession.is_host()
	var steps := PackedStringArray()
	for p: String in PHASES:
		steps.append(("▶ %s ◀" if p == _phase else "%s") % PHASES[p])
	_steps.text = "     ".join(steps)
	if NetSession.multiplayer.multiplayer_peer is RelayPeer:
		_info.text = "Creando la sala en el servidor…" if NetSession.relay_code == "" else "%s · CÓDIGO DE SALA: %s%s · partida: %s" % [
				"Eres el anfitrión" if host else "Conectado", NetSession.relay_code,
				("" if NetSession.relay_public else " (no aparece en la lista)") if host else "",
				GameSession.MODE_NAMES[int(NetSession.roster.get("mode", 0))]]
	elif host:
		_info.text = "Eres el anfitrión · tu IP: %s · puerto %d" % [_local_ips(), NetSession.DEFAULT_PORT]
	else:
		_info.text = "Conectado al anfitrión · partida: %s" % GameSession.MODE_NAMES[int(NetSession.roster.get("mode", 0))]
	_rebuild_roster()
	_wait_panel.visible = _phase == "wait"
	_cards_row.visible = _phase == "select"
	_track_panel.visible = _phase == "track" and not host
	_picker.visible = _phase == "track" and host
	_root.visible = not _picker.visible   # el selector de pista ocupa toda la pantalla
	_help.visible = not _picker.visible
	_touch_labels(host)
	match _phase:
		"wait": _refresh_wait(host)
		"select": _refresh_select(host)
		"track": _refresh_track()


## Nombres de los botones en pantalla según la fase.
func _touch_labels(host: bool) -> void:
	var labels := {"confirm": "OK", "back": "SALIR", "select": "PERFIL"}
	match _phase:
		"wait":
			if host:
				labels.merge({"start": "CONTINUAR ▶"})
		"select":
			labels = {"confirm": "LISTO", "back": "ATRÁS", "swap": "ACOMPAÑANTE", "lb": "◄ OTRO", "rb": "OTRO ►",
					"select": "PERFIL", "start": "SEGUIR ▶"}
		"track":
			labels = {"confirm": "¡A CORRER!", "back": "ATRÁS"} if host else {"back": "SALIR"}
	TouchControls.set_menu(self, labels)


func _refresh_wait(host: bool) -> void:
	var r: Dictionary = NetSession.roster
	var mode := int(r.get("mode", 0))
	_mode_title.text = GameSession.MODE_NAMES[mode].to_upper()
	_mode_help.text = MODE_HELP[mode]
	var texts := {
		"mode": "Modo:  %s" % GameSession.MODE_NAMES[mode],
		"bots": "Bots:  %d" % r["bots"],
		"difficulty": "Dificultad de los bots:  %s" % BotProfile.level_name(int(r.get("difficulty", 2))),
		"laps": "Vueltas:  %s" % ("según los corredores" if mode == GameSession.Mode.ELIM else str(r["laps"])),
		"ff": "Fuego amigo:  %s" % ("sí" if r["friendly_fire"] else "no"),
		"go": "Continuar: elegir personajes y karts",
	}
	for i in OPTIONS.size():
		var chosen := host and i == _option
		var text: String = texts[OPTIONS[i]]
		if chosen and OPTIONS[i] != "go":
			text = text.replace(":  ", ":  ◀ ") + " ▶"
		_option_rows[i].text = ("▶  " if chosen else "     ") + text
		_option_rows[i].modulate = Color(1.0, 0.85, 0.35) if chosen else Color(0.9, 0.92, 1.0)
		_option_rows[i].visible = host or OPTIONS[i] != "go"
	_help.text = "▲ ▼ elegir opción · ◀ ▶ cambiarla · Start / Enter: continuar cuando estén todos · B: cerrar la sala · Select / P: perfil" \
			if host else "Esperando a que el anfitrión continúe… · B / Esc: salir · Select / P: perfil"


func _refresh_select(host: bool) -> void:
	var drv := _characters[_driver_idx]
	var veh := _vehicles[_veh_idx]
	var mate_idx := _gunner_idx if _seats == 2 else _companion
	var mate: CharacterData = _characters[mate_idx] if mate_idx >= 0 else null
	var key := "%s:%s:%s" % [veh.id, drv.id, mate.id if mate else ""]
	var delta := KartBuild.combine(veh, drv, mate)
	var mate_text := ""
	if _seats == 1:
		mate_text = "Y: añadir acompañante" if _companion < 0 else "Te acompaña: ◀ %s ▶  (Y: quitar)" % mate.display_name
	_cards[0].show_state({
		"character": drv, "vehicle": veh, "driver": drv, "gunner": mate, "body_color": veh.body_color, "bar_color": drv.color,
		"header": "Tu kart" + (" · Conductor" if _seats == 2 else ""), "ready": _ready_flag,
		"char_idx": _driver_idx, "veh_idx": _veh_idx, "veh_locked": false, "delta": delta,
		"synergy": _synergy(drv, veh), "preview_key": key, "companion": mate_text,
	})
	_cards[1].visible = _seats == 2
	if _seats == 2:
		_cards[1].show_state({
			"character": mate, "vehicle": veh, "driver": drv, "gunner": mate, "body_color": veh.body_color, "bar_color": mate.color,
			"header": "Artillero (2.º jugador)", "ready": _ready_flag,
			"char_idx": _gunner_idx, "veh_idx": _veh_idx, "veh_locked": true, "delta": delta,
			"synergy": "", "preview_key": key,
		})
	var ready_n := 0
	for id in NetSession.roster["peers"]:
		ready_n += 1 if NetSession.roster["peers"][id].get("ready", false) else 0
	_help.text = "◀ ▶ personaje · ▲ ▼ kart · Y: acompañante (LB/RB lo cambian) · A: listo · B: quitar listo / %s\n" % ("volver a la sala" if host else "salir") \
			+ "Otro mando en esta PC: A para subir como artillero, B para bajar   —   Listos: %d/%d%s" % [ready_n, NetSession.peer_count(),
					"  (hacen falta 2 karts: añade bots en la sala)" if NetSession.peer_count() + int(NetSession.roster["bots"]) < 2 else ""]


func _refresh_track() -> void:
	var track := DataCatalog.track(StringName(NetSession.roster.get("track", "")))
	var mode := int(NetSession.roster.get("mode", 0))
	var note := GameSession.MODE_NAMES[mode]
	if mode == GameSession.Mode.CUP:
		var all := DataCatalog.tracks()
		for i in all.size():
			if all[i].id == track.id:
				note = "%s completa (4 pistas)" % Cups.title(i / Cups.SIZE)
	elif mode == GameSession.Mode.ELIM and track.open:
		note = "Esta pista no tiene vueltas: en eliminación se correrá %s" % DataCatalog.tracks()[0].display_name
	_track_art.texture = ArtLibrary.track(track.id)
	_track_name.text = "%s  ·  %s" % [track.display_name, note]
	_track_desc.text = "%s\n%.1f km" % [track.description, track.course_m() / 1000.0]
	_picker.set_note(note + "  ·  A: ¡a correr!  ·  B: volver a personajes")
	_help.text = "" if NetSession.is_host() else "B / Esc: salir"


func _synergy(c: CharacterData, v: VehicleData) -> String:
	if c.likes.has(v.id):
		return "★ %s se siente a gusto en este vehículo" % c.display_name
	if c.dislikes.has(v.id):
		return "✗ %s no se lleva bien con este vehículo" % c.display_name
	return ""


## Quién está en la sala. En la primera fase solo nombres; después, su personaje, acompañante y kart.
func _rebuild_roster() -> void:
	for c in _roster_box.get_children():
		_roster_box.remove_child(c)
		c.queue_free()
	var ids: Array = NetSession.roster["peers"].keys()
	ids.sort()
	var me := NetSession.my_id()
	for id in ids:
		var p: Dictionary = NetSession.roster["peers"][id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var two := int(p.get("seats", 1)) == 2
		var who := "%s%s%s" % [p.get("name", "?"), " (tú)" if id == me else "", "  ·  2 jugadores" if two else ""]
		var txt := Label.new()
		txt.add_theme_font_size_override("font_size", 16)
		var crowded := ids.size() > 5   # con muchos equipos, una línea por equipo
		if crowded:
			row.add_theme_constant_override("separation", 5)
			_roster_box.add_theme_constant_override("separation", 2)
		if _phase == "wait":
			txt.add_theme_font_size_override("font_size", 17 if ids.size() > 8 else 22)
			txt.text = "✔  " + who
		else:
			var art := Vector2(36, 32) if crowded else Vector2(76, 56)
			var driver := DataCatalog.character(StringName(p.get("driver", "")))
			var vehicle := DataCatalog.vehicle(StringName(p.get("vehicle", "")))
			row.add_child(_art_rect(ArtLibrary.character(driver.id), art))
			var mate := String(p.get("gunner", "") if two else p.get("companion", ""))
			if mate != "":
				row.add_child(_art_rect(ArtLibrary.character(DataCatalog.character(StringName(mate)).id), Vector2(art.y, art.y)))
			if not crowded:
				row.add_child(_art_rect(ArtLibrary.vehicle(vehicle.id), art))
			var state := "✔ LISTO" if p.get("ready", false) else "eligiendo…"
			if crowded:
				txt.add_theme_font_size_override("font_size", 14)
				txt.text = "%s  ·  %s" % [who, state]
			else:
				txt.text = "%s\n%s en %s\n%s" % [who, driver.display_name, vehicle.display_name, state]
			txt.modulate = Color(0.4, 1.0, 0.5) if p.get("ready", false) else Color.WHITE
		row.add_child(txt)
		_roster_box.add_child(row)
	if _phase == "wait" and ids.size() < NetSession.MAX_KARTS:
		var more := _label(_roster_box, 18, Color(0.7, 0.73, 0.82))
		more.text = "…  esperando jugadores (%d/%d)" % [ids.size(), NetSession.MAX_KARTS]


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
