class_name Professions
extends RefCounted
## Métiers, comme sur la Table de destinée d'Albion Online.
## - Métiers de récolte : bûcheron, mineur, cueilleur, dépeceur, pêcheur.
## - Métiers d'artisan : un par atelier, chacun tenu par son artisan (forge, tannerie, laboratoire...).
## Chaque métier monte jusqu'au niveau MAX_LEVEL en récoltant ou en fabriquant.
## Quatre maîtrises (Novice, Compagnon, Adepte, Expert) se débloquent avec le niveau :
## elles ouvrent les tiers 3 et 4 et donnent des bonus (vitesse, récolte ou fabrication en double).

const MAX_LEVEL := 40
## Niveau de métier requis pour récolter ou fabriquer chaque tier (T1 à T6).
const TIER_LEVEL := [1, 1, 5, 12, 20, 30]
const MASTERIES := [
	{"name": "Novice", "level": 1, "desc": "Tu connais les gestes de base."},
	{"name": "Compagnon", "level": 5, "desc": "Débloque le tier 3. +5 % de chances de doubler."},
	{"name": "Adepte", "level": 12, "desc": "Débloque le tier 4. +5 % de chances de doubler."},
	{"name": "Expert", "level": 25, "desc": "Maître reconnu de la ville. +10 % de chances de doubler."},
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


## Expérience de métier pour passer du niveau `level` au suivant.
static func xp_needed(level: int) -> int:
	return 25 + 15 * level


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


static func tier_level(tier: int) -> int:
	return TIER_LEVEL[clampi(tier, 1, TIER_LEVEL.size()) - 1]


## Nombre de maîtrises débloquées (1 à 4).
static func mastery_count(level: int) -> int:
	var count := 0
	for m in MASTERIES:
		if level >= m["level"]:
			count += 1
	return count


## Vitesse de récolte ou de fabrication : +2 % par niveau.
static func speed_bonus(level: int) -> float:
	return 1.0 + 0.02 * (level - 1)


## Chances d'obtenir le double (maîtrises).
static func double_chance(level: int) -> float:
	var chance := 0.0
	if level >= MASTERIES[1]["level"]:
		chance += 0.05
	if level >= MASTERIES[2]["level"]:
		chance += 0.05
	if level >= MASTERIES[3]["level"]:
		chance += 0.1
	return chance
