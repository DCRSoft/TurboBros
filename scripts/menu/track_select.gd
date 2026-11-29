extends Control
## Elección de pista tras elegir personajes: cuadrícula con el mapa de cada pista y su ficha (nombre, descripción,
## largo, tema y vueltas). Cualquier jugador mueve la selección; confirmar o Start arranca la carrera.
## Dos modos: carrera libre (una pista) o copa (se elige una fila: 4 pistas seguidas). Se cambia con Y, X o Select del
## mando (C / Tab en teclado), o subiendo desde la primera fila hasta las pestañas y moviendo a los lados.

const RACE := "res://scenes/race/race.tscn"
const SELECT := "res://scenes/menu/select.tscn"
const COLUMNS := 4
const PAGE := 8   ## pistas por página (dos copas: una por fila)

var tracks: Array[TrackData] = []
var index := 0
var laps := 3
var difficulty := 2
var mode := 0   ## GameSession.Mode
var cup_mode: bool:
	get:
		return mode == GameSession.Mode.CUP
	set(v):
		mode = GameSession.Mode.CUP if v else GameSession.Mode.FREE
var on_tabs := false   ## el cursor está en las pestañas de modo
var _tabs: Array[Label] = []
var _input := MenuInput.new()
var _title: Label
var _tiles: Array[PanelContainer] = []
var _styles: Array[StyleBoxTexture] = []
var _big: TextureRect
var _name: Label
var _desc: Label
var _facts: Label
var _help: Label
var _ready_to_go := false


func _ready() -> void:
	tracks = DataCatalog.tracks()
	for i in tracks.size():
		if tracks[i].id == GameSession.track_id:
			index = i
	laps = clampi(GameSession.laps, 1, LobbyModel.MAX_LAPS)
	difficulty = clampi(GameSession.difficulty, 0, BotProfile.NAMES.size() - 1)
	mode = int(GameSession.memory.get("mode", GameSession.Mode.FREE))
	add_child(UiKit.make_background())
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 16
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var title := Label.new()
	title.text = "Elige la pista"
	_title = title
	title.add_theme_font_size_override("font_size", 28)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)
	for text in GameSession.MODE_NAMES:
		var tab := Label.new()
		tab.text = text
		tab.custom_minimum_size = Vector2(230, 0)
		tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.add_theme_font_size_override("font_size", 24)
		top.add_child(tab)
		_tabs.append(tab)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(title)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	for t in tracks:
		var tile := PanelContainer.new()
		var st := UiKit.plate(Color(0.8, 0.82, 0.88), 18)
		tile.add_theme_stylebox_override("panel", st)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var tr := TextureRect.new()
		tr.texture = ArtLibrary.track(t.id)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.custom_minimum_size = Vector2(150, 170)
		tile.add_child(tr)
		grid.add_child(tile)
		_tiles.append(tile)
		_styles.append(st)
	var side_panel := PanelContainer.new()   # ficha de la pista sobre una placa
	body.add_child(side_panel)
	var side := VBoxContainer.new()
	side_panel.add_child(side)
	side.custom_minimum_size = Vector2(340, 0)
	side.add_theme_constant_override("separation", 8)
	_big = TextureRect.new()
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_big.custom_minimum_size = Vector2(340, 340)
	side.add_child(_big)
	_name = _label(side, 26, Color.WHITE)
	_desc = _label(side, 15, Color(0.75, 0.78, 0.88))
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts = _label(side, 17, Color(1.0, 0.85, 0.4))
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help = _label(root, 17, Color(0.85, 0.87, 0.95))
	_refresh()


