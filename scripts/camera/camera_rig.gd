extends Node3D
## Caméra vue de dessus qui suit le joueur. Molette : zoom.

@export var target_path: NodePath
@export var pitch_degrees := -55.0
@export var distance := 20.0
@export var min_distance := 9.0
@export var max_distance := 34.0
@export var follow_speed := 8.0

var _target: Node3D
var _trauma := 0.0 ## secousse de la caméra (coups donnés et reçus)
var _look_ahead := Vector3.ZERO ## la caméra regarde un peu devant le héros quand il court
var _velocity := Vector3.ZERO

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_target = get_node_or_null(target_path)
	# La caméra bouge à chaque image (pas aux pas de physique) : elle suit la position
	# interpolée du héros, ce qui rend le mouvement fluide même sur un écran 144 Hz.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, distance)
	if _target:
		global_position = _target.global_position


func _process(delta: float) -> void:
	if _target:
		var target_pos := _target.get_global_transform_interpolated().origin
		var moving: Vector3 = _target.get("velocity") if _target.get("velocity") != null else Vector3.ZERO
		moving.y = 0.0
		var ahead := moving.limit_length(8.0) * 0.16
		_look_ahead = _look_ahead.lerp(ahead, minf(1.0, delta * 2.5))
		# Ressort amorti : suit sans à-coups ni retard élastique.
		var goal := target_pos + _look_ahead
		var omega := follow_speed * 1.15
		var x := global_position - goal
		var temp := (_velocity + omega * x) * delta
		_velocity = (_velocity - omega * temp) / (1.0 + omega * delta) ** 2
		global_position = goal + (x + temp) / (1.0 + omega * delta) ** 2
	camera.position.z = lerpf(camera.position.z, distance, minf(1.0, delta * 10.0))
	_trauma = maxf(0.0, _trauma - delta * 1.8)
	var shake := _trauma * _trauma
	var t := Time.get_ticks_msec() * 0.001
	camera.position.x = sin(t * 47.0) * 0.35 * shake
	camera.position.y = sin(t * 61.0 + 1.3) * 0.35 * shake


## Recentre tout de suite (téléportation, changement de zone).
func snap() -> void:
	if _target:
		global_position = _target.global_position
	_velocity = Vector3.ZERO
	_look_ahead = Vector3.ZERO


func shake(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount * float(Settings.get_value("game/shake")))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		# Pas de zoom quand on est occupé : inventaire, artisanat, banque, dialogue, souris sur l'interface…
		var hud := get_tree().get_first_node_in_group("hud")
		if (hud and hud.is_busy()) or get_viewport().gui_get_hovered_control() != null:
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance - 1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance + 1.5)
