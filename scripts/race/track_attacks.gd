class_name TrackAttacks
extends Node3D
## Ataques de la pista que caen del cielo: lluvia de meteoritos (feature "meteor_rain": zona donde cada "every" segundos
## cae uno en un punto al azar) y mercenarios (feature "mercenary": desde la orilla disparan un misil hacia donde va a
## estar el kart más cercano). Siempre se marca antes el punto de impacto en el suelo. Los meteoritos salen de la hora de
## carrera (todos los equipos ven los mismos); cada equipo resuelve los golpes sobre sus karts.

const METEOR_WARN := 1.8       ## s desde que aparece la marca hasta el impacto
const METEOR_R := 3.8
const MISSILE_TIME := 1.35
const MISSILE_R := 4.0
const MERC_RANGE := 95.0       ## m: disparan si hay un kart a esta distancia por la pista
const AFTERMATH := 0.45

class Strike:
	var key := ""
	var point := Vector3.ZERO
	var s := 0.0
	var lat := 0.0
	var start := 0.0
	var flight := 1.8
	var radius := 3.8
	var from := Vector3.ZERO
	var node: Node3D
	var shot: Node3D
	var mark: MeshInstance3D
	var done := false


var circuit: Circuit
var manager: RaceManager
var strikes := {}        ## clave -> Strike en curso
var hits := 0
var impacts := 0
var _mercs: Array[Dictionary] = []
var _rain: Array[Dictionary] = []


func setup(c: Circuit, m: RaceManager) -> void:
	circuit = c
	manager = m
	add_to_group("track_attacks")
	for d in c.rain_defs:
		var s0 := float(d["f"]) * c.count * c.step
		_rain.append({"s0": s0, "len": float(d.get("len", 150.0)), "every": maxf(float(d.get("every", 1.0)), 0.3)})
	for d in c.merc_defs:
		var s := float(d["f"]) * c.count * c.step
		var side := signf(float(d.get("lat", 1.0)))
		var base := c.point_at(s) + c.right_at(s) * side * (c.road_half_width + 3.2)
		_mercs.append({"s": s, "pos": base, "period": float(d.get("period", 3.6)), "phase": float(d.get("phase", 0.0)), "last": -1})
		_build_merc(base, c.point_at(s) - base)


func _physics_process(_delta: float) -> void:
	if circuit == null or manager == null:
		return
	var t := manager.race_time
	if manager.state == RaceManager.State.RACING:
		_spawn_meteors(t)
		_fire_mercs(t)
	for key in strikes.keys():
		_update_strike(strikes[key], t)


func _spawn_meteors(t: float) -> void:
	for z in _rain.size():
		var r := _rain[z]
		var every: float = r["every"]
		var n := int(floor(t / every))
		var key := "meteor%d_%d" % [z, n]
		if strikes.has(key):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var s: float = float(r["s0"]) + rng.randf() * float(r["len"])
		var lat := rng.randf_range(-(circuit.road_half_width - 2.0), circuit.road_half_width - 2.0)
		var st := Strike.new()
		st.key = key
		st.s = s
		st.lat = lat
		st.point = circuit.point_at(s) + circuit.right_at(s) * lat
		st.start = n * every
		st.flight = METEOR_WARN
		st.radius = METEOR_R
		st.from = st.point + Vector3(rng.randf_range(-14.0, 14.0), 48.0, rng.randf_range(-14.0, 14.0))
		_launch(st, true)


func _fire_mercs(t: float) -> void:
	for i in _mercs.size():
		var m := _mercs[i]
		var period: float = m["period"]
		var n := int(floor(t / period + float(m["phase"])))
		if n == int(m["last"]):
			continue
		m["last"] = n
		var target: Kart = null
		var best := MERC_RANGE
		for r in manager.racers:
			if r.finished or r.eliminated or r.kart == null or r.kart.sphere == null:
				continue
			var dist := r.kart.sphere.global_position.distance_to(m["pos"])
			if dist < best:
				best = dist
				target = r.kart
		if target == null:
			continue
		# apunta a donde estará (con algo de error), sin salirse de la calzada
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("merc%d_%d" % [i, n])
		var guess := target.sphere.global_position + target.sphere.linear_velocity * MISSILE_TIME * rng.randf_range(0.75, 1.05)
		var idx := circuit.nearest_global(guess)
		var lat := clampf((guess - circuit.points[idx]).dot(circuit.rights[idx]), -(circuit.road_half_width - 1.5), circuit.road_half_width - 1.5)
		var st := Strike.new()
		st.key = "merc%d_%d" % [i, n]
		st.s = idx * circuit.step
		st.lat = lat
		st.point = circuit.points[idx] + circuit.rights[idx] * lat
		st.start = t
		st.flight = MISSILE_TIME
		st.radius = MISSILE_R
		st.from = (m["pos"] as Vector3) + Vector3.UP * 3.0
		_launch(st, false)


