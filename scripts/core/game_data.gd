class_name GameData
extends RefCounted
## Toutes les données du jeu (objets, recettes, ateliers, monstres, zones, quêtes, compétences).
## Plus tard, le serveur et le client liront exactement ces mêmes données.
##
## Ressources façon Albion : chaque ressource existe en tiers 1 à 4 (bois de bouleau, de pin,
## de chêne, de cèdre...). Le tier 1 se récolte à la main ; au-delà, il faut un outil
## (hache, pioche, faucille) de tier au moins égal. La pêche demande toujours une canne.
## Les ressources brutes s'affinent dans les ateliers (planches, blocs, tissu, cuir).

const MAX_TIER := 6
const TIER_COLORS := {1: Color(0.80, 0.80, 0.80), 2: Color(0.45, 0.85, 0.45), 3: Color(0.45, 0.65, 1.0),
	4: Color(0.78, 0.5, 1.0), 5: Color(1.0, 0.5, 0.32), 6: Color(1.0, 0.82, 0.3)}
const SLOT_NAMES := {"head": "Tête", "weapon": "Arme", "armor": "Torse", "offhand": "Main gauche", "feet": "Pieds", "mount": "Monture"}

## Familles de ressources brutes : noms par tier, outil requis, atelier d'affinage.
const RESOURCES := {
	"wood": {"names": ["Bois de bouleau", "Bois de pin", "Bois de chêne", "Bois de cèdre", "Bois de mélèze rouge", "Bois de givrecœur"], "tool": "hatchet",
		"node": "Arbre", "desc": "Des bûches fraîchement coupées. On les scie en planches à la scierie."},
	"stone": {"names": ["Pierre calcaire", "Grès", "Granit", "Marbre", "Ardoise", "Pierre de lune"], "tool": "pickaxe",
		"node": "Rocher", "desc": "Une pierre solide. On la taille en blocs à la taillerie."},
	"fiber": {"names": ["Coton", "Lin", "Chanvre", "Fleur de givre", "Soie des neiges", "Fil d'aurore"], "tool": "sickle",
		"node": "Plante", "desc": "Des fibres végétales. On les tisse en tissu à la tisserie."},
	"hide": {"names": ["Peau rugueuse", "Peau fine", "Peau moyenne", "Peau épaisse", "Peau robuste", "Peau runique"], "tool": "",
		"node": "", "desc": "La peau d'une bête, prise en dépeçant l'animal. Gunnar la tanne en cuir à la tannerie."},
	"fish": {"names": ["Truite des neiges", "Brochet gelé", "Saumon d'argent", "Poisson-lune des glaces", "Esturgeon des abysses", "Carpe d'aurore"], "tool": "rod",
		"node": "Trou de pêche", "desc": "Un poisson tout juste sorti de l'eau glacée. Le pêcheur sait le cuisiner."},
}
const REFINED := {
	"plank": {"from": "wood", "names": ["Planches de bouleau", "Planches de pin", "Planches de chêne", "Planches de cèdre", "Planches de mélèze rouge", "Planches de givrecœur"],
		"station": "sawmill", "desc": "Du bois scié et raboté, prêt pour les armes et les outils."},
	"block": {"from": "stone", "names": ["Blocs de calcaire", "Blocs de grès", "Blocs de granit", "Blocs de marbre", "Blocs d'ardoise", "Blocs de pierre de lune"],
		"station": "mason", "desc": "De la pierre taillée en blocs bien droits."},
	"cloth": {"from": "fiber", "names": ["Tissu simple", "Tissu soigné", "Tissu fin", "Tissu orné", "Tissu royal", "Tissu d'aurore"],
		"station": "weaver", "desc": "Une étoffe tissée, souple et chaude."},
	"leather": {"from": "hide", "names": ["Cuir rigide", "Cuir épais", "Cuir travaillé", "Cuir durci", "Cuir renforcé", "Cuir runique"],
		"station": "tanner", "desc": "Une peau tannée, souple et résistante."},
}
## Outils de récolte : nom, ressource récoltée. Le tier se lit dans l'identifiant (hatchet_3).
const TOOLS := {
	"hatchet": {"name": "Hache", "gathers": "wood", "verb": "bûcheronner"},
	"pickaxe": {"name": "Pioche", "gathers": "stone", "verb": "miner"},
	"sickle": {"name": "Faucille", "gathers": "fiber", "verb": "faucher"},
	"rod": {"name": "Canne à pêche", "gathers": "fish", "verb": "pêcher"},
}
const TIER_TITLES := ["du débutant", "du novice", "du compagnon", "de l'adepte", "de l'expert", "du maître"]

## Équipement par tier (T1 à T6), fabriqué à la forge et à la tannerie : id de base -> nom, emplacement, statistiques.
const GEAR := {
	"sword": {"name": "Épée", "slot": "weapon", "type": "Arme", "station": "forge", "category": "Armes",
		"damage": [8.0, 12.0, 17.0, 23.0, 30.0, 38.0], "mats": ["block", 3, "plank", 2], "desc": "Une épée équilibrée, forgée par Brann."},
	"shield": {"name": "Bouclier", "slot": "offhand", "type": "Bouclier", "station": "forge", "category": "Armes",
		"max_health": [15.0, 25.0, 40.0, 60.0, 85.0, 115.0], "mats": ["plank", 3, "leather", 1], "desc": "Des planches cerclées de métal."},
	"helm": {"name": "Capuche", "slot": "head", "type": "Tête", "station": "tanner", "category": "Armures de cuir",
		"max_health": [10.0, 15.0, 24.0, 36.0, 50.0, 68.0], "mats": ["leather", 2], "desc": "Protège des coups et du froid."},
	"armor": {"name": "Armure", "slot": "armor", "type": "Torse", "station": "tanner", "category": "Armures de cuir",
		"max_health": [30.0, 50.0, 80.0, 120.0, 170.0, 230.0], "mats": ["leather", 3, "cloth", 1], "desc": "Un plastron doublé de fourrure."},
	"boots": {"name": "Bottes", "slot": "feet", "type": "Pieds", "station": "tanner", "category": "Armures de cuir",
		"max_health": [6.0, 10.0, 16.0, 24.0, 34.0, 46.0], "speed": [0.3, 0.5, 0.6, 0.7, 0.8, 0.9], "mats": ["leather", 2],
		"desc": "Légères : on court un peu plus vite."},
}

