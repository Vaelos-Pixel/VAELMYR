extends Node3D
## Scène principale : la ville de Vaelmyr au centre, et tout autour cinq zones à la Albion,
## de plus en plus dangereuses et riches à mesure qu'on s'éloigne :
## - Bois de Givrebranche (T1) tout autour de la ville ;
## - Collines de Pierregel (T2) à l'est, Lac Miroir-d'Argent (T2-T3) au sud,
##   Forêt des Murmures (T3) à l'ouest, Crocs du Nord (T4) au nord.
## Les habitants et les ateliers sont placés sur les repères « Spot_* » et « Station_* » de la ville.

const TREE_SCENE := preload("res://scenes/world/tree.tscn")
const ROCK_SCENE := preload("res://scenes/world/rock.tscn")
const BUSH_SCENE := preload("res://scenes/world/bush.tscn")
const FIBER_SCENE := preload("res://scenes/world/fiber.tscn")
const HOLE_SCENE := preload("res://scenes/world/fishing_hole.tscn")

const LAKE_CENTER := Vector3(0, 0, 94)
const LAKE_RADIUS := 16.0

## Contenu de chaque zone : [type, id (objet ou monstre), nombre]
const ZONE_CONTENT := {
	"givrebranche": [["res", "wood", 50], ["res", "stone", 26], ["res", "fiber", 24], ["res", "berries", 20],
		["mob", "wolf", 14], ["mob", "boar", 8], ["deco", "pine", 30]],
	"pierregel": [["deco", "boulder", 34], ["res", "wood_2", 24], ["res", "stone_2", 24], ["res", "fiber_2", 14],
		["res", "wood", 6], ["mob", "wolf_alpha", 7], ["mob", "brigand", 9]],
	"lac": [["res", "fiber_2", 12], ["res", "fiber_3", 8], ["res", "wood_2", 14], ["res", "berries", 8],
		["mob", "wraith", 6], ["mob", "wolf_alpha", 3], ["deco", "pine", 16]],
	"murmures": [["deco", "pine", 90], ["res", "wood_3", 30], ["res", "stone_3", 14], ["res", "fiber_3", 12],
		["mob", "bear", 6], ["mob", "wraith", 3], ["mob", "wolf_alpha", 3]],
	"crocs": [["deco", "crystal", 36], ["deco", "boulder", 22], ["res", "wood_4", 14], ["res", "stone_4", 18],
		["res", "fiber_4", 10], ["mob", "golem", 6], ["mob", "wraith", 2]],
}
## Trous de pêche sur le lac : [décalage depuis le centre, tier du poisson]
const FISHING_HOLES := [
	[Vector2(-11, -6), 1], [Vector2(10, -8), 1], [Vector2(-12, 5), 2], [Vector2(12, 4), 2],
	[Vector2(0, -11), 2], [Vector2(-5, 2), 3], [Vector2(5, -2), 3], [Vector2(0, 9), 2],
]

@export var map_size := 240.0  # agrandi avec la ville (rayon 32)
@export var world_seed := 1337

var _placed: Array[Vector3] = []
var _snow_layers: Array[GPUParticles3D] = []

@onready var player: Player = $Player
@onready var hud: CanvasLayer = $HUD
@onready var spawned: Node3D = $Spawned


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	_spawn_npcs()
	_spawn_stations()
	_build_lake()
	_spawn_fishing_holes()
	_add_signposts()
	_build_portal_square()
	for zone_id in ZONE_CONTENT:
		for entry in ZONE_CONTENT[zone_id]:
			_populate(zone_id, entry[0], entry[1], entry[2], rng)
	_dress_winter(rng)
	_bake_navigation()
	_add_snow()
	_add_tree_lights()
	if GameData.current_slot >= 0:
		player.load_save(SaveData.get_slot(GameData.current_slot))
	hud.setup(player)
	player.portal_used.connect(_on_portal_used)
	player.health.died.connect(_on_player_died)
	Settings.apply_world(self)
	# Nouveau personnage : Brann lui confie la quête de son arme de classe.
	if player.quests.is_empty():
		player.start_class_quest()
		hud.show_quest_intro(player.class_quest_id())
	var autosave := Timer.new()
	autosave.wait_time = 30.0
	autosave.autostart = true
	autosave.timeout.connect(save_game)
	add_child(autosave)


