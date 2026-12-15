class_name Carcass
extends ResourceNode
## Dépouille d'une bête abattue (loup, sanglier, ours...) : elle tombe sur le flanc, et on la dépèce
## (clic gauche) pour récupérer sa peau. Elle disparaît une fois dépecée, ou au bout de LIFETIME secondes.

const LIFETIME := 60.0


## Crée la dépouille à partir du modèle du monstre (copié, couché sur le flanc).
static func create(mob: Mob, hide_id: String, amount: int) -> Carcass:
	var carcass := Carcass.new()
	carcass.name = "Carcass_" + mob.mob_id
	carcass.item_id = hide_id
	carcass.amount_per_gather = amount
	carcass.charges = 1
	carcass.gather_time = 1.6 + 0.5 * mob.tier
	carcass.snow_amount = 0.0
	carcass.interact_range = 1.0 + mob.body_radius
	carcass.collision_layer = 8
	carcass.collision_mask = 0
	var visual := Node3D.new()
	visual.name = "Visual"
	carcass.add_child(visual)
	var body: Node3D = mob.model.duplicate()
	body.visible = true
	body.position = Vector3.ZERO
	visual.add_child(body)
	for player in body.find_children("*", "AnimationPlayer", true, false):
		(player as AnimationPlayer).stop()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(mob.body_radius * 2.4, 0.8, mob.body_radius * 2.4)
	shape.shape = box
	shape.position.y = 0.4
	carcass.add_child(shape)
	carcass.display_name = "Dépouille : " + mob.display_name
	return carcass


func _ready() -> void:
	super._ready()
	remove_from_group("resources")
	add_to_group("carcasses")
	display_name = "Dépouille (%s)" % GameData.item_name(item_id).to_lower()
	# La bête tombe sur le flanc
	var body := visual.get_child(0) as Node3D
	var tween := create_tween()
	tween.tween_property(body, "rotation:z", deg_to_rad(88.0), 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(body, "position:y", 0.12, 0.45)
	get_tree().create_timer(LIFETIME).timeout.connect(_fade)


func _deplete() -> void:
	collision.set_deferred("disabled", true)
	_fade()


func _respawn() -> void:
	pass  # une dépouille ne revient pas


func _fade() -> void:
	if is_queued_for_deletion():
		return
	var tween := create_tween()
	tween.tween_property(visual, "scale", Vector3(1.0, 0.05, 1.0), 0.5)
	tween.tween_callback(queue_free)
