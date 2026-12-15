extends Node3D
## Scène principale : place les arbres, rochers et loups sur la carte,
## puis branche l'interface sur le joueur.

const TREE_SCENE := preload("res://scenes/world/tree.tscn")
const ROCK_SCENE := preload("res://scenes/world/rock.tscn")
const WOLF_SCENE := preload("res://scenes/characters/wolf.tscn")
const BUSH_SCENE := preload("res://scenes/world/bush.tscn")
const NPC_SCRIPT := preload("res://scripts/world/npc.gd")

## Habitants : id du modèle, nom, titre, position (x, z), orientation (degrés), répliques.
const NPCS := [
	["artisan", "Brann", "Artisan", Vector2(-8.6, 2.2), 70.0, []],
	["marchand", "Oswin", "Marchand", Vector2(5.6, -7.6), -150.0, [
		"Des baies fraîches, du pain chaud ! Enfin... bientôt.",
		"Rapporte-moi des peaux de loup, je t'en donnerai un bon prix un jour.",
		"Joyeux Noël, voyageur !"]],
	["banquier", "Maître Aldric", "Banquier", Vector2(0.0, -11.2), 0.0, [
		"Ton or est en sécurité ici. Enfin, quand tu en auras.",
		"La banque est fermée pour les fêtes. Revenez après le Nouvel An."]],
	["garde", "Garde Hilda", "Garde", Vector2(18.4, -2.2), -90.0, [
		"Les loups rôdent dans la neige. Reste sur tes gardes.",
		"La ville est sûre. Dehors, c'est une autre histoire."]],
	["garde", "Garde Bertil", "Garde", Vector2(-18.4, 2.2), 90.0, [
		"Hors des murs, les loups attaquent à vue.",
		"On a coupé le grand sapin dans la forêt du nord. Il est beau, non ?"]],
	["garde", "Garde Edwin", "Garde", Vector2(2.2, 18.4), 180.0, [
		"Halte ! Ah, c'est toi. Passe."]],
]

const HUB_RADIUS := 23.0

@export var map_size := 76.0
@export var tree_count := 45
@export var rock_count := 22
@export var wolf_count := 8
@export var bush_count := 16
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
	_scatter(BUSH_SCENE, bush_count, HUB_RADIUS, 2.4, rng)
	_scatter(WOLF_SCENE, wolf_count, HUB_RADIUS + 5.0, 6.0, rng)
	_spawn_npcs()
	_add_snow()
	_add_tree_lights()
	if GameData.current_slot >= 0:
		player.load_save(SaveData.get_slot(GameData.current_slot))
	hud.setup(player)
	var autosave := Timer.new()
	autosave.wait_time = 30.0
	autosave.autostart = true
	autosave.timeout.connect(save_game)
	add_child(autosave)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		save_game()


## Sauvegarde le personnage courant (inventaire et équipement).
func save_game() -> void:
	if GameData.current_slot < 0 or player == null:
		return
	var data := SaveData.get_slot(GameData.current_slot)
	if data.is_empty():
		return
	data.merge(player.to_save(), true)
	SaveData.write_slot(GameData.current_slot, data)


func _spawn_npcs() -> void:
	for entry in NPCS:
		var npc := StaticBody3D.new()
		npc.set_script(NPC_SCRIPT)
		npc.npc_id = entry[0]
		npc.display_name = entry[1]
		npc.title = entry[2]
		npc.lines = PackedStringArray(entry[5])
		npc.position = Vector3(entry[3].x, 0.0, entry[3].y)
		npc.rotation.y = deg_to_rad(entry[4])
		npc.name = "Npc_%s" % entry[1].replace(" ", "")
		add_child(npc)
		_placed.append(npc.position)


## Neige qui tombe autour de la caméra.
func _add_snow() -> void:
	var snow := Snow.create()
	$CameraRig.add_child(snow)
	snow.top_level = true


func _process(_delta: float) -> void:
	var snow := $CameraRig.get_node_or_null("Snow") as Node3D
	if snow:
		var c: Vector3 = $CameraRig.global_position
		snow.global_position = Vector3(c.x, 16.0, c.z)


## Lumières chaudes qui clignotent doucement sur le sapin de Noël.
func _add_tree_lights() -> void:
	var tree := $Hub.find_child("ChristmasTree", true, false) as Node3D
	if tree == null:
		return
	var light := OmniLight3D.new()
	light.name = "TreeGlow"
	light.light_color = Color(1.0, 0.78, 0.45)
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.position = Vector3(0, 3.0, 0)
	tree.add_child(light)
	var star := OmniLight3D.new()
	star.light_color = Color(1.0, 0.85, 0.4)
	star.light_energy = 2.5
	star.omni_range = 4.0
	star.position = Vector3(0, 6.6, 0)
	tree.add_child(star)
	var tween := create_tween().set_loops()
	tween.tween_property(light, "light_energy", 0.9, 1.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property(light, "light_energy", 1.8, 1.2).set_trans(Tween.TRANS_SINE)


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
