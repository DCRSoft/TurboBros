class_name DebugHud
extends CanvasLayer
## HUD de depuración de UN kart (vive dentro de su SubViewport).

var kart: Kart
var seats: Array[Seat] = []
var show_help := false          ## solo la vista 1 muestra versión/FPS/ayuda
var info_provider := Callable() ## devuelve texto extra (p. ej. resolución de la vista)
var race: RaceManager           ## si hay carrera: vueltas, tiempo y mensajes centrales
var _label: Label
var _center: Label
var _warn: Label
var _ink: InkOverlay
var _dark: TextureRect
var _item_hud: ItemHud
var _minimap: Minimap
var _events: Label
var _event_list: Array[Dictionary] = []   ## {"text", "t"}
var _speed_lines: SpeedLines
var _race_hud: RaceHud

static var debug_on := false    ## F3: texto de depuración (FPS, versión, estado); por defecto solo el HUD con diseño


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	# Manchas de tinta (se muestran cuando el kart tiene un efecto con tinta)
	_dark = TextureRect.new()   # oscuridad de las zonas "dark": solo se ve alrededor del centro
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.0))
	g.add_point(0.35, Color(0, 0, 0, 0.35))
	g.set_color(g.get_point_count() - 1, Color(0.0, 0.0, 0.02, 0.97))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.55)
	gt.fill_to = Vector2(1.0, 0.55)
	_dark.texture = gt
	_dark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.modulate.a = 0.0
	add_child(_dark)
	_ink = InkOverlay.new()
	add_child(_ink)
	move_child(_label, -1)
	_center = Label.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center.add_theme_font_size_override("font_size", 72)
	_center.add_theme_color_override("font_outline_color", Color.BLACK)
	_center.add_theme_constant_override("outline_size", 12)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	# Aviso de efectos que alteran el control (controles invertidos, ralentización...)
	_warn = Label.new()
	_warn.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_warn.offset_top = 175
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn.add_theme_font_size_override("font_size", 34)
	_warn.add_theme_color_override("font_color", Color(1.0, 0.45, 1.0))
	_warn.add_theme_color_override("font_outline_color", Color.BLACK)
	_warn.add_theme_constant_override("outline_size", 10)
	_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_warn)
	_race_hud = RaceHud.new()
	add_child(_race_hud)
	_item_hud = ItemHud.new()
	add_child(_item_hud)
	_minimap = Minimap.new()
	add_child(_minimap)
	_events = Label.new()   # avisos de los bots ("Zorp toma el atajo", "Grunk te embistió"...)
	_events.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_events.offset_top = 128
	_events.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_events.add_theme_font_size_override("font_size", 20)
	_events.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	_events.add_theme_color_override("font_outline_color", Color.BLACK)
	_events.add_theme_constant_override("outline_size", 6)
	_events.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_events)
	if race != null:
		race.bot_event.connect(_on_bot_event)
	if int(GraphicsSettings.get_value("fx_level")) >= 1:
		_speed_lines = SpeedLines.new()
		add_child(_speed_lines)
		move_child(_speed_lines, 0)   # detrás del resto del HUD


func _process(_delta: float) -> void:
	if kart == null:
		return
	var state := "-"
	if kart.drifting:
		state = "DERRAPE nivel %d" % kart.drift_level
	elif kart.is_boosting():
		state = "TURBO"
	elif not kart.grounded:
		state = "EN EL AIRE"
	var lines := PackedStringArray()
	if show_help:
		lines.append("TurboBros v%s   %d FPS" % [GameVersion.current, Engine.get_frames_per_second()])
	lines.append("%d km/h   %s   Pos %d/%d" % [roundi(kart.get_speed_kmh()), state,
			kart.race_position, kart.race_total])
	if race != null:
		var r := race.get_racer(kart)
		if r != null:
			lines.append("Vuelta %d/%d   Tiempo %s" % [race.lap_of(r), race.laps, race.format_time(r.finish_time if r.finished and r.finish_time >= 0.0 else race.race_time)])
		_center.text = race.center_text(kart)
	if kart.team >= 0:
		lines.append("Equipo %s" % GameSession.TEAM_NAMES[kart.team])
	_update_events()
	_minimap.kart = kart
	if _speed_lines != null:
		_speed_lines.kart = kart
	_minimap.manager = race
	_race_hud.kart = kart
	_race_hud.manager = race
	_label.visible = debug_on
	_item_hud.kart = kart   # el ítem y los efectos se dibujan en ItemHud (iconos), ya no como texto
	_ink.active = kart.fx.mods.ink
	_dark.modulate.a = move_toward(_dark.modulate.a, 1.0 if kart.zone_dark else 0.0, _delta * 2.5)
	var warns := PackedStringArray()
	if kart.fx.mods.steer_mult < 0.0:
		warns.append("⇄ ¡CONTROLES INVERTIDOS!")
	if kart.fx.mods.lock_control:
		warns.append("¡SIN CONTROL!")
	if race != null and race.state == RaceManager.State.RACING and race.in_danger(kart):
		warns.append("⚠ ¡EN ZONA DE ELIMINACIÓN! Adelanta antes de la meta")
	if kart.nuke_alert >= 0.0:
		warns.append("☢ ¡MISIL NUCLEAR a %d m!  Usa Escudo o Cohete" % int(kart.nuke_alert))
	if kart.look_back:
		warns.append("↩ MIRANDO ATRÁS")
	_warn.text = "\n".join(warns)
	for s in seats:
		var role := ""
		if s.role == Seat.Role.DRIVER:
			role = "Conductor: "
		elif s.role == Seat.Role.GUNNER:
			role = "Artillero: "
		lines.append(role + InputManager.describe_seat(s))
	if info_provider.is_valid():
		lines.append(info_provider.call())
	# La ayuda de controles se ve en la cuenta atrás y los primeros segundos; luego se oculta para no tapar la vista
	if show_help and debug_on:
		lines.append("[Mando] stick girar | A/RT acelerar | Y/LT reversa | B ítem | X mirar atrás | LB/RB derrapar")
		lines.append("[Teclado J1] WASD + Shift | [J2] flechas + L | R reiniciar")
		lines.append("Pausa: Start / P / Esc | Mirar atrás: X (mando) / C (J1) / / (J2)")
		lines.append("Artillero: LB/RB golpean izq/der · B ítem")
		lines.append("F1-F4: nº de karts (solo depuración) | [ ]: escala de render")
	_label.text = "\n".join(lines)
	_label.add_theme_color_override("font_color",
			kart.get_drift_color(kart.drift_level) if kart.drifting else Color.WHITE)


func _on_bot_event(text: String, _bot: Kart) -> void:
	for e in _event_list:
		if e["text"] == text and Time.get_ticks_msec() / 1000.0 - float(e["t"]) < 4.0:
			return   # sin repetir el mismo aviso seguido
	_event_list.append({"text": text, "t": Time.get_ticks_msec() / 1000.0})
	if _event_list.size() > 2:
		_event_list.pop_front()


func _update_events() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for i in range(_event_list.size() - 1, -1, -1):
		if now - float(_event_list[i]["t"]) > 3.2:
			_event_list.remove_at(i)
	var lines := PackedStringArray()
	for e in _event_list:
		lines.append(e["text"])
	_events.text = "
".join(lines)
