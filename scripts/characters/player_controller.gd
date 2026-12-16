class_name PlayerController
extends Node
## Transforme la souris et le clavier en commandes pour le Player.
## Clic gauche : se déplacer, récolter, attaquer, parler ou utiliser un atelier.
## Garder le clic enfoncé sur le sol : le personnage suit la souris.
## Clic droit : attaque secondaire de la classe sur le monstre visé.
## Q W E R T F : compétences de la classe (visées à la souris) · Espace : roulade vers la souris.

const CLICK_MASK := 1 | 4 | 8 ## couches : monde, monstres, interactifs

var _follow_mouse := false
var _stick_moving := false
var _pad_facing := Vector3.FORWARD

@onready var player: Player = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.shift_pressed:
		var aim: Variant = _mouse_point()
		if aim is Vector3:
			player.attack_at(aim)
		return
	if event.is_action_pressed("attack_here"):
		var aim2: Variant = _mouse_point()
		player.attack_at(aim2 if aim2 is Vector3 else player.global_position - player.model.global_basis.z * 3.0)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_follow_mouse = _click(event.position)
		else:
			_follow_mouse = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		player.use_ability("rmb", _mouse_point(), _mob_under_mouse())
		return
	# Manette : on vise le monstre le plus proche (ou droit devant)
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_pad_input(event)
		return
	for key in Player.SKILL_KEYS:
		if event.is_action_pressed("ability_" + key):
			player.use_ability(key, _mouse_point(), _mob_under_mouse())
			return
	if event.is_action_pressed("potion_health"):
		player.use_item(_best_potion("health"))
	elif event.is_action_pressed("potion_mana"):
		player.use_item(_best_potion("mana"))
	elif event.is_action_pressed("roll"):
		var point: Variant = _mouse_point()
		player.roll(point - player.global_position if point is Vector3 else Vector3.ZERO)


## Potion ou plat à consommer pour la touche 1 (vie) ou 2 (mana).
func _best_potion(kind: String) -> String:
	var id := "potion_" + kind
	if player.inventory.count(id) > 0:
		return id
	for food in ["grilled_fish", "fish_stew"]:
		if player.inventory.count(food) > 0 and GameData.ITEMS[food]["use"].has(kind):
			return food
	return id


func _pad_input(event: InputEvent) -> void:
	var mob := _nearest_mob(12.0)
	var aim: Vector3 = mob.global_position if mob else player.global_position + _pad_facing * 5.0
	for key in Player.SKILL_KEYS:
		if event.is_action_pressed("ability_" + key):
			player.use_ability(key, aim, mob)
			return
	if event.is_action_pressed("pad_secondary"):
		player.use_ability("rmb", aim, mob)
	elif event.is_action_pressed("pad_attack"):
		var target := _nearest_interactable()
		if target:
			player.interact(target)
		else:
			player.attack_at(player.global_position + _pad_facing * 4.0)
	elif event.is_action_pressed("potion_health"):
		player.use_item(_best_potion("health"))
	elif event.is_action_pressed("potion_mana"):
		player.use_item(_best_potion("mana"))
	elif event.is_action_pressed("roll"):
		player.roll(_pad_facing)


func _nearest_mob(radius: float) -> Mob:
	var best: Mob = null
	var best_d := radius
	for mob in player.get_tree().get_nodes_in_group("mobs"):
		if mob.is_dead():
			continue
		var d: float = mob.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = mob
	return best


## A / Croix : le monstre le plus proche à portée, sinon l'habitant, l'atelier, la ressource ou la dépouille la plus proche.
func _nearest_interactable() -> Node3D:
	var mob := _nearest_mob(9.0)
	if mob:
		return mob
	var best: Node3D = null
	var best_d := 4.5
	for group in ["npcs", "crafting_stations", "island_plots", "resources", "carcasses", "portals"]:
		for node in player.get_tree().get_nodes_in_group(group):
			if node is Node3D and node.visible:
				var d: float = (node as Node3D).global_position.distance_to(player.global_position)
				if d < best_d:
					best_d = d
					best = node
	return best


func _physics_process(_delta: float) -> void:
	var stick := Gamepad.move_vector()
	if stick != Vector2.ZERO:
		_pad_facing = Vector3(stick.x, 0, stick.y).normalized()
		player.move_to(player.global_position + _pad_facing * (1.0 + stick.length() * 1.5))
		_stick_moving = true
		return
	if _stick_moving:
		_stick_moving = false
		player.move_to(player.global_position)
	if _follow_mouse:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_follow_mouse = false
			return
		var hit := _raycast(player.get_viewport().get_mouse_position())
		if not hit.is_empty() and not _is_interactable(hit["collider"]):
			player.move_to(hit["position"])


## Renvoie true si le clic était sur le sol (pour suivre la souris).
func _click(screen_position: Vector2) -> bool:
	var hit := _raycast(screen_position)
	if hit.is_empty():
		return false
	var collider: Object = hit["collider"]
	if _is_interactable(collider):
		player.interact(collider)
		return false
	player.move_to(hit["position"])
	return true


func _mouse_point() -> Variant:
	var hit := _raycast(player.get_viewport().get_mouse_position(), 1)
	return hit["position"] if not hit.is_empty() else null


func _mob_under_mouse() -> Mob:
	var hit := _raycast(player.get_viewport().get_mouse_position(), 4)
	return hit["collider"] as Mob if not hit.is_empty() and hit["collider"] is Mob else null


static func _is_interactable(collider: Object) -> bool:
	return collider is ResourceNode or collider is Mob or collider is Workbench or collider is Npc or collider is Portal


func _raycast(screen_position: Vector2, mask := CLICK_MASK) -> Dictionary:
	var camera := player.get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var origin := camera.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen_position) * 500.0, mask)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)
