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
	print("RÉSULTAT : ", "ÉCHEC" if failed else "OK")
	quit(1 if failed else 0)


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
