extends Control
## Multijugador en línea. Por el servidor de salas: crear una sala (con código, visible o no en la lista) o buscar
## partidas y entrar. Directo: crear una partida en esta PC o unirse por IP.
## Todo se maneja con mando salvo escribir la dirección del servidor, un código o una IP, que requiere teclado.

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
const LOBBY := "res://scenes/menu/online_lobby.tscn"
const SETTINGS_PATH := "user://settings.cfg"
## Dirección del servidor de salas ya puesta (no se muestra): "servidor.txt" junto al .exe o, si no, el archivo que
## se incluye en el build. Ninguno de los dos se sube al repositorio.
const SERVER_FILE := "servidor.txt"
const BUILT_IN_SERVER := "res://servidor.local.txt"
const ITEMS: Array[String] = ["browse", "create", "host", "join", "server", "back"]
const PHASE_NAMES := {"wait": "esperando jugadores", "select": "eligiendo personajes", "track": "eligiendo pista", "race": "en carrera"}

## "menu", "browse" (lista de partidas), "text" (escribiendo) o "wait" (conectando)
var _state := "menu"
var _text_for := ""           ## "join" (IP), "server" (dirección) o "code"
var _sel := 0
var _room_sel := 0
var _rooms: Array = []
var _public := true
var _server := ""
var _items: Array[String] = []   ## ITEMS sin "server" cuando la dirección ya viene puesta
var _labels: Array[Label] = []
var _menu_box: VBoxContainer
var _room_box: VBoxContainer
var _status: Label
var _entry: LineEdit
var _browser := RelayBrowser.new()
var _input := MenuInput.new()


func _ready() -> void:
	var reason := NetSession.last_error   # por qué se volvió aquí (sala cerrada, otra versión...)
	NetSession.leave()
	NetSession.last_error = ""
	var preset := _preset_server()
	_server = preset if preset != "" else _load("server_address", "")
	_items = ITEMS.duplicate()
	if preset != "":
		_items.erase("server")
	_public = _load("room_public", "1") == "1"
	add_child(UiKit.make_background())
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(760, 0)
	add_child(box)
	_label(box, 44).text = "Multijugador en línea"
	var info := _label(box, 16)
	info.text = "1 o 2 jugadores por PC, con una sola vista. Hasta 12 karts (humanos + bots)."
	info.modulate = Color(0.75, 0.78, 0.85)
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 8)
	box.add_child(_menu_box)
	for i in _items.size():
		_labels.append(_label(_menu_box, 28))
	_room_box = VBoxContainer.new()
	_room_box.add_theme_constant_override("separation", 6)
	box.add_child(_room_box)
	_entry = LineEdit.new()
	_entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_entry.add_theme_font_size_override("font_size", 28)
	_entry.visible = false
	_entry.text_submitted.connect(_on_text_submitted)
	box.add_child(_entry)
	_status = _label(box, 18)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = reason
	NetSession.connected_to_host.connect(_on_connected)
	NetSession.connection_failed.connect(_on_failed)
	NetSession.roster_changed.connect(_on_roster)
	_browser.rooms_received.connect(_on_rooms)
	_browser.failed.connect(func(why: String) -> void:
		_status.text = why
		_rooms = []
		_refresh())
	_refresh()


