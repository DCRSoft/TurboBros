class_name TrackHazards
extends Node3D
## Obstáculos y zonas especiales de una pista (TrackData.features de tipo "obstacle" y "zone").
##
## Obstáculos: sólidos (frenan y rebotan) rock/barrel/pillar/crystal (fijos), cart (va y viene de lado a lado) y gear (brazo
## giratorio); peligrosos (hacen trompo) laser (barrera intermitente) y vent (chorro intermitente en el suelo). Estrella,
## La mina (mine) explota al pisarla y vuelve a armarse a los pocos segundos.
## fantasma y gigante los atraviesan. Se mueven según el tiempo de carrera, así que en línea todos los ven igual.
## Zonas: ice (resbala), water / conveyor (empujan a lo largo), wind (empuja de lado), toxic (frena), lowgrav (saltos largos)
## y dark (oscurece la vista). También fantasmas (ghost: cruzan flotando y ralentizan), flotadores (floatie) y
## portales (feature "portal"): quien entra sale más adelante conservando la velocidad.

const KART_R := 0.95
const BASE_GRAVITY := 2.0
const SOLID_BOUNCE := 0.45
const SOLID_KEEP := 0.7      ## fracción de velocidad que queda tras chocar
const RADIUS := {"rock": 1.5, "barrel": 1.0, "pillar": 1.15, "crystal": 1.2, "cart": 1.7, "gear": 0.9, "vent": 2.0, "laser": 0.5,
		"ghost": 1.5, "floatie": 1.5, "wreck": 1.8, "animal": 1.6, "buggy": 1.8, "meteor": 2.2, "mine": 1.3}
const MINE_REARM := 7.0
const DANGER: Array[String] = ["laser", "vent", "meteor"]
const MOVERS: Array[String] = ["cart", "ghost", "floatie", "animal", "buggy"]   ## van y vienen de lado a lado
const PORTAL_R := 3.4

class Obstacle:
	var kind := "rock"
	var s := 0.0          ## posición a lo largo de la pista (m)
	var lat := 0.0        ## centro lateral (m, + derecha)
	var amp := 0.0        ## vaivén lateral (cart) o largo del brazo (gear) o semiancho (laser)
	var period := 3.0
	var phase := 0.0      ## 0..1
	var node: Node3D
	var beam: Node3D      ## parte intermitente (láser / chorro)
	var alt := -1         ## >= 0: está en la ruta alterna de ese índice, en la fracción u
	var u := 0.5
	var spent := 0.0      ## mina ya explotada: segundos que faltan para que vuelva


var circuit: Circuit
var manager: RaceManager
var obstacles: Array[Obstacle] = []
var zones: Array[Dictionary] = []
var portals: Array[Dictionary] = []   ## {"s", "to_s", "lat"} (metros)
var portal_uses := 0
var _t := 0.0
var _cd := {}   ## "kart_id:obstáculo" -> s restantes
var _touched := {}   ## karts a los que esta clase les cambió la gravedad o el agarre


func setup(c: Circuit, m: RaceManager) -> void:
	circuit = c
	manager = m
	add_to_group("track_hazards")
	for d in c.obstacle_defs:
		var o := Obstacle.new()
		o.kind = String(d.get("kind", "rock"))
		o.s = float(d["f"]) * c.count * c.step
		var al := int(d.get("alt", -1))
		var half := c.alts[al].half if al >= 0 and al < c.alts.size() else c.road_half_width
		o.lat = float(d.get("lat", 0.0)) * half
		o.amp = float(d.get("amp", 0.0))
		o.period = maxf(float(d.get("period", 3.0)), 0.5)
		o.phase = float(d.get("phase", 0.0))
		o.alt = int(d.get("alt", -1))
		o.u = float(d.get("u", 0.5))
		if o.alt >= c.alts.size():
			continue
		o.node = _build_obstacle(o)
		add_child(o.node)
		obstacles.append(o)
	for d in c.portal_defs:
		var p := {"s": float(d["f"]) * c.count * c.step, "to_s": float(d["to"]) * c.count * c.step,
				"lat": float(d.get("lat", 0.0)) * c.road_half_width}
		portals.append(p)
		_build_portal(float(p["s"]), float(p["lat"]), Color(0.2, 0.95, 1.0))
		_build_portal(float(p["to_s"]), float(p["lat"]), Color(1.0, 0.35, 0.9))
	zones = c.zone_defs
	for z in zones:
		_build_zone(z)
	_place_all(0.0)


