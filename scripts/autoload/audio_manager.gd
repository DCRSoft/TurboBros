extends Node
## Sonido: efectos sintetizados (SfxLibrary) y motor de los karts humanos con tono según la velocidad.
## Los bots no suenan (CPU ligera y menos ruido). Volúmenes en user://settings.cfg, sección [audio].

const POOL_SIZE := 12
const SETTINGS_PATH := "user://settings.cfg"
const MUSIC_DIR := "res://assets/audio/music/"
const MUSIC_GAIN := 0.6          ## la música queda por debajo de los efectos aunque el volumen sea 100 %
const ENGINE_GAIN := 0.35        ## el motor queda muy por debajo del resto
const LAST_LAP_PITCH := 1.07     ## en la última vuelta la música sube de tono (y de tempo)
const VOICE_COOLDOWN := 1.3      ## s entre dos frases del mismo kart (una reacción más importante interrumpe)
const VOICE_PRIORITY := {&"cheer": 3, &"hurt": 2, &"taunt": 1, &"complain": 1, &"boost": 0, &"crash": 0}
const CRASH_DV := 7.0            ## m/s perdidos de golpe contra un muro u obstáculo para sonar como choque

var sfx_volume := 0.5     ## 0..1
var engine_volume := 0.2  ## 0..1 (0 = sin motor)
var music_volume := 0.4   ## 0..1 (0 = sin música)
var music_id: StringName = &""   ## música que suena (o la que sonará)
var music_ducked := false         ## true = bajada (menú de pausa)

var _pool: Array[AudioStreamPlayer] = []
var _engines: Array[Dictionary] = []   ## {"kart": Kart, "player": AudioStreamPlayer}
var _music: AudioStreamPlayer
var _music_tween: Tween
var _race: RaceManager
var _lap_check := 0.0
var _voices := {}        ## id del kart -> {"player", "until", "priority", "last"}
var voice_log: Array[String] = []   ## últimas frases ("personaje:tipo"), para las pruebas


func _ready() -> void:
	load_settings()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -60.0
	add_child(_music)
	_music.finished.connect(_on_music_finished)


func _process(delta: float) -> void:
	_update_last_lap(delta)
	var humans := maxi(_engines.size(), 1)
	for i in range(_engines.size() - 1, -1, -1):
		var e := _engines[i]
		var player: AudioStreamPlayer = e["player"]
		if not is_instance_valid(e["kart"]):  # el kart ya se liberó (se salió de la carrera)
			if is_instance_valid(player):
				player.queue_free()
			_engines.remove_at(i)
			continue
		var kart: Kart = e["kart"]
		var ratio := clampf(kart.get_speed_kmh() / (kart.stats.max_speed * 3.6), 0.0, 1.6)
		player.pitch_scale = 0.8 + ratio * 0.55 + (0.08 if kart.is_boosting() else 0.0)
		var vol := engine_volume * ENGINE_GAIN * (0.15 + 0.85 * minf(ratio, 1.0)) / sqrt(float(humans))   # casi mudo parado
		player.volume_db = linear_to_db(maxf(vol, 0.0001))


func play(name: StringName, volume := 1.0, pitch := 1.0) -> void:
	if sfx_volume <= 0.0:
		return
	var player: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			player = p
			break
	if player == null:
		player = _pool[0]  # sin huecos: reutiliza el más antiguo
	player.stream = SfxLibrary.get_stream(name)
	player.volume_db = linear_to_db(maxf(sfx_volume * volume, 0.0001))
	player.pitch_scale = pitch
	player.play()