# --- Place des portails, écurie et donjons -------------------------------------------

## Repli si la ville n'a pas de repère « Portal_Spot » (sud-est de la ville).
const PORTAL_SPOT := Vector3(13.0, 0, 20.8)
const DUNGEON_ORIGIN := Vector3(0, 0, -1200)
var dungeon: Dungeon
var _town_portal: Portal


func portal_spot() -> Vector3:
	return _town_portal.global_position if is_instance_valid(_town_portal) else PORTAL_SPOT


## Dans la ville agrandie : le portail des donjons au sud-est et l'enclos
## de l'écurie de Rurik au nord-est (repères « Portal_Spot » et « Pen_Stable » de hub.glb).
func _build_portal_square() -> void:
	_town_portal = Portal.create()
	var marker := $Hub.find_child("Portal_Spot", true, false) as Node3D
	if marker:
		_town_portal.transform = _hub_transform(marker)
	else:
		_town_portal.position = PORTAL_SPOT
	add_child(_town_portal)
	var at := _town_portal.position
	var paving := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 3.6
	disc.bottom_radius = 3.8
	disc.height = 0.06
	disc.radial_segments = 16
	paving.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38, 0.4, 0.46)
	mat.roughness = 1.0
	paving.material_override = mat
	paving.position = at + Vector3(0, 0.03, 0)
	add_child(paving)
	# Écurie : un enclos de barrières, du foin et le cheval de trait de Rurik
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.3, 0.18)
	var hay := StandardMaterial3D.new()
	hay.albedo_color = Color(0.92, 0.78, 0.38)
	var pen_marker := $Hub.find_child("Pen_Stable", true, false) as Node3D
	var pen_root := Node3D.new()
	pen_root.name = "StablePen"
	if pen_marker:
		pen_root.transform = _hub_transform(pen_marker)
	else:
		pen_root.position = Vector3(20, 0, -14)
	add_child(pen_root)
	var pen := Vector3.ZERO
	for i in 5:
		for side in [-1, 1]:
			_add_box(Vector3(0.12, 0.9, 0.12), pen + Vector3(-3.0 + i * 1.5, 0.45, side * 2.4), wood, pen_root)
		_add_box(Vector3(0.12, 0.9, 0.12), pen + Vector3(3.0, 0.45, -2.4 + i * 1.2), wood, pen_root)
	for side in [-1, 1]:
		_add_box(Vector3(6.1, 0.1, 0.08), pen + Vector3(0, 0.75, side * 2.4), wood, pen_root)
		_add_box(Vector3(6.1, 0.1, 0.08), pen + Vector3(0, 0.4, side * 2.4), wood, pen_root)
	_add_box(Vector3(0.08, 0.1, 4.9), pen + Vector3(3.0, 0.75, 0), wood, pen_root)
	for k in 3:
		_add_box(Vector3(0.9, 0.55, 0.6), pen + Vector3(1.8, 0.28 + (0.55 if k == 2 else 0.0), -1.6 + k * 0.65 - (0.3 if k == 2 else 0.0)), hay, pen_root)
	for id in ["cheval", "ane"]:
		var scene := load(Content.MOUNTS[id]["model"]) as PackedScene
		if scene:
			var deco := scene.instantiate() as Node3D
			deco.position = pen + (Vector3(0.3, 0, 0.9) if id == "cheval" else Vector3(-1.2, 0, -1.0))
			deco.rotation.y = 0.6 if id == "cheval" else -2.2
			pen_root.add_child(deco)
	for child in pen_root.get_children():
		_placed.append(child.global_position if child.is_inside_tree() else pen_root.position)


func _add_box(size: Vector3, at: Vector3, mat: Material, parent: Node = null) -> void:
	var body := StaticBody3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	body.position = at
	(parent if parent else self).add_child(body)


func _on_portal_used(portal: Node) -> void:
	if (portal as Portal).exit:
		leave_dungeon()
	else:
		hud.open_dungeon_picker()


