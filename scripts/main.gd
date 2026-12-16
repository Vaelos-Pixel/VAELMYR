extends Node3D
## Scène principale : la ville fermée de Vaelmyr. Ses portes (est, ouest, sud) mènent aux zones T1
## du monde ; chaque zone a des passages vers ses voisines, jusqu'aux zones T6 (voir WorldMap et Zone).
## Une seule zone est chargée à la fois, à l'écart de la ville.
## Les habitants et les ateliers sont placés sur les repères « Spot_* » et « Station_* » de la ville.

@export var map_size := 120.0 ## la ville et ses abords (forêt autour des remparts)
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
	_build_portal_square()
	_build_town_gates()
	_dress_winter(rng)
	WorldMap.active = "town"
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
	_build_jeweler_stall(at)
	_build_auction_house(at)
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


## L'échoppe de Séraphine, la joaillière, à côté du portail : un comptoir, des gemmes qui brillent
## sous une petite lanterne, et un auvent violet.
func _build_jeweler_stall(portal_at: Vector3) -> void:
	var spot := portal_at + Vector3(-6.0, 0, 1.5)
	var npc := Npc.create("Séraphine")
	npc.position = spot
	var d := portal_at + Vector3(0, 0, 5.0) - spot
	npc.rotation.y = atan2(-d.x, -d.z)
	add_child(npc)
	_placed.append(spot)
	var stall := Node3D.new()
	stall.name = "JewelerStall"
	stall.position = spot
	stall.rotation.y = npc.rotation.y
	add_child(stall)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.27, 0.16)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.36, 0.18, 0.5)
	var velvet := StandardMaterial3D.new()
	velvet.albedo_color = Color(0.45, 0.08, 0.12)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.95, 0.78, 0.36)
	trim.metallic = 0.6
	# Comptoir devant elle (le modèle regarde vers -Z)
	_add_box(Vector3(2.2, 0.9, 0.7), Vector3(0, 0.45, -1.1), wood, stall)
	_add_box(Vector3(2.0, 0.05, 0.55), Vector3(0, 0.93, -1.1), velvet, stall)
	_add_box(Vector3(2.3, 0.06, 0.06), Vector3(0, 0.9, -1.46), trim, stall)
	for x in [-1.0, 1.0]:
		_add_box(Vector3(0.1, 2.5, 0.1), Vector3(x * 1.15, 1.25, -1.4), wood, stall)
		_add_box(Vector3(0.1, 2.5, 0.1), Vector3(x * 1.15, 1.25, 0.6), wood, stall)
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(2.7, 0.6, 2.4)
	roof.mesh = prism
	roof.material_override = cloth
	roof.position = Vector3(0, 2.8, -0.4)
	roof.rotation.y = PI / 2
	stall.add_child(roof)
	# Gemmes en vitrine, une par élément
	var k := 0
	for el in Content.GEM_ORDER:
		var gem := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		shape.top_radius = 0.0
		shape.bottom_radius = 0.1
		shape.height = 0.16
		shape.radial_segments = 6
		gem.mesh = shape
		var m := StandardMaterial3D.new()
		m.albedo_color = Content.GEMS[el]["color"]
		m.emission_enabled = true
		m.emission = Content.GEMS[el]["color"]
		m.emission_energy_multiplier = 1.6
		gem.material_override = m
		gem.position = Vector3(-0.66 + k * 0.44, 1.06, -1.1)
		gem.rotation.x = PI
		stall.add_child(gem)
		k += 1
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.85, 0.7, 1.0)
	lamp.light_energy = 1.6
	lamp.omni_range = 4.5
	lamp.position = Vector3(0, 2.1, -1.0)
	stall.add_child(lamp)
	var sign := Label3D.new()
	sign.text = "◆ Joaillerie ◆"
	sign.font_size = 56
	sign.pixel_size = 0.006
	sign.outline_size = 10
	sign.modulate = Color(0.95, 0.82, 1.0)
	sign.position = Vector3(0, 4.3, -0.4)
	sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	stall.add_child(sign)


