class_name Kart
extends Node3D
## Kart arcade: una esfera RigidBody3D rueda y empuja; el modelo visual la sigue.
## Toda la lógica corre en _physics_process a 60 Hz (con interpolación visual).
## Lee SOLO KartControls (nunca hardware). Efectos temporales: ver KartEffects (fx). Ítems: ItemData.

signal landed(air_time: float)
signal hit_landed(target: Kart)
signal got_hit(attacker: Kart)
signal guard_absorbed
signal hop_started
signal drift_started(direction: int)
signal drift_level_changed(level: int)
signal boost_started(source: StringName, duration: float)
signal item_changed
signal item_used(item: ItemData)
signal teleported

## Resultado de recibir un ataque.
enum HitResult {
	HIT,        ## el efecto se aplicó
	ABSORBED,   ## lo absorbió una guardia (orbitales / trampa llevada atrás)
	REFLECTED,  ## la burbuja reflectante lo devuelve (proyectiles)
	BLOCKED,    ## inmune (escudo, estrella, gigante)
	IGNORED,    ## fantasma o compañero de equipo: no le afecta ni se detiene
}

const SPHERE_RADIUS := 0.5
const DRIFT_LEVEL_TIMES: Array[float] = [0.9, 1.8, 2.8]  ## segundos para nivel 1/2/3
const DRIFT_BOOST_TIMES: Array[float] = [0.6, 1.0, 1.5]
const DRIFT_COLOR_1 := Color(0.2, 0.5, 1.0)   ## azul
const DRIFT_COLOR_2 := Color(1.0, 0.55, 0.1)  ## naranja
const DRIFT_MIN_SPEED := 8.0
const DRIFT_START_WINDOW := 0.25
const HIT_COOLDOWN := 0.6
const SWING_TIME := 0.3
const HIT_RANGE_X := 3.2    ## alcance lateral del golpe (m)
const HIT_RANGE_Z := 2.2    ## tolerancia delante/detrás (m)
## Masa efectiva = peso^MASS_EXPONENT: acentúa la diferencia de peso (kart + personajes) en los choques entre karts.
const MASS_EXPONENT := 3.0
const BUMP_TIME := 0.4          ## tras un choque entre karts el agarre lateral baja para que el empujón no se corrija al instante
const HIT_IMPULSE := 9.0    ## m/s de empuje lateral a un kart de peso 1
const HOP_SPEED := 3.5      ## m/s hacia arriba al iniciar el derrape
const HOP_DURATION := 0.3   ## s mínimos antes de poder aterrizar y empezar a derrapar
const LANDING_MIN_AIR := 0.3
const LANDING_BOOST_TIME := 0.7
const BOOST_SPEED_MULT := 1.35
const OVERSPEED_DECAY := 10.0
const STEER_SMOOTHING := 9.0
const ROLL_TIME := 1.0      ## s de "ruleta" al recoger un ítem (se divide por stats.item_speed)
const USE_COOLDOWN := 0.35  ## s mínimos entre usos de ítem (se divide por stats.item_speed)
const TOUCH_HIT_RADIUS := 2.6
const SPIN_SPEED := 12.0    ## rad/s del giro visual

@export var stats: KartStats
@export var character: CharacterData
var controller: KartController

# Estado de conducción
var heading := 0.0
var grounded := false
var air_time := 0.0
var drifting := false
var drift_dir := 0       ## +1 derecha, -1 izquierda
var drift_time := 0.0
var drift_level := 0
var forward_speed := 0.0
var ground_normal := Vector3.UP
var hop_active := false  ## salto previo al derrape en curso
var look_back := false   ## el jugador mantiene "mirar atrás" (lo lee la cámara)

# Efectos, ítems y carrera
var fx := KartEffects.new()
var held_item: ItemData
var held_uses := 0
var race_progress := 0.0  ## lo actualiza la pista/carrera
var race_position := 1
var race_total := 1
var team := -1            ## -1 = sin equipo
var friendly_fire := false
var frozen := false       ## cuenta atrás: no responde a los controles
var is_bot := false
var racer_name := ""
var eliminated := false              ## fuera de la carrera (modo eliminación): invisible y sin colisiones
var race_clock := 0.0                ## tiempo de carrera (lo pone RaceManager)
var nuke_alert := -1.0               ## metros que le faltan al misil nuclear que busca a este kart (-1 = ninguno)
var pace := 1.0                      ## ritmo de los bots según la dificultad (1.0 para los jugadores)
var zone_grip := 1.0                 ## zonas de la pista (TrackHazards): agarre, velocidad máxima y oscuridad
var zone_speed := 1.0
var zone_dark := false
var alias := ""                      ## alias del jugador (perfil); vacío = bots / invitados
var profile_ids: Array[String] = []  ## perfiles locales que conducen este kart (para las estadísticas)
var score_keys: Array[Dictionary] = []  ## personas del kart para los marcadores (Scoreboard): {"key","name","human"}
var vehicle_id: StringName = &""
var look := {}                       ## {"vehicle","driver","gunner","color"} para la premiación de copa

