extends CanvasLayer
## Controles táctiles (autoload TouchControls). Hacen de un dispositivo más (Seat.DeviceKind.TOUCH, uno solo):
## - En carrera: palanca virtual a la izquierda y botones según el rol a la derecha, más PAUSA.
## - En menús, pausa y resultados: cruceta y botones en pantalla; la pantalla se encoge para no taparla.
## Se activan en móviles con pantalla táctil (o con «-- --touch» para probarlos en PC con el ratón).
## Cada pantalla puede dar nombre a sus botones con set_menu(); las carreras avisan con begin_race().

const NO_ROLE := -1          ## carrera en la que nadie juega con la pantalla: solo PAUSA
const MENU_SCALE := 0.72     ## tamaño de los menús mientras se ve la cruceta
const STICK_RADIUS := 105.0
const STICK_DEADZONE := 0.14
const TAP_MS := 90           ## un toque muy corto sigue contando como pulsado este tiempo
const ACCENTS := {"a": Color(0.3, 0.85, 0.4), "y": Color(0.95, 0.35, 0.3), "lb": Color(1.0, 0.7, 0.2),
	"b": Color(0.3, 0.6, 1.0), "x": Color(0.75, 0.75, 0.85), "start": Color(0.75, 0.75, 0.85),
	"confirm": Color(0.3, 0.85, 0.4), "back": Color(0.95, 0.35, 0.3), "hit_l": Color(1.0, 0.7, 0.2),
	"hit_r": Color(1.0, 0.7, 0.2)}
## Orden de los botones secundarios de menú (los que no son cruceta, aceptar ni volver).
const EXTRAS: Array[String] = ["swap", "track", "lb", "rb", "lt", "rt", "select", "start"]
const DEFAULT_MENU := {"confirm": "OK", "back": "ATRÁS"}

var enabled := false
var _menus: Array[Dictionary] = []   ## [{owner, labels}] — manda el último dueño válido y visible
var _race: Node = null
var _role := NO_ROLE
var _buttons: Array[Dictionary] = []   ## [{id, label, pos, radius | rect, shape}]
var _layout_key := ""
var _fingers := {}        ## índice del dedo -> id del botón ("" si ninguno, "stick" la palanca)
var _tapped := {}         ## id -> ms de la última pulsación
var _stick_origin := Vector2.ZERO
var _stick := Vector2.ZERO
var _pad_in_use := false  ## con un mando en uso los botones se esconden hasta volver a tocar
var _canvas: Control
var _backdrop: CanvasLayer
var _scaled: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)
	_backdrop = CanvasLayer.new()   # fondo oscuro alrededor de los menús encogidos
	_backdrop.layer = -10
	var fill := ColorRect.new()
	fill.color = Color(0.035, 0.04, 0.065)
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(fill)
	add_child(_backdrop)
	var forced := OS.get_cmdline_user_args().has("--touch")
	if forced:
		Input.set_emulate_touch_from_mouse(true)
	set_enabled(forced or (OS.has_feature("mobile") and DisplayServer.is_touchscreen_available()))


func set_enabled(v: bool) -> void:
	enabled = v
	visible = v
	_backdrop.visible = false
	release_all()
	_layout_key = ""
	if not v:
		_unscale()
	set_process(v)
	set_process_input(v)


## ¿Se están viendo los botones ahora mismo? (el HUD de carrera se aparta si es así)
func showing() -> bool:
	return enabled and not _pad_in_use


# --- Quién usa la pantalla ---------------------------------------------------------------------

## Da nombre a los botones de menú mientras "owner" exista (y, si es una capa, esté visible).
## labels = {acción: texto}; acciones: confirm, back y las de EXTRAS. La cruceta sale siempre.
## shrink: encoger la pantalla para que los botones no la tapen (no hace falta en paneles pequeños como la pausa).
func set_menu(owner: Node, labels: Dictionary, shrink := true) -> void:
	for m in _menus:
		if m["owner"] == owner:
			m["labels"] = labels
			return
	_menus.append({"owner": owner, "labels": labels, "shrink": shrink})


func clear_menu(owner: Node) -> void:
	_menus = _menus.filter(func(m: Dictionary) -> bool: return m["owner"] != owner)


## Una carrera empieza: role es el del asiento táctil (Seat.Role) o NO_ROLE si nadie juega con la pantalla.
func begin_race(race: Node, role: int) -> void:
	_race = race
	_role = role