## L'hôtel des ventes d'Octave, sur la grande place : un grand comptoir sous un auvent bleu et or,
## un tableau d'annonces couvert d'affiches, des caisses, des sacs et une balance.
func _build_auction_house(_portal_at: Vector3) -> void:
	# Sur la grande place, côté est : Octave regarde la fontaine.
	var spot := Vector3(8.5, 0, -3.5)
	var npc := Npc.create("Octave")
	npc.position = spot
	var d := Vector3.ZERO - spot
	npc.rotation.y = atan2(-d.x, -d.z)
	add_child(npc)
	_placed.append(spot)
	var hall := Node3D.new()
	hall.name = "AuctionHouse"
	hall.position = spot
	hall.rotation.y = npc.rotation.y
	add_child(hall)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.4, 0.26, 0.15)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.25, 0.16, 0.1)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.16, 0.26, 0.5)
	var cloth2 := StandardMaterial3D.new()
	cloth2.albedo_color = Color(0.9, 0.78, 0.45)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.93, 0.88, 0.74)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.95, 0.78, 0.36)
	trim.metallic = 0.7
	trim.roughness = 0.35
	var sack := StandardMaterial3D.new()
	sack.albedo_color = Color(0.7, 0.6, 0.42)
	# Grand comptoir en L devant Octave (le modèle regarde vers -Z), plateau doré
	_add_box(Vector3(3.2, 1.0, 0.75), Vector3(0, 0.5, -1.15), wood, hall)
	_add_box(Vector3(3.3, 0.06, 0.85), Vector3(0, 1.02, -1.15), dark, hall)
	_add_box(Vector3(3.3, 0.08, 0.06), Vector3(0, 0.98, -1.58), trim, hall)
	_add_box(Vector3(0.75, 1.0, 1.6), Vector3(1.6, 0.5, -0.2), wood, hall)
	for k in 3:  # panneaux sculptés sur la façade du comptoir
		_add_box(Vector3(0.8, 0.6, 0.04), Vector3(-1.05 + k * 1.05, 0.5, -1.54), dark, hall)
	# Poteaux et auvent rayé bleu et or
	for x in [-1.7, 1.7]:
		for z in [-1.6, 1.0]:
			_add_box(Vector3(0.14, 3.0, 0.14), Vector3(x, 1.5, z), dark, hall)
	for k in 7:
		var stripe := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.52, 0.06, 3.1)
		stripe.mesh = b
		stripe.material_override = cloth if k % 2 == 0 else cloth2
		stripe.position = Vector3(-1.56 + k * 0.52, 3.05 + 0.0, -0.3)
		stripe.rotation.x = -0.22
		hall.add_child(stripe)
	# Tableau d'annonces derrière Octave, couvert d'affiches
	_add_box(Vector3(2.6, 1.5, 0.1), Vector3(0, 2.0, 0.95), dark, hall)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 9:
		var poster := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(rng.randf_range(0.3, 0.45), rng.randf_range(0.35, 0.5), 0.02)
		poster.mesh = q
		poster.material_override = paper
		poster.position = Vector3(-0.95 + (k % 3) * 0.95 + rng.randf_range(-0.1, 0.1), 1.55 + (k / 3) * 0.42, 0.89)
		poster.rotation.z = rng.randf_range(-0.12, 0.12)
		hall.add_child(poster)
	# Balance de marchand sur le comptoir, petites piles de pièces
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 0.03, 0.03)
	beam.mesh = bm
	beam.material_override = trim
	beam.position = Vector3(-0.9, 1.45, -1.15)
	hall.add_child(beam)
	_add_box(Vector3(0.04, 0.4, 0.04), Vector3(-0.9, 1.25, -1.15), trim, hall)
	for side in [-1.0, 1.0]:
		var pan := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.12
		c.bottom_radius = 0.08
		c.height = 0.04
		pan.mesh = c
		pan.material_override = trim
		pan.position = Vector3(-0.9 + side * 0.28, 1.22, -1.15)
		hall.add_child(pan)
	for k in 4:
		var coins := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.06
		c.bottom_radius = 0.06
		c.height = 0.03 + k * 0.025
		coins.mesh = c
		coins.material_override = trim
		coins.position = Vector3(0.5 + k * 0.16, 1.06 + c.height * 0.5, -1.2 + (k % 2) * 0.12)
		hall.add_child(coins)
	# Caisses et sacs de marchandises
	_add_box(Vector3(0.7, 0.7, 0.7), Vector3(-2.3, 0.35, 0.4), wood, hall)
	_add_box(Vector3(0.55, 0.55, 0.55), Vector3(-2.25, 0.98, 0.35), dark, hall)
	_add_box(Vector3(0.7, 0.6, 0.7), Vector3(-2.4, 0.3, -0.5), wood, hall)
	for k in 3:
		var bag := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.28
		sp.height = 0.62
		sp.radial_segments = 10
		sp.rings = 6
		bag.mesh = sp
		bag.material_override = sack
		bag.position = Vector3(2.4, 0.3, -1.0 + k * 0.55)
		hall.add_child(bag)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.85, 0.6)
	lamp.light_energy = 1.4
	lamp.omni_range = 5.0
	lamp.position = Vector3(0, 2.4, -1.0)
	hall.add_child(lamp)
	var sign := Label3D.new()
	sign.text = "⚖ Hôtel des ventes ⚖"
	sign.font_size = 60
	sign.pixel_size = 0.006
	sign.outline_size = 10
	sign.modulate = Color(1.0, 0.88, 0.55)
	sign.position = Vector3(0, 4.0, -0.4)
	sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	hall.add_child(sign)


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
	var p := portal as Portal
	if p.exit:
		leave_dungeon()
	elif p.locked:
		var i := Content.TOWER_ORDER.find(p.target)
		player.message.emit("Ce portail est scellé : vaincs d'abord le seigneur de l'étage %d." % i)
	elif p.target != "":
		enter_dungeon(p.target)
	else:
		hud.open_dungeon_picker()


