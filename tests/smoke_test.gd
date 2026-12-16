extends SceneTree
## Test automatique : joue une partie courte sans écran.
## Lancer : godot --headless --fixed-fps 60 --script res://tests/smoke_test.gd

var main: Node
var player: Player
var failed := false


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	CombatFx.hitstop_enabled = false
	await physics_frame
	player = main.get_node("Player")
	_check(GameData.ITEMS.has("hatchet_4") and GameData.ITEMS.has("plank_3") and GameData.ITEMS.has("fish_4"), "objets par tiers générés")
	_check(GameData.ITEMS.has("wood_6") and GameData.ITEMS.has("sword_6") and GameData.get_recipe("armor_6")["station"] == "tanner", "tiers et équipement jusqu'au T6")
	# Carte du monde : 62 zones, T1 aux portes de la ville, jusqu'au T6, toutes reliées
	var tiers := {}
	for id in WorldMap.zones:
		tiers[WorldMap.zones[id]["tier"]] = true
	_check(WorldMap.zones.size() == 62 and tiers.size() == 6, "62 zones du T1 au T6")
	var gates_ok := true
	for dir in WorldMap.TOWN_GATES:
		gates_ok = gates_ok and WorldMap.zone(WorldMap.cell_id(WorldMap.DIRS[dir]))["tier"] == 1
	_check(gates_ok, "chaque porte de la ville mène à une zone T1")
	var seen := {"town": true}
	var todo := ["town"]
	while not todo.is_empty():
		var here: String = todo.pop_back()
		for next in WorldMap.exits(here).values():
			if not seen.has(next):
				seen[next] = true
				todo.append(next)
	_check(seen.size() == 63, "toutes les zones sont accessibles (%d)" % seen.size())
	_check(get_nodes_in_group("mobs").is_empty() and GameData.zone_at(Vector3.ZERO)["id"] == "town", "la ville est fermée et sûre")
	main.travel("givrebranche", "est")
	await physics_frame
	await physics_frame
	var kinds := {}
	for mob in get_nodes_in_group("mobs"):
		kinds[mob.mob_id] = true
	_check(WorldMap.active == "givrebranche" and get_nodes_in_group("mobs").size() >= 15 and kinds.size() == 2,
		"zone T1 chargée par la porte est (%d monstres)" % get_nodes_in_group("mobs").size())
	_check(player.global_position.distance_to(main.zone.arrival_point("ouest")) < 1.0, "arrivée par le côté ouest de la zone")

	# PNJ à leur place et tournés vers la place
	var hilda: Node3D = main.get_node("Npc_Hilda")
	var forward := -hilda.global_basis.z
	_check(forward.dot(-hilda.global_position.normalized()) > 0.8, "Hilda regarde vers la place")
	_check(main.get_node("Npc_Olaf").global_position.length() > 8.0, "Olaf est devant son atelier")

	# Récolte T1 à la main
	await _gather_until("wood", 6)
	await _gather_until("stone", 3)
	_check(player.inventory.count("wood") >= 6 and player.inventory.count("stone") >= 3, "récolte à la main (T1)")
	_check(player.xp > 0, "la récolte donne de l'expérience")
	_check(player.profession_level("lumberjack") >= 2, "Bûcheron niveau %d" % player.profession_level("lumberjack"))
	var oak: ResourceNode = load("res://scenes/world/tree.tscn").instantiate()
	oak.item_id = "wood_3"
	main.spawned.add_child(oak)
	_check(oak != null and "niveau" in player.gather_problem(oak), "le chêne (T3) demande Bûcheron niveau 5")
	var pine: ResourceNode = load("res://scenes/world/tree.tscn").instantiate()
	pine.item_id = "wood_2"
	main.spawned.add_child(pine)
	_check(pine != null and player.gather_problem(pine) != "", "le pin (T2) demande une hache de novice")

	# Retour en ville par la porte ouest de la zone
	main.travel("town", "ouest")
	await physics_frame
	_check(WorldMap.active == "town" and main.zone == null and get_nodes_in_group("mobs").is_empty(), "retour en ville, la zone est déchargée")
	# Ateliers séparés
	_check(not player.craft("plank"), "artisanat refusé loin de la scierie")
	await _go_to(main.get_node("Station_sawmill"))
	_check(player.craft("plank") and player.craft("plank"), "planches sciées à la scierie")
	_check(not player.craft("block"), "les blocs ne se taillent pas à la scierie")
	player.inventory.add("wood", 4)
	player.inventory.add("stone", 2)
	await _go_to(main.get_node("Station_toolmaker"))
	_check(player.craft("hatchet_1"), "hache du débutant fabriquée chez Olaf")
	player.inventory.add("plank", 3)
	player.inventory.add("block", 2)
	_check(player.craft("hatchet_2"), "hache du novice (T2) fabriquée")
	_check(player.gather_problem(pine) == "", "la hache du novice permet de couper le pin")

	# Banque
	await _go_to(main.get_node("Npc_Aldric"))
	var wood := player.inventory.count("wood")
	player.inventory.add("berries", 4)
	_check(player.deposit("berries"), "objets déposés au coffre")
	_check(player.bank.count("berries") == 4 and player.inventory.count("berries") == 0, "le coffre garde les objets")
	_check(player.withdraw("berries", 1) and player.inventory.count("berries") == 1, "objet repris du coffre")
	_check(player.inventory.count("wood") == wood, "le reste du sac n'a pas bougé")

	# Quête des loups chez Hilda
	_check(player.quest_to_offer("Hilda") == "loups" and player.npc_marker("Hilda") == "!", "Hilda propose une quête (!)")
	player.accept_quest("loups")
	_check(player.quest_status("loups").get("type", "") == "kill", "quête des loups acceptée")

	# Combat : un vrai loup, avec une compétence
	main._travel_cooldown = 0.0
	main.travel("givrebranche", "est")
	await physics_frame
	player.inventory.add("stone_sword", 1)
	player.equip("stone_sword")
	var level_before := player.level
	var xp_before := player.xp
	var wolf := _nearest_mob("wolf")
	player.interact(wolf)
	await _wait_until(func() -> bool: return player.get_target() == null or player._flat_distance(wolf.global_position) < 3.0, 20.0)
	player.use_ability("q")
	_check(player.mana < player.max_mana, "la compétence coûte du mana")
	await _wait_until(func() -> bool: return wolf.is_dead() or player.is_dead(), 40.0)
	_check(wolf.is_dead(), "loup vaincu")
	await physics_frame
	var carcass: Carcass = null
	for c in get_nodes_in_group("carcasses"):
		carcass = c
	_check(carcass != null and player.inventory.count("hide") == 0, "le loup tombe et laisse sa dépouille")
	var hides_before := player.inventory.count("hide")
	player.interact(carcass)
	await _wait_until(func() -> bool: return player.inventory.count("hide") > hides_before, 15.0)
	_check(player.inventory.count("hide") >= 2, "peau récupérée en dépeçant")
	_check(player.profession_level("skinner") >= 1 and player.profession_xp("skinner") > 0, "métier de dépeceur : expérience gagnée")
	_check(player.level > level_before or player.xp > xp_before, "expérience gagnée en tuant un loup")
	for i in 4:
		player.on_mob_killed(wolf)
	_check(player.quest_state("loups") == "ready" and player.npc_marker("Hilda") == "?", "quête prête à rendre (?)")
	var potions := player.inventory.count("potion_health")
	_check(player.turn_in_quest("loups") and player.inventory.count("potion_health") == potions + 3, "quête rendue, récompense reçue")

	# Statuts des monstres et compétences de zone
	var target := _nearest_mob("boar")
	target.apply_status("slow", 2.0)
	target.apply_status("stun", 1.0)
	_check(target.has_status("slow") and target.has_status("stun"), "ralentissement et étourdissement")

	# Roulade : invulnérable pendant la roulade
	await _wait_until(func() -> bool: return player.roll_cooldown <= 0.0, 3.0)
	var hp := player.health.current
	var goal := player.global_position + Vector3(0, 0, 12)
	player.move_to(goal)
	player.roll(Vector3(1, 0, 0))
	_check(player.is_rolling(), "roulade lancée")
	player.take_damage(10.0)
	_check(player.health.current == hp, "invulnérable pendant la roulade")
	await _wait_until(func() -> bool: return not player.is_rolling(), 2.0)
	_check(player._move_target != null, "après la roulade, le héros reprend sa course sans recliquer")
	player._move_target = null

	# Quête de classe (Gardien) : pierres, 3 loups, puis forger la lame chez Brann
	var cq := player.class_quest_id()
	_check(player.quest_status(cq).get("type", "") in ["gather", "kill"], "quête de classe en cours")
	player.inventory.add("stone", 8)
	for i in 3:
		player.on_mob_killed(wolf)
	_check(player.quest_status(cq).get("type", "") == "craft" and player.npc_marker("Brann") == "!", "étape « forger l'arme » (! chez Brann)")
	player.inventory.add("plank", 2)
	player.inventory.add("wolf_fang", 3)
	main._travel_cooldown = 0.0
	main.travel("town", "ouest")
	await physics_frame
	await _go_to(main.get_node("Station_forge"))
	_check(player.craft("lame_gardien"), "lame du Gardien forgée")
	_check(player.quest_state(cq) == "done" and player.equipment["weapon"] == "lame_gardien", "quête terminée, arme équipée")
	_check(player.skill_set() == ClassData.KITS["gardien"]["skills"], "6 compétences du Gardien (notes)")
	player.level = maxi(player.level, 8)
	player.use_ability("w")
	_check(player.buffs.has("bastion"), "Bastion d'Acier actif")
	var hp2 := player.health.current
	player.take_damage(10.0)
	_check(player.health.current > hp2 - 10.0, "dégâts réduits (passif + Bastion)")
	player.use_ability("e", player.global_position + Vector3(4, 0, 0))
	_check(player.is_dashing(), "Charge du Rempart")
	await _wait_until(func() -> bool: return not player.is_dashing(), 2.0)
	player.mana = player.max_mana
	_check(Player.SKILL_KEYS.size() == 3, "3 compétences jouables (Q W E)")
	_check(player.choose_skill(1, 1) and player.skill_for_key("w") == "g_egide", "Égide choisie à la place de Bastion sur W")
	player.use_ability("w")
	_check(player.shield > 0.0, "Égide Protectrice : bouclier")
	_check(player.to_save()["skill_choice"] == [0, 1, 0], "choix des compétences sauvegardé")
	var hud_node: Node = main.get_node_or_null("HUD")
	if hud_node == null:
		for child in main.get_children():
			if child.get("_combo") != null:
				hud_node = child
	_check(hud_node != null and int(hud_node.get("_combo_best")) > 0, "compteur de combo")
	# Toutes les classes : chaque kit a 6 compétences et 3 passifs valides
	var kits_ok := true
	for hero_id in ClassData.KITS:
		var kit: Dictionary = ClassData.KITS[hero_id]
		kits_ok = kits_ok and kit["skills"].size() == 6 and ClassData.SKILLS.has(kit["rmb"]) and ClassData.PASSIVES[hero_id].size() == 3
		for sid in kit["skills"]:
			kits_ok = kits_ok and ClassData.SKILLS.has(sid)
	_check(kits_ok, "6 classes complètes")
	main._travel_cooldown = 0.0
	main.travel("givrebranche", "est")
	await physics_frame
	var boar := _nearest_mob("boar")
	boar.apply_dot("poison", 2.0, 5.0, 2, player)
	boar.apply_dot("poison", 2.0, 5.0, 2, player)
	_check(boar.statuses["poison"]["stacks"] == 2, "poison cumulable (2 charges)")
	boar.apply_status("mark", 8.0, 0.12, player)
	_check(is_equal_approx(boar.damage_taken_factor(), 1.12), "Marque du chasseur : +12 % de dégâts reçus")
	_check(not player.can_craft("arc_chasseur"), "arme d'une autre classe refusée")
	var save := player.to_save()
	_check(save.has("bank") and save.has("quests") and save.has("level") and save.has("professions"), "sauvegarde complète (métiers compris)")
	_check(GameData.get_recipe("potion_health")["station"] == "alchemist" and GameData.get_recipe("leather")["station"] == "tanner", "chaque artisan a son métier")
	_check(SaveData.validate_name("Ab") != "" and SaveData.validate_name("Héros_01") == "", "validation du nom")

	# Passage vers la zone voisine (est) : Collines de Pierregel, T2
	main._travel_cooldown = 0.0
	main._on_zone_exit("est")
	await physics_frame
	_check(WorldMap.active == "pierregel" and WorldMap.zone("pierregel")["tier"] == 2, "passage vers la zone T2 voisine")
	print("Niveau : ", player.level, "  XP : ", player.xp, "  vie : ", player.health.current)
	print("RÉSULTAT : ", "ÉCHEC" if failed else "OK")
	quit(1 if failed else 0)