func enter_dungeon(id: String) -> void:
	if dungeon != null or not Content.DUNGEONS.has(id):
		return
	player.dismount()
	dungeon = Dungeon.create(id)
	dungeon.position = DUNGEON_ORIGIN
	add_child(dungeon)
	dungeon.finished.connect(_on_dungeon_finished)
	player.in_dungeon = id
	player.global_position = dungeon.entrance()
	player.move_to(player.global_position)
	hud.on_dungeon_entered(dungeon)


func leave_dungeon() -> void:
	if dungeon == null:
		return
	player.in_dungeon = ""
	var spot := portal_spot()
	player.global_position = spot + (-spot).normalized() * 3.0 + Vector3(0, 0.1, 0)  # côté ville
	player.move_to(player.global_position)
	dungeon.queue_free()
	dungeon = null
	hud.on_dungeon_left()
	save_game()


func _on_dungeon_finished(success: bool) -> void:
	hud.on_dungeon_finished(success)
	if success and dungeon != null:
		player.give_title("explorateur")
		if dungeon.dungeon_id == "citadelle":
			player.give_title("conquerant")
	save_game()


func _on_player_died() -> void:
	if dungeon != null:
		# Mort dans le donjon : il est perdu, on se réveille en ville.
		hud.on_dungeon_finished(false)
		player.in_dungeon = ""
		var lost := dungeon
		dungeon = null
		get_tree().create_timer(Player.RESPAWN_DELAY + 0.2).timeout.connect(func():
			if is_instance_valid(lost):
				lost.queue_free()
			hud.on_dungeon_left())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		save_game()


## Sauvegarde le personnage courant (inventaire, coffre, équipement, quêtes, niveau).
func save_game() -> void:
	if GameData.current_slot < 0 or player == null:
		return
	var data := SaveData.get_slot(GameData.current_slot)
	if data.is_empty():
		return
	data.erase("quest")
	data.merge(player.to_save(), true)
	SaveData.write_slot(GameData.current_slot, data)


## Habitants sur leurs repères dans la ville, tournés vers la place.
func _spawn_npcs() -> void:
	for npc_name in GameData.NPCS:
		var spot := $Hub.find_child("Spot_" + npc_name, true, false) as Node3D
		var npc := Npc.create(npc_name)
		if spot:
			npc.transform = _hub_transform(spot)
		elif GameData.NPCS[npc_name].has("pos"):
			npc.position = GameData.NPCS[npc_name]["pos"]
			npc.rotation.y = GameData.NPCS[npc_name].get("yaw", 0.0)
		add_child(npc)
		_placed.append(npc.position)


func _spawn_stations() -> void:
	for kind in GameData.STATIONS:
		var spot := $Hub.find_child("Station_" + kind, true, false) as Node3D
		var bench := Workbench.create(kind)
		if spot:
			bench.position = _hub_transform(spot).origin
		add_child(bench)


