class_name WorldMap
extends RefCounted
## Carte du monde, façon Albion : la ville fermée au centre, et autour une grille de 62 zones.
## Chaque porte de la ville mène à une zone T1 ; plus on s'éloigne, plus le tier monte (jusqu'au T6).
## Les zones voisines sont reliées par des passages sur leurs bords (nord, sud, est, ouest).
## Une seule zone est chargée à la fois (construite par Zone), à l'écart de la ville.

const GRID_X := 4 ## colonnes de -4 à 4
const GRID_Y := 3 ## lignes de -3 à 3 (nord = négatif, comme l'axe z du jeu)
const ZONE_SIZE := 150.0 ## côté d'une zone (m)
const ORIGIN := Vector3(4000, 0, 0) ## où la zone active est construite
const DIRS := {"est": Vector2i(1, 0), "ouest": Vector2i(-1, 0), "sud": Vector2i(0, 1), "nord": Vector2i(0, -1)}
const OPPOSITE := {"est": "ouest", "ouest": "est", "sud": "nord", "nord": "sud"}
## Portes de la ville -> direction (la ville n'a pas de porte au nord : la banque y est adossée).
const TOWN_GATES := ["est", "ouest", "sud"]

const BIOMES := {
	1: {"id": "bois", "nouns": ["Bois", "Bosquet", "Clairière", "Vallon"], "color": Color(0.78, 0.9, 0.78),
		"mobs": ["wolf", "boar"], "deco": "pine", "deco_count": 30, "desc": "bouleau, calcaire, coton · loups, sangliers"},
	2: {"id": "collines", "nouns": ["Collines", "Coteaux", "Landes", "Plateau"], "color": Color(0.55, 0.88, 0.5),
		"mobs": ["wolf_alpha", "brigand"], "deco": "boulder", "deco_count": 34, "desc": "pin, grès, lin · loups alpha, brigands"},
	3: {"id": "foret", "nouns": ["Forêt", "Sylve", "Futaie", "Sous-bois"], "color": Color(0.45, 0.65, 1.0),
		"mobs": ["bear", "wraith"], "deco": "pine", "deco_count": 80, "desc": "chêne, granit, chanvre · ours, spectres"},
	4: {"id": "toundra", "nouns": ["Toundra", "Glacier", "Crocs", "Moraine"], "color": Color(0.78, 0.5, 1.0),
		"mobs": ["golem", "bear_frost"], "deco": "crystal", "deco_count": 34, "desc": "cèdre, marbre, fleur de givre · golems, ours des cimes"},
	5: {"id": "marais", "nouns": ["Marais gelé", "Tourbière", "Brumes", "Fondrière"], "color": Color(1.0, 0.5, 0.32),
		"mobs": ["yeti", "wraith_lord"], "deco": "deadtree", "deco_count": 46, "desc": "mélèze rouge, ardoise, soie · yétis, seigneurs spectraux"},
	6: {"id": "pics", "nouns": ["Pics", "Abîme", "Couronne", "Cimes"], "color": Color(1.0, 0.82, 0.3),
		"mobs": ["golem_ancient", "wolf_rune"], "deco": "crystal", "deco_count": 40, "desc": "givrecœur, pierre de lune, fil d'aurore · golems anciens, loups runiques"},
}
const QUALIFIERS := ["du Corbeau", "des Loups", "d'Argent", "de Brumeval", "du Vent noir", "de Hautecime", "des Murmures",
	"de Frostheim", "du Cerf blanc", "des Anciens", "de l'Aube", "de Givrelune", "du Hibou", "des Échos", "de Pierrefroide",
	"du Lynx", "de la Veuve", "des Cloches", "de Morne-Val", "du Faucon", "des Sources", "de Noirbois", "du Roi déchu",
	"des Runes", "de Clairgivre", "du Sanglier", "des Lanternes", "de Saint-Ivre", "du Silence", "des Ronces", "de l'Ermite",
	"des Glaces", "du Torrent", "de Blanche-Rive", "de la Harpe", "des Trois Pins", "du Gué", "des Corbeaux", "de Sombreval",
	"de l'Étoile", "du Dragon", "des Sept Lacs", "de la Comtesse", "du Grand Froid", "de Ventbrume", "des Oubliés",
	"du Héron", "de la Tour", "des Bannis", "du Vieux Pont", "de Lunargent", "des Chasseurs", "de l'Aurore", "du Gel",
	"de Rochenoire", "des Fées", "de Givrecor", "du Couchant", "des Ours", "du Levant", "de la Source"]