## Équipement de base selon la classe : l'« épée » et le « bouclier » forgés par Brann prennent
## la forme de l'arme et de la pièce de main gauche du héros (même objet, même statistiques).
const CLASS_GEAR := {
	"gardien": {"weapon": ["Épée", "Une épée équilibrée, forgée par Brann."],
		"offhand": ["Bouclier", "Des planches cerclées de métal."]},
	"berserker": {"weapon": ["Hache de guerre", "Une lourde hache à double tranchant."],
		"offhand": ["Brassard de rage", "Un brassard clouté et fourré qui encaisse les coups."]},
	"assassin": {"weapon": ["Dague", "Une lame courte, courbe et vive."],
		"offhand": ["Dague de parade", "Une seconde lame pour parer et frapper dans la foulée."]},
	"archer": {"weapon": ["Arc", "Un arc souple et précis, en bois de frêne."],
		"offhand": ["Carquois", "Des flèches empennées, toujours à portée de main."]},
	"mage": {"weapon": ["Bâton", "Un bâton gravé de runes, coiffé d'éclats de givre."],
		"offhand": ["Orbe de mana", "Une sphère de cristal pleine de mana, qui flotte au-dessus de la main."]},
	"pretre": {"weapon": ["Sceptre", "Un sceptre béni, coiffé d'un soleil d'or."],
		"offhand": ["Reliquaire", "Une lanterne d'or où brûle une lumière sacrée."]},
}


## Renomme l'équipement de base pour la classe jouée (appelé au chargement du héros).
static func apply_class_gear(hero: String) -> void:
	var gear: Dictionary = CLASS_GEAR.get(hero, CLASS_GEAR["gardien"])
	for pair in [["sword", "weapon"], ["shield", "offhand"]]:
		var info: Array = gear[pair[1]]
		for t in range(1, MAX_TIER + 1):
			var id := "%s_%d" % [pair[0], t]
			if not ITEMS.has(id):
				continue
			ITEMS[id]["name"] = "%s %s" % [info[0], TIER_TITLES[t - 1]]
			ITEMS[id]["desc"] = info[1]
			if hero == "gardien":
				ITEMS[id].erase("icon")
			else:
				ITEMS[id]["icon"] = "gear_%s_%s" % [hero, pair[1]]
	for pair in [["stone_sword", "weapon", "en pierre"], ["wooden_shield", "offhand", "en bois"]]:
		if ITEMS.has(pair[0]):
			var info2: Array = gear[pair[1]]
			ITEMS[pair[0]]["name"] = "%s %s" % [info2[0], pair[2]]
			if hero == "gardien":
				ITEMS[pair[0]].erase("icon")
			else:
				ITEMS[pair[0]]["icon"] = "gear_%s_%s" % [hero, pair[1]]


## Objets fixes (équipement, potions, trophées). Les ressources et outils sont ajoutés par _build_items().
const BASE_ITEMS := {
	"berries": {"name": "Baies rouges", "tier": 1, "type": "Ressource", "desc": "Des baies sucrées qui servent aux potions."},
	"wolf_fang": {"name": "Croc de loup", "tier": 2, "type": "Trophée", "desc": "Arraché à un loup des neiges. Brann en a besoin pour les armes de héros."},
	"bear_claw": {"name": "Griffe d'ours", "tier": 3, "type": "Trophée", "desc": "Une griffe noire, longue comme un couteau."},
	"frost_core": {"name": "Cœur de givre", "tier": 4, "type": "Trophée", "desc": "Le cristal qui animait un golem. Il ne fond jamais."},
	"dust_water": {"name": "Poussière des marées", "tier": 3, "type": "Poussière", "weight": 0.02, "desc": "Tombe des créatures des Abysses de Nérelle. Elle améliore les gemmes des marées."},
	"dust_air": {"name": "Poussière des vents", "tier": 4, "type": "Poussière", "weight": 0.02, "desc": "Tombe des créatures des Cimes de Zéphyrion. Elle améliore les gemmes des vents."},
	"dust_fire": {"name": "Poussière de braise", "tier": 5, "type": "Poussière", "weight": 0.02, "desc": "Tombe des créatures de la Forge d'Ignar. Elle améliore les gemmes de braise."},
	"dust_cosmic": {"name": "Poussière d'étoiles", "tier": 6, "type": "Poussière", "weight": 0.02, "desc": "Tombe des créatures du Puits de Vélyth. Elle améliore les gemmes astrales."},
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
	# Armes de classe : fabriquées en terminant la quête de son héros. Elles débloquent ses 3 compétences.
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
	"grilled_fish": {"name": "Poisson grillé", "tier": 1, "type": "Nourriture", "use": {"health": 60.0},
		"desc": "Croustillant dehors, fondant dedans. Rend 60 points de vie."},
	"fish_stew": {"name": "Soupe du pêcheur", "tier": 3, "type": "Nourriture", "use": {"health": 120.0, "mana": 60.0},
		"desc": "La recette secrète de Nils. Rend 120 points de vie et 60 de mana."},
}

## Ateliers de la ville : chacun a son artisan et ses recettes.
const STATIONS := {
	"forge": {"at": "à la forge", "name": "Forge", "npc": "Brann", "where": "au nord-ouest de la place",
		"desc": "Armes, boucliers... et les armes de héros."},
	"sawmill": {"at": "à la scierie", "name": "Scierie", "npc": "Sven", "where": "au sud-ouest de la place", "desc": "Scie le bois en planches."},
	"mason": {"at": "à la taillerie", "name": "Taillerie", "npc": "Mara", "where": "au sud-ouest de la place", "desc": "Taille la pierre en blocs."},
	"weaver": {"at": "à la tisserie", "name": "Tisserie", "npc": "Ysolde", "where": "au sud-est de la place", "desc": "Tisse les fibres en tissu."},
	"toolmaker": {"at": "à l'atelier d'outils", "name": "Atelier d'outils", "npc": "Olaf", "where": "au nord-ouest de la place",
		"desc": "Haches, pioches et faucilles pour récolter."},
	"fisher": {"at": "à la cabane du pêcheur", "name": "Cabane du pêcheur", "npc": "Nils", "where": "à l'est de la place",
		"desc": "Cannes à pêche et plats de poisson."},
	"tanner": {"at": "à la tannerie", "name": "Tannerie", "npc": "Gunnar", "where": "au nord-est de la place",
		"desc": "Tanne les peaux en cuir et coud les armures de cuir."},
	"alchemist": {"at": "au laboratoire", "name": "Laboratoire", "npc": "Elva", "where": "au nord-est de la place",
		"desc": "Potions de soin et de mana."},
}
const STATION_ORDER := ["forge", "tanner", "alchemist", "sawmill", "mason", "weaver", "toolmaker", "fisher"]

