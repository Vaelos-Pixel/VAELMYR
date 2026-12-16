class_name Workbench
extends StaticBody3D
## Atelier de fabrication (forge, scierie, taillerie, tisserie, atelier d'outils, cabane du pêcheur).
## Il faut être à côté de l'atelier d'une recette pour la fabriquer.

@export var station_kind := "forge"
@export var display_name := "Établi"
@export var interact_range := 2.6


## Crée un atelier cliquable (sans modèle : le bâtiment fait partie de la ville).
static func create(kind: String) -> Workbench:
	var bench := Workbench.new()
	bench.station_kind = kind
	bench.display_name = GameData.STATIONS[kind]["name"]
	bench.name = "Station_%s" % kind
	bench.collision_layer = 8
	bench.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.9
	cylinder.height = 1.2
	shape.shape = cylinder
	shape.position.y = 0.6
	bench.add_child(shape)
	return bench


func _ready() -> void:
	add_to_group("crafting_stations")
	if GameData.STATIONS.has(station_kind):
		display_name = GameData.STATIONS[station_kind]["name"]
