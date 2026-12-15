class_name PlayerController
extends Node
## Transforme la souris et le clavier en commandes pour le Player.
## Clic gauche : se déplacer, récolter, attaquer, parler ou utiliser un atelier.
## Garder le clic enfoncé sur le sol : le personnage suit la souris.
## Clic droit : attaque secondaire de la classe sur le monstre visé.
## Q W E R T F : compétences de la classe (visées à la souris) · Espace : roulade vers la souris.

const CLICK_MASK := 1 | 4 | 8 ## couches : monde, monstres, interactifs

var _follow_mouse := false

@onready var player: Player = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_follow_mouse = _click(event.position)
		else:
			_follow_mouse = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		player.use_ability("rmb", _mouse_point(), _mob_under_mouse())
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


func _physics_process(_delta: float) -> void:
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
	return collider is ResourceNode or collider is Mob or collider is Workbench or collider is Npc


func _raycast(screen_position: Vector2, mask := CLICK_MASK) -> Dictionary:
	var camera := player.get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var origin := camera.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen_position) * 500.0, mask)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)
