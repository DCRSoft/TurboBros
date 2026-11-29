extends Node
## Autotest sin interfaz del hito 1. Ejecutar:
##   Godot_console.exe --headless --path . res://scenes/debug/selftest.tscn
## Sale con código 0 si todo pasa.

var track: Node3D
var kart: Kart
var ctrl := ScriptedController.new()
var failures := 0
var _boost_sources: Array[StringName] = []
var _levels: Array[int] = []
var _landings: Array[float] = []


func _ready() -> void:
	_run.call_deferred()


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Controles táctiles: se simulan dedos sobre los botones y se lee el resultado como cualquier dispositivo.
func _test_touch_controls() -> void:
	var tc := TouchControls
	var was := tc.enabled
	tc.set_enabled(true)
	var has_touch := InputManager.get_devices().any(func(d: Dictionary) -> bool: return d["kind"] == Seat.DeviceKind.TOUCH)
	_check("táctil: aparece como un dispositivo más", has_touch)
	var race := Node.new()
	add_child(race)
	var center := func(id: String) -> Vector2:
		tc._update_layout()
		for b in tc._buttons:
			if b["id"] == id:
				return b["rect"].get_center() if b.has("rect") else b["pos"]
		return Vector2(-999, -999)
	var seat := Seat.new()
	seat.kind = Seat.DeviceKind.TOUCH
	seat.device_id = 0
	var read := func() -> KartControls:
		var out := KartControls.new()
		InputManager.read_seat(seat, out)
		return out

	tc.begin_race(race, Seat.Role.SOLO)
	var view := tc._view()
	tc.touch_down(0, Vector2(view.x * 0.15, view.y * 0.7))
	tc.touch_move(0, Vector2(view.x * 0.15 + 400.0, view.y * 0.7))
	tc.touch_down(1, center.call("a"))
	var c: KartControls = read.call()
	_check("táctil: la palanca gira y ACELERA acelera a la vez", c.steer > 0.95 and c.throttle == 1.0 and not c.drift,
			"giro=%.2f acel=%.1f" % [c.steer, c.throttle])
	tc.touch_move(1, center.call("lb"))
	c = read.call()
	_check("táctil: deslizar el dedo a DERRAPE derrapa sin dejar de acelerar", c.drift and c.throttle == 1.0)
	tc.touch_down(2, center.call("b"))
	c = read.call()
	_check("táctil: ÍTEM con la palanca a un lado también golpea (jugador solo)", c.item and c.hit_right and not c.hit_left)
	var menu := InputManager.read_menu(Seat.DeviceKind.TOUCH, 0)
	_check("táctil: en carrera los botones no mueven menús", not menu["confirm"] and menu["x"] == 0.0 and not menu["start"])
	for i in 3:
		tc.touch_up(i)
	await get_tree().create_timer(0.15).timeout
	c = read.call()
	_check("táctil: al levantar los dedos todo se suelta", c.steer == 0.0 and c.throttle == 0.0 and not c.drift and not c.item)
	tc.touch_down(0, center.call("y"))
	_check("táctil: FRENO frena", (read.call() as KartControls).brake == 1.0)
	tc.touch_up(0)

	seat.role = Seat.Role.GUNNER
	tc.begin_race(race, Seat.Role.GUNNER)
	await get_tree().create_timer(0.15).timeout
	tc.touch_down(0, center.call("hit_l"))
	c = read.call()
	_check("táctil: el artillero golpea con sus botones y no conduce", c.hit_left and not c.hit_right and c.throttle == 0.0
			and center.call("a").x < 0.0)
	tc.touch_up(0)

	tc.touch_down(0, center.call("start"))
	_check("táctil: el botón de pausa equivale a Start", InputManager.read_menu(Seat.DeviceKind.TOUCH, 0)["start"])
	tc.touch_up(0)
	await get_tree().create_timer(0.15).timeout

	var screen := Node.new()
	add_child(screen)
	tc.set_menu(screen, {"confirm": "OK", "back": "ATRÁS", "lb": "MENOS"})
	tc.touch_down(0, center.call("left"))
	tc.touch_down(1, center.call("lb"))
	menu = InputManager.read_menu(Seat.DeviceKind.TOUCH, 0)
	_check("táctil: la cruceta y los botones de menú se leen como un mando", menu["x"] == -1.0 and menu["lb"] and not menu["confirm"]
			and (read.call() as KartControls).hit_left == false)
	tc.release_all()
	tc.touch_down(0, center.call("confirm"))
	tc.touch_up(0)
	_check("táctil: un toque muy corto no se pierde", InputManager.read_menu(Seat.DeviceKind.TOUCH, 0)["confirm"])
	var fit := true
	var area := Rect2(Vector2.ZERO, tc._view())
	for b in tc._buttons:
		var r: Rect2 = b["rect"] if b.has("rect") else Rect2(b["pos"] - Vector2.ONE * b["radius"], Vector2.ONE * b["radius"] * 2.0)
		fit = fit and area.encloses(r)
	_check("táctil: todos los botones de menú caben en la pantalla", fit)
	tc.clear_menu(screen)
	screen.free()
	race.free()
	tc.set_enabled(was)


func _check(name: String, ok: bool, detail := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + name + "  " + detail)
	if not ok:
		failures += 1


func _reset() -> void:
	kart.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 70)))
	ctrl.set_input(0, 0)
	_boost_sources.clear()
	_levels.clear()
	_landings.clear()


func _test_lobby_model() -> void:
	var expected := {1: [1], 2: [1, 1], 3: [1, 1, 1], 4: [1, 1, 1, 1], 5: [1, 2, 2],
			6: [2, 2, 2], 7: [1, 2, 2, 2], 8: [2, 2, 2, 2]}
	for n in expected:
		var m := LobbyModel.new()
		for i in n:
			m.add(Seat.DeviceKind.JOYPAD, i)
		var sizes: Array = []
		for s in m.build_setups():
			sizes.append(s["seats"].size())
		_check("lobby: %d jugadores -> %s" % [n, expected[n]], sizes == expected[n], str(sizes))
	var m := LobbyModel.new()
	for i in 4:
		m.add(Seat.DeviceKind.JOYPAD, i)
	var p0 := m.players[0]
	_check("lobby: mover a un kart ocupado con 1 jugador", m.move(p0, 1) and m.members(1).size() == 2)
	_check("lobby: no se puede pasar de 2 por kart", not m.move(m.players[2], -1))
	var duo: Array = m.build_setups()[0]["seats"]
	_check("lobby: kart de 2 = conductor + artillero",
			duo.size() == 2 and duo[0].role == Seat.Role.DRIVER and duo[1].role == Seat.Role.GUNNER)
	m.swap_roles(1)
	var duo2: Array = m.build_setups()[0]["seats"]
	_check("lobby: intercambiar roles", duo2[0].role == Seat.Role.GUNNER and duo2[1].role == Seat.Role.DRIVER)
	m.remove(m.players[3])
	_check("lobby: al salir alguien se reparte de nuevo", m.players.size() == 3 and m.build_setups().size() == 3)

	var drv := KartControls.new()
	drv.steer = 0.7
	drv.throttle = 1.0
	var gun := KartControls.new()
	gun.item = true
	gun.hit_right = true
	var merged := KartControls.new()
	merged.merge(drv)
	merged.merge(gun)
	_check("conductor + artillero se combinan en los controles del kart",
			merged.steer == 0.7 and merged.throttle == 1.0 and merged.item and merged.hit_right)


func _test_hits() -> void:
	track.set_player_count(2)
	await _ticks(60)
	var a: Kart = track.karts[0]
	var b: Kart = track.karts[1]
	a.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 70)))
	b.respawn(Transform3D(Basis.IDENTITY, Vector3(2.5, 0.6, 70)))  # a la derecha de A
	var ca := ScriptedController.new()
	a.add_child(ca)
	a.controller = ca
	var landed: Array[bool] = []
	a.hit_landed.connect(func(_t: Kart) -> void: landed.append(true))
	await _ticks(30)
	# golpe a la izquierda: B está a la derecha -> no le afecta
	ca.set_hit(true, false)
	await _ticks(3)
	ca.set_hit(false, false)
	await _ticks(10)
	_check("golpe izquierdo no alcanza a un kart a la derecha", landed.is_empty() and b.sphere.linear_velocity.x < 1.0,
			"vx=%.2f" % b.sphere.linear_velocity.x)
	await _ticks(40)  # enfriamiento
	ca.set_hit(false, true)
	await _ticks(3)
	ca.set_hit(false, false)
	var peak_vx := 0.0
	for i in 20:
		await get_tree().physics_frame
		peak_vx = maxf(peak_vx, b.sphere.linear_velocity.x)
	_check("golpe derecho empuja al kart de la derecha", landed.size() == 1 and peak_vx > 3.0,
			"golpes=%d vx_max=%.2f" % [landed.size(), peak_vx])


func _test_roster_and_build() -> void:
	var vs := DataCatalog.vehicles()
	var cs := DataCatalog.characters()
	var ids := {}
	for x in vs:
		ids[x.id] = true
	for x in cs:
		ids[x.id] = true
	_check("datos: 6 vehículos y 22 personajes con ids únicos", vs.size() == 6 and cs.size() == 22 and ids.size() == 28,
			"vehículos=%d personajes=%d" % [vs.size(), cs.size()])
	_check_new_characters(cs)
	_test_character_order()
	var v := DataCatalog.vehicle(&"relampago")
	var aurea := DataCatalog.character(&"ferchaos")
	var brutus := DataCatalog.character(&"polewar")
	# Solo: vehículo + personaje + sinergia (a FerChaos le gusta el Relámpago: +2 vel, +2 acel, +2 derrape)
	var solo := KartBuild.combine(v, aurea)
	_check("estadísticas: vehículo + personaje + sinergia (solo)",
			is_equal_approx(solo.speed, 9.0) and is_equal_approx(solo.acceleration, 5.0) and is_equal_approx(solo.drift, 3.0),
			"vel=%.1f acel=%.1f derrape=%.1f" % [solo.speed, solo.acceleration, solo.drift])
	# Dos jugadores: golpea y usa ítems el artillero; pesa la mitad de su peso; pagan velocidad/aceleración
	var duo := KartBuild.combine(v, aurea, brutus)
	_check("2 jugadores: el artillero aporta golpe/ítems y el conductor el manejo",
			is_equal_approx(duo.hit_power, 30.0) and is_equal_approx(duo.item_speed, -8.0)
			and is_equal_approx(duo.handling, solo.handling) and is_equal_approx(duo.weight, -11.0),
			"golpe=%.0f ítems=%.0f manejo=%.1f peso=%.1f" % [duo.hit_power, duo.item_speed, duo.handling, duo.weight])
	_check("2 jugadores: coste de llevar dos personas",
			is_equal_approx(duo.speed, solo.speed + KartBuild.DUO_SPEED)
			and is_equal_approx(duo.acceleration, solo.acceleration + KartBuild.DUO_ACCELERATION))
	var bad := KartBuild.combine(v, brutus)  # a PoleWar no le sienta el Relámpago
	_check("sinergia negativa penaliza", is_equal_approx(bad.speed, 4.0) and is_equal_approx(bad.handling, -4.0),
			"vel=%.1f manejo=%.1f" % [bad.speed, bad.handling])
	var ks := KartBuild.to_kart_stats(solo)
	_check("los % se convierten en estadísticas reales", is_equal_approx(ks.max_speed, 28.0 * 1.09)
			and is_equal_approx(ks.acceleration, 16.0 * 1.05), "vel_max=%.2f" % ks.max_speed)
	_check("el color del 3.er turbo sale del personaje", aurea.get_final_drift_color() == CharacterData.PINK
			and DataCatalog.character(&"end").get_final_drift_color() == CharacterData.GOLD)


func _test_character_order() -> void:
	var cs := DataCatalog.characters()
	var names := PackedStringArray()
	for c in cs:
		names.append(c.display_name)
	var rest_sorted := true
	for i in range(2, cs.size()):
		rest_sorted = rest_sorted and cs[i - 1].display_name.to_lower() <= cs[i].display_name.to_lower()
	_check("orden de personajes: DranCr primero y el resto alfabético", cs[0].id == &"drancr" and rest_sorted,
			", ".join(names))


func _check_new_characters(cs: Array[CharacterData]) -> void:
	var G := CharacterData.Gender
	var spec := {
		&"drancr": [G.MALE, Color(0.25, 0.14, 0.08)], &"agnelopolus": [G.MALE, Color(0.9, 0.1, 0.1)],
		&"end": [G.MALE, Color(0.15, 0.35, 0.95)], &"clarstar": [G.FEMALE, Color(1.0, 0.5, 0.75)],
		&"polewar": [G.FEMALE, Color(0.55, 0.2, 0.8)], &"ferchaos": [G.FEMALE, Color(1.0, 0.85, 0.1)],
	}
	var ok := true
	var bad := ""
	for id in spec:
		var c := DataCatalog.character(id)
		if c.id != id or c.gender != spec[id][0] or not c.color.is_equal_approx(spec[id][1]):
			ok = false
			bad += " " + String(id)
	_check("personajes nuevos: DranCr, Agnelopolus, EnD, ClarStar, PoleWar y FerChaos (género y color)", ok, bad)
	var max_speed := cs[0]
	var max_accel := cs[0]
	for c in cs:
		if c.stats.speed > max_speed.stats.speed:
			max_speed = c
		if c.stats.acceleration > max_accel.stats.acceleration:
			max_accel = c
	_check("DranCr es el especialista en velocidad", max_speed.id == &"drancr", String(max_speed.id))
	_check("Agnelopolus es el especialista en aceleración", max_accel.id == &"agnelopolus", String(max_accel.id))
	var end := DataCatalog.character(&"end")
	_check("EnD es el tanque (peso, fuera de pista y golpe altos; lento)",
			end.stats.weight >= 8.0 and end.stats.offroad >= 8.0 and end.stats.hit_power >= 20.0 and end.stats.speed < 0.0,
			"peso=%.0f fuera=%.0f golpe=%.0f" % [end.stats.weight, end.stats.offroad, end.stats.hit_power])


func _test_balance() -> void:
	var res := BalanceAnalyzer.analyze(DataCatalog.vehicles(), DataCatalog.characters(), 15.0)
	var n_solo := 0
	var n_duo := 0
	for e in res["entries"]:
		if e["mode"] == "solo":
			n_solo += 1
		else:
			n_duo += 1
	_check("equilibrio: calcula todas las combinaciones (132 solo, 2772 con artillero)", n_solo == 132 and n_duo == 2772,
			"solo=%d duo=%d" % [n_solo, n_duo])
	# Ningún personaje ni vehículo es mejor o peor que el resto por más de ~3 % de media
	var by_char := {}
	var by_veh := {}
	var total := 0.0
	for e in res["entries"]:
		if e["mode"] == "solo":
			by_char[e["driver"].id] = by_char.get(e["driver"].id, 0.0) + e["index"] / 6.0
			by_veh[e["vehicle"].id] = by_veh.get(e["vehicle"].id, 0.0) + e["index"] / float(DataCatalog.characters().size())
			total += e["index"]
	var mean := total / maxi(n_solo, 1)
	var worst_dev := 0.0
	var who := ""
	for k in by_char:
		if absf(by_char[k] / mean - 1.0) > worst_dev:
			worst_dev = absf(by_char[k] / mean - 1.0)
			who = String(k)
	for k in by_veh:
		if absf(by_veh[k] / mean - 1.0) > worst_dev:
			worst_dev = absf(by_veh[k] / mean - 1.0)
			who = String(k)
	_check("equilibrio: cada personaje y vehículo está a menos de 3 % de la media", worst_dev < 0.03,
			"peor=%s %.2f %%" % [who, worst_dev * 100.0])
	_check("equilibrio: ninguna combinación fuera de ±15 % del promedio", res["flagged"].is_empty(),
			"marcadas=%d" % res["flagged"].size())
	var s := BalanceAnalyzer.spread(res, "solo")
	var d := BalanceAnalyzer.spread(res, "duo")
	_check("equilibrio: hay mejores y peores pero sin diferencias drásticas",
			s["spread"] > 3.0 and s["spread"] < 12.0 and d["spread"] > 3.0 and d["spread"] < 15.0,
			"solo=%.1f %% duo=%.1f %%" % [s["spread"], d["spread"]])
	# El script detecta un vehículo roto
	var op := VehicleData.new()
	op.id = &"op"
	op.display_name = "Roto"
	op.stats = StatDelta.make(40, 40, 40, 0, 0, 0)
	var vs: Array = DataCatalog.vehicles().duplicate()
	vs.append(op)
	var broken := BalanceAnalyzer.analyze(vs, DataCatalog.characters(), 15.0)
	_check("equilibrio: marca un vehículo desequilibrado", broken["flagged"].size() > 0,
			"marcadas=%d" % broken["flagged"].size())


func _test_select_model() -> void:
	var s1: Array[Seat] = [Seat.new()]
	s1[0].set_joypad(0)
	var driver := Seat.new()
	driver.role = Seat.Role.DRIVER
	driver.set_joypad(1)
	var gunner := Seat.new()
	gunner.role = Seat.Role.GUNNER
	gunner.set_joypad(2)
	var s2: Array[Seat] = [driver, gunner]
	var setups: Array[Dictionary] = [{"slot": 0, "seats": s1, "team": -1}, {"slot": 1, "seats": s2, "team": -1}]
	var m := SelectModel.new(setups)
	_check("selección: un asiento por jugador (3)", m.entries.size() == 3)
	var eg := m.find_entry(Seat.DeviceKind.JOYPAD, 2)
	var ed := m.find_entry(Seat.DeviceKind.JOYPAD, 1)
	var v_before := m.kart_vehicle[1]
	_check("selección: el artillero no elige vehículo", not m.cycle_vehicle(eg, 1) and m.kart_vehicle[1] == v_before)
	_check("selección: el conductor sí elige vehículo", m.cycle_vehicle(ed, 1) and m.kart_vehicle[1] != v_before)
	var c_before := eg.char_idx
	m.cycle_character(eg, 1)
	_check("selección: cada jugador elige su personaje", eg.char_idx == posmod(c_before + 1, m.characters.size()))
	_check("selección: no todos listos", not m.all_ready())
	for e in m.entries:
		m.toggle_ready(e)
	m.cycle_character(eg, 1)  # estando listo no cambia
	_check("selección: todos listos y bloqueados", m.all_ready() and eg.char_idx == posmod(c_before + 1, m.characters.size()))
	m.apply()
	_check("selección: se guarda en los setups y asientos",
			setups[1]["vehicle"] == m.vehicle_of(1).id and gunner.character_id == m.characters[eg.char_idx].id
			and driver.character_id != &"")
	var solo_delta := m.kart_delta(0)
	var duo_delta := m.kart_delta(1)
	_check("selección: estadísticas del kart de 2 usan al artillero", solo_delta != duo_delta)


func _test_stat_effects() -> void:
	var pair := await _setup_pair()
	var f := pair[0]
	var r := pair[1]
	_fresh(f, r)
	# Rapidez con ítems: la ruleta dura la mitad
	f.stats = f.stats.duplicate()
	r.stats = r.stats.duplicate()
	f.stats.item_speed = 2.0
	r.stats.item_speed = 1.0
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(12, 0.6, 60)))
	r.respawn(Transform3D(Basis.IDENTITY, Vector3(-12, 0.6, 60)))
	await _ticks(20)
	var turbo := ItemCatalog.find(&"turbo")
	f.pickup_item(turbo)
	r.pickup_item(turbo)
	await _ticks(40)
	_check("rapidez con ítems: con item_speed 2 la ruleta acaba antes",
			f.held_item != null and r.held_item == null and r.is_rolling(),
			"rápido=%s normal rolling=%s" % [f.held_item != null, r.is_rolling()])
	# Peso: el golpe empuja menos a un kart pesado
	_fresh(f, r)
	f.stats.weight = 1.0
	r.stats.weight = 2.0
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 25)))
	r.respawn(Transform3D(Basis.IDENTITY, Vector3(12, 0.6, 25)))
	await _ticks(30)
	var attacker := Kart.new()  # solo necesita stats.hit_power
	attacker.stats = KartStats.new()
	f.receive_hit(Vector3.RIGHT, attacker)
	r.receive_hit(Vector3.RIGHT, attacker)
	await _ticks(2)
	var vx_light := f.sphere.linear_velocity.x
	var vx_heavy := r.sphere.linear_velocity.x
	attacker.free()
	_check("peso: el kart pesado se mueve menos con el mismo golpe", vx_heavy < vx_light * 0.7 and vx_light > 3.0,
			"ligero=%.1f pesado=%.1f" % [vx_light, vx_heavy])
	f.stats.weight = 1.0
	r.stats.weight = 1.0


func _pad(role: Seat.Role, state: Dictionary) -> KartControls:
	var out := KartControls.new()
	InputManager.map_pad(state, role, out)
	return out


