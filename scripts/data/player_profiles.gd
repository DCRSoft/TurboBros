class_name PlayerProfiles
extends RefCounted
## Perfiles de jugador: cada quien crea su alias y se le guardan estadísticas (carreras, victorias, puntos y mejor tiempo por
## pista). Se guardan en user://profiles.json (solo en esta PC; no se sube a ningún sitio). Cada dispositivo (mando o teclado)
## recuerda el último perfil que usó. "" = invitado (sin perfil).

const MAX_ALIAS := 12
const MAX_PROFILES := 24

static var path := "user://profiles.json"
static var _data := {}
static var _loaded := false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {"profiles": [], "devices": {}, "last": ""}
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				for k in ["profiles", "devices", "last"]:
					if parsed.has(k):
						_data[k] = parsed[k]


static func _save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_data, "\t"))


## Pruebas: usa otro archivo y empieza de cero.
static func use_path(p: String) -> void:
	path = p
	_loaded = false
	_data = {}


static func all() -> Array:
	_ensure()
	return _data["profiles"]


static func find(id: String) -> Dictionary:
	for p in all():
		if p["id"] == id:
			return p
	return {}


static func alias_of(id: String) -> String:
	return str(find(id).get("alias", ""))


## Limpia un alias: letras (con acentos), números, espacio, guion y guion bajo; sin espacios repetidos; máx. MAX_ALIAS.
static func sanitize(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges():
		var c := String(ch)
		var ok := c == " " or c == "_" or c == "-" or c == "." or c.to_upper() != c.to_lower() or (c >= "0" and c <= "9")
		if ok and not (c == " " and out.ends_with(" ")):
			out += c
	return out.strip_edges().left(MAX_ALIAS).strip_edges()


static func is_taken(alias: String) -> bool:
	for p in all():
		if str(p["alias"]).to_lower() == alias.to_lower():
			return true
	return false


## Crea un perfil. Devuelve su id, o "" si el alias no es válido, ya existe o no caben más.
static func create(raw_alias: String) -> String:
	var alias := sanitize(raw_alias)
	if alias.length() < 2 or is_taken(alias) or all().size() >= MAX_PROFILES:
		return ""
	var id := "%08x" % (randi() ^ int(Time.get_ticks_usec()))
	all().append({"id": id, "alias": alias, "races": 0, "wins": 0, "podiums": 0, "points": 0, "best": {}})
	_save()
	return id


static func delete(id: String) -> void:
	var list := all()
	for i in list.size():
		if list[i]["id"] == id:
			list.remove_at(i)
			break
	for k in _data["devices"].keys():
		if _data["devices"][k] == id:
			_data["devices"][k] = ""
	if _data["last"] == id:
		_data["last"] = ""
	_save()


static func _key(kind: int, device_id: int) -> String:
	return "%d:%d" % [kind, device_id]


## Perfil que usó por última vez este dispositivo ("" = invitado).
static func device_profile(kind: int, device_id: int) -> String:
	_ensure()
	var id := str(_data["devices"].get(_key(kind, device_id), ""))
	return id if find(id).size() > 0 else ""


static func assign(kind: int, device_id: int, id: String) -> void:
	_ensure()
	_data["devices"][_key(kind, device_id)] = id
	if id != "":
		_data["last"] = id
	_save()


## Último perfil elegido en cualquier dispositivo (lo usa la sala en línea como nombre).
static func last_used() -> String:
	_ensure()
	var id := str(_data["last"])
	return id if find(id).size() > 0 else ""


## Anota el resultado de una carrera. time < 0 = no terminó.
static func record_race(id: String, track: String, place: int, points: int, time: float, extra := {}) -> void:
	var p := find(id)
	if p.is_empty():
		return
	_count(p, "track_wins", track, 1 if place == 1 else 0)
	_count(p, "characters", String(extra.get("character", "")), 1)
	_count(p, "vehicles", String(extra.get("vehicle", "")), 1)
	if extra.get("team_won", false):
		p["team_wins"] = int(p.get("team_wins", 0)) + 1
	p["races"] = int(p["races"]) + 1
	p["wins"] = int(p["wins"]) + (1 if place == 1 else 0)
	p["podiums"] = int(p["podiums"]) + (1 if place >= 1 and place <= 3 else 0)
	p["points"] = int(p["points"]) + points
	if time >= 0.0:
		var best: Dictionary = p["best"]
		if not best.has(track) or time < float(best[track]):
			best[track] = time
	_save()


static func _count(p: Dictionary, field: String, key: String, amount: int) -> void:
	if key == "" or amount <= 0:
		return
	var d: Dictionary = p.get(field, {})
	d[key] = int(d.get(key, 0)) + amount
	p[field] = d


## Anota una copa ganada (individual o como parte del equipo ganador).
static func record_cup_win(id: String, cup_name: String) -> void:
	var p := find(id)
	if p.is_empty():
		return
	_count(p, "cups", cup_name, 1)
	_save()


static func summary(id: String) -> String:
	var p := find(id)
	if p.is_empty():
		return "Sin estadísticas"
	return "%d carreras · %d victorias · %d pts" % [int(p["races"]), int(p["wins"]), int(p["points"])]