## Recettes fixes (les recettes d'affinage et d'outils sont générées dans _build_recipes()).
const BASE_RECIPES := [
	{"id": "stone_sword", "station": "forge", "category": "Armes", "inputs": {"plank": 2, "block": 2}, "output": "stone_sword", "amount": 1, "time": 2.0},
	{"id": "wooden_shield", "station": "forge", "category": "Armes", "inputs": {"plank": 3, "leather": 1}, "output": "wooden_shield", "amount": 1, "time": 2.0},
	{"id": "leather_cap", "station": "tanner", "category": "Armures de cuir", "inputs": {"leather": 2}, "output": "leather_cap", "amount": 1, "time": 1.5},
	{"id": "leather_armor", "station": "tanner", "category": "Armures de cuir", "inputs": {"leather": 3, "cloth": 1}, "output": "leather_armor", "amount": 1, "time": 2.5},
	{"id": "leather_boots", "station": "tanner", "category": "Armures de cuir", "inputs": {"leather": 2}, "output": "leather_boots", "amount": 1, "time": 1.5},
	{"id": "lame_gardien", "station": "forge", "category": "Arme de héros", "class": "gardien", "inputs": {"stone": 8, "plank": 2, "wolf_fang": 3}, "output": "lame_gardien", "amount": 1, "time": 3.0},
	{"id": "baton_sacre", "station": "forge", "category": "Arme de héros", "class": "pretre", "inputs": {"berries": 6, "plank": 3, "wolf_fang": 3}, "output": "baton_sacre", "amount": 1, "time": 3.0},
	{"id": "arc_chasseur", "station": "forge", "category": "Arme de héros", "class": "archer", "inputs": {"wood": 8, "leather": 1, "wolf_fang": 3}, "output": "arc_chasseur", "amount": 1, "time": 3.0},
	{"id": "baton_givre", "station": "forge", "category": "Arme de héros", "class": "mage", "inputs": {"stone": 6, "plank": 2, "wolf_fang": 3}, "output": "baton_givre", "amount": 1, "time": 3.0},
	{"id": "hache_nord", "station": "forge", "category": "Arme de héros", "class": "berserker", "inputs": {"wood": 10, "stone": 4, "wolf_fang": 3}, "output": "hache_nord", "amount": 1, "time": 3.0},
	{"id": "dagues_ombre", "station": "forge", "category": "Arme de héros", "class": "assassin", "inputs": {"stone": 4, "leather": 2, "wolf_fang": 3}, "output": "dagues_ombre", "amount": 1, "time": 3.0},
	{"id": "potion_health", "station": "alchemist", "category": "Potions", "inputs": {"berries": 3}, "output": "potion_health", "amount": 1, "time": 1.0},
	{"id": "potion_mana", "station": "alchemist", "category": "Potions", "inputs": {"berries": 2, "fiber": 1}, "output": "potion_mana", "amount": 1, "time": 1.0},
	{"id": "grilled_fish", "station": "fisher", "category": "Cuisine", "inputs": {"fish": 2}, "output": "grilled_fish", "amount": 1, "time": 1.2},
	{"id": "grilled_fish_2", "station": "fisher", "category": "Cuisine", "inputs": {"fish_2": 1}, "output": "grilled_fish", "amount": 1, "time": 1.2},
	{"id": "fish_stew", "station": "fisher", "category": "Cuisine", "inputs": {"fish_3": 2, "berries": 2}, "output": "fish_stew", "amount": 1, "time": 2.0},
]