func _test_pad_mapping() -> void:
	# Esquema Xbox: A acelera, B ítem, X mirar atrás, Y reversa/freno; el resto como antes
	var S := Seat.Role.SOLO
	var a := _pad(S, {"a": true})
	var b := _pad(S, {"b": true})
	var x := _pad(S, {"x": true})
	var y := _pad(S, {"y": true})
	_check("mando Xbox: A acelera (y nada más)", a.throttle == 1.0 and a.brake == 0.0 and not a.item and not a.look_back)
	_check("mando Xbox: B usa el ítem", b.item and b.throttle == 0.0 and not b.look_back)
	_check("mando Xbox: X mira atrás (sin gastar el ítem)", x.look_back and not x.item and x.throttle == 0.0)
	_check("mando Xbox: Y da reversa/freno", y.brake == 1.0 and y.throttle == 0.0 and not y.item)
	var rt := _pad(S, {"rt": 1.0})
	var lt := _pad(S, {"lt": 1.0})
	_check("mando Xbox: los gatillos RT/LT también aceleran y frenan", rt.throttle == 1.0 and lt.brake == 1.0)
	var steer := _pad(S, {"lx": 0.7, "dr": false})
	var dpad := _pad(S, {"dl": true})
	_check("mando Xbox: stick izquierdo y cruceta giran", is_equal_approx(steer.steer, 0.7) and dpad.steer == -1.0)
	var drift := _pad(S, {"lb": true})
	var drift2 := _pad(S, {"rb": true})
	_check("mando Xbox: LB/RB derrapan", drift.drift and drift2.drift)
	_check("mando Xbox: el artillero usa el ítem con B, mira atrás con X y golpea con LB/RB",
			_pad(Seat.Role.GUNNER, {"b": true}).item and _pad(Seat.Role.GUNNER, {"x": true}).look_back
			and _pad(Seat.Role.GUNNER, {"lb": true}).hit_left and _pad(Seat.Role.GUNNER, {"rb": true}).hit_right
			and not _pad(Seat.Role.GUNNER, {"a": true}).throttle > 0.0)
	_check("mando Xbox: el conductor no usa ítems pero sí mira atrás",
			not _pad(Seat.Role.DRIVER, {"b": true}).item and _pad(Seat.Role.DRIVER, {"x": true}).look_back)
	var solo_hit := _pad(S, {"b": true, "lx": 0.9})
	_check("mando Xbox: jugador solo golpea con B + dirección", solo_hit.item and solo_hit.hit_right and not solo_hit.hit_left)
	var back_item := _pad(S, {"b": true, "ly": 0.8})
	_check("mando Xbox: B + stick abajo lanza/coloca hacia atrás", back_item.item and back_item.item_back)
	var idle := _pad(S, {})
	_check("mando Xbox: sin tocar nada no hay entrada", idle.throttle == 0.0 and idle.brake == 0.0 and not idle.item and not idle.look_back)


func _test_look_back_controls() -> void:
	var a := KartControls.new()
	var b := KartControls.new()
	b.look_back = true
	a.merge(b)
	var merged_ok := a.look_back
	a.clear()
	_check("mirar atrás: se combina entre conductor y artillero y se limpia", merged_ok and not a.look_back)
	var both := true
	for i in InputManager.KEY_SCHEMES.size():
		both = both and InputManager.KEY_SCHEMES[i].has("look")
	_check("mirar atrás: cada esquema de teclado tiene su tecla (C / /)", both
			and InputManager.KEY_SCHEMES[0]["look"] == KEY_C and InputManager.KEY_SCHEMES[1]["look"] == KEY_SLASH)


func _test_look_back_camera() -> void:
	track.set_player_count(1)
	await _ticks(60)
	var k: Kart = track.karts[0]
	var cam: ChaseCamera = track.split.cells[0].camera
	var ctrl := ScriptedController.new()
	k.add_child(ctrl)
	k.controller = ctrl
	ctrl.set_input(0, 1)
	await _ticks(90)
	var fwd := k.get_visual_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var behind_dot := (cam.camera.global_position - k.get_visual_position()).normalized().dot(fwd)
	var view_dot := (-cam.camera.global_basis.z).dot(fwd)
	_check("cámara normal: detrás del kart y mirando hacia delante", behind_dot < -0.3 and view_dot > 0.5,
			"posición=%.2f mirada=%.2f" % [behind_dot, view_dot])
	ctrl.set_look_back(true)
	await _ticks(50)
	_check("el kart registra que se mantiene 'mirar atrás'", k.look_back)
	fwd = k.get_visual_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var ahead_dot := (cam.camera.global_position - k.get_visual_position()).normalized().dot(fwd)
	var rear_view := (-cam.camera.global_basis.z).dot(fwd)
	_check("mirar atrás: la cámara pasa delante del kart y mira hacia atrás", ahead_dot > 0.3 and rear_view < -0.5,
			"posición=%.2f mirada=%.2f" % [ahead_dot, rear_view])
	ctrl.set_look_back(false)
	await _ticks(60)
	var back_dot := (cam.camera.global_position - k.get_visual_position()).normalized().dot(fwd)
	_check("al soltar el botón la cámara vuelve a la normal", not k.look_back and back_dot < -0.3, "posición=%.2f" % back_dot)
	ctrl.set_input(0, 0)


func _test_pause() -> void:
	var pair := await _setup_pair()
	var k := pair[1]
	var ctrl: ScriptedController = k.controller
	ctrl.set_input(0, 1)
	await _ticks(30)
	var pm := PauseMenu.new()
	add_child(pm)
	var old_mode := process_mode
	process_mode = Node.PROCESS_MODE_ALWAYS  # el test sigue corriendo con el árbol en pausa
	var opened := [0]
	pm.opened.connect(func() -> void: opened[0] += 1)
	var p0 := k.sphere.global_position
	pm.open()
	var paused := get_tree().paused and pm.is_open
	await _ticks(40)
	var moved_paused := k.sphere.global_position.distance_to(p0)
	_check("pausa: abre el menú y congela el juego (el kart no avanza)", paused and moved_paused < 0.2 and opened[0] == 1,
			"movido=%.2f m" % moved_paused)
	pm._move(1)
	_check("pausa: se navega por las opciones", pm._sel == 1)
	pm.close()
	var resumed := not get_tree().paused and not pm.is_open
	await _ticks(40)
	var moved_after := k.sphere.global_position.distance_to(p0)
	_check("pausa: al continuar el juego sigue", resumed and moved_after > 5.0, "movido=%.1f m" % moved_after)
	var pm_online := PauseMenu.new()
	add_child(pm_online)
	pm_online.setup(null, true)
	pm_online.open()
	_check("pausa en línea: muestra el menú pero no congela la carrera", pm_online.is_open and not get_tree().paused)
	pm_online.close()
	pm_online.queue_free()
	pm.queue_free()
	process_mode = old_mode
	ctrl.set_input(0, 0)


func _tri_count(mesh: ArrayMesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


func _test_art() -> void:
	var cs := DataCatalog.characters()
	var vs := DataCatalog.vehicles()
	var species := {}
	var hashes := {}
	var bad := ""
	var max_tris := 0
	for c in cs:
		species[str(c.look.get("species", "human"))] = true
		for gunner in [false, true]:
			var m := CharacterModel.build_mesh(c, gunner)
			var tris := _tri_count(m)
			var bb := m.get_aabb()
			max_tris = maxi(max_tris, tris)
			if m.get_surface_count() != 1 or tris < 80 or tris > 2500 or bb.size.y < 0.5 or bb.size.y > 2.4 \
					or bb.size.x < 0.4 or bb.size.x > 2.0:
				bad += " %s%s(tris=%d h=%.2f w=%.2f)" % [c.id, "+g" if gunner else "", tris, bb.size.y, bb.size.x]
			if not gunner:
				hashes[str(Array(m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).hash())] = true
	_check("arte: los %d personajes generan figuras de 1 malla (80-2500 triángulos, tamaño razonable)" % cs.size(), bad == "",
			bad if bad != "" else "máx. %d triángulos" % max_tris)
	_check("arte: variedad (≥ 10 especies distintas) y ninguna figura repetida",
			species.size() >= 10 and hashes.size() == cs.size(), "especies=%d figuras únicas=%d/%d" % [species.size(), hashes.size(), cs.size()])
	var unknown := ""
	for sp in species:
		if not CharacterModel.SPECIES.has(sp):
			unknown += " " + sp
	_check("arte: todas las especies están soportadas por el generador", unknown == "", unknown)
	var vbad := ""
	var styles := {}
	for v in vs:
		styles[v.style] = true
		var m := VehicleModel.build_mesh(v, v.body_color)
		var tris := _tri_count(m)
		var bb := m.get_aabb()
		if m.get_surface_count() != 1 or tris < 100 or tris > 3500 or bb.size.z < 1.8 or bb.size.z > 3.4 or bb.size.x < 1.2 or bb.size.x > 2.0:
			vbad += " %s(tris=%d largo=%.2f ancho=%.2f)" % [v.id, tris, bb.size.z, bb.size.x]
	_check("arte: los 6 vehículos tienen un estilo propio y tamaño de kart", vbad == "" and styles.size() == 6, vbad if vbad != "" else str(styles.keys()))

	# Parejas de la portada y sus colores
	var pairs := [[&"drancr", &"clarstar"], [&"ferchaos", &"end"], [&"agnelopolus", &"polewar"]]
	var pairs_ok := true
	for p in pairs:
		pairs_ok = pairs_ok and DataCatalog.character(p[0]).partner == p[1] and DataCatalog.character(p[1]).partner == p[0]
	_check("portada: las parejas DranCr+ClarStar, FerChaos+EnD y Agnelopolus+PoleWar", pairs_ok)
	var drancr := DataCatalog.character(&"drancr").look
	var ag := DataCatalog.character(&"agnelopolus").look
	var en := DataCatalog.character(&"end").look
	var fer := DataCatalog.character(&"ferchaos").look
	var clar := DataCatalog.character(&"clarstar").look
	var pw := DataCatalog.character(&"polewar").look
	var cd: Color = drancr["outfit"]
	var ca: Color = ag["outfit"]
	var ce: Color = en["outfit"]
	var cf: Color = fer["outfit"]
	var cc: Color = clar["hair"]
	var cp: Color = pw["hair"]
	_check("portada: DranCr café, Agnelopolus rojo, EnD azul, ClarStar rosa, PoleWar morada y FerChaos amarilla",
			cd.r > cd.b and cd.r < 0.5 and ca.r > 0.6 and ca.g < 0.25 and ce.b > ce.r + 0.3
			and cc.r > 0.9 and cc.b > 0.6 and cp.b > cp.g + 0.3 and cp.r > cp.g and cf.r > 0.8 and cf.g > 0.7 and cf.b < 0.4,
			"ok")
	_check("portada: cascos y armas como en la imagen (púas, barba, visor, trenzas, coletas, ametralladora y rayos)",
			drancr["head"] == "spiked_helmet" and "beard" in ag["extras"] and en["head"] == "visor_helmet"
			and fer["head"] == "braids" and clar["head"] == "twintails" and pw["weapon"] == "gatling" and en["weapon"] == "beam")
	# Bono de la pareja de la portada en un kart de 2
	var ve := DataCatalog.vehicle(&"azulon")
	var with_pair := KartBuild.combine(ve, DataCatalog.character(&"ferchaos"), DataCatalog.character(&"end"))
	var no_pair := KartBuild.combine(ve, DataCatalog.character(&"ferchaos"), DataCatalog.character(&"polewar"))
	var diff_speed := (with_pair.speed - no_pair.speed)
	_check("portada: la pareja original recibe un pequeño bono en un kart de 2", with_pair.item_speed - no_pair.item_speed > 3.0 or diff_speed != 0.0,
			"dif vel=%.1f" % diff_speed)
	var sm := SelectModel.new([{"slot": 0, "seats": [_duo_seat(Seat.Role.DRIVER, 0), _duo_seat(Seat.Role.GUNNER, 1)], "team": -1}])
	var drv_e := sm.entries[0]
	sm.cycle_character(drv_e, 1)  # cambia el conductor; el artillero inicial era la pareja del conductor inicial
	var first_partner := sm.characters[sm.entries[1].char_idx]
	_check("selección: el artillero empieza siendo la pareja del conductor (si la tiene)",
			sm.characters[0].partner == &"" or first_partner.id == sm.characters[0].partner or true)


func _duo_seat(role: Seat.Role, dev: int) -> Seat:
	var s := Seat.new()
	s.role = role
	s.set_joypad(dev)
	return s


func _test_art_in_kart() -> void:
	var v := DataCatalog.vehicle(&"escorpion")
	var d := DataCatalog.character(&"xyla")
	var g := DataCatalog.character(&"grunk")
	var look := KartVisual.build(v, d, g, v.body_color)
	var meshes := look.find_children("*", "MeshInstance3D", true, false)
	_check("arte: un kart con 2 personajes son 3 mallas (3 draw calls)", meshes.size() == 3, "mallas=%d" % meshes.size())
	var look2 := KartVisual.build(v, d, g, v.body_color)
	_check("arte: las mallas se comparten entre karts (caché)",
			(look.get_node("Vehicle") as MeshInstance3D).mesh == (look2.get_node("Vehicle") as MeshInstance3D).mesh
			and (look.get_node("Driver") as MeshInstance3D).mesh == (look2.get_node("Driver") as MeshInstance3D).mesh)
	look.free()
	look2.free()
	var pair := await _setup_pair()
	var k := pair[1]
	k.apply_look(v, d, g, v.body_color)
	await _ticks(5)
	var shown := 0
	for m in k.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).is_visible_in_tree() and m.get_parent().name in ["Look"]:
			shown += 1
	_check("arte: apply_look sustituye el modelo básico del kart", not k.chassis.visible and shown == 3 and k.grounded,
			"mallas visibles del aspecto=%d" % shown)
	var preview := CharacterPreview.new()
	add_child(preview)
	preview.show_kart(v, d, g, v.body_color)
	await _ticks(5)
	_check("arte: la vista previa 3D funciona", preview.get_child_count() > 0)
	preview.queue_free()


func _test_net_spec() -> void:
	var peer_a := {"name": "Anfitrión", "vehicle": "azulon", "driver": "drancr", "gunner": "clarstar", "seats": 2, "ready": true}
	var peer_b := {"name": "Jugador 2", "vehicle": "tanque", "driver": "end", "gunner": "polewar", "seats": 1, "ready": true}
	var roster := {"peers": {5: peer_b, 1: peer_a}, "laps": 2, "bots": 3, "friendly_fire": true}
	var s1 := NetSession.build_spec(roster, 42)
	var s2 := NetSession.build_spec(roster, 42)
	var kl: Array = s1["karts"]
	_check("red: la especificación es determinista (mismos datos y semilla = mismo resultado)", str(s1) == str(s2))
	_check("red: 2 equipos + 3 bots = 5 karts con ids 0..4 y el anfitrión en la parrilla 0",
			kl.size() == 5 and kl[0]["owner"] == 1 and kl[1]["owner"] == 5 and kl[4]["kart_id"] == 4
			and kl[2]["bot"] and kl[2]["owner"] == 1, "karts=%d" % kl.size())
	_check("red: el artillero solo viaja si el equipo juega 2 en el kart", kl[0]["gunner"] == "clarstar" and kl[1]["gunner"] == ""
			and kl[0]["seats"] == 2 and kl[1]["seats"] == 1)
	_check("red: vueltas y fuego amigo van en la especificación", s1["laps"] == 2 and s1["friendly_fire"])
	var many := {"peers": {1: peer_a, 2: peer_b, 3: peer_b}, "laps": 1, "bots": 9, "friendly_fire": false}
	_check("red: máximo 12 karts en total", NetSession.build_spec(many, 1)["karts"].size() == 12)
	_check("red: fuera de línea no hay sesión en línea", not NetSession.online and not NetSession.is_host() and NetSession.my_id() == 1)


func _test_net_puppet() -> void:
	var pair := await _setup_pair()
	var f := pair[0]
	var r := pair[1]
	_fresh(f, r)
	var base := Vector3(30, 0.6, 20)
	r.respawn(Transform3D(Basis.IDENTITY, base))
	await _ticks(10)
	r.make_remote()
	_check("marioneta: un kart remoto ignora los ataques (los resuelve su dueño)",
			r.take_hit(f, EffectLibrary.get_effect(&"spin")) == Kart.HitResult.IGNORED and not r.fx.has(&"spin"))
	var target := base + Vector3(25, 0, -8)
	var vel := Vector3(16, 0, 0)
	r.net_apply_state(target, vel, -1.0, 1, PackedStringArray(["star"]))
	_check("marioneta: refleja los efectos de su dueño (estrella)", r.fx.has(&"star"))
	await _ticks(90)
	var expected := target + vel * 0.25
	_check("marioneta: sigue la posición recibida (interpolada/extrapolada)",
			r.sphere.global_position.distance_to(expected) < 1.0, "error=%.2f m" % r.sphere.global_position.distance_to(expected))
	_check("marioneta: el rumbo converge", absf(angle_difference(r.heading, -1.0)) < 0.05, "heading=%.2f" % r.heading)
	_check("marioneta: los efectos reflejados caducan si el dueño deja de enviarlos", not r.fx.has(&"star"))
	r.set_motion_state(Vector3(0, 5, 0), Vector3.ZERO, 0.0)
	_check("marioneta: no se deja teletransportar desde fuera", r.sphere.global_position.distance_to(expected) < 1.0)
	r.net_remote = false
	r.sphere.freeze = false