func _go_to(node: Node3D) -> void:
	player.interact(node)
	await _wait_until(func() -> bool: return player._flat_distance(node.global_position) < 3.2, 25.0)
	await physics_frame


func _gather_until(item: String, amount: int) -> void:
	while player.inventory.count(item) < amount:
		var node := _nearest_resource(item)
		if node == null:
			_check(false, "trouver une ressource " + item)
			return
		player.interact(node)
		await _wait_until(func() -> bool: return player.inventory.count(item) >= amount or not node.can_gather(), 60.0)


func _nearest_resource(item_id: String) -> ResourceNode:
	var best: ResourceNode = null
	for node in get_nodes_in_group("resources"):
		if node.item_id != item_id or not node.can_gather():
			continue
		if best == null or node.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = node
	return best


func _nearest_mob(mob_id: String) -> Mob:
	var best: Mob = null
	for mob in get_nodes_in_group("mobs"):
		if mob.mob_id != mob_id or mob.is_dead():
			continue
		if best == null or mob.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = mob
	return best


func _wait_until(condition: Callable, timeout_seconds: float) -> void:
	var frames := int(timeout_seconds * 60.0)
	for i in frames:
		if condition.call():
			return
		await physics_frame
	push_error("Délai dépassé")
	failed = true


func _check(ok: bool, what: String) -> void:
	print(("  ✓ " if ok else "  ✗ ") + what)
	if not ok:
		failed = true