## Zones de l'ancienne carte, gardées pour les quêtes.
const NAMED := {
	Vector2i(1, 0): ["givrebranche", "Bois de Givrebranche"],
	Vector2i(2, 0): ["pierregel", "Collines de Pierregel"],
	Vector2i(0, 2): ["lac", "Lac Miroir-d'Argent"],
	Vector2i(-3, 0): ["murmures", "Forêt des Murmures"],
	Vector2i(1, -3): ["crocs", "Crocs du Nord"],
}
const TOWN := {"id": "town", "name": "Vaelmyr", "tier": 0, "color": Color(0.95, 0.85, 0.55), "desc": "Ville · zone sûre",
	"cell": Vector2i.ZERO}

static var zones: Dictionary = _build() ## id -> zone
static var cells: Dictionary = {} ## Vector2i -> id
static var active := "town" ## zone où se trouve le joueur


static func _build() -> Dictionary:
	var out := {}
	var qi := 0
	for y in range(-GRID_Y, GRID_Y + 1):
		for x in range(-GRID_X, GRID_X + 1):
			var cell := Vector2i(x, y)
			if cell == Vector2i.ZERO:
				continue
			var tier := clampi(absi(x) + absi(y), 1, 6)
			var biome: Dictionary = BIOMES[tier]
			var id := "z_%d_%d" % [x, y]
			var zone_name := ""
			if NAMED.has(cell):
				id = NAMED[cell][0]
				zone_name = NAMED[cell][1]
			else:
				var noun: String = biome["nouns"][posmod(x * 7 + y * 3, biome["nouns"].size())]
				zone_name = "%s %s" % [noun, QUALIFIERS[qi % QUALIFIERS.size()]]
				qi += 1
			var lake := cell == Vector2i(0, 2) or posmod(x * 5 + y * 11, 7) == 3
			out[id] = {"id": id, "name": zone_name, "tier": tier, "cell": cell, "biome": biome["id"], "lake": lake,
				"color": biome["color"], "seed": 1000 + (x + 10) * 37 + (y + 10) * 101,
				"desc": "Zone T%d · %s%s" % [tier, biome["desc"], " · pêche" if lake else ""]}
	return out


static func cell_id(cell: Vector2i) -> String:
	if cell == Vector2i.ZERO:
		return "town"
	if cells.is_empty():
		for id in zones:
			cells[zones[id]["cell"]] = id
	return cells.get(cell, "")


static func zone(id: String) -> Dictionary:
	if id == "town":
		return TOWN
	if id == "island":
		return Island.INFO
	return zones.get(id, {})


## Zone voisine dans une direction ("" si le bord du monde).
static func neighbor(id: String, dir: String) -> String:
	var here: Vector2i = zone(id).get("cell", Vector2i.ZERO)
	var target: String = cell_id(here + DIRS[dir])
	if target == "town" and not TOWN_GATES.has(OPPOSITE[dir]):
		return "" # pas de porte nord en ville
	return target


static func exits(id: String) -> Dictionary:
	var out := {}
	for dir in DIRS:
		var n := neighbor(id, dir)
		if n != "":
			out[dir] = n
	return out


static func tier_text(zone_info: Dictionary) -> String:
	return "" if int(zone_info.get("tier", 0)) == 0 else "T%d" % int(zone_info["tier"])
