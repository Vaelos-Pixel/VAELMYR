class_name GameData
extends RefCounted
## Toutes les données du jeu (objets, recettes) au même endroit.
## Plus tard, le serveur et le client liront exactement ces mêmes données.

## Objets. Icônes : assets/icons/items/<id>.png (tools/blender/render_icons.py).
## slot : emplacement d'équipement. use : effet quand on l'utilise (potions).
const ITEMS := {
	"wood": {"name": "Bois", "tier": 1, "type": "Ressource", "desc": "Des bûches fraîchement coupées."},
	"stone": {"name": "Pierre", "tier": 1, "type": "Ressource", "desc": "Une pierre solide, utile pour les armes."},
	"hide": {"name": "Peau", "tier": 1, "type": "Ressource", "desc": "La peau d'un loup. À tanner chez l'artisan."},
	"berries": {"name": "Baies rouges", "tier": 1, "type": "Ressource", "desc": "Des baies sucrées qui servent aux potions."},
	"plank": {"name": "Planche", "tier": 1, "type": "Matériau", "desc": "Du bois scié et raboté."},
	"leather": {"name": "Cuir", "tier": 1, "type": "Matériau", "desc": "Une peau tannée, souple et résistante."},
	"stone_sword": {"name": "Épée de pierre", "tier": 2, "type": "Arme", "slot": "weapon", "damage": 12.0,
		"desc": "Une lame de pierre taillée, lourde mais efficace."},
	"wooden_shield": {"name": "Bouclier de bois", "tier": 2, "type": "Bouclier", "slot": "offhand", "max_health": 25.0,
		"desc": "Des planches cerclées de fer."},
	"leather_cap": {"name": "Capuche de cuir", "tier": 2, "type": "Tête", "slot": "head", "max_health": 15.0,
		"desc": "Protège des coups et du froid."},
	"leather_armor": {"name": "Armure de cuir", "tier": 2, "type": "Torse", "slot": "armor", "max_health": 50.0,
		"desc": "Un plastron de cuir doublé de fourrure."},
	"leather_boots": {"name": "Bottes de cuir", "tier": 2, "type": "Pieds", "slot": "feet", "max_health": 10.0,
		"speed": 0.5, "desc": "Légères : on court un peu plus vite."},
	"potion_health": {"name": "Potion de soin", "tier": 1, "type": "Potion", "use": {"health": 45.0},
		"desc": "Rend 45 points de vie."},
	"potion_mana": {"name": "Potion de mana", "tier": 1, "type": "Potion", "use": {"mana": 45.0},
		"desc": "Rend 45 points de mana."},
}

## Recettes de l'artisan. time : secondes par fabrication.
const RECIPES := [
	{"id": "plank", "category": "Matériaux", "inputs": {"wood": 2}, "output": "plank", "amount": 1, "time": 0.8},
	{"id": "leather", "category": "Matériaux", "inputs": {"hide": 1}, "output": "leather", "amount": 1, "time": 1.0},
	{"id": "stone_sword", "category": "Armes", "inputs": {"plank": 2, "stone": 3}, "output": "stone_sword", "amount": 1, "time": 2.0},
	{"id": "wooden_shield", "category": "Armes", "inputs": {"plank": 3, "leather": 1}, "output": "wooden_shield", "amount": 1, "time": 2.0},
	{"id": "leather_cap", "category": "Armures", "inputs": {"leather": 2}, "output": "leather_cap", "amount": 1, "time": 1.5},
	{"id": "leather_armor", "category": "Armures", "inputs": {"leather": 3, "plank": 1}, "output": "leather_armor", "amount": 1, "time": 2.5},
	{"id": "leather_boots", "category": "Armures", "inputs": {"leather": 2}, "output": "leather_boots", "amount": 1, "time": 1.5},
	{"id": "potion_health", "category": "Potions", "inputs": {"berries": 3}, "output": "potion_health", "amount": 1, "time": 1.0},
	{"id": "potion_mana", "category": "Potions", "inputs": {"berries": 2, "stone": 1}, "output": "potion_mana", "amount": 1, "time": 1.0},
]

const SLOT_NAMES := {"head": "Tête", "weapon": "Arme", "armor": "Torse", "offhand": "Main gauche", "feet": "Pieds"}
const TIER_COLORS := {1: Color(0.85, 0.85, 0.85), 2: Color(0.45, 0.85, 0.45), 3: Color(0.45, 0.65, 1.0)}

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
## Nom du personnage et son emplacement de sauvegarde (-1 : partie de test, rien n'est sauvegardé).
static var player_name := "Aventurier"
static var current_slot := -1


static func hero_model_path(id: String) -> String:
	return "res://assets/models/characters/%s.glb" % id


static func item_name(id: String) -> String:
	if ITEMS.has(id):
		return ITEMS[id]["name"]
	return id


static func item_icon(id: String) -> Texture2D:
	var path := "res://assets/icons/items/%s.png" % id
	return load(path) if ResourceLoader.exists(path) else null


static func hero_name(id: String) -> String:
	for hero in HEROES:
		if hero["id"] == id:
			return hero["name"]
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
