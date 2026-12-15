class_name Workbench
extends StaticBody3D
## Établi : il faut être à côté pour fabriquer des objets.

@export var display_name := "Établi"
@export var interact_range := 2.4


func _ready() -> void:
	add_to_group("crafting_stations")