# --- Posiciones ------------------------------------------------------------------------------

func lateral_at(o: Obstacle, t: float) -> float:
	if MOVERS.has(o.kind):
		return o.lat + o.amp * sin(TAU * (t / o.period + o.phase))
	return o.lat


## ¿Está activo el láser / chorro en el instante t? (45 % del ciclo)
func is_active(o: Obstacle, t: float) -> bool:
	if not DANGER.has(o.kind):
		return true
	return fposmod(t / o.period + o.phase, 1.0) < 0.45


## Sentido de la marcha y derecha de la carretera donde está el obstáculo (principal o ruta alterna).
func forward_of(o: Obstacle) -> Vector3:
	if o.alt >= 0:
		var a := circuit.alts[o.alt]
		return a.tangents[clampi(int(o.u * a.count), 0, a.count - 1)]
	return circuit.tangent_at(o.s)


func right_of(o: Obstacle) -> Vector3:
	if o.alt >= 0:
		var a := circuit.alts[o.alt]
		return a.rights[clampi(int(o.u * a.count), 0, a.count - 1)]
	return circuit.right_at(o.s)


func world_pos(o: Obstacle, t: float) -> Vector3:
	var base := circuit.point_at(o.s)
	if o.alt >= 0:
		var a := circuit.alts[o.alt]
		base = a.points[clampi(int(o.u * a.count), 0, a.count - 1)]
	return base + right_of(o) * lateral_at(o, t)


## Extremos del brazo giratorio (gear) en el instante t.
func arm_ends(o: Obstacle, t: float) -> Array[Vector3]:
	var a := TAU * (t / o.period + o.phase)
	var dir := right_of(o) * cos(a) + forward_of(o) * sin(a)
	var c := world_pos(o, t)
	return [c - dir * o.amp, c + dir * o.amp]


func _place_all(t: float) -> void:
	for o in obstacles:
		var p := world_pos(o, t)
		var fwd := forward_of(o)
		fwd.y = 0.0
		o.node.global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), p)
		if o.kind == "mine":
			o.node.visible = o.spent <= 0.0
			o.beam.visible = fposmod(t * 2.0 + o.phase, 1.0) < 0.5   # luz que parpadea
		elif o.kind == "gear":
			o.node.rotate_object_local(Vector3.UP, -TAU * (t / o.period + o.phase))
		elif o.beam != null:
			var on := is_active(o, t)
			# aviso: parpadea un momento antes de encenderse
			var soon := not on and fposmod(t / o.period + o.phase, 1.0) > 0.85 and int(t * 12.0) % 2 == 0
			o.beam.visible = on or soon
			o.beam.scale = Vector3.ONE if on else Vector3(1.0, 0.25, 1.0)


# --- Física ------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if circuit == null or manager == null:
		return
	_t = manager.race_time
	for o in obstacles:
		o.spent = maxf(o.spent - delta, 0.0)
	_place_all(_t)
	for k in _cd.keys():
		_cd[k] -= delta
		if _cd[k] <= 0.0:
			_cd.erase(k)
	for r in manager.racers:
		var kart: Kart = r.kart
		if kart == null or kart.net_remote or kart.eliminated or kart.sphere == null:
			continue
		_apply_zones(kart, r.idx, delta)
		if manager.state != RaceManager.State.RACING:
			continue
		_apply_portals(kart)
		for i in obstacles.size():
			_collide(kart, obstacles[i], i)


func _through(kart: Kart) -> bool:
	return kart.fx.mods.ghost or kart.fx.mods.immune or kart.fx.mods.touch_hit


