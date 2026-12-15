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
	"wolf_fang": {"name": "Croc de loup", "tier": 2, "type": "Trophée", "desc": "Arraché à un loup des neiges. Brann en a besoin pour les armes de héros."},
	# Armes de classe : fabriquées en terminant la quête de son héros.
	"lame_gardien": {"name": "Lame du Gardien", "tier": 3, "type": "Arme de classe", "slot": "weapon", "class": "gardien",
		"damage": 16.0, "max_health": 20.0, "desc": "Acier trempé dans la neige. Forgée pour protéger les autres."},
	"baton_sacre": {"name": "Bâton sacré", "tier": 3, "type": "Arme de classe", "slot": "weapon", "class": "pretre",
		"damage": 13.0, "max_health": 10.0, "desc": "Ses rayons de lumière frappent de loin et réchauffent les cœurs."},
	"arc_chasseur": {"name": "Arc du chasseur", "tier": 3, "type": "Arme de classe", "slot": "weapon", "class": "archer",
		"damage": 15.0, "speed": 0.3, "desc": "Bois d'if et corde de boyau. Tire loin et juste."},
	"baton_givre": {"name": "Bâton de givre", "tier": 3, "type": "Arme de classe", "slot": "weapon", "class": "mage",
		"damage": 17.0, "desc": "Un cristal de glace éternelle y lance des éclairs arcaniques."},
	"hache_nord": {"name": "Hache du Nord", "tier": 3, "type": "Arme de classe", "slot": "weapon", "class": "berserker",
		"damage": 21.0, "desc": "Lourde, brutale, magnifique. Comme son porteur."},
	"dagues_ombre": {"name": "Dagues de l'ombre", "tier": 3, "type": "Arme de classe", "slot": "weapon", "class": "assassin",
		"damage": 12.0, "speed": 0.5, "desc": "Deux lames noires, si légères qu'on les oublie... jusqu'au coup."},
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
	# Armes de classe : visibles seulement pour le héros concerné.
	{"id": "lame_gardien", "category": "Arme de héros", "class": "gardien", "inputs": {"stone": 8, "plank": 2, "wolf_fang": 3}, "output": "lame_gardien", "amount": 1, "time": 3.0},
	{"id": "baton_sacre", "category": "Arme de héros", "class": "pretre", "inputs": {"berries": 6, "plank": 3, "wolf_fang": 3}, "output": "baton_sacre", "amount": 1, "time": 3.0},
	{"id": "arc_chasseur", "category": "Arme de héros", "class": "archer", "inputs": {"wood": 8, "leather": 1, "wolf_fang": 3}, "output": "arc_chasseur", "amount": 1, "time": 3.0},
	{"id": "baton_givre", "category": "Arme de héros", "class": "mage", "inputs": {"stone": 6, "plank": 2, "wolf_fang": 3}, "output": "baton_givre", "amount": 1, "time": 3.0},
	{"id": "hache_nord", "category": "Arme de héros", "class": "berserker", "inputs": {"wood": 10, "stone": 4, "wolf_fang": 3}, "output": "hache_nord", "amount": 1, "time": 3.0},
	{"id": "dagues_ombre", "category": "Arme de héros", "class": "assassin", "inputs": {"stone": 4, "leather": 2, "wolf_fang": 3}, "output": "dagues_ombre", "amount": 1, "time": 3.0},
	{"id": "potion_health", "category": "Potions", "inputs": {"berries": 3}, "output": "potion_health", "amount": 1, "time": 1.0},
	{"id": "potion_mana", "category": "Potions", "inputs": {"berries": 2, "stone": 1}, "output": "potion_mana", "amount": 1, "time": 1.0},
]

## Style d'attaque de base de chaque classe (quand son arme de classe est équipée).
## range : portée ; cooldown : temps entre deux coups ; projectile : "" (corps à corps), "arrow", "frost", "holy".
const ATTACK_STYLES := {
	"melee": {"range": 2.0, "cooldown": 0.85, "projectile": "", "hit_delay": 0.28},
	"gardien": {"range": 2.0, "cooldown": 0.85, "projectile": "", "hit_delay": 0.28},
	"berserker": {"range": 2.2, "cooldown": 1.05, "projectile": "", "hit_delay": 0.3, "knockback": 6.0},
	"assassin": {"range": 1.8, "cooldown": 0.55, "projectile": "", "hit_delay": 0.22},
	"archer": {"range": 10.0, "cooldown": 0.9, "projectile": "arrow", "hit_delay": 0.42},
	"mage": {"range": 9.0, "cooldown": 1.0, "projectile": "frost", "hit_delay": 0.32},
	"pretre": {"range": 8.0, "cooldown": 1.0, "projectile": "holy", "hit_delay": 0.32},
}

## Quête de classe donnée à la création du personnage : forger son arme chez Brann.
## Étapes : "gather" (avoir N objets), "kill" (vaincre N monstres), "craft" (fabriquer la recette).
const CLASS_QUESTS := {
	"gardien": {"title": "Le serment du Gardien", "weapon": "lame_gardien",
		"intro": "Un Gardien sans lame n'est qu'un homme qui espère. Rapporte-moi de la pierre dure et les crocs des loups qui rôdent autour de la ville : je te forgerai une épée digne de ton serment.",
		"steps": [{"type": "gather", "item": "stone", "count": 8}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "recipe": "lame_gardien"}]},
	"pretre": {"title": "La lumière de l'hiver", "weapon": "baton_sacre",
		"intro": "Les baies rouges gardent la chaleur de l'été. Cueilles-en, puis prends trois crocs aux loups : je sculpterai un bâton qui portera ta lumière.",
		"steps": [{"type": "gather", "item": "berries", "count": 6}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "recipe": "baton_sacre"}]},
	"archer": {"title": "L'arc du chasseur", "weapon": "arc_chasseur",
		"intro": "Un bon arc commence par un bon bois. Coupe-m'en, et ramène les crocs de trois loups : la corde ne tiendra qu'avec eux.",
		"steps": [{"type": "gather", "item": "wood", "count": 8}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "recipe": "arc_chasseur"}]},
	"mage": {"title": "Le cristal de givre", "weapon": "baton_givre",
		"intro": "Dans les rochers dort un givre éternel. Casse-moi des pierres, rapporte trois crocs de loup, et ton bâton chantera le froid.",
		"steps": [{"type": "gather", "item": "stone", "count": 6}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "recipe": "baton_givre"}]},
	"berserker": {"title": "La hache du Nord", "weapon": "hache_nord",
		"intro": "Ha ! Tu veux une vraie hache ? Alors abats des arbres, beaucoup, et arrache les crocs de trois loups à mains nues s'il le faut.",
		"steps": [{"type": "gather", "item": "wood", "count": 10}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "recipe": "hache_nord"}]},
	"assassin": {"title": "Les lames de l'ombre", "weapon": "dagues_ombre",
		"intro": "Des lames légères demandent un cuir fin et des crocs bien tranchants. Chasse trois loups, tanne leurs peaux, et reviens me voir sans bruit.",
		"steps": [{"type": "kill", "mob": "wolf", "count": 3}, {"type": "gather", "item": "leather", "count": 2}, {"type": "craft", "recipe": "dagues_ombre"}]},
}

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


static func quest_step_text(step: Dictionary) -> String:
	match step["type"]:
		"gather":
			return "Récolte %d %s" % [step["count"], item_name(step["item"]).to_lower()]
		"kill":
			return "Vaincs %d loups (ils lâchent des crocs)" % step["count"]
		"craft":
			return "Fais forger : %s chez Brann" % item_name(get_recipe(step["recipe"])["output"])
	return ""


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
