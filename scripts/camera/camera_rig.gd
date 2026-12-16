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

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_target = get_node_or_null(target_path)
	rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, distance)
	if _target:
		global_position = _target.global_position


func _process(delta: float) -> void:
	if _target:
		global_position = global_position.lerp(_target.global_position, minf(1.0, delta * follow_speed))
	camera.position.z = lerpf(camera.position.z, distance, minf(1.0, delta * 10.0))
	_trauma = maxf(0.0, _trauma - delta * 1.8)
	var shake := _trauma * _trauma
	var t := Time.get_ticks_msec() * 0.001
	camera.position.x = sin(t * 47.0) * 0.35 * shake
	camera.position.y = sin(t * 61.0 + 1.3) * 0.35 * shake


func shake(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount * float(Settings.get_value("game/shake")))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance - 1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance + 1.5)
