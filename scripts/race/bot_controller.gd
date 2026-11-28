class_name BotController
extends KartController
## Piloto automático: sigue la curva del circuito con un punto de mira, y según su perfil (BotProfile: dificultad +
## personalidad) toma la línea interior en curvas, derrapa y carga mini turbos, busca zonas de turbo y cajas de ítems,
## esquiva rampas y trampas, adelanta o embiste a otros karts, se equivoca de vez en cuando, ajusta su ritmo al de los
## humanos (ajuste dinámico) y usa ítems con reglas sencillas. Toma atajos con cierta probabilidad.
## CPU ligera: "piensa" a 20 Hz (cada 3.er tick) y escalona a los bots entre sí.

const THINK_EVERY := 3
const HELD_MAX := 10.0   ## s máx. que aguanta un ítem antes de usarlo sí o sí

var kart: Kart
var circuit: Circuit
var manager: RaceManager
var profile: BotProfile
var skill := 0.95        ## fracción de la velocidad máxima que se atreve a usar (sale del perfil)
var lane := 0.0          ## desplazamiento lateral base (m)
var _defend := false      ## toca defenderse de un misil nuclear
var _seen_obstacles := {}   ## id de obstáculo -> si este bot lo esquiva
var shortcut_chance := 0.6
var shortcuts_taken := 0  ## veces que ha tomado un atajo (diagnóstico)
var drifts_started := 0   ## derrapes que ha iniciado (diagnóstico)

var _idx := 0
var _idx_init := false
var _frame := 0
var _offset := 0
var _item_t := -1.0
var _held_for := 0.0
var _stuck_t := 0.0
var _stuck_count := 0
var _reverse_t := 0.0
var _lane_t := 0.0
var _ok_t := 0.0
var _lane_eff := 0.0      ## carril suavizado que se persigue de verdad
var _rng := RandomNumberGenerator.new()
var _alt: Circuit.Alt = null      ## atajo que sigue ahora (null = carretera principal)
var _alt_k := 0
var _alt_plan := {}               ## atajo -> decidido para esta pasada (true = lo toma)
var _alt_go := {}                 ## atajo -> lo que decidió (se conserva mientras pasa por la bifurcación)
var _alt_lane := 0.0              ## carril dentro del atajo (m)
# Derrape
var _drift_on := false
var _drift_dir := 0
var _drift_cd := 0.0
var _corner_plan := -1            ## -1 sin decidir, 0 no derrapar, 1 derrapar (por curva)
# Errores
var _slip_t := 0.0
var _slip_off := 0.0
var _slip_next := 0.0
# Ajuste dinámico
var _rubber := 0.0
var _rubber_t := 0.0
# Interacción
var _revenge: Kart = null
var _revenge_t := 0.0
var _melee_cd := 0.0
var _boxes: Array[Vector2] = []   ## (muestra, lateral) de cada caja de ítems
var _plan := {}                   ## decisiones por elemento de pista (zonas de turbo, rampas, cajas): clave -> bool
var _fwd_speed := 0.0


func setup(k: Kart, c: Circuit, m: RaceManager, bot_index: int) -> void:
	kart = k
	circuit = c
	manager = m
	_offset = bot_index % THINK_EVERY
	_rng.seed = 7919 * (bot_index + 1) + 13
	profile = BotProfile.create(GameSession.difficulty, k.character)
	skill = _rng.randf_range(profile.skill_min, profile.skill_max)
	shortcut_chance = profile.shortcut
	lane = _rng.randf_range(-0.4, 0.4) * c.road_half_width
	_lane_eff = lane
	_slip_next = _next_slip_time()
	for pos in c.item_box_positions():
		var i := c.nearest_global(pos)
		_boxes.append(Vector2(i, (pos - c.points[i]).dot(c.rights[i])))
	k.got_hit.connect(_on_got_hit)


func _on_got_hit(attacker: Kart) -> void:
	if attacker != null and is_instance_valid(attacker) and attacker != kart:
		_revenge = attacker
		_revenge_t = 12.0


func get_controls() -> KartControls:
	_frame += 1
	if kart != null and circuit != null and (_frame + _offset) % THINK_EVERY == 0:
		_think(THINK_EVERY / 60.0)
	return _controls