func _top_menu() -> Dictionary:
	_menus = _menus.filter(func(m: Dictionary) -> bool: return is_instance_valid(m["owner"]) and (m["owner"] as Node).is_inside_tree())
	for i in range(_menus.size() - 1, -1, -1):
		var o: Node = _menus[i]["owner"]
		if o is CanvasLayer and not (o as CanvasLayer).visible:
			continue
		if o is CanvasItem and not (o as CanvasItem).visible:
			continue
		return _menus[i]
	return {}


func in_race() -> bool:
	return is_instance_valid(_race) and _race.is_inside_tree() and _top_menu().is_empty()


# --- Lectura (la usa InputManager) -------------------------------------------------------------

func pressed(id: String) -> bool:
	if _fingers.values().has(id):
		return true
	return _tapped.has(id) and Time.get_ticks_msec() - int(_tapped[id]) < TAP_MS


## Estado de carrera con los mismos nombres que un mando (ver InputManager.map_pad). Derrapar también acelera:
## así se derrapa con un solo pulgar.
func race_state(role: Seat.Role) -> Dictionary:
	if not in_race():
		return {}
	var gunner := role == Seat.Role.GUNNER
	return {"lx": _stick.x, "ly": _stick.y,
		"a": pressed("a") or pressed("lb"), "y": pressed("y"), "b": pressed("b"), "x": pressed("x"),
		"lb": pressed("hit_l") if gunner else pressed("lb"), "rb": pressed("hit_r") if gunner else false}


## Estado de menú con los mismos nombres que InputManager.read_menu. En carrera solo existe PAUSA ("start").
func menu_state() -> Dictionary:
	var out := {"x": 0.0, "y": 0.0}
	for b in MenuInput.BUTTONS:
		out[b] = false
	if in_race():
		out["start"] = pressed("start")
		return out
	for b in MenuInput.BUTTONS:
		out[b] = pressed(b)
	out["x"] = float(int(pressed("right")) - int(pressed("left")))
	out["y"] = float(int(pressed("down")) - int(pressed("up")))
	return out


# --- Dedos ---------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		# no se esconden si alguien está corriendo con la pantalla (otro jugador puede usar mando)
		if not (is_instance_valid(_race) and _role != NO_ROLE) and not _pad_in_use:
			_pad_in_use = true
			release_all()
	elif event is InputEventScreenTouch:
		if event.pressed:
			if _pad_in_use:   # el primer toque solo vuelve a mostrar los botones
				_pad_in_use = false
				return
			touch_down(event.index, event.position)
		else:
			touch_up(event.index)
	elif event is InputEventScreenDrag:
		touch_move(event.index, event.position)


func touch_down(index: int, at: Vector2) -> void:
	_update_layout()
	var id := _button_at(at)
	if id == "" and in_race() and _role != NO_ROLE and _in_stick_zone(at) and not _fingers.values().has("stick"):
		id = "stick"
		_stick_origin = at
		_stick = Vector2.ZERO
	_fingers[index] = id
	if id != "" and id != "stick":
		_tapped[id] = Time.get_ticks_msec()
	_canvas.queue_redraw()


func touch_move(index: int, at: Vector2) -> void:
	if not _fingers.has(index):
		return
	if _fingers[index] == "stick":
		var v := (at - _stick_origin) / (STICK_RADIUS * _unit())
		if v.length() > 1.0:   # la base sigue al dedo si se pasa del borde
			_stick_origin = at - v.normalized() * STICK_RADIUS * _unit()
			v = v.normalized()
		_stick = Vector2(_dead(v.x), _dead(v.y))
	else:   # se puede deslizar de un botón a otro sin levantar el dedo
		var id := _button_at(at)
		if id != _fingers[index]:
			_fingers[index] = id
			if id != "":
				_tapped[id] = Time.get_ticks_msec()
	_canvas.queue_redraw()


func touch_up(index: int) -> void:
	if not _fingers.has(index):
		return
	if _fingers[index] == "stick":
		_stick = Vector2.ZERO
	_fingers.erase(index)
	_canvas.queue_redraw()


func release_all() -> void:
	_fingers.clear()
	_tapped.clear()
	_stick = Vector2.ZERO
	if _canvas != null:
		_canvas.queue_redraw()


func _dead(v: float) -> float:
	var a := absf(v)
	return 0.0 if a < STICK_DEADZONE else signf(v) * (a - STICK_DEADZONE) / (1.0 - STICK_DEADZONE)


