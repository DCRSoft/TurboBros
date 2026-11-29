extends Control
## Sala de preparación: cada jugador se une pulsando su botón (A en mando, Espacio = teclado J1, K = teclado J2).
## Reparte automáticamente en karts (ver LobbyModel) y permite cambiar de kart, rol, equipo, bots, dificultad, vueltas y
## fuego amigo. Diseño de placas de metal: cuatro tarjetas de kart y cuatro casillas de opciones.

const SELECT := "res://scenes/menu/select.tscn"
const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
const KART_COLORS: Array[Color] = [
	Color(0.85, 0.15, 0.15), Color(0.2, 0.4, 0.9), Color(0.2, 0.75, 0.3), Color(0.95, 0.8, 0.15),
]

var model := LobbyModel.new()
var _input := MenuInput.new()
var _cards: Array[LobbyCard] = []
var _tile_bots: LobbyTile
var _tile_laps: LobbyTile
var _tile_ff: LobbyTile
var _tile_grid: LobbyTile
var _help: Label
var _dialog: ProfileDialog


func _ready() -> void:
	GameSession.reset()
	AudioManager.ensure_menu_music()
	model.restore_memory(InputManager.get_devices())   # los jugadores de la carrera anterior siguen activos
	add_child(UiKit.make_background())
	TouchControls.set_menu(self, {"confirm": "UNIRSE / PERFIL", "back": "SALIR", "swap": "CAMBIAR ROL", "track": "NIVEL BOTS",
			"lb": "BOTS −", "rb": "BOTS +", "lt": "VUELTAS −", "rt": "VUELTAS +", "select": "FUEGO AMIGO", "start": "INICIAR ▶"})

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 22
	root.offset_right = -22
	root.offset_top = 14
	root.offset_bottom = -12
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	# Barra superior: logo, título y siguiente paso
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png") as Texture2D
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(270, 84)
	top.add_child(logo)
	top.add_child(_plate("SALA DE PREPARACIÓN", "v%s" % GameVersion.current, Color(0.75, 0.78, 0.85), 24))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	top.add_child(_plate("SIGUIENTE PASO:", "PERSONAJES Y KARTS ▶", Color(0.95, 0.75, 0.25), 18))

	# Tarjetas de kart
	var cards := HBoxContainer.new()
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 14)
	root.add_child(cards)
	for i in LobbyModel.MAX_KARTS:
		var c := LobbyCard.new()
		cards.add_child(c)
		c.slot = i
		_cards.append(c)

	# Opciones
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 14)
	root.add_child(tiles)
	_tile_bots = LobbyTile.new()
	_tile_laps = LobbyTile.new()
	_tile_ff = LobbyTile.new()
	_tile_grid = LobbyTile.new()
	for t in [_tile_bots, _tile_laps, _tile_ff, _tile_grid]:
		tiles.add_child(t)

	var help_plate := PanelContainer.new()
	help_plate.add_theme_stylebox_override("panel", UiKit.plate(Color(0.75, 0.77, 0.85), 18))
	root.add_child(help_plate)
	help_plate.visible = not TouchControls.enabled   # en táctil los botones ya dicen qué hacen
	_help = Label.new()
	_help.add_theme_font_size_override("font_size", 15)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.text = "[A / ESPACIO]: UNIRSE  ·  [◄ ►]: KART  ·  [▲ ▼]: EQUIPO  ·  [Y / E / ;]: INTERCAMBIAR CONDUCTOR/ARTILLERO  ·  [B / Q / J]: SALIR  ·  [A / ESPACIO unido]: PERFIL (ALIAS)\n" \
		+ "[START / ENTER]: INICIAR  ·  [ESC]: MENÚ  ·  [F9]: PRUEBA DE RENDIMIENTO  ·  la pista se elige después de los personajes"
	help_plate.add_child(_help)


func _plate(line1: String, line2: String, accent: Color, size_px: int) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.plate(Color(0.9, 0.92, 1.0), 20))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var a := Label.new()
	a.text = line1
	a.add_theme_font_size_override("font_size", size_px)
	a.add_theme_color_override("font_color", accent)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var b := Label.new()
	b.text = line2
	b.add_theme_font_size_override("font_size", maxi(size_px - 6, 12))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	return p


func _process(_delta: float) -> void:
	for e in _input.poll():
		if _dialog == null:   # con el diálogo de perfil abierto, él lee su propio dispositivo
			_handle(e["kind"], e["id"], e["action"])
	model.save_memory()
	_refresh()


