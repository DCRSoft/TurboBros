class_name SelectModel
extends RefCounted
## Lógica pura de la pantalla de selección: cada jugador (asiento) elige personaje; el vehículo lo elige el
## jugador solo o el conductor de cada kart. Calcula las estadísticas finales de cada kart al momento.

class Entry:
	var kart_index := 0
	var seat: Seat
	var char_idx := 0
	var ready := false
	var companion := -1   ## solo jugador solo: personaje que lo acompaña en el kart (-1 = va solo)

var entries: Array[Entry] = []
var kart_vehicle: Array[int] = []   ## índice de vehículo de cada kart
var vehicles: Array[VehicleData] = []
var characters: Array[CharacterData] = []
var setups: Array[Dictionary] = []


func _init(p_setups: Array[Dictionary], p_vehicles: Array[VehicleData] = [], p_characters: Array[CharacterData] = []) -> void:
	setups = p_setups
	vehicles = p_vehicles if not p_vehicles.is_empty() else DataCatalog.vehicles()
	characters = p_characters if not p_characters.is_empty() else DataCatalog.characters()
	for i in setups.size():
		kart_vehicle.append(i % vehicles.size())
		for seat in setups[i]["seats"]:
			var e := Entry.new()
			e.kart_index = i
			e.seat = seat
			e.char_idx = entries.size() % characters.size()
			entries.append(e)
	# En un kart de 2, el artillero empieza siendo la pareja de la portada del conductor (si la tiene)
	for i in setups.size():
		var drv: Entry = null
		var gun: Entry = null
		for e in entries:
			if e.kart_index == i:
				if e.seat.role == Seat.Role.GUNNER:
					gun = e
				else:
					drv = e
		if drv != null and gun != null:
			var partner := characters[drv.char_idx].partner
			for ci in characters.size():
				if partner != &"" and characters[ci].id == partner:
					gun.char_idx = ci


## Personaje por dispositivo y vehículo por kart (el del conductor/jugador solo) de la carrera anterior.
func restore_choices() -> void:
	var chars: Dictionary = GameSession.memory.get("chars", {})
	var vehs: Dictionary = GameSession.memory.get("vehicles", {})
	var mates: Dictionary = GameSession.memory.get("companions", {})
	for e in entries:
		var mate: String = mates.get(_dev_key(e.seat), "")
		if e.seat.role == Seat.Role.SOLO:
			for ci in characters.size():
				if String(characters[ci].id) == mate:
					e.companion = ci
		var cid: String = chars.get(_dev_key(e.seat), "")
		for ci in characters.size():
			if String(characters[ci].id) == cid:
				e.char_idx = ci
		if e.seat.role != Seat.Role.GUNNER:
			var vid: String = vehs.get(_dev_key(e.seat), "")
			for vi in vehicles.size():
				if String(vehicles[vi].id) == vid:
					kart_vehicle[e.kart_index] = vi


static func _dev_key(seat: Seat) -> String:
	return "%d:%d" % [int(seat.kind), seat.device_id]


func find_entry(kind: Seat.DeviceKind, device_id: int) -> Entry:
	for e in entries:
		if e.seat.kind == kind and e.seat.device_id == device_id:
			return e
	return null


func cycle_character(e: Entry, dir: int) -> void:
	if e.ready:
		return
	e.char_idx = posmod(e.char_idx + dir, characters.size())


## Jugador solo: sube o baja a un acompañante (empieza siendo su pareja de la portada). Devuelve true si cambió.
func toggle_companion(e: Entry) -> bool:
	if e.ready or e.seat.role != Seat.Role.SOLO:
		return false
	e.companion = -1 if e.companion >= 0 else default_companion(characters, e.char_idx)
	return true


func cycle_companion(e: Entry, dir: int) -> bool:
	if e.ready or e.companion < 0:
		return false
	e.companion = posmod(e.companion + dir, characters.size())
	return true


static func default_companion(list: Array[CharacterData], driver: int) -> int:
	var partner := list[driver].partner
	for ci in list.size():
		if partner != &"" and list[ci].id == partner:
			return ci
	return (driver + 1) % list.size()


## Solo el jugador solo o el conductor eligen vehículo. Devuelve true si cambió.
func cycle_vehicle(e: Entry, dir: int) -> bool:
	if e.ready or e.seat.role == Seat.Role.GUNNER:
		return false
	kart_vehicle[e.kart_index] = posmod(kart_vehicle[e.kart_index] + dir, vehicles.size())
	return true


func toggle_ready(e: Entry) -> void:
	e.ready = not e.ready


func unready(e: Entry) -> void:
	e.ready = false


func all_ready() -> bool:
	for e in entries:
		if not e.ready:
			return false
	return not entries.is_empty()


func vehicle_of(kart_index: int) -> VehicleData:
	return vehicles[kart_vehicle[kart_index]]


func _seat_entry(kart_index: int, gunner: bool) -> Entry:
	for e in entries:
		if e.kart_index == kart_index and (e.seat.role == Seat.Role.GUNNER) == gunner:
			return e
	return null


## Conductor (o jugador solo) y artillero de un kart.
func driver_character(kart_index: int) -> CharacterData:
	var e := _seat_entry(kart_index, false)
	return characters[e.char_idx] if e else null


func gunner_character(kart_index: int) -> CharacterData:
	var e := _seat_entry(kart_index, true)
	if e != null:
		return characters[e.char_idx]
	var solo := _seat_entry(kart_index, false)
	return characters[solo.companion] if solo != null and solo.companion >= 0 else null


func kart_delta(kart_index: int) -> StatDelta:
	return KartBuild.combine(vehicle_of(kart_index), driver_character(kart_index), gunner_character(kart_index))


## Texto de sinergia para el conductor/solo del kart ("" si no hay).
func synergy_text(kart_index: int) -> String:
	var v := vehicle_of(kart_index)
	var c := driver_character(kart_index)
	if c == null:
		return ""
	if c.likes.has(v.id):
		return "★ %s se siente a gusto en este vehículo" % c.display_name
	if c.dislikes.has(v.id):
		return "✗ %s no se lleva bien con este vehículo" % c.display_name
	return ""


## Guarda las elecciones en los setups (vehículo por kart) y en los asientos (personaje).
func apply() -> void:
	var chars: Dictionary = GameSession.memory.get("chars", {})
	var vehs: Dictionary = GameSession.memory.get("vehicles", {})
	var mates: Dictionary = GameSession.memory.get("companions", {})
	for i in setups.size():
		setups[i]["companion"] = &""
	for e in entries:
		if e.seat.role == Seat.Role.SOLO:
			var mate: StringName = characters[e.companion].id if e.companion >= 0 else &""
			setups[e.kart_index]["companion"] = mate
			mates[_dev_key(e.seat)] = String(mate)
		e.seat.character_id = characters[e.char_idx].id
		chars[_dev_key(e.seat)] = String(e.seat.character_id)
		if e.seat.role != Seat.Role.GUNNER:
			vehs[_dev_key(e.seat)] = String(vehicles[kart_vehicle[e.kart_index]].id)
	GameSession.memory["chars"] = chars
	GameSession.memory["vehicles"] = vehs
	GameSession.memory["companions"] = mates
	for i in setups.size():
		setups[i]["vehicle"] = vehicles[kart_vehicle[i]].id