func _button_at(at: Vector2) -> String:
	var best := ""
	var best_d := INF
	for b in _buttons:
		var d := INF
		if b.has("rect"):
			var r: Rect2 = b["rect"]
			if r.grow(6.0).has_point(at):
				d = at.distance_to(r.get_center()) / maxf(r.size.y, 1.0)
		else:
			var rel: float = at.distance_to(b["pos"]) / float(b["radius"])
			if rel <= 1.18:   # un poco de margen alrededor del botón
				d = rel
		if d < best_d:
			best_d = d
			best = b["id"]
	return best


func _in_stick_zone(at: Vector2) -> bool:
	var view := _view()
	return at.x < view.x * 0.45 and at.y > view.y * 0.3


# --- Disposición ---------------------------------------------------------------------------------

func _view() -> Vector2:
	return _canvas.get_viewport_rect().size


func _unit() -> float:
	return _view().y / 720.0


## Márgenes que dejan libres las muescas y bordes redondeados (izquierda, derecha), en unidades de la interfaz.
func _safe_margins() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var window := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if window.x <= 0.0 or safe.size.x <= 0:
		return Vector2.ZERO
	var k := _view().x / window.x
	return Vector2(clampf(safe.position.x * k, 0.0, 90.0), clampf((window.x - safe.end.x) * k, 0.0, 90.0))


func _round(id: String, label: String, pos: Vector2, radius: float) -> void:
	_buttons.append({"id": id, "label": label, "pos": pos, "radius": radius})


func _pill(id: String, label: String, rect: Rect2) -> void:
	_buttons.append({"id": id, "label": label, "rect": rect})


## Lado del minimapa del HUD (arriba a la derecha cuando hay botones): PAUSA va a su izquierda.
static func minimap_side(view: Vector2) -> float:
	return clampf(view.y * 0.27, 80.0, 200.0)


func _update_layout() -> void:
	var view := _view()
	var race := in_race()
	var labels: Dictionary = {} if race else _top_menu().get("labels", DEFAULT_MENU)
	var key := "%s|%s|%d|%s" % [view, race, _role, labels]
	if key == _layout_key:
		return
	var was_race := _layout_key.get_slice("|", 1) == "true"
	if _layout_key != "" and was_race != race:
		release_all()   # al abrir o cerrar la pausa no se arrastra lo que estaba pulsado
	_layout_key = key
	_buttons.clear()
	var s := _unit()
	var m := _safe_margins()
	var br := view - Vector2(m.y, 0.0)   # esquina inferior derecha útil
	if race:
		_round("start", "II", Vector2(br.x - minimap_side(view) - 62.0 * s, 44.0 * s), 32.0 * s)
		if _role == NO_ROLE:
			pass
		elif _role == Seat.Role.GUNNER:
			_round("b", "ÍTEM", br - Vector2(125, 125) * s, 90.0 * s)
			_round("hit_r", "GOLPE ►", br - Vector2(110, 325) * s, 68.0 * s)
			_round("hit_l", "◄ GOLPE", br - Vector2(305, 120) * s, 68.0 * s)
			_round("x", "ATRÁS", br - Vector2(285, 290) * s, 46.0 * s)
		else:
			_round("a", "ACELERA", br - Vector2(118, 118) * s, 88.0 * s)
			_round("lb", "DERRAPE", br - Vector2(298, 96) * s, 72.0 * s)
			_round("y", "FRENO", br - Vector2(450, 70) * s, 52.0 * s)
			if _role == Seat.Role.SOLO:
				_round("b", "ÍTEM", br - Vector2(112, 315) * s, 70.0 * s)
			_round("x", "ATRÁS", br - Vector2(262, 262) * s, 44.0 * s)
	else:
		var c := Vector2(m.x + 134.0 * s, view.y - 132.0 * s)
		_round("up", "▲", c + Vector2(0, -80) * s, 42.0 * s)
		_round("down", "▼", c + Vector2(0, 80) * s, 42.0 * s)
		_round("left", "◄", c + Vector2(-86, 0) * s, 42.0 * s)
		_round("right", "►", c + Vector2(86, 0) * s, 42.0 * s)
		if labels.has("confirm"):
			_round("confirm", labels["confirm"], br - Vector2(95, 100) * s, 68.0 * s)
		if labels.has("back"):
			_round("back", labels["back"], br - Vector2(240, 66) * s, 54.0 * s)
		var extras: Array = EXTRAS.filter(func(e: String) -> bool: return labels.has(e))
		if not extras.is_empty():   # píldoras en la franja de abajo, entre la cruceta y aceptar/volver
			var x0 := c.x + 160.0 * s
			var x1 := br.x - 320.0 * s
			var cols := mini(ceili(extras.size() / 2.0) if extras.size() > 3 else extras.size(), 4)
			var rows := ceili(extras.size() / float(cols))
			var w := (x1 - x0) / cols
			var h := 62.0 * s
			var top := view.y - 14.0 * s - rows * (h + 10.0 * s)
			for i in extras.size():
				_pill(extras[i], labels[extras[i]],
						Rect2(x0 + (i % cols) * w + 5.0 * s, top + (i / cols) * (h + 10.0 * s), w - 10.0 * s, h))
	_canvas.queue_redraw()