## El kart "dice" algo: elige una de las 3 variantes (sin repetir la última) del conductor o de su acompañante.
## "puncher": habla quien golpea (el artillero o acompañante si lo hay).
func voice(kart: Kart, kind: StringName, volume := 1.0, puncher := false) -> bool:
	if sfx_volume <= 0.0 or kart == null or not is_instance_valid(kart) or kart.character == null:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	var key := kart.get_instance_id()
	var v: Dictionary = _voices.get(key, {})
	var priority: int = VOICE_PRIORITY.get(kind, 0)
	if not v.is_empty() and now < float(v["until"]) and priority <= int(v["priority"]):
		return false
	var who := kart.character
	var mate: StringName = kart.look.get("gunner", &"")
	if mate != &"" and (puncher or randf() < 0.5):
		who = DataCatalog.character(mate)
	var player: AudioStreamPlayer = v.get("player")
	if player == null or not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		add_child(player)
	var variant := randi() % VoiceLibrary.VARIANTS
	if variant == int(v.get("last", -1)):
		variant = (variant + 1) % VoiceLibrary.VARIANTS
	player.stream = VoiceLibrary.get_stream(who, kind, variant)
	player.volume_db = linear_to_db(maxf(sfx_volume * volume * 0.9, 0.0001))
	player.play()
	var wait := maxf(VOICE_COOLDOWN, player.stream.get_length())   # una grabación larga no se corta a media frase
	_voices[key] = {"player": player, "until": now + wait, "priority": priority, "last": variant}
	voice_log.append("%s:%s" % [who.id, kind])
	if voice_log.size() > 40:
		voice_log.pop_front()
	return true


## Reacciones que implican a cualquier kart: quien golpea a un rival lo celebra y el rival se queja.
func watch_karts(karts: Array) -> void:
	for k: Kart in karts:
		k.got_hit.connect(func(attacker: Kart) -> void:
			if attacker == null or attacker == k or not is_instance_valid(attacker) or not _is_attached(attacker):
				return
			voice(attacker, &"taunt", 0.9, true)
			if not _is_attached(k):
				play(&"punch", 0.45)
				voice(k, &"hurt", 0.6))


## ¿El efecto fastidia a quien lo recibe? (tinta, controles invertidos, frenazo, encogimiento...)
static func is_debuff(e: KartEffect) -> bool:
	return e.ink or e.steer_mult < 0.0 or e.speed_mult < 1.0 or e.scale_mult < 1.0 or e.accel_mult < 1.0 or e.grip_mult < 1.0


## Choque contra un muro u obstáculo: pierde mucha velocidad de un fotograma a otro.
func _physics_process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for e in _engines:
		if not is_instance_valid(e["kart"]) or (e["kart"] as Kart).sphere == null:
			continue
		var kart: Kart = e["kart"]
		if kart.eliminated:
			continue
		var v := kart.sphere.linear_velocity
		var flat := Vector2(v.x, v.z)
		var before: Vector2 = e.get("vel", flat)
		e["vel"] = flat
		if before.length() - flat.length() > CRASH_DV and flat.distance_to(before) > CRASH_DV and now > float(e.get("crash_until", 0.0)):
			e["crash_until"] = now + 0.6
			play(&"crash", clampf((before.length() - flat.length()) / 20.0, 0.25, 0.8))
			voice(kart, &"crash")


## Conecta los sonidos de un kart humano (y su motor).
func attach_kart(kart: Kart) -> void:
	kart.boost_started.connect(func(source: StringName, _d: float) -> void:
		if source != &"landing" and source != &"drift":
			play(&"boost", 0.4)
			voice(kart, &"boost", 0.8))
	kart.fx.started.connect(func(effect: KartEffect) -> void:
		if is_debuff(effect):
			play(&"debuff", 0.45)
			voice(kart, &"complain"))
	kart.drift_level_changed.connect(func(level: int) -> void:
		if level > 0:
			play(&"drift_tick", 0.3, 0.9 + level * 0.12))
	kart.landed.connect(func(_t: float) -> void: play(&"landing", 0.5))
	kart.got_hit.connect(func(_a: Kart) -> void:
		play(&"hit", 0.7)
		voice(kart, &"hurt"))
	kart.hit_landed.connect(func(_t: Kart) -> void:
		play(&"punch", 0.6)
		voice(kart, &"taunt", 1.0, true))
	for kind in VoiceLibrary.KINDS:   # las voces se generan antes de la carrera (sin tirones a media partida)
		for i in VoiceLibrary.VARIANTS:
			if kart.character != null:
				VoiceLibrary.get_stream(kart.character, kind, i)
	kart.guard_absorbed.connect(func() -> void: play(&"absorb", 0.6))
	kart.item_used.connect(func(_i: ItemData) -> void: play(&"use_item", 0.6))
	kart.item_changed.connect(func() -> void:
		if kart.is_rolling():
			play(&"pickup", 0.6))
	var engine := AudioStreamPlayer.new()
	engine.stream = SfxLibrary.get_stream(&"engine")
	engine.volume_db = linear_to_db(maxf(engine_volume * ENGINE_GAIN * 0.15, 0.0001))
	add_child(engine)
	engine.play()
	var entry := {"kart": kart, "player": engine}
	_engines.append(entry)
	kart.teleported.connect(func() -> void: entry.erase("vel"))   # reaparecer no es chocar


