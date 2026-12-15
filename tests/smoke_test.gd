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
	await physics_frame
	player = main.get_node("Player")

	await _gather_until("wood", 6)
	await _gather_until("stone", 3)
	_check(player.inventory.count("wood") >= 6 and player.inventory.count("stone") >= 3, "récolte")

	_check(not player.craft("plank"), "artisanat refusé loin de l'établi")
	player.interact(main.get_node("Workbench"))
	await _wait_until(func() -> bool: return player.is_near_crafting_station(), 20.0)
	for i in 3:
		player.craft("plank")
	_check(player.craft("stone_sword"), "fabrication de l'épée")
	player.equip("stone_sword")
	_check(player.equipment["weapon"] == "stone_sword", "épée équipée")
	_check(player.get_damage() > Player.BASE_DAMAGE, "dégâts augmentés")

	var wolf := _nearest("wolf")
	player.interact(wolf)
	player.use_ability("q")
	await _wait_until(func() -> bool: return player.inventory.count("hide") >= 2 or player.is_dead(), 60.0)
	_check(player.inventory.count("hide") >= 2, "loup vaincu et peau récupérée")
	_check(wolf.is_dead(), "le loup est mort")

	print("Inventaire final : ", player.inventory.items, "  vie : ", player.health.current)
	print("RÉSULTAT : ", "ÉCHEC" if failed else "OK")
	quit(1 if failed else 0)


func _gather_until(item: String, amount: int) -> void:
	var scene_name := "tree" if item == "wood" else "rock"
	while player.inventory.count(item) < amount:
		var node := _nearest(scene_name)
		if node == null:
			_check(false, "trouver une ressource " + scene_name)
			return
		player.interact(node)
		await _wait_until(func() -> bool: return player.inventory.count(item) >= amount or not node.can_gather(), 60.0)


func _nearest(scene_name: String) -> Node3D:
	var best: Node3D = null
	for child in main.get_node("Spawned").get_children():
		if not child.scene_file_path.ends_with(scene_name + ".tscn"):
			continue
		if (child is ResourceNode and not child.can_gather()) or (child is Mob and child.is_dead()):
			continue
		if best == null or child.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = child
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
