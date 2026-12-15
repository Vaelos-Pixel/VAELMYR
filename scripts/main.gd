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
var _snow_layers: Array[GPUParticles3D] = []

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
	_dress_winter(rng)
	_bake_navigation()
	_add_snow()
	_add_tree_lights()
	if GameData.current_slot >= 0:
		player.load_save(SaveData.get_slot(GameData.current_slot))
	hud.setup(player)
	# Nouveau personnage : Brann lui confie la quête de son arme de classe.
	if player.quest.is_empty():
		player.start_class_quest()
		hud.show_quest_intro()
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


## Neige qui tombe autour de la caméra : fins flocons nombreux, gros flocons lents au premier plan.
func _add_snow() -> void:
	var layers := [
		["SnowFine", Snow.create(28.0, 3500, 0.06, 2.2, 0.5)],
		["SnowSoft", Snow.create(18.0, 450, 0.17, 1.2, 1.2)],
	]
	for layer in layers:
		var particles: GPUParticles3D = layer[1]
		particles.name = layer[0]
		$CameraRig.add_child(particles)
		particles.top_level = true
		_snow_layers.append(particles)


func _process(_delta: float) -> void:
	var c: Vector3 = $CameraRig.global_position
	var t := Time.get_ticks_msec() * 0.001
	# Le vent tourne doucement et souffle par rafales
	var wind := Vector3(0.25 + 0.2 * sin(t * 0.23), -1.0, 0.12 * sin(t * 0.17 + 1.0))
	for particles in _snow_layers:
		particles.global_position = Vector3(c.x, 14.0, c.z)
		(particles.process_material as ParticleProcessMaterial).direction = wind


## Habillage d'hiver : sol enneigé scintillant, neige posée sur les objets, forêt de sapins
## tout autour de la carte, lumière de fin d'après-midi et lanternes allumées.
func _dress_winter(rng: RandomNumberGenerator) -> void:
	($Ground/Mesh as MeshInstance3D).material_override = Snow.ground_material()
	Snow.apply_cover($Hub, 0.6, PackedStringArray(["Plaza", "ChristmasTree", "Palisade"]))
	for child in spawned.get_children():
		if child is ResourceNode:
			Snow.apply_cover(child, 0.6)
	Snow.apply_cover($Workbench, 0.7)
	_plant_forest(rng)
	_light_lamps()
	_setup_sky()


func _plant_forest(rng: RandomNumberGenerator) -> void:
	var tree_scene: Node3D = (load("res://assets/models/tree.glb") as PackedScene).instantiate()
	var source := tree_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source.mesh
	var transforms: Array[Transform3D] = []
	var half := map_size / 2.0
	while transforms.size() < 420:
		var p := Vector3(rng.randf_range(-95, 95), 0.0, rng.randf_range(-95, 95))
		# Forêt dense au-delà du bord de la carte, quelques sapins épars dedans (hors ville)
		var outside := absf(p.x) > half - 1.0 or absf(p.z) > half - 1.0
		if not outside:
			continue
		var s := rng.randf_range(1.0, 2.1)
		var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s))
		transforms.append(Transform3D(basis, p))
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var forest := MultiMeshInstance3D.new()
	forest.name = "Forest"
	forest.multimesh = multimesh
	var mat := source.get_active_material(0)
	if mat is StandardMaterial3D:
		forest.material_override = Snow.cover_material(mat, 0.6)
	add_child(forest)
	tree_scene.free()
	# Bord de la carte : on ne peut pas sortir dans la forêt
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2, 6, map_size + 4) if side.x != 0 else Vector3(map_size + 4, 6, 2)
		shape.shape = box
		body.add_child(shape)
		body.position = side * (half + 0.5) + Vector3(0, 3, 0)
		add_child(body)


func _light_lamps() -> void:
	var lamp_name := RegEx.create_from_string("^Lamp\\d+$")
	for lamp in $Hub.find_children("Lamp*", "Node3D", true, false):
		if lamp_name.search(lamp.name) == null:
			continue
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.4)
		light.light_energy = 1.4
		light.omni_range = 6.5
		light.omni_attenuation = 1.4
		light.position = Vector3(0.42, 2.4, 0.0)
		lamp.add_child(light)


func _setup_sky() -> void:
	var env: Environment = $WorldEnvironment.environment
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
	sky_mat.sky_top_color = Color(0.32, 0.45, 0.68)
	sky_mat.sky_horizon_color = Color(0.86, 0.84, 0.86)
	sky_mat.ground_horizon_color = Color(0.86, 0.84, 0.86)
	sky_mat.ground_bottom_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.86, 0.93)
	env.fog_density = 0.0022
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	var sun: DirectionalLight3D = $Sun
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-38.0, -35.0, 0.0)
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 70.0


## Carte de navigation : le personnage contourne les murs, maisons, arbres et rochers.
func _bake_navigation() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = 1 | 8
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 2.0
	navmesh.agent_max_climb = 0.25
	navmesh.cell_size = 0.25
	navmesh.cell_height = 0.25
	var half := map_size / 2.0 + 1.0
	navmesh.filter_baking_aabb = AABB(Vector3(-half, -2, -half), Vector3(half * 2, 8, half * 2))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_mesh = navmesh
	add_child(region)


## Lumières chaudes qui clignotent doucement sur le sapin de Noël.
func _add_tree_lights() -> void:
	var tree := $Hub.find_child("ChristmasTree*", true, false) as Node3D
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
