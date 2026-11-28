extends Node
## Capturas del modo copa (docs/art/copa_*.png): selector, resultados y clasificación con equipos. Necesita render.

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	PlayerProfiles.use_path("user://shot_cups.json")
	var a := PlayerProfiles.create("Chilpo")
	GameSession.reset()
	GameSession.memory["cup_mode"] = true
	var sel: Control = load("res://scenes/menu/track_select.tscn").instantiate()
	add_child(sel)
	await get_tree().create_timer(0.5).timeout
	_save("copa_selector")
	sel.queue_free()
	GameSession.cup = CupRun.create(3)
	var s1: Array[Seat] = [Seat.new()]
	s1[0].profile_id = a
	var s2: Array[Seat] = [Seat.new()]
	s2[0].kind = Seat.DeviceKind.JOYPAD
	s2[0].device_id = 0
	GameSession.setups = [{"slot": 0, "seats": s1, "team": 0}, {"slot": 1, "seats": s2, "team": 1}]
	GameSession.bot_teams = [0, 1, 0, 1, 0, 1]
	GameSession.laps = 1
	var race: Node3D = load("res://scenes/race/race.tscn").instantiate()
	race.track_override = GameSession.cup.track_id()
	race.attach_player_input = false
	add_child(race)
	await get_tree().create_timer(1.0).timeout
	race.manager._end_race()
	await get_tree().create_timer(0.6).timeout
	_save("copa_resultados")
	race.results._t0 = 0
	race.results._activate(&"standings")
	await get_tree().create_timer(0.6).timeout
	_save("copa_clasificacion")
	# Premiación (última carrera de la copa) y estadísticas
	GameSession.cup.race_index = 3
	GameSession.cup.recorded = 3
	race.results._t0 = 0
	race.results._build_page(2)
	await get_tree().create_timer(4.6).timeout
	_save("copa_premiacion")
	race.queue_free()
	for t in ["01_costa", "02_neon", "11_cuarzo"]:
		PlayerProfiles.record_race(a, t, 1, 15, 81.0 + randf() * 20.0, {"character": &"drancr", "vehicle": &"azulon", "team_won": true})
	PlayerProfiles.record_cup_win(a, "Copa Titán")
	PlayerProfiles.assign(Seat.DeviceKind.KEYBOARD, 0, a)
	PlayerProfiles.create("Dran")
	var stats: Control = load("res://scenes/menu/stats.tscn").instantiate()
	add_child(stats)
	await get_tree().create_timer(0.6).timeout
	_save("estadisticas")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_cups.json"))
	get_tree().quit()


func _save(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://docs/art/%s.png" % name))
	print("Guardado ", name)