## Style d'attaque de base de chaque classe (quand son arme de classe est équipée).
## range : portée ; cooldown : temps entre deux coups ; projectile : "" (corps à corps), "arrow", "frost", "holy".
## Monstres : tier, vie, dégâts, vitesse, XP, butin. model : assets/models/<model>.glb
## ranged : lance des projectiles (spectre). telegraph : temps d'élan avant le coup (on peut esquiver).
const MOBS := {
	"wolf": {"name": "Loup gris", "tier": 1, "level": 1, "model": "mobs/wolf", "health": 45.0, "damage": 6.0, "speed": 3.6,
		"aggro": 6.0, "range": 1.6, "cooldown": 1.6, "telegraph": 0.35, "xp": 22, "loot": {"hide": 2, "wolf_fang": 1}, "scale": 1.0},
	"boar": {"name": "Sanglier des neiges", "tier": 1, "level": 2, "model": "mobs/boar", "health": 75.0, "damage": 9.0, "speed": 3.2,
		"aggro": 5.0, "range": 1.6, "cooldown": 1.8, "telegraph": 0.45, "xp": 32, "loot": {"hide": 3}, "scale": 1.0},
	"wolf_alpha": {"name": "Loup alpha", "tier": 2, "level": 4, "model": "mobs/wolf", "health": 130.0, "damage": 13.0, "speed": 4.2,
		"aggro": 7.5, "range": 1.9, "cooldown": 1.4, "telegraph": 0.35, "xp": 60, "loot": {"hide_2": 2, "wolf_fang": 2},
		"scale": 1.35, "tint": Color(0.55, 0.55, 0.62)},
	"brigand": {"name": "Brigand des collines", "tier": 2, "level": 5, "model": "npcs/brigand", "health": 160.0, "damage": 15.0,
		"speed": 3.8, "aggro": 7.0, "range": 1.9, "cooldown": 1.5, "telegraph": 0.4, "xp": 80, "loot": {"leather_2": 1, "cloth_2": 1},
		"scale": 1.0, "humanoid": true},
	"bear": {"name": "Ours des glaces", "tier": 3, "level": 7, "model": "mobs/bear", "health": 340.0, "damage": 24.0, "speed": 3.3,
		"aggro": 6.5, "range": 2.4, "cooldown": 2.0, "telegraph": 0.6, "xp": 160, "loot": {"hide_3": 3, "bear_claw": 1}, "scale": 1.0},
	"wraith": {"name": "Spectre de givre", "tier": 3, "level": 8, "model": "mobs/wraith", "health": 180.0, "damage": 16.0, "speed": 3.0,
		"aggro": 9.0, "range": 8.0, "cooldown": 2.2, "telegraph": 0.5, "xp": 140, "loot": {"fiber_3": 2, "cloth_3": 1},
		"scale": 1.0, "ranged": true, "floating": true},
	"golem": {"name": "Golem de givre", "tier": 4, "level": 10, "model": "mobs/golem", "health": 700.0, "damage": 38.0, "speed": 2.6,
		"aggro": 7.0, "range": 2.8, "cooldown": 2.4, "telegraph": 0.75, "xp": 380, "loot": {"stone_4": 3, "frost_core": 1}, "scale": 1.0},
	"bear_frost": {"name": "Ours des cimes", "tier": 4, "level": 11, "model": "mobs/bear", "health": 620.0, "damage": 34.0, "speed": 3.5,
		"aggro": 7.0, "range": 2.5, "cooldown": 1.9, "telegraph": 0.55, "xp": 330, "loot": {"hide_4": 3, "bear_claw": 1},
		"scale": 1.25, "tint": Color(0.85, 0.9, 1.05)},
	"yeti": {"name": "Yéti", "tier": 5, "level": 13, "model": "mobs/bear", "health": 1100.0, "damage": 52.0, "speed": 3.6,
		"aggro": 7.5, "range": 2.8, "cooldown": 1.9, "telegraph": 0.55, "xp": 620, "loot": {"hide_5": 3, "frost_core": 1},
		"scale": 1.55, "tint": Color(1.25, 1.25, 1.3)},
	"wraith_lord": {"name": "Seigneur spectral", "tier": 5, "level": 14, "model": "mobs/wraith", "health": 760.0, "damage": 44.0,
		"speed": 3.2, "aggro": 10.0, "range": 9.0, "cooldown": 2.0, "telegraph": 0.5, "xp": 580, "loot": {"fiber_5": 2, "cloth_5": 1},
		"scale": 1.3, "ranged": true, "floating": true, "tint": Color(0.8, 0.55, 1.2)},
	"golem_ancient": {"name": "Golem ancien", "tier": 6, "level": 16, "model": "mobs/golem", "health": 1900.0, "damage": 72.0,
		"speed": 2.8, "aggro": 7.5, "range": 3.0, "cooldown": 2.3, "telegraph": 0.7, "xp": 1100, "loot": {"stone_6": 3, "frost_core": 2},
		"scale": 1.4, "tint": Color(0.6, 0.75, 1.3)},
	"wolf_rune": {"name": "Loup runique", "tier": 6, "level": 17, "model": "mobs/wolf", "health": 1300.0, "damage": 60.0, "speed": 4.6,
		"aggro": 9.0, "range": 2.2, "cooldown": 1.3, "telegraph": 0.35, "xp": 1000, "loot": {"hide_6": 3, "wolf_fang": 3},
		"scale": 1.8, "tint": Color(0.55, 0.9, 1.3)},
	# Tour de l'Ombre : « dust » = [poussière, min, max] lâchée à la mort ; « lord » = seigneur (nom sans « Chef · »).
	"water_sprite": {"name": "Ondine des abysses", "tier": 3, "level": 6, "model": "mobs/water_sprite", "health": 95.0, "damage": 10.0,
		"speed": 3.1, "aggro": 8.5, "range": 7.5, "cooldown": 2.1, "telegraph": 0.5, "xp": 60, "loot": {}, "scale": 1.0,
		"ranged": true, "floating": true, "projectile": "water", "dust": ["dust_water", 1, 2], "element": "water"},
	"water_beast": {"name": "Chien des marées", "tier": 3, "level": 6, "model": "mobs/water_beast", "health": 130.0, "damage": 12.0,
		"speed": 4.3, "aggro": 8.0, "range": 1.8, "cooldown": 1.4, "telegraph": 0.35, "xp": 70, "loot": {}, "scale": 1.0,
		"dust": ["dust_water", 1, 2], "element": "water"},
	"water_brute": {"name": "Colosse de corail", "tier": 3, "level": 7, "model": "mobs/water_brute", "health": 330.0, "damage": 22.0,
		"speed": 2.7, "aggro": 7.5, "range": 2.8, "cooldown": 2.3, "telegraph": 0.7, "xp": 170, "loot": {}, "scale": 1.0,
		"dust": ["dust_water", 2, 4], "element": "water"},
	"water_boss": {"name": "Nérelle, reine des abysses", "tier": 3, "level": 8, "model": "mobs/water_boss", "health": 420.0, "damage": 20.0,
		"speed": 3.0, "aggro": 12.0, "range": 3.4, "cooldown": 2.0, "telegraph": 0.75, "xp": 400, "loot": {}, "scale": 1.0,
		"lord": true, "floating": true, "projectile": "water", "dust": ["dust_water", 15, 20], "element": "water"},
	"air_sprite": {"name": "Sylphe des nues", "tier": 4, "level": 10, "model": "mobs/air_sprite", "health": 180.0, "damage": 19.0,
		"speed": 3.1, "aggro": 8.5, "range": 7.5, "cooldown": 2.1, "telegraph": 0.5, "xp": 114, "loot": {}, "scale": 1.0,
		"ranged": true, "floating": true, "projectile": "wind", "dust": ["dust_air", 1, 2], "element": "air"},
	"air_beast": {"name": "Lynx des bourrasques", "tier": 4, "level": 10, "model": "mobs/air_beast", "health": 247.0, "damage": 23.0,
		"speed": 4.3, "aggro": 8.0, "range": 1.8, "cooldown": 1.4, "telegraph": 0.35, "xp": 133, "loot": {}, "scale": 1.0,
		"dust": ["dust_air", 1, 2], "element": "air"},
	"air_brute": {"name": "Gardien des tempêtes", "tier": 4, "level": 11, "model": "mobs/air_brute", "health": 627.0, "damage": 42.0,
		"speed": 2.7, "aggro": 7.5, "range": 2.8, "cooldown": 2.3, "telegraph": 0.7, "xp": 323, "loot": {}, "scale": 1.0,
		"dust": ["dust_air", 2, 4], "element": "air"},
	"air_boss": {"name": "Zéphyrion, seigneur des vents", "tier": 4, "level": 12, "model": "mobs/air_boss", "health": 798.0, "damage": 38.0,
		"speed": 3.0, "aggro": 12.0, "range": 3.4, "cooldown": 2.0, "telegraph": 0.75, "xp": 760, "loot": {}, "scale": 1.0,
		"lord": true, "floating": true, "projectile": "wind", "dust": ["dust_air", 15, 20], "element": "air"},
	"fire_sprite": {"name": "Diablotin de braise", "tier": 5, "level": 14, "model": "mobs/fire_sprite", "health": 314.0, "damage": 33.0,
		"speed": 3.1, "aggro": 8.5, "range": 7.5, "cooldown": 2.1, "telegraph": 0.5, "xp": 198, "loot": {}, "scale": 1.0,
		"ranged": true, "floating": true, "projectile": "fire", "dust": ["dust_fire", 1, 2], "element": "fire"},
	"fire_beast": {"name": "Molosse de lave", "tier": 5, "level": 14, "model": "mobs/fire_beast", "health": 429.0, "damage": 40.0,
		"speed": 4.3, "aggro": 8.0, "range": 1.8, "cooldown": 1.4, "telegraph": 0.35, "xp": 231, "loot": {}, "scale": 1.0,
		"dust": ["dust_fire", 1, 2], "element": "fire"},
	"fire_brute": {"name": "Golem de magma", "tier": 5, "level": 15, "model": "mobs/fire_brute", "health": 1089.0, "damage": 73.0,
		"speed": 2.7, "aggro": 7.5, "range": 2.8, "cooldown": 2.3, "telegraph": 0.7, "xp": 561, "loot": {}, "scale": 1.0,
		"dust": ["dust_fire", 2, 4], "element": "fire"},
	"fire_boss": {"name": "Ignar le Forgeflamme", "tier": 5, "level": 16, "model": "mobs/fire_boss", "health": 1386.0, "damage": 66.0,
		"speed": 3.0, "aggro": 12.0, "range": 3.4, "cooldown": 2.0, "telegraph": 0.75, "xp": 1320, "loot": {}, "scale": 1.0,
		"lord": true, "floating": true, "projectile": "fire", "dust": ["dust_fire", 15, 20], "element": "fire"},
	"cosmic_sprite": {"name": "Astrelin", "tier": 6, "level": 18, "model": "mobs/cosmic_sprite", "health": 532.0, "damage": 56.0,
		"speed": 3.1, "aggro": 8.5, "range": 7.5, "cooldown": 2.1, "telegraph": 0.5, "xp": 336, "loot": {}, "scale": 1.0,
		"ranged": true, "floating": true, "projectile": "cosmic", "dust": ["dust_cosmic", 1, 2], "element": "cosmic"},
	"cosmic_beast": {"name": "Rôdeur stellaire", "tier": 6, "level": 18, "model": "mobs/cosmic_beast", "health": 728.0, "damage": 67.0,
		"speed": 4.3, "aggro": 8.0, "range": 1.8, "cooldown": 1.4, "telegraph": 0.35, "xp": 392, "loot": {}, "scale": 1.0,
		"dust": ["dust_cosmic", 1, 2], "element": "cosmic"},
	"cosmic_brute": {"name": "Titan astral", "tier": 6, "level": 19, "model": "mobs/cosmic_brute", "health": 1848.0, "damage": 123.0,
		"speed": 2.7, "aggro": 7.5, "range": 2.8, "cooldown": 2.3, "telegraph": 0.7, "xp": 951, "loot": {}, "scale": 1.0,
		"dust": ["dust_cosmic", 2, 4], "element": "cosmic"},
	"cosmic_boss": {"name": "Vélyth, l'Œil du Néant", "tier": 6, "level": 20, "model": "mobs/cosmic_boss", "health": 2352.0, "damage": 112.0,
		"speed": 3.0, "aggro": 12.0, "range": 3.4, "cooldown": 2.0, "telegraph": 0.75, "xp": 2240, "loot": {}, "scale": 1.0,
		"lord": true, "floating": true, "projectile": "cosmic", "dust": ["dust_cosmic", 15, 20], "element": "cosmic"},
}