func _collide(kart: Kart, o: Obstacle, i: int) -> void:
	var p := kart.sphere.global_position
	var base := world_pos(o, _t)
	if absf(p.y - base.y) > 3.0 or Vector2(p.x - base.x, p.z - base.z).length() > maxf(o.amp, 3.0) + 4.0:
		return
	var key := "%d:%d" % [kart.get_instance_id(), i]
	if o.kind == "mine":
		if o.spent <= 0.0 and Vector2(p.x - base.x, p.z - base.z).length() < float(RADIUS["mine"]) + KART_R * 0.5:
			o.spent = MINE_REARM
			o.node.visible = false
			if kart.take_hit(null, EffectLibrary.get_effect(&"spin")) == Kart.HitResult.HIT:
				kart.sphere.apply_central_impulse(Vector3.UP * 5.0 * kart.sphere.mass)
			AudioManager.play(&"explosion", 0.45)
		return
	if DANGER.has(o.kind):
		if not is_active(o, _t) or _cd.has(key):
			return
		var hit := false
		if o.kind == "vent" or o.kind == "meteor":
			hit = Vector2(p.x - base.x, p.z - base.z).length() < float(RADIUS[o.kind])
		else:   # láser: barrera a lo ancho de semiancho amp
			var rel := p - base
			hit = absf(rel.dot(forward_of(o))) < 1.1 and absf(rel.dot(right_of(o))) < o.amp + 0.4
		if hit:
			_cd[key] = 5.0   # no encadenar trompos en el mismo sitio
			kart.take_hit(null, EffectLibrary.get_effect(&"spin"))
		return
	if _through(kart):
		return
	if o.kind == "ghost":   # no choca: te atraviesa y te deja helado un momento
		if not _cd.has(key) and Vector2(p.x - base.x, p.z - base.z).length() < float(RADIUS["ghost"]) + KART_R:
			_cd[key] = 3.0
			kart.take_hit(null, EffectLibrary.get_effect(&"slow"))
		return
	var center := base
	var rad := float(RADIUS.get(o.kind, 1.2))
	if o.kind == "gear":
		var ends := arm_ends(o, _t)
		center = Geometry3D.get_closest_point_to_segment(p, ends[0], ends[1])
	var n := Vector3(p.x - center.x, 0.0, p.z - center.z)
	var dist := n.length()
	if dist >= rad + KART_R:
		return
	n = n / dist if dist > 0.01 else -forward_of(o)
	var v := kart.sphere.linear_velocity
	var vn := v.dot(n)
	var nv := v
	if vn < 0.0:
		nv -= n * vn * (1.0 + SOLID_BOUNCE)
	if not _cd.has(key):
		_cd[key] = 0.45
		nv = Vector3(nv.x * SOLID_KEEP, nv.y, nv.z * SOLID_KEEP)
		kart.bump_t = Kart.BUMP_TIME
		if MOVERS.has(o.kind) or o.kind == "gear":
			nv += n * 5.0   # lo que se mueve además empuja
	nv += n * (rad + KART_R - dist) * 4.0   # separar para que no se atraviese
	kart.sphere.apply_central_impulse((nv - v) * kart.sphere.mass)


func portal_point(s: float, lat: float) -> Vector3:
	return circuit.point_at(s) + circuit.right_at(s) * lat


func _apply_portals(kart: Kart) -> void:
	var key := "%d:portal" % kart.get_instance_id()
	if _cd.has(key):
		return
	var p := kart.sphere.global_position
	for gate in portals:
		var a := portal_point(float(gate["s"]), float(gate["lat"]))
		if absf(p.y - a.y) > 3.0 or Vector2(p.x - a.x, p.z - a.z).length() > PORTAL_R:
			continue
		_cd[key] = 2.0
		portal_uses += 1
		var t := circuit.tangent_at(float(gate["to_s"]))
		t.y = 0.0
		t = t.normalized()
		var speed := maxf(Vector2(kart.sphere.linear_velocity.x, kart.sphere.linear_velocity.z).length(), 14.0)
		var out := portal_point(float(gate["to_s"]), float(gate["lat"])) + t * 2.0 + Vector3.UP * 0.8
		kart.set_motion_state(out, t * speed, atan2(-t.x, -t.z))
		var r := manager.get_racer(kart)
		if r != null:
			r.needs_resync = true   # el progreso salta con el kart
		return