func _label(parent: Node, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _enter_tree() -> void:
	TouchControls.set_menu(self, {"confirm": "OK", "back": "ATRÁS", "swap": "MODO", "lb": "VUELTAS −", "rb": "VUELTAS +",
			"lt": "NIVEL −", "rt": "NIVEL +", "start": "¡A CORRER!"})


func _process(_delta: float) -> void:
	for ev in _input.poll():
		match ev["action"]:
			"left": move(-1, 0)
			"right": move(1, 0)
			"up": move(0, -1)
			"down": move(0, 1)
			"lb": set_laps(laps - 1)
			"rb": set_laps(laps + 1)
			"lt": cycle_difficulty(-1)
			"rt": cycle_difficulty(1)
			"confirm":
				if on_tabs:
					on_tabs = false
				else:
					start_race()
			"start": start_race()
			"swap", "track", "select": toggle_mode()
			"back": go_back()
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER: start_race()
			KEY_ESCAPE: go_back()
			KEY_MINUS, KEY_BRACKETLEFT: set_laps(laps - 1)
			KEY_EQUAL, KEY_BRACKETRIGHT: set_laps(laps + 1)
			KEY_D: cycle_difficulty(1)
			KEY_C, KEY_TAB: toggle_mode()


## Mueve la selección por la cuadrícula (se envuelve por los bordes).
func move(dx: int, dy: int) -> void:
	if on_tabs:   # en las pestañas: a los lados cambia de modo, abajo (o arriba) vuelve a las pistas
		if dx != 0:
			toggle_mode(dx)
		if dy != 0:
			on_tabs = false
		return
	if dy < 0 and index / COLUMNS == 0:   # arriba desde la primera fila: pestañas de modo
		on_tabs = true
		return
	if cup_mode:   # en copa se elige una fila entera
		var cups := ceili(float(tracks.size()) / COLUMNS)
		index = posmod(index / COLUMNS + dy + dx, cups) * COLUMNS
		return
	var n := tracks.size()
	var rows := ceili(float(n) / COLUMNS)
	var col := posmod(index % COLUMNS + dx, COLUMNS)
	var row := posmod(index / COLUMNS + dy, rows)
	if dx != 0:   # la última fila puede estar incompleta: se envuelve dentro de ella
		col = posmod(index % COLUMNS + dx, mini(COLUMNS, n - row * COLUMNS))
	index = clampi(row * COLUMNS + col, 0, n - 1)


func toggle_mode(dir := 1) -> void:
	mode = posmod(mode + dir, GameSession.MODE_NAMES.size())
	if cup_mode:
		index = index / COLUMNS * COLUMNS


## Copa elegida (fila de la selección).
func selected_cup() -> int:
	return index / COLUMNS


func cycle_difficulty(dir: int) -> void:
	difficulty = posmod(difficulty + dir, BotProfile.NAMES.size())


func set_laps(n: int) -> void:
	laps = clampi(n, 1, LobbyModel.MAX_LAPS)


func start_race() -> void:
	if _ready_to_go or (cup_mode and not Cups.is_available(selected_cup())) or (mode == GameSession.Mode.ELIM and tracks[index].open):
		return
	_ready_to_go = true
	set_process(false)
	GameSession.cup = CupRun.create(selected_cup()) if cup_mode else null
	GameSession.memory["mode"] = mode
	GameSession.elimination = mode == GameSession.Mode.ELIM
	if cup_mode:
		index = selected_cup() * COLUMNS
	GameSession.track_id = tracks[index].id
	GameSession.laps = laps
	GameSession.difficulty = difficulty
	var lobby: Dictionary = GameSession.memory.get("lobby", {})
	lobby["track"] = String(tracks[index].id)
	lobby["laps"] = laps
	lobby["difficulty"] = difficulty
	GameSession.memory["lobby"] = lobby
	get_tree().change_scene_to_file(RACE)


func go_back() -> void:
	set_process(false)
	get_tree().change_scene_to_file(SELECT)


func _refresh() -> void:
	for i in _tiles.size():   # solo se ve la página de la pista elegida
		_tiles[i].visible = i / PAGE == index / PAGE
	if _title != null and not tracks.is_empty():
		_title.text = "Elige la pista   ·   página %d de %d" % [index / PAGE + 1, ceili(float(tracks.size()) / PAGE)]
	for i in tracks.size():
		var on := i / COLUMNS == index / COLUMNS if cup_mode else i == index
		_styles[i].modulate_color = Color(1.9, 1.05, 0.45) if on else Color(0.7, 0.72, 0.8)
		_tiles[i].modulate = Color.WHITE if on else Color(0.75, 0.75, 0.8)
	for i in _tabs.size():
		var active := i == mode
		_tabs[i].add_theme_stylebox_override("normal", UiKit.item_style(active))
		_tabs[i].modulate = Color.WHITE if active else Color(0.7, 0.72, 0.8)
		var label: String = GameSession.MODE_NAMES[i]
		_tabs[i].text = "◀ %s ▶" % label if (active and on_tabs) else label
	var t := tracks[index]
	_big.texture = ArtLibrary.track(t.id)
	_name.text = t.display_name
	_desc.text = t.description
	var theme := DataCatalog.theme(t.theme)
	var laps_text := "Recorrido de A a B (una sola pasada)" if t.open else "Vueltas: %d" % laps
	_facts.text = "Largo: %.1f km  ·  %s\nAmbiente: %s  ·  Bots: %s" % [t.course_m() / 1000.0, laps_text, theme.display_name, BotProfile.level_name(difficulty)]
	if cup_mode:
		var ci := selected_cup()
		var names := PackedStringArray()
		for k in Cups.tracks(ci).size():
			names.append("%d. %s" % [k + 1, Cups.tracks(ci)[k].display_name])
		_name.text = Cups.title(ci)
		_desc.text = "\n".join(names)
		_facts.text = ("%d vueltas por carrera  ·  Bots: %s\nGana quien sume más puntos en las 4 carreras" % [laps, BotProfile.level_name(difficulty)]) \
				if Cups.is_available(ci) else "Próximamente: faltan pistas de esta copa"
		_title.text = "Elige la copa"
	if mode == GameSession.Mode.ELIM:
		_facts.text = "No disponible en recorridos de A a B: elige otra pista" if t.open else \
				"Al final de cada vuelta quedan fuera los últimos (2 con 6 o más, 1 con 5 o menos)\nGana quien sobreviva · Bots: %s" % BotProfile.level_name(difficulty)
	_help.text = "Modo: Y / X / Select / C, o sube a las pestañas  ·  Mover: stick / flechas  ·  LB/RB o - / + : vueltas  ·  LT/RT o D: dificultad de los bots  ·  A / Enter: ¡a correr!  ·  B / Esc: volver"