## La ville (fermée) au centre ; les zones du monde sont décrites par WorldMap.
const HUB_RADIUS := 32.0


## Zone à une position du monde : la ville autour de l'origine, sinon la zone chargée (WorldMap.active).
static func zone_at(pos: Vector3) -> Dictionary:
	if Vector2(pos.x, pos.z).length() < 600.0:
		return WorldMap.TOWN
	return WorldMap.zone(WorldMap.active)


static func zone_by_id(id: String) -> Dictionary:
	return WorldMap.zone(id)


## Habitants : modèle, titre, rôle (atelier, banque, garde...), répliques. Placés sur les points
## « Spot_<nom> » de la ville (hub.glb), face à la place.
const NPCS := {
	"Brann": {"model": "artisan", "title": "Forgeron", "station": "forge",
		"lines": ["Une bonne lame commence par de bonnes planches et de bons blocs."]},
	"Sven": {"model": "bucheron", "title": "Scieur", "station": "sawmill",
		"lines": ["Deux bûches, une planche. Et une planche du tier d'avant pour les bois nobles."]},
	"Mara": {"model": "tailleuse", "title": "Tailleuse de pierre", "station": "mason",
		"lines": ["Le marbre du nord ? Il faut une pioche d'adepte pour l'arracher à la montagne."]},
	"Gunnar": {"model": "tanneur", "title": "Tanneur", "station": "tanner",
		"lines": ["Une peau mal dépecée, c'est du cuir perdu. Prends ton temps avec le couteau.",
			"Les ours du nord ont la peau la plus épaisse. Rapporte-m'en une !"]},
	"Elva": {"model": "alchimiste", "title": "Alchimiste", "station": "alchemist",
		"lines": ["Trois baies, un peu de patience, et voilà une potion de soin.", "Le coton dans la potion de mana ? Un secret de famille."]},
	"Ysolde": {"model": "tisserande", "title": "Tisserande", "station": "weaver",
		"lines": ["Rapporte-moi du coton, du lin ou du chanvre : je t'en ferai du tissu.", "Les peaux ? Va voir Gunnar, le tanneur. Moi, je ne touche qu'aux fibres."]},
	"Olaf": {"model": "outilleur", "title": "Outilleur", "station": "toolmaker",
		"lines": ["Sans outil, tu ne récoltes que du tier 1. Avec une hache de novice, tu coupes le pin !"]},
	"Nils": {"model": "pecheur", "title": "Pêcheur", "station": "fisher",
		"lines": ["Le lac est au sud. Les trous dans la glace sont déjà percés, profites-en."]},
	"Oswin": {"model": "marchand", "title": "Marchand", "role": "merchant",
		"lines": ["Des baies fraîches, du pain chaud ! Enfin... bientôt.", "Joyeux Noël, voyageur !"]},
	"Rurik": {"model": "bucheron", "title": "Écuyer", "role": "stable",
		"lines": ["Un bon cheval vaut mieux qu'une bonne épée. Enfin, presque.", "Le portail ? Il mène aux donjons. Prends des potions !"]},
	"Aldric": {"model": "banquier", "title": "Banquier", "role": "bank",
		"lines": ["Ton coffre est en sécurité ici."]},
	"Maren": {"model": "pecheur", "title": "Passeuse", "role": "island", "pos": Vector3(-6.5, 0, 24.0), "yaw": 0.35,
		"lines": ["Ton île t'attend, au large. Il faut le premium pour y aller.", "La mer est calme aujourd'hui."]},
	"Hedda": {"model": "marchand", "title": "Intendante de l'île", "role": "island_manage", "where": "island",
		"lines": ["Bienvenue chez toi !"]},
	"Ylva": {"model": "banquier", "title": "Gardienne du coffre", "role": "bank", "where": "island",
		"lines": ["Ton coffre de Vaelmyr, ici même, sur ton île."]},
	"Octave": {"model": "marchand", "title": "Hôtel des ventes", "role": "auction", "where": "plaza",
		"lines": ["Achète, vends, enchéris ! Tout Vaelmyr passe par mon comptoir.",
			"Un prix trop gourmand fait fuir les acheteurs. Regarde le prix du marché avant de vendre.",
			"Tes pièces t'attendent ici quand un lot trouve preneur."]},
	"Séraphine": {"model": "joailliere", "title": "Joaillière", "role": "jeweler", "where": "portal",
		"lines": ["Une gemme brute ne demande qu'à briller. Montre-moi ce que tu rapportes de la tour.",
			"La poussière de l'étage, voilà ce qui nourrit une gemme. Plus elle est grosse, plus elle a faim."]},
	"Hilda": {"model": "garde", "title": "Garde", "role": "guard",
		"lines": ["Les loups rôdent dans la neige. Reste sur tes gardes.", "À l'est, les collines grouillent de brigands."]},
	"Bertil": {"model": "garde", "title": "Garde", "role": "guard",
		"lines": ["Hors des murs, les loups attaquent à vue.", "La Forêt des Murmures, à l'ouest... j'y ai vu un ours énorme."]},
	"Edwin": {"model": "garde", "title": "Garde", "role": "guard",
		"lines": ["Halte ! Ah, c'est toi. Passe.", "Le lac est au sud. Méfie-toi des spectres."]},
}