## Transformation d'un repère de la ville dans le monde (sans échelle).
func _hub_transform(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != self:
		if current is Node3D:
			t = (current as Node3D).transform * t
		current = current.get_parent()
	t.basis = t.basis.orthonormalized()
	t.origin.y = 0.0
	return t


## Lac gelé au sud : grande plaque de glace brillante avec des fissures.
func _build_lake() -> void:
	var ice := MeshInstance3D.new()
	ice.name = "Lake"
	var disc := CylinderMesh.new()
	disc.top_radius = LAKE_RADIUS
	disc.bottom_radius = LAKE_RADIUS
	disc.height = 0.04
	disc.radial_segments = 64
	disc.rings = 1
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), u.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), u.x), u.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float r = length(p - vec2(%f, %f)) / %f;
	float crack = smoothstep(0.03, 0.0, abs(n(p * 0.35) - 0.5)) * 0.6 + smoothstep(0.02, 0.0, abs(n(p * 0.9 + 3.0) - 0.5)) * 0.35;
	vec3 deep = vec3(0.42, 0.62, 0.78);
	vec3 light = vec3(0.78, 0.9, 0.97);
	vec3 col = mix(deep, light, smoothstep(0.2, 1.0, r) * 0.7 + n(p * 0.2) * 0.3);
	col = mix(col, vec3(0.95, 0.98, 1.0), crack);
	col = mix(col, vec3(0.94, 0.96, 1.0), smoothstep(0.85, 1.0, r));
	ALBEDO = col;
	ROUGHNESS = mix(0.08, 0.6, smoothstep(0.8, 1.0, r) + crack * 0.5);
	METALLIC = 0.1;
	SPECULAR = 0.8;
}
""" % [LAKE_CENTER.x, LAKE_CENTER.z, LAKE_RADIUS]
	var mat := ShaderMaterial.new()
	mat.shader = shader
	disc.material = mat
	ice.mesh = disc
	ice.position = LAKE_CENTER + Vector3(0, 0.02, 0)
	add_child(ice)


func _spawn_fishing_holes() -> void:
	for entry in FISHING_HOLES:
		var hole: ResourceNode = HOLE_SCENE.instantiate()
		hole.item_id = GameData.tier_id("fish", entry[1])
		hole.position = LAKE_CENTER + Vector3(entry[0].x, 0.0, entry[0].y)
		hole.get_node("Visual").rotation.y = randf() * TAU
		spawned.add_child(hole)
		_placed.append(hole.position)


## Panneaux aux portes de la ville qui indiquent les zones.
func _add_signposts() -> void:
	var signs := [
		[Vector3(35, 0, -3.5), "→ Collines de Pierregel (T2)\n→ Bois de Givrebranche (T1)", -90.0],
		[Vector3(3.5, 0, 35), "↓ Lac Miroir-d'Argent (T2-T3)\nPêche · Spectres", 180.0],
		[Vector3(-35, 0, 3.5), "← Forêt des Murmures (T3)\nOurs des glaces", 90.0],
		[Vector3(-3.5, 0, -35), "↑ Crocs du Nord (T4)\nGolems de givre", 0.0],
	]
	var scene := load("res://assets/models/signpost.glb") as PackedScene
	for entry in signs:
		var post := Node3D.new()
		post.position = entry[0]
		post.rotation.y = deg_to_rad(entry[2])
		if scene:
			var model: Node3D = scene.instantiate()
			post.add_child(model)
			Snow.apply_cover(model, 0.5)
		var label := Label3D.new()
		label.text = entry[1]
		label.font_size = 36
		label.pixel_size = 0.006
		label.outline_size = 10
		label.modulate = Color(1.0, 0.9, 0.65)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = 2.7
		post.add_child(label)
		add_child(post)
		_placed.append(post.position)


## Remplit une zone : ressources, monstres ou décor.
func _populate(zone_id: String, kind: String, id: String, count: int, rng: RandomNumberGenerator) -> void:
	var created := 0
	var attempts := 0
	var spacing := 2.6 if kind == "res" else 7.0 if kind == "mob" else 3.5
	var half := map_size / 2.0 - 4.0
	while created < count and attempts < count * 80:
		attempts += 1
		var point := Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		var distance := Vector2(point.x, point.z).length()
		if GameData.zone_at(point).get("id", "") != zone_id:
			continue
		if distance < GameData.HUB_RADIUS + (12.0 if kind == "mob" else 3.0):
			continue
		if point.distance_to(LAKE_CENTER) < LAKE_RADIUS + 2.0:
			continue
		# On garde les chemins dégagés
		if (absf(point.x) < 3.0 or absf(point.z) < 3.0) and kind != "mob":
			continue
		if not _is_free(point, spacing):
			continue
		match kind:
			"res":
				_spawn_resource(id, point, rng)
			"mob":
				var mob := Mob.create(id)
				mob.position = point
				spawned.add_child(mob)
			"deco":
				_spawn_deco(id, point, rng)
		_placed.append(point)
		created += 1


func _spawn_resource(item_id: String, point: Vector3, rng: RandomNumberGenerator) -> void:
	var family: String = GameData.ITEMS[item_id].get("family", "")
	var scene: PackedScene = {"wood": TREE_SCENE, "stone": ROCK_SCENE, "fiber": FIBER_SCENE}.get(family, BUSH_SCENE)
	var node: ResourceNode = scene.instantiate()
	node.item_id = item_id
	node.position = point
	var visual := node.get_node_or_null("Visual") as Node3D
	if visual:
		visual.rotation.y = rng.randf_range(0.0, TAU)
		visual.scale = Vector3.ONE * rng.randf_range(0.85, 1.2)
	spawned.add_child(node)


## Décor des zones : gros rochers dans les collines, sapins sombres, cristaux de glace.
func _spawn_deco(kind: String, point: Vector3, rng: RandomNumberGenerator) -> void:
	var path: String = {"boulder": "res://assets/models/rock.glb", "pine": "res://assets/models/tree.glb",
		"crystal": "res://assets/models/crystal.glb"}[kind]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = point
	var model: Node3D = (load(path) as PackedScene).instantiate()
	model.rotation.y = rng.randf_range(0, TAU)
	var s := rng.randf_range(2.2, 4.2) if kind == "boulder" else rng.randf_range(1.4, 2.2) if kind == "pine" else rng.randf_range(0.9, 1.8)
	model.scale = Vector3.ONE * s
	body.add_child(model)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = {"boulder": 0.8 * s, "pine": 0.4 * s, "crystal": 0.45 * s}[kind]
	cylinder.height = 3.0
	shape.shape = cylinder
	shape.position.y = 1.5
	body.add_child(shape)
	var tint := Color(0.75, 0.82, 0.95) if kind == "pine" else Color(1.15, 1.12, 1.2) if zone_tint_white(point) else Color(0.95, 0.9, 0.85)
	if kind != "crystal":
		Snow.apply_cover(model, 0.7, PackedStringArray(), tint)
	else:
		var light := OmniLight3D.new()
		light.light_color = Color(0.6, 0.85, 1.0)
		light.light_energy = 0.8
		light.omni_range = 4.0
		light.position.y = 1.2
		body.add_child(light)
	add_child(body)


func zone_tint_white(point: Vector3) -> bool:
	return GameData.zone_at(point).get("id", "") == "crocs"


## Neige qui tombe autour de la caméra : fins flocons nombreux, gros flocons lents au premier plan.
func _add_snow() -> void:
	var layers := [
		["SnowFine", Snow.create(42.0, 7000, 0.065, 2.2, 0.5)],
		["SnowSoft", Snow.create(26.0, 900, 0.17, 1.2, 1.2)],
	]
	for layer in layers:
		var particles: GPUParticles3D = layer[1]
		particles.name = layer[0]
		$CameraRig.add_child(particles)
		particles.top_level = true
		# La neige suit la caméra : les flocons bougent avec elle, il en tombe donc partout à l'écran,
		# même quand on court (avant, la zone d'arrivée restait vide le temps que les flocons tombent).
		particles.local_coords = true
		_snow_layers.append(particles)


func _process(_delta: float) -> void:
	CombatFx.watchdog()
	var c: Vector3 = $CameraRig.global_position
	var t := Time.get_ticks_msec() * 0.001
	# Le vent tourne doucement et souffle par rafales (plus fort dans les Crocs du Nord)
	var gust := 1.0 + (0.8 if c.z < -60.0 else 0.0)
	var wind := Vector3((0.25 + 0.2 * sin(t * 0.23)) * gust, -1.0, 0.12 * sin(t * 0.17 + 1.0) * gust)
	for particles in _snow_layers:
		particles.global_position = Vector3(c.x, 14.0, c.z - 4.0)
		(particles.process_material as ParticleProcessMaterial).direction = wind


## Habillage d'hiver : sol enneigé scintillant, neige posée sur la ville, forêt tout autour,
## lumière de fin d'après-midi et lanternes allumées.
func _dress_winter(rng: RandomNumberGenerator) -> void:
	($Ground/Mesh as MeshInstance3D).material_override = Snow.ground_material()
	Snow.apply_cover($Hub, 0.6, PackedStringArray(["Plaza", "ChristmasTree", "Palisade", "Garland"]))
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
	while transforms.size() < 900:
		var p := Vector3(rng.randf_range(-half - 30, half + 30), 0.0, rng.randf_range(-half - 30, half + 30))
		# Forêt dense au-delà du bord de la carte
		if absf(p.x) < half - 1.0 and absf(p.z) < half - 1.0:
			continue
		var s := rng.randf_range(1.2, 2.4)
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
	navmesh.cell_size = 0.3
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


func _is_free(point: Vector3, spacing: float) -> bool:
	for other in _placed:
		if other.distance_to(point) < spacing:
			return false
	return true