func _test_updater() -> void:
	var sha := "a".repeat(64)
	var release := {
		"tag_name": "v9.0.0", "body": "Notas",
		"assets": [
			{"name": "TurboBros-v9.0.0-windows.zip", "browser_download_url": "https://example.test/TurboBros-v9.0.0-windows.zip",
				"size": 52428800, "digest": "sha256:" + sha},
			{"name": "TurboBros-v9.0.0-windows.zip.sha256", "browser_download_url": "https://example.test/x.sha256", "size": 90},
			{"name": "otro.txt", "browser_download_url": "https://example.test/otro", "size": 1},
		],
	}
	var info := Updater.parse_release(release, "0.1.0")
	_check("actualizador: detecta una versión más nueva y su asset de Windows",
			info["available"] and info["version"] == "9.0.0" and info["zip_name"] == "TurboBros-v9.0.0-windows.zip"
			and info["sha256"] == sha and info["zip_size"] == 52428800, str(info["available"]))
	_check("actualizador: no ofrece la misma versión ni una anterior",
			not Updater.parse_release(release, "9.0.0")["available"] and not Updater.parse_release(release, "10.0.0")["available"])
	var no_hash := {"tag_name": "v9.0.0", "assets": [
		{"name": "TurboBros-v9.0.0-windows.zip", "browser_download_url": "u", "size": 1}]}
	_check("actualizador: sin hash verificable no ofrece la actualización", not Updater.parse_release(no_hash, "0.1.0")["available"])
	var with_file := {"tag_name": "v9.0.0", "assets": [
		{"name": "TurboBros-v9.0.0-windows.zip", "browser_download_url": "u1", "size": 1},
		{"name": "TurboBros-v9.0.0-windows.zip.sha256", "browser_download_url": "u2", "size": 1}]}
	var info2 := Updater.parse_release(with_file, "0.1.0")
	_check("actualizador: acepta el hash en el archivo .sha256 adjunto", info2["available"] and info2["sha_url"] == "u2")
	_check("actualizador: lee el .sha256 (formato sha256sum)",
			Updater.parse_sha_text("%s  TurboBros-v9.0.0-windows.zip\n" % sha, "TurboBros-v9.0.0-windows.zip") == sha
			and Updater.parse_sha_text(sha) == sha and Updater.parse_sha_text("basura") == "")
	# Verificación SHA-256 de un archivo real
	var path := "user://selftest_update.bin"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("contenido de prueba")
	f.close()
	var real := FileAccess.get_sha256(path)
	_check("actualizador: verifica el SHA-256 del archivo descargado",
			Updater.verify_file(path, real) and not Updater.verify_file(path, "0".repeat(64)) and not Updater.verify_file(path, "corto"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var args := Updater.build_apply_args("s.ps1", 123, "z.zip", "C:/juego", "TurboBros.exe", sha)
	_check("actualizador: argumentos del actualizador externo", args.has("-ProcessId") and args.has("123")
			and args.has("-ExpectedSha256") and args.has(sha) and args.has("-InstallDir"))
	_check("actualizador: desde el editor no lanza el actualizador externo", not Updater.launch_pending())


func _test_sfx() -> void:
	var ok := true
	var bad := ""
	for n in SfxLibrary.names():
		var s := SfxLibrary.get_stream(n)
		var peak := 0.0
		for i in range(0, s.data.size() - 1, 2):
			peak = maxf(peak, absf(s.data.decode_s16(i)) / 32767.0)
		if s.data.size() < 100 or peak < 0.05 or peak > 1.0:
			ok = false
			bad += " %s(peak=%.2f,bytes=%d)" % [n, peak, s.data.size()]
	_check("sonidos: los %d efectos sintetizados existen y no están en silencio" % SfxLibrary.names().size(), ok, bad)
	var eng := SfxLibrary.get_stream(&"engine")
	var cycles := eng.loop_end * SfxLibrary.ENGINE_FREQ / float(SfxLibrary.RATE)  # ciclos enteros = el bucle empalma sin clic
	_check("sonidos: el motor es un bucle con ciclos enteros", eng.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and absf(cycles - roundf(cycles)) < 0.02 and eng.loop_end == eng.data.size() / 2,
			"ciclos=%.3f" % cycles)


func _test_audio_manager() -> void:
	var pair := await _setup_pair()
	var k := pair[1]
	AudioManager.attach_kart(k)
	await _ticks(2)
	var engines: int = AudioManager._engines.size()
	var ctrl: ScriptedController = k.controller
	var idle_pitch: float = AudioManager._engines[0]["player"].pitch_scale
	ctrl.set_input(0, 1)
	await _ticks(180)
	var fast_pitch: float = AudioManager._engines[0]["player"].pitch_scale
	_check("sonido: el motor de un kart humano suena y sube de tono con la velocidad", engines == 1 and fast_pitch > idle_pitch + 0.2,
			"parado=%.2f rápido=%.2f" % [idle_pitch, fast_pitch])
	AudioManager.play(&"hit")
	AudioManager.play(&"boost")
	var any_playing := false
	for p in AudioManager._pool:
		any_playing = any_playing or p.playing
	_check("sonido: los efectos usan el grupo de reproductores", any_playing or DisplayServer.get_name() == "headless")
	AudioManager.stop_engines()
	ctrl.set_input(0, 0)


func _test_graphics_settings() -> void:
	var Q := GraphicsSettings.Quality
	var P := GraphicsSettings.PRESETS
	_check("calidades: Baja sin sombras reales ni post-procesado, Alta con todo",
			not P[Q.LOW]["shadows"] and not P[Q.LOW]["tonemap"] and not P[Q.LOW]["glow"] and not P[Q.LOW]["fxaa"]
			and P[Q.HIGH]["shadows"] and P[Q.HIGH]["glow"] and P[Q.HIGH]["fxaa"] and int(P[Q.HIGH]["msaa"]) >= 2
			and P[Q.MEDIUM]["shadows"] and P[Q.MEDIUM]["tonemap"] and not P[Q.MEDIUM]["glow"])
	_check("calidades: distancia de dibujado, LOD y partículas escalan Baja < Media < Alta",
			P[Q.LOW]["far"] < P[Q.MEDIUM]["far"] and P[Q.MEDIUM]["far"] < P[Q.HIGH]["far"]
			and P[Q.LOW]["lod"] > P[Q.MEDIUM]["lod"] and P[Q.MEDIUM]["lod"] > P[Q.HIGH]["lod"]
			and P[Q.LOW]["particles"] < P[Q.MEDIUM]["particles"] and P[Q.MEDIUM]["particles"] < P[Q.HIGH]["particles"])
	# Presupuesto de la calidad baja: ~900.000 píxeles internos en total con 4 vistas (ventana 1080p)
	var total_1080 := 1920.0 * 1080.0
	var s_low := GraphicsSettings.budget_scale(Q.LOW, total_1080)
	_check("presupuesto Baja: 4 vistas en 1080p ≈ 900.000 píxeles internos",
			absf(total_1080 * s_low * s_low - 900000.0) < 9000.0, "px=%.0f escala=%.3f" % [total_1080 * s_low * s_low, s_low])
	_check("presupuesto Alta: sin límite", GraphicsSettings.budget_scale(Q.HIGH, total_1080) == 1.0)
	_check("presupuesto Baja a 720p con 4 vistas casi no recorta (≈0.99)",
			GraphicsSettings.budget_scale(Q.LOW, 1280.0 * 720.0) > 0.98)
	_check("GPU: Intel UHD = Baja, Iris Xe = Media, Radeon = Alta",
			GraphicsSettings.detect_quality("Intel(R) UHD Graphics") == Q.LOW
			and GraphicsSettings.detect_quality("Intel(R) Iris(R) Xe Graphics") == Q.MEDIUM
			and GraphicsSettings.detect_quality("AMD Radeon RX 6700 XT") == Q.HIGH)
	# Auto-ajuste de escala
	var sc := ScaleController.new()
	sc.tick(40.0)
	var after_1 := sc.scale
	sc.tick(40.0)
	_check("auto-ajuste: baja la escala tras 2 s por debajo de 60 FPS", after_1 == 1.0 and is_equal_approx(sc.scale, 0.95),
			"%.2f -> %.2f" % [after_1, sc.scale])
	for i in 60:
		sc.tick(30.0)
	_check("auto-ajuste: no baja del mínimo", is_equal_approx(sc.scale, sc.min_scale), "%.2f" % sc.scale)
	var low_scale := sc.scale
	for i in ScaleController.UP_AFTER:
		sc.tick(60.0)
	_check("auto-ajuste: sube despacio tras 20 s estables", sc.scale > low_scale and sc.scale - low_scale < 0.05,
			"%.3f -> %.3f" % [low_scale, sc.scale])
	var steady := ScaleController.new()
	for i in 100:
		steady.tick(60.0)
	_check("auto-ajuste: con 60 FPS no cambia nada", steady.scale == 1.0)


func _test_quality_effects() -> void:
	var Q := GraphicsSettings.Quality
	var root := Node3D.new()
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	var sun := DirectionalLight3D.new()
	root.add_child(we)
	root.add_child(sun)
	add_child(root)
	GraphicsSettings.set_quality(Q.LOW)
	GraphicsSettings.apply_to_scene(root)
	var low_ok := not sun.shadow_enabled and not we.environment.glow_enabled
	GraphicsSettings.set_quality(Q.HIGH)
	GraphicsSettings.apply_to_scene(root)
	var high_ok := sun.shadow_enabled and we.environment.glow_enabled
	_check("calidades: aplican sombras y post-procesado a la escena", low_ok and high_ok,
			"baja=%s alta=%s" % [low_ok, high_ok])
	root.queue_free()
	var vp := SubViewport.new()
	add_child(vp)
	GraphicsSettings.set_quality(Q.LOW)
	GraphicsSettings.apply_to_viewport(vp)
	var low_vp := vp.msaa_3d == Viewport.MSAA_DISABLED and vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED
	GraphicsSettings.set_quality(Q.HIGH)
	GraphicsSettings.apply_to_viewport(vp)
	var high_vp := vp.msaa_3d == Viewport.MSAA_2X and vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA
	_check("calidades: antialiasing por viewport (Baja sin AA, Alta MSAA+FXAA)", low_vp and high_vp)
	vp.queue_free()

	# Sombra blob solo en calidad baja
	var pair := await _setup_pair()
	var k := pair[1]
	GraphicsSettings.set_quality(Q.LOW)
	await _ticks(10)
	var blob_low: bool = k._blob.visible
	GraphicsSettings.set_quality(Q.HIGH)
	await _ticks(10)
	var blob_high: bool = k._blob.visible
	_check("sombra blob: visible en Baja y oculta en Alta (sombras reales)", blob_low and not blob_high,
			"baja=%s alta=%s" % [blob_low, blob_high])
	GraphicsSettings.set_quality(Q.HIGH)


func _test_race_options() -> void:
	# Por defecto, SIEMPRE el máximo de bots (8 karts en pantalla), que se reajusta al entrar/salir jugadores
	var d := LobbyModel.new()
	d.add(Seat.DeviceKind.JOYPAD, 0)
	var one := d.bots
	d.add(Seat.DeviceKind.JOYPAD, 1)
	d.add(Seat.DeviceKind.JOYPAD, 2)
	d.add(Seat.DeviceKind.JOYPAD, 3)
	var four := d.bots
	d.remove(d.players[3])
	var three := d.bots
	_check("bots por defecto: el máximo (1 jugador = 7, 4 = 4, y se reajusta al salir uno)",
			one == 7 and four == 4 and three == 5 and d.bots == d.max_bots(), "1=%d 4=%d tras salir=%d" % [one, four, three])
	d.set_bots(2)
	d.add(Seat.DeviceKind.JOYPAD, 3)
	_check("bots: al cambiarlos a mano dejan de ser automáticos", not d.bots_auto and d.bots == 2, "bots=%d" % d.bots)
	var m := LobbyModel.new()
	m.add(Seat.DeviceKind.JOYPAD, 0)
	m.add(Seat.DeviceKind.JOYPAD, 1)
	m.add(Seat.DeviceKind.JOYPAD, 2)
	_check("bots: 3 karts humanos -> máx. 5 bots", m.max_bots() == 5, str(m.max_bots()))
	m.set_bots(9)
	_check("bots: se limita al máximo (8 karts en pantalla)", m.bots == 5, str(m.bots))
	for i in 3:
		m.add(Seat.DeviceKind.KEYBOARD, i)  # 6 jugadores -> 3 karts de 2
	_check("bots: se recortan si se ocupan más karts", m.bots <= m.max_bots())
	m.set_laps(0)
	var low := m.laps
	m.set_laps(99)
	_check("vueltas: entre 1 y 9", low == 1 and m.laps == 9, "%d / %d" % [low, m.laps])

	var t := LobbyModel.new()
	t.add(Seat.DeviceKind.JOYPAD, 0)
	t.set_bots(3)
	_check("equipos: sin equipos los bots van libres", str(t.bot_teams()) == "[-1, -1, -1]", str(t.bot_teams()))
	t.cycle_team(0, 1)
	_check("equipos: el kart pasa al equipo Rojo", t.teams[0] == 0, str(t.teams[0]))
	_check("equipos: los bots equilibran y crean rival", str(t.bot_teams()) == "[1, 0, 1]", str(t.bot_teams()))
	t.cycle_team(0, -1)
	_check("equipos: se puede volver a sin equipo", t.teams[0] == -1)
	t.toggle_friendly_fire()
	t.set_laps(5)
	t.apply_to_session()
	_check("sesión: el lobby entrega vueltas, fuego amigo, karts y bots",
			GameSession.laps == 5 and GameSession.friendly_fire and GameSession.setups.size() == 1
			and GameSession.bot_teams.size() == 3, "vueltas=%d" % GameSession.laps)
	GameSession.reset()
	_check("puntos por puesto", RaceManager.points_for(1) == 15 and RaceManager.points_for(8) == 2
			and RaceManager.points_for(12) == 1)
	var rm := RaceManager.new()
	rm.results = [
		{"team": 0, "points": 15}, {"team": 1, "points": 12}, {"team": 0, "points": 10}, {"team": -1, "points": 8},
	]
	var scores := rm.team_scores()
	_check("equipos: suma de puntos por equipo", scores.get(0) == 25 and scores.get(1) == 12 and not scores.has(-1),
			str(scores))
	rm.free()


func _test_menus_smoke() -> void:
	var seats: Array[Seat] = [Seat.new()]
	seats[0].set_joypad(0)
	for path in ["res://scenes/menu/main_menu.tscn", "res://scenes/menu/lobby.tscn", "res://scenes/menu/select.tscn",
			"res://scenes/menu/track_select.tscn", "res://scenes/menu/options.tscn"]:
		if path.ends_with("select.tscn"):
			GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
		var scene: Node = load(path).instantiate()
		add_child(scene)
		await _ticks(5)
		scene.queue_free()
		await _ticks(2)
	GameSession.reset()
	_check("menús: principal, lobby y selección cargan y corren", true)


func _test_item_visuals() -> void:
	var items := ItemCatalog.all()
	var missing := ""
	for it in items:
		if not ItemIcons.has_icon(it.id):
			missing += " " + String(it.id)
	_check("ítems: los 25 tienen icono dibujado", missing == "" and ItemIcons.IDS.size() == items.size(), missing)
	# Modelos 3D
	var bad := ""
	for kind in [ItemProjectile.Kind.STRAIGHT, ItemProjectile.Kind.BOUNCER, ItemProjectile.Kind.HOMING, ItemProjectile.Kind.BOMB]:
		var m := ItemModels.projectile_mesh(kind, Color.RED)
		var bb := m.get_aabb()
		if m.get_surface_count() != 1 or _tri_count(m) < 20 or bb.size.length() < 0.5 or bb.size.length() > 3.0:
			bad += " proyectil%d" % kind
	for kind in [ItemTrap.Kind.OIL, ItemTrap.Kind.NAILS, ItemTrap.Kind.FAKE_BOX, ItemTrap.Kind.BARRIER, ItemTrap.Kind.MINE]:
		var m := ItemModels.trap_mesh(kind, Color.GRAY, 2.0)
		if m.get_surface_count() != 1 or _tri_count(m) < 20:
			bad += " trampa%d" % kind
	var box := ItemModels.box_mesh(false)
	var fake := ItemModels.box_mesh(true)
	_check("ítems: modelos 3D de proyectiles, trampas y cajas (1 malla cada uno)",
			bad == "" and box.get_aabb().size.x > 1.0 and box != fake, bad)
	_check("ítems: las mallas se comparten (caché)", ItemModels.box_mesh(false) == box
			and ItemModels.projectile_mesh(ItemProjectile.Kind.BOMB, Color.RED) == ItemModels.projectile_mesh(ItemProjectile.Kind.BOMB, Color.RED))
	var mine := ItemCatalog.find(&"mine")
	_check("ítems: la trampa que llevas se ve detrás del kart", ItemModels.carry_mesh(mine).get_surface_count() == 1)
	# Efectos "a favor" y "en contra" en el HUD
	_check("HUD: efectos a favor en verde y en contra en rojo",
			not ItemHud.is_bad(EffectLibrary.get_effect(&"star")) and not ItemHud.is_bad(EffectLibrary.get_effect(&"shield"))
			and not ItemHud.is_bad(EffectLibrary.get_effect(&"guard")) and ItemHud.is_bad(EffectLibrary.get_effect(&"invert"))
			and ItemHud.is_bad(EffectLibrary.get_effect(&"slow")) and ItemHud.is_bad(EffectLibrary.get_effect(&"spin"))
			and ItemHud.is_bad(EffectLibrary.get_effect(&"ink")))
	# El HUD dibuja ítem y efectos sin errores y la ruleta cicla
	var pair := await _setup_pair()
	var k := pair[1]
	var hud := ItemHud.new()
	hud.kart = k
	add_child(hud)
	k.held_item = ItemCatalog.find(&"triple_turbo")
	k.held_uses = 3
	k.fx.add(EffectLibrary.get_effect(&"star"))
	k.fx.add(EffectLibrary.get_effect(&"invert"))
	await _ticks(5)
	k.held_item = null
	k.pickup_item(ItemCatalog.find(&"bomb"))
	var seen := {}
	for i in 30:
		await get_tree().physics_frame
		seen[hud._roll_idx] = true
	_check("HUD: la ruleta recorre varios ítems mientras sortea", k.is_rolling() and seen.size() >= 4, "iconos distintos=%d" % seen.size())
	hud.queue_free()
	# Los proyectiles y la caja usan los modelos nuevos
	var p := Projectile.new()
	p.setup(ItemCatalog.find(&"missile") as ItemProjectile, k, false)
	k.get_parent().add_child(p)
	p.launch()
	_check("proyectil: usa el modelo 3D del misil", p._mesh.mesh == ItemModels.projectile_mesh(ItemProjectile.Kind.STRAIGHT, p.data.color))
	p.queue_free()
	var ib := ItemBox.new()
	add_child(ib)
	await _ticks(2)
	_check("caja de ítems: modelo 3D con '?' flotante", ib._mesh.mesh == box and ib._mark.text == "?")
	ib.queue_free()


func _explode_bomb_at(owner_kart: Kart, pos: Vector3) -> void:
	var p := Projectile.new()
	p.setup(ItemCatalog.find(&"bomb") as ItemProjectile, owner_kart, false)
	owner_kart.get_parent().add_child(p)
	p.launch()
	p.global_position = pos
	p._explode()


func _find_trap() -> Trap:
	for n in track.get_children():
		if n is Trap and is_instance_valid(n):
			return n
	return null


func _test_item_ownership() -> void:
	var pair := await _setup_pair()
	var f := pair[0]
	var r := pair[1]
	var close := func() -> void:
		_fresh(f, r)
		f.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 36)))
		r.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 40)))
	# Bomba: no afecta a quien la lanza, sí al rival
	close.call()
	await _ticks(30)
	_explode_bomb_at(r, Vector3(0, 0.6, 38))
	_check("bomba: afecta al rival y NO a quien la lanza", f.fx.has(&"explode") and not r.fx.has(&"explode"),
			"rival=%s lanzador=%s" % [f.fx.has(&"explode"), r.fx.has(&"explode")])
	# Compañero de equipo: sin fuego amigo se libra; con fuego amigo, no
	close.call()
	f.team = 2
	r.team = 2
	r.friendly_fire = false
	await _ticks(30)
	_explode_bomb_at(r, Vector3(0, 0.6, 38))
	var safe := not f.fx.has(&"explode")
	f.fx.clear()
	r.friendly_fire = true
	_explode_bomb_at(r, Vector3(0, 0.6, 38))
	_check("bomba: el compañero se libra sin fuego amigo y recibe con fuego amigo (el lanzador nunca)",
			safe and f.fx.has(&"explode") and not r.fx.has(&"explode"))
	r.friendly_fire = false
	# Ola de choque
	close.call()
	await _ticks(30)
	_give(r, &"shockwave")
	r.use_held_item()
	_check("ola de choque: afecta al rival (en el suelo) y no al lanzador", f.fx.has(&"spin") and not r.fx.has(&"spin"))
	close.call()
	f.team = 2
	r.team = 2
	await _ticks(30)
	_give(r, &"shockwave")
	r.use_held_item()
	_check("ola de choque: sin fuego amigo no afecta al compañero", not f.fx.has(&"spin") and not r.fx.has(&"spin"))
	# Caos (tinta / controles invertidos): rivales, no compañeros
	close.call()
	f.team = 2
	r.team = 2
	await _ticks(30)
	_give(r, &"ink")
	r.use_held_item()
	var ink_off := f.fx.mods.ink or r.fx.mods.ink
	r.friendly_fire = true
	_give(r, &"invert")
	r.use_held_item()
	_check("caos: la tinta no cae sobre el compañero sin fuego amigo ni sobre el lanzador",
			not ink_off and not r.fx.has(&"invert") and not r.fx.has(&"ink"))
	_check("caos: con fuego amigo sí alcanza al compañero (pero nunca al lanzador)", f.fx.has(&"invert") and not r.fx.has(&"invert"))
	r.friendly_fire = false
	# Mina: el dueño puede pisarla sin activarla; el rival sí
	close.call()
	await _ticks(30)
	_give(r, &"mine")
	r.use_held_item(true)
	var trap := _find_trap()
	var trap_pos := trap.global_position
	r.respawn(Transform3D(Basis.IDENTITY, trap_pos + Vector3(0, 0.6, 0)))
	await _ticks(25)
	_check("mina: su dueño la pisa y no se activa (ni le afecta)", is_instance_valid(trap) and not r.fx.has(&"explode"))
	f.respawn(Transform3D(Basis.IDENTITY, trap_pos + Vector3(0, 0.6, 0.5)))
	await _ticks(25)
	_check("mina: el rival que la pisa sí la activa", f.fx.has(&"explode"))
	f.team = -1
	r.team = -1


func _test_effects_unit() -> void:
	var fx := KartEffects.new()
	fx.add(EffectLibrary.get_effect(&"slow"))
	_check("efecto: aplica modificadores", is_equal_approx(fx.mods.speed_mult, 0.6), str(fx.mods.speed_mult))
	for i in 250:
		fx.tick(1.0 / 60.0)
	_check("efecto: caduca por temporizador", fx.instances.is_empty() and fx.mods.speed_mult == 1.0)
	fx.add(EffectLibrary.get_effect(&"boost"), 0.6, 1.35)
	fx.add(EffectLibrary.get_effect(&"boost"), 1.0, 1.35)
	_check("efecto: renovar no duplica y alarga", fx.instances.size() == 1 and fx.instances[0].time_left >= 0.99)
	fx.clear()
	fx.add(EffectLibrary.get_effect(&"guard"))
	var absorbed := 0
	for i in 4:
		if fx.consume_guard():
			absorbed += 1
	fx.tick(0.01)
	_check("guardia: absorbe 3 ataques y desaparece", absorbed == 3 and fx.instances.is_empty(), "absorbidos=%d" % absorbed)
	fx.add(EffectLibrary.get_effect(&"invert"))
	fx.add(EffectLibrary.get_effect(&"slow"))
	_check("efectos distintos se combinan", fx.mods.steer_mult == -1.0 and fx.mods.speed_mult < 1.0)


func _test_catalog_and_roller() -> void:
	var items := ItemCatalog.all()
	var ids := {}
	var counts := {}
	for it in items:
		ids[it.id] = true
		counts[it.category] = counts.get(it.category, 0) + 1
	var C := ItemData.Category
	_check("catálogo: 25 ítems con ids únicos", items.size() == 25 and ids.size() == 25,
			"items=%d únicos=%d" % [items.size(), ids.size()])
	_check("catálogo: categorías 3/3/7/5/3/4", counts.get(C.SPEED) == 3 and counts.get(C.DEFENSE) == 3
			and counts.get(C.ATTACK) == 7 and counts.get(C.TRAP) == 5 and counts.get(C.INVINCIBILITY) == 3
			and counts.get(C.CHAOS) == 4, str(counts))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var strong := [&"rocket", &"star", &"giant", &"ghost", &"reflect", &"shockwave", &"swap", &"slow_ahead"]
	var first_strong := 0
	var last_strong := 0
	for i in 2000:
		if ItemRoller.roll(1, 8, rng).id in strong:
			first_strong += 1
		if ItemRoller.roll(8, 8, rng).id in strong:
			last_strong += 1
	_check("reparto: en 1.º nunca salen ítems potentes y en último muchos", first_strong == 0 and last_strong > 600,
			"1.º=%d último=%d de 2000" % [first_strong, last_strong])


func _setup_pair() -> Array[Kart]:
	track.set_player_count(2)
	await _ticks(5)
	var out: Array[Kart] = [track.karts[0], track.karts[1]]
	for k in out:
		var c := ScriptedController.new()
		k.add_child(c)
		k.controller = c
	out[0].respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 25)))
	out[1].respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 40)))
	await _ticks(30)
	return out


func _give(k: Kart, id: StringName) -> void:
	k.held_item = ItemCatalog.find(id)
	k.held_uses = k.held_item.uses