## Quêtes. giver : habitant qui la donne. steps : gather (avoir N objets), kill (vaincre N monstres),
## craft (fabriquer N objets), deposit (déposer à la banque), reach (atteindre une zone).
## auto : la quête se termine toute seule (quête de classe : l'arme forgée est la récompense).
## consume : les objets demandés sont repris en rendant la quête.
const QUESTS := {
	"class_gardien": {"title": "Le serment du Gardien", "giver": "Brann", "class": "gardien", "auto": true, "weapon": "lame_gardien",
		"intro": "Un Gardien sans lame n'est qu'un homme qui espère. Rapporte-moi de la pierre dure et les crocs des loups qui rôdent autour de la ville : je te forgerai une épée digne de ton serment.",
		"steps": [{"type": "gather", "item": "stone", "count": 8}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "item": "lame_gardien", "count": 1}],
		"rewards": {"xp": 150}},
	"class_pretre": {"title": "La lumière de l'hiver", "giver": "Brann", "class": "pretre", "auto": true, "weapon": "baton_sacre",
		"intro": "Les baies rouges gardent la chaleur de l'été. Cueilles-en, puis prends trois crocs aux loups : je sculpterai un bâton qui portera ta lumière.",
		"steps": [{"type": "gather", "item": "berries", "count": 6}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "item": "baton_sacre", "count": 1}],
		"rewards": {"xp": 150}},
	"class_archer": {"title": "L'arc du chasseur", "giver": "Brann", "class": "archer", "auto": true, "weapon": "arc_chasseur",
		"intro": "Un bon arc commence par un bon bois. Coupe-m'en, et ramène les crocs de trois loups : la corde ne tiendra qu'avec eux.",
		"steps": [{"type": "gather", "item": "wood", "count": 8}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "item": "arc_chasseur", "count": 1}],
		"rewards": {"xp": 150}},
	"class_mage": {"title": "Le cristal de givre", "giver": "Brann", "class": "mage", "auto": true, "weapon": "baton_givre",
		"intro": "Dans les rochers dort un givre éternel. Casse-moi des pierres, rapporte trois crocs de loup, et ton bâton chantera le froid.",
		"steps": [{"type": "gather", "item": "stone", "count": 6}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "item": "baton_givre", "count": 1}],
		"rewards": {"xp": 150}},
	"class_berserker": {"title": "La hache du Nord", "giver": "Brann", "class": "berserker", "auto": true, "weapon": "hache_nord",
		"intro": "Ha ! Tu veux une vraie hache ? Alors abats des arbres, beaucoup, et arrache les crocs de trois loups à mains nues s'il le faut.",
		"steps": [{"type": "gather", "item": "wood", "count": 10}, {"type": "kill", "mob": "wolf", "count": 3}, {"type": "craft", "item": "hache_nord", "count": 1}],
		"rewards": {"xp": 150}},
	"class_assassin": {"title": "Les lames de l'ombre", "giver": "Brann", "class": "assassin", "auto": true, "weapon": "dagues_ombre",
		"intro": "Des lames légères demandent un cuir fin et des crocs bien tranchants. Chasse trois loups, fais tanner leurs peaux chez Gunnar, et reviens me voir sans bruit.",
		"steps": [{"type": "kill", "mob": "wolf", "count": 3}, {"type": "gather", "item": "leather", "count": 2}, {"type": "craft", "item": "dagues_ombre", "count": 1}],
		"rewards": {"xp": 150}},
	"outils": {"title": "Les outils du récolteur", "giver": "Olaf", "level": 1,
		"intro": "Ici, chaque ressource a son tier. Le bouleau et le calcaire se récoltent à la main, mais pour le pin ou le grès il te faut un outil de novice. Commence par te fabriquer une hache et une pioche de débutant : tu iras bien plus vite.",
		"outro": "Belles pièces ! Garde-les dans ton sac, tu t'en serviras tout seul. Tiens, une faucille pour le coton.",
		"steps": [{"type": "craft", "item": "hatchet_1", "count": 1}, {"type": "craft", "item": "pickaxe_1", "count": 1}],
		"rewards": {"xp": 100, "items": {"sickle_1": 1}}},
	"banque": {"title": "Un coffre bien à toi", "giver": "Aldric", "level": 1,
		"intro": "Ton sac n'est pas sans fond, voyageur. Dépose ce dont tu n'as pas besoin dans ton coffre : quand il est ouvert, clique sur un objet de ton sac.",
		"outro": "Voilà, ton coffre est ouvert à ton nom. Il garde tout, même quand tu meurs.",
		"steps": [{"type": "deposit", "count": 1}], "rewards": {"xp": 60, "items": {"potion_health": 2}}},
	"ane": {"title": "Un âne pour la route", "giver": "Rurik", "level": 1,
		"intro": "Tu vois Grisou, là ? C'est un âne têtu, mais il porte des sacoches mieux que personne. Il a faim et il a peur des loups. Rapporte-lui huit baies, abats trois loups qui rôdent autour des écuries, et il te suivra partout.",
		"outro": "Regarde-le, il te fait déjà les yeux doux ! Grisou est à toi, avec ses sacoches. Appuie sur A pour monter en selle. Si tu veux plus rapide, j'ai aussi des chevaux... contre de l'argent.",
		"steps": [{"type": "gather", "item": "berries", "count": 8}, {"type": "kill", "mob": "wolf", "count": 3}],
		"rewards": {"xp": 200, "mount": "ane", "silver": 150}, "consume": true},
	"loups": {"title": "Les loups aux portes", "giver": "Hilda", "level": 1,
		"intro": "Les loups gris s'approchent des portes chaque nuit. Va en abattre cinq dans le Bois de Givrebranche. Clique sur eux pour attaquer, et roule avec Espace quand ils prennent leur élan !",
		"outro": "Cinq de moins ! Les enfants pourront jouer dans la neige ce soir. Prends ces potions.",
		"steps": [{"type": "kill", "mob": "wolf", "count": 5}], "rewards": {"xp": 140, "items": {"potion_health": 3}}},
	"peche": {"title": "Première prise", "giver": "Nils", "level": 1,
		"intro": "Tu veux pêcher ? Fabrique-toi une canne chez moi, puis descends au Lac Miroir-d'Argent, au sud. Clique sur un trou dans la glace et attends que ça morde. Rapporte-moi cinq truites !",
		"outro": "Cinq belles truites ! Tiens, goûte ma soupe, tu m'en diras des nouvelles.",
		"steps": [{"type": "craft", "item": "rod_1", "count": 1}, {"type": "reach", "zone": "lac"}, {"type": "gather", "item": "fish", "count": 5}],
		"rewards": {"xp": 160, "items": {"fish_stew": 2}}, "consume": true},
	"tissus": {"title": "Fil à fil", "giver": "Ysolde", "level": 2,
		"intro": "Le coton pousse dans les clairières autour de la ville. Fauche-en huit brins, puis tisse-moi quatre tissus simples.",
		"outro": "Quelle régularité ! Tu as des doigts de tisserande. Cette capuche te tiendra chaud.",
		"steps": [{"type": "gather", "item": "fiber", "count": 8}, {"type": "craft", "item": "cloth", "count": 4}],
		"rewards": {"xp": 180, "items": {"leather_cap": 1}}},
	"provisions": {"title": "Provisions d'hiver", "giver": "Oswin", "level": 2,
		"intro": "Mon étal est vide et Noël approche ! Rapporte-moi dix baies et trois poissons grillés, je te paierai en potions.",
		"outro": "Parfait, mes clients seront ravis ! Voici tes potions, comme promis.",
		"steps": [{"type": "gather", "item": "berries", "count": 10}, {"type": "gather", "item": "grilled_fish", "count": 3}],
		"rewards": {"xp": 200, "items": {"potion_mana": 3, "potion_health": 2}}, "consume": true},
	"pin": {"title": "Du pin pour l'hiver", "giver": "Sven", "level": 3, "requires": "outils",
		"intro": "Le pin pousse dans les Collines de Pierregel, à l'est. Il te faut une hache de novice (T2), fabriquée chez Olaf avec des planches et des blocs de tier 1. Rapporte-moi dix bûches de pin !",
		"outro": "Du beau pin bien sec ! Garde ces planches, tu en auras besoin pour tes prochains outils.",
		"steps": [{"type": "craft", "item": "hatchet_2", "count": 1}, {"type": "gather", "item": "wood_2", "count": 10}],
		"rewards": {"xp": 300, "items": {"plank_2": 6}}, "consume": true},
	"brigands": {"title": "Brigands des collines", "giver": "Bertil", "level": 4,
		"intro": "Des brigands ont pris les Collines de Pierregel, à l'est. Ils attaquent nos bûcherons. Va en mettre cinq hors d'état de nuire.",
		"outro": "Les collines respirent de nouveau ! Cette armure de cuir a appartenu à un vieux garde. Elle est à toi.",
		"steps": [{"type": "reach", "zone": "pierregel"}, {"type": "kill", "mob": "brigand", "count": 5}],
		"rewards": {"xp": 420, "items": {"leather_armor": 1}}},
	"ours": {"title": "L'ours de la Forêt des Murmures", "giver": "Hilda", "level": 6, "requires": "loups",
		"intro": "Un ours des glaces énorme rôde dans la Forêt des Murmures, à l'ouest. Il est trop fort pour mes gardes. Abats-le, et rapporte-moi sa griffe.",
		"outro": "Par tous les flocons... tu l'as fait ! Toute la ville te doit une fière chandelle.",
		"steps": [{"type": "kill", "mob": "bear", "count": 1}, {"type": "gather", "item": "bear_claw", "count": 1}],
		"rewards": {"xp": 600, "items": {"potion_health": 5}}, "consume": true},
	"golem": {"title": "Le cœur de givre", "giver": "Mara", "level": 8,
		"intro": "Au nord, dans les Crocs du Nord, des golems de givre gardent le marbre. Leur cœur est un cristal qui ne fond jamais. Rapporte-m'en un, et je te taillerai des blocs de marbre.",
		"outro": "Il pulse encore de froid... Magnifique. Voici le marbre, comme promis.",
		"steps": [{"type": "reach", "zone": "crocs"}, {"type": "kill", "mob": "golem", "count": 1}, {"type": "gather", "item": "frost_core", "count": 1}],
		"rewards": {"xp": 1000, "items": {"block_4": 5}}, "consume": true},
}