func _label(parent: Node, size_px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _exit_tree() -> void:
	_browser.close()
	for pair: Array in [[NetSession.connected_to_host, _on_connected], [NetSession.connection_failed, _on_failed],
			[NetSession.roster_changed, _on_roster]]:
		if (pair[0] as Signal).is_connected(pair[1]):
			(pair[0] as Signal).disconnect(pair[1])


# --- Entrada ------------------------------------------------------------------------------------

func _enter_tree() -> void:
	TouchControls.set_menu(self, {"confirm": "OK", "back": "ATRÁS", "swap": "ACTUALIZAR"})


func _process(_delta: float) -> void:
	_browser.poll()
	for e in _input.poll():
		handle_action(String(e["action"]))


func handle_action(action: String) -> void:
	match _state:
		"menu":
			match action:
				"up": _move(-1)
				"down": _move(1)
				"left", "right":
					if _items[_sel] == "create":
						_toggle_public()
				"confirm", "start": _activate()
				"back": get_tree().change_scene_to_file(MAIN_MENU)
		"browse":
			var n := _rooms.size() + 1   # la última fila es "escribir un código"
			match action:
				"up": _room_sel = posmod(_room_sel - 1, n)
				"down": _room_sel = posmod(_room_sel + 1, n)
				"confirm", "start": _pick_room()
				"swap", "select": _open_browser()
				"back": _show_menu()
			if _state == "browse":
				_refresh()
		"text", "wait":
			if action == "back":
				_show_menu()
			elif action == "confirm" and _state == "text" and TouchControls.enabled:
				_on_text_submitted(_entry.text)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE:
		if _state == "menu":
			get_tree().change_scene_to_file(MAIN_MENU)
		else:
			_show_menu()
		return
	if _state == "text" or _state == "wait":
		return  # el campo de texto se queda con el teclado
	match event.keycode:
		KEY_UP: handle_action("up")
		KEY_DOWN: handle_action("down")
		KEY_LEFT: handle_action("left")
		KEY_RIGHT: handle_action("right")
		KEY_ENTER, KEY_KP_ENTER: handle_action("confirm")
		KEY_F5: handle_action("swap")


func _move(d: int) -> void:
	_sel = posmod(_sel + d, _items.size())
	_refresh()


func _toggle_public() -> void:
	_public = not _public
	_save("room_public", "1" if _public else "0")
	_refresh()


func _activate() -> void:
	match _items[_sel]:
		"browse":
			if _need_server():
				_open_browser()
		"create":
			if _need_server():
				_connecting("Creando la sala…")
				if NetSession.host_relay(_address(), _public, _port()) != OK:
					_on_failed()
		"host":
			if NetSession.host_game() == OK:
				get_tree().change_scene_to_file(LOBBY)
			else:
				_status.text = NetSession.last_error
		"join": _ask("join", "IP del anfitrión (ej. 192.168.1.20)", _load("last_address", ""))
		"server": _ask("server", "Dirección del servidor de salas (nombre o IP)", _server)
		"back": get_tree().change_scene_to_file(MAIN_MENU)


func _need_server() -> bool:
	if _server != "":
		return true
	_ask("server", "Dirección del servidor de salas (nombre o IP)", "")
	return false


## "servidor" o "servidor:puerto".
func _address() -> String:
	return _server.get_slice(":", 0) if _server.count(":") == 1 else _server


func _port() -> int:
	var p := int(_server.get_slice(":", 1)) if _server.count(":") == 1 else 0
	return p if p > 0 else NetSession.DEFAULT_PORT


# --- Lista de partidas ----------------------------------------------------------------------

func _open_browser() -> void:
	_state = "browse"
	_status.text = "Buscando partidas…"
	_browser.refresh(_address(), _port(), NetSession.version_tag())
	_refresh()


func _on_rooms(rooms: Array) -> void:
	_rooms = rooms
	_room_sel = clampi(_room_sel, 0, _rooms.size())
	if _state == "browse":
		_status.text = "No hay partidas visibles. Crea una o entra con un código." if _rooms.is_empty() else ""
		_refresh()


## Texto de una partida de la lista.
static func room_text(r: Dictionary) -> String:
	var info: Dictionary = r.get("info", {})
	var mode := clampi(int(info.get("mode", 0)), 0, GameSession.MODE_NAMES.size() - 1)
	var text := "%s  ·  %s  ·  %d equipo(s) + %d bots  ·  %s" % [info.get("name", "?"), GameSession.MODE_NAMES[mode], int(r.get("players", 1)),
			int(info.get("bots", 0)), PHASE_NAMES.get(info.get("phase", "wait"), "")]
	if not r.get("compatible", true):
		text += "  ·  otra versión"
	return text


func _pick_room() -> void:
	if _room_sel >= _rooms.size():
		_ask("code", "Código de la sala (5 letras o números)", "")
		return
	var r: Dictionary = _rooms[_room_sel]
	if not r.get("compatible", true):
		_status.text = "Esa sala usa otra versión del juego"
		return
	_join_code(str(r["code"]))


func _join_code(code: String) -> void:
	_browser.close()
	_connecting("Entrando a la sala %s…" % code)
	if NetSession.join_relay(_address(), code, _port()) != OK:
		_on_failed()


# --- Texto y conexión ------------------------------------------------------------------------

func _ask(what: String, placeholder: String, text: String) -> void:
	_state = "text"
	_text_for = what
	_entry.placeholder_text = placeholder
	_entry.text = text
	_entry.editable = true
	_status.text = "%s — escribe y pulsa Enter (Esc: cancelar)" % placeholder
	_refresh()
	_entry.grab_focus()
	_entry.caret_column = _entry.text.length()


func _on_text_submitted(text: String) -> void:
	var value := text.strip_edges()
	match _text_for:
		"server":
			_server = value
			_save("server_address", value)
			_show_menu()
		"code":
			var code: String = RelayBrowser.P.clean_code(value)
			if code.length() == RelayBrowser.P.CODE_LENGTH:
				_join_code(code)
			else:
				_status.text = "El código tiene %d letras o números" % RelayBrowser.P.CODE_LENGTH
		"join":
			if value == "":
				return
			_connecting("Conectando con %s…" % value)
			if NetSession.join_game(value) != OK:
				_on_failed()
			else:
				_save("last_address", value)


func _connecting(text: String) -> void:
	_state = "wait"
	_status.text = text
	_refresh()


## Entrar como invitado: la señal llega al conectar.
func _on_connected() -> void:
	get_tree().change_scene_to_file(LOBBY)


## Crear una sala: se pasa a la sala cuando el servidor da el código.
func _on_roster() -> void:
	if _state == "wait" and NetSession.is_host() and NetSession.relay_code != "":
		get_tree().change_scene_to_file(LOBBY)


func _on_failed() -> void:
	var why := NetSession.last_error
	_show_menu()
	_status.text = why if why != "" else "No se pudo conectar"


func _show_menu() -> void:
	_browser.close()
	NetSession.leave()
	_state = "menu"
	_entry.release_focus()
	_status.text = ""
	_refresh()


func _refresh() -> void:
	_menu_box.visible = _state == "menu"
	_room_box.visible = _state == "browse"
	_entry.visible = _state == "text"
	var texts := {
		"browse": "Buscar partidas en el servidor",
		"create": "Crear sala en el servidor  ◀ %s ▶" % ("visible en la lista" if _public else "solo con código"),
		"host": "Crear partida directa (misma red)",
		"join": "Unirse por IP",
		"server": "Servidor: %s" % (_server if _server != "" else "sin configurar"),
		"back": "Volver",
	}
	for i in _labels.size():
		_paint(_labels[i], texts[_items[i]], i == _sel)
	for c in _room_box.get_children():
		_room_box.remove_child(c)
		c.queue_free()
	if _state == "browse":
		for i in _rooms.size() + 1:
			var l := _label(_room_box, 20)
			_paint(l, room_text(_rooms[i]) if i < _rooms.size() else "Escribir un código…", i == _room_sel)
		var help := _label(_room_box, 15)
		help.text = "A / Enter: entrar · Y / F5: actualizar la lista · B / Esc: volver"
		help.modulate = Color(0.75, 0.78, 0.85)


func _paint(l: Label, text: String, chosen: bool) -> void:
	l.text = ("▶ " if chosen else "   ") + text
	l.modulate = Color.WHITE if chosen else Color(0.6, 0.6, 0.65)
	l.add_theme_stylebox_override("normal", UiKit.item_style(chosen))


# --- Ajustes guardados -------------------------------------------------------------------------

func _preset_server() -> String:
	for path in [OS.get_executable_path().get_base_dir().path_join(SERVER_FILE), BUILT_IN_SERVER]:
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var line := f.get_line().strip_edges()
			if line != "":
				return line
	return ""


func _load(key: String, fallback: String) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		return str(cfg.get_value("net", key, fallback))
	return fallback


func _save(key: String, value: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("net", key, value)
	cfg.save(SETTINGS_PATH)
