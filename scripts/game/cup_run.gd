class_name CupRun
extends RefCounted
## Copa en curso: sus 4 pistas, por cuál va, el marcador de la copa y la alineación de bots (la misma en las 4 carreras).

var cup := 0
var race_index := 0
var board := Scoreboard.new()
var bots: Array[Dictionary] = []   ## [{"vehicle": id, "driver": id}] en orden; se fija en la primera carrera
var recorded := -1                 ## última carrera ya anotada (para no sumarla dos veces)


static func create(cup_index: int) -> CupRun:
	var c := CupRun.new()
	c.cup = cup_index
	return c


func title() -> String:
	return Cups.title(cup)


func track_id() -> StringName:
	var t := Cups.tracks(cup)
	return t[mini(race_index, t.size() - 1)].id


func is_last_race() -> bool:
	return race_index >= Cups.SIZE - 1


func finished() -> bool:
	return is_last_race() and recorded >= race_index


## Pasa a la siguiente carrera (solo si la actual ya se anotó). Devuelve false si no hay más.
func advance() -> bool:
	if is_last_race() or recorded < race_index:
		return false
	race_index += 1
	return true