func _turn_at(j: int) -> float:
	if _alt != null:
		return _alt.turn[mini(_alt_k + j, _alt.count - 1)]
	return circuit.turn[circuit.wrap_index(_idx + j)]


func _think(dt: float) -> void:
	var pos := kart.sphere.global_position
	if not _idx_init or Vector2(pos.x - circuit.points[_idx].x, pos.z - circuit.points[_idx].z).length() > 25.0:
		_idx = circuit.nearest_global(pos)
		_idx_init = true
	else:
		_idx = circuit.nearest_index(pos, _idx, 8, 30)
	var vel := kart.sphere.linear_velocity
	var speed := vel.length()
	_fwd_speed = kart.forward_speed
	_controls.item = false
	_drift_cd = maxf(_drift_cd - dt, 0.0)
	_melee_cd = maxf(_melee_cd - dt, 0.0)
	_revenge_t = maxf(_revenge_t - dt, 0.0)
	if _revenge_t <= 0.0:
		_revenge = null
	if circuit.open and manager != null:
		var me := manager.get_racer(kart)
		if me != null and me.finished:   # pasada la meta se frena (la carretera se acaba)
			_controls.throttle = 0.0
			_controls.brake = 1.0 if kart.forward_speed > 1.0 else 0.0
			_controls.steer = 0.0
			return
	if kart.nuke_alert >= 0.0 and kart.nuke_alert < 70.0 and kart.held_item != null and not kart.is_rolling() \
			and (kart.held_item.id == &"shield" or kart.held_item.id == &"rocket") and _rng.randf() < profile.aware * 0.5:
		_controls.item_back = false
		_defend = true
	_update_shortcut(pos)
	_update_rubber(dt)

	# --- Curvas por delante (con signo: + = izquierda) ---
	var near := 0.0
	var far := 0.0
	for j in range(1, 13):
		near += _turn_at(j)
	for j in range(13, 25):
		far += _turn_at(j)
	var sharp := 0.0
	for j in range(1, 19):
		sharp += absf(_turn_at(j))

	# --- Carril deseado ---
	_lane_t -= dt
	var hw := circuit.road_half_width
	var lim := hw * 0.45
	if _lane_t <= 0.0:
		_lane_t = _rng.randf_range(2.5, 5.0)
		lane = clampf(lane + _rng.randf_range(-3.0, 3.0), -lim, lim)
	var want := lane
	# Línea de curva: por dentro cuanto más cerrada (los niveles altos la siguen más)
	var corner := -signf(near + far * 0.5) * clampf((absf(near) + absf(far) * 0.5) / 1.6, 0.0, 1.0) * hw * 0.55
	want = lerpf(want, corner, profile.line * 0.8)
	want = _element_lane(want)
	want = _rival_lane(pos, want)
	# Esquivar trampas (barreras sólidas, aceite, clavos, minas) que haya delante
	var dodge := _dodge_lane(pos)
	if not is_nan(dodge):
		want = lerpf(want, dodge, 0.85)
		_lane_t = 1.0
	want = _fork_lane(want)
	# Errores: de vez en cuando se desvía un rato
	_update_slip(dt)
	if _slip_t > 0.0:
		want += _slip_off
	want = clampf(want, -(hw - 2.2), hw - 2.2)
	_lane_eff = lerpf(_lane_eff, want, 0.4)

	# --- Dirección hacia el punto de mira ---
	var look := int(clampf(10.0 + speed * 0.7, 12.0, 34.0) / circuit.step)
	var ti := circuit.wrap_index(_idx + look)
	var target := circuit.points[ti] + circuit.rights[ti] * _lane_eff
	if _alt != null:
		var ak := mini(_alt_k + look, _alt.count - 1)
		_alt_lane = lerpf(_alt_lane, _alt_best_lane(speed), 0.5)
		target = _alt.points[ak] + _alt.rights[ak] * _alt_lane
	var fwd := kart.get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var to := target - pos
	to.y = 0.0
	var ang := fwd.signed_angle_to(to.normalized(), Vector3.UP)  # + = izquierda
	var steer := clampf(-ang * 2.0, -1.0, 1.0)

	# --- Velocidad deseada según la curvatura y el ajuste dinámico ---
	var eff_skill := skill * (1.0 + _rubber)
	if kart.is_bot:
		kart.pace = profile.pace * (1.0 + _rubber)
	var v_des := kart.stats.max_speed * kart.pace * eff_skill * lerpf(1.0, profile.corner, clampf(sharp / 2.2, 0.0, 1.0))
	if _alt != null and (_alt_k < 14 or _alt_k > _alt.count - 14) and _alt.height <= 0.0:
		v_des = minf(v_des, kart.stats.max_speed * 1.02)   # en las bocas de un atajo se entra con cuidado
	if _drift_on:
		v_des = INF   # derrapando no frena
	if kart.fx.mods.force_throttle:
		v_des = INF
	_controls.hit_left = false
	_controls.hit_right = false
	_controls.throttle = 0.0
	_controls.brake = 0.0
	if speed > v_des + 3.0:
		_controls.brake = 0.5
	elif speed < v_des:
		_controls.throttle = 1.0

	steer = _update_drift(steer, near, far, speed)
	_try_melee(pos)
	_unstick(dt, speed, steer)
	if _reverse_t > 0.0:
		_reverse_t -= dt
		_controls.throttle = 0.0
		_controls.brake = 1.0
		_controls.drift = false
		_drift_on = false
		steer = -steer
	_controls.steer = steer
	_think_items(dt)


