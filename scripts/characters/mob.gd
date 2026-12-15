class_name Mob
extends CharacterBody3D
## Monstre simple : il se promène, attaque les joueurs proches,
## abandonne s'il s'éloigne trop de chez lui, donne du butin et réapparaît.

enum State { IDLE, WANDER, CHASE, RETURN, DEAD }

@export var display_name := "Loup gris"
@export var max_health := 45.0
@export var damage := 6.0
@export var move_speed := 3.6
@export var aggro_radius := 6.0
@export var leash_radius := 14.0
@export var attack_range := 1.6
@export var attack_cooldown := 1.6
@export var respawn_time := 20.0
@export var wander_radius := 4.0
@export var loot := {"hide": 2, "wolf_fang": 1}
@export var mob_id := "wolf" ## utilisé par les quêtes
@export var interact_range := 1.9 ## distance à laquelle le joueur peut le frapper

var state := State.IDLE
var spawn_position := Vector3.ZERO

var _target: Player = null
var _last_attacker: Node = null
var _wander_point := Vector3.ZERO
var _idle_timer := 0.0
var _attack_timer := 0.0
var _knockback := Vector3.ZERO
var _stagger := 0.0 ## court étourdissement après un coup puissant

@onready var health: Health = $Health
@onready var model: Node3D = $Model
@onready var bar: WorldBar = $HealthBar
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	spawn_position = global_position
	health.max_health = max_health
	health.changed.connect(func(current: float, maximum: float) -> void: bar.set_ratio(current / maximum))
	health.died.connect(_on_died)
	health.reset()
	_idle_timer = randf_range(1.0, 4.0)


func is_dead() -> bool:
	return state == State.DEAD


func take_damage(amount: float, source: Node = null) -> void:
	if is_dead() or state == State.RETURN:
		return
	_last_attacker = source
	FloatingText.spawn(self, "-%d" % roundi(amount), Color(1.0, 0.9, 0.4))
	_flash()
	if source is Player and state != State.CHASE:
		_target = source
		state = State.CHASE
	health.damage(amount)


## Repousse le monstre (coups au corps à corps, flèches).
func knockback(direction: Vector3, force: float) -> void:
	if is_dead():
		return
	direction.y = 0.0
	_knockback += direction.normalized() * force
	_stagger = maxf(_stagger, 0.25)


func _flash() -> void:
	# Petit écrasement + éclat blanc quand il est touché
	var tween := create_tween()
	tween.tween_property(model, "scale", Vector3(1.15, 0.85, 1.15), 0.05)
	tween.tween_property(model, "scale", Vector3.ONE, 0.12)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		var overlay := StandardMaterial3D.new()
		overlay.albedo_color = Color(1, 1, 1, 0.75)
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_overlay = overlay
		get_tree().create_timer(0.08).timeout.connect(func():
			if is_instance_valid(mi):
				mi.material_overlay = null)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	velocity = Vector3.ZERO
	if _stagger > 0.0 or _knockback.length() > 0.05:
		_stagger = maxf(0.0, _stagger - delta)
		velocity = _knockback
		_knockback = _knockback.move_toward(Vector3.ZERO, 30.0 * delta)
		move_and_slide()
		return
	match state:
		State.IDLE:
			_idle_timer -= delta
			if _idle_timer <= 0.0:
				var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(1.0, wander_radius)
				_wander_point = spawn_position + Vector3(offset.x, 0.0, offset.y)
				state = State.WANDER
			_look_for_players()
		State.WANDER:
			if _move_towards(_wander_point, move_speed * 0.5, delta) < 0.3:
				state = State.IDLE
				_idle_timer = randf_range(2.0, 5.0)
			_look_for_players()
		State.CHASE:
			_chase(delta)
		State.RETURN:
			if _move_towards(spawn_position, move_speed * 1.5, delta) < 0.4:
				state = State.IDLE
				_idle_timer = 2.0
	move_and_slide()


func _chase(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or _target.is_dead() \
			or _flat_distance(spawn_position) > leash_radius:
		_target = null
		state = State.RETURN
		health.reset()
		return
	if _flat_distance(_target.global_position) > attack_range:
		_move_towards(_target.global_position, move_speed, delta)
	else:
		_face(_target.global_position, delta)
		if _attack_timer <= 0.0:
			_attack_timer = attack_cooldown
			_target.take_damage(damage, self)
			var tween := create_tween()
			tween.tween_property(model, "position", model.basis.z * -0.4, 0.08)
			tween.tween_property(model, "position", Vector3.ZERO, 0.15)


func _look_for_players() -> void:
	for player in get_tree().get_nodes_in_group("players"):
		if not player.is_dead() and _flat_distance(player.global_position) <= aggro_radius:
			_target = player
			state = State.CHASE
			return


## Avance vers un point et renvoie la distance restante.
func _move_towards(point: Vector3, speed: float, delta: float) -> float:
	var distance := _flat_distance(point)
	if distance > 0.05:
		var direction := point - global_position
		direction.y = 0.0
		velocity = direction.normalized() * speed
		_face(point, delta)
	return distance


func _face(point: Vector3, delta: float) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length() < 0.01:
		return
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-direction.x, -direction.z), minf(1.0, delta * 8.0))


func _flat_distance(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()


func _on_died() -> void:
	state = State.DEAD
	_target = null
	velocity = Vector3.ZERO
	if _last_attacker is Player:
		(_last_attacker as Player).receive_loot(loot)
		(_last_attacker as Player).on_mob_killed(self)
	_death_puff()
	model.visible = false
	bar.visible = false
	collision.set_deferred("disabled", true)
	get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func _death_puff() -> void:
	# Petit nuage de neige quand le monstre tombe
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.emitting = true
	puff.amount = 24
	puff.lifetime = 0.8
	puff.explosiveness = 1.0
	puff.direction = Vector3.UP
	puff.spread = 70.0
	puff.initial_velocity_min = 1.5
	puff.initial_velocity_max = 3.5
	puff.gravity = Vector3(0, -4, 0)
	puff.scale_amount_min = 0.6
	puff.scale_amount_max = 1.4
	var mesh := SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	mesh.material = mat
	puff.mesh = mesh
	get_parent().add_child(puff)
	puff.global_position = global_position + Vector3(0, 0.4, 0)
	get_tree().create_timer(1.5).timeout.connect(puff.queue_free)


func _respawn() -> void:
	global_position = spawn_position
	state = State.IDLE
	_idle_timer = 2.0
	model.visible = true
	bar.visible = true
	collision.set_deferred("disabled", false)
	health.reset()