# Multijugador en línea (ver NetSession / NetSync). Offline: net_id = -1 y net_remote = false.
var net_id := -1          ## índice del kart en la carrera (igual en todos los equipos)
var net_owner := 1        ## id de red del equipo que lo simula (los bots los simula el anfitrión)
var net_remote := false   ## marioneta: lo simula otro equipo; aquí solo se interpola su estado
var use_seq := 0          ## contador de usos de ítem (identifica proyectiles/trampas entre equipos)
var last_use_back := false
var _net_pos := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _net_heading := 0.0
var _net_age := 0.0

var _steer := 0.0
var _smooth_up := Vector3.UP
var _drift_prev := false
var _drift_press_window := 0.0
var _landing_window := 0.0
var _visual_drift := 0.0
var _hit_cd := 0.0
var _swing_t := 0.0
var _swing: Node3D          ## guante de boxeo del golpe lateral (del color del personaje)
var _swing_side := 1
var _glove_mat: StandardMaterial3D
var _hit_prev_l := false
var _hit_prev_r := false
var _hop_t := 0.0
var _hop_dir := 0
var _item_prev := false
var _roll_t := 0.0
var _item_cd := 0.0
var _roll_item: ItemData
var _spin_angle := 0.0
var bump_t := 0.0   ## tiempo restante de "empujón" por choque entre karts (lo pone RaceManager)
var _scale := 1.0
var _touch_cd := {}
var _fx_time := 0.0
var _bubble: MeshInstance3D
var _bubble_mat: StandardMaterial3D
var _orbs: Array[MeshInstance3D] = []
var _carry: MeshInstance3D
var _carry_item: ItemData
var _idle_controls := KartControls.new()
var _spark_mat: StandardMaterial3D
var _look: Node3D                    ## modelo 3D (vehículo + personajes)
var _blob: MeshInstance3D            ## sombra tipo blob (calidad baja: sin sombras reales)
static var _blob_texture: GradientTexture2D

@onready var sphere: RigidBody3D = $Sphere
@onready var ground_ray: RayCast3D = $Sphere/GroundRay
@onready var model: Node3D = $Model
@onready var body: Node3D = $Model/Body
@onready var chassis: MeshInstance3D = $Model/Body/Chassis
@onready var cabin: MeshInstance3D = $Model/Body/Cabin
@onready var sparks: Array[MeshInstance3D] = [$Model/Body/SparkL, $Model/Body/SparkR]


func _ready() -> void:
	if stats == null:
		stats = KartStats.new()
	if character == null:
		character = CharacterData.new()
	add_to_group("karts")
	_build_visual_extras()
	sphere.top_level = true
	sphere.global_position = global_position
	sphere.mass = stats.weight
	var f := -global_basis.z
	heading = atan2(-f.x, -f.z)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for s in sparks:
		s.material_override = _spark_mat
		s.visible = false
	var vis_fx := KartFx.new()   # partículas: chispas, humo, polvo, llama del turbo, golpes
	vis_fx.name = "KartFx"
	vis_fx.kart = self
	$Model.add_child(vis_fx)
	if controller == null:
		for c in get_children():
			if c is KartController:
				controller = c