## Les six héros jouables. Modèles : assets/models/characters/<id>.glb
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

const MAX_LEVEL := 30

static var ITEMS := _build_items()
static var RECIPES := _build_recipes()

## Héros choisi sur l'écran de sélection (gardé pendant toute la partie).
static var selected_hero := "gardien"
## Nom du personnage et son emplacement de sauvegarde (-1 : partie de test, rien n'est sauvegardé).
static var player_name := "Aventurier"
static var current_slot := -1


static func tier_id(base: String, tier: int) -> String:
	return base if tier == 1 else "%s_%d" % [base, tier]


static func _build_items() -> Dictionary:
	var items := BASE_ITEMS.duplicate(true)
	for base in RESOURCES:
		var res: Dictionary = RESOURCES[base]
		for t in range(1, MAX_TIER + 1):
			items[tier_id(base, t)] = {"name": res["names"][t - 1], "tier": t, "type": "Ressource",
				"family": base, "desc": res["desc"]}
	for base in REFINED:
		var ref: Dictionary = REFINED[base]
		for t in range(1, MAX_TIER + 1):
			items[tier_id(base, t)] = {"name": ref["names"][t - 1], "tier": t, "type": "Matériau",
				"family": base, "desc": ref["desc"]}
	for kind in TOOLS:
		var tool: Dictionary = TOOLS[kind]
		for t in range(1, MAX_TIER + 1):
			var gathered: Dictionary = RESOURCES[tool["gathers"]]
			items["%s_%d" % [kind, t]] = {"name": "%s %s" % [tool["name"], TIER_TITLES[t - 1]], "tier": t, "type": "Outil",
				"tool": kind, "gather_speed": 1.0 + 0.35 * t,
				"desc": "Permet de %s jusqu'au tier %d (%s). Il suffit de l'avoir dans son sac." % [
					tool["verb"], t, String(gathered["names"][t - 1]).to_lower()]}
	for base in GEAR:
		var g: Dictionary = GEAR[base]
		for t in range(1, MAX_TIER + 1):
			var item := {"name": "%s %s" % [g["name"], TIER_TITLES[t - 1]], "tier": t, "type": g["type"], "slot": g["slot"],
				"desc": g["desc"]}
			for stat in ["damage", "max_health", "speed"]:
				if g.has(stat):
					item[stat] = g[stat][t - 1]
			items["%s_%d" % [base, t]] = item
	# Montures : un objet dans le sac, à équiper dans l'emplacement « Monture ».
	for id in Content.MOUNTS:
		var m: Dictionary = Content.MOUNTS[id]
		items["mount_" + id] = {"name": m["name"], "tier": m["tier"], "type": "Monture", "slot": "mount", "mount": id,
			"carry": m["carry"], "desc": "%s\nVitesse +%d %% · charge +%d kg. Équipe-la, puis A pour monter en selle." % [
				m["desc"], roundi(m["speed"] * 100), m["carry"]]}
	# Armes de classe (six par héros) : voir Arsenal
	items.merge(Arsenal.items(items), true)
	return items


