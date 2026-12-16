extends SceneTree
## Test automatique des nouveaux systèmes : argent, montures, donjon, calendrier de l'Avent, paramètres, manette.
## Lancer : godot --headless --fixed-fps 60 --script res://tests/systems_test.gd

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
	# Écuyer, portail, écurie
	_check(main.find_child("Npc_Rurik", true, false) != null, "Rurik l'écuyer est là")
	_check(get_nodes_in_group("portals").size() == 1, "portail des donjons en ville")
	# Paramètres et manette
	_check(InputMap.has_action("pause_menu") and InputMap.has_action("pad_attack") and InputMap.has_action("toggle_mount"), "actions manette et menu")
	_check(Gamepad.label("ability_q", false) == "X" and Gamepad.label("ability_q", true) == "Carré" and Gamepad.label("potion_health", true) == "L2", "boutons Xbox et PS4")
	Settings.set_value("audio/Musique", 0.3)
	_check(absf(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Musique"))) - 0.3) < 0.01, "volume de la musique appliqué")
	Settings.rebind("toggle_mount", KEY_H)
	_check(Settings.key_of("toggle_mount") == "H", "changement de touche")
	Settings.rebind("toggle_mount", KEY_A)
	# Argent et quête de l'âne
	player.add_silver(50)
	_check(player.silver == 50, "pièces d'argent")
	_check(not player.mount_up(), "pas de monture au départ")
	player.accept_quest("ane")
	player.inventory.add("berries", 8)
	for i in 3:
		player._count_step("kill", "wolf", 1)
	player._update_quests()
	_check(player.quest_state("ane") == "ready", "quête de l'âne prête")
	player.turn_in_quest("ane")
	_check(player.mounts.has("ane") and player.silver == 200, "âne gagné avec 150 pièces")
	_check(player.equipment["mount"] == "mount_ane" and player.mount_id == "ane", "l'âne est un objet, équipé dans l'emplacement Monture")
	_check(player.titles.has("cavalier"), "titre « Cavalier » à la première monture")
	# Poids : l'âne ajoute 250 kg, la surcharge ralentit
	var cap := player.carry_capacity()
	player.unequip("mount")
	_check(player.inventory.count("mount_ane") == 1 and player.mount_id == "" and is_equal_approx(cap - player.carry_capacity(), 250.0),
		"déséquipée, la monture revient dans le sac (-250 kg)")
	player.equip("mount_ane")
	_check(player.mount_id == "ane" and is_equal_approx(player.carry_capacity(), cap), "rééquipée : +250 kg")
	var light := player.speed_multiplier()
	player.inventory.add("stone_4", 200)
	_check(player.load_ratio() > 1.0 and player.speed_multiplier() < light * 0.9, "surchargé : plus lent")
	player.inventory.remove("stone_4", 200)
	_check(is_equal_approx(player.speed_multiplier(), light), "vitesse normale une fois allégé")
	# En selle : plus rapide, tombe quand on est touché
	var before := player.speed_multiplier()
	_check(player.mount_up(), "monter sur l'âne")
	await physics_frame
	_check(player.is_mounted() and player.speed_multiplier() > before + 0.3, "plus rapide en selle")
	_check(player.anim == null or player.anim.current_animation == "ride", "pose à cheval")
	player.take_damage(1.0)
	_check(not player.is_mounted(), "un coup fait tomber de la monture")
	# Achat du cheval
	_check(not player.buy_mount("cheval"), "pas assez d'argent pour le cheval")
	player.add_silver(2000)
	_check(player.buy_mount("cheval") and player.silver == 700 and player.mount_id == "cheval", "achat du cheval")
	# Calendrier de l'Avent
	var dec10 := {"year": 2026, "month": 12, "day": 10}
	_check(not player.open_advent(11, dec10), "case du lendemain fermée")
	_check(player.open_advent(1, dec10) and player.silver == 800, "case du 1er décembre : 100 pièces")
	_check(not player.open_advent(1, dec10), "une case ne s'ouvre qu'une fois")
	_check(not player.open_advent(3, {"year": 2026, "month": 11, "day": 30}), "fermé hors de décembre")
	_check(player.open_advent(24, {"year": 2026, "month": 12, "day": 24}) and player.mounts.has("renne"), "renne le 24 décembre")
	_check(player.inventory.count("mount_renne") == 1 and player.mount_id == "cheval", "le renne arrive dans le sac")
	_check(player.skins.has("pere_noel") and Content.date_text(player.skins["pere_noel"]) == "24 décembre 2026", "skin Père Noël daté du 24 décembre 2026")
	_check(player.titles.has("esprit_noel") and player.title_text() != "", "titre « Esprit de Noël »")
	player.wear_skin("pere_noel")
	await physics_frame
	_check(player.active_skin == "pere_noel" and GameData.hero_model_path(GameData.selected_hero).ends_with("_santa.glb"), "porter le skin")
	player.set_title("esprit_noel")
	_check(player._nameplate.text.contains("Esprit de Noël"), "titre affiché sous le nom")
	# Sauvegarde
	var data := player.to_save()
	_check(data["silver"] == player.silver and data["mounts"].size() == 3 and data["advent"].size() == 2, "sauvegarde argent, montures, calendrier")
	_check(data["skins"].has("pere_noel") and data["active_title"] == "esprit_noel" and data["equipment"]["mount"] == "mount_cheval",
		"sauvegarde skins, titres, monture équipée")
	player.wear_skin("")
	# Donjon
	player.health.reset()
	main.enter_dungeon("grotte")
	await physics_frame
	var dungeon: Dungeon = main.dungeon
	_check(dungeon != null and player.in_dungeon == "grotte", "entrée dans la Grotte des Loups")
	_check(player.global_position.distance_to(dungeon.global_position) < 20.0, "téléporté dans l'arène")
	await _wait_until(func() -> bool: return dungeon.wave >= 1 and not dungeon.alive.is_empty(), 5.0)
	_check(dungeon.alive.size() == 3, "première vague : 3 loups")
	var silver_before := player.silver
	var guard := 0
	while not dungeon.done and guard < 12:
		guard += 1
		await _wait_until(func() -> bool: return not dungeon.alive.is_empty() or dungeon.done, 6.0)
		for mob in dungeon.alive.duplicate():
			mob._last_attacker = player
			mob.health.damage(99999.0)
		await physics_frame
		player.health.reset()
	_check(dungeon.done, "toutes les vagues et le chef vaincus")
	_check(player.silver - silver_before >= 120 + 6 * 8, "argent gagné dans le donjon (%d)" % (player.silver - silver_before))
	_check(dungeon.find_children("*", "Portal", true, false).size() == 1, "portail de sortie ouvert")
	main.leave_dungeon()
	await physics_frame
	_check(main.dungeon == null and player.in_dungeon == "" and player.global_position.distance_to(main.portal_spot()) < 6.0, "retour en ville près du portail")
	# Or, premium d'une semaine, île personnelle
	main._travel_cooldown = 0.0
	player.gold = 0
	player.premium_until = 0
	player.island_level = 0
	_check(not player.buy_premium() and not player.is_premium(), "premium refusé sans pièces d'or")
	player.add_gold(Content.PREMIUM_GOLD + 50)
	_check(player.buy_premium() and player.is_premium() and player.gold == 50, "premium acheté en pièces d'or")
	_check(absf(player.premium_days_left() - 7.0) < 0.01 and player.island_level == 1, "7 jours de premium, l'île est débloquée")
	var maren := main.get_node_or_null("Npc_Maren")
	_check(maren != null and maren.role == "island", "Maren la passeuse est en ville")
	main.travel("island")
	await physics_frame
	_check(main.island != null and WorldMap.active == "island" and GameData.zone_at(player.global_position)["id"] == "island", "traversée vers l'île")
	_check(main.island.find_children("Bridge_*", "", true, false).is_empty(), "niveau 1 : pas encore d'îlot")
	player.silver = 0
	_check(not player.upgrade_island() and player.island_level == 1, "amélioration refusée sans argent")
	player.add_silver(Content.ISLAND_LEVELS[1]["cost"] + Content.ISLAND_LEVELS[2]["cost"], false)
	_check(player.upgrade_island() and player.upgrade_island() and player.island_level == 3 and player.silver == 0, "île améliorée deux fois avec des pièces d'argent")
	main.rebuild_island()
	await physics_frame
	_check(main.island.find_children("Bridge_*", "", true, false).size() == 2, "deux îlots reliés par des passerelles")
	var berries := player.inventory.count("berries")
	_check(player.harvest_garden("2026-12-16") and not player.harvest_garden("2026-12-16") and player.inventory.count("berries") > berries, "potager : une récolte par jour")
	# Parcelles : maison (coffres, lits, travailleurs), ferme
	_check(player.island_plot_count() == 7 and main.island.find_children("PlotSpot_*", "", true, false).size() == 10, "7 parcelles ouvertes sur 10")
	player.silver = 0
	_check(not player.build_on_plot(0, "house"), "maison refusée sans argent ni matériaux")
	player.add_silver(30000, false)
	player.inventory.add("plank", 60)
	player.inventory.add("block", 10)
	player.inventory.add("cloth", 4)
	_check(player.build_on_plot(0, "house") and player.plot(0)["b"] == "house", "maison construite")
	_check(not player.build_on_plot(0, "farm"), "parcelle déjà occupée")
	_check(not player.hire_worker(0, "lumberjack"), "pas de travailleur sans lit")
	_check(player.add_furniture(0, "chest") and player.add_furniture(0, "bed") and player.hire_worker(0, "lumberjack"), "coffre, lit et bûcheron embauché")
	var wood := player.inventory.count(player.worker_item("lumberjack"))
	_check(player.collect_workers(0, "2099-01-01") == 1 and player.collect_workers(0, "2099-01-01") == 0 and player.inventory.count(player.worker_item("lumberjack")) > wood, "le bûcheron ramène du bois une fois par jour")
	player.inventory.add("stone", 50)
	_check(player.island_store_deposit("stone") and player.island_store.count("stone") > 0 and player.island_store_weight() <= Content.ISLAND_CHEST_KG + 0.01, "objets rangés dans le petit coffre de l'île")
	_check(player.build_on_plot(1, "farm") and player.plant(1, "berries") and not player.harvest_farm(1), "ferme : semis, pas encore mûr")
	player.plot(1)["planted"] = 0
	var b2 := player.inventory.count("berries")
	_check(player.harvest_farm(1) and player.inventory.count("berries") == b2 + 14, "ferme : récolte quand c'est mûr")
	await physics_frame
	_check(main.island.get_node("Plot_0").find_children("*", "", true, false).size() > 3, "la maison apparaît sur la parcelle")
	var hud0 = main.get_node("HUD")
	hud0.open_plot(0)
	_check(hud0._plot_window.visible and hud0._store_grid != null, "fenêtre de la maison avec ses coffres")
	hud0._plot_window.visible = false
	var isle_save := player.to_save()
	_check(isle_save["island_plots"][0]["b"] == "house" and isle_save["island_store"].has("stone"), "parcelles et coffres de l'île sauvegardés")
	_check(isle_save["island_level"] == 3 and int(isle_save["premium_until"]) == player.premium_until and isle_save["gold"] == 50, "or, premium et île sauvegardés")
	main._travel_cooldown = 0.0
	main.travel("town")
	await physics_frame
	_check(main.island == null and WorldMap.active == "town" and player.global_position.distance_to(maren.global_position) < 4.0, "retour en ville auprès de Maren")
	player.premium_until = 0
	_check(not player.is_premium(), "premium expiré")
	_check(player.has_island(), "l'île reste à toi après le premium")
	var hud = main.get_node("HUD")
	hud._admin_action("gear6")
	_check(player.equipment.values().has("sword_6") and player.equipment.values().has("armor_6"), "admin : équipement T6 porté")
	hud._admin_action("premium")
	_check(player.is_premium(), "admin : premium offert")
	# Banque : poids, coffres à acheter
	player.global_position = main.get_node("Npc_Aldric").global_position + Vector3(0, 0, 2.0)
	await physics_frame
	player.bank.items.clear()
	player.bank_chests = 1
	_check(is_equal_approx(player.bank_capacity(), 1000.0) and player.bank_slots() == 40, "1 coffre : 40 emplacements, 1 000 kg")
	player.inventory.add("stone", 400)
	var stone_kg := GameData.item_weight("stone")
	player.deposit("stone")
	_check(player.bank_weight() <= player.bank_capacity() + 0.01 and player.bank.count("stone") == int(floor(1000.0 / stone_kg + 0.0001)), "le coffre s'arrête à 1 000 kg (%d pierres)" % player.bank.count("stone"))
	player.silver = 0
	_check(not player.buy_bank_chest() and player.bank_chests == 1, "coffre refusé sans argent")
	player.add_silver(Content.BANK_CHEST_COSTS[1], false)
	_check(player.buy_bank_chest() and player.bank_chests == 2 and is_equal_approx(player.bank_capacity(), 2000.0), "deuxième coffre acheté : 2 000 kg")
	_check(player.to_save()["bank_chests"] == 2, "coffres sauvegardés")
	hud._refresh_bank()
	_check("kg" in hud._bank_weight.text and hud._bank_tabs.get_child_count() == Content.BANK_CHEST_COSTS.size(), "poids et onglets de coffres affichés à la banque")
	# Boutique : premium 30 jours en or
	player.premium_until = 0
	player.gold = 2700
	_check(player.buy_premium(30) and player.gold == 0 and absf(player.premium_days_left() - 30.0) < 0.01, "boutique : 30 jours de premium pour 2 700 or")
	hud._refresh_shop()
	_check(hud._shop_offers.get_child_count() >= 2, "boutique affichée")
	# Pas de zoom quand une fenêtre est ouverte
	var rig = main.get_node("CameraRig")
	var zoom_before: float = rig.distance
	hud._inventory_window.visible = true
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	rig._unhandled_input(wheel)
	_check(is_equal_approx(rig.distance, zoom_before), "pas de zoom avec l'inventaire ouvert")
	hud._inventory_window.visible = false
	# Métiers : 100 niveaux par tier, le tier suivant s'ouvre au niveau 20
	player.professions.clear()
	_check(player.tier_unlocked("miner", 2) and not player.tier_unlocked("miner", 3), "T1 et T2 ouverts, T3 fermé")
	for i in 200:
		player.gain_profession_xp("miner", 200, 2)
	_check(player.profession_level("miner", 2) >= Professions.UNLOCK_LEVEL and player.tier_unlocked("miner", 3) and player.profession_level("miner", 1) == 1, "mineur T2 monté : T3 débloqué")
	for i in 3000:
		player.gain_profession_xp("miner", 500, 2)
	_check(player.profession_level("miner", 2) == 100, "100 niveaux par tier")
	var prof_save := player.to_save()
	player.professions.clear()
	player.load_save(prof_save)
	_check(player.profession_level("miner", 2) == 100, "niveaux par tier sauvegardés")
	hud._destiny_window.visible = true
	hud._destiny.refresh()
	await process_frame
	_check(hud._destiny.get_child_count() > 0, "panneau du destin affiché")
	hud._destiny_window.visible = false

	# --- Tour de l'Ombre : hall, étage en salles, poussières, seigneur et gemme ---
	player.god_mode = true
	_check(player.tower_floor_open("abysses") and not player.tower_floor_open("cimes"), "seul le 1er étage de la tour est ouvert")
	main.enter_dungeon(Content.TOWER_HALL)
	await process_frame
	var hall_d: Dungeon = main.dungeon
	_check(hall_d is TowerDungeon and hall_d.find_children("*", "Portal", true, false).size() == 5, "hall de la tour : 4 portails d'étage + sortie")
	var sealed: Portal = null
	for portal in hall_d.find_children("*", "Portal", true, false):
		if portal.target == "cimes":
			sealed = portal
	_check(sealed != null and sealed.locked, "portail de l'étage 2 scellé")
	main.enter_dungeon("abysses")
	await process_frame
	await process_frame
	var tower: TowerDungeon = main.dungeon
	_check(tower != null and tower.dungeon_id == "abysses" and not is_instance_valid(hall_d), "du hall à l'étage 1 sans repasser par la ville")
	_check(tower.rooms.size() == 7 and player.global_position.distance_to(tower.global_position + tower.rooms[0]["center"]) < 12.0, "étage en 7 salles (5 gardées), entrée dans la première")
	await _wait_until(func() -> bool: return tower.alive.size() >= 7, 4.0)
	_check(tower.rooms[1]["mobs"].size() == Content.TOWER["abysses"]["rooms"][0].size(), "salle 1 : ses monstres se réveillent")
	_check(is_instance_valid(tower.rooms[1].get("barrier")), "barrière à la sortie de la salle 1")
	var dust_before := player.inventory.count("dust_water")
	var gems_before := player.gems.size()
	var guard2 := 0
	while not tower.done and guard2 < 40:
		guard2 += 1
		await _wait_until(func() -> bool: return not tower.alive.is_empty() or tower.done, 6.0)
		for mob in tower.alive.duplicate():
			if is_instance_valid(mob) and not mob.is_dead():
				mob._last_attacker = player
				mob.health.damage(999999.0)
		await process_frame
	_check(tower.done, "les cinq salles et le seigneur vaincus")
	_check(hud._combat_meter.kills >= 40 and hud._combat_meter.dust.get("water", 0) > 20, "compteur : %d monstres, %d poussières" % [hud._combat_meter.kills, hud._combat_meter.dust.get("water", 0)])
	_check(player.inventory.count("dust_water") > dust_before + 20, "poussière des marées récoltée (%d)" % (player.inventory.count("dust_water") - dust_before))
	_check(player.gems.size() == gems_before + 2 and player.gems[-1]["size"] == "big" and player.gems[-1]["element"] == "water", "1re victoire : une petite et une grande gemme des marées")
	_check(player.tower_cleared.has("abysses") and player.tower_floor_open("cimes"), "étage 2 ouvert après la victoire")
	_check(tower.find_children("*", "Portal", true, false).size() == 2, "portails vers la ville et vers le hall")
	main.leave_dungeon()
	await process_frame
	_check(main.dungeon == null and main.get_node("Sun").light_energy > 0.5, "retour en ville, lumière normale")

	# --- Gemmes : équiper depuis l'inventaire, améliorer, tailler, fusionner, dissoudre ---
	player.gems.clear()
	player.gem_sockets = Player.empty_gem_sockets()
	player._refresh_equipment()
	var dmg_before := player.get_damage()
	var fire_uid := player.add_gem("fire", 1)
	_check(player.gem_equipped(fire_uid) and player.gem_sockets["fire"][1] == fire_uid and player.get_damage() > dmg_before, "petite gemme de braise équipée d'office : plus de dégâts")
	var dmg_lvl1 := player.get_damage()
	player.add_silver(200000, false)
	player.inventory.add("dust_fire", 500)
	_check(player.upgrade_gem(fire_uid) and player.gem_by_uid(fire_uid)["level"] == 2 and player.get_damage() > dmg_lvl1, "amélioration avec la poussière de braise")
	_check(player.inventory.count("dust_fire") == 500 - int(Content.gem_cost(1)["dust"]), "coût en poussière prélevé")
	for k in 4:
		player.add_gem("fire", 1)
	var filled := 0
	for uid in player.gem_sockets["fire"]:
		if int(uid) >= 0:
			filled += 1
	_check(filled == 4 and player.loose_small_gems("fire").size() == 1, "4 petites gemmes de feu équipées, la 5e en réserve")
	var big_uid := player.add_gem("fire", 1, "big")
	_check(player.gem_sockets["fire"][0] == big_uid, "la grosse gemme va dans l'emplacement de grosse gemme")
	var cut_uid := player.cut_gem("fire")
	_check(cut_uid >= 0 and player.loose_small_gems("fire").size() == 2, "tailler une petite gemme avec la poussière")
	player.add_gem("fire", 3)
	var before_fuse := player.gems.size()
	var fused := player.fuse_gems("fire")
	_check(fused >= 0 and player.gem_by_uid(fused)["size"] == "big" and player.gems.size() == before_fuse - 2 and player.loose_small_gems("fire").is_empty(), "fusion : trois petites donnent une grande")
	player.unequip_gem(big_uid)
	_check(not player.gem_equipped(big_uid) and player.equip_gem(fused) and player.gem_sockets["fire"][0] == fused, "retirer puis équiper une grosse gemme")
	player.inventory.remove("dust_fire", player.inventory.count("dust_fire"))
	_check(not player.upgrade_gem(fire_uid), "sans poussière, pas d'amélioration")
	var hp_before := player.health.max_health
	player.add_gem("water", 1)
	_check(player.health.max_health > hp_before, "gemme des marées : plus de vie")
	var gem_save := player.to_save()
	var n_saved := player.gems.size()
	player.gems.clear()
	player.gem_sockets = Player.empty_gem_sockets()
	player.load_save(gem_save)
	_check(player.gems.size() == n_saved and player.gem_sockets["fire"][0] == fused and player.gem_by_uid(fire_uid)["level"] == 2, "gemmes et emplacements sauvegardés")
	var n := player.gems.size()
	player.dissolve_gem(big_uid)
	_check(player.gems.size() == n - 1 and player.gem_by_uid(big_uid).is_empty() and player.inventory.count("dust_fire") > 0, "dissoudre rend de la poussière")
	hud.open_inventory_tab("gems")
	await process_frame
	_check(hud._gem_view.visible and hud._gem_view_box.get_child_count() >= 6, "inventaire : onglet des gemmes")
	hud._set_inv_tab("dust")
	await process_frame
	_check(hud._dust_view.visible and not hud._bag_view.visible, "inventaire : onglet des poussières")
	hud._set_inv_tab("bag")
	hud._inventory_window.visible = false
	player.jeweler_opened.emit()
	await process_frame
	_check(hud._gem_window.visible and hud._gem_list.get_child_count() >= player.gems.size(), "Séraphine ouvre l'atelier de la joaillière")
	hud._gem_window.visible = false
	var jeweler: Npc = null
	for npc in main.find_children("*", "Npc", true, false):
		if npc.role == "jeweler":
			jeweler = npc
	_check(jeweler != null and jeweler.global_position.distance_to(main.portal_spot()) < 9.0, "Séraphine tient son échoppe près du portail")

	# --- Boutique : skins et packs ; fenêtre du personnage ---
	player.add_gold(5000)
	var gold_before := player.gold
	_check(player.buy_skin("corsaire") and player.skins.has("corsaire") and player.gold == gold_before - 900, "skin acheté avec des pièces d'or")
	_check(not player.buy_skin("corsaire"), "un skin ne s'achète qu'une fois")
	_check(player.buy_pack("etoiles") and player.skins.has("astral") and player.titles.has("enfant_etoiles") and player.pack_owned("etoiles"), "pack des Étoiles : skin, titre, poussières et gemme")
	_check(not player.buy_pack("etoiles"), "un pack ne s'achète qu'une fois")
	hud._shop_window.visible = true
	for tab in ["featured", "skins", "packs", "premium", "gold"]:
		hud._shop_tab = tab
		hud._refresh_shop()
	await process_frame
	_check(hud._shop_offers.get_child_count() >= 2, "boutique : les cinq onglets s'affichent")
	hud._shop_window.visible = false
	hud.toggle_character_sheet()
	await process_frame
	_check(hud._char_window.visible and hud._char_body.get_child_count() == 2, "fenêtre Personnage et compétences (P)")
	hud.toggle_character_sheet()
	hud.open_dungeon_picker()
	await process_frame
	_check(hud._dungeon_window.visible and hud._dungeon_list.get_child_count() >= 6, "portail : la Tour de l'Ombre et les donjons")
	hud._dungeon_window.visible = false

	# --- Arsenal : six armes par classe, compétence propre, niveau 100 ---
	var hero := GameData.selected_hero
	_check(Arsenal.list(hero).size() == 6, "six armes pour la classe")
	var n_class := 0
	for id in GameData.ITEMS:
		if Arsenal.is_class_weapon(id):
			n_class += 1
	_check(n_class == 36, "36 armes de classe au total")
	var forge_n := 0
	for r in GameData.RECIPES:
		if r.get("category", "") == "Arme de héros":
			forge_n += 1
	_check(forge_n >= 30, "les nouvelles armes se forgent")
	var wid: String = Arsenal.list(hero)[3]["id"]
	var w_item: Dictionary = GameData.ITEMS[wid]
	_check(ResourceLoader.exists("res://assets/models/weapons/%s.glb" % wid) and GameData.item_icon(wid) != null, "modèle 3D et icône de l'arme")
	player.inventory.add(wid, 1)
	player.level = 1
	player.equip(wid)
	_check(player.equipment["weapon"] != wid, "niveau requis pour équiper l'arme")
	player.level = 30
	player.equip(wid)
	_check(player.equipment["weapon"] == wid and player.skill_for_key("rmb") == w_item["weapon_skill"], "l'arme équipée donne sa propre compétence (clic droit)")
	var dmg1 := player.get_damage()
	player.gain_weapon_xp(20000)
	var wl := player.weapon_level(wid)
	_check(wl > 1 and player.get_damage() > dmg1, "l'arme monte de niveau et frappe plus fort (niveau %d)" % wl)
	player.gain_weapon_xp(99999999)
	_check(player.weapon_level(wid) == Arsenal.MAX_LEVEL and Arsenal.rank_name(Arsenal.MAX_LEVEL) == "Mythique", "niveau 100 maximum, rang Mythique")
	var w_save := player.to_save()
	player.weapon_levels.clear()
	player.load_save(w_save)
	_check(player.weapon_level(wid) == Arsenal.MAX_LEVEL, "niveaux des armes sauvegardés")
	hud.open_inventory_tab("weapons")
	await process_frame
	_check(hud._weapons_view.visible and hud._weapons_list.get_child_count() == 7, "inventaire : onglet Armes")
	hud._set_inv_tab("bag")
	hud._inventory_window.visible = false

	# --- Vie hors combat, mort au sol, relève et immunité ---
	player.god_mode = false
	player.health.current = player.health.max_health * 0.4
	player._since_hurt = 99.0
	player._since_last_hit = 99.0
	player._clear_target()
	var low := player.health.current
	for i in 60:
		await physics_frame
	_check(player.health.current > low, "la vie remonte hors combat")
	player._since_hurt = 0.0
	player.health.current = player.health.max_health * 0.4
	low = player.health.current
	for i in 30:
		await physics_frame
	_check(is_equal_approx(player.health.current, low), "pas de régénération en combat")
	var spot := player.global_position
	player.take_damage(999999.0)
	await physics_frame
	_check(player.is_dead() and player.down_time_left() > 4.0, "le héros tombe à terre")
	await _wait_until(func() -> bool: return not player.is_dead(), 7.0)
	_check(not player.is_dead() and player.global_position.distance_to(spot) < 1.0 and is_equal_approx(player.health.current, player.health.max_health),
		"il se relève sur place avec toute sa vie")
	_check(player.is_immune() and player.is_untargetable(), "immunisé après s'être relevé")
	var hp := player.health.current
	player.take_damage(50.0)
	_check(is_equal_approx(player.health.current, hp), "immunisé : aucun dégât")
	player.skill_cooldowns.clear()
	player.mana = player.max_mana
	for key in ["q", "w", "e", "rmb"]:
		var kind: String = ClassData.SKILLS[player.skill_for_key(key)]["kind"]
		if player.is_immune() and not kind in ["buff", "shield", "heal"]:
			player.use_ability(key, player.global_position + Vector3(0, 0, -4))
	_check(not player.is_immune(), "attaquer met fin à l'immunité")
	_check(main.get_node_or_null("Player") == player, "la zone reste chargée à la mort")

	# --- VIP : 12 niveaux, points gagnés en dépensant de l'or ---
	_check(Content.VIP_LEVELS.size() == 12, "12 niveaux de VIP")
	player.vip_points = 0
	player.premium_until = 0
	player.gold = 100000
	_check(player.vip_level() == 0, "pas VIP au départ")
	player.buy_premium(Content.PREMIUM_DAYS)
	_check(player.is_premium() and player.vip_level() >= 1 and player.vip_points > 0, "acheter du VIP donne des points VIP")
	player.add_vip_points(Content.VIP_LEVELS[11]["points"])
	_check(player.vip_level() == 12 and player.vip_next_points() < 0, "VIP 12 au maximum")
	_check(player.vip_bonus("xp") > 0.0 and player.down_duration() < Player.DOWN_TIME, "bonus VIP actifs")
	# --- Équipement de classe : noms et icônes propres à la classe ---
	GameData.apply_class_gear("mage")
	_check(GameData.item_name("sword_1").contains("Bâton") and GameData.item_name("shield_1").contains("Orbe"), "le mage porte bâton et orbe")
	GameData.apply_class_gear(GameData.selected_hero)
	# --- Forger les armes des autres classes ---
	var other := ""
	for r in GameData.RECIPES:
		if r.has("class") and r["class"] != GameData.selected_hero:
			other = r["id"]
			break
	for k in GameData.get_recipe(other)["inputs"]:
		player.inventory.add(k, int(GameData.get_recipe(other)["inputs"][k]))
	_check(other != "" and player.inventory.has_all(GameData.get_recipe(other)["inputs"]), "recette d'une autre classe accessible")
	# --- Attaquer n'importe où, sans cible ---
	player.skill_cooldowns.clear()
	player.attack_at(player.global_position + Vector3(0, 0, -3))
	await create_timer(0.8).timeout
	_check(player._target == null and player.is_inside_tree(), "attaque dans le vide sans cible")
	# --- Hôtel des ventes ---
	player.auction = {}
	var offers := Auction.market(player)
	_check(offers.size() >= 30, "annonces des marchands")
	_check(Auction.filter(offers, "", "resource", 0, "price_up").all(func(l): return Auction.category_of(l["id"]) == "resource"), "filtre par catégorie")
	var cheap: Dictionary = Auction.filter(offers, "", "all", 0, "price_up")[0]
	player.silver = 1000000
	var bag_before := player.inventory.count(cheap["id"])
	_check(Auction.buy(player, cheap) and player.inventory.count(cheap["id"]) == bag_before + int(cheap["amount"]), "acheter un lot")
	_check(not Auction.market(player).any(func(l): return l["key"] == cheap["key"]), "le lot acheté disparaît")
	player.inventory.add("wood_1", 10)
	_check(Auction.post(player, "wood_1", 10, Auction.market_price("wood_1"), 2), "mettre en vente")
	var listing: Dictionary = Auction.state_of(player)["mine"][0]
	listing["sell_at"] = Auction.now() - 1
	Auction.tick(player)
	_check(Auction.state_of(player)["mine"].is_empty() and int(Auction.state_of(player)["earnings"]) > 0, "un acheteur passe")
	var s0 := player.silver
	_check(Auction.collect(player) > 0 and player.silver > s0, "récupérer les recettes")
	_check(main.find_child("Npc_Octave", true, false) != null, "Octave tient l'hôtel des ventes")
	_check(to_save_has_auction(player), "hôtel des ventes sauvegardé")
	player.level = 1
	player.god_mode = false
	print("RÉSULTAT : ", "ÉCHEC" if failed else "OK")
	quit(1 if failed else 0)


func to_save_has_auction(p: Node) -> bool:
	return (p.to_save() as Dictionary).has("auction")


func _wait_until(condition: Callable, timeout_seconds: float) -> void:
	for i in int(timeout_seconds * 60.0):
		if condition.call():
			return
		await physics_frame
	push_error("Délai dépassé")


func _check(ok: bool, what: String) -> void:
	print(("  ✓ " if ok else "  ✗ ") + what)
	if not ok:
		failed = true