static func is_tower(id: String) -> bool:
	return id == Content.TOWER_HALL or Content.TOWER.has(id)


func enter_dungeon(id: String) -> void:
	if not Content.DUNGEONS.has(id) and not is_tower(id):
		return
	if dungeon != null:
		if not is_tower(dungeon.dungeon_id):
			return
		# Dans la tour : on passe du hall à un étage (ou l'inverse) sans repasser par la ville.
		var old := dungeon
		dungeon = null
		old.queue_free()
		hud.on_dungeon_left()
	player.dismount()
	dungeon = TowerDungeon.make(id) if is_tower(id) else Dungeon.create(id)
	dungeon.position = DUNGEON_ORIGIN
	add_child(dungeon)
	_set_dungeon_mood(dungeon)
	dungeon.finished.connect(_on_dungeon_finished)
	player.in_dungeon = id
	player.global_position = dungeon.entrance()
	player.reset_physics_interpolation()
	$CameraRig.snap()
	player.move_to(player.global_position)
	hud.on_dungeon_entered(dungeon)


func leave_dungeon() -> void:
	if dungeon == null:
		return
	player.in_dungeon = ""
	var spot := portal_spot()
	player.global_position = spot + (-spot).normalized() * 3.0 + Vector3(0, 0.1, 0)  # côté ville
	player.reset_physics_interpolation()
	$CameraRig.snap()
	player.move_to(player.global_position)
	dungeon.queue_free()
	dungeon = null
	_set_dungeon_mood(null)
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
	# Le héros tombe à terre et se relève sur place après Player.DOWN_TIME (immunisé jusqu'à sa
	# prochaine attaque) : la zone et le donjon restent chargés.
	save_game()


# --- Voyage entre la ville et les zones -----------------------------------------------

var zone: Zone
var island: Island
var _travel_cooldown := 0.0