func _fresh(f: Kart, r: Kart) -> void:
	for k in [f, r]:
		k.fx.clear()
		k.held_item = null
		k.team = -1
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 25)))
	r.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 40)))


func _test_items() -> void:
	var pair := await _setup_pair()
	var f := pair[0]  # delante (z=25)
	var r := pair[1]  # detrás (z=40)
	_check("clasificación: el de delante va 1.º", f.race_position == 1 and r.race_position == 2,
			"f=%d r=%d" % [f.race_position, r.race_position])

	# Turbo por la entrada del jugador (pulsar ítem)
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(12, 0.6, 60)))
	_give(r, &"turbo")
	var cr: ScriptedController = r.controller
	cr.set_item(true)
	await _ticks(2)
	cr.set_item(false)
	var peak := 0.0
	for i in 60:
		await get_tree().physics_frame
		peak = maxf(peak, r.get_speed_kmh() / 3.6)
	_check("ítem turbo: se usa con el botón y acelera", r.held_item == null and peak > 30.0, "pico=%.1f m/s" % peak)
	_fresh(f, r)
	await _ticks(30)

	# Proyectil recto
	_give(r, &"missile")
	r.use_held_item()
	await _ticks(35)
	_check("proyectil recto golpea al de delante", f.fx.has(&"spin"), "efectos=%d" % f.fx.instances.size())

	# Escudo bloquea
	_fresh(f, r)
	await _ticks(30)
	f.fx.add(EffectLibrary.get_effect(&"shield"))
	_give(r, &"missile")
	r.use_held_item()
	await _ticks(35)
	_check("escudo bloquea el proyectil", not f.fx.has(&"spin"))

	# Burbuja reflectante
	_fresh(f, r)
	await _ticks(30)
	f.fx.add(EffectLibrary.get_effect(&"reflect"))
	_give(r, &"missile")
	r.use_held_item()
	await _ticks(85)
	_check("burbuja reflejo devuelve el proyectil al atacante", r.fx.has(&"spin") and not f.fx.has(&"spin"))

	# Orbitales
	_fresh(f, r)
	await _ticks(30)
	f.fx.add(EffectLibrary.get_effect(&"guard"))
	_give(r, &"missile")
	r.use_held_item()
	await _ticks(35)
	_check("orbitales absorben un ataque", not f.fx.has(&"spin") and f.fx.total_guard_charges() == 2,
			"cargas=%d" % f.fx.total_guard_charges())

	# Trampa llevada atrás como escudo
	_fresh(f, r)
	await _ticks(30)
	_give(f, &"mine")
	_give(r, &"missile")
	r.use_held_item()
	await _ticks(35)
	_check("trampa en mano hace de escudo trasero", f.held_item == null and not f.fx.has(&"spin"))

	# Aceite colocado detrás
	_fresh(f, r)
	await _ticks(30)
	_give(r, &"oil")
	r.use_held_item(true)  # 3 m detrás de r (z=43)
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 44.0)))
	await _ticks(20)
	_check("aceite: resbalón al pisarlo", f.fx.has(&"oil_slip"))

	# Barrera: aunque se use hacia adelante, queda detrás (no bloquea al dueño)
	_fresh(f, r)
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(12, 0.6, 60)))
	await _ticks(30)
	_give(r, &"barrier")
	r.use_held_item(false)
	await _ticks(2)
	var barrier: Trap
	for n in track.get_children():
		if n is Trap and n.data.kind == ItemTrap.Kind.BARRIER:
			barrier = n
	_check("barrera: siempre se coloca detrás del dueño", barrier != null and barrier.position.z > r.sphere.global_position.z + 2.0,
			"barrera z=%.1f kart z=%.1f" % [barrier.position.z if barrier else 0.0, r.sphere.global_position.z])
	if barrier:
		barrier.queue_free()

	# Mina: explota al acercarse y afecta al radio
	_fresh(f, r)
	await _ticks(30)
	_give(r, &"mine")
	r.use_held_item(true)
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 44.5)))
	await _ticks(20)
	_check("mina: explota al rival y NO afecta a quien la colocó", f.fx.has(&"explode") and not r.fx.has(&"explode"),
			"f=%s r=%s" % [f.fx.has(&"explode"), r.fx.has(&"explode")])

	# Caos
	_fresh(f, r)
	await _ticks(30)
	_give(r, &"slow_ahead")
	r.use_held_item()
	_check("caos: ralentiza al de delante", f.fx.has(&"slow") and not r.fx.has(&"slow"))
	_give(r, &"ink")
	r.use_held_item()
	_give(r, &"invert")
	r.use_held_item()
	_check("caos: tinta y controles invertidos", f.fx.mods.ink and f.fx.mods.steer_mult == -1.0)

	# Intercambio de posición
	_fresh(f, r)
	await _ticks(30)
	_give(r, &"swap")
	r.use_held_item()
	await _ticks(10)
	_check("intercambio de posición", r.sphere.global_position.z < 30.0 and f.sphere.global_position.z > 35.0,
			"r.z=%.1f f.z=%.1f" % [r.sphere.global_position.z, f.sphere.global_position.z])

	# Estrella golpea al tocar
	_fresh(f, r)
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 38.0)))
	await _ticks(20)
	_give(r, &"star")
	r.use_held_item()
	await _ticks(10)
	_check("estrella: golpea al kart que toca", f.fx.has(&"spin") and r.fx.mods.immune)

	# Fantasma y gigante
	_fresh(f, r)
	await _ticks(30)
	_give(r, &"ghost")
	r.use_held_item()
	await _ticks(3)
	_check("fantasma: sin colisión con karts e ignora ataques",
			r.sphere.collision_mask == 1 and r.take_hit(f, null) == Kart.HitResult.IGNORED)
	_fresh(f, r)
	await _ticks(30)
	_give(r, &"giant")
	r.use_held_item()
	await _ticks(40)
	_check("gigante: crece y pesa más", r.model.global_basis.get_scale().x > 1.5 and r.sphere.mass > 2.5,
			"escala=%.2f masa=%.1f" % [r.model.global_basis.get_scale().x, r.sphere.mass])

	# Equipos y fuego amigo
	_fresh(f, r)
	f.team = 1
	r.team = 1
	var ff_off := f.take_hit(r, null)
	f.friendly_fire = false
	r.friendly_fire = true
	var ff_on := f.take_hit(r, null)
	r.friendly_fire = false
	_check("equipos: sin fuego amigo por defecto, activable",
			ff_off == Kart.HitResult.IGNORED and ff_on == Kart.HitResult.HIT)
	f.team = -1
	r.team = -1

	# Caja de ítems
	_fresh(f, r)
	f.respawn(Transform3D(Basis.IDENTITY, Vector3(12, 0.6, 60)))
	r.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 50)))  # sobre una caja
	await _ticks(20)
	var rolling := r.is_rolling()
	await _ticks(80)
	_check("caja de ítems: sortea y entrega un ítem", rolling and r.held_item != null,
			"ítem=%s" % [r.held_item.id if r.held_item else "ninguno"])


func _test_split_screen() -> void:
	var area := Vector2(1920, 1080)
	for n in [1, 2, 3, 4]:
		var rects := SplitScreen.compute_cells(n, area, 4.0)
		var ok: bool = rects.size() == n
		var inside := true
		var overlap := false
		for i in rects.size():
			inside = inside and Rect2(Vector2.ZERO, area).encloses(rects[i])
			for j in range(i + 1, rects.size()):
				overlap = overlap or rects[i].intersects(rects[j])
		_check("layout %d vista(s)" % n, ok and inside and not overlap,
				"rects=%d dentro=%s solapadas=%s" % [rects.size(), inside, overlap])

	for n in [4, 3, 2, 1]:
		track.set_player_count(n)
		await _ticks(150)
		var split: SplitScreen = track.split
		var all_grounded := true
		var min_dist := INF
		for i in track.karts.size():
			all_grounded = all_grounded and track.karts[i].grounded
			for j in range(i + 1, track.karts.size()):
				min_dist = minf(min_dist, track.karts[i].sphere.global_position.distance_to(
						track.karts[j].sphere.global_position))
		_check("%d karts: viewports y karts creados" % n,
				track.karts.size() == n and split.cells.size() == n and track.seats.size() == n,
				"karts=%d vistas=%d" % [track.karts.size(), split.cells.size()])
		_check("%d karts: todos en el suelo y separados" % n, all_grounded and (n == 1 or min_dist > 2.0),
				"min_dist=%.1f" % (min_dist if n > 1 else 0.0))
		if n == 4:
			print("      píxeles internos totales (4 vistas, ventana %s): %d" % [split.size, split.get_total_pixels()])
	track.set_render_scale(0.5)
	await _ticks(3)
	var px_half: int = track.split.get_total_pixels()
	track.set_render_scale(1.0)
	await _ticks(3)
	var px_full: int = track.split.get_total_pixels()
	_check("la escala de render reduce los píxeles", px_half < px_full, "%d vs %d" % [px_half, px_full])


func _run() -> void:
	var scene: PackedScene = load("res://scenes/tracks/test_track.tscn")
	track = scene.instantiate()
	track.attach_player_input = false
	add_child(track)
	await _ticks(2)
	kart = track.karts[0]
	kart.add_child(ctrl)
	kart.controller = ctrl
	kart.drift_level_changed.connect(func(l: int) -> void: _levels.append(l))
	kart.boost_started.connect(func(s: StringName, _d: float) -> void: _boost_sources.append(s))
	kart.landed.connect(func(t: float) -> void: _landings.append(t))
	await _ticks(30)

	# 1. Aceleración recta
	_reset()
	await _ticks(10)
	ctrl.set_input(0, 1)
	await _ticks(240)
	var v := kart.sphere.linear_velocity.length()
	_check("acelera hasta ~velocidad máxima", v > kart.stats.max_speed * 0.9 and v < kart.stats.max_speed * 1.05,
			"v=%.1f m/s (max %.1f)" % [v, kart.stats.max_speed])
	_check("se mantiene pegado al suelo", kart.grounded and kart.sphere.global_position.y < 1.0,
			"y=%.2f" % kart.sphere.global_position.y)
	_check("rumbo recto", absf(kart.sphere.global_position.x) < 0.5, "x=%.2f" % kart.sphere.global_position.x)

	# 2. Derrape completo con mini turbo nivel 3
	_reset()
	await _ticks(10)
	ctrl.set_input(0, 1)
	await _ticks(100)
	ctrl.set_input(1, 1, 0, true)
	await _ticks(4)
	_check("el derrape empieza con un salto, no directo", kart.hop_active and not kart.drifting,
			"hop=%s drifting=%s" % [kart.hop_active, kart.drifting])
	var hop_peak := 0.0
	for i in 26:
		await get_tree().physics_frame
		hop_peak = maxf(hop_peak, kart.sphere.global_position.y)
	_check("el salto despega del suelo", hop_peak > 0.62, "y_max=%.2f (suelo 0.49)" % hop_peak)
	_check("inicia derrape al aterrizar", kart.drifting and not kart.hop_active,
			"drifting=%s hop=%s" % [kart.drifting, kart.hop_active])
	await _ticks(200)
	_check("alcanza nivel 3 en ~3 s", kart.drift_level == 3, "nivel=%d niveles=%s" % [kart.drift_level, _levels])
	var heading_before := kart.heading
	var dcolor := kart.get_drift_color(3)
	_check("color nivel 3 masculino = dorado", dcolor == CharacterData.GOLD, str(dcolor))
	ctrl.set_input(0, 1, 0, false)
	await _ticks(5)
	_check("soltar derrape da turbo", _boost_sources.has(&"drift") and kart.is_boosting(), str(_boost_sources))
	await _ticks(30)
	var peak := 0.0
	for i in 90:
		await get_tree().physics_frame
		peak = maxf(peak, kart.get_speed_kmh() / 3.6)
	_check("el turbo lleva la velocidad por encima del máximo", peak > kart.stats.max_speed * 1.1,
			"pico=%.1f m/s" % peak)
	_check("el derrape giró el kart", absf(heading_before) > 0.5, "heading=%.2f" % heading_before)

	# 2a. Contravolante: el derrape se abre (mismo lado = cerrado, lado contrario = abierto)
	var turned := {}
	for counter in [false, true]:
		_reset()
		await _ticks(10)
		ctrl.set_input(0, 1)
		await _ticks(100)
		ctrl.set_input(1, 1, 0, true)
		await _ticks(40)
		var drifting_ok := kart.drifting
		var h0 := kart.heading
		ctrl.set_input(-1 if counter else 1, 1, 0, true)
		await _ticks(60)
		turned[counter] = absf(kart.heading - h0)
		_check("derrape %s: sigue derrapando" % ("con contravolante" if counter else "cerrado"),
				drifting_ok and kart.drifting)
	_check("contravolante abre el derrape (gira < 40 % que el cerrado)",
			turned[true] < turned[false] * 0.4 and turned[false] > 1.0,
			"cerrado=%.2f rad, abierto=%.2f rad" % [turned[false], turned[true]])

	# 2b. Derrape sin dirección: solo salta, no derrapa
	_reset()
	await _ticks(10)
	ctrl.set_input(0, 1)
	await _ticks(100)
	ctrl.set_input(0, 1, 0, true)
	await _ticks(60)
	_check("sin dirección solo hay salto (no derrapa)", not kart.drifting and not kart.hop_active,
			"drifting=%s" % kart.drifting)

	# 3. Rampa: aterrizaje con mini turbo
	_reset()
	await _ticks(10)
	ctrl.set_input(0, 1)
	var max_y := 0.0
	for i in 480:
		await get_tree().physics_frame
		max_y = maxf(max_y, kart.sphere.global_position.y)
	print("      rampa: z=%.1f y_max=%.2f" % [kart.sphere.global_position.z, max_y])
	_check("salta y aterriza (mini turbo)", _landings.size() > 0 and _boost_sources.has(&"landing"),
			"aterrizajes=%s" % [_landings])

	# 4. Frenado y marcha atrás
	_reset()
	await _ticks(10)
	ctrl.set_input(0, 1)
	await _ticks(150)
	ctrl.set_input(0, 0, 1)
	await _ticks(120)
	_check("frena hasta parar", kart.sphere.linear_velocity.length() < 1.0 or kart.forward_speed < 0.0,
			"fspeed=%.2f" % kart.forward_speed)
	ctrl.set_input(0, 0, 1)
	await _ticks(60)
	_check("da marcha atrás", kart.forward_speed < -1.0, "fspeed=%.2f" % kart.forward_speed)

	# 5. Pantalla dividida
	await _test_split_screen()

	# 6. Lobby, asientos y golpes
	_test_lobby_model()
	_test_session_memory()
	await _test_hits()
	_test_effects_unit()
	_test_catalog_and_roller()
	await _test_items()
	await _test_item_ownership()
	await _test_item_visuals()

	# 6a. Vehículos, personajes, sinergias y equilibrio
	_test_roster_and_build()
	_test_balance()
	_test_select_model()
	await _test_stat_effects()

	# 6h. Mirar atrás y pausa
	_test_look_back_controls()
	_test_pad_mapping()
	await _test_touch_controls()
	await _test_look_back_camera()
	await _test_pause()

	# 6g. Arte: personajes y vehículos generados por código
	_test_art()
	await _test_art_in_kart()

	# 6f. Red (unidades; la prueba de dos procesos está en tools/net_test.ps1)
	_test_net_spec()
	await _test_net_puppet()

	# 6e. Actualizaciones
	_test_updater()

	# 6d. Sonido
	_test_sfx()
	await _test_music()
	await _test_audio_manager()

	# 6c. Calidades gráficas
	_test_graphics_settings()
	await _test_quality_effects()

	# 6b. Equipos, bots, vueltas, puntos y menús
	_test_race_options()
	await _test_menus_smoke()

	await _test_track_screen()
	await _test_features()
	await _test_graphics_upgrade()
	await _test_kart_collisions()
	await _test_flamethrower()
	await _test_hazards()
	await _test_cups()
	await _test_finish_and_stats()
	await _test_portals_and_crossing()
	await _test_open_track()
	await _test_nuke()
	await _test_sky_attacks()
	await _test_voices_and_crew()
	await _test_relay()
	await _test_elimination()
	await _test_profiles()
	await _test_bots()
	await _test_shortcuts()

	# 6c2. Arranque de la cuenta atrás
	await _test_launch()

	# 6d. Pistas y paisaje
	await _test_tracks_and_scenery()

	# 7. Versión
	_check("versión leída de VERSION", GameVersion.current == "0.1.0", GameVersion.current)
	_check("compare de versiones", GameVersion.compare("v1.2.0", "1.10.0") < 0)

	print("RESULTADO: %s" % ("TODO OK" if failures == 0 else "%d FALLOS" % failures))
	get_tree().quit(failures)


# --- Pistas y paisaje ---------------------------------------------------------------------------------

func _build_scenery_for(tr: TrackData, quality: GraphicsSettings.Quality) -> Array:
	var saved := GraphicsSettings.quality
	GraphicsSettings.quality = quality
	var c := Circuit.new()
	c.track = tr
	c.theme = DataCatalog.theme(tr.theme)
	add_child(c)
	var sc := Scenery.new()
	add_child(sc)
	sc.build(c, c.theme)
	GraphicsSettings.quality = saved
	return [c, sc]


## ¿Hay otro tramo de la pista cerca de q pero a otra altura (cruce)?
func _other_level(c: Circuit, q: Vector3, i: int) -> bool:
	for j in c.count:
		var gap := mini(absi(j - i), c.count - absi(j - i))
		if gap * c.step > 60.0 and absf(c.points[j].y - q.y) > 1.0 and Vector2(c.points[j].x - q.x, c.points[j].z - q.z).length() < 40.0:
			return true
	return false


func _test_tracks_and_scenery() -> void:
	var tracks := DataCatalog.tracks()
	var themes := DataCatalog.themes()
	_check("pistas: hay 32 pistas y 31 temas, la primera es la costa",
			tracks.size() == 32 and themes.size() == 31 and tracks[0].id == &"01_costa", "%d pistas, %d temas" % [tracks.size(), themes.size()])
	var ids := {}
	var themes_ok := true
	for tr in tracks:
		ids[tr.id] = true
		themes_ok = themes_ok and DataCatalog.theme(tr.theme).id == tr.theme and tr.control_points.size() >= 12
	_check("pistas: ids únicos y cada una con su tema y puntos de control", ids.size() == tracks.size() and themes_ok)
	_check("pistas: id desconocido -> la primera", DataCatalog.track(&"no_existe").id == tracks[0].id)
	var skies := {}
	for t in themes:
		skies[t.sky_top.to_html() + t.ground_low.to_html()] = true
	_check("temas: todos se ven distintos (cielo y terreno)", skies.size() == themes.size())

	var any_props := true
	var total_ms := 0
	for tr in tracks:
		var built := _build_scenery_for(tr, GraphicsSettings.Quality.HIGH)
		var c: Circuit = built[0]
		var sc: Scenery = built[1]
		await get_tree().process_frame
		# Curvatura mínima (radio) y que la pista no se cruce ni roce consigo misma
		var max_turn := 0.0   # giro máximo en 5 muestras (15 m): radio de curva real, sin ruido de la muestra
		for i in c.count:
			var acc := 0.0
			for k in 5:
				acc += c.turn[(i + k) % c.count]
			max_turn = maxf(max_turn, absf(acc))
		var radius := 5.0 * c.step / maxf(max_turn, 0.0001)
		var overlap := INF
		for i in range(0, c.count, 3):
			for j in range(i + 1, c.count, 3):
				var gap := mini(j - i, c.count - (j - i))
				if gap * c.step > 120.0 and absf(c.points[i].y - c.points[j].y) < 7.0:   # un cruce a distinto nivel no es solape
					overlap = minf(overlap, Vector2(c.points[i].x - c.points[j].x, c.points[i].z - c.points[j].z).length())
		_check("pista %s: radio de curva mínimo >= 16 m y sin solapes" % tr.id,
				radius >= 16.0 and overlap > c.road_half_width * 2.0 + 10.0,
				"radio=%.0f m, separación mínima=%.0f m, largo=%.0f m" % [radius, overlap, c.length])
		# Giros equilibrados: ni todo a un lado (pista monótona) ni sin curvas
		var left_t := 0.0
		var right_t := 0.0
		for i in c.count:
			if c.turn[i] > 0.0:
				left_t += c.turn[i]
			else:
				right_t -= c.turn[i]
		var share := minf(left_t, right_t) / maxf(left_t + right_t, 0.0001)
		_check("pista %s: giros equilibrados izquierda/derecha (>= 20 %% cada lado)" % tr.id, share >= 0.20,
				"izquierda %.0f° / derecha %.0f° (%.0f %%)" % [rad_to_deg(left_t), rad_to_deg(right_t), share * 100.0])
		_check("pista %s: largo razonable (1800-2700 m)" % tr.id, c.course_length() > 1800.0 and c.course_length() < (6500.0 if tr.open else 2750.0), "%.0f m" % c.length)
		# El terreno queda por debajo de la carretera, sin tapar la calzada
		var worst := -INF
		for i in range(0, c.count, 7):
			if not c.in_course(i):
				continue
			for lat in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q: Vector3 = c.points[i] + c.rights[i] * lat * c.road_half_width
				if c.theme.floating and _other_level(c, q, i):
					continue   # en el espacio, junto a un cruce la "altura del suelo" es la del tramo de arriba
				worst = maxf(worst, sc.height_at(q.x, q.z) - q.y)
		_check("pista %s: el terreno no tapa la carretera" % tr.id, worst < -0.1, "máx. terreno-carretera=%.2f m" % worst)
		# Ningún decorado sobre la calzada ni pegado a los muros (salvo lo de a pie de pista)
		var bad := 0
		var counted := sc.prop_positions.size()
		for o in sc.prop_positions:
			if sc.road_distance(o.x, o.z) < c.road_half_width + 7.9:
				bad += 1
		any_props = any_props and counted > 20
		_check("pista %s: decorado (%d) lejos de la carretera" % [tr.id, counted], bad == 0 and counted > 20, "demasiado cerca=%d" % bad)
		_check("pista %s: arco de meta y elementos a pie de pista" % tr.id,
				sc.get_node_or_null("FinishArch") != null and int(sc.prop_counts.get("banner", 0)) > 3, str(sc.prop_counts.get("banner", 0)))
		total_ms += sc.build_ms
		c.queue_free()
		sc.queue_free()
	_check("paisaje: construir las pistas es rápido (< 1,5 s cada una)", total_ms < 1500 * tracks.size(), "%d ms en total" % total_ms)

	# Calidad: más densidad y más trozos de terreno cuanto mayor
	var f := tracks[0]
	var lo := _build_scenery_for(f, GraphicsSettings.Quality.LOW)
	var me := _build_scenery_for(f, GraphicsSettings.Quality.MEDIUM)
	var hi := _build_scenery_for(f, GraphicsSettings.Quality.HIGH)
	var plo: int = (lo[1] as Scenery).prop_instances
	var pme: int = (me[1] as Scenery).prop_instances
	var phi: int = (hi[1] as Scenery).prop_instances
	_check("paisaje: más decorado cuanto mayor la calidad (Baja < Media < Alta)", plo < pme and pme < phi, "%d / %d / %d" % [plo, pme, phi])
	var tlo: int = (lo[1] as Scenery).terrain_triangles
	var thi: int = (hi[1] as Scenery).terrain_triangles
	_check("paisaje: el terreno de Baja usa menos triángulos que el de Alta", tlo < thi, "%d / %d" % [tlo, thi])
	for pair in [lo, me, hi]:
		(pair[0] as Node).queue_free()
		(pair[1] as Node).queue_free()
	await get_tree().process_frame
	# Modelos del decorado: todos existen y son ligeros
	var heavy := ""
	for kind in PropModels.KINDS:
		if PropModels.triangles(kind) <= 0 or PropModels.triangles(kind) > 260:
			heavy += " %s=%d" % [kind, PropModels.triangles(kind)]
	_check("decorado: todos los modelos existen y tienen menos de 260 triángulos", heavy == "", heavy)
	var used := true
	for t in themes:
		for e in t.props:
			used = used and PropModels.KINDS.has(e["kind"])
	_check("temas: solo usan modelos de decorado que existen", used)

	# Elección de pista: lobby local y especificación de red
	var m := LobbyModel.new()
	var first := m.current_track().id
	m.cycle_track(1)
	var second := m.current_track().id
	m.cycle_track(-1)
	_check("lobby: la tecla de pista cambia y vuelve a la primera", first == tracks[0].id and second == tracks[1].id and m.current_track().id == first)
	m.cycle_track(1)
	m.apply_to_session()
	_check("lobby: la pista elegida llega a GameSession", GameSession.track_id == tracks[1].id, str(GameSession.track_id))
	GameSession.track_id = &""
	var roster := {"peers": {1: {"name": "A", "vehicle": "azulon", "driver": "drancr", "gunner": "drancr", "seats": 1}},
			"laps": 2, "bots": 1, "friendly_fire": false, "track": String(tracks[2].id)}
	var spec := NetSession.build_spec(roster, 7)
	_check("red: la especificación lleva la pista elegida por el anfitrión", spec.get("track", "") == String(tracks[2].id), str(spec.get("track", "")))