# --- Derrape ----------------------------------------------------------------------------------

## Derrapa en las curvas cerradas (pulsa derrape con el stick hacia la curva, lo mantiene y lo suelta a la salida para el
## mini turbo). Devuelve el valor de dirección (en derrape se inclina hacia dentro).
func _update_drift(steer: float, near: float, _far: float, speed: float) -> float:
	var turn := absf(near)
	if _drift_on:
		var ended := turn < 0.22 or speed < 9.0 or _reverse_t > 0.0 or not (kart.drifting or kart.hop_active)
		if ended:
			_drift_on = false
			_drift_cd = 0.8
			_controls.drift = false   # soltar = mini turbo
			return steer
		_controls.drift = true
		return lerpf(steer, _drift_dir * 0.85, 0.55)
	_controls.drift = false
	if turn < 0.35:
		_corner_plan = -1   # curva terminada: la próxima se decide de nuevo
		return steer
	if _corner_plan < 0:
		_corner_plan = 1 if _rng.randf() < profile.drift * lerpf(0.7, 1.15, profile.risk) else 0
	if _corner_plan == 1 and turn > 0.7 and speed > 13.0 and _drift_cd <= 0.0 and kart.grounded and not kart.fx.mods.lock_control:
		_drift_on = true
		drifts_started += 1
		_drift_dir = -1 if near > 0.0 else 1   # curva a la izquierda (+) = stick negativo
		_controls.drift = true
		return _drift_dir * 0.9
	return steer


# --- Elementos de la pista y otros karts --------------------------------------------------------

## Ajusta el carril para pasar por zonas de turbo y cajas de ítems, y esquivar rampas (según el nivel).
func _element_lane(want: float) -> float:
	if _alt != null:
		return want
	var hw := circuit.road_half_width
	# Zonas de turbo en los próximos ~65 m
	for pad in circuit.pads:
		var pi: int = pad["i"]
		var ahead := posmod(pi - _idx, circuit.count)
		if ahead > 1 and ahead <= 22:
			var key := "p%d" % pi
			if not _plan.has(key):
				_plan[key] = _rng.randf() < profile.pads
			if _plan[key]:
				var lat := ((pad["pos"] as Vector3) - circuit.points[pi]).dot(circuit.rights[pi])
				return lerpf(want, lat, 0.9)
		elif ahead > 60 and _plan.has("p%d" % pi):
			_plan.erase("p%d" % pi)
	# Rampas: los niveles bajos las esquivan por un lado
	for rp in circuit.ramps:
		var ri: int = rp["i"]
		var ahead := posmod(ri - _idx, circuit.count)
		if ahead > 1 and ahead <= 18 and profile.level <= BotProfile.Level.NORMAL:
			var centre: float = float(rp["lat"]) * hw * 0.5
			return centre + (hw * 0.62 if centre <= 0.0 else -hw * 0.62)
	# Cajas de ítems: si no lleva ítem va a por la más cercana por delante
	if kart.held_item == null and not kart.is_rolling():
		var best := Vector2.ZERO
		var best_a := 999
		for b in _boxes:
			var ahead := posmod(int(b.x) - _idx, circuit.count)
			if ahead >= 3 and ahead <= 26 and ahead < best_a:
				best_a = ahead
				best = b
		if best_a < 999:
			var key := "b%d" % int(best.x)
			if not _plan.has(key):
				_plan[key] = _rng.randf() < profile.boxes
			if _plan[key]:
				return lerpf(want, best.y, 0.85)
	return want


