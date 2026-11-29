class_name RaceHud
extends Control
## HUD de carrera de UNA vista, dibujado con placas de metal (mismo estilo que los menús): puesto con medalla, vuelta y
## tiempo, velocímetro con medidor de derrape, tabla de posiciones y recordatorio de pausa. Sustituye al texto de depuración.

const GOLD := Color(1.0, 0.8, 0.2)
const SILVER := Color(0.82, 0.86, 0.95)
const BRONZE := Color(0.9, 0.55, 0.28)
const STEEL := Color(0.55, 0.57, 0.64)

var kart: Kart
var manager: RaceManager
var show_standings := true
var hint_text := "START / ESC: pausa"

var _pop := 0.0
var _last_pos := 0
var _pop_dir := 0
var _clock := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_clock += delta
	_pop = maxf(_pop - delta * 2.2, 0.0)
	if kart != null and kart.race_position != _last_pos:
		if _last_pos != 0:
			_pop = 1.0
			_pop_dir = 1 if kart.race_position < _last_pos else -1
		_last_pos = kart.race_position
	queue_redraw()


static func place_color(p: int) -> Color:
	match p:
		1: return GOLD
		2: return SILVER
		3: return BRONZE
	return STEEL


static func ordinal(p: int) -> String:
	return "%dº" % p


func _text(pos: Vector2, text: String, fsize: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, pos, text, align, width, fsize, maxi(fsize / 5, 3), Color(0.02, 0.02, 0.04, 0.95))
	draw_string(font, pos, text, align, width, fsize, col)


func _draw() -> void:
	if kart == null or manager == null:
		return
	var view := get_viewport_rect().size
	var s := clampf(view.y / 720.0, 0.55, 1.35)
	var r := manager.get_racer(kart)
	var lap := manager.lap_of(r) if r != null else 1
	_draw_position(Vector2(14, 12) * s, s, lap)
	_draw_speed(view, s)
	if show_standings and view.y >= 560.0:
		_draw_standings(Vector2(14, 12 + 168) * s, s)
	_draw_hint(view, s)


## Tiempo que enseña esta vista: el de carrera y, tras cruzar la meta, el tiempo final de este kart (ya no avanza).
func shown_time() -> float:
	var r := manager.get_racer(kart)
	if r != null and r.finished and r.finish_time >= 0.0:
		return r.finish_time
	return manager.race_time


func _draw_position(at: Vector2, s: float, lap: int) -> void:
	var pos := clampi(kart.race_position, 1, maxi(kart.race_total, 1))
	var accent := place_color(pos)
	var w := 190.0 * s
	var h := 92.0 * s
	var bump := 1.0 + 0.35 * _pop * _pop
	UiKit.draw_plate(self, Rect2(at, Vector2(w, h)), accent, 16.0 * s, pos <= 3)
	var big := int(70.0 * s * bump)
	_text(at + Vector2(16.0 * s, h - 20.0 * s), str(pos), big, Color.WHITE if pos > 3 else accent.lightened(0.5))
	var num_w := ThemeDB.fallback_font.get_string_size(str(pos), HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	_text(at + Vector2(22.0 * s + num_w, h - 46.0 * s), "º", int(30.0 * s), accent)
	_text(at + Vector2(22.0 * s + num_w, h - 20.0 * s), "/ %d" % kart.race_total, int(22.0 * s), Color(0.8, 0.83, 0.92))
	if _pop > 0.0:   # flecha de adelantamiento / pérdida de puesto
		var up := _pop_dir > 0
		var col := Color(0.4, 1.0, 0.5, _pop) if up else Color(1.0, 0.4, 0.35, _pop)
		var c := at + Vector2(w - 24.0 * s, h * 0.5)
		var d := -1.0 if up else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 12 * d * s), c + Vector2(-12 * s, -6 * d * s), c + Vector2(12 * s, -6 * d * s)]), col)
	# Vuelta y tiempo en una segunda placa más baja
	var p2 := at + Vector2(0, h + 8.0 * s)
	var h2 := 58.0 * s
	UiKit.draw_plate(self, Rect2(p2, Vector2(w, h2)), STEEL, 12.0 * s)
	var head := "VUELTA %d/%d" % [lap, manager.laps]
	if manager.circuit.open:   # de A a B: porcentaje recorrido
		var me := manager.get_racer(kart)
		var frac := clampf(me.progress / manager.race_distance(), 0.0, 1.0) if me != null else 0.0
		head = "RECORRIDO %d%%" % int(frac * 100.0)
	if manager.elimination:
		head = "VIVOS %d · fuera %d" % [manager.alive_racers().size(), RaceManager.eliminate_count(manager.alive_racers().size())]
	_text(p2 + Vector2(14.0 * s, 24.0 * s), head, int(20.0 * s), Color(1.0, 0.85, 0.4))
	var r := manager.get_racer(kart)
	var done := r != null and r.finished and r.finish_time >= 0.0
	_text(p2 + Vector2(14.0 * s, 48.0 * s), manager.format_time(shown_time()), int(19.0 * s), Color(1.0, 0.85, 0.3) if done else Color(0.85, 0.9, 1.0))
	if done:
		_text(p2 + Vector2(110.0 * s, 48.0 * s), "META", int(17.0 * s), Color(0.45, 1.0, 0.55))