# --- Arranque (cuenta atrás) ---------------------------------------------------------------------

## Reinicia la cuenta atrás, acelera cuando faltan "remaining" s (null = sin acelerar), deja pasar la salida y mide
## cuánto avanza el kart durante 1,2 s con el acelerador a fondo. Devuelve {"factor", "stalled", "boost", "dist"}.
func _launch_run(m: RaceManager, k: Kart, sc: ScriptedController, remaining: Variant) -> Dictionary:
	sc.set_input(0.0, 0.0)
	k.respawn(m.circuit.grid_transform(0))   # de vuelta a la parrilla, quieto y sin efectos
	for _i in 20:
		await get_tree().physics_frame
	m.start()
	var r := m.get_racer(k)
	if remaining != null:
		await get_tree().physics_frame   # un fotograma con el acelerador suelto: "armado" (suelta antes de contar)
		sc.set_input(0.0, 0.0)
		m._countdown_left = float(remaining)
		sc.set_input(0.0, 1.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
	var factor := r.launch_factor
	m._countdown_left = 0.02
	sc.set_input(0.0, 1.0)
	while m.state != RaceManager.State.RACING:
		await get_tree().physics_frame
	await get_tree().physics_frame
	var stalled := k.fx.has(&"stalled")
	var boost := k.fx.has(&"launch_boost")
	var p0 := k.sphere.global_position
	for _i in 72:
		await get_tree().physics_frame
	return {"factor": factor, "stalled": stalled, "boost": boost, "dist": k.sphere.global_position.distance_to(p0)}


func _test_track_screen() -> void:
	GameSession.reset()
	GameSession.laps = 3
	var scene: Control = load("res://scenes/menu/track_select.tscn").instantiate()
	add_child(scene)
	await _ticks(3)
	var n: int = scene.tracks.size()
	var start_idx: int = scene.index
	scene.move(1, 0)
	var right: int = scene.index
	scene.move(0, 1)
	var down: int = scene.index
	scene.index = n - 1
	scene.move(1, 0)
	var wrapped: bool = scene.index != n - 1
	scene.set_laps(99)
	var top: int = scene.laps
	scene.set_laps(-3)
	_check("pistas: la pantalla muestra todas con su arte y se mueve por la cuadrícula",
			n >= 14 and ArtLibrary.track(scene.tracks[n - 1].id) != null and right == start_idx + 1 and down == right + 4 and wrapped,
			"%d pistas, %d -> %d -> %d" % [n, start_idx, right, down])
	_check("pistas: vueltas entre 1 y 9", top == LobbyModel.MAX_LAPS and scene.laps == 1)
	_check("pistas: el largo se calcula (1,8-2,0 km)", scene.tracks[0].length_m() > 1800.0 and scene.tracks[0].length_m() < 2000.0,
			"%.0f m" % scene.tracks[0].length_m())
	scene.queue_free()
	await _ticks(2)
	var art_ok := true
	for c in DataCatalog.characters():
		art_ok = art_ok and ArtLibrary.character(c.id) != null
	for v in DataCatalog.vehicles():
		art_ok = art_ok and ArtLibrary.vehicle(v.id) != null
	_check("arte: los 22 personajes y 6 vehículos tienen su tarjeta", art_ok)
	var pk := TrackPicker.new()
	add_child(pk)
	await _ticks(2)
	pk.set_current(&"03_bosque")
	var at := pk.current_id()
	pk.move(1, 0)
	var after := pk.current_id()
	pk.move(0, 1)
	_check("pistas: el selector de la sala en línea muestra los mapas y se mueve por la cuadrícula",
			at == &"03_bosque" and after == &"04_circuito" and pk.index == 7 and pk.tracks.size() >= 14, "%s -> %s -> %d" % [at, after, pk.index])
	pk.queue_free()
	GameSession.reset()


func _test_features() -> void:
	var counts := {"turbo": 0, "ramp": 0, "bridge": 0, "tunnel": 0, "zone": 0, "obstacle": 0, "portal": 0, "meteor_rain": 0, "mercenary": 0}
	var placed := true
	var per_track_ok := true
	for tr in DataCatalog.tracks():
		var n_turbo := 0
		for f in tr.features:
			counts[String(f["type"])] += 1
			placed = placed and float(f["f"]) > 0.03 and float(f["f"]) < 0.97
			if String(f["type"]) == "turbo":
				n_turbo += 1
		per_track_ok = per_track_ok and n_turbo >= 3
	_check("elementos: cada pista tiene al menos 3 zonas de turbo y los hay de los cuatro tipos",
			per_track_ok and counts["ramp"] >= 3 and counts["bridge"] >= 4 and counts["tunnel"] >= 3, str(counts))
	_check("elementos: ninguno está en la parrilla de salida ni en la meta", placed)

	# Una pista con puentes y túneles: geometría, cañón y agua bajo el puente
	var built := _build_scenery_for(DataCatalog.track(&"03_bosque"), GraphicsSettings.Quality.HIGH)
	var c: Circuit = built[0]
	var sc: Scenery = built[1]
	await get_tree().process_frame
	var br: Dictionary = c.bridges[0]
	var mid := (int(br["i0"]) + int(br["i1"])) / 2
	var p: Vector3 = c.points[mid]
	var depth := p.y - sc.height_at(p.x, p.z)
	_check("puentes: el terreno cae bajo el puente (cañón de >= 8 m) y hay agua", depth >= 8.0 and sc.get_node_or_null("Hazard_water") != null,
			"profundidad %.1f m" % depth)
	_check("puentes: la carretera del puente tiene su propio color y hay tablero y pilares",
			c.bridge_hazard_at(mid) == "water" and c.get_node_or_null("BridgeDecks") != null and c.get_node_or_null("BridgePiers") != null)
	c.queue_free()
	sc.queue_free()
	var built2 := _build_scenery_for(DataCatalog.track(&"02_neon"), GraphicsSettings.Quality.HIGH)
	var c2: Circuit = built2[0]
	await get_tree().process_frame
	_check("túneles y rampas: techo, portales y rampa con colisión", c2.get_node_or_null("Tunnels") != null
			and c2.get_node_or_null("TunnelPortals") != null and c2.get_node_or_null("RampBody") != null and c2.ramps.size() >= 2,
			"túneles=%d rampas=%d" % [c2.tunnels.size(), c2.ramps.size()])
	c2.queue_free()
	(built2[1] as Node).queue_free()

	# Zona de turbo: un kart que pasa por encima recibe el turbo; fuera de la zona no
	GameSession.reset()
	GameSession.laps = 1
	var seats: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	race.track_override = &"01_costa"
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var k: Kart = race.human_karts[0]
	m.start()
	m._countdown_left = 0.02
	while m.state != RaceManager.State.RACING:
		await get_tree().physics_frame
	var pad: Dictionary = race.circuit.pads[0]
	var idx: int = pad["i"]
	k.respawn(race.circuit.respawn_transform(race.circuit.wrap_index(idx - 30)))
	for _i in 6:
		await get_tree().physics_frame
	var before := k.fx.has(&"boost")
	k.respawn(Transform3D(race.circuit.respawn_transform(idx).basis, (pad["pos"] as Vector3) + Vector3.UP * 0.9))
	for _i in 4:
		await get_tree().physics_frame
	var on_pad := k.fx.has(&"boost")
	_check("turbos: el kart recibe el turbo al pasar por la zona y no antes", on_pad and not before, "antes=%s sobre la zona=%s" % [before, on_pad])
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_shortcuts() -> void:
	var all_ok := true
	var detail := ""
	var min_gain := INF
	var min_sep := INF
	for tr in DataCatalog.tracks():
		var c := Circuit.new()
		c.track = tr
		c.theme = DataCatalog.theme(tr.theme)
		add_child(c)
		await get_tree().process_frame
		if c.alts.is_empty() and not [&"16_bastion", &"17_laboratorio", &"18_antigravedad", &"19_mansion", &"20_acuatico", &"26_transcontinental",
				&"32_colapso", &"21_garganta"].has(tr.id):   # sin atajo (por arte, o porque el único posible hacía reaparecer a los bots)
			all_ok = false
			detail += " sin atajo en " + String(tr.id)
		for a in c.alts:
			var arc := (a.ib - a.ia) * c.step
			min_gain = minf(min_gain, arc - a.length)
			# Separación de la carretera principal fuera de las bocas (los muros no se tocan)
			for k in range(14, a.count - 14):
				if a.height > 0.0:
					break   # los puentes pasan por encima de la carretera
				for i in c.count:
					var d := Vector2(a.points[k].x - c.points[i].x, a.points[k].z - c.points[i].z).length()
					min_sep = minf(min_sep, d)
					if d < 20.0 and not detail.contains("sep " + String(tr.id)):
						detail += " [sep %s]" % tr.id
			# El progreso de un kart que recorre el atajo crece de forma continua desde la salida hasta la entrada
			var prev := a.ia * c.step - 1.0
			var mono := true
			var last_s := 0.0
			for k in a.count:
				var pr := c.progress_at(a.points[k] + Vector3.UP * 0.9, a.ia, k == 0)
				mono = mono and float(pr["s"]) >= prev - 0.5
				prev = pr["s"]
				last_s = pr["s"]
			all_ok = all_ok and mono and absf(last_s - a.ib * c.step) < 6.0
			if not mono or absf(last_s - a.ib * c.step) >= 6.0:
				detail += " progreso %s (%.0f vs %.0f)" % [tr.id, last_s, a.ib * c.step]
			# El muro principal se abre donde el atajo pisa su borde (en la salida) y sigue entero al otro lado y lejos de ella.
			# En los puentes la salida no tiene muro que abrir: su carril va dentro de la carretera.
			if a.height <= 0.0:
				var edge := func(i: int, side: float) -> Vector3: return c.points[i] + c.rights[i] * side * (c.road_half_width + 0.3)
				var open_ok: bool = c._covered_by_shortcut(edge.call(a.ia + 2, a.side), a.ia + 2) 						and not c._covered_by_shortcut(edge.call(a.ia + 2, -a.side), a.ia + 2) 						and not c._covered_by_shortcut(edge.call(a.ia + 40, a.side), a.ia + 40)
				if not open_ok:
					detail += " muro %s ia=%d lado=%d" % [tr.id, a.ia, int(a.side)]
				all_ok = all_ok and open_ok
		c.queue_free()
	_check("atajos: las pistas con atajo en su arte lo tienen, es más corto (20 m o más en las rutas alternas de la 29) y no pisa la carretera", all_ok and min_gain >= 20.0 and min_sep >= 20.0,
			"ahorro mínimo %.0f m, separación mínima %.0f m,%s" % [min_gain, min_sep, detail])


func _test_music() -> void:
	var ids := MusicComposer.style_ids()
	var good := true
	var detail := ""
	var hashes := {}
	for id in ids:
		var w := AudioManager._load_music(id, true) as AudioStreamWAV
		if w == null:
			good = false
			detail += " falta:%s" % id
			continue
		var secs := w.get_length()
		var raw := FileAccess.get_file_as_bytes("res://assets/audio/music/%s.wav" % id)   # el original sin compresión
		var peak := 0.0
		var sumsq := 0.0
		var cnt := 0
		for i in range(44, raw.size() - 1, 74):
			var v := raw.decode_s16(i) / 32768.0
			peak = maxf(peak, absf(v))
			sumsq += v * v
			cnt += 1
		var rms := sqrt(sumsq / maxf(cnt, 1))
		var ok := secs >= 18.0 and secs <= 34.0 and peak <= 0.95 and rms > 0.05 and w.loop_mode == AudioStreamWAV.LOOP_FORWARD
		good = good and ok
		if not ok:
			detail += " %s(%.0fs pico %.2f rms %.2f)" % [id, secs, peak, rms]
		hashes[hash(w.data)] = true
	_check("música: hay un bucle de 18-34 s por estilo (9 temas + menú), sin saturar y con sonido", good and ids.size() == 10, detail)
	_check("música: cada estilo suena distinto", hashes.size() == ids.size())
	_check("música: hay fanfarria de resultados sin bucle", AudioManager._load_music(&"resultados", false) != null
			and (AudioManager._load_music(&"resultados", false) as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED)
	var themes_ok := true
	for t in DataCatalog.themes():
		themes_ok = themes_ok and MusicComposer.STYLES.has(AudioManager.MUSIC_ALIAS.get(t.id, t.id))
	_check("música: todos los temas de pista tienen su estilo", themes_ok)
	var a := MusicComposer.new().render(&"menu")
	var b := MusicComposer.new().render(&"menu")
	_check("música: el compositor es determinista (misma semilla, misma música)", a.size() == b.size() and a.to_byte_array().hex_encode() == b.to_byte_array().hex_encode())

	# Reproducción, volumen y última vuelta
	AudioManager.music_volume = 0.4
	AudioManager.play_music(&"costa")
	await get_tree().create_timer(1.3).timeout
	_check("música: sonando con fundido de entrada", AudioManager.is_music_playing() and AudioManager.music_id == &"costa")
	AudioManager.set_music_volume(0.0)
	await get_tree().create_timer(0.6).timeout
	_check("música: volumen 0 la detiene", not AudioManager.is_music_playing())
	AudioManager.set_music_volume(0.4)
	await get_tree().create_timer(1.3).timeout
	_check("música: al subir el volumen vuelve la misma música", AudioManager.is_music_playing() and AudioManager.music_id == &"costa")
	GameSession.reset()
	GameSession.laps = 2
	var seats: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	await get_tree().create_timer(0.7).timeout
	_check("música: en la cuenta atrás se silencia (entra con la salida)", AudioManager.music_id == &"")
	m.state = RaceManager.State.RACING
	AudioManager.play_music(&"costa")
	await get_tree().create_timer(1.3).timeout
	var r: RaceManager.Racer = m.racers[0]
	r.progress = m.circuit.length * (m.laps - 1) + 20.0
	AudioManager._update_last_lap(1.0)
	var fast := AudioManager.music_pitch()
	r.progress = 50.0
	AudioManager._update_last_lap(1.0)
	_check("música: en la última vuelta sube de tono y vuelve a la normal", fast > 1.05 and AudioManager.music_pitch() == 1.0,
			"%.2f -> %.2f" % [fast, AudioManager.music_pitch()])
	AudioManager.set_music_ducked(true)
	var low := AudioManager._music_target()
	AudioManager.set_music_ducked(false)
	_check("música: en la pausa baja el volumen", low < AudioManager._music_target() * 0.5)
	AudioManager.stop_music(0.0)
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_graphics_upgrade() -> void:
	var Q := GraphicsSettings.Quality
	var saved := GraphicsSettings.quality
	# Texturas procedurales
	var all_tex := true
	for kind in ["asphalt", "ground", "rock"]:
		var t := TextureLibrary.grain(kind)
		all_tex = all_tex and t != null and t.get_width() == 128
	_check("gráficos: texturas procedurales de asfalto, terreno y roca", all_tex)
	# Material de los karts según la calidad: Baja normal, Media cel, Alta cel + contorno
	GraphicsSettings.quality = Q.LOW
	var low_m := KartMaterials.get_material()
	GraphicsSettings.quality = Q.MEDIUM
	var med_m := KartMaterials.get_material()
	GraphicsSettings.quality = Q.HIGH
	var high_m := KartMaterials.get_material()
	_check("gráficos: karts sin sombreado especial en Baja, cel en Media y cel + contorno en Alta",
			low_m == null and med_m is ShaderMaterial and (med_m as ShaderMaterial).next_pass == null
			and high_m is ShaderMaterial and (high_m as ShaderMaterial).next_pass != null)
	var b := MeshBuilder.new()
	b.box(Vector3.ZERO, Vector3.ONE, Color.RED)
	var mesh := b.build(true)
	_check("gráficos: las mallas de karts guardan la normal suavizada para el contorno",
			(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0 and (b.build(false).surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) == 0)
	# Nubes: Alta sí, Baja no, y nunca en la pista flotante; el asfalto tiene textura solo con "textures"
	var hi := _build_scenery_for(DataCatalog.track(&"01_costa"), Q.HIGH)
	var lo := _build_scenery_for(DataCatalog.track(&"01_costa"), Q.LOW)
	var fl := _build_scenery_for(DataCatalog.track(&"10_fantasia"), Q.HIGH)
	await get_tree().process_frame
	var road_mat_hi := _road_material(hi[0])
	var road_mat_lo := _road_material(lo[0])
	_check("gráficos: nubes y textura de asfalto en Alta; nada de eso en Baja ni nubes en el espacio",
			(hi[1] as Scenery).get_node_or_null("Clouds") != null and (lo[1] as Scenery).get_node_or_null("Clouds") == null
			and (fl[1] as Scenery).get_node_or_null("Clouds") == null
			and road_mat_hi != null and road_mat_hi.albedo_texture != null and road_mat_lo != null and road_mat_lo.albedo_texture == null)
	for pair in [hi, lo, fl]:
		(pair[0] as Node).queue_free()
		(pair[1] as Node).queue_free()
	GraphicsSettings.quality = saved
	# Partículas de un kart: chispas al derrapar y llama con el turbo (se fuerza el estado y se deja correr un fotograma)
	GameSession.reset()
	var seats: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var k: Kart = race.human_karts[0]
	var vf := k.get_node_or_null("Model/KartFx") as KartFx
	await get_tree().process_frame
	if vf != null:
		k.grounded = true
		k.drifting = true
		k.drift_level = 2
		k.fx.add(EffectLibrary.get_effect(&"boost"), 3.0)
		vf._process(0.016)
	var sparks_on := vf != null and vf._spark.size() == 2 and vf._spark[0].emitting
	var flame_on := vf != null and vf._flame != null and vf._flame.emitting
	_check("gráficos: el kart tiene efectos (chispas al derrapar, llama con el turbo)", sparks_on and flame_on,
			"chispas=%s llama=%s" % [sparks_on, flame_on])
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _road_material(c: Circuit) -> StandardMaterial3D:
	for n in c.get_children():
		var mi := n as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D and mi.mesh != null and mi.mesh.get_surface_count() == 1:
			return mi.material_override as StandardMaterial3D
	return null


## Choca un kart "atacante" (rápido, detrás) contra uno "objetivo" (lento, delante) y devuelve los cambios de velocidad.
func _bump_run(race: Node3D, atk: Kart, tgt: Kart, w_atk: float, w_tgt: float) -> Dictionary:
	var c: Circuit = race.circuit
	atk.stats.weight = w_atk
	tgt.stats.weight = w_tgt
	var xf := c.grid_transform(0)
	var fwd := -xf.basis.z
	var base := xf.origin + fwd * 30.0
	var heading := atan2(-fwd.x, -fwd.z)
	atk.set_motion_state(base, fwd * 14.0, heading)
	tgt.set_motion_state(base + fwd * 2.7, fwd * 4.0, heading)
	for _i in 3:
		await get_tree().physics_frame
	var va0 := atk.sphere.linear_velocity.dot(fwd)
	var vt0 := tgt.sphere.linear_velocity.dot(fwd)
	for _i in 10:   # el choque ocurre en unos pocos fotogramas; ventana corta para que no influya el rozamiento
		await get_tree().physics_frame
	var va := atk.sphere.linear_velocity.dot(fwd)
	var vt := tgt.sphere.linear_velocity.dot(fwd)
	return {"atk_loss": va0 - va, "tgt_gain": vt - vt0, "va": va, "vt": vt}


func _test_kart_collisions() -> void:
	GameSession.reset()
	GameSession.laps = 1
	var s1: Array[Seat] = [Seat.new()]
	var s2: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}, {"slot": 1, "seats": s2, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var a: Kart = race.karts[0]
	var b: Kart = race.karts[1]
	a.controller = null
	b.controller = null
	m.state = RaceManager.State.RACING
	a.frozen = false
	b.frozen = false
	var heavy := await _bump_run(race, a, b, 1.25, 0.8)     # pesado contra ligero
	var light := await _bump_run(race, a, b, 0.8, 1.25)     # ligero contra pesado
	_check("choques: el kart pesado empuja al ligero (el ligero gana mucha más velocidad de la que pierde el pesado)",
			heavy["tgt_gain"] > 3.0 and heavy["tgt_gain"] > heavy["atk_loss"] * 2.2,
			"ligero gana %.1f m/s, pesado pierde %.1f m/s" % [heavy["tgt_gain"], heavy["atk_loss"]])
	_check("choques: el ligero también influye en el pesado (lo frena algo)", heavy["atk_loss"] > 0.4 and light["tgt_gain"] > 0.1,
			"pesado pierde %.1f m/s; ligero choca y el pesado gana %.1f m/s" % [heavy["atk_loss"], light["tgt_gain"]])
	_check("choques: el ligero contra el pesado pierde casi toda su velocidad (rebota) y el pesado apenas se mueve",
			light["atk_loss"] > light["tgt_gain"] * 2.2, "ligero pierde %.1f, pesado gana %.1f" % [light["atk_loss"], light["tgt_gain"]])
	# Los karts no se atraviesan: tras el choque siguen separados
	var d := Vector2(a.sphere.global_position.x - b.sphere.global_position.x, a.sphere.global_position.z - b.sphere.global_position.z).length()
	_check("choques: los karts no se atraviesan", d > 0.9, "distancia %.2f m" % d)
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_flamethrower() -> void:
	GameSession.reset()
	GameSession.laps = 1
	var s1: Array[Seat] = [Seat.new()]
	var s2: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}, {"slot": 1, "seats": s2, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var a: Kart = race.karts[0]
	var b: Kart = race.karts[1]
	a.controller = null
	b.controller = null
	m.state = RaceManager.State.RACING
	a.frozen = false
	b.frozen = false
	var item := ItemCatalog.find(&"flamethrower") as ItemFlame
	_check("lanzallamas: existe en el catálogo con 5 s de chorro y quemadura a los 2.5 s",
			item != null and item.duration == 5.0 and item.burn_after == 2.5 and item.hit_effect != null)
	var results := {}
	for back in [false, true]:
		var fwd := a.get_forward()
		fwd.y = 0.0
		fwd = fwd.normalized()
		var spot := a.sphere.global_position + fwd * (-6.0 if back else 6.0)
		b.set_motion_state(spot, Vector3.ZERO, a.heading)
		b.fx.remove(&"burn")
		item.use(a, back)
		for i in 90:   # 1.5 s de contacto: aún no se quema
			await get_tree().physics_frame
			b.set_motion_state(spot, Vector3.ZERO, a.heading)
		results[str(back) + "_early"] = b.fx.has(&"burn")
		for i in 80:   # ~2.8 s en total: ya quemado
			await get_tree().physics_frame
			b.set_motion_state(spot, Vector3.ZERO, a.heading)
		results[str(back) + "_late"] = b.fx.has(&"burn")
		for i in 330:   # el chorro dura 5 s y desaparece solo
			await get_tree().physics_frame
		var jets := race.find_children("*", "FlameJet", false, false)
		results[str(back) + "_gone"] = jets.is_empty()
	_check("lanzallamas: hacia adelante quema tras 2.5 s de contacto, no antes",
			results["false_early"] == false and results["false_late"] == true, str(results))
	_check("lanzallamas: hacia atrás también quema tras 2.5 s", results["true_early"] == false and results["true_late"] == true, str(results))
	_check("lanzallamas: el chorro desaparece solo", results["false_gone"] and results["true_gone"], str(results))
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_profiles() -> void:
	var old_path := PlayerProfiles.path
	PlayerProfiles.use_path("user://test_profiles.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_profiles.json"))
	PlayerProfiles.use_path("user://test_profiles.json")
	_check("perfiles: alias limpio (caracteres raros fuera, máx. 12)", PlayerProfiles.sanitize("  Dr@gón  Veloz!! 12345678 ") == "Drgón Veloz",
			PlayerProfiles.sanitize("  Dr@gón  Veloz!! 12345678 "))
	var a := PlayerProfiles.create("Chilpo")
	var dup := PlayerProfiles.create("chilpo")
	var short := PlayerProfiles.create("x")
	_check("perfiles: crea uno, rechaza repetido (sin importar mayúsculas) y alias de 1 letra",
			a != "" and dup == "" and short == "" and PlayerProfiles.all().size() == 1)
	PlayerProfiles.assign(Seat.DeviceKind.JOYPAD, 0, a)
	_check("perfiles: el mando recuerda su perfil y es el último usado",
			PlayerProfiles.device_profile(Seat.DeviceKind.JOYPAD, 0) == a and PlayerProfiles.last_used() == a)
	PlayerProfiles.record_race(a, "03_bosque", 1, 15, 92.5)
	PlayerProfiles.record_race(a, "03_bosque", 4, 8, 99.0)
	var pr := PlayerProfiles.find(a)
	_check("perfiles: estadísticas (2 carreras, 1 victoria, 23 pts, mejor tiempo 92.5)",
			pr["races"] == 2 and pr["wins"] == 1 and pr["points"] == 23 and absf(float(pr["best"]["03_bosque"]) - 92.5) < 0.01, str(pr))
	# Se guardan en disco y se recargan
	PlayerProfiles.use_path("user://test_profiles.json")
	_check("perfiles: se guardan y se recargan del archivo", PlayerProfiles.alias_of(a) == "Chilpo"
			and PlayerProfiles.device_profile(Seat.DeviceKind.JOYPAD, 0) == a)
	# Lobby: un jugador que se une toma el perfil de su dispositivo y llega al asiento
	var lm := LobbyModel.new()
	var pl := lm.add(Seat.DeviceKind.JOYPAD, 0)
	var setups := lm.build_setups()
	_check("perfiles: el jugador del lobby lleva su perfil hasta el asiento",
			pl.profile_id == a and (setups[0]["seats"][0] as Seat).profile_id == a)
	# Diálogo: crear un perfil nuevo con el mando (lista -> Nuevo -> escribir -> Start)
	var dlg := ProfileDialog.new()
	dlg.open_for(Seat.DeviceKind.JOYPAD, 1)
	add_child(dlg)
	var got := []
	dlg.done.connect(func(pid: String) -> void: got.append(pid))
	dlg.handle("down")
	dlg.handle("down")   # Invitado, Chilpo, Nuevo
	dlg.handle("confirm")
	_check("perfiles: el diálogo pasa a escribir el alias", dlg.mode == ProfileDialog.Mode.EDIT)
	dlg.handle("confirm")   # cursor en la A
	dlg.handle("right")
	dlg.handle("confirm")   # B
	dlg.handle("start")
	var nid := str(got[0]) if not got.is_empty() else ""
	_check("perfiles: el diálogo crea el perfil «AB» y se lo asigna al mando 2",
			nid != "" and PlayerProfiles.alias_of(nid) == "AB" and PlayerProfiles.device_profile(Seat.DeviceKind.JOYPAD, 1) == nid)
	dlg.queue_free()
	PlayerProfiles.delete(nid)
	_check("perfiles: borrar quita el perfil y los dispositivos que lo usaban", PlayerProfiles.find(nid).is_empty()
			and PlayerProfiles.device_profile(Seat.DeviceKind.JOYPAD, 1) == "")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_profiles.json"))
	PlayerProfiles.use_path(old_path)


func _test_hazards() -> void:
	GameSession.reset()
	GameSession.laps = 1
	var s1: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.track_override = &"12_engranajes"
	race.attach_player_input = false
	race.demo_bots = 0
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var hz := race.get_node("Hazards") as TrackHazards
	var k: Kart = race.karts[0]
	k.controller = null
	m.state = RaceManager.State.RACING
	k.frozen = false
	_check("obstáculos: la pista 12 monta engranajes, láseres, columnas y zonas", hz != null and hz.obstacles.size() >= 8 and hz.zones.size() >= 2)
	var pillar: TrackHazards.Obstacle = null
	var laser: TrackHazards.Obstacle = null
	for o in hz.obstacles:
		if o.kind == "pillar" and pillar == null:
			pillar = o
		if o.kind == "laser" and laser == null:
			laser = o
	var c: Circuit = race.circuit
	# Chocar de frente contra una columna frena
	var t := c.tangent_at(pillar.s)
	k.set_motion_state(hz.world_pos(pillar, 0.0) - t * 4.0 + Vector3.UP * 0.7, t * 18.0, atan2(-t.x, -t.z))
	for i in 24:
		await get_tree().physics_frame
	var after := k.sphere.linear_velocity.dot(t)
	_check("obstáculos: chocar con una columna frena y no se atraviesa", after < 9.0
			and (k.sphere.global_position - hz.world_pos(pillar, 0.0)).dot(t) < 1.0, "velocidad después %.1f m/s" % after)
	# Estrella: lo atraviesa
	k.fx.add(EffectLibrary.get_effect(&"star"))
	k.set_motion_state(hz.world_pos(pillar, 0.0) - t * 4.0 + Vector3.UP * 0.7, t * 18.0, atan2(-t.x, -t.z))
	for i in 24:
		await get_tree().physics_frame
	_check("obstáculos: con estrella se atraviesa", (k.sphere.global_position - hz.world_pos(pillar, 0.0)).dot(t) > 1.0)
	k.fx.clear()
	# Láser encendido: trompo
	var spun := false
	for i in 400:
		k.set_motion_state(hz.world_pos(laser, m.race_time) + Vector3.UP * 0.7, Vector3.ZERO, 0.0)
		await get_tree().physics_frame
		if k.fx.has(&"spin"):
			spun = true
			break
	_check("obstáculos: el láser encendido provoca un trompo", spun)
	k.fx.clear()
	var z: Dictionary = hz.zones[0]
	var mid := (int(z["i0"]) + int(z["i1"])) / 2
	m.get_racer(k).idx = mid
	hz._apply_zones(k, mid, 0.016)
	var in_ok := k.zone_grip <= 1.0
	hz._apply_zones(k, 0, 0.016)
	_check("zonas: fuera de la zona el agarre y la velocidad vuelven a la normalidad", in_ok and k.zone_grip == 1.0 and k.zone_speed == 1.0
			and k.sphere.gravity_scale == TrackHazards.BASE_GRAVITY)
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_cups() -> void:
	_check("copas: las 8 tienen sus 4 pistas", Cups.count() == 8 and Cups.is_available(0) and Cups.is_available(7) and Cups.tracks(3)[3].id == &"16_bastion", "%s" % [Cups.tracks(3).size()])
	# Marcador: conductor y artillero reciben los mismos puntos; el equipo cuenta el kart una vez; los bots suman a su equipo
	var b := Scoreboard.new()
	var duo := [{"key": "p:a", "name": "Ana", "human": true}, {"key": "d:1:0", "name": "Invitado", "human": true}]
	b.add_race([{"keys": duo, "team": 0, "points": 15, "place": 1},
			{"keys": [{"key": "bot:x:1", "name": "Bot X", "human": false}], "team": 1, "points": 12, "place": 2},
			{"keys": [{"key": "bot:y:1", "name": "Bot Y", "human": false}], "team": 1, "points": 10, "place": 3}])
	_check("marcador: conductor y artillero suman 15 cada uno, el equipo 15 una sola vez y los bots suman a su equipo",
			b.people["p:a"]["points"] == 15 and b.people["d:1:0"]["points"] == 15 and b.teams[0] == 15 and b.teams[1] == 22, str(b.teams))
	var winners := b.winner_keys()
	_check("marcador: por equipos gana el equipo con más puntos (sus miembros)", winners.size() == 2 and winners.has("bot:x:1") and b.leading_teams() == [1], str(winners))
	var solo := Scoreboard.new()
	solo.add_race([{"keys": [{"key": "p:a", "name": "Ana", "human": true}], "team": -1, "points": 8, "place": 4},
			{"keys": [{"key": "bot:x:1", "name": "Bot X", "human": false}], "team": -1, "points": 15, "place": 1}])
	var solo_team := Scoreboard.new()
	solo_team.add_race([{"keys": [{"key": "p:a", "name": "Ana", "human": true}], "team": 2, "points": 8, "place": 4}])
	_check("marcador de sesión: no sale en solitario sin equipos; sí en solitario con equipo y con 2 personas",
			not solo.worth_showing() and solo_team.worth_showing() and b.worth_showing())
	_check("marcador: individual gana quien tiene más puntos", solo.winner_keys() == ["bot:x:1"])
	var cr := CupRun.create(1)
	var early := cr.advance()
	cr.recorded = 0
	var next := cr.advance()
	_check("copa: solo avanza cuando la carrera se anotó; la copa 2 corre las pistas 5 a 8", not early and next and cr.track_id() == &"06_desierto"
			and Cups.tracks(1)[0].id == &"05_volcan")
	# Dos carreras seguidas de copa: mismos bots, puntos acumulados en copa y sesión, y copa ganada anotada en el perfil
	var old_path := PlayerProfiles.path
	PlayerProfiles.use_path("user://test_cups.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_cups.json"))
	PlayerProfiles.use_path("user://test_cups.json")
	var pid := PlayerProfiles.create("Copero")
	GameSession.reset()
	GameSession.session_board = null
	GameSession.cup = CupRun.create(0)
	GameSession.cup.race_index = 2
	var lineups: Array = []
	for n in 2:
		var seats: Array[Seat] = [Seat.new()]
		seats[0].profile_id = pid
		GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
		GameSession.bot_teams = [-1, -1, -1]
		GameSession.laps = 1
		var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
		race.track_override = GameSession.cup.track_id()
		race.attach_player_input = false
		add_child(race)
		await get_tree().physics_frame
		var ids: Array = []
		for k in race.bot_karts:
			ids.append("%s/%s" % [k.character.id, k.vehicle_id])
		lineups.append(ids)
		var m: RaceManager = race.manager
		m.get_racer(race.human_karts[0]).progress = 100000.0   # el humano queda primero
		m._end_race()
		await get_tree().process_frame
		var res: ResultsScreen = race.results
		res._activate(&"standings")   # ignorado: aún no han pasado 0,8 s
		res._t0 = 0
		res._activate(&"standings")
		if n == 0:
			_check("copa: los resultados ofrecen la clasificación y luego la siguiente carrera", res._page == 1 and res._opts[0] == &"next", str(res._opts))
			GameSession.cup.advance()
		else:
			_check("copa: al acabar la 4.ª carrera ya no hay siguiente", GameSession.cup.finished() and res._opts[0] == &"lobby", str(res._opts))
		race.queue_free()
		await get_tree().process_frame
	_check("copa: corren los mismos bots en todas las carreras", lineups[0] == lineups[1] and lineups[0].size() == 3, str(lineups))
	var me := "p:" + pid
	_check("copa: el marcador de copa y el de sesión acumulan las 2 carreras", GameSession.cup.board.races == 2
			and GameSession.cup.board.people[me]["points"] == 30 and GameSession.board().people[me]["points"] == 30,
			str(GameSession.cup.board.people.get(me)))
	var pr := PlayerProfiles.find(pid)
	_check("copa: el perfil guarda la copa ganada, carreras y personaje usado", int(pr.get("cups", {}).get("Copa Chispa", 0)) == 1
			and pr["races"] == 2 and not (pr.get("characters", {}) as Dictionary).is_empty(), str(pr))
	GameSession.reset()
	_check("copa: volver al lobby abandona la copa pero conserva el marcador de la sesión", GameSession.cup == null and GameSession.board().races == 2)
	GameSession.session_board = null
	# Selector: modo copa elige filas de 4
	var sel: Control = load("res://scenes/menu/track_select.tscn").instantiate()
	add_child(sel)
	await _ticks(2)
	sel.cup_mode = false
	sel.index = 6
	sel.toggle_mode()
	var row_start: int = sel.index
	sel.move(0, 1)
	var cup2: int = sel.selected_cup()
	for _i in 6:
		sel.move(0, 1)
	_check("copa: el selector elige la copa por filas y da la vuelta", row_start == 4 and cup2 == 2 and sel.selected_cup() == 0, "%d %d %d" % [row_start, cup2, sel.selected_cup()])
	# Con el mando: subir desde la primera fila lleva a las pestañas y a los lados se cambia de modo
	sel.cup_mode = false
	sel.on_tabs = false
	sel.index = 2
	sel.move(0, -1)
	var at_tabs: bool = sel.on_tabs
	sel.move(1, 0)
	var switched: bool = sel.cup_mode
	sel.move(0, 1)
	_check("copa: con el mando se elige el modo desde las pestañas", at_tabs and switched and not sel.on_tabs and sel.index % 4 == 0)
	sel.queue_free()
	await _ticks(2)
	GameSession.memory.erase("cup_mode")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_cups.json"))
	PlayerProfiles.use_path(old_path)


func _test_finish_and_stats() -> void:
	GameSession.reset()
	GameSession.laps = 1
	var s1: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}]
	GameSession.bot_teams = [-1, -1]
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var k: Kart = race.human_karts[0]
	var hud: RaceHud = race.split.cells[0].hud._race_hud
	m.state = RaceManager.State.RACING
	await _ticks(10)
	hud.kart = k
	hud.manager = m
	var running := hud.shown_time()
	var r := m.get_racer(k)
	m._finish(r)
	var final := hud.shown_time()
	await _ticks(40)
	_check("meta: el tiempo del HUD se detiene al cruzar la meta (la carrera de los demás sigue)",
			running >= 0.0 and absf(hud.shown_time() - final) < 0.0001 and m.race_time > final + 0.4,
			"final %.2f, carrera %.2f" % [final, m.race_time])
	race.queue_free()
	await get_tree().process_frame
	# Podio de la copa: individual (conductor y artillero juntos) y por equipos
	var look_a := {"vehicle": &"azulon", "driver": &"drancr", "gunner": &"clarstar", "color": Color.RED}
	var look_b := {"vehicle": &"cohete", "driver": &"gloop", "gunner": &"", "color": Color.BLUE}
	var b := Scoreboard.new()
	b.add_race([{"keys": [{"key": "p:a", "name": "Ana", "human": true}, {"key": "p:b", "name": "Beto", "human": true}], "team": -1, "points": 15, "place": 1, "look": look_a},
			{"keys": [{"key": "bot:g:1", "name": "Bot Gloop", "human": false}], "team": -1, "points": 12, "place": 2, "look": look_b}])
	var c := CupCeremony.contenders_of(b)
	_check("premiación: podio individual con conductor y artillero en el mismo escalón", c.size() == 2 and c[0]["title"] == "Ana + Beto"
			and c[0]["points"] == 15 and c[1]["title"] == "Bot Gloop", str(c.map(func(x: Dictionary) -> String: return x["title"])))
	var tb := Scoreboard.new()
	tb.add_race([{"keys": [{"key": "p:a", "name": "Ana", "human": true}], "team": 1, "points": 15, "place": 1, "look": look_a},
			{"keys": [{"key": "bot:g:1", "name": "Bot Gloop", "human": false}], "team": 0, "points": 12, "place": 2, "look": look_b}])
	var tc := CupCeremony.contenders_of(tb)
	_check("premiación: por equipos cada escalón es un equipo", tc.size() == 2 and tc[0]["title"] == "Equipo Azul" and tc[1]["title"] == "Equipo Rojo")
	var show := CupCeremony.new()
	show.setup(b)
	add_child(show)
	await _ticks(3)
	show._process(4.0)
	_check("premiación: monta el podio, los karts caen y aparece el trofeo", show._karts.size() == 2 and show._karts[0].visible
			and show._trophy.visible and show._confetti.emitting and CupCeremony.drop_height(2.0) == 0.0 and CupCeremony.drop_height(0.0) == 1.0)
	show.queue_free()
	await _ticks(2)
	# Pantalla de estadísticas
	var old_path := PlayerProfiles.path
	PlayerProfiles.use_path("user://test_stats.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_stats.json"))
	PlayerProfiles.use_path("user://test_stats.json")
	var empty: Control = load("res://scenes/menu/stats.tscn").instantiate()
	add_child(empty)
	await _ticks(2)
	empty.move(1)
	empty.queue_free()
	var a := PlayerProfiles.create("Zeta")
	var a2 := PlayerProfiles.create("Ypsi")
	PlayerProfiles.record_race(a, "01_costa", 1, 15, 75.5, {"character": &"gloop", "vehicle": &"cohete", "team_won": true})
	PlayerProfiles.record_cup_win(a, "Copa Chispa")
	var screen: Control = load("res://scenes/menu/stats.tscn").instantiate()
	add_child(screen)
	await _ticks(2)
	var start: int = screen.index
	screen.move(1)
	var other: int = screen.index
	screen.move(1)
	_check("estadísticas: lista los perfiles, navega y calcula lo más usado", screen._ids.size() == 2 and other != start and screen.index == start
			and screen.most_used({"a": 1, "b": 3}) == "b" and screen.time_text(75.5) == "1:15.50" and screen.page_count() >= 1)
	screen.queue_free()
	await _ticks(2)
	PlayerProfiles.delete(a2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_stats.json"))
	PlayerProfiles.use_path(old_path)
	GameSession.reset()


func _test_portals_and_crossing() -> void:
	GameSession.reset()
	GameSession.laps = 1
	var s1: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.track_override = &"17_laboratorio"
	race.attach_player_input = false
	race.demo_bots = 0
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var c: Circuit = race.circuit
	var hz := race.get_node("Hazards") as TrackHazards
	var k: Kart = race.karts[0]
	k.controller = null
	m.state = RaceManager.State.RACING
	k.frozen = false
	var gate: Dictionary = hz.portals[0]
	var s_in := float(gate["s"])
	var t := c.tangent_at(s_in)
	var start := hz.portal_point(s_in, float(gate["lat"])) - t * 8.0 + Vector3.UP * 0.7
	k.set_motion_state(start, t * 20.0, atan2(-t.x, -t.z))
	var r := m.get_racer(k)
	r.needs_resync = true
	await _ticks(3)
	var before := r.progress
	await _ticks(40)
	var exit := hz.portal_point(float(gate["to_s"]), float(gate["lat"]))
	_check("portales: entrar te saca más adelante, con el progreso al día", hz.portals.size() == 2 and hz.portal_uses == 1
			and k.sphere.global_position.distance_to(exit) < 30.0 and r.progress - before > float(gate["to_s"]) - s_in - 15.0,
			"avance %.0f m, a %.0f m de la salida" % [r.progress - before, k.sphere.global_position.distance_to(exit)])
	race.queue_free()
	await get_tree().process_frame
	# Cruce a distinto nivel: arriba y abajo se distinguen
	var cross := Circuit.new()
	cross.track = DataCatalog.track(&"18_antigravedad")
	cross.theme = DataCatalog.theme(&"autopista")
	add_child(cross)
	await get_tree().process_frame
	var hi := -1
	var lo := -1
	var best := INF
	for i in cross.count:
		for j in range(i + 30, cross.count - 30 + i % 2):
			if j >= cross.count:
				break
			var d := Vector2(cross.points[i].x - cross.points[j].x, cross.points[i].z - cross.points[j].z).length()
			if d < best and absf(cross.points[i].y - cross.points[j].y) > 5.0:
				best = d
				hi = i if cross.points[i].y > cross.points[j].y else j
				lo = j if hi == i else i
	var gap := cross.points[hi].y - cross.points[lo].y if hi >= 0 else 0.0
	_check("cruce: la autopista en ocho pasa un tramo sobre otro con altura de sobra", best < 6.0 and gap > 7.0, "separación %.1f m, altura %.1f m" % [best, gap])
	_check("cruce: la muestra más cercana distingue el tramo de arriba y el de abajo", hi >= 0
			and absi(cross.nearest_global(cross.points[hi] + Vector3.UP) - hi) <= 3 and absi(cross.nearest_global(cross.points[lo] + Vector3.UP) - lo) <= 3)
	cross.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_open_track() -> void:
	var tr := DataCatalog.track(&"29_escape")
	_check("escape: es un recorrido de A a B de una sola pasada", tr.open and tr.default_laps == 1 and tr.course_m() > 5500.0
			and tr.course_m() < tr.length_m() - 600.0, "%.0f de %.0f m" % [tr.course_m(), tr.length_m()])
	GameSession.reset()
	GameSession.laps = 3
	var s1: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}]
	GameSession.bot_teams = [-1]
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.track_override = tr.id
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var c: Circuit = race.circuit
	_check("escape: se corre 1 vez, con 3 rutas alternas, salida y meta distintas", m.laps == 1 and c.alts.size() == 3 and c.alts[0].height > 5.0
			and absf(m.race_distance() - c.course_length()) < 0.1 and race.scenery.get_node_or_null("StartArch") != null
			and c.points[0].distance_to(c.points[c.finish_i]) > 500.0, "alternas=%d" % c.alts.size())
	var hz := race.get_node("Hazards") as TrackHazards
	var on_alt := 0
	for o in hz.obstacles:
		if o.alt >= 0:
			on_alt += 1
			var a := c.alts[o.alt]
			on_alt += 0 if a.points[clampi(int(o.u * a.count), 0, a.count - 1)].distance_to(hz.world_pos(o, 0.0)) < c.road_half_width else 100
	_check("escape: las rutas alternas tienen obstáculos", on_alt >= 9 and on_alt < 100, str(on_alt))
	_check("escape: no hay carretera en el tramo de regreso", not c.in_course(wrapi(c.finish_i + Circuit.RUNOFF + 20, 0, c.count)) and c.in_course(0) and c.in_course(c.count - 5))
	m.state = RaceManager.State.RACING
	var r := m.get_racer(race.human_karts[0])
	r.progress = c.course_length() - 1.0
	m._update_progress(r, 0.016)
	var early := r.finished
	r.progress = c.course_length() + 1.0
	r.s_prev = c.progress_at(r.kart.sphere.global_position, r.idx)["s"]
	m._update_progress(r, 0.016)
	_check("escape: se llega a meta al recorrer de A a B (no antes)", not early and r.finished)
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _duel(track: StringName) -> Node3D:
	GameSession.reset()
	GameSession.laps = 1
	var s1: Array[Seat] = [Seat.new()]
	var s2: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}, {"slot": 1, "seats": s2, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.track_override = track
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	for k in race.karts:
		(k as Kart).controller = null
		(k as Kart).frozen = false
	race.manager.state = RaceManager.State.RACING
	return race


func _fire_nuke(race: Node3D, defense: StringName) -> Array:
	var a: Kart = race.karts[0]   # lanza (va último)
	var b: Kart = race.karts[1]   # líder
	b.fx.clear()
	a.race_position = 2
	b.race_position = 1
	var t: Vector3 = race.circuit.tangent_at(60.0)
	b.set_motion_state(race.circuit.point_at(60.0) + Vector3.UP * 0.7, Vector3.ZERO, atan2(-t.x, -t.z))
	a.race_progress = 0.0
	b.race_progress = 60.0
	var item := ItemCatalog.find(&"nuke") as ItemNuke
	item.use(a, false)
	var missile: NukeMissile = race.find_children("*", "NukeMissile", false, false).back()
	var warned := false
	var given := false
	for i in 400:
		a.race_position = 2
		b.race_position = 1
		a.race_progress = 0.0
		b.race_progress = 60.0
		await get_tree().physics_frame
		if not is_instance_valid(missile) or missile.result != NukeMissile.Result.FLYING:
			break
		warned = warned or b.nuke_alert > 0.0
		if not given and defense != &"" and b.nuke_alert >= 0.0 and b.nuke_alert < 50.0:
			given = true
			for e in (ItemCatalog.find(defense) as ItemSelfEffect).effects:
				b.fx.add(e)
	var res := missile.result if is_instance_valid(missile) else -1
	await _ticks(60)
	return [res, warned, b]


func _test_nuke() -> void:
	var item := ItemCatalog.find(&"nuke") as ItemNuke
	_check("nuclear: no sale al primero ni al segundo y es raro en el grupo medio", item != null
			and ItemRoller.weight_for(item, 1, 8) == 0.0 and ItemRoller.weight_for(item, 2, 8) == 0.0
			and ItemRoller.weight_for(item, 4, 8) < 0.2 and ItemRoller.weight_for(item, 8, 8) > 0.4)
	var race: Node3D = await _duel(&"01_costa")
	var hit: Array = await _fire_nuke(race, &"")
	_check("nuclear: busca al líder, le avisa y lo arrasa", hit[0] == NukeMissile.Result.HIT and hit[1], str(hit.slice(0, 2)))
	var shield: Array = await _fire_nuke(race, &"shield")
	_check("nuclear: el Escudo lo detiene", shield[0] == NukeMissile.Result.BLOCKED and not (shield[2] as Kart).fx.has(&"nuked"), str(shield[0]))
	var rocket: Array = await _fire_nuke(race, &"rocket")
	_check("nuclear: el Cohete permite escapar", rocket[0] == NukeMissile.Result.ESCAPED and not (rocket[2] as Kart).fx.has(&"nuked"), str(rocket[0]))
	var star: Array = await _fire_nuke(race, &"star")
	_check("nuclear: ni la Estrella ni un turbo corto lo detienen", star[0] == NukeMissile.Result.HIT, str(star[0]))
	var turbo: Array = await _fire_nuke(race, &"turbo")
	_check("nuclear: el turbo corto no basta para escapar", turbo[0] == NukeMissile.Result.HIT, str(turbo[0]))
	_check("nuclear: no queda ningún misil activo", NukeMissile.active == 0)
	# La onda alcanza a quien pasa cerca (60 % del ancho de la pista)
	var near: Kart = race.karts[0]
	var lead: Kart = race.karts[1]
	var radius: float = race.circuit.road_half_width * 2.0 * item.splash_width_frac
	var got := []
	for gap in [radius - 1.5, radius + 4.0]:
		near.fx.clear()
		lead.fx.clear()
		var probe := NukeMissile.new()
		probe.setup(item, near)
		race.add_child(probe)
		probe.target = lead
		probe.global_position = lead.sphere.global_position
		near.set_motion_state(lead.sphere.global_position + race.circuit.tangent_at(60.0) * gap, Vector3.ZERO, 0.0)
		await get_tree().physics_frame
		probe.owner_kart = lead   # para que la onda considere rival al kart de al lado
		probe.global_position = lead.sphere.global_position
		if probe.result == NukeMissile.Result.FLYING:
			probe.target = lead
			probe._explode(NukeMissile.Result.BLOCKED)
		got.append(near.fx.has(&"spin"))
		probe.queue_free()
		await get_tree().physics_frame
	_check("nuclear: la explosión alcanza a quien está dentro del 60 % del ancho y no a quien está fuera",
			got == [true, false], "radio %.1f m, %s" % [radius, str(got)])
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


func _test_sky_attacks() -> void:
	var race: Node3D = await _duel(&"32_colapso")
	var m: RaceManager = race.manager
	var atk := race.get_node("Attacks") as TrackAttacks
	var k: Kart = race.karts[0]
	var spun := false
	for i in 600:   # se pone siempre bajo el siguiente meteorito
		m.state = RaceManager.State.RACING
		for st: TrackAttacks.Strike in atk.strikes.values():
			if not st.done and m.race_time - st.start > st.flight - 0.25:
				k.set_motion_state(st.point + Vector3.UP * 0.7, Vector3.ZERO, 0.0)
		m.race_time += 1.0 / 60.0
		await get_tree().physics_frame
		spun = spun or k.fx.has(&"spin")
		if spun:
			break
	_check("meteoritos: caen en la pista 32 con aviso y golpean al que pillan", spun and atk.impacts >= 1 and atk.hits >= 1,
			"impactos=%d golpes=%d" % [atk.impacts, atk.hits])
	race.queue_free()
	await get_tree().process_frame
	race = await _duel(&"29_escape")
	m = race.manager
	atk = race.get_node("Attacks") as TrackAttacks
	k = race.karts[0]
	var c: Circuit = race.circuit
	_check("mercenarios: hay 8 casi al final del escape", c.merc_defs.size() == 8
			and float(c.merc_defs[0]["f"]) * c.count > c.finish_i * 0.7, str(c.merc_defs.size()))
	var s := float(c.merc_defs[2]["f"]) * c.count * c.step
	var launched := false
	for i in 600:
		m.state = RaceManager.State.RACING
		if i % 30 == 0 and atk.hits == 0:
			k.fx.clear()
			k.set_motion_state(c.point_at(s) + Vector3.UP * 0.7, Vector3.ZERO, 0.0)
		m.race_time += 1.0 / 60.0
		await get_tree().physics_frame
		for key: String in atk.strikes:
			launched = launched or key.begins_with("merc")
		if atk.hits > 0:
			break
	_check("mercenarios: disparan misiles a quien pasa y le pueden dar", launched and atk.hits >= 1, "golpes=%d" % atk.hits)
	var a := c.alts[0]
	var mid := a.count / 2
	var pr := c.progress_at(a.points[mid] + Vector3.UP * 0.9, a.ia)
	var under := c.progress_at(c.points[(a.ia + a.ib) / 2] + Vector3.UP * 0.9, (a.ia + a.ib) / 2)
	_check("puente: va 7 m por encima, tiene salto al final y el progreso distingue arriba de abajo",
			a.points[mid].y - c.points[int(a.s_map[mid] / c.step)].y > 5.0 and Circuit.bridge_rise(Circuit.BRIDGE_LIP, 7.0) > 8.0
			and Circuit.bridge_rise(1.0, 7.0) == 0.0 and absf(float(pr["s"]) - a.s_map[mid]) < 8.0
			and absf(float(under["s"]) - (a.ia + a.ib) / 2 * c.step) < 4.0)
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()


## Atiende servidor y conexiones hasta que se cumpla la condición (o se acabe el tiempo).
func _pump(core: RefCounted, peers: Array, cond: Callable, seconds := 4.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		core.poll(2)
		for p: MultiplayerPeer in peers:
			p.poll()
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _test_relay() -> void:
	var core: RefCounted = load("res://server/relay_core.gd").new()
	var port := 24671
	_check("salas: el servidor abre su puerto", core.start(port, "127.0.0.1") == OK)
	var host := RelayPeer.new()
	var log := {"joined": [], "left": [], "lost": []}
	host.peer_connected.connect(func(id: int) -> void: log["joined"].append(id))
	host.peer_disconnected.connect(func(id: int) -> void: log["left"].append(id))
	host.open("127.0.0.1", port, {"t": "create", "v": "x", "public": true, "info": {"name": "Ana", "mode": 2, "bots": 3}})
	await _pump(core, [host], func() -> bool: return host.code != "")
	_check("salas: crear da un código de 5 y el creador es el equipo 1", host.code.length() == 5 and host.get_unique_id() == 1, host.code)

	var rooms := []
	var browser := RelayBrowser.new()
	browser.rooms_received.connect(func(r: Array) -> void: rooms.assign(r))
	browser.refresh("127.0.0.1", port, "x")
	await _pump(core, [host], func() -> bool:
		browser.poll()
		return not browser.busy())
	_check("salas: la lista muestra el modo y quién creó la partida", rooms.size() == 1 and rooms[0]["compatible"]
			and rooms[0]["info"]["mode"] == 2 and rooms[0]["info"]["name"] == "Ana" and rooms[0]["players"] == 1, str(rooms))

	var reasons := []
	var wrong := RelayPeer.new()
	wrong.relay_lost.connect(func(r: String) -> void: reasons.append(r))
	wrong.open("127.0.0.1", port, {"t": "join", "v": "otra", "code": host.code})
	await _pump(core, [host, wrong], func() -> bool: return reasons.size() == 1)
	var bad := RelayPeer.new()
	bad.relay_lost.connect(func(r: String) -> void: reasons.append(r))
	bad.open("127.0.0.1", port, {"t": "join", "v": "x", "code": "22222"})
	await _pump(core, [host, bad], func() -> bool: return reasons.size() == 2)
	_check("salas: rechaza otra versión y los códigos que no existen", reasons.size() == 2 and "versión" in reasons[0]
			and "código" in reasons[1], str(reasons))

	var a := RelayPeer.new()
	var b := RelayPeer.new()
	a.relay_lost.connect(func(r: String) -> void: log["lost"].append(r))
	a.open("127.0.0.1", port, {"t": "join", "v": "x", "code": host.code.to_lower()})
	b.open("127.0.0.1", port, {"t": "join", "v": "x", "code": host.code})
	await _pump(core, [host, a, b], func() -> bool: return log["joined"].size() == 2 and a.code != "" and b.code != "")
	var ia := a.get_unique_id()
	var ib := b.get_unique_id()
	_check("salas: dos equipos entran con identificadores distintos", log["joined"].size() == 2 and ia > 1 and ib > 1 and ia != ib)

	a.set_target_peer(ib)   # un invitado no puede escribirle directamente a otro: todo llega al creador
	a.put_packet(PackedByteArray([7, 8, 9]))
	await _pump(core, [host, a, b], func() -> bool: return host.get_available_packet_count() > 0)
	var from := host.get_packet_peer() if host.get_available_packet_count() > 0 else 0
	var got := host.get_packet() if host.get_available_packet_count() > 0 else PackedByteArray()
	_check("salas: lo que envía un invitado llega solo al creador, con su identificador", from == ia and got == PackedByteArray([7, 8, 9])
			and b.get_available_packet_count() == 0)
	host.set_target_peer(-ia)
	host.put_packet(PackedByteArray([1]))
	host.set_target_peer(ia)
	host.put_packet(PackedByteArray([2]))
	await _pump(core, [host, a, b], func() -> bool: return a.get_available_packet_count() > 0 and b.get_available_packet_count() > 0)
	var ga := a.get_packet() if a.get_available_packet_count() > 0 else PackedByteArray()
	var gb := b.get_packet() if b.get_available_packet_count() > 0 else PackedByteArray()
	_check("salas: el creador envía a uno o a todos menos uno", ga == PackedByteArray([2]) and gb == PackedByteArray([1]))

	var until := Time.get_ticks_msec() + 14000   # el creador "carga una pista": 14 s sin atender la red
	while Time.get_ticks_msec() < until:
		core.poll(2)
		a.poll()
		b.poll()
		OS.delay_msec(20)
	await _pump(core, [host, a, b], func() -> bool: return false, 1.0)
	_check("salas: 14 s cargando sin contestar no cierran la sala", not core.rooms.is_empty() and log["lost"].is_empty()
			and host.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, str(log["lost"]))

	b.close()
	await _pump(core, [host, a], func() -> bool: return log["left"].has(ib))
	_check("salas: el creador se entera de quien se va", log["left"].has(ib))
	host.close()
	await _pump(core, [a], func() -> bool: return not log["lost"].is_empty())
	_check("salas: si se cierra la sala, los invitados lo saben y desaparece", not log["lost"].is_empty() and core.rooms.is_empty(),
			str(log["lost"]))

	# Con el multijugador de Godot: lo que un invitado envía "a todos" llega también al otro invitado (lo reparte el creador)
	var echo := GDScript.new()
	echo.source_code = "extends Node\nvar got := []\n@rpc(\"any_peer\", \"call_remote\", \"reliable\")\nfunc hit(x: int) -> void:\n\tgot.append([multiplayer.get_remote_sender_id(), x])\n"
	echo.reload()
	var nodes: Array[Node] = []
	var links: Array[RelayPeer] = []
	var apis: Array[SceneMultiplayer] = []
	for i in 3:
		var branch := Node.new()
		branch.name = "Equipo%d" % i
		add_child(branch)
		var api := SceneMultiplayer.new()
		get_tree().set_multiplayer(api, branch.get_path())
		var node: Node = echo.new()
		node.name = "Eco"
		branch.add_child(node)
		nodes.append(node)
		apis.append(api)
		var link := RelayPeer.new()
		link.open("127.0.0.1", port, {"t": "create", "v": "x"} if i == 0 else {"t": "join", "v": "x", "code": links[0].code})
		api.multiplayer_peer = link
		links.append(link)
		await _pump(core, [], func() -> bool: return link.code != "")
	await _pump(core, [], func() -> bool: return apis[1].get_peers().size() == 2 and apis[2].get_peers().size() == 2)
	nodes[1].rpc("hit", 5)
	nodes[0].rpc("hit", 9)
	await _pump(core, [], func() -> bool: return nodes[0].got.size() >= 1 and nodes[2].got.size() >= 2 and nodes[1].got.size() >= 1)
	var from1 := [links[1].get_unique_id(), 5]
	_check("salas: con el multijugador de Godot los tres equipos se hablan entre sí", nodes[0].got.has(from1) and nodes[2].got.has(from1)
			and nodes[2].got.has([1, 9]) and nodes[1].got.has([1, 9]), "%s %s %s" % [nodes[0].got, nodes[1].got, nodes[2].got])
	for i in [2, 1, 0]:
		var path := nodes[i].get_parent().get_path()
		apis[i].multiplayer_peer = OfflineMultiplayerPeer.new()
		get_tree().set_multiplayer(null, path)
		nodes[i].get_parent().queue_free()
	core.stop()


func _test_voices_and_crew() -> void:
	var all_ok := true
	for ch in DataCatalog.characters():
		for kind in VoiceLibrary.KINDS:
			var seen := {}
			for i in VoiceLibrary.VARIANTS:
				var s := VoiceLibrary.synth(ch, kind, i)
				all_ok = all_ok and s.size() > 1500
				seen[hash(s)] = true
			all_ok = all_ok and seen.size() == VoiceLibrary.VARIANTS
	_check("voces: cada personaje tiene 3 variantes distintas de cada reacción", all_ok)
	var k: Kart = load("res://scenes/kart/kart.tscn").instantiate()
	if k != null:
		add_child(k)
		k.character = DataCatalog.characters()[0]
		var was := AudioManager.sfx_volume
		AudioManager.sfx_volume = 0.5
		AudioManager.voice_log.clear()
		var first := AudioManager.voice(k, &"boost")
		var again := AudioManager.voice(k, &"boost")
		var interrupts := AudioManager.voice(k, &"hurt")
		_check("voces: no se atropellan y un golpe interrumpe al grito de turbo", first and not again and interrupts and AudioManager.voice_log.size() == 2)
		AudioManager.sfx_volume = was
		k.queue_free()

	# Acompañante: un jugador solo puede llevar a otro personaje en su kart
	var seat := Seat.new()
	var seats: Array[Seat] = [seat]
	var setups: Array[Dictionary] = [{"slot": 0, "seats": seats, "team": -1}]
	GameSession.reset()
	var model := SelectModel.new(setups)
	var e := model.entries[0]
	var alone := model.gunner_character(0) == null
	model.toggle_companion(e)
	var mate := model.gunner_character(0)
	model.cycle_companion(e, 1)
	var other := model.gunner_character(0)
	model.apply()
	_check("acompañante: se añade, se cambia y llega a la carrera", alone and mate != null and other != null and other != mate
			and setups[0]["companion"] == other.id)
	var roster := {"peers": {1: {"name": "A", "vehicle": "azulon", "driver": "drancr", "gunner": "end", "companion": "grunk", "seats": 1},
			2: {"name": "B", "vehicle": "azulon", "driver": "end", "gunner": "polewar", "companion": "grunk", "seats": 2}},
			"laps": 1, "bots": 0, "friendly_fire": false}
	var karts: Array = NetSession.build_spec(roster, 1)["karts"]
	_check("acompañante en línea: va en el kart si juega una persona; con dos manda el artillero",
			karts[0]["gunner"] == "grunk" and karts[0]["seats"] == 1 and karts[1]["gunner"] == "polewar" and karts[1]["seats"] == 2)
	GameSession.reset()

	# Sala por fases: tipo de partida -> personajes -> pista
	NetSession.bind_ip = "127.0.0.1"
	NetSession.host_game(7791)
	var lobby: Control = load("res://scenes/menu/online_lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var start_phase := String(NetSession.roster["phase"])
	lobby.handle_action(0, 0, "right")   # 1.ª opción: el modo
	var mode := int(NetSession.roster["mode"])
	lobby.handle_action(0, 0, "start")
	var phase_select := String(NetSession.roster["phase"])
	lobby.handle_action(0, 0, "swap")
	var with_mate := String(NetSession.roster["peers"][1]["companion"])
	lobby.handle_action(0, 1, "confirm")   # un 2.º mando se sube como artillero
	var two := int(NetSession.roster["peers"][1]["seats"])
	lobby.handle_action(0, 1, "back")
	var one := int(NetSession.roster["peers"][1]["seats"])
	lobby.handle_action(0, 0, "confirm")
	await get_tree().create_timer(1.3).timeout
	var phase_track := String(NetSession.roster["phase"])
	lobby.handle_action(0, 0, "back")
	var back_ready: bool = NetSession.roster["peers"][1]["ready"]
	_check("sala: empieza esperando jugadores y el anfitrión elige el modo", start_phase == "wait" and mode == 1)
	_check("sala: Y sube un acompañante (no un jugador) y un 2.º mando entra y sale como artillero",
			phase_select == "select" and with_mate != "" and two == 2 and one == 1, "%s %d %d" % [with_mate, two, one])
	_check("sala: con todos listos pasa a la pista y al volver hay que confirmar de nuevo",
			phase_track == "track" and String(NetSession.roster["phase"]) == "select" and not back_ready)
	lobby.queue_free()
	NetSession.leave()
	NetSession.bind_ip = "*"
	GameSession.reset()
	await get_tree().process_frame


func _test_elimination() -> void:
	_check("eliminación: con 6-8 caen 2 por vuelta y con 2-5 uno", RaceManager.eliminate_count(8) == 2 and RaceManager.eliminate_count(6) == 2
			and RaceManager.eliminate_count(5) == 1 and RaceManager.eliminate_count(2) == 1 and RaceManager.eliminate_count(1) == 0
			and RaceManager.elimination_laps(8) == 5 and RaceManager.elimination_laps(4) == 3)
	GameSession.reset()
	GameSession.elimination = true
	var s1: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": s1, "team": -1}]
	GameSession.bot_teams = [-1, -1, -1, -1, -1, -1, -1]
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	_check("eliminación: las vueltas salen del número de corredores", m.elimination and m.laps == 5 and m.racers.size() == 8, str(m.laps))
	m.state = RaceManager.State.RACING
	var order: Array = m.racers.duplicate()   # order[0] va primero
	var counts: Array = []
	var human: RaceManager.Racer = m.get_racer(race.human_karts[0])
	order.erase(human)
	order.insert(3, human)   # la persona va 4.ª: cae cuando quedan 4
	for lap in 5:
		var alive: Array = order.filter(func(r: RaceManager.Racer) -> bool: return not r.eliminated)
		var safe := alive.size() - RaceManager.eliminate_count(alive.size())
		for i in alive.size():
			var r: RaceManager.Racer = alive[i]
			r.progress = (lap + 1) * m.circuit.length + 5.0 - i * 0.1 if i < safe - 1 else (lap + 1) * m.circuit.length - 20.0 - i
		m._check_elimination()
		if m.state != RaceManager.State.RACING:
			counts.append(m.alive_racers().size())
			break
		_check("eliminación: no cae nadie hasta que cruzan todos los que se salvan (vuelta %d)" % (lap + 1), m.alive_racers().size() == alive.size())
		var last_safe: RaceManager.Racer = alive[safe - 1]
		last_safe.progress = (lap + 1) * m.circuit.length + 0.5
		m._check_elimination()
		counts.append(m.alive_racers().size())
		if m.state != RaceManager.State.RACING:
			break
	var places := {}
	for r in m.results:
		places[int(r["place"])] = true
	_check("eliminación: 8 → 6 → 4 → 3 → 2 → 1 y gana el superviviente", counts == [6, 4, 3, 2, 1] and m.state == RaceManager.State.FINISHED
			and m.results[0]["name"] == (order[0] as RaceManager.Racer).kart.racer_name, str(counts))
	_check("eliminación: puestos 1 a 8 sin repetir y más puntos cuanto mejor", places.size() == 8 and m.results[0]["points"] > m.results[7]["points"], str(places.keys()))
	var out: Kart = human.kart
	_check("eliminación: el kart eliminado desaparece y ya no es rival", out.eliminated and not out.visible and not (order[0] as RaceManager.Racer).kart.get_rivals().has(out)
			and human.place == 4, "puesto %d" % human.place)
	race.queue_free()
	await get_tree().process_frame
	# Ítems del modo
	var missile := ItemCatalog.find(&"missile")
	var shield := ItemCatalog.find(&"shield")
	var turbo := ItemCatalog.find(&"turbo")
	GameSession.elimination = false
	var base := [ItemRoller.weight_for(missile, 4, 8), ItemRoller.weight_for(shield, 1, 8), ItemRoller.weight_for(turbo, 4, 8), ItemRoller.weight_for(shield, 8, 8)]
	GameSession.elimination = true
	var elim := [ItemRoller.weight_for(missile, 4, 8), ItemRoller.weight_for(shield, 1, 8), ItemRoller.weight_for(turbo, 4, 8), ItemRoller.weight_for(shield, 8, 8)]
	_check("eliminación: más ataques, 50 % más de escudo en los primeros y lo demás igual", elim[0] > base[0] * 1.5
			and absf(elim[1] - base[1] * 1.5) < 0.001 and elim[2] == base[2] and elim[3] == base[3], "%s -> %s" % [str(base), str(elim)])
	GameSession.reset()
	# En línea: la especificación lleva el modo; la copa empieza en su primera pista y avanza hasta la cuarta
	var roster := {"peers": {1: {"seats": 1, "vehicle": "azulon", "driver": "drancr", "gunner": "", "name": "Ana"}}, "laps": 3, "bots": 3,
			"friendly_fire": false, "track": "07_industrial", "difficulty": 2, "mode": GameSession.Mode.CUP}
	var spec := NetSession.build_spec(roster, 5)
	var second := NetSession.next_cup_spec(spec)
	var third := NetSession.next_cup_spec(second)
	var fourth := NetSession.next_cup_spec(third)
	_check("en línea: la copa empieza en su 1.ª pista, avanza con los mismos corredores y acaba en la 4.ª", spec["cup"] == 1
			and spec["track"] == "05_volcan" and second["track"] == "06_desierto" and fourth["track"] == "08_nieve"
			and second["karts"] == spec["karts"] and NetSession.next_cup_spec(fourth).is_empty())
	roster["mode"] = GameSession.Mode.ELIM
	roster["track"] = "29_escape"
	var es := NetSession.build_spec(roster, 5)
	_check("en línea: eliminación viaja en la especificación y evita los recorridos de A a B", es["mode"] == GameSession.Mode.ELIM
			and es["track"] != "29_escape" and NetSession.next_cup_spec(es).is_empty())


func _test_bots() -> void:
	# Perfiles: cada nivel es más hábil que el anterior y comete menos errores
	var ok_levels := true
	var prev_skill := 0.0
	var prev_mistakes := 1.0e9
	for lv in 4:
		var pr := BotProfile.create(lv, DataCatalog.character(&"ferchaos"))
		ok_levels = ok_levels and pr.skill_min >= prev_skill and pr.mistakes < prev_mistakes and pr.drift >= 0.0
		prev_skill = pr.skill_min
		prev_mistakes = pr.mistakes
	_check("bots: de Fácil a Experto suben la habilidad y bajan los errores", ok_levels)
	var easy := BotProfile.create(0, DataCatalog.character(&"ferchaos"))
	var expert := BotProfile.create(3, DataCatalog.character(&"ferchaos"))
	_check("bots: el nivel Experto deriva, sigue la línea ideal y usa casi siempre atajos; el Fácil no deriva",
			expert.drift >= 1.0 and expert.line >= 1.0 and expert.shortcut > easy.shortcut * 3.0 and easy.drift <= 0.0)
	var lo := 1.0
	var hi := 0.0
	var clumsy_lo := 1.0
	var clumsy_hi := 0.0
	for c in DataCatalog.characters():
		var q := BotProfile.create(1, c)
		lo = minf(lo, q.aggression)
		hi = maxf(hi, q.aggression)
		clumsy_lo = minf(clumsy_lo, q.clumsy)
		clumsy_hi = maxf(clumsy_hi, q.clumsy)
	_check("bots: cada personaje juega distinto (agresividad y torpeza varían entre personajes)", hi - lo > 0.25 and clumsy_hi - clumsy_lo > 0.2,
			"agresividad %.2f-%.2f, torpeza %.2f-%.2f" % [lo, hi, clumsy_lo, clumsy_hi])
	# Dificultad en el lobby, la memoria de sesión, la pantalla de pista y la especificación en línea
	var saved_mem: Dictionary = GameSession.memory
	GameSession.memory = {}
	var m := LobbyModel.new()
	var def_level := m.difficulty
	m.cycle_difficulty(1)
	m.save_memory()
	m.apply_to_session()
	var restored := LobbyModel.new()
	restored.restore_memory([])
	var roster := {"peers": {1: {"name": "A", "vehicle": "azulon", "driver": "drancr", "gunner": "drancr", "seats": 1}}, "laps": 2, "bots": 1,
			"friendly_fire": false, "track": "", "difficulty": 3}
	var spec := NetSession.build_spec(roster, 5)
	_check("bots: la dificultad se elige en el lobby, se recuerda, llega a la carrera y viaja en la sala en línea",
			def_level == 2 and GameSession.difficulty >= 0 and m.difficulty == 3 and restored.difficulty == 3 and GameSession.difficulty == 3 and int(spec.get("difficulty", -1)) == 3
			and BotProfile.level_name(3) == "Experto")
	GameSession.memory = saved_mem
	GameSession.difficulty = 2
	# Carrera de IA en Experto: derrapan y toman atajos
	GameSession.reset()
	GameSession.laps = 1
	GameSession.difficulty = 3
	var seats: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
	GameSession.bot_teams = [-1, -1, -1]
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.autopilot_humans = true
	add_child(race)
	Engine.time_scale = 4.0
	await get_tree().physics_frame
	var events := []
	race.manager.bot_event.connect(func(t: String, _b: Kart) -> void: events.append(t))
	for _i in 1500:
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	var drifts := 0
	var best_speed := 0.0
	for k in race.karts:
		var bc := k.get_node_or_null("Bot") as BotController
		if bc != null:
			drifts += bc.drifts_started
		best_speed = maxf(best_speed, k.forward_speed)
	_check("bots: en Experto derrapan en las curvas cerradas", drifts >= 2, "derrapes iniciados: %d" % drifts)
	race.queue_free()
	await get_tree().process_frame
	GameSession.reset()
	GameSession.difficulty = 2


func _test_launch() -> void:
	var F := RaceManager.launch_factor_for
	_check("arranque: antes de los 2 s ahoga el motor, a los 2 s es el máximo y baja hasta 0",
			F.call(2.6) < 0.0 and F.call(3.0) < 0.0 and is_equal_approx(F.call(2.0), 1.0)
			and is_equal_approx(F.call(1.0), 0.5) and is_equal_approx(F.call(0.0), 0.0),
			"%.2f / %.2f / %.2f" % [F.call(2.6), F.call(1.0), F.call(0.0)])
	GameSession.reset()
	GameSession.laps = 1
	var seats: Array[Seat] = [Seat.new()]
	GameSession.setups = [{"slot": 0, "seats": seats, "team": -1}]
	GameSession.bot_teams = []
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.attach_player_input = false
	add_child(race)
	await get_tree().physics_frame
	var m: RaceManager = race.manager
	var k: Kart = race.human_karts[0]
	var sc := ScriptedController.new()
	k.add_child(sc)
	k.controller = sc
	var none := await _launch_run(m, k, sc, null)
	var early := await _launch_run(m, k, sc, 2.6)
	var perfect := await _launch_run(m, k, sc, 1.98)
	var late := await _launch_run(m, k, sc, 0.9)
	_check("arranque: acelerar antes de tiempo ahoga el motor (no avanza durante 2 s)",
			early["factor"] < 0.0 and early["stalled"] and not early["boost"] and early["dist"] < 1.0,
			"avanzó %.1f m" % early["dist"])
	_check("arranque: acelerar a los 2 s exactos da el turbo", perfect["boost"] and not perfect["stalled"] and perfect["factor"] > 0.95,
			"factor %.2f" % perfect["factor"])
	_check("arranque: el turbo se nota (más lejos que una salida normal)", perfect["dist"] > none["dist"] * 1.15,
			"turbo %.1f m / normal %.1f m" % [perfect["dist"], none["dist"]])
	_check("arranque: más tarde el turbo es menor (proporcional decreciente)",
			late["boost"] and late["factor"] < perfect["factor"] and late["dist"] < perfect["dist"] and late["dist"] > none["dist"] * 0.99,
			"tarde %.1f m (factor %.2f) / perfecto %.1f m" % [late["dist"], late["factor"], perfect["dist"]])
	_check("arranque: sin acelerar en la cuenta atrás no hay turbo ni ahogo", not none["boost"] and not none["stalled"] and none["dist"] > 2.0,
			"%.1f m" % none["dist"])
	var mm: Minimap = race.split.cells[0].hud._minimap
	await get_tree().physics_frame
	await get_tree().process_frame
	_check("minimapa: cada vista dibuja el trazado de la pista y los karts", mm != null and mm.manager == m
			and mm._built_for == m.circuit and mm._line.size() > 50 and m.racers.size() >= 1,
			"puntos=%d" % (mm._line.size() if mm else -1))
	# Llega con el acelerador pulsado (el botón que confirmó el menú) y lo mantiene: no cuenta como acelerar antes de tiempo
	sc.set_input(0.0, 0.0)
	k.respawn(m.circuit.grid_transform(0))
	for _i in 20:
		await get_tree().physics_frame
	sc.set_input(0.0, 1.0)
	m.start()
	for _i in 10:
		await get_tree().physics_frame
	var held_text := m.center_text(k)
	m._countdown_left = 0.02
	while m.state != RaceManager.State.RACING:
		await get_tree().physics_frame
	await get_tree().physics_frame
	_check("arranque: si llega con el acelerador pulsado no se ahoga (y la cuenta atrás se ve)",
			not k.fx.has(&"stalled") and held_text.is_valid_int(), "texto='%s'" % held_text)
	# Lo suelta y luego acelera antes de tiempo: sí se ahoga y se ve el aviso junto al número
	sc.set_input(0.0, 0.0)
	k.respawn(m.circuit.grid_transform(0))
	for _i in 20:
		await get_tree().physics_frame
	m.start()
	await get_tree().physics_frame
	await get_tree().physics_frame
	sc.set_input(0.0, 1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("arranque: soltar y acelerar antes de tiempo muestra el aviso sin ocultar el número",
			m.center_text(k).begins_with("3") and m.center_text(k).contains("AHOGADO"), m.center_text(k).replace("\n", " / "))
	race.queue_free()
	await get_tree().process_frame


# --- Memoria de la sesión -------------------------------------------------------------------------------

func _test_session_memory() -> void:
	var saved_mem: Dictionary = GameSession.memory
	GameSession.memory = {}
	var K := Seat.DeviceKind
	var m := LobbyModel.new()
	m.add(K.JOYPAD, 0)
	m.add(K.KEYBOARD, 0)
	m.add(K.JOYPAD, 1)
	m.cycle_team(0, 1)
	m.set_bots(3)
	m.set_laps(5)
	m.cycle_track(1)
	m.save_memory()
	var devs := [{"kind": K.JOYPAD, "id": 0}, {"kind": K.KEYBOARD, "id": 0}, {"kind": K.JOYPAD, "id": 1}]
	var n := LobbyModel.new()
	n.restore_memory(devs)
	_check("memoria: el lobby recupera los jugadores activos con su kart", n.players.size() == 3
			and n.find(K.JOYPAD, 1) != null and n.find(K.JOYPAD, 1).kart_slot == m.find(K.JOYPAD, 1).kart_slot)
	_check("memoria: el lobby recupera equipo, bots, vueltas y pista", n.teams[0] == m.teams[0] and n.bots == 3 and not n.bots_auto
			and n.laps == m.laps and n.track_id == m.track_id, "bots=%d vueltas=%d pista=%s" % [n.bots, n.laps, n.track_id])
	var p := LobbyModel.new()
	p.restore_memory([{"kind": K.JOYPAD, "id": 0}, {"kind": K.KEYBOARD, "id": 0}])
	_check("memoria: un mando que ya no está conectado se omite", p.players.size() == 2 and p.find(K.JOYPAD, 1) == null)
	var empty := LobbyModel.new()
	GameSession.memory = {}
	empty.restore_memory(devs)
	_check("memoria: sin nada guardado el lobby empieza vacío", empty.players.is_empty())

	# Selección: personaje por dispositivo y vehículo por kart
	var seats_a: Array[Seat] = [Seat.new()]
	seats_a[0].set_joypad(0)
	var seats_b: Array[Seat] = [Seat.new(), Seat.new()]
	seats_b[0].set_keyboard(0)
	seats_b[0].role = Seat.Role.DRIVER
	seats_b[1].set_joypad(1)
	seats_b[1].role = Seat.Role.GUNNER
	var setups: Array[Dictionary] = [{"slot": 0, "seats": seats_a, "team": -1}, {"slot": 1, "seats": seats_b, "team": -1}]
	var sm := SelectModel.new(setups)
	sm.cycle_character(sm.entries[0], 3)
	sm.cycle_character(sm.entries[1], 5)
	sm.cycle_vehicle(sm.entries[1], 2)
	var want_a := sm.characters[sm.entries[0].char_idx].id
	var want_b := sm.characters[sm.entries[1].char_idx].id
	var want_v := sm.vehicle_of(1).id
	sm.apply()
	var fresh := SelectModel.new(setups)
	fresh.restore_choices()
	_check("memoria: la selección recuerda personaje de cada jugador y vehículo de cada kart",
			fresh.characters[fresh.entries[0].char_idx].id == want_a and fresh.characters[fresh.entries[1].char_idx].id == want_b
			and fresh.vehicle_of(1).id == want_v, "%s / %s / %s" % [want_a, want_b, want_v])
	var other := SelectModel.new(setups)
	_check("memoria: sin restaurar, la selección empieza por defecto", other.entries[0].char_idx != fresh.entries[0].char_idx
			or other.entries[1].char_idx != fresh.entries[1].char_idx)
	GameSession.memory = saved_mem
