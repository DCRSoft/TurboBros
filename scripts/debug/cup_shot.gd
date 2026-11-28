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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_cups.json"))
	get_tree().quit()


func _save(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://docs/art/%s.png" % name))
	print("Guardado ", name)
