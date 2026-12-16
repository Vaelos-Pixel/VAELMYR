extends SceneTree
## Lance chaque compétence de chaque classe près d'un monstre, pour repérer les erreurs.
## Lancer : godot --headless --fixed-fps 60 --script res://tests/class_test.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	CombatFx.hitstop_enabled = false
	for hero_id in ClassData.KITS:
		GameData.selected_hero = hero_id
		var main: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		await physics_frame
		await physics_frame
		var player: Player = main.get_node("Player")
		main.travel("givrebranche", "est")
		await physics_frame
		player.level = 10
		var mob: Mob = null
		for m in get_nodes_in_group("mobs"):
			if m.mob_id == "wolf" and not m.is_dead():
				mob = m
				break
		player.global_position = mob.global_position + Vector3(2.0, 0, 0)
		await physics_frame
		var used := 0
		# Les 6 compétences du kit : 3 jouables à la fois, on passe par les deux choix de chaque emplacement
		for key in ["rmb", "q", "w", "e", "q2", "w2", "e2"]:
			var slot := ["q", "w", "e"].find(key.substr(0, 1))
			if key.length() == 2:
				player.choose_skill(slot, 1)
				key = key.substr(0, 1)
			player.mana = player.max_mana
			player.health.heal(9999)
			player.skill_cooldowns.clear()
			if not is_instance_valid(mob) or mob.is_dead():
				for m in get_nodes_in_group("mobs"):
					if not m.is_dead():
						mob = m
						break
				player.global_position = mob.global_position + Vector3(2.0, 0, 0)
				await physics_frame
			if player.use_ability(key, mob.global_position, mob):
				used += 1
			else:
				print("  ", hero_id, " ", key, " refusé")
			for i in 70:
				await physics_frame
		# quelques attaques de base
		player.interact(mob)
		for i in 120:
			await physics_frame
		print(hero_id, " : ", used, "/7 compétences lancées, passifs ", ClassData.PASSIVES[hero_id].size())
		if used < 7:
			failed = true
		main.queue_free()
		await physics_frame
		await physics_frame
	print("RÉSULTAT : ", "ÉCHEC" if failed else "OK")
	quit(1 if failed else 0)