## Poids d'un objet (kg).
static func item_weight(id: String) -> float:
	var item: Dictionary = ITEMS.get(id, {})
	if item.has("weight"):
		return float(item["weight"])
	var base: float = Content.FAMILY_WEIGHTS.get(item.get("family", ""), Content.WEIGHTS.get(item.get("type", ""), 1.0))
	if id == "berries":
		base = Content.FAMILY_WEIGHTS["berries"]
	if item.get("type", "") == "Monture":
		return base
	return base * (1.0 + 0.25 * (int(item.get("tier", 1)) - 1))


static func _build_recipes() -> Array:
	var list: Array = []
	for base in REFINED:
		var ref: Dictionary = REFINED[base]
		for t in range(1, MAX_TIER + 1):
			var inputs := {tier_id(ref["from"], t): 2}
			if t > 1:
				inputs[tier_id(base, t - 1)] = 1
			list.append({"id": tier_id(base, t), "station": ref["station"], "category": "Affinage",
				"inputs": inputs, "output": tier_id(base, t), "amount": 1, "time": 0.6 + 0.2 * t})
	for kind in TOOLS:
		for t in range(1, MAX_TIER + 1):
			var inputs := {}
			if t == 1:
				inputs = {"wood": 4, "stone": 2} if kind != "rod" else {"wood": 4, "fiber": 2}
			else:
				var p := tier_id("plank", t - 1)
				match kind:
					"hatchet": inputs = {p: 3, tier_id("block", t - 1): 2}
					"pickaxe": inputs = {p: 2, tier_id("block", t - 1): 3}
					"sickle": inputs = {p: 2, tier_id("block", t - 1): 1, tier_id("cloth", t - 1): 1}
					"rod": inputs = {p: 3, tier_id("cloth", t - 1): 2}
			list.append({"id": "%s_%d" % [kind, t], "station": "fisher" if kind == "rod" else "toolmaker",
				"category": "Outils", "inputs": inputs, "output": "%s_%d" % [kind, t], "amount": 1, "time": 1.2 + 0.3 * t})
	for base in GEAR:
		var g: Dictionary = GEAR[base]
		var mats: Array = g["mats"]
		for t in range(1, MAX_TIER + 1):
			var inputs := {}
			for k in range(0, mats.size(), 2):
				inputs[tier_id(mats[k], t)] = int(mats[k + 1]) + int((t - 1) / 2.0)
			list.append({"id": "%s_%d" % [base, t], "station": g["station"], "category": g["category"], "inputs": inputs,
				"output": "%s_%d" % [base, t], "amount": 1, "time": 1.5 + 0.35 * t})
	list.append_array(BASE_RECIPES)
	list.append_array(Arsenal.recipes())
	return list


## Cache les outils de récolte rangés dans le modèle d'un héros.
static func hide_hero_tools(hero: Node) -> void:
	for node in hero.find_children("Tool_*", "", true, false):
		(node as Node3D).visible = false


## Skin porté par le héros en cours (suffixe de modèle, "" = tenue de base).
static var selected_skin := ""


static func hero_model_path(id: String, skin: String = "-") -> String:
	var suffix := selected_skin if skin == "-" else skin
	if suffix != "" and Content.SKINS.has(suffix):
		var path := "res://assets/models/characters/%s_%s.glb" % [id, Content.SKINS[suffix]["model"]]
		if ResourceLoader.exists(path):
			return path
	return "res://assets/models/characters/%s.glb" % id


static func item_name(id: String) -> String:
	if ITEMS.has(id):
		return ITEMS[id]["name"]
	return id


static func item_tier(id: String) -> int:
	return ITEMS.get(id, {}).get("tier", 1)


static func item_icon(id: String) -> Texture2D:
	var path := "res://assets/icons/items/%s.png" % String(ITEMS.get(id, {}).get("icon", id))
	return load(path) if ResourceLoader.exists(path) else null


static func hero_name(id: String) -> String:
	for hero in HEROES:
		if hero["id"] == id:
			return hero["name"]
	return id


static func mob_name(id: String) -> String:
	return MOBS.get(id, {}).get("name", id)


## XP nécessaire pour passer du niveau `level` au suivant.
static func xp_to_next(level: int) -> int:
	return int(80.0 * pow(level, 1.6))


static func quest_step_text(step: Dictionary) -> String:
	var count: int = step.get("count", 1)
	match step["type"]:
		"gather":
			var verb := "Rapporte" if ITEMS.get(step["item"], {}).get("type", "") in ["Nourriture", "Trophée", "Matériau"] else "Récolte"
			return "%s %d × %s" % [verb, count, item_name(step["item"])]
		"kill":
			return "Vaincs %d × %s" % [count, mob_name(step["mob"])]
		"craft":
			return "Fabrique %d × %s" % [count, item_name(step["item"])]
		"deposit":
			return "Dépose un objet dans ton coffre à la banque"
		"reach":
			return "Rends-toi à : %s" % zone_by_id(step["zone"]).get("name", step["zone"])
	return ""


static func item_slot(id: String) -> String:
	return ITEMS.get(id, {}).get("slot", "")


static func get_recipe(id: String) -> Dictionary:
	for recipe in RECIPES:
		if recipe["id"] == id:
			return recipe
	return {}


## Recette qui fabrique cet objet (la première trouvée).
static func recipe_for(item_id: String) -> Dictionary:
	for recipe in RECIPES:
		if recipe["output"] == item_id:
			return recipe
	return {}


static func describe_inputs(inputs: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id in inputs:
		parts.append("%d %s" % [inputs[id], item_name(id)])
	return ", ".join(parts)


## Outil qui récolte cette famille de ressources ("" : à la main).
static func tool_for_family(family: String) -> String:
	return RESOURCES.get(family, {}).get("tool", "")