func _process(_delta: float) -> void:
	_canvas.visible = not _pad_in_use
	_update_layout()
	_fit_screen()


## Encoge el menú (o la capa de pausa/resultados) para dejar sitio a la cruceta.
func _fit_screen() -> void:
	var target: Node = null
	var top := _top_menu()
	if not _pad_in_use and top.get("shrink", false):
		var owner: Node = top.get("owner")
		var scene := get_tree().current_scene
		if owner is CanvasLayer:
			target = owner
		elif scene is Control:
			target = scene
	if target != _scaled:
		_unscale()
		_scaled = target
	_backdrop.visible = target != null
	if target == null:
		return
	# el fondo tapa lo que haya detrás: en carrera, justo debajo de la capa de resultados
	_backdrop.layer = (target as CanvasLayer).layer - 1 if target is CanvasLayer else -10
	var at := Vector2(_view().x * (1.0 - MENU_SCALE) * 0.5, 0.0)
	if target is CanvasLayer:
		(target as CanvasLayer).transform = Transform2D(0.0, Vector2(MENU_SCALE, MENU_SCALE), 0.0, at)
	else:
		var control := target as Control
		control.scale = Vector2(MENU_SCALE, MENU_SCALE)
		control.position = at
		control.clip_contents = true


func _unscale() -> void:
	if is_instance_valid(_scaled):
		if _scaled is CanvasLayer:
			(_scaled as CanvasLayer).transform = Transform2D.IDENTITY
		else:
			(_scaled as Control).scale = Vector2.ONE
			(_scaled as Control).position = Vector2.ZERO
			(_scaled as Control).clip_contents = false
	_scaled = null
	if _backdrop != null:
		_backdrop.visible = false


# --- Dibujo --------------------------------------------------------------------------------------

func _label(text: String, center: Vector2, size_px: int, max_width: float) -> void:
	var font := ThemeDB.fallback_font
	var fs := size_px
	while fs > 10 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_width:
		fs -= 1
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := center + Vector2(-w * 0.5, fs * 0.36)
	_canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(fs / 4, 3), Color(0, 0, 0, 0.9))
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _draw_controls() -> void:
	var s := _unit()
	var race := in_race()
	for b in _buttons:
		var id: String = b["id"]
		var down := _fingers.values().has(id)
		var accent: Color = ACCENTS.get(id, Color(0.65, 0.7, 0.85))
		var fill := Color(accent, 0.6 if down else (0.2 if race else 0.28))
		var edge := Color(accent.lightened(0.3), 0.95 if down else 0.7)
		if b.has("rect"):
			var box := StyleBoxFlat.new()
			box.bg_color = fill
			box.border_color = edge
			box.set_border_width_all(int(3 * s))
			box.set_corner_radius_all(int(16 * s))
			var r: Rect2 = b["rect"]
			_canvas.draw_style_box(box, r)
			_label(b["label"], r.get_center(), int(22 * s), r.size.x - 14.0 * s)
		else:
			var p: Vector2 = b["pos"]
			var radius: float = b["radius"]
			_canvas.draw_circle(p, radius, fill)
			_canvas.draw_arc(p, radius, 0.0, TAU, 40, edge, 3.0 * s, true)
			var arrow: bool = ["up", "down", "left", "right"].has(id)
			_label(b["label"], p, int((30 if arrow or id == "start" else 22) * s), radius * 1.75)
	if race and _role != NO_ROLE:
		var view := _view()
		var holding := _fingers.values().has("stick")
		var base := _stick_origin if holding else Vector2(_safe_margins().x + 190.0 * s, view.y - 175.0 * s)
		var r2 := STICK_RADIUS * s
		_canvas.draw_circle(base, r2, Color(0.6, 0.65, 0.8, 0.16 if holding else 0.1))
		_canvas.draw_arc(base, r2, 0.0, TAU, 48, Color(0.85, 0.9, 1.0, 0.55), 3.0 * s, true)
		_canvas.draw_circle(base + _stick * r2 * 0.75, r2 * 0.42, Color(0.9, 0.93, 1.0, 0.6 if holding else 0.35))