func _build_portal(s: float, lat: float, color: Color) -> void:
	var n := Node3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = PORTAL_R - 0.55
	ring.outer_radius = PORTAL_R
	_part(n, ring, color, Vector3(0, PORTAL_R - 0.2, 0), Vector3(PI * 0.5, 0, 0), true)
	var disc := CylinderMesh.new()
	disc.top_radius = PORTAL_R - 0.5
	disc.bottom_radius = PORTAL_R - 0.5
	disc.height = 0.05
	_part(n, disc, color, Vector3(0, PORTAL_R - 0.2, 0), Vector3(PI * 0.5, 0, 0), true, 0.28)
	add_child(n)
	var fwd := circuit.tangent_at(s)
	fwd.y = 0.0
	n.global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), portal_point(s, lat))


func _in_zone(z: Dictionary, idx: int) -> bool:
	return idx >= int(z["i0"]) and idx <= int(z["i1"])


func _apply_zones(kart: Kart, idx: int, delta: float) -> void:
	var grip := 1.0
	var speed := 1.0
	var gravity := BASE_GRAVITY
	var dark := false
	var push := Vector3.ZERO
	for z in zones:
		if not _in_zone(z, idx):
			continue
		var force := float(z.get("push", 0.0))
		match String(z["kind"]):
			"ice": grip = 0.28
			"toxic": speed = 0.72
			"lowgrav": gravity = 0.85
			"dark": dark = true
			"water":
				push += circuit.tangents[idx] * (force if force != 0.0 else 9.0)
				grip = 0.7
			"conveyor": push += circuit.tangents[idx] * (force if force != 0.0 else 10.0)
			"wind": push += circuit.rights[idx] * (force if force != 0.0 else 11.0) * (0.6 + 0.4 * sin(_t * 2.2))
	if _through(kart) and not kart.fx.mods.touch_hit:
		speed = 1.0
	kart.zone_grip = grip
	kart.zone_speed = speed
	kart.zone_dark = dark
	if gravity != BASE_GRAVITY or _touched.has(kart.get_instance_id()):
		kart.sphere.gravity_scale = gravity
		if gravity == BASE_GRAVITY:
			_touched.erase(kart.get_instance_id())
		else:
			_touched[kart.get_instance_id()] = true
	if push != Vector3.ZERO and kart.grounded:
		kart.sphere.apply_central_impulse(push * delta * kart.sphere.mass)


# --- Bots -------------------------------------------------------------------------------------