## Adelantar / esquivar a los karts lentos que van delante y, si es agresivo, a veces seguir de frente para empujar.
func _rival_lane(pos: Vector3, want: float) -> float:
	if profile.aware <= 0.0:
		return want
	var fwd := kart.get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var my_speed := _fwd_speed
	var best_d := 15.0
	var best_lat := 0.0
	var found := false
	for rival in kart.get_rivals():
		var d := rival.sphere.global_position - pos
		d.y = 0.0
		var along := d.dot(fwd)
		var lat := d.dot(right)
		if along > 2.0 and along < best_d and absf(lat) < 2.6 and rival.forward_speed < my_speed + 2.0:
			best_d = along
			best_lat = lat
			found = true
	if not found:
		return want
	if profile.aggression > 0.7 and _rng.randf() < 0.35:
		return want
	if _rng.randf() > profile.aware:
		return want
	var hw := circuit.road_half_width
	var side := -1.0 if best_lat > 0.0 else 1.0   # hacia el lado con más hueco respecto al rival
	return clampf(_lane_eff + side * 3.8, -(hw - 2.2), hw - 2.2)


## Golpe lateral a un rival que tiene justo al lado (solo agresivos).
func _try_melee(pos: Vector3) -> void:
	if profile.aggression < 0.55 or _melee_cd > 0.0 or kart.held_item != null:
		return
	var fwd := kart.get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	for rival in kart.get_rivals():
		var d := rival.sphere.global_position - pos
		d.y = 0.0
		var along := d.dot(fwd)
		var lat := d.dot(right)
		if absf(along) < 2.2 and absf(lat) > 0.8 and absf(lat) < 3.2 and _rng.randf() < profile.aggression * 0.5:
			_controls.hit_left = lat < 0.0
			_controls.hit_right = lat > 0.0
			_melee_cd = 1.8
			return


# --- Errores y ajuste dinámico -------------------------------------------------------------------

func _next_slip_time() -> float:
	if profile.mistakes <= 0.01:
		return 1.0e9
	return _rng.randf_range(0.5, 1.5) * 60.0 / profile.mistakes


func _update_slip(dt: float) -> void:
	if _slip_t > 0.0:
		_slip_t -= dt
		return
	_slip_next -= dt
	if _slip_next <= 0.0 and manager != null and manager.state == RaceManager.State.RACING:
		_slip_t = _rng.randf_range(0.5, 1.1)
		_slip_off = _rng.randf_range(2.5, 5.5) * (1.0 if _rng.randf() < 0.5 else -1.0)
		_slip_next = _next_slip_time()


## Ajuste dinámico: si va muy por delante del mejor humano afloja un poco y si va muy por detrás aprieta (según el nivel).
func _update_rubber(dt: float) -> void:
	_rubber_t -= dt
	if _rubber_t > 0.0 or manager == null or profile.rubber <= 0.0:
		return
	_rubber_t = 0.5
	var me := manager.get_racer(kart)
	if me == null:
		return
	var best := -INF
	for r in manager.racers:
		if r.is_human and not r.finished:
			best = maxf(best, r.progress)
	if best == -INF:
		_rubber = 0.0
		return
	var gap := me.progress - best   # + = el bot va por delante del humano
	var f := 0.0
	var expert := profile.level == BotProfile.Level.EXPERT
	if gap > 40.0 and not expert:   # los expertos nunca esperan al jugador
		f = -clampf((gap - 40.0) / 160.0, 0.0, 1.0) * 0.10 * profile.rubber
	elif gap < -40.0:
		var push: float = [0.03, 0.05, 0.06, 0.07][profile.level]
		f = clampf((-gap - 40.0) / 140.0, 0.0, 1.0) * push
		# Expertos: si el jugador les saca más de un 25 % de recorrido (van por debajo del 75 %), aprietan más para no
		# quedar doblados, sin llegar a ser imbatibles.
		if expert and best > 300.0 and me.progress < best * 0.75:
			f = 0.14
	_rubber = f


