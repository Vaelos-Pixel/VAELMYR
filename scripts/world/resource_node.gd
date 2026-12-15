class_name ResourceNode
extends StaticBody3D
## Ressource récoltable (arbre, rocher...). Elle s'épuise puis réapparaît.

@export var display_name := "Arbre"
@export var item_id := "wood"
@export var amount_per_gather := 1
@export var charges := 5
@export var gather_time := 1.2
@export var respawn_time := 25.0
@export var interact_range := 1.7

var remaining := 0

@onready var visual: Node3D = $Visual
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	remaining = charges


func can_gather() -> bool:
	return remaining > 0


## Retire une charge et renvoie la quantité récoltée.
func gather() -> int:
	if not can_gather():
		return 0
	remaining -= 1
	var tween := create_tween()
	tween.tween_property(visual, "scale", visual.scale * 0.92, 0.06)
	tween.tween_property(visual, "scale", visual.scale, 0.1)
	if remaining <= 0:
		_deplete()
	return amount_per_gather


func _deplete() -> void:
	visual.visible = false
	collision.set_deferred("disabled", true)
	get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func _respawn() -> void:
	remaining = charges
	visual.visible = true
	collision.set_deferred("disabled", false)