func _build_visual_extras() -> void:
	if _blob_texture == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.0)])
		g.offsets = PackedFloat32Array([0.0, 1.0])
		_blob_texture = GradientTexture2D.new()
		_blob_texture.gradient = g
		_blob_texture.fill = GradientTexture2D.FILL_RADIAL
		_blob_texture.fill_from = Vector2(0.5, 0.5)
		_blob_texture.fill_to = Vector2(1.0, 0.5)
		_blob_texture.width = 64
		_blob_texture.height = 64
	_blob = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.6, 3.0)
	_blob.mesh = plane
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_mat.albedo_texture = _blob_texture
	blob_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blob.material_override = blob_mat
	_blob.top_level = true
	_blob.visible = false
	add_child(_blob)

	_swing = _make_glove()
	_swing.visible = false
	body.add_child(_swing)

	_bubble = MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 1.6
	bm.height = 3.2
	bm.radial_segments = 12
	bm.rings = 6
	_bubble.mesh = bm
	_bubble_mat = StandardMaterial3D.new()
	_bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bubble_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bubble.material_override = _bubble_mat
	_bubble.position.y = 0.6
	_bubble.visible = false
	body.add_child(_bubble)

	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.25
	orb_mesh.height = 0.5
	orb_mesh.radial_segments = 6
	orb_mesh.rings = 3
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.4, 0.9, 1.0)
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 3:
		var o := MeshInstance3D.new()
		o.mesh = orb_mesh
		o.material_override = orb_mat
		o.visible = false
		body.add_child(o)
		_orbs.append(o)

	_carry = MeshInstance3D.new()
	_carry.scale = Vector3.ONE * 0.6
	_carry.position = Vector3(0, 0.6, 1.5)
	_carry.visible = false
	body.add_child(_carry)


func _physics_process(delta: float) -> void:
	fx.tick(delta)
	bump_t = maxf(bump_t - delta, 0.0)
	if net_remote:
		_remote_step(delta)
		return
	var c: KartControls = controller.get_controls() if controller else _idle_controls
	look_back = c.look_back   # la cámara de este kart mira hacia atrás mientras se mantiene el botón
	if fx.mods.lock_control or frozen:
		c = _idle_controls
		hop_active = false
		_end_drift(false)
	_apply_modifiers_to_body()
	_update_ground(delta)
	var fwd := get_forward()
	forward_speed = sphere.linear_velocity.dot(fwd)
	_update_timers(delta)
	_update_drift(c, delta)
	_update_steering(c, delta)
	_apply_drive(c, delta)
	_update_items(c, delta)
	_update_hit(c)
	_update_touch_hits(delta)
	_update_model(delta)
	_update_effect_visuals(delta)
	global_position = sphere.global_position


# --- API pública -----------------------------------------------------------

func get_forward() -> Vector3:
	return (-model.global_basis.z).normalized()


## Posición/dirección ya interpoladas (para cámaras y HUD, que corren en _process).
func get_visual_position() -> Vector3:
	return get_global_transform_interpolated().origin


func get_visual_forward() -> Vector3:
	return -model.get_global_transform_interpolated().basis.z


func get_speed_kmh() -> float:
	return sphere.linear_velocity.length() * 3.6


## Hay un efecto de aceleración automática activo (turbo de derrape/aterrizaje, turbo de ítem, cohete).
func is_boosting() -> bool:
	return fx.mods.force_throttle


func get_rivals() -> Array[Kart]:
	var out: Array[Kart] = []
	for node in get_tree().get_nodes_in_group("karts"):
		var k := node as Kart
		if k != null and k != self and not k.eliminated:
			out.append(k)
	return out


## Sale de la carrera (eliminación): desaparece, no choca ni recibe ataques.
func eliminate() -> void:
	eliminated = true
	frozen = true
	held_item = null
	held_uses = 0
	nuke_alert = -1.0
	fx.clear()
	visible = false
	model.visible = false
	if sphere != null:
		sphere.collision_layer = 0
		sphere.collision_mask = 0
		sphere.linear_velocity = Vector3.ZERO
		sphere.set_deferred("freeze", true)
	item_changed.emit()


func get_drift_color(level: int) -> Color:
	match level:
		1: return DRIFT_COLOR_1
		2: return DRIFT_COLOR_2
		3: return character.get_final_drift_color()
	return Color.WHITE


func start_boost(source: StringName, duration: float, mult := BOOST_SPEED_MULT) -> void:
	fx.add(EffectLibrary.get_effect(&"boost"), duration, mult)
	boost_started.emit(source, duration)


## Aspecto 3D: vehículo + conductor (+ artillero) generados por código; sustituye al modelo básico.
func apply_look(vehicle: VehicleData, driver: CharacterData, gunner: CharacterData, body_color: Color) -> void:
	for n in [chassis, cabin, $Model/Body/WheelFL, $Model/Body/WheelFR, $Model/Body/WheelRL, $Model/Body/WheelRR]:
		(n as Node3D).visible = false
	if _look != null:
		_look.queue_free()
	_look = KartVisual.build(vehicle, driver, gunner, body_color)
	look = {"vehicle": vehicle.id, "driver": driver.id, "gunner": gunner.id if gunner != null else &"", "color": body_color}
	body.add_child(_look)
	var hitter := gunner if gunner != null else driver   # golpea el artillero; en karts solos, el conductor
	if hitter != null and _glove_mat != null:
		_glove_mat.albedo_color = hitter.color


## Guante de boxeo (apunta a +X): puño, pulgar, puño de tela y cordones. El color se pone en apply_look.
func _make_glove() -> Node3D:
	_glove_mat = StandardMaterial3D.new()
	_glove_mat.albedo_color = Color(0.9, 0.15, 0.15)
	_glove_mat.roughness = 0.45
	_glove_mat.emission_enabled = true
	_glove_mat.emission = Color(0.25, 0.05, 0.05)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.95, 0.92)
	var root := Node3D.new()
	var fist := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.34
	fm.height = 0.68
	fm.radial_segments = 14
	fm.rings = 8
	fist.mesh = fm
	fist.scale = Vector3(1.15, 0.95, 1.0)
	fist.material_override = _glove_mat
	root.add_child(fist)
	var thumb := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.13
	tm.height = 0.26
	tm.radial_segments = 8
	tm.rings = 4
	thumb.mesh = tm
	thumb.position = Vector3(0.16, 0.2, 0.26)
	thumb.material_override = _glove_mat
	root.add_child(thumb)
	var cuff := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.24
	cm.bottom_radius = 0.24
	cm.height = 0.3
	cm.radial_segments = 12
	cuff.mesh = cm
	cuff.rotation = Vector3(0.0, 0.0, PI * 0.5)
	cuff.position = Vector3(-0.42, 0.0, 0.0)
	cuff.material_override = white
	root.add_child(cuff)
	return root


## Color del personaje en la cabina del kart.
func set_accent_color(c: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	cabin.material_override = m


func set_body_color(c: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	chassis.material_override = m


## ¿Puede hacer daño a "other"? (equipos: sin fuego amigo por defecto).
func can_hurt(other: Kart) -> bool:
	if other == self:
		return true
	return friendly_fire or team < 0 or other.team != team


## Punto único de entrada de TODOS los ataques (proyectiles, trampas, golpes, caos).
## Orden: compañero/fantasma -> reflejo -> inmunidad -> guardias -> trampa trasera -> efecto.
func take_hit(attacker: Kart, effect: KartEffect) -> HitResult:
	if net_remote:
		return HitResult.IGNORED  # el equipo dueño de este kart resuelve sus propios impactos
	if attacker != null and not attacker.can_hurt(self):
		return HitResult.IGNORED
	if fx.mods.ghost:
		return HitResult.IGNORED
	if fx.mods.reflect:
		return HitResult.REFLECTED
	if fx.mods.immune:
		return HitResult.BLOCKED
	if fx.consume_guard():
		guard_absorbed.emit()
		return HitResult.ABSORBED
	if held_item != null and held_item.carried_guard:
		held_item = null
		held_uses = 0
		item_changed.emit()
		guard_absorbed.emit()
		return HitResult.ABSORBED
	if effect != null:
		fx.add(effect)
	got_hit.emit(attacker)
	return HitResult.HIT


## Golpe cuerpo a cuerpo (artillero / jugador solo): empuja y hace tropezar.
func receive_hit(dir: Vector3, attacker: Kart) -> void:
	if net_remote:
		NetSession.send_melee(self, dir, attacker)  # lo aplica el equipo dueño del kart golpeado
		return
	var res := take_hit(attacker, EffectLibrary.get_effect(&"stumble"))
	if res == HitResult.HIT:
		# Cambio de velocidad independiente de la masa de la víctima -> los pesados se mueven menos.
		sphere.apply_central_impulse(dir * HIT_IMPULSE * attacker.stats.hit_power)


# --- Ítems -----------------------------------------------------------------

func can_pickup() -> bool:
	return held_item == null and _roll_t <= 0.0


func is_rolling() -> bool:
	return _roll_t > 0.0


## Empieza la ruleta. Sin argumento, el ítem sale según la posición en carrera.
func pickup_item(item: ItemData = null) -> void:
	_roll_item = item if item != null else ItemRoller.roll(race_position, race_total)
	if item == null and _roll_item is ItemNuke and race_clock < (_roll_item as ItemNuke).min_race_time:
		_roll_item = ItemCatalog.find(&"missile")   # muy pronto para el nuclear
	if _roll_item == null:
		return
	_roll_t = ROLL_TIME / maxf(stats.item_speed, 0.5)
	item_changed.emit()


func use_held_item(backwards := false) -> void:
	if held_item == null or is_rolling():
		return
	var it := held_item
	held_uses -= 1
	if held_uses <= 0:
		held_item = null
		held_uses = 0
	use_seq += 1
	last_use_back = backwards
	it.use(self, backwards)
	item_used.emit(it)
	item_changed.emit()


## Réplica del uso de un ítem de OTRO equipo: se ejecuta igual (proyectiles, trampas, caos...) pero cada equipo
## solo modifica sus propios karts, así que la víctima aplica el efecto en su máquina.
func replay_item(it: ItemData, backwards: bool, seq: int) -> void:
	use_seq = seq
	it.use(self, backwards)


## Teletransporta la esfera (intercambio de posición) conservando o fijando velocidad y rumbo.
func set_motion_state(pos: Vector3, vel: Vector3, new_heading: float) -> void:
	if net_remote:
		return  # un kart remoto lo mueve su equipo
	var rid := sphere.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, pos))
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, vel)
	heading = new_heading
	global_position = pos
	reset_physics_interpolation()
	teleported.emit()


