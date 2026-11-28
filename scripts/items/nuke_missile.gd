class_name NukeMissile
extends Node3D
## El misil nuclear en vuelo: avanza por encima de la pista hasta alcanzar al líder y entonces cae sobre él. Mientras
## vuela avisa a su objetivo (Kart.nuke_alert = metros que faltan). En línea cada equipo resuelve el impacto sobre SUS karts.

const SHIELD := &"shield"
const ESCAPE := &"rocket"       ## potenciador largo de velocidad que permite escapar
const ESCAPE_RANGE := 90.0      ## el Cohete solo sirve si se activa con el misil ya así de cerca
const DIVE_RANGE := 35.0
const MAX_TIME := 25.0

static var active := 0          ## misiles en vuelo (no sale otro mientras haya uno)

enum Result { FLYING, HIT, BLOCKED, ESCAPED }

var data: ItemNuke
var owner_kart: Kart
var target: Kart
var result := Result.FLYING

var _circuit: Circuit
var _s := 0.0           ## distancia recorrida en la carrera (mismo sistema que Kart.race_progress)
var _t := 0.0
var _boom := 0.0
var _body: Node3D
var _flash: MeshInstance3D
var _trail: CPUParticles3D


func setup(d: ItemNuke, k: Kart) -> void:
	data = d
	owner_kart = k
	_s = k.race_progress


func _enter_tree() -> void:
	active += 1


func _exit_tree() -> void:
	active -= 1
	_clear_alert()


func _ready() -> void:
	_circuit = get_parent().get("circuit") as Circuit
	target = pick_target(owner_kart)
	global_position = owner_kart.sphere.global_position + Vector3.UP * 3.0
	_body = _build()
	add_child(_body)
	_trail = FlameJet.make_fire(0.7, 40, 0.5, 3.0, 1.0, 1.0, 2.0)
	_trail.direction = Vector3(0, 0, 1)
	_trail.emitting = true
	_body.add_child(_trail)
	AudioManager.play(&"boost", 0.6, 0.55)


## El rival mejor colocado (el primero; si lanza el primero, el que le sigue).
static func pick_target(from: Kart) -> Kart:
	var best: Kart = null
	for k in from.get_rivals():
		if k.get_parent() != from.get_parent():
			continue   # solo karts de esta misma carrera
		if best == null or k.race_position < best.race_position:
			best = k
	return best


## Radio de la onda expansiva: el 60 % del ancho de la pista.
func blast_radius() -> float:
	var width := _circuit.road_half_width * 2.0 if _circuit != null else 16.0
	return width * data.splash_width_frac


func _clear_alert() -> void:
	if target != null and is_instance_valid(target):
		target.nuke_alert = -1.0


func _physics_process(delta: float) -> void:
	if result != Result.FLYING:
		_boom -= delta
		_flash.scale = Vector3.ONE * lerpf(1.0, blast_radius(), 1.0 - clampf(_boom / 0.7, 0.0, 1.0))   # se ve hasta donde alcanza
		(_flash.material_override as StandardMaterial3D).albedo_color.a = clampf(_boom / 0.7, 0.0, 1.0) * 0.8
		if _boom <= 0.0:
			queue_free()
		return
	_t += delta
	if target == null or not is_instance_valid(target) or target.sphere == null or _t > MAX_TIME:
		_explode(Result.ESCAPED)
		return
	var tp := target.sphere.global_position
	var direct := global_position.distance_to(tp)
	var gap := maxf(target.race_progress - _s, 0.0)
	var remaining := minf(direct, gap + 8.0) if gap < DIVE_RANGE else maxf(gap, direct * 0.5)
	target.nuke_alert = remaining
	if not target.net_remote and target.fx.has(ESCAPE) and remaining < ESCAPE_RANGE and _t > 0.6:
		_explode(Result.ESCAPED)
		return
	var next: Vector3
	if _circuit != null and gap >= DIVE_RANGE:
		_s += data.speed * delta
		var along := _s
		next = global_position.lerp(_circuit.point_at(along) + Vector3.UP * 7.0, clampf(delta * 8.0, 0.0, 1.0))
	else:
		_s = maxf(_s, target.race_progress - DIVE_RANGE)
		var step := (data.speed * 0.85 + target.sphere.linear_velocity.length()) * delta
		next = global_position.move_toward(tp + Vector3.UP * 0.5, step)
	var dir := next - global_position
	if dir.length() > 0.05 and absf(dir.normalized().dot(Vector3.UP)) < 0.98:
		_body.look_at_from_position(next, next + dir, Vector3.UP)
	global_position = next
	_body.global_position = next
	if _t > 0.6 and global_position.distance_to(tp + Vector3.UP * 0.5) < 2.5:
		_explode(Result.BLOCKED if target.fx.has(SHIELD) else Result.HIT)


func _explode(r: Result) -> void:
	result = r
	_boom = 0.7
	_clear_alert()
	if _body != null:
		_body.visible = false
		_trail.emitting = false
	if r == Result.HIT and not target.net_remote:
		target.fx.clear()   # nada de lo que llevara encima lo protege
		target.fx.add(data.hit_effect)
		target.got_hit.emit(owner_kart)
		target.sphere.apply_central_impulse(Vector3.UP * 11.0 * target.sphere.mass)
	if r == Result.HIT or r == Result.BLOCKED:   # la onda alcanza a quien esté al lado
		for k in owner_kart.get_rivals():
			if k != target and k.sphere.global_position.distance_to(global_position) < blast_radius():
				k.take_hit(owner_kart, data.splash_effect)
	_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	_flash.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.7, 0.2, 0.8) if r != Result.ESCAPED else Color(0.7, 0.8, 1.0, 0.5)
	_flash.material_override = mat
	add_child(_flash)
	AudioManager.play(&"explosion", 0.8 if r != Result.ESCAPED else 0.3)


func _build() -> Node3D:
	var n := Node3D.new()
	var b := MeshBuilder.new()
	var green := Color(0.35, 0.45, 0.3)
	var yellow := Color(1.0, 0.85, 0.1)
	b.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
	b.cylinder(Vector3(0, 0, 0), 0.55, 0.55, 2.6, green, 10)
	b.cylinder(Vector3(0, 0.2, 0), 0.58, 0.58, 0.45, yellow, 10)
	b.cone(Vector3(0, 1.75, 0), 0.55, 0.9, Color(0.85, 0.15, 0.1), 10)
	for k in 4:
		var a := TAU * k / 4.0
		b.box(Vector3(cos(a) * 0.65, -1.1, sin(a) * 0.65), Vector3(0.5, 0.7, 0.1) if k % 2 == 0 else Vector3(0.1, 0.7, 0.5), yellow)
	b.pop()
	n.add_child(b.build_instance())
	return n