func _handle(kind: Seat.DeviceKind, id: int, action: String) -> void:
	var p := model.find(kind, id)
	if p == null:
		if action == "confirm":
			model.add(kind, id)
		elif action == "back" and model.players.is_empty():
			get_tree().change_scene_to_file(MAIN_MENU)
		return
	match action:
		"confirm": _open_profile(p)
		"back": model.remove(p)
		"left": model.move(p, -1)
		"right": model.move(p, 1)
		"up": model.cycle_team(p.kart_slot, -1)
		"down": model.cycle_team(p.kart_slot, 1)
		"swap": model.swap_roles(p.kart_slot)
		"lb": model.set_bots(model.bots - 1)
		"rb": model.set_bots(model.bots + 1)
		"lt": model.set_laps(model.laps - 1)
		"rt": model.set_laps(model.laps + 1)
		"select": model.toggle_friendly_fire()
		"track": model.cycle_difficulty(1)   # X en el mando = dificultad de los bots
		"start": start_race()


func _unhandled_key_input(event: InputEvent) -> void:
	if _dialog != null or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER: start_race()
		KEY_MINUS, KEY_KP_SUBTRACT: model.set_bots(model.bots - 1)
		KEY_EQUAL, KEY_KP_ADD: model.set_bots(model.bots + 1)
		KEY_BRACKETLEFT: model.set_laps(model.laps - 1)
		KEY_BRACKETRIGHT: model.set_laps(model.laps + 1)
		KEY_F: model.toggle_friendly_fire()
		KEY_D: model.cycle_difficulty(1)
		KEY_F9:  # prueba de rendimiento (4 vistas + 4 bots, todo con IA)
			GameSession.setup_benchmark()
			get_tree().change_scene_to_file("res://scenes/race/race.tscn")
		KEY_ESCAPE: get_tree().change_scene_to_file(MAIN_MENU)


## Abre el diálogo de perfil del jugador (A estando ya unido): elegir, crear o borrar su alias.
func _open_profile(p: LobbyModel.Player) -> void:
	_dialog = ProfileDialog.new()
	_dialog.open_for(p.kind, p.device_id)
	add_child(_dialog)
	_dialog.done.connect(func(pid: String) -> void:
		p.profile_id = pid
		_dialog.queue_free()
		_dialog = null)
	_dialog.cancelled.connect(func() -> void:
		_dialog.queue_free()
		_dialog = null)


func start_race() -> void:
	if not model.is_valid():
		return
	model.save_memory()
	model.apply_to_session()
	get_tree().change_scene_to_file(SELECT)


func _device_name(p: LobbyModel.Player) -> String:
	return Seat.device_label(p.kind, p.device_id)


func _refresh() -> void:
	for slot in LobbyModel.MAX_KARTS:
		var m := model.members(slot)
		var team: int = model.teams[slot]
		var list: Array[Dictionary] = []
		for p in m:
			var role := ""
			match model.role_of(p):
				Seat.Role.DRIVER: role = "CONDUCTOR"
				Seat.Role.GUNNER: role = "ARTILLERO"
			list.append({"kind": int(p.kind), "name": _device_name(p), "role": role, "alias": PlayerProfiles.alias_of(p.profile_id)})
		var has_team := team >= 0 and not m.is_empty()
		_cards[slot].set_data(GameSession.TEAM_COLORS[team] if has_team else KART_COLORS[slot], list,
				("EQUIPO %s" % String(GameSession.TEAM_NAMES[team]).to_upper()) if has_team else "",
				GameSession.TEAM_COLORS[team] if has_team else Color(0.5, 0.52, 0.58))
	_tile_bots.set_data("BOTS", "◄ LB/RB ►   ·   X / D: nivel", "%d\n%s" % [model.bots, BotProfile.level_name(model.difficulty).to_upper()],
			"", Color(0.8, 0.2, 0.2))
	_tile_laps.set_data("VUELTAS", "[LT / RT]   ·   [ ] ]", "%d\n%s" % [model.laps, "VUELTA" if model.laps == 1 else "VUELTAS"], "", Color(0.55, 0.57, 0.63))
	_tile_ff.set_data("FUEGO AMIGO", "[SELECT / F]", "SÍ" if model.friendly_fire else "NO", "",
			Color(0.9, 0.5, 0.1) if model.friendly_fire else Color(0.4, 0.42, 0.48), model.friendly_fire)
	_tile_grid.set_data("PARRILLA", "karts en pantalla", "%d / %d KARTS" % [model.kart_count(), LobbyModel.MAX_KARTS],
			"%d corredores en total" % (model.kart_count() + model.bots), Color(0.2, 0.65, 0.3))
