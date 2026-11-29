class_name ProfileDialog
extends Control
## Diálogo para elegir, crear o borrar el perfil de UN dispositivo. Lista: ↑↓ mover, A elegir, B cancelar, Y borrar (dos
## veces). Nuevo perfil: se escribe el alias con el teclado, o con el mando moviendo el cursor por la rejilla de letras
## (A pone la letra, B borra, Start acepta). Lo maneja solo el dispositivo que lo abrió.

signal done(profile_id: String)   ## "" = invitado
signal cancelled

enum Mode { LIST, EDIT }

const ROWS: Array[String] = ["ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ0123", "456789_-.Ñ"]
const GUEST := "__guest__"
const NEW := "__new__"

var kind: Seat.DeviceKind = Seat.DeviceKind.KEYBOARD
var device_id := 0
var mode := Mode.LIST
var text := ""
var message := ""

var _menu_in := MenuInput.new()
var _entries: Array[String] = []
var _sel := 0
var _cx := 0
var _cy := 0
var _confirm_delete := ""
var _panel: PanelContainer
var _box: VBoxContainer
var _blink := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.plate(Color(0.9, 0.92, 1.0), 26))
	center.add_child(_panel)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(560, 0)
	_box.add_theme_constant_override("separation", 6)
	_panel.add_child(_box)
	_rebuild_entries()
	_refresh()


func open_for(p_kind: Seat.DeviceKind, p_id: int) -> void:
	kind = p_kind
	device_id = p_id


func _rebuild_entries() -> void:
	_entries.clear()
	_entries.append(GUEST)
	for p in PlayerProfiles.all():
		_entries.append(str(p["id"]))
	if PlayerProfiles.all().size() < PlayerProfiles.MAX_PROFILES:
		_entries.append(NEW)
	var cur := PlayerProfiles.device_profile(kind, device_id)
	_sel = maxi(_entries.find(cur), 0)


func _process(_delta: float) -> void:
	for e in _menu_in.poll():
		if int(e["kind"]) == int(kind) and int(e["id"]) == device_id:
			handle(str(e["action"]))
	if mode == Mode.EDIT:   # parpadeo del cursor del texto
		var b := int(Time.get_ticks_msec() / 400) % 2
		if b != _blink:
			_blink = b
			_refresh()


func handle(action: String) -> void:
	if mode == Mode.LIST:
		match action:
			"up":
				_sel = posmod(_sel - 1, _entries.size())
				_confirm_delete = ""
			"down":
				_sel = posmod(_sel + 1, _entries.size())
				_confirm_delete = ""
			"confirm": _choose()
			"back": cancelled.emit()
			"swap": _delete_selected()
	else:
		match action:
			"left": _cx = posmod(_cx - 1, _row_len(_cy))
			"right": _cx = posmod(_cx + 1, _row_len(_cy))
			"up":
				_cy = posmod(_cy - 1, ROWS.size() + 1)
				_cx = mini(_cx, _row_len(_cy) - 1)
			"down":
				_cy = posmod(_cy + 1, ROWS.size() + 1)
				_cx = mini(_cx, _row_len(_cy) - 1)
			"confirm": _press_cell()
			"back": _backspace_or_exit()
			"start": _accept()
			"swap": _add(" ")
	_refresh()


func _row_len(y: int) -> int:
	return 3 if y == ROWS.size() else ROWS[y].length()


func _choose() -> void:
	var id := _entries[_sel]
	if id == NEW:
		mode = Mode.EDIT
		text = ""
		message = ""
		_cx = 0
		_cy = 0
	elif id == GUEST:
		PlayerProfiles.assign(kind, device_id, "")
		done.emit("")
	else:
		PlayerProfiles.assign(kind, device_id, id)
		done.emit(id)


func _delete_selected() -> void:
	var id := _entries[_sel]
	if id == GUEST or id == NEW:
		return
	if _confirm_delete != id:
		_confirm_delete = id
		message = "¿Borrar «%s»? Pulsa Y / Supr otra vez" % PlayerProfiles.alias_of(id)
		return
	PlayerProfiles.delete(id)
	_confirm_delete = ""
	message = "Perfil borrado"
	_rebuild_entries()


func _press_cell() -> void:
	if _cy < ROWS.size():
		_add(ROWS[_cy][_cx])
	else:
		match _cx:
			0: _add(" ")
			1: _backspace()
			2: _accept()


func _add(c: String) -> void:
	if text.length() < PlayerProfiles.MAX_ALIAS:
		text += c