## Portes de la ville : une arche lumineuse au bout de chaque route, et un panneau vers la zone T1.
func _build_town_gates() -> void:
	for dir in WorldMap.TOWN_GATES:
		var d: Vector2i = WorldMap.DIRS[dir]
		var axis := Vector3(d.x, 0, d.y)
		var side := Vector3(-d.y, 0, d.x)
		var target := WorldMap.cell_id(d)
		var info := WorldMap.zone(target)
		# Fond du passage : on ne sort pas dans la forêt, on change de zone
		var stop := StaticBody3D.new()
		var stop_shape := CollisionShape3D.new()
		var stop_box := BoxShape3D.new()
		stop_box.size = Vector3(1, 6, 12) if d.x != 0 else Vector3(12, 6, 1)
		stop_shape.shape = stop_box
		stop.add_child(stop_shape)
		stop.position = axis * (GameData.HUB_RADIUS + 4.0) + Vector3(0, 3, 0)
		add_child(stop)
		var area := Area3D.new()
		area.name = "TownExit_" + dir
		area.collision_layer = 0
		area.collision_mask = 0xFFFF
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.5, 3, 9) if d.x != 0 else Vector3(9, 3, 2.5)
		shape.shape = box
		area.add_child(shape)
		area.position = axis * (GameData.HUB_RADIUS + 1.6) + Vector3(0, 1.5, 0)
		add_child(area)
		var gate_dir: String = dir
		area.body_entered.connect(func(body: Node3D):
			if body is Player and zone == null and dungeon == null:
				travel(target, gate_dir))
		var glow := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(7.5, 4.0)
		glow.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(info["color"], 0.35)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		glow.material_override = mat
		glow.position = axis * (GameData.HUB_RADIUS + 2.6) + Vector3(0, 2.0, 0)
		glow.rotation.y = atan2(float(d.x), float(d.y))
		add_child(glow)
		var label := Label3D.new()
		label.text = "%s\nZone %s" % [info["name"], WorldMap.tier_text(info)]
		label.font_size = 40
		label.pixel_size = 0.007
		label.outline_size = 12
		label.modulate = Color(info["color"]).lerp(Color.WHITE, 0.35)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = axis * (GameData.HUB_RADIUS - 1.0) + side * 4.6 + Vector3(0, 3.4, 0)
		add_child(label)


## Change de zone. via : direction du passage emprunté (on arrive par le côté opposé) ;
## vide = téléportation au centre de la zone (panneau admin).
func travel(target: String, via: String = "") -> void:
	if target == "" or _travel_cooldown > 0.0 or dungeon != null:
		return
	_travel_cooldown = 1.2
	var arrive: String = WorldMap.OPPOSITE.get(via, "")
	player._clear_target()
	player.cancel_craft()
	_unload_zone()
	var from_island := WorldMap.active == "island"
	var point: Vector3
	if target == "town":
		var d: Vector2i = WorldMap.DIRS.get(arrive, Vector2i(0, 1))
		point = Vector3(d.x, 0, d.y) * (GameData.HUB_RADIUS - 5.0) + Vector3(0, 0.1, 0)
		if arrive == "":
			point = player.spawn_position
		var maren := get_node_or_null("Npc_Maren") as Node3D
		if from_island and maren:
			point = maren.global_position - maren.global_transform.basis.z * 2.0 + Vector3(0, 0.1, 0)
	elif target == "island":
		island = Island.create(player.island_level, player.mounts, player)
		add_child(island)
		point = island.arrival_point()
	else:
		zone = Zone.create(target)
		add_child(zone)
		zone.exit_reached.connect(_on_zone_exit)
		point = zone.arrival_point(arrive)
	WorldMap.active = target
	player.global_position = point
	player.velocity = Vector3.ZERO
	player._move_target = null
	player.reset_physics_interpolation()
	$CameraRig.snap()
	player._zone_timer = 0.0
	_apply_zone_mood(WorldMap.zone(target))
	if hud.has_method("flash_travel"):
		hud.flash_travel()
	Sfx.play("portal", -6.0)


func _on_zone_exit(dir: String) -> void:
	if zone == null or _travel_cooldown > 0.0:
		return
	travel(zone.zone_exits.get(dir, ""), dir)


func _unload_zone() -> void:
	if island != null:
		remove_child(island)
		island.queue_free()
		island = null
	if zone == null:
		return
	remove_child(zone)
	zone.queue_free()
	zone = null