# --- Atajos -----------------------------------------------------------------------------------------

## Atajos: a unos 90 m de la salida decide (una vez por pasada) si lo toma; al llegar lo sigue hasta el final.
func _update_shortcut(pos: Vector3) -> void:
	if _alt != null:
		var best := INF
		var bk := _alt_k
		for k in range(maxi(_alt_k - 2, 0), mini(_alt_k + 14, _alt.count)):
			var dx := pos.x - _alt.points[k].x
			var dz := pos.z - _alt.points[k].z
			var d := dx * dx + dz * dz
			if d < best:
				best = d
				bk = k
		_alt_k = bk
		if _alt_k >= _alt.count - 3 or best > 40.0 * 40.0:
			_alt = null   # llegó al final (o se salió del camino): vuelve a la carretera principal
		return
	for ai in circuit.alts.size():
		var a: Circuit.Alt = circuit.alts[ai]
		var ahead := posmod(a.ia - _idx, circuit.count)
		if ahead > 60 and ahead < circuit.count - 10:
			_alt_plan.erase(ai)
		elif ahead <= 30 and not _alt_plan.has(ai):
			var racer := manager.get_racer(kart) if manager != null else null
			var burned := racer != null and racer.respawns >= 2   # tras reaparecer dos veces va por lo seguro
			_alt_plan[ai] = not burned and _rng.randf() < shortcut_chance
			_alt_go[ai] = _alt_plan[ai]
		if _alt_plan.get(ai, false) and ahead <= 4:
			_alt = a
			_alt_k = 0
			shortcuts_taken += 1
			_alt_plan[ai] = false
			if manager != null:
				manager.bot_event.emit("%s toma el atajo" % _short_name(), kart)
			return


func _short_name() -> String:
	return kart.character.display_name if kart.character != null else kart.racer_name


## En una bifurcación con puente cada ruta tiene su mitad de la carretera: va a la que ha elegido.
func _fork_lane(want: float) -> float:
	if _alt != null:
		return want
	for ai in circuit.alts.size():
		var a: Circuit.Alt = circuit.alts[ai]
		if a.height <= 0.0:
			continue
		var rel := posmod(_idx - a.ia + 24, circuit.count)
		if rel <= 46 and _alt_go.has(ai):
			var hw := circuit.road_half_width
			return a.side * (hw - a.half) if _alt_go[ai] else -a.side * hw * 0.5
	return want


## Carril del atajo con más holgura respecto a sus obstáculos (cuanto más cerca está uno, más pesa).
func _alt_best_lane(speed: float) -> float:
	var ai := circuit.alts.find(_alt)
	var hz := get_tree().get_first_node_in_group("track_hazards") as TrackHazards
	if hz == null or ai < 0:
		return 0.0
	var near := hz.upcoming_alt(ai, _alt_k, 34.0, speed)
	if near.is_empty():
		return 0.0
	var lim := _alt.half - 1.8
	var best := _alt_lane
	var best_cost := INF
	for n in 9:
		var lane_try := -lim + lim * 0.25 * n
		var cost := absf(lane_try - _alt_lane) * 0.04 + absf(lane_try) * 0.01
		for ob in near:
			var over: float = float(ob["width"]) - absf(float(ob["lat"]) - lane_try)
			if over > 0.0:
				cost += over * clampf(1.3 - float(ob["along"]) / 34.0, 0.2, 1.3)
		if cost < best_cost:
			best_cost = cost
			best = lane_try
	if _rng.randf() > 0.35 + profile.aware * 0.65:
		return _alt_lane
	return best


