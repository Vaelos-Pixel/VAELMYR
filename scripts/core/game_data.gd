class_name GameData
extends RefCounted
## Toutes les données du jeu (objets, recettes) au même endroit.
## Plus tard, le serveur et le client liront exactement ces mêmes données.

const ITEMS := {
	"wood": {"name": "Bois", "tier": 1},
	"stone": {"name": "Pierre", "tier": 1},
	"hide": {"name": "Peau", "tier": 1},
	"plank": {"name": "Planche", "tier": 1},
	"stone_sword": {"name": "Épée de pierre", "tier": 2, "slot": "weapon", "damage": 12.0},
	"leather_armor": {"name": "Armure de cuir", "tier": 2, "slot": "armor", "max_health": 50.0},
}

const RECIPES := [
	{"id": "plank", "inputs": {"wood": 2}, "output": "plank", "amount": 1},
	{"id": "stone_sword", "inputs": {"plank": 2, "stone": 3}, "output": "stone_sword", "amount": 1},
	{"id": "leather_armor", "inputs": {"hide": 4, "plank": 1}, "output": "leather_armor", "amount": 1},
]

const SLOT_NAMES := {"weapon": "Arme", "armor": "Armure"}


static func item_name(id: String) -> String:
	if ITEMS.has(id):
		return ITEMS[id]["name"]
	return id


static func item_slot(id: String) -> String:
	return ITEMS.get(id, {}).get("slot", "")


static func get_recipe(id: String) -> Dictionary:
	for recipe in RECIPES:
		if recipe["id"] == id:
			return recipe
	return {}


static func describe_inputs(inputs: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id in inputs:
		parts.append("%d %s" % [inputs[id], item_name(id)])
	return ", ".join(parts)
