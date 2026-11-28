class_name TrackPicker
extends Control
## Selector de pista con el arte de cada mapa: cuadrícula de miniaturas y ficha de la pista elegida. Lo usa la sala en
## línea (el anfitrión elige pista aquí); la pantalla de pista local tiene su propia versión con vueltas y dificultad.

const COLUMNS := 4
const PAGE := 8   ## pistas por página (dos copas: una por fila)

var tracks: Array[TrackData] = []
var index := 0

var _title: Label
var _note := ""
var _tiles: Array[PanelContainer] = []
var _styles: Array[StyleBoxTexture] = []
var _big: TextureRect
var _name: Label
var _desc: Label
var _facts: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tracks = DataCatalog.tracks()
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
	title.add_theme_font_size_override("font_size", 30)
	root.add_child(title)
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
		tr.custom_minimum_size = Vector2(140, 160)
		tile.add_child(tr)
		grid.add_child(tile)
		_tiles.append(tile)
		_styles.append(st)
	var side_panel := PanelContainer.new()   # ficha de la pista sobre una placa
	body.add_child(side_panel)
	var side := VBoxContainer.new()
	side_panel.add_child(side)
	side.custom_minimum_size = Vector2(320, 0)
	side.add_theme_constant_override("separation", 8)
	_big = TextureRect.new()
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_big.custom_minimum_size = Vector2(320, 320)
	side.add_child(_big)
	_name = _label(side, 24, Color.WHITE)
	_desc = _label(side, 15, Color(0.75, 0.78, 0.88))
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts = _label(side, 16, Color(1.0, 0.85, 0.4))
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var help := _label(root, 16, Color(0.85, 0.87, 0.95))
	help.text = "Mover: stick / flechas  ·  A / Enter: elegir esta pista  ·  B / Esc: volver"
	refresh()


func _label(parent: Node, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func set_current(id: StringName) -> void:
	if tracks.is_empty():
		tracks = DataCatalog.tracks()
	for i in tracks.size():
		if tracks[i].id == id:
			index = i
	if not _tiles.is_empty():
		refresh()


func current_id() -> StringName:
	return tracks[index].id if not tracks.is_empty() else &""


## Texto extra junto al título (modo de juego, copa elegida, controles).
func set_note(text: String) -> void:
	if text != _note:
		_note = text
		if not _tiles.is_empty():
			refresh()


## Mueve la selección por la cuadrícula (se envuelve por los bordes).
func move(dx: int, dy: int) -> void:
	var n := tracks.size()
	var rows := ceili(float(n) / COLUMNS)
	var col := posmod(index % COLUMNS + dx, COLUMNS)
	var row := posmod(index / COLUMNS + dy, rows)
	if dx != 0:   # la última fila puede estar incompleta: se envuelve dentro de ella
		col = posmod(index % COLUMNS + dx, mini(COLUMNS, n - row * COLUMNS))
	index = clampi(row * COLUMNS + col, 0, n - 1)
	refresh()


func refresh() -> void:
	for i in _tiles.size():   # solo se ve la página de la pista elegida
		_tiles[i].visible = i / PAGE == index / PAGE
	if _title != null and not tracks.is_empty():
		_title.text = "Elige la pista   ·   página %d de %d" % [index / PAGE + 1, ceili(float(tracks.size()) / PAGE)]
		if _note != "":
			_title.text += "\n" + _note
	for i in _tiles.size():
		_styles[i].modulate_color = Color(1.9, 1.05, 0.45) if i == index else Color(0.7, 0.72, 0.8)
		_tiles[i].modulate = Color.WHITE if i == index else Color(0.75, 0.75, 0.8)
	if tracks.is_empty():
		return
	var t := tracks[index]
	_big.texture = ArtLibrary.track(t.id)
	_name.text = t.display_name
	_desc.text = t.description
	_facts.text = "Largo: %.1f km  ·  Ambiente: %s" % [t.course_m() / 1000.0, DataCatalog.theme(t.theme).display_name]