func _flat(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _launch(st: Strike, meteor: bool) -> void:
	st.node = Node3D.new()
	add_child(st.node)
	var disc := CylinderMesh.new()
	disc.top_radius = st.radius
	disc.bottom_radius = st.radius
	disc.height = 0.08
	st.mark = _mi(st.node, disc, _flat(Color(1.0, 0.2, 0.05), 0.4))
	st.mark.global_position = st.point + Vector3.UP * 0.14
	st.shot = Node3D.new()
	st.node.add_child(st.shot)
	if meteor:
		var rock := SphereMesh.new()
		rock.radius = 1.5
		rock.height = 2.7
		rock.radial_segments = 7
		rock.rings = 3
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color(0.4, 0.2, 0.15)
		stone.emission_enabled = true
		stone.emission = Color(0.6, 0.2, 0.05)
		_mi(st.shot, rock, stone)
	else:
		var body := CylinderMesh.new()
		body.top_radius = 0.28
		body.bottom_radius = 0.28
		body.height = 1.7
		_mi(st.shot, body, _flat(Color(0.3, 0.34, 0.25), 1.0), Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
		var tip := CylinderMesh.new()
		tip.top_radius = 0.0
		tip.bottom_radius = 0.3
		tip.height = 0.6
		_mi(st.shot, tip, _flat(Color(0.9, 0.15, 0.1), 1.0), Vector3(0, 0, -1.15), Vector3(-PI * 0.5, 0, 0))
	var fire := FlameJet.make_fire(0.9 if meteor else 0.5, 24, 0.5, 2.0, 0.5, 1.0, 1.8)
	fire.direction = Vector3.UP
	st.shot.add_child(fire)
	fire.emitting = true
	st.shot.global_position = st.from
	strikes[st.key] = st


func _update_strike(st: Strike, t: float) -> void:
	var k := (t - st.start) / st.flight
	if not st.done:
		var u := clampf(k, 0.0, 1.0)
		var pos := st.from.lerp(st.point, u)
		if st.key.begins_with("merc"):
			pos.y += sin(u * PI) * 6.0   # el misil hace un arco
		var dir := pos - st.shot.global_position
		if dir.length() > 0.05 and absf(dir.normalized().dot(Vector3.UP)) < 0.98:
			st.shot.look_at_from_position(pos, pos + dir, Vector3.UP)
		st.shot.global_position = pos
		st.mark.scale = Vector3.ONE * lerpf(0.35, 1.0, u)
		(st.mark.material_override as StandardMaterial3D).albedo_color.a = 0.25 + 0.4 * u + (0.2 if int(t * 10.0) % 2 == 0 else 0.0)
		if k >= 1.0:
			_impact(st)
	elif k >= 1.0 + AFTERMATH / st.flight:
		st.node.queue_free()
		strikes.erase(st.key)


func _impact(st: Strike) -> void:
	st.done = true
	impacts += 1
	st.shot.visible = false
	var mat := st.mark.material_override as StandardMaterial3D
	mat.albedo_color = Color(1.0, 0.75, 0.25, 0.75)
	st.mark.scale = Vector3(1.25, 14.0, 1.25)
	for r in manager.racers:
		var kart: Kart = r.kart
		if kart == null or kart.net_remote or kart.eliminated or kart.sphere == null:
			continue
		var d := kart.sphere.global_position - st.point
		if absf(d.y) < 4.0 and Vector2(d.x, d.z).length() < st.radius + 0.6:
			if kart.take_hit(null, EffectLibrary.get_effect(&"spin")) == Kart.HitResult.HIT:
				hits += 1
				kart.sphere.apply_central_impulse(Vector3(d.x, 0.0, d.z).normalized() * 6.0 * kart.sphere.mass)
		if r.is_human and d.length() < 45.0:
			AudioManager.play(&"explosion", 0.35)


## Puntos de impacto pendientes por delante (para que los bots los esquiven).
func upcoming(s: float, ahead: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for st: Strike in strikes.values():
		if st.done:
			continue
		var along := fposmod(st.s - s, circuit.length)
		if along > 2.0 and along < ahead:
			out.append({"id": st.key, "along": along, "lat": st.lat, "width": st.radius + 1.0})
	return out


## Puesto de un mercenario junto a la pista: barricada, soldado y lanzacohetes.
func _build_merc(base: Vector3, toward: Vector3) -> void:
	var b := MeshBuilder.new()
	var olive := Color(0.3, 0.34, 0.2)
	var dark := Color(0.12, 0.1, 0.09)
	b.box(Vector3(0, 0.7, -1.2), Vector3(3.4, 1.4, 0.8), Color(0.45, 0.34, 0.22))
	b.box(Vector3(0, 1.9, 0), Vector3(0.9, 1.3, 0.6), olive)
	b.box(Vector3(0, 2.85, 0), Vector3(0.55, 0.55, 0.55), Color(0.75, 0.55, 0.42))
	b.box(Vector3(0, 3.2, 0), Vector3(0.7, 0.25, 0.7), dark)
	for x in [-0.25, 0.25]:
		b.box(Vector3(x, 0.65, 0), Vector3(0.35, 1.3, 0.4), dark)
	b.box(Vector3(0.6, 2.65, -0.5), Vector3(0.45, 0.45, 2.4), Color(0.22, 0.26, 0.18))
	b.box(Vector3(0.6, 2.65, -1.8), Vector3(0.6, 0.6, 0.3), Color(0.9, 0.2, 0.1))
	b.box(Vector3(-1.9, 1.8, 0), Vector3(0.15, 3.6, 0.15), dark)
	b.box(Vector3(-1.35, 3.2, 0), Vector3(1.0, 0.7, 0.08), Color(0.75, 0.1, 0.05))
	var mi := b.build_instance()
	var flat := Vector3(toward.x, 0.0, toward.z).normalized()
	mi.transform = Transform3D(Basis.looking_at(flat, Vector3.UP), base)
	add_child(mi)
