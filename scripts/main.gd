extends Node3D
## Scène principale : place les arbres, rochers et loups sur la carte,
## puis branche l'interface sur le joueur.

const TREE_SCENE := preload("res://scenes/world/tree.tscn")
const ROCK_SCENE := preload("res://scenes/world/rock.tscn")
const WOLF_SCENE := preload("res://scenes/characters/wolf.tscn")

const HUB_RADIUS := 23.0

@export var map_size := 76.0
@export var tree_count := 45
@export var rock_count := 22
@export var wolf_count := 8
@export var world_seed := 1337

var _placed: Array[Vector3] = []

@onready var player: Player = $Player
@onready var hud: CanvasLayer = $HUD
@onready var spawned: Node3D = $Spawned


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	_placed.append($Workbench.global_position)
	# La ville (assets/models/hub.glb) occupe le centre jusqu'à ~22 m : on récolte et on chasse autour.
	_scatter(TREE_SCENE, tree_count, HUB_RADIUS, 2.6, rng)
	_scatter(ROCK_SCENE, rock_count, HUB_RADIUS, 2.6, rng)
	_scatter(WOLF_SCENE, wolf_count, HUB_RADIUS + 5.0, 6.0, rng)
	hud.setup(player)


func _scatter(scene: PackedScene, count: int, min_from_center: float, spacing: float, rng: RandomNumberGenerator) -> void:
	var half := map_size / 2.0 - 3.0
	var created := 0
	var attempts := 0
	while created < count and attempts < count * 50:
		attempts += 1
		var point := Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		if Vector2(point.x, point.z).length() < min_from_center or not _is_free(point, spacing):
			continue
		var instance: Node3D = scene.instantiate()
		instance.position = point
		var visual := instance.get_node_or_null("Visual")
		if visual:
			visual.rotation.y = rng.randf_range(0.0, TAU)
			visual.scale = Vector3.ONE * rng.randf_range(0.85, 1.2)
		spawned.add_child(instance)
		_placed.append(point)
		created += 1


func _is_free(point: Vector3, spacing: float) -> bool:
	for other in _placed:
		if other.distance_to(point) < spacing:
			return false
	return true