## Carril al que desviarse para esquivar la trampa más cercana por delante (NAN = nada que esquivar).
func _dodge_lane(pos: Vector3) -> float:
	var fwd := kart.get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := circuit.rights[_idx]
	var lat_bot := (pos - circuit.points[_idx]).dot(right)
	var best := NAN
	var best_along := 30.0
	for node in get_tree().get_nodes_in_group("traps"):
		var t := node as Trap
		if t == null:
			continue
		var d := t.global_position - pos
		d.y = 0.0
		var along := d.dot(fwd)
		if along < 2.0 or along > best_along:
			continue
		var lat_trap := lat_bot + d.dot(right)
		var width := maxf(t.data.trigger_radius, 2.0) + 2.5
		if absf(lat_trap - _lane_eff) < width:
			best_along = along
			var limit := circuit.road_half_width - 2.0
			var side := lat_trap - width if lat_trap > 0.0 else lat_trap + width
			best = clampf(side, -limit, limit)
	# Obstáculos de la pista: cada bot los "ve" según su atención (los fáciles chocan más)
	var hz := get_tree().get_first_node_in_group("track_hazards") as TrackHazards
	if hz != null:
		var spd := kart.sphere.linear_velocity.length()
		for ob in hz.upcoming(circuit.raw_s(pos, _idx), 34.0, spd):
			var oid: int = ob["id"]
			if not _seen_obstacles.has(oid):
				_seen_obstacles[oid] = _rng.randf() < clampf(0.35 + profile.aware * 0.65, 0.0, 1.0)
			var along: float = ob["along"]
			var olat: float = ob["lat"]
			var owidth: float = ob["width"]
			if not _seen_obstacles[oid] or along > best_along or absf(olat - _lane_eff) >= owidth:
				continue
			best_along = along
			var lim := circuit.road_half_width - 2.0
			var go := olat - owidth if olat > _lane_eff else olat + owidth
			if absf(go) > lim:
				go = olat + owidth if olat <= 0.0 else olat - owidth
			best = clampf(go, -lim, lim)
	# Meteoritos y misiles que van a caer por delante
	var atk := get_tree().get_first_node_in_group("track_attacks") as TrackAttacks
	if atk != null:
		for ob in atk.upcoming(circuit.raw_s(pos, _idx), 55.0):
			var key: String = ob["id"]
			if not _seen_obstacles.has(key):
				_seen_obstacles[key] = _rng.randf() < profile.aware * 0.8
			var along: float = ob["along"]
			var olat: float = ob["lat"]
			var owidth: float = ob["width"]
			if _seen_obstacles[key] and along <= best_along + 25.0 and absf(olat - _lane_eff) < owidth:
				var lim := circuit.road_half_width - 2.0
				var go := olat - owidth if olat > _lane_eff else olat + owidth
				if absf(go) > lim:
					go = olat + owidth if olat <= 0.0 else olat - owidth
				best = clampf(go, -lim, lim)
	return best


func _unstick(dt: float, speed: float, _steer: float) -> void:
	var racing := manager == null or manager.state == RaceManager.State.RACING
	if racing and speed < 1.5 and _reverse_t <= 0.0 and not kart.fx.mods.lock_control and not kart.frozen:
		_stuck_t += dt
	else:
		_stuck_t = 0.0
	if speed > 8.0:
		_ok_t += dt
		if _ok_t > 3.0:
			_stuck_count = 0
	else:
		_ok_t = 0.0
	if _stuck_t > 1.2:
		_stuck_t = 0.0
		_stuck_count += 1
		if _stuck_count >= 3 and manager != null:
			_stuck_count = 0
			manager.respawn_kart(kart)
		else:
			_reverse_t = 0.9


# --- Ítems ----------------------------------------------------------------------------------------------