func _backspace() -> void:
	text = text.left(maxi(text.length() - 1, 0))


func _backspace_or_exit() -> void:
	if text.is_empty():
		mode = Mode.LIST
		message = ""
		_rebuild_entries()
	else:
		_backspace()


func _accept() -> void:
	var clean := PlayerProfiles.sanitize(text)
	if clean.length() < 2:
		message = "El alias necesita al menos 2 caracteres"
		return
	if PlayerProfiles.is_taken(clean):
		message = "Ya existe un perfil con ese alias"
		return
	var id := PlayerProfiles.create(clean)
	if id == "":
		message = "No se pudo crear el perfil"
		return
	PlayerProfiles.assign(kind, device_id, id)
	done.emit(id)


## Teclado: escribir directamente el alias (solo cuando se está creando).
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if mode == Mode.LIST:
		match event.keycode:
			KEY_DELETE: _delete_selected()
			KEY_ENTER, KEY_KP_ENTER: _choose()
			KEY_ESCAPE: cancelled.emit()
			_: return
		_refresh()
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_BACKSPACE: _backspace()
		KEY_ENTER, KEY_KP_ENTER: _accept()
		KEY_ESCAPE:
			mode = Mode.LIST
			message = ""
			_rebuild_entries()
		_:
			if event.unicode < 32:
				return
			var c := String.chr(event.unicode)
			if c != " " and PlayerProfiles.sanitize("a" + c).length() != 2:
				return
			_add(c.to_upper())
	_refresh()
	get_viewport().set_input_as_handled()


# --- Dibujo -----------------------------------------------------------------------------------------

func _label(parent: Node, t: String, size_px: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _refresh() -> void:
	if _box == null:
		return
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var strip := PauseMenu.HazardStrip.new()
	strip.custom_minimum_size = Vector2(0, 14)
	_box.add_child(strip)
	_label(_box, "PERFIL DE JUGADOR", 34, Color(1.0, 0.7, 0.2))
	var who := Seat.device_label(kind, device_id)
	TouchControls.set_menu(self, {"confirm": "OK", "back": "ATRÁS", "swap": "BORRAR"} if mode == Mode.LIST
			else {"confirm": "OK", "back": "BORRAR LETRA", "swap": "ESPACIO", "start": "ACEPTAR"})
	_label(_box, who, 16, Color(0.75, 0.8, 0.9))
	if mode == Mode.LIST:
		_draw_list()
	else:
		_draw_edit()
	if message != "":
		_label(_box, message, 16, Color(1.0, 0.85, 0.4))


func _draw_list() -> void:
	for i in _entries.size():
		var id := _entries[i]
		var name_text := ""
		var sub := ""
		match id:
			GUEST:
				name_text = "Invitado"
				sub = "sin perfil, no guarda estadísticas"
			NEW:
				name_text = "+ Nuevo perfil"
			_:
				name_text = PlayerProfiles.alias_of(id)
				sub = PlayerProfiles.summary(id)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiKit.item_style(i == _sel))
		var v := VBoxContainer.new()
		row.add_child(v)
		_label(v, name_text, 24)
		if sub != "":
			_label(v, sub, 13, Color(0.82, 0.86, 0.95))
		_box.add_child(row)
	_label(_box, "↑ ↓ mover  ·  A / Enter elegir  ·  B cancelar  ·  Y / Supr borrar", 14, Color(0.8, 0.84, 0.94))


func _draw_edit() -> void:
	var shown := text + ("_" if _blink == 0 else " ")
	var field := PanelContainer.new()
	field.add_theme_stylebox_override("panel", UiKit.item_style(true))
	_label(field, shown, 34)
	_box.add_child(field)
	var grid := GridContainer.new()
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_box.add_child(grid)
	for y in ROWS.size():
		for x in ROWS[y].length():
			grid.add_child(_cell(ROWS[y][x], x == _cx and y == _cy, 46))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_child(bar)
	var names: Array[String] = ["ESPACIO", "BORRAR", "LISTO"]
	for i in 3:
		bar.add_child(_cell(names[i], _cy == ROWS.size() and _cx == i, 150))
	_label(_box, "Teclado: escribe y Enter  ·  Mando: A letra · B borrar · Start listo", 14, Color(0.8, 0.84, 0.94))


func _cell(t: String, selected: bool, w: float) -> Control:
	var l := Label.new()
	l.text = t
	l.custom_minimum_size = Vector2(w, 40)
	l.add_theme_font_size_override("font_size", 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_stylebox_override("normal", UiKit.item_style(selected))
	return l
