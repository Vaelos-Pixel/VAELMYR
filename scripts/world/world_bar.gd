class_name WorldBar
extends Node3D
## Petite barre de vie qui flotte au-dessus d'un personnage et fait toujours face à la caméra.

@export var width := 1.2
@export var height := 0.14
@export var fill_color := Color(0.85, 0.2, 0.2)

var _fill: MeshInstance3D


func _ready() -> void:
	_make_quad(Color(0.08, 0.08, 0.08, 0.85), Vector3.ZERO, Vector3.ZERO, Vector2(width + 0.06, height + 0.06))
	_fill = _make_quad(fill_color, Vector3(-width / 2.0, 0.0, 0.01), Vector3(width / 2.0, 0.0, 0.0), Vector2(width, height))


func set_ratio(value: float) -> void:
	if _fill == null:
		return
	_fill.visible = value > 0.0
	_fill.scale.x = clampf(value, 0.001, 1.0)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		global_basis = camera.global_basis


func _make_quad(color: Color, pos: Vector3, offset: Vector3, size: Vector2) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.center_offset = offset
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance
