class_name Scoreboard
extends RefCounted
## Marcador acumulado (de una copa o de toda la sesión): puntos por persona y por equipo. No se guarda en disco.
##
## Cada kart aporta una entrada: {"keys": [{"key", "name", "human"}], "team": int (-1 sin equipo), "points": int,
## "place": int}. Todas las personas del kart (conductor y artillero) reciben los mismos puntos, pero el equipo cuenta
## el kart una sola vez; los bots también suman para su equipo.

var people := {}   ## key -> {"name", "human", "team", "points", "wins", "races"}
var teams := {}    ## id de equipo -> puntos
var races := 0


func add_race(entries: Array) -> void:
	if entries.is_empty():
		return
	races += 1
	for e in entries:
		var team := int(e["team"])
		var pts := int(e["points"])
		if team >= 0:
			teams[team] = int(teams.get(team, 0)) + pts
		for k in e["keys"]:
			var key := String(k["key"])
			if not people.has(key):
				people[key] = {"key": key, "name": "", "human": false, "team": -1, "points": 0, "wins": 0, "races": 0}
			var p: Dictionary = people[key]
			p["name"] = k["name"]
			p["human"] = k["human"]
			p["team"] = team
			p["look"] = e.get("look", {})
			p["points"] += pts
			p["wins"] += 1 if int(e["place"]) == 1 else 0
			p["races"] += 1


## Personas de mayor a menor puntaje (desempate: más victorias y luego los humanos).
func ranked() -> Array:
	var out := people.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["points"] != b["points"]:
			return a["points"] > b["points"]
		if a["wins"] != b["wins"]:
			return a["wins"] > b["wins"]
		return a["human"] and not b["human"])
	return out


## [[id de equipo, puntos]] de mayor a menor.
func team_ranking() -> Array:
	var out := []
	for id in teams:
		out.append([id, teams[id]])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return out


## Equipos con la puntuación más alta (más de uno si hay empate).
func leading_teams() -> Array[int]:
	var rank := team_ranking()
	var out: Array[int] = []
	for r in rank:
		if r[1] == rank[0][1]:
			out.append(int(r[0]))
	return out


## Claves de las personas que ganan: los miembros del equipo ganador si se juega por equipos; si no, quien más puntos tenga.
func winner_keys() -> Array[String]:
	var out: Array[String] = []
	if not teams.is_empty():
		var top := leading_teams()
		for p in people.values():
			if top.has(int(p["team"])):
				out.append(String(p["key"]))
	elif not people.is_empty():
		out.append(String(ranked()[0]["key"]))
	return out


## ¿Merece la pena enseñar el marcador de la sesión? Con 2 o más personas, o jugando por equipos (aunque sea en solitario).
func worth_showing() -> bool:
	var humans := 0
	var in_team := false
	for p in people.values():
		if p["human"]:
			humans += 1
			in_team = in_team or int(p["team"]) >= 0
	return humans >= 2 or in_team


## Marcador a partir de los resultados de una carrera (RaceManager.results): las entradas de add_race.
static func entries_from(results: Array) -> Array:
	var out := []
	for r in results:
		var kart: Kart = r.get("kart") if is_instance_valid(r.get("kart")) else null
		if kart == null or kart.score_keys.is_empty():
			continue
		out.append({"keys": kart.score_keys, "team": int(r["team"]), "points": int(r["points"]), "place": int(r["place"]), "look": kart.look})
	return out