func respawn(t: Transform3D) -> void:
	var f := -t.basis.z
	set_motion_state(t.origin, Vector3.ZERO, atan2(-f.x, -f.z))
	PhysicsServer3D.body_set_state(sphere.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	drifting = false
	hop_active = false
	_hop_t = 0.0
	drift_level = 0
	drift_time = 0.0
	fx.clear()
	air_time = 0.0
	grounded = false
	_steer = 0.0
	_smooth_up = Vector3.UP
	forward_speed = 0.0
	_spin_angle = 0.0


# --- Red: karts remotos (marionetas) ---------------------------------------------

## Convierte este kart en una marioneta: no simula física ni lee controles; sigue el estado que envía su dueño.
func make_remote() -> void:
	net_remote = true
	sphere.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	sphere.freeze = true
	_net_pos = sphere.global_position
	_net_heading = heading


## Instantánea del estado para enviar a los demás equipos.
func net_collect_state() -> Array:
	var flags := int(grounded) | (int(drifting) << 1) | (int(drift_dir > 0) << 2) | (drift_level << 3)
	var ids := PackedStringArray()
	for i in fx.instances:
		ids.append(String(i.data.id))
	return [sphere.global_position, sphere.linear_velocity, heading, flags, ids]


func net_apply_state(pos: Vector3, vel: Vector3, h: float, flags: int, effect_ids: PackedStringArray) -> void:
	_net_pos = pos
	_net_vel = vel
	_net_heading = h
	_net_age = 0.0
	grounded = (flags & 1) != 0
	drifting = (flags & 2) != 0
	drift_dir = (1 if (flags & 4) != 0 else -1) if drifting else 0
	drift_level = (flags >> 3) & 3
	for id in effect_ids:  # efectos reflejados con vida corta: caducan solos si el dueño deja de enviarlos
		var e := EffectLibrary.get_effect(StringName(id))
		if e != null:
			fx.add(e, 0.35)


func _remote_step(delta: float) -> void:
	_net_age = minf(_net_age + delta, 0.25)
	var target := _net_pos + _net_vel * _net_age  # extrapola un poco entre instantáneas
	var cur := sphere.global_position
	var np := target if cur.distance_to(target) > 6.0 else cur.lerp(target, clampf(delta * 14.0, 0.0, 1.0))
	sphere.global_position = np
	heading = lerp_angle(heading, _net_heading, clampf(delta * 14.0, 0.0, 1.0))
	forward_speed = _net_vel.dot(get_forward())
	ground_ray.force_raycast_update()
	if ground_ray.is_colliding():
		ground_normal = ground_ray.get_collision_normal()
	_smooth_up = _smooth_up.slerp(ground_normal if grounded else Vector3.UP, clampf(delta * 10.0, 0.0, 1.0)).normalized()
	_update_timers(delta)
	_update_touch_hits(delta)   # una marioneta con estrella/gigante golpea a MIS karts (los suyos los resuelve su dueño)
	_update_model(delta)
	_update_effect_visuals(delta)
	global_position = sphere.global_position


# --- Internos --------------------------------------------------------------

func _apply_modifiers_to_body() -> void:
	var m := pow(stats.weight, MASS_EXPONENT) * fx.mods.mass_mult
	if not is_equal_approx(sphere.mass, m):
		sphere.mass = m
	var mask := 1   # los choques entre karts los resuelve RaceManager (reparto por masa), no la física
	if sphere.collision_mask != mask:
		sphere.collision_mask = mask


func _update_ground(delta: float) -> void:
	ground_ray.force_raycast_update()
	var was := grounded
	grounded = ground_ray.is_colliding() and ground_ray.get_collision_normal().y > 0.4
	if grounded:
		ground_normal = ground_ray.get_collision_normal()
		if not was and air_time >= LANDING_MIN_AIR:
			_on_landing(air_time)
		air_time = 0.0
	else:
		air_time += delta
	var target_up := ground_normal if grounded else Vector3.UP
	if _smooth_up.dot(target_up) > 0.99999:   # casi iguales: slerp no puede sacar un eje fiable
		_smooth_up = target_up
	else:
		_smooth_up = _smooth_up.slerp(target_up, clampf(delta * 10.0, 0.0, 1.0)).normalized()


func _on_landing(t: float) -> void:
	landed.emit(t)
	start_boost(&"landing", LANDING_BOOST_TIME)
	_landing_window = DRIFT_START_WINDOW


func _update_timers(delta: float) -> void:
	_drift_press_window = maxf(_drift_press_window - delta, 0.0)
	_landing_window = maxf(_landing_window - delta, 0.0)
	_hop_t = maxf(_hop_t - delta, 0.0)
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_swing_t = maxf(_swing_t - delta, 0.0)
	_swing.visible = _swing_t > 0.0
	if _swing_t > 0.0:   # el puño sale, golpea y vuelve
		var ph := 1.0 - _swing_t / SWING_TIME
		var reach := sin(ph * PI)
		_swing.position = Vector3(_swing_side * (0.85 + 1.15 * reach), 0.7, 0.15)
		_swing.rotation = Vector3(0.0, 0.0 if _swing_side > 0 else PI, 0.0)
		_swing.scale = Vector3.ONE * (0.9 + 0.55 * reach)
	for key in _touch_cd.keys():
		_touch_cd[key] -= delta
		if _touch_cd[key] <= 0.0:
			_touch_cd.erase(key)


func _update_drift(c: KartControls, delta: float) -> void:
	var pressed := c.drift and not _drift_prev
	_drift_prev = c.drift

	# El derrape NO empieza directo: pulsar derrape en el suelo hace un salto (hop) y el derrape
	# arranca al aterrizar si se mantiene el botón y hay dirección (stick o la fijada durante el salto).
	if pressed and not drifting and not hop_active:
		if grounded and forward_speed > DRIFT_MIN_SPEED:
			_start_hop(c)
		else:
			_drift_press_window = DRIFT_START_WINDOW  # en el aire: puede derrapar al aterrizar

	if hop_active:
		if absf(c.steer) > 0.2:
			_hop_dir = 1 if c.steer > 0.0 else -1
		if not c.drift:
			hop_active = false  # soltó el botón: solo fue un saltito
		elif _hop_t <= 0.0 and grounded:
			hop_active = false
			if _hop_dir != 0 and forward_speed > DRIFT_MIN_SPEED * 0.75:
				_begin_drift(_hop_dir)
		return

	if not drifting:
		var can_start := _drift_press_window > 0.0 or _landing_window > 0.0
		if c.drift and can_start and grounded and absf(c.steer) > 0.2 \
				and forward_speed > DRIFT_MIN_SPEED:
			_begin_drift(1 if c.steer > 0.0 else -1)
		return

	if not c.drift:
		_end_drift(true)
	elif sphere.linear_velocity.length() < 4.0:
		_end_drift(false)
	elif grounded:
		var into := (c.steer * drift_dir + 1.0) * 0.5  # 0 en contra .. 1 hacia dentro
		drift_time += delta * lerpf(0.7, 1.3, into) * stats.drift
		var lvl := 0
		for t in DRIFT_LEVEL_TIMES:
			if drift_time >= t:
				lvl += 1
		if lvl != drift_level:
			drift_level = lvl
			drift_level_changed.emit(lvl)


func _start_hop(c: KartControls) -> void:
	hop_active = true
	_hop_t = HOP_DURATION
	_hop_dir = 0
	if absf(c.steer) > 0.2:
		_hop_dir = 1 if c.steer > 0.0 else -1
	sphere.apply_central_impulse(Vector3.UP * HOP_SPEED * sphere.mass)
	hop_started.emit()


func _begin_drift(dir: int) -> void:
	drifting = true
	drift_dir = dir
	drift_time = 0.0
	drift_level = 0
	_drift_press_window = 0.0
	_landing_window = 0.0
	drift_started.emit(dir)


func _end_drift(award: bool) -> void:
	if not drifting:
		return
	if award and drift_level > 0:
		start_boost(&"drift", DRIFT_BOOST_TIMES[drift_level - 1])
	drifting = false
	drift_time = 0.0
	if drift_level != 0:
		drift_level = 0
		drift_level_changed.emit(0)


func _update_steering(c: KartControls, delta: float) -> void:
	_steer = move_toward(_steer, c.steer * fx.mods.steer_mult, STEER_SMOOTHING * delta)
	var speed_factor := clampf(absf(forward_speed) / 6.0, 0.0, 1.0)
	if not grounded:
		speed_factor *= 0.3
	var dir_sign := 1.0 if forward_speed >= 0.0 else -1.0
	var turn: float
	if drifting:
		var into := (_steer * drift_dir + 1.0) * 0.5
		# Hacia dentro (mismo lado del derrape) = 1.3x como antes; stick neutro = 0.73x;
		# contravolante a tope = -0.25x (se abre aún más que antes: antes quedaba casi recto con 0.15).
		turn = drift_dir * lerpf(-0.25, 1.3, into) * stats.handling * 0.6
	else:
		var speed_ratio := clampf(absf(forward_speed) / stats.max_speed, 0.0, 1.0)
		turn = _steer * stats.handling * lerpf(1.0, 0.7, speed_ratio)
	heading -= turn * speed_factor * dir_sign * delta  # +steer = derecha = giro horario


func _apply_drive(c: KartControls, delta: float) -> void:
	if not grounded:
		return
	var m := fx.mods
	var fwd := get_forward()
	var right := model.global_basis.x.normalized()
	var vel := sphere.linear_velocity
	var fspeed := forward_speed
	var max_speed := stats.max_speed * m.speed_mult * zone_speed * pace
	var throttle := 1.0 if m.force_throttle else c.throttle
	var dv := 0.0

	if fspeed > max_speed:
		dv = -minf(OVERSPEED_DECAY * delta, fspeed - max_speed)
	elif throttle > 0.0:
		var accel := stats.acceleration * m.accel_mult * pace * pace \
				* lerpf(1.0, 0.35, clampf(fspeed / max_speed, 0.0, 1.0))
		dv = minf(accel * throttle * delta, max_speed - fspeed)
	elif c.brake > 0.0:
		if fspeed > 0.5:
			dv = -minf(stats.brake_decel * c.brake * delta, fspeed)
		elif fspeed > -stats.reverse_speed:
			dv = -stats.acceleration * 0.6 * c.brake * delta
	else:
		dv = -signf(fspeed) * minf(stats.coast_drag * delta, absf(fspeed))

	var grip := (stats.drift_grip if drifting else stats.grip) * m.grip_mult * zone_grip * lerpf(1.0, 0.3, clampf(bump_t / BUMP_TIME, 0.0, 1.0))
	var dside := -vel.dot(right) * clampf(grip * delta, 0.0, 1.0)
	var impulse := (fwd * dv + right * dside) * sphere.mass

	# Sujeción en pendientes cuando está casi parado y sin acelerar.
	if c.throttle == 0.0 and c.brake == 0.0 and absf(fspeed) < 1.0 and not m.force_throttle \
			and not m.lock_control:
		impulse += -vel * sphere.mass * clampf(8.0 * delta, 0.0, 1.0)

	sphere.apply_central_impulse(impulse)


## Ítem: pulsar usa el ítem en mano (con "atrás" lo lanza/coloca detrás).
func _update_items(c: KartControls, delta: float) -> void:
	if _roll_t > 0.0:
		_roll_t -= delta
		if _roll_t <= 0.0:
			_roll_t = 0.0
			held_item = _roll_item
			held_uses = held_item.uses if held_item else 0
			item_changed.emit()
	_item_cd = maxf(_item_cd - delta, 0.0)
	var pressed := c.item and not _item_prev
	_item_prev = c.item
	if pressed and held_item != null and _roll_t <= 0.0 and _item_cd <= 0.0:
		_item_cd = USE_COOLDOWN / maxf(stats.item_speed, 0.5)
		use_held_item(c.item_back)


## Golpe lateral (artillero, o jugador solo). Solo cuando no hay ítem en mano.
func _update_hit(c: KartControls) -> void:
	var left := c.hit_left and not _hit_prev_l
	var right := c.hit_right and not _hit_prev_r
	_hit_prev_l = c.hit_left
	_hit_prev_r = c.hit_right
	if _hit_cd > 0.0 or not (left or right) or held_item != null or is_rolling():
		return
	_do_hit(-1 if left else 1)


func _do_hit(side: int) -> void:
	_hit_cd = HIT_COOLDOWN
	_swing_t = SWING_TIME
	_swing_side = side
	var inv := model.global_transform.affine_inverse()
	var right := model.global_basis.x.normalized()
	for other in get_rivals():
		var local := inv * other.sphere.global_position
		if local.x * side > 0.4 and absf(local.x) < HIT_RANGE_X and absf(local.z) < HIT_RANGE_Z:
			other.receive_hit(right * side, self)
			hit_landed.emit(other)


## Estrella / gigante: golpean a los karts que tocan.
func _update_touch_hits(_delta: float) -> void:
	if not fx.mods.touch_hit:
		return
	for other in get_rivals():
		if _touch_cd.has(other.get_instance_id()):
			continue
		var d := other.sphere.global_position - sphere.global_position
		d.y = 0.0
		if d.length() < TOUCH_HIT_RADIUS * fx.mods.scale_mult:
			_touch_cd[other.get_instance_id()] = 1.0
			var dir := d.normalized() if d.length() > 0.01 else Vector3.RIGHT
			var res := other.take_hit(self, EffectLibrary.get_effect(&"spin"))
			if res == HitResult.HIT:
				other.sphere.apply_central_impulse(dir * HIT_IMPULSE * sphere.mass)
				hit_landed.emit(other)


func _update_model(delta: float) -> void:
	var yaw := Basis(Vector3.UP, heading)
	var up := _smooth_up
	var r := (yaw.x - up * yaw.x.dot(up)).normalized()
	_scale = lerpf(_scale, fx.mods.scale_mult, clampf(delta * 6.0, 0.0, 1.0))
	model.global_basis = Basis(r, up, r.cross(up)).scaled(Vector3.ONE * _scale)
	model.global_position = sphere.global_position - up * SPHERE_RADIUS * _scale

	_visual_drift = lerpf(_visual_drift, (drift_dir * 0.4) if drifting else 0.0,
			clampf(delta * 10.0, 0.0, 1.0))
	if fx.mods.spin:
		_spin_angle += SPIN_SPEED * delta
	else:
		_spin_angle = 0.0
	body.rotation.y = -_visual_drift + _spin_angle

	var show_sparks := drifting and drift_level > 0 and grounded
	if show_sparks:
		_spark_mat.albedo_color = get_drift_color(drift_level)
	for s in sparks:
		s.visible = show_sparks

	# Sombra tipo blob cuando la calidad no usa sombras reales
	var blob_on: bool = grounded and not bool(GraphicsSettings.get_value("shadows"))
	_blob.visible = blob_on
	if blob_on:
		var n := ground_normal
		_blob.global_position = ground_ray.get_collision_point() + n * 0.04
		_blob.global_basis = Basis(r, n, r.cross(n)).scaled(Vector3.ONE * _scale)


func _update_effect_visuals(delta: float) -> void:
	_fx_time += delta
	var bubble_on := false
	for i in fx.instances:
		if i.data.bubble_color.a > 0.0:
			_bubble_mat.albedo_color = i.data.bubble_color
			bubble_on = true
			break
	_bubble.visible = bubble_on
	var charges := fx.total_guard_charges()
	for idx in _orbs.size():
		var o := _orbs[idx]
		o.visible = idx < charges
		if o.visible:
			var a := _fx_time * 3.0 + idx * TAU / 3.0
			o.position = Vector3(cos(a) * 1.5, 0.7, sin(a) * 1.5)
	if held_item != null and held_item.carried_guard and not is_rolling():
		_carry.visible = true
		if _carry_item != held_item:   # el modelo de la trampa que llevas se muestra detrás del kart
			_carry_item = held_item
			_carry.mesh = ItemModels.carry_mesh(held_item)
	else:
		_carry.visible = false