## Pitidos de la cuenta atrás y de la salida.
func attach_race(manager: RaceManager) -> void:
	_race = manager
	for v: Dictionary in _voices.values():
		if is_instance_valid(v["player"]):
			(v["player"] as AudioStreamPlayer).queue_free()
	_voices.clear()
	music_ducked = false
	stop_music(0.5)   # silencio durante la cuenta atrás; la música de la pista entra con la salida
	manager.countdown_beep.connect(func(_n: int) -> void: play(&"beep"))
	manager.race_started.connect(func() -> void:
		play(&"go")
		play_music(MUSIC_ALIAS.get(manager.circuit.theme.id, manager.circuit.theme.id)))
	manager.race_finished.connect(func(_r: Array) -> void:
		stop_engines()   # en los resultados no queda ningún motor sonando
		play_music(&"resultados", false))
	manager.kart_bumped.connect(func(a: Kart, b: Kart, strength: float) -> void:
		if _is_attached(a) or _is_attached(b):
			play(&"crash", clampf(strength / 18.0, 0.15, 0.6), 1.2)
			if strength > 4.0:
				voice(a if _is_attached(a) else b, &"crash"))
	manager.kart_finished.connect(func(k: Kart, place: int) -> void:
		if _is_attached(k):
			voice(k, &"cheer" if place <= 3 else &"complain"))
	manager.kart_eliminated.connect(func(k: Kart, _place: int) -> void:
		if _is_attached(k):
			voice(k, &"complain"))
	manager.pad_hit.connect(func(k: Kart) -> void:
		if _is_attached(k):
			play(&"pad", 0.5)
			voice(k, &"boost", 0.7))
	manager.launch_result.connect(func(k: Kart, factor: float) -> void:
		if factor < 0.0:
			play(&"stall", 0.7)
		elif factor > 0.5 and _is_attached(k):
			play(&"boost", 0.5))


# --- Música ----------------------------------------------------------------------------------

## Volumen lineal que debe tener ahora la música.
func _music_target() -> float:
	return music_volume * MUSIC_GAIN * (0.35 if music_ducked else 1.0)


## Temas sin bucle propio: usan el de un estilo parecido.
const MUSIC_ALIAS := {&"mina": &"neon", &"templo": &"bosque", &"canon": &"desierto", &"acueducto": &"costa", &"cloaca": &"industrial", &"castillo": &"volcan",
		&"orbital": &"alien", &"autopista": &"neon", &"mansion": &"volcan", &"parque": &"costa",
		&"musical": &"desierto", &"alpino": &"nieve", &"catacumbas": &"desierto", &"celeste": &"alien", &"mecanico": &"industrial",
		&"transcontinental": &"circuito", &"vertical": &"neon", &"archipielago": &"volcan", &"apocalipsis": &"industrial",
		&"sabana": &"desierto", &"fabrica": &"industrial", &"colapso": &"alien"}