## Après une amélioration : l'île est reconstruite autour du joueur (nouvel îlot, passerelle).
func rebuild_island() -> void:
	if island == null:
		return
	var keep := player.global_position
	remove_child(island)
	island.queue_free()
	island = Island.create(player.island_level, player.mounts, player)
	add_child(island)
	player.global_position = keep
	player.reset_physics_interpolation()


## Tour de l'Ombre : soleil voilé, brouillard teinté de l'élément, pas de neige. null = ambiance normale.
var _mood_saved := {}


func _set_dungeon_mood(d: Dungeon) -> void:
	var env: Environment = $WorldEnvironment.environment
	var sun: DirectionalLight3D = $Sun
	var tower := d != null and d is TowerDungeon
	if tower and _mood_saved.is_empty():
		_mood_saved = {"sun": sun.light_energy, "ambient": env.ambient_light_energy, "fog": env.fog_density,
			"fog_color": env.fog_light_color}
	if tower:
		var tint: Color = d.info["color"]
		sun.light_energy = 0.22
		env.ambient_light_energy = 0.2
		env.fog_density = 0.004
		env.fog_light_color = tint.darkened(0.75)
	elif not _mood_saved.is_empty():
		sun.light_energy = _mood_saved["sun"]
		env.ambient_light_energy = _mood_saved["ambient"]
		env.fog_density = _mood_saved["fog"]
		env.fog_light_color = _mood_saved["fog_color"]
		_mood_saved = {}
	for particles in _snow_layers:
		particles.visible = not tower


## Ambiance : brouillard plus épais dans les marais, plus froid et bleuté en altitude.
func _apply_zone_mood(info: Dictionary) -> void:
	var env: Environment = $WorldEnvironment.environment
	var tier := int(info.get("tier", 0))
	env.fog_density = 0.0022 + 0.0007 * tier + (0.0025 if info.get("biome", "") == "marais" else 0.0)
	env.fog_light_color = Color(0.82, 0.86, 0.93).lerp(Color(0.62, 0.66, 0.82) if tier < 5 else Color(0.7, 0.62, 0.7), tier / 8.0)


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
		if GameData.NPCS[npc_name].get("where", "town") != "town":
			continue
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


func _process(delta: float) -> void:
	CombatFx.watchdog()
	_travel_cooldown = maxf(0.0, _travel_cooldown - delta)
	var c: Vector3 = $CameraRig.global_position
	var t := Time.get_ticks_msec() * 0.001
	# Le vent tourne doucement et souffle par rafales (plus fort dans les Crocs du Nord)
	var gust := 1.0 + 0.15 * float(WorldMap.zone(WorldMap.active).get("tier", 0))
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
	# Forêt dense tout autour des remparts : la ville est fermée, on n'en sort que par ses portes.
	while transforms.size() < 1100:
		var a := rng.randf_range(0, TAU)
		var r := rng.randf_range(GameData.HUB_RADIUS + 3.5, map_size)
		var p := Vector3(cos(a), 0.0, sin(a)) * r
		var in_corridor := false
		for dir in WorldMap.TOWN_GATES:
			var d: Vector2i = WorldMap.DIRS[dir]
			var along := p.x * d.x + p.z * d.y
			var across := absf(p.x * d.y - p.z * d.x)
			if along > 0.0 and across < 6.0 and r < GameData.HUB_RADIUS + 12.0:
				in_corridor = true
		if in_corridor:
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
	# Ombres plus précises : moins loin mais en 4 cascades fondues, peu de flou, biais réduits.
	sun.shadow_blur = 0.8
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 58.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 0.6
	env.ssao_detail = 0.7
	env.ssil_enabled = true
	env.ssil_radius = 3.0
	env.ssil_intensity = 0.7
	# Textures nettes de près comme de loin (filtrage anisotrope sur tous les modèles)
	get_tree().node_added.connect(_sharpen_node)
	for node in find_children("*", "MeshInstance3D", true, false):
		_sharpen_node(node)


var _sharpened := {}


func _sharpen_node(node: Node) -> void:
	if not node is MeshInstance3D:
		return
	var mesh := (node as MeshInstance3D).mesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		if mat is BaseMaterial3D and not _sharpened.has(mat.get_instance_id()):
			_sharpened[mat.get_instance_id()] = true
			(mat as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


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
