class_name Content
extends RefCounted
## Données des nouveaux systèmes : montures, donjons (derrière le portail) et calendrier de l'Avent.

## Montures. price : en pièces d'argent chez Rurik l'écuyer (0 = ne s'achète pas).
## speed : bonus de vitesse en selle. source : comment l'obtenir.
const MOUNTS := {
	"ane": {"name": "Âne bâté", "model": "res://assets/models/mounts/ane.glb", "speed": 0.35, "price": 0,
		"source": "Quête de Rurik : « Un âne pour la route »",
		"desc": "Un âne gris têtu mais fidèle, chargé de deux sacoches de cuir. Ses sacoches donnent accès à ton coffre partout."},
	"cheval": {"name": "Cheval de trait", "model": "res://assets/models/mounts/cheval.glb", "speed": 0.55, "price": 1500,
		"source": "En vente chez Rurik", "desc": "Robuste et calme, il ne craint ni la neige ni les loups."},
	"loup": {"name": "Loup des neiges", "model": "res://assets/models/mounts/loup.glb", "speed": 0.7, "price": 6000,
		"source": "En vente chez Rurik (niveau 6)", "level": 6, "desc": "Un grand loup blanc dressé par les gardes du Nord. Rapide et effrayant."},
	"renne": {"name": "Renne de Noël", "model": "res://assets/models/mounts/renne.glb", "speed": 0.65, "price": 0,
		"source": "Calendrier de l'Avent, case du 24 décembre", "desc": "Son nez rouge éclaire les nuits d'hiver. Ses grelots tintent à chaque pas."},
}
const MOUNT_ORDER := ["ane", "cheval", "loup", "renne"]

## Donjons accessibles par le portail. Chaque donjon est une arène fermée, en vagues, avec un boss.
## silver : pièces gagnées par monstre (min, max) ; bonus : coffre du boss.
const DUNGEONS := {
	"grotte": {"name": "Grotte des Loups", "tier": 1, "level": 1, "color": Color(0.55, 0.75, 1.0),
		"desc": "Une grotte de glace où la meute se terre. Idéal pour débuter.",
		"waves": [["wolf", "wolf", "wolf"], ["wolf", "boar", "wolf", "boar"]], "boss": "wolf_alpha",
		"silver": [8, 15], "bonus": 120, "floor": Color(0.62, 0.7, 0.8), "wall": Color(0.45, 0.52, 0.62)},
	"repaire": {"name": "Repaire des Brigands", "tier": 2, "level": 4, "color": Color(0.95, 0.65, 0.35),
		"desc": "Un fort de rondins caché dans les collines. Les brigands y gardent leur butin.",
		"waves": [["brigand", "wolf_alpha"], ["brigand", "brigand", "wolf_alpha"]], "boss": "brigand",
		"silver": [20, 35], "bonus": 400, "floor": Color(0.5, 0.4, 0.3), "wall": Color(0.38, 0.27, 0.18)},
	"crypte": {"name": "Crypte gelée", "tier": 3, "level": 7, "color": Color(0.7, 0.55, 1.0),
		"desc": "Sous le lac dorment des spectres et un ours prisonnier des glaces.",
		"waves": [["wraith", "wraith"], ["wraith", "bear"]], "boss": "bear",
		"silver": [45, 70], "bonus": 1000, "floor": Color(0.35, 0.38, 0.5), "wall": Color(0.25, 0.25, 0.38)},
	"citadelle": {"name": "Citadelle de givre", "tier": 4, "level": 9, "color": Color(0.5, 0.95, 1.0),
		"desc": "Le cœur des Crocs du Nord. Seuls les plus forts en reviennent.",
		"waves": [["golem", "wraith"], ["bear", "wraith", "wraith"]], "boss": "golem",
		"silver": [90, 140], "bonus": 2500, "floor": Color(0.75, 0.88, 0.95), "wall": Color(0.5, 0.7, 0.85)},
}
const DUNGEON_ORDER := ["grotte", "repaire", "crypte", "citadelle"]
## Les boss de donjon sont plus forts que les monstres du même nom.
const BOSS_HEALTH := 3.0
const BOSS_DAMAGE := 1.4

## Calendrier de l'Avent : une case par jour du 1er au 24 décembre.
## silver : pièces ; items : objets ; mount : monture.
const ADVENT := [
	{"silver": 100}, {"items": {"potion_health": 3}}, {"silver": 150}, {"items": {"berries": 10}},
	{"items": {"potion_mana": 3}}, {"silver": 250}, {"items": {"plank": 10}}, {"items": {"fish_stew": 3}},
	{"silver": 300}, {"items": {"potion_health": 5}}, {"items": {"block": 10}}, {"silver": 400},
	{"items": {"cloth": 8}}, {"items": {"potion_mana": 5}}, {"silver": 500}, {"items": {"leather": 6}},
	{"silver": 600}, {"items": {"potion_health": 6, "potion_mana": 6}}, {"silver": 750}, {"items": {"plank_2": 8}},
	{"silver": 900}, {"items": {"fish_stew": 6}}, {"silver": 1200}, {"mount": "renne", "silver": 2000},
]


static func mount_name(id: String) -> String:
	return MOUNTS[id]["name"] if MOUNTS.has(id) else id


static func advent_text(day: int) -> String:
	var reward: Dictionary = ADVENT[day - 1]
	var parts := []
	if reward.has("mount"):
		parts.append("Monture : " + mount_name(reward["mount"]))
	if reward.has("silver"):
		parts.append("%d pièces d'argent" % reward["silver"])
	if reward.has("items"):
		for id in reward["items"]:
			parts.append("%d × %s" % [reward["items"][id], GameData.item_name(id)])
	return ", ".join(parts)


## Les cases s'ouvrent du 1er au 24 décembre, une par jour (les jours passés restent ouvrables).
## Hors de décembre, toutes les cases restent fermées.
static func advent_unlocked(day: int, date: Dictionary = {}) -> bool:
	if date.is_empty():
		date = Time.get_date_dict_from_system()
	if int(date["month"]) != 12:
		return false
	return int(date["day"]) >= day
