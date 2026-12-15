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

## Les six héros jouables. Modèles : assets/models/characters/<id>.glb
## (générés par tools/blender/build_character.py). Stats d'affichage, de 1 à 5.
const HEROES := [
	{"id": "gardien", "name": "Gardien", "role": "Tank · protège le groupe",
		"desc": "Chevalier en armure de plaques. Bouclier levé, il encaisse les coups pour que ses alliés tiennent debout.",
		"stats": {"Attaque": 2, "Défense": 5, "Soutien": 2, "Mobilité": 1}},
	{"id": "pretre", "name": "Prêtre", "role": "Soigneur",
		"desc": "Porteur de la flamme sacrée. Il soigne ses compagnons et repousse les ténèbres avec son bâton béni.",
		"stats": {"Attaque": 1, "Défense": 2, "Soutien": 5, "Mobilité": 2}},
	{"id": "archer", "name": "Archer", "role": "Dégâts à distance",
		"desc": "Chasseur des forêts de Vaelmyr. Rapide et précis, il frappe de loin avant que l'ennemi n'approche.",
		"stats": {"Attaque": 4, "Défense": 2, "Soutien": 1, "Mobilité": 4}},
	{"id": "mage", "name": "Mage", "role": "Magie de zone",
		"desc": "Érudit des arcanes. Son cristal canalise des sorts qui balaient des groupes entiers d'ennemis.",
		"stats": {"Attaque": 5, "Défense": 1, "Soutien": 2, "Mobilité": 2}},
	{"id": "berserker", "name": "Berserker", "role": "Corps à corps dévastateur",
		"desc": "Guerrier du Nord à la hache géante. Plus il est blessé, plus sa rage le rend redoutable.",
		"stats": {"Attaque": 5, "Défense": 3, "Soutien": 1, "Mobilité": 3}},
	{"id": "assassin", "name": "Assassin", "role": "Frappe rapide et furtive",
		"desc": "Lame de l'ombre. Il se glisse derrière ses cibles et frappe avec ses deux dagues.",
		"stats": {"Attaque": 4, "Défense": 1, "Soutien": 1, "Mobilité": 5}},
]

## Héros choisi sur l'écran de sélection (gardé pendant toute la partie).
static var selected_hero := "gardien"


static func hero_model_path(id: String) -> String:
	return "res://assets/models/characters/%s.glb" % id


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
