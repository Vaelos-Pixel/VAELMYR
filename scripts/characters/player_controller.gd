class_name PlayerController
extends Node
## Transforme la souris et le clavier en commandes pour le Player.
## Clic gauche : se déplacer, récolter, attaquer ou utiliser l'établi.
## Garder le clic enfoncé sur le sol : le personnage suit la souris.
## Espace : roulade vers la souris.

const CLICK_MASK := 1 | 4 | 8 ## couches : monde, monstres, interactifs

var _follow_mouse := false

@onready var player: Player = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_follow_mouse = _click(event.position)
		else:
			_follow_mouse = false
	elif event.is_action_pressed("ability_q"):
		player.use_ability("q")
	elif event.is_action_pressed("ability_w"):
		player.use_ability("w")
	elif event.is_action_pressed("potion_health"):
		player.use_item("potion_health")
	elif event.is_action_pressed("potion_mana"):
		player.use_item("potion_mana")
	elif event.is_action_pressed("roll"):
		_follow_mouse = false
		var hit := _raycast(player.get_viewport().get_mouse_position())
		var direction := Vector3.ZERO
		if not hit.is_empty():
			direction = hit["position"] - player.global_position
		player.roll(direction)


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


func _is_interactable(collider: Object) -> bool:
	return collider is ResourceNode or collider is Mob or collider is Workbench or collider is Npc


func _raycast(screen_position: Vector2) -> Dictionary:
	var camera := player.get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var origin := camera.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen_position) * 500.0, CLICK_MASK)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)
