class_name Professions
extends RefCounted
## Métiers, comme sur la Table de destinée d'Albion Online.
## - Métiers de récolte : bûcheron, mineur, cueilleur, dépeceur, pêcheur.
## - Métiers d'artisan : un par atelier, chacun tenu par son artisan (forge, tannerie, laboratoire...).
## Chaque métier a une progression par tier, comme la Table de destinée d'Albion : T1 à T6,
## chacun de 1 à MAX_LEVEL (100). On progresse dans un tier en récoltant ou fabriquant à ce tier.
## Le tier suivant s'ouvre quand le précédent atteint UNLOCK_LEVEL (T1 et T2 sont ouverts d'emblée).
## Paliers de maîtrise à 25, 50, 75 et 100 : chances de doubler la récolte ou la fabrication.

const MAX_LEVEL := 100
const TIERS := 6
const UNLOCK_LEVEL := 20
const MASTERIES := [
	{"name": "Novice", "level": 1, "desc": "Tu connais les gestes de base."},
	{"name": "Compagnon", "level": 25, "desc": "+5 % de chances de doubler."},
	{"name": "Adepte", "level": 50, "desc": "+5 % de chances de doubler."},
	{"name": "Expert", "level": 75, "desc": "+5 % de chances de doubler."},
	{"name": "Grand maître", "level": 100, "desc": "+10 % de chances de doubler. Maîtrise complète du tier."},
]

## kind : "gather" (récolte) ou "craft" (atelier). family : ressource récoltée ; station : atelier.
## glyph : icône (voir SkillIcon) ; color : teinte de la branche.
const LIST := {
	"lumberjack": {"icon": "wood", "name": "Bûcheron", "kind": "gather", "family": "wood", "glyph": "axe", "color": Color(0.55, 0.85, 0.45),
		"desc": "Abattre les arbres : bouleau, pin, chêne, cèdre."},
	"miner": {"icon": "stone", "name": "Mineur", "kind": "gather", "family": "stone", "glyph": "pick", "color": Color(0.75, 0.75, 0.85),
		"desc": "Arracher la pierre aux rochers : calcaire, grès, granit, marbre."},
	"harvester": {"icon": "fiber", "name": "Cueilleur", "kind": "gather", "family": "fiber", "glyph": "sickle", "color": Color(0.95, 0.9, 0.6),
		"desc": "Faucher les fibres (coton, lin, chanvre, fleur de givre) et cueillir les baies."},
	"skinner": {"icon": "hide", "name": "Dépeceur", "kind": "gather", "family": "hide", "glyph": "knife", "color": Color(0.85, 0.55, 0.4),
		"desc": "Dépecer les bêtes abattues pour récupérer leur peau."},
	"angler": {"icon": "fish", "name": "Pêcheur", "kind": "gather", "family": "fish", "glyph": "fish", "color": Color(0.5, 0.8, 1.0),
		"desc": "Pêcher dans les trous de la glace du lac."},
	"blacksmith": {"icon": "stone_sword", "name": "Forgeron", "kind": "craft", "station": "forge", "glyph": "sword", "color": Color(1.0, 0.55, 0.3),
		"desc": "Brann : armes, boucliers et armes de héros."},
	"tanner": {"icon": "leather", "name": "Tanneur", "kind": "craft", "station": "tanner", "glyph": "hide", "color": Color(0.8, 0.55, 0.35),
		"desc": "Gunnar : cuir et armures de cuir."},
	"alchemist": {"icon": "potion_health", "name": "Alchimiste", "kind": "craft", "station": "alchemist", "glyph": "drop", "color": Color(0.5, 1.0, 0.6),
		"desc": "Elva : potions de soin et de mana."},
	"carpenter": {"icon": "plank", "name": "Scieur", "kind": "craft", "station": "sawmill", "glyph": "plank", "color": Color(0.85, 0.65, 0.4),
		"desc": "Sven : planches."},
	"stonemason": {"icon": "block", "name": "Tailleur de pierre", "kind": "craft", "station": "mason", "glyph": "block", "color": Color(0.8, 0.8, 0.75),
		"desc": "Mara : blocs de pierre."},
	"weaver": {"icon": "cloth", "name": "Tisserand", "kind": "craft", "station": "weaver", "glyph": "cloth", "color": Color(0.75, 0.55, 1.0),
		"desc": "Ysolde : tissus."},
	"toolsmith": {"icon": "hatchet_2", "name": "Outilleur", "kind": "craft", "station": "toolmaker", "glyph": "hammer", "color": Color(0.7, 0.75, 0.8),
		"desc": "Olaf : haches, pioches, faucilles."},
	"cook": {"icon": "grilled_fish", "name": "Cuisinier", "kind": "craft", "station": "fisher", "glyph": "pot", "color": Color(1.0, 0.8, 0.45),
		"desc": "Nils : plats de poisson et cannes à pêche."},
}
const GATHER_ORDER := ["lumberjack", "miner", "harvester", "skinner", "angler"]
const CRAFT_ORDER := ["blacksmith", "tanner", "alchemist", "carpenter", "stonemason", "weaver", "toolsmith", "cook"]


## Expérience pour passer du niveau `level` au suivant, dans un tier donné (plus long aux hauts tiers).
static func xp_needed(level: int, tier := 1) -> int:
	return int((12 + 3 * level) * (1.0 + 0.15 * (tier - 1)))


static func for_family(family: String) -> String:
	if family == "":
		return "harvester"  # les baies
	for id in GATHER_ORDER:
		if LIST[id]["family"] == family:
			return id
	return ""


static func for_station(station: String) -> String:
	for id in CRAFT_ORDER:
		if LIST[id]["station"] == station:
			return id
	return ""


## Index (0 à 4) de la maîtrise atteinte à ce niveau.
static func mastery_index(level: int) -> int:
	var index := 0
	for i in MASTERIES.size():
		if level >= MASTERIES[i]["level"]:
			index = i
	return index


## Vitesse de récolte ou de fabrication : +0,5 % par niveau du tier (+50 % au niveau 100).
static func speed_bonus(level: int) -> float:
	return 1.0 + 0.005 * (level - 1)


## Chances d'obtenir le double (paliers de maîtrise).
static func double_chance(level: int) -> float:
	var chance := 0.0
	for i in range(1, MASTERIES.size()):
		if level >= MASTERIES[i]["level"]:
			chance += 0.1 if i == MASTERIES.size() - 1 else 0.05
	return chance