## Obstáculos de la ruta alterna "ai" entre 1 y "ahead" metros por delante de su muestra k: [{"along", "lat", "width"}].
func upcoming_alt(ai: int, k: int, ahead: float, speed: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := circuit.alts[ai]
	var per := a.length / maxf(a.count - 1, 1)
	for o in obstacles:
		if o.alt != ai or o.spent > 0.0:
			continue
		var along := (o.u * a.count - k) * per
		if along < 1.0 or along > ahead:
			continue
		var eta := _t + along / maxf(speed, 8.0)
		if is_active(o, eta):
			out.append({"along": along, "lat": lateral_at(o, eta), "width": _bot_width(o)})
	return out


func _bot_width(o: Obstacle) -> float:
	if o.kind == "laser":
		return o.amp + 1.6
	if o.kind == "gear":
		return o.amp * 0.75 + 1.4
	return float(RADIUS.get(o.kind, 1.2)) + 1.6


## Obstáculos entre 2 y "ahead" metros por delante de la distancia s: [{"id", "along", "lat", "width"}]. Para láser y
## chorro solo si estarán encendidos cuando el kart llegue.
func upcoming(s: float, ahead: float, speed: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in obstacles.size():
		var o := obstacles[i]
		if o.alt >= 0 or o.spent > 0.0:
			continue
		var along := fposmod(o.s - s, circuit.length)
		if along < 2.0 or along > ahead:
			continue
		var eta := _t + along / maxf(speed, 8.0)
		if not is_active(o, eta):
			continue
		out.append({"id": i, "along": along, "lat": lateral_at(o, eta), "width": _bot_width(o)})
	return out


# --- Modelos --------------------------------------------------------------------------------

func _mat(color: Color, emissive := false, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.roughness = 0.75
	if emissive:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _part(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, rot := Vector3.ZERO, emissive := false, alpha := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color, emissive, alpha)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _cyl(top: float, bottom: float, h: float, sides := 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m


func _build_obstacle(o: Obstacle) -> Node3D:
	var n := Node3D.new()
	var yellow := Color(0.95, 0.75, 0.1)
	var dark := Color(0.12, 0.12, 0.14)
	match o.kind:
		"rock":
			var s := SphereMesh.new()
			s.radius = 1.5
			s.height = 2.4
			s.radial_segments = 7
			s.rings = 3
			_part(n, s, circuit.theme.rock, Vector3(0, 0.8, 0), Vector3(0.2, 0.7, 0.1))
		"barrel":
			_part(n, _cyl(0.85, 0.85, 1.8), Color(0.75, 0.2, 0.12), Vector3(0, 0.9, 0))
			for h in [0.45, 1.35]:
				_part(n, _cyl(0.9, 0.9, 0.18), yellow, Vector3(0, h, 0))
		"pillar":
			_part(n, _cyl(0.85, 1.05, 5.0, 8), circuit.theme.rock.lightened(0.15), Vector3(0, 2.5, 0))
			_part(n, _box(Vector3(2.4, 0.5, 2.4)), circuit.theme.rock.darkened(0.2), Vector3(0, 0.25, 0))
		"crystal":
			for c in [[Vector3(0, 1.4, 0), Vector3(0, 0, 0), 2.8], [Vector3(0.7, 0.8, 0.2), Vector3(0, 0, -0.5), 1.8], [Vector3(-0.6, 0.7, -0.3), Vector3(0.3, 0, 0.5), 1.5]]:
				_part(n, _cyl(0.0, 0.55, c[2], 5), circuit.theme.accent, c[0], c[1], true)
		"cart":
			_part(n, _box(Vector3(2.6, 1.2, 1.9)), Color(0.4, 0.28, 0.18), Vector3(0, 1.0, 0))
			_part(n, _box(Vector3(2.8, 0.25, 2.1)), dark, Vector3(0, 1.7, 0))
			_part(n, _box(Vector3(2.0, 0.6, 1.4)), circuit.theme.accent, Vector3(0, 2.0, 0), Vector3.ZERO, true)
			for x in [-0.9, 0.9]:
				for z in [-1.0, 1.0]:
					_part(n, _cyl(0.42, 0.42, 0.25), dark, Vector3(x, 0.42, z), Vector3(PI * 0.5, 0, 0))
		"gear":
			var brass := Color(0.78, 0.55, 0.18)
			_part(n, _cyl(1.3, 1.3, 1.4, 12), brass, Vector3(0, 0.7, 0))
			_part(n, _box(Vector3(o.amp * 2.0, 0.8, 0.9)), brass.darkened(0.15), Vector3(0, 0.75, 0))
			for x in [-1.0, 1.0]:
				_part(n, _box(Vector3(0.9, 1.1, 1.9)), brass.lightened(0.15), Vector3(x * (o.amp - 0.45), 0.75, 0))
			for k in 8:
				var a := TAU * k / 8.0
				_part(n, _box(Vector3(0.5, 0.5, 0.5)), brass.darkened(0.3), Vector3(cos(a) * 1.35, 1.45, sin(a) * 1.35), Vector3(0, -a, 0))
		"laser":
			for x in [-1.0, 1.0]:
				_part(n, _box(Vector3(0.6, 3.0, 0.6)), dark, Vector3(x * (o.amp + 0.3), 1.5, 0))
				_part(n, _box(Vector3(0.7, 0.4, 0.7)), Color(1.0, 0.2, 0.15), Vector3(x * (o.amp + 0.3), 3.1, 0), Vector3.ZERO, true)
			var beam := Node3D.new()
			n.add_child(beam)
			for h in [0.6, 1.4, 2.2]:
				_part(beam, _box(Vector3(o.amp * 2.0, 0.16, 0.16)), Color(1.0, 0.15, 0.1), Vector3(0, h, 0), Vector3.ZERO, true)
				_part(beam, _box(Vector3(o.amp * 2.0, 0.5, 0.05)), Color(1.0, 0.2, 0.1), Vector3(0, h, 0), Vector3.ZERO, true, 0.25)
			o.beam = beam
		"ghost":
			var sheet := Color(0.88, 0.95, 1.0)
			var head := SphereMesh.new()
			head.radius = 1.05
			head.height = 2.1
			head.radial_segments = 10
			head.rings = 5
			_part(n, head, sheet, Vector3(0, 2.1, 0), Vector3.ZERO, true, 0.65)
			_part(n, _cyl(1.05, 1.45, 1.6, 10), sheet, Vector3(0, 1.25, 0), Vector3.ZERO, true, 0.5)
			for x in [-0.4, 0.4]:
				_part(n, _box(Vector3(0.28, 0.45, 0.2)), Color(0.05, 0.05, 0.1), Vector3(x, 2.25, 0.97), Vector3.ZERO, true)
				_part(n, _box(Vector3(0.28, 0.45, 0.2)), Color(0.05, 0.05, 0.1), Vector3(x, 2.25, -0.97), Vector3.ZERO, true)
		"floatie":
			var tube := TorusMesh.new()
			tube.inner_radius = 0.7
			tube.outer_radius = 1.6
			_part(n, tube, Color(1.0, 0.35, 0.45), Vector3(0, 0.55, 0))
			for k in 4:
				var a := TAU * k / 4.0
				_part(n, _box(Vector3(0.55, 0.95, 0.55)), Color(1.0, 0.92, 0.3), Vector3(cos(a) * 1.15, 0.55, sin(a) * 1.15), Vector3(0, -a, 0))
		"wreck":
			var rust := Color(0.45, 0.24, 0.12)
			_part(n, _box(Vector3(3.0, 0.9, 1.9)), rust, Vector3(0, 0.75, 0), Vector3(0.06, 0.5, 0.12))
			_part(n, _box(Vector3(1.4, 0.8, 1.6)), rust.darkened(0.35), Vector3(-0.3, 1.5, 0), Vector3(0.1, 0.5, 0.2))
			for w in [Vector3(1.0, 0.35, 1.0), Vector3(-1.1, 0.35, -0.9), Vector3(1.4, 0.2, -1.2)]:
				_part(n, _cyl(0.42, 0.42, 0.3), dark, w, Vector3(PI * 0.5, 0.4, 0))
			_part(n, _cyl(0.06, 0.06, 2.2, 5), Color(0.6, 0.6, 0.62), Vector3(0.9, 1.9, -0.3), Vector3(0, 0, -0.5))
		"buggy":
			var paint := Color(0.55, 0.12, 0.08)
			_part(n, _box(Vector3(2.7, 0.8, 1.7)), paint, Vector3(0, 0.95, 0))
			_part(n, _box(Vector3(1.0, 0.7, 1.4)), dark, Vector3(-0.2, 1.65, 0))
			for k in 4:
				_part(n, _cyl(0.0, 0.22, 0.8, 5), Color(0.7, 0.7, 0.72), Vector3(-1.0 + k * 0.65, 1.7, 0.9), Vector3(0.7, 0, 0))
			for x in [-1.0, 1.0]:
				for z in [-0.95, 0.95]:
					_part(n, _cyl(0.55, 0.55, 0.38), dark, Vector3(x, 0.55, z), Vector3(PI * 0.5, 0, 0))
		"animal":
			var hide := Color(0.42, 0.4, 0.38)
			_part(n, _box(Vector3(2.4, 1.3, 1.3)), hide, Vector3(0, 1.35, 0))
			_part(n, _box(Vector3(0.9, 0.9, 1.0)), hide.darkened(0.1), Vector3(1.55, 1.35, 0))
			_part(n, _cyl(0.0, 0.18, 0.75, 6), Color(0.95, 0.92, 0.8), Vector3(2.05, 1.85, 0), Vector3(0, 0, -0.7))
			for x in [-0.85, 0.85]:
				for z in [-0.42, 0.42]:
					_part(n, _box(Vector3(0.36, 0.75, 0.36)), hide.darkened(0.25), Vector3(x, 0.37, z))
		"meteor":
			_part(n, _cyl(2.3, 2.5, 0.1, 14), Color(0.2, 0.05, 0.05), Vector3(0, 0.06, 0), Vector3.ZERO, true, 0.65)
			_part(n, _cyl(1.5, 1.5, 0.12, 14), Color(1.0, 0.35, 0.1), Vector3(0, 0.08, 0), Vector3.ZERO, true, 0.7)
			var fall := Node3D.new()
			n.add_child(fall)
			var stone := SphereMesh.new()
			stone.radius = 1.4
			stone.height = 2.5
			stone.radial_segments = 7
			stone.rings = 3
			_part(fall, stone, Color(0.35, 0.18, 0.14), Vector3(0, 1.5, 0), Vector3(0.4, 0.2, 0.1))
			_part(fall, _cyl(0.2, 1.3, 5.0, 8), Color(1.0, 0.6, 0.15), Vector3(0, 4.6, 0), Vector3.ZERO, true, 0.5)
			o.beam = fall
		"mine":
			_part(n, _cyl(1.15, 1.3, 0.35, 12), dark, Vector3(0, 0.18, 0))
			_part(n, _cyl(0.55, 0.75, 0.3, 10), Color(0.35, 0.36, 0.4), Vector3(0, 0.48, 0))
			for k in 6:
				var a := TAU * k / 6.0
				_part(n, _cyl(0.0, 0.16, 0.45, 5), yellow, Vector3(cos(a) * 0.95, 0.5, sin(a) * 0.95))
			var lamp := _part(n, _box(Vector3(0.45, 0.35, 0.45)), Color(1.0, 0.15, 0.1), Vector3(0, 0.8, 0), Vector3.ZERO, true)
			o.beam = lamp
		"vent":
			_part(n, _cyl(2.2, 2.4, 0.18, 14), dark, Vector3(0, 0.09, 0))
			_part(n, _cyl(1.6, 1.6, 0.2, 14), yellow.darkened(0.2), Vector3(0, 0.11, 0))
			var jet := Node3D.new()
			n.add_child(jet)
			_part(jet, _cyl(2.2, 1.3, 4.5, 10), Color(0.75, 1.0, 0.55), Vector3(0, 2.4, 0), Vector3.ZERO, true, 0.45)
			_part(jet, _cyl(1.1, 0.7, 3.4, 8), Color(1.0, 1.0, 0.85), Vector3(0, 1.8, 0), Vector3.ZERO, true, 0.65)
			o.beam = jet
	return n


## Cinta sobre el asfalto con color de la zona y flechas en el sentido del empuje.
func _build_zone(z: Dictionary) -> void:
	var kind := String(z["kind"])
	var col := {"ice": Color(0.7, 0.92, 1.0, 0.55), "water": Color(0.15, 0.55, 0.95, 0.55), "toxic": Color(0.4, 0.95, 0.1, 0.5),
			"conveyor": Color(0.12, 0.12, 0.14, 0.85), "wind": Color(0.9, 0.95, 1.0, 0.18), "lowgrav": Color(0.7, 0.4, 1.0, 0.25)}
	if not col.has(kind):
		return   # "dark" no pinta nada en el suelo
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var hw := circuit.road_half_width - 0.9
	var up := Vector3.UP * 0.1
	var force := float(z.get("push", 0.0))
	for i in range(int(z["i0"]), mini(int(z["i1"]), circuit.count - 1)):
		var j := i + 1
		var li := circuit.points[i] - circuit.rights[i] * hw + up
		var ri := circuit.points[i] + circuit.rights[i] * hw + up
		var lj := circuit.points[j] - circuit.rights[j] * hw + up
		var rj := circuit.points[j] + circuit.rights[j] * hw + up
		circuit._quad(verts, norms, cols, li, ri, rj, lj, Vector3.UP, col[kind])
		if (kind == "water" or kind == "conveyor" or kind == "wind") and i % 4 == 0:
			var dir := circuit.tangents[i] if kind != "wind" else circuit.rights[i]
			if force < 0.0:
				dir = -dir
			var side := Vector3.UP.cross(dir).normalized()
			var c := circuit.points[i] + up * 1.4
			var arrow := Color(1.0, 0.85, 0.25, 0.9) if kind == "conveyor" else Color(0.95, 0.98, 1.0, 0.75)
			circuit._tri(verts, norms, cols, c + dir * 1.8, c - dir * 0.6 - side * 1.6, c - dir * 0.6 + side * 1.6, Vector3.UP, arrow)
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