func _draw_speed(view: Vector2, s: float) -> void:
	var w := 210.0 * s
	var h := 92.0 * s
	var at := Vector2(14.0 * s, view.y - h - 14.0 * s)
	if TouchControls.showing():   # abajo a la izquierda va la palanca
		at.x = view.x * 0.4 - w * 0.5
	var boosting := kart.is_boosting()
	var accent := Color(1.0, 0.6, 0.15) if boosting else STEEL
	UiKit.draw_plate(self, Rect2(at, Vector2(w, h)), accent, 14.0 * s, boosting)
	var kmh := roundi(kart.get_speed_kmh())
	_text(at + Vector2(14.0 * s, 52.0 * s), str(kmh), int(46.0 * s), Color.WHITE)
	var nw := ThemeDB.fallback_font.get_string_size(str(kmh), HORIZONTAL_ALIGNMENT_LEFT, -1, int(46.0 * s)).x
	_text(at + Vector2(20.0 * s + nw, 52.0 * s), "km/h", int(16.0 * s), Color(0.75, 0.8, 0.9))
	# Medidor de derrape: tres tramos que se llenan y se encienden con el color de cada nivel
	var bar := Rect2(at + Vector2(14.0 * s, 64.0 * s), Vector2(w - 40.0 * s, 14.0 * s))
	var seg := bar.size.x / 3.0
	var prev_t := 0.0
	for i in 3:
		var t_end: float = Kart.DRIFT_LEVEL_TIMES[i]
		var cell := Rect2(bar.position + Vector2(seg * i + 1.5, 0), Vector2(seg - 3.0, bar.size.y))
		draw_rect(cell, Color(0.02, 0.02, 0.04, 0.85))
		var fill := 0.0
		if kart.drifting:
			fill = clampf((kart.drift_time - prev_t) / (t_end - prev_t), 0.0, 1.0)
		if fill > 0.0:
			var col := kart.get_drift_color(i + 1)
			if i + 1 > kart.drift_level:
				col = col.darkened(0.35)
			draw_rect(Rect2(cell.position, Vector2(cell.size.x * fill, cell.size.y)), col)
			if fill >= 1.0:
				draw_rect(cell, Color(1, 1, 1, 0.25 + 0.2 * sin(_clock * 18.0)), false, 2.0)
		draw_rect(cell, Color(0.5, 0.52, 0.6, 0.7), false, 1.5)
		prev_t = t_end


func _draw_standings(at: Vector2, s: float) -> void:
	var rows: Array = []
	for rc in manager.racers:
		rows.append(rc.kart)
	rows.sort_custom(func(a: Kart, b: Kart) -> bool: return a.race_position < b.race_position)
	var n := mini(rows.size(), 12)
	if n < 2:
		return
	var rh := (24.0 if n <= 8 else 19.0) * s   # con 12 karts las filas van más juntas
	var w := 190.0 * s
	var h := rh * n + 16.0 * s
	UiKit.draw_plate(self, Rect2(at, Vector2(w, h)), STEEL, 12.0 * s)
	for i in n:
		var k: Kart = rows[i]
		var y := at.y + 10.0 * s + rh * i
		var mine := k == kart
		if mine:
			draw_rect(Rect2(at.x + 8.0 * s, y + 1.0, w - 16.0 * s, rh - 2.0), Color(1.0, 0.6, 0.15, 0.35))
		var dot: Color = GameSession.TEAM_COLORS[k.team] if k.team >= 0 else (k.character.color if k.character != null else Color.WHITE)
		_text(at + Vector2(14.0 * s, y - at.y + rh - 6.0 * s), str(i + 1), int(16.0 * s), place_color(i + 1) if i < 3 else Color(0.8, 0.83, 0.92))
		draw_circle(Vector2(at.x + 46.0 * s, y + rh * 0.5), 6.0 * s, Color(0, 0, 0, 0.8))
		draw_circle(Vector2(at.x + 46.0 * s, y + rh * 0.5), 4.4 * s, dot)
		var nm: String = k.alias if k.alias != "" else (k.character.display_name if k.character != null else k.racer_name)
		_text(at + Vector2(60.0 * s, y - at.y + rh - 6.0 * s), nm, int(15.0 * s), Color.WHITE if mine else Color(0.82, 0.85, 0.93), w - 70.0 * s)


func _draw_hint(view: Vector2, s: float) -> void:
	if TouchControls.showing():
		return
	if manager.state == RaceManager.State.RACING and manager.race_time > 12.0:
		return
	var font := ThemeDB.fallback_font
	var fs := int(16.0 * s)
	var tw := font.get_string_size(hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(Vector2(view.x * 0.5 - tw * 0.5 - 18.0 * s, view.y - 40.0 * s), Vector2(tw + 36.0 * s, 28.0 * s))
	UiKit.draw_plate(self, r, STEEL, 8.0 * s)
	_text(r.position + Vector2(18.0 * s, 20.0 * s), hint_text, fs, Color(0.9, 0.93, 1.0))