func _think_items(dt: float) -> void:
	if kart.held_item == null or kart.is_rolling():
		_item_t = -1.0
		_defend = false
		return
	if _defend:   # llega un misil nuclear: usa ya el escudo o el cohete
		_defend = false
		_controls.item = true
		return
	if kart.nuke_alert >= 0.0 and (kart.held_item.id == &"shield" or kart.held_item.id == &"rocket"):
		return   # lo guarda para el momento justo
	if _item_t < 0.0:
		_item_t = _rng.randf_range(0.6, 2.0) * profile.item_delay
		_held_for = 0.0
	_held_for += dt
	_item_t -= dt
	if _item_t > 0.0:
		return
	var it := kart.held_item
	var use := false
	var back := false
	var forced := _held_for > HELD_MAX
	var ahead := _nearest_rival(true, 55.0)
	var behind := _nearest_rival(false, 30.0)
	# Venganza: va a por quien lo golpeó (aunque no esté perfectamente alineado)
	if _revenge != null and is_instance_valid(_revenge):
		var dv := _revenge.sphere.global_position - kart.sphere.global_position
		if dv.length() < 45.0 and dv.dot(kart.get_forward()) > 0.0:
			ahead = _revenge

	if it is ItemSelfEffect:
		var defensive := _is_defensive(it as ItemSelfEffect)
		if defensive and profile.caution > 0.6 and not forced:
			# Los prudentes guardan escudos hasta que hacen falta: rival cerca por detrás o tras un golpe
			use = behind != null or _revenge != null or _held_for > 6.0
		else:
			use = true
	elif it is ItemChaos:
		var chaos := it as ItemChaos
		use = not kart.get_rivals().is_empty() and (chaos.target != ItemChaos.Target.AHEAD or kart.race_position > 1)
	elif it is ItemSwap:
		use = kart.race_position > 1
	elif it is ItemProjectile:
		var proj := it as ItemProjectile
		match proj.kind:
			ItemProjectile.Kind.SHOCKWAVE:
				use = _any_rival_within(13.0)
			ItemProjectile.Kind.BOMB:
				use = ahead != null and kart.sphere.global_position.distance_to(ahead.sphere.global_position) < 30.0
			_:
				use = ahead != null
		# Agresivos: tiran aunque no haya objetivo claro
		if not use and profile.aggression > 0.7 and _held_for > 2.5 and proj.kind != ItemProjectile.Kind.SHOCKWAVE:
			use = true
		if not use and behind != null and proj.kind != ItemProjectile.Kind.HOMING \
				and proj.kind != ItemProjectile.Kind.SHOCKWAVE:
			use = true
			back = true
		if not use and forced:
			use = true
	elif it is ItemNuke:
		use = kart.race_position > 1 or forced
	elif it is ItemFlame:
		var fl := it as ItemFlame
		var near_ahead := ahead != null and kart.sphere.global_position.distance_to(ahead.sphere.global_position) < fl.reach * 0.9
		var near_behind := behind != null and kart.sphere.global_position.distance_to(behind.sphere.global_position) < fl.reach * 0.9
		if near_ahead:
			use = true
		elif near_behind:
			use = true
			back = true
		elif forced:
			use = true
	elif it is ItemTrap:
		if behind != null:
			use = true
			back = true
		elif forced:
			use = true
			back = true
	else:
		use = true

	if use:
		_controls.item = true
		_controls.item_back = back
		_item_t = -1.0
		if ahead != null and not ahead.is_bot and manager != null and it is ItemProjectile and not back:
			manager.bot_event.emit("%s te apunta con %s" % [_short_name(), it.display_name], kart)
	else:
		_item_t = 0.5


## Ítems de autoprotección (escudo, orbitales, burbuja reflectante...).
func _is_defensive(it: ItemSelfEffect) -> bool:
	for e in it.effects:
		if e != null and (e.immune or e.guard_charges > 0 or e.reflect):
			return true
	return false


## Rival más cercano delante (ahead=true) o detrás, alineado con el kart (dentro de ~10 m laterales).
func _nearest_rival(ahead: bool, max_dist: float) -> Kart:
	var fwd := kart.get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var best: Kart = null
	var best_d := max_dist
	for rival in kart.get_rivals():
		var d := rival.sphere.global_position - kart.sphere.global_position
		d.y = 0.0
		var along := d.dot(fwd)
		var lat := absf(d.dot(right))
		if (along > 0.0) == ahead and absf(along) < best_d and lat < 10.0:
			best_d = absf(along)
			best = rival
	return best


func _any_rival_within(radius: float) -> bool:
	for rival in kart.get_rivals():
		if rival.sphere.global_position.distance_to(kart.sphere.global_position) < radius:
			return true
	return false
