class_name ResourceNode
extends StaticBody3D
## Ressource récoltable (arbre, rocher, plante, trou de pêche...). Elle s'épuise puis réapparaît.
##
## Comme dans Albion, chaque ressource a un tier (item_id : "wood", "wood_2"...). Le tier 1
## se récolte à la main ; à partir du tier 2 il faut un outil du même tier ou plus.
## La pêche demande toujours une canne. L'outil le plus fort du sac est utilisé tout seul.

## Teinte du modèle selon le tier (bouleau, pin, chêne, cèdre ; calcaire, grès, granit, marbre...).
const TIER_TINTS := {
	"wood": [Color(1, 1, 1), Color(0.78, 0.92, 0.84), Color(0.98, 0.86, 0.7), Color(0.86, 0.8, 1.0),
		Color(1.15, 0.62, 0.55), Color(1.3, 1.12, 0.6)],
	"stone": [Color(1, 1, 1), Color(1.08, 0.92, 0.72), Color(0.7, 0.7, 0.78), Color(1.3, 1.28, 1.32),
		Color(0.55, 0.6, 0.72), Color(0.85, 1.05, 1.35)],
	"fiber": [Color(1, 1, 1), Color(0.78, 0.86, 1.12), Color(0.82, 1.05, 0.72), Color(0.8, 1.12, 1.3),
		Color(1.2, 1.2, 1.28), Color(1.35, 1.15, 0.6)],
}
const TIER_SCALE := [1.0, 1.08, 1.2, 1.3, 1.38, 1.46]

@export var display_name := ""
@export var item_id := "wood"
@export var amount_per_gather := 1
@export var charges := 5
@export var gather_time := 1.2
@export var respawn_time := 25.0
@export var interact_range := 1.7
@export var snow_amount := 0.6

var remaining := 0
var family := "" ## wood, stone, fiber, fish... ("" : baies)
var tier := 1

@onready var visual: Node3D = $Visual
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	var item: Dictionary = GameData.ITEMS.get(item_id, {})
	family = item.get("family", "")
	tier = item.get("tier", 1)
	if display_name == "" or tier > 1:
		display_name = GameData.item_name(item_id)
	remaining = charges
	var tints: Array = TIER_TINTS.get(family, [])
	var tint: Color = tints[tier - 1] if tier - 1 < tints.size() else Color.WHITE
	if family in ["wood", "stone"]:
		visual.scale *= TIER_SCALE[tier - 1]
	if snow_amount > 0.0:
		Snow.apply_cover(visual, snow_amount, PackedStringArray(), tint)
	add_to_group("resources")


## Outil qui récolte cette ressource ("" : à la main).
func tool_kind() -> String:
	return GameData.tool_for_family(family)


## Faut-il absolument un outil ? (tier 2 et plus, ou la pêche)
func needs_tool() -> bool:
	return tool_kind() != "" and (tier > 1 or family == "fish")


func can_gather() -> bool:
	return remaining > 0


## Retire une charge et renvoie la quantité récoltée.
func gather() -> int:
	if not can_gather():
		return 0
	remaining -= 1
	var base_scale := visual.scale
	var tween := create_tween()
	tween.tween_property(visual, "scale", base_scale * 0.92, 0.06)
	tween.tween_property(visual, "scale", base_scale, 0.1)
	if remaining <= 0:
		_deplete()
	return amount_per_gather


func _deplete() -> void:
	visual.visible = false
	collision.set_deferred("disabled", true)
	get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func _respawn() -> void:
	remaining = charges
	visual.visible = true
	collision.set_deferred("disabled", false)