## Pone la música "id" (assets/audio/music/<id>.wav u .ogg): baja la actual y entra la nueva con fundido.
## loop=false para la fanfarria de resultados (al acabar vuelve a la música de menú).
func play_music(id: StringName, loop := true) -> void:
	if id == music_id and _music.playing:
		return
	music_id = id
	if _music_tween != null:
		_music_tween.kill()
	if music_volume <= 0.0:
		_music.stop()
		return
	_music_tween = create_tween()
	if _music.playing:
		_music_tween.tween_property(_music, "volume_db", -50.0, 0.25)
	_music_tween.tween_callback(_start_music.bind(id, loop))
	_music_tween.tween_property(_music, "volume_db", linear_to_db(maxf(_music_target(), 0.0001)), 0.8)


func _start_music(id: StringName, loop: bool) -> void:
	var stream := _load_music(id, loop)
	if stream == null:
		_music.stop()
		return
	_music.stream = stream
	_music.pitch_scale = 1.0
	_music.volume_db = -50.0
	_music.play()


func _load_music(id: StringName, loop: bool) -> AudioStream:
	for ext in ["wav", "ogg"]:
		var path := "%s%s.%s" % [MUSIC_DIR, id, ext]
		if ResourceLoader.exists(path):
			var s := load(path)
			if s is AudioStreamWAV:
				var w := s as AudioStreamWAV
				w.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
				if loop:
					w.loop_begin = 0
					w.loop_end = int(w.get_length() * w.mix_rate)
			elif s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = loop
			return s
	return null


func stop_music(fade := 0.4) -> void:
	music_id = &""
	if _music_tween != null:
		_music_tween.kill()
	if not _music.playing:
		return
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -50.0, fade)
	_music_tween.tween_callback(_music.stop)


func ensure_menu_music() -> void:
	music_ducked = false
	if music_id != &"menu" and music_id != &"resultados":
		play_music(&"menu")


func is_music_playing() -> bool:
	return _music.playing


func music_pitch() -> float:
	return _music.pitch_scale


## Menú de pausa: la música baja (no se detiene).
func set_music_ducked(v: bool) -> void:
	music_ducked = v
	_apply_music_volume()


func _apply_music_volume() -> void:
	if _music_tween != null and _music_tween.is_running():
		return
	_music.volume_db = linear_to_db(maxf(_music_target(), 0.0001))


func _on_music_finished() -> void:
	if music_id == &"resultados":
		play_music(&"menu")


## Última vuelta de algún jugador humano: música más aguda y rápida.
func _update_last_lap(delta: float) -> void:
	if _race == null or not _music.playing or music_id == &"menu" or music_id == &"resultados":
		return
	_lap_check -= delta
	if _lap_check > 0.0:
		return
	_lap_check = 0.5
	var last := false
	if _race.laps > 1 and _race.state == RaceManager.State.RACING:
		for r in _race.racers:
			if r.is_human and not r.finished and _race.lap_of(r) >= _race.laps:
				last = true
	var target := LAST_LAP_PITCH if last else 1.0
	if target > _music.pitch_scale:
		play(&"lastlap", 0.5)   # aviso al empezar la última vuelta
	_music.pitch_scale = target


## ¿Es un kart humano con sonido (conectado con attach_kart)?
func _is_attached(kart: Kart) -> bool:
	for e in _engines:
		if e["kart"] == kart:
			return true
	return false


func stop_engines() -> void:
	for e in _engines:
		if is_instance_valid(e["player"]):
			(e["player"] as AudioStreamPlayer).queue_free()
	_engines.clear()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	save_settings()


func set_music_volume(v: float) -> void:
	music_volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	if music_volume <= 0.0:
		var keep := music_id
		stop_music(0.2)
		music_id = keep   # al volver a subir el volumen sigue la misma música
	elif not _music.playing and music_id != &"":
		var id := music_id
		music_id = &""
		play_music(id, id != &"resultados")
	else:
		_apply_music_volume()
	save_settings()


func set_engine_volume(v: float) -> void:
	engine_volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	save_settings()


func save_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # conserva la sección de gráficos
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "engine_volume", engine_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.5)), 0.0, 1.0)
	engine_volume = clampf(float(cfg.get_value("audio", "engine_volume", 0.2)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.4)), 0.0, 1.0)
