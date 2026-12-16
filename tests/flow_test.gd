extends SceneTree
## Parcours complet : écran des personnages -> création -> jeu -> le joueur se fait frapper
## (riposte du Gardien = gel d'image) -> le temps revient à la normale, pas de recul.
## Lancer : godot --headless --fixed-fps 60 --script res://tests/flow_test.gd

var failed := false


func _check(ok: bool, what: String) -> void:
	print(("✓ " if ok else "✗ ") + what)
	if not ok:
		failed = true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveData.path = "user://flow_test_slots.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path))
	var select: Node = load("res://scenes/character_select.tscn").instantiate()
	root.add_child(select)
	current_scene = select
	for i in 5:
		await process_frame
	select._on_slot_pressed(0)
	await process_frame
	_check(select._create_ui.visible, "écran de création ouvert")
	for i in GameData.HEROES.size():
		select._select(i, false)
		await process_frame
	select._select(0, false)
	select._name_edit.text = "Testeur"
	select._create_character()
	await process_frame
	_check(select._slot_filled(0), "personnage créé dans l'emplacement 1")
	select._on_play_pressed()
	for i in 30:
		await process_frame
	var main := current_scene
	_check(main != null and main.has_node("Player"), "partie lancée après la création")
	if main == null or not main.has_node("Player"):
		quit(1)
		return
	var player: Player = main.get_node("Player")
	main.travel("givrebranche", "est")
	await physics_frame
	var mob: Mob = null
	for m in get_nodes_in_group("mobs"):
		if not m.is_dead():
			mob = m
			break
	player.global_position = mob.global_position + Vector3(1.5, 0, 0)
	await physics_frame
	var before := player.global_position.distance_to(mob.global_position)
	for k in 5:
		player.take_damage(5.0, mob)
		await physics_frame
	for i in 60:
		await process_frame
	_check(is_equal_approx(Engine.time_scale, 1.0), "le jeu revient à vitesse normale après les coups (%.2f)" % Engine.time_scale)
	_check(player.global_position.distance_to(mob.global_position) <= before + 0.3, "pas de recul quand on est touché")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path))
	print("RÉSULTAT : ", "ÉCHEC" if failed else "OK")
	quit(1 if failed else 0)
