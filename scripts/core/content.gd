class_name Content
extends RefCounted
## Données des nouveaux systèmes : montures, donjons (derrière le portail) et calendrier de l'Avent.

## Montures. price : en pièces d'argent chez Rurik l'écuyer (0 = ne s'achète pas).
## speed : bonus de vitesse en selle. source : comment l'obtenir.
const MOUNTS := {
	"ane": {"name": "Âne bâté", "model": "res://assets/models/mounts/ane.glb", "speed": 0.35, "price": 0, "carry": 250, "tier": 2,
		"source": "Quête de Rurik : « Un âne pour la route »",
		"desc": "Un âne gris têtu mais fidèle, chargé de deux sacoches de cuir. Le meilleur porteur : ses sacoches ouvrent aussi ton coffre partout."},
	"cheval": {"name": "Cheval de trait", "model": "res://assets/models/mounts/cheval.glb", "speed": 0.55, "price": 1500, "carry": 150, "tier": 3,
		"source": "En vente chez Rurik", "desc": "Robuste et calme, il ne craint ni la neige ni les loups."},
	"loup": {"name": "Loup des neiges", "model": "res://assets/models/mounts/loup.glb", "speed": 0.7, "price": 6000, "carry": 90, "tier": 4,
		"source": "En vente chez Rurik (niveau 6)", "level": 6, "desc": "Un grand loup blanc dressé par les gardes du Nord. Rapide, mais il porte peu."},
	"renne": {"name": "Renne de Noël", "model": "res://assets/models/mounts/renne.glb", "speed": 0.65, "price": 0, "carry": 180, "tier": 4,
		"source": "Calendrier de l'Avent, case du 24 décembre", "desc": "Son nez rouge éclaire les nuits d'hiver. Ses grelots tintent à chaque pas."},
}
const MOUNT_ORDER := ["ane", "cheval", "loup", "renne"]

## Charge : ce que le héros porte sans être ralenti (kg). La monture équipée ajoute sa charge (« carry »).
const BASE_CARRY := 120.0
const CARRY_PER_LEVEL := 6.0
## Poids par type d'objet (kg, au tier 1 ; +25 % par tier).
const WEIGHTS := {"Ressource": 2.0, "Matériau": 1.5, "Outil": 3.0, "Arme": 4.0, "Arme de classe": 4.0, "Bouclier": 5.0,
	"Torse": 6.0, "Tête": 2.0, "Pieds": 2.0, "Potion": 0.5, "Nourriture": 0.5, "Trophée": 1.0, "Monture": 20.0}
const FAMILY_WEIGHTS := {"fish": 1.0, "hide": 3.0, "berries": 0.3, "stone": 3.0, "block": 2.5}

## Skins : tenues qui changent l'apparence du héros (même arme, mêmes compétences).
## model : suffixe du modèle (assets/models/characters/<classe>_<suffixe>.glb).
const SKINS := {
	"pere_noel": {"name": "Père Noël", "model": "santa", "color": Color(0.85, 0.2, 0.2),
		"desc": "Manteau rouge bordé de fourrure, barbe blanche, bonnet à pompon et hotte pleine de cadeaux.",
		"source": "Calendrier de l'Avent, case du 24 décembre"},
	"ombre": {"name": "Chevalier de l'Ombre", "model": "ombre", "color": Color(0.55, 0.35, 0.9), "gold": 1200,
		"desc": "Armure d'obsidienne aux liserés violets, heaume cornu aux yeux luisants et cape en lambeaux.",
		"source": "Boutique"},
	"solaire": {"name": "Paladin solaire", "model": "solaire", "color": Color(1.0, 0.85, 0.4), "gold": 1200,
		"desc": "Armure blanche et or, soleil sur le torse, couronne de rayons et cape crème.",
		"source": "Boutique"},
	"corsaire": {"name": "Corsaire des marées", "model": "corsaire", "color": Color(0.3, 0.6, 0.9), "gold": 900,
		"desc": "Long manteau bleu nuit à revers corail, écharpe rouge, bottes hautes et chapeau à plume.",
		"source": "Boutique"},
	"astral": {"name": "Arcaniste astral", "model": "astral", "color": Color(0.7, 0.5, 1.0), "gold": 1500,
		"desc": "Robe nébuleuse semée d'étoiles, épaulières de cristal et couronne d'étoiles flottantes.",
		"source": "Boutique"},
}
const SKIN_ORDER := ["ombre", "solaire", "corsaire", "astral", "pere_noel"]

## Titres : affichés sous le nom du héros.
const TITLES := {
	"aventurier": {"name": "Aventurier", "desc": "Tout le monde commence quelque part.", "source": "Dès le départ"},
	"cavalier": {"name": "Cavalier", "desc": "A gagné sa première monture.", "source": "Obtenir une monture"},
	"lutin": {"name": "Lutin de Noël", "desc": "A ouvert la case du 12 décembre.", "source": "Calendrier de l'Avent, 12 décembre"},
	"esprit_noel": {"name": "Esprit de Noël", "desc": "A ouvert la dernière case du calendrier.", "source": "Calendrier de l'Avent, 24 décembre"},
	"explorateur": {"name": "Explorateur des donjons", "desc": "A terminé un premier donjon.", "source": "Terminer un donjon"},
	"ombre_vivante": {"name": "Ombre vivante", "desc": "Porte la marque des chevaliers de l'Ombre.", "source": "Pack de l'Ombre"},
	"loup_de_mer": {"name": "Loup de mer", "desc": "Sent le sel et la poudre.", "source": "Pack des Marées"},
	"porte_aube": {"name": "Porte-Aube", "desc": "Le soleil se lève là où il passe.", "source": "Pack de l'Aube"},
	"enfant_etoiles": {"name": "Enfant des étoiles", "desc": "Né sous une pluie d'étoiles filantes.", "source": "Pack des Étoiles"},
	"vip_membre": {"name": "Membre VIP", "desc": "Fidèle soutien de Vaelmyr.", "source": "VIP niveau 4"},
	"vip_mecene": {"name": "Mécène de Vaelmyr", "desc": "Ses dons font briller la ville.", "source": "VIP niveau 8"},
	"vip_legende": {"name": "Légende de Vaelmyr", "desc": "Son nom est gravé sur la fontaine de la place.", "source": "VIP niveau 12"},
	"conquerant": {"name": "Conquérant du givre", "desc": "A vaincu le golem de la Citadelle de givre.", "source": "Terminer la Citadelle de givre"},
}
## Premium (comme Albion) : 7 jours, achetés en pièces d'or. Il ouvre l'accès à son île.
const PREMIUM_DAYS := 7
const PREMIUM_GOLD := 750
## Île personnelle : chaque niveau (payé en pièces d'argent) ajoute un îlot relié par une passerelle.
const ISLAND_LEVELS := [
	{"name": "Île sauvage", "cost": 0, "plots": 4, "adds": "Ta maison, un ponton et 4 parcelles à bâtir.", "islet": ""},
	{"name": "Île défrichée", "cost": 5000, "plots": 6, "adds": "2 parcelles de plus et une passerelle vers l'îlot potager (baies chaque jour).", "islet": "garden"},
	{"name": "Île habitée", "cost": 15000, "plots": 7, "adds": "1 parcelle de plus et une passerelle vers l'îlot atelier (scierie).", "islet": "workshop"},
	{"name": "Île prospère", "cost": 40000, "plots": 8, "adds": "1 parcelle de plus et une passerelle vers l'îlot coffre (ta banque sur l'île).", "islet": "vault"},
	{"name": "Île fortifiée", "cost": 90000, "plots": 9, "adds": "1 parcelle de plus et une passerelle vers l'îlot écurie (tes montures y paissent).", "islet": "stable"},
	{"name": "Île légendaire", "cost": 200000, "plots": 10, "adds": "La dernière parcelle et une passerelle vers l'îlot phare.", "islet": "lighthouse"},
]
## Bâtiments des parcelles de l'île (prix en argent + matériaux du sac).
const ISLAND_BUILDINGS := {
	"house": {"name": "Maison", "silver": 5000, "items": {"plank": 20, "block": 10},
		"desc": "Range des petits coffres, installe des lits et loge des travailleurs qui récoltent pour toi chaque jour."},
	"farm": {"name": "Ferme", "silver": 2000, "items": {"plank": 10},
		"desc": "Sème des baies, du coton ou du lin, puis récolte quand c'est mûr."},
}
## Meubles d'une maison : max par maison.
const HOUSE_FURNITURE := {
	"chest": {"name": "Petit coffre", "silver": 600, "items": {"plank": 8}, "max": 4,
		"desc": "16 emplacements et 300 kg de plus dans le stockage de l'île."},
	"bed": {"name": "Lit", "silver": 500, "items": {"plank": 6, "cloth": 4}, "max": 3,
		"desc": "Un lit par travailleur."},
}
const ISLAND_CHEST_SLOTS := 16
const ISLAND_CHEST_KG := 300.0
const WORKER_COST := 2500
## Travailleurs : métier, modèle, famille de ressource ramenée chaque jour.
const WORKERS := {
	"lumberjack": {"name": "Bûcheron", "model": "bucheron", "family": "wood"},
	"miner": {"name": "Mineur", "model": "outilleur", "family": "stone"},
	"harvester": {"name": "Cueilleuse", "model": "tisserande", "family": "fiber"},
	"skinner": {"name": "Dépeceur", "model": "tanneur", "family": "hide"},
	"angler": {"name": "Pêcheur", "model": "pecheur", "family": "fish"},
}
## Cultures de la ferme : objet récolté, quantité, temps de pousse (minutes réelles).
const FARM_CROPS := {
	"berries": {"name": "Baies rouges", "item": "berries", "yield": 14, "minutes": 20},
	"cotton": {"name": "Coton", "item": "fiber", "yield": 12, "minutes": 30},
	"flax": {"name": "Lin", "item": "fiber_2", "yield": 10, "minutes": 45},
}
## Coffres de la banque (comme Albion) : chacun ajoute 40 emplacements et 1 000 kg.
const BANK_CHEST_SLOTS := 40
const BANK_CHEST_KG := 1000.0
const BANK_CHEST_COSTS := [0, 20000, 60000, 150000, 350000, 800000]
## Boutique : paquets de pièces d'or. Prix affichés à titre indicatif : aucun paiement réel
## n'est branché (il faudra un vrai prestataire de paiement et un serveur).
const GOLD_PACKS := [
	{"gold": 500, "price": "4,99 €"},
	{"gold": 1100, "price": "9,99 €", "bonus": "+10 %"},
	{"gold": 2400, "price": "19,99 €", "bonus": "+20 %"},
	{"gold": 6500, "price": "49,99 €", "bonus": "+30 %"},
]
## Packs de la boutique (en pièces d'or) : un skin, un titre et des bonus. Un pack ne s'achète qu'une fois.
## gives : skin, title, mount, silver, premium (jours), dust (élément -> quantité), gems (éléments de petites gemmes).
const SHOP_PACKS := [
	{"id": "debutant", "name": "Pack du Voyageur", "gold": 600, "worth": 1100, "color": Color(0.85, 0.7, 0.4), "icon": "mount_cheval",
		"desc": "Pour bien démarrer : un cheval de trait, de l'argent et une semaine de VIP.",
		"gives": {"mount": "cheval", "silver": 15000, "premium": 7}},
	{"id": "marees", "name": "Pack des Marées", "gold": 1400, "worth": 2200, "color": Color(0.3, 0.6, 0.95), "icon": "skin_corsaire",
		"desc": "Le skin Corsaire des marées, le titre « Loup de mer », 150 poussières d'eau et une gemme des marées.",
		"gives": {"skin": "corsaire", "title": "loup_de_mer", "dust": {"water": 150}, "gems": ["water"]}},
	{"id": "ombre", "name": "Pack de l'Ombre", "gold": 1800, "worth": 2900, "color": Color(0.6, 0.4, 0.95), "icon": "skin_ombre",
		"desc": "Le skin Chevalier de l'Ombre, le titre « Ombre vivante », 100 poussières de chaque élément et 7 jours de VIP.",
		"gives": {"skin": "ombre", "title": "ombre_vivante", "dust": {"water": 100, "air": 100, "fire": 100, "cosmic": 100}, "premium": 7}},
	{"id": "aube", "name": "Pack de l'Aube", "gold": 1800, "worth": 2700, "color": Color(1.0, 0.8, 0.35), "icon": "skin_solaire",
		"desc": "Le skin Paladin solaire, le titre « Porte-Aube », 150 poussières de feu, deux gemmes de braise et 25 000 argent.",
		"gives": {"skin": "solaire", "title": "porte_aube", "dust": {"fire": 150}, "gems": ["fire", "fire"], "silver": 25000}},
	{"id": "etoiles", "name": "Pack des Étoiles", "gold": 2400, "worth": 3800, "color": Color(0.75, 0.5, 1.0), "icon": "skin_astral",
		"desc": "Le skin Arcaniste astral, le titre « Enfant des étoiles », 250 poussières cosmiques, une grande gemme astrale et 14 jours de VIP.",
		"gives": {"skin": "astral", "title": "enfant_etoiles", "dust": {"cosmic": 250}, "big_gems": ["cosmic"], "premium": 14}},
]

## VIP : 12 niveaux. Chaque pièce d'or dépensée donne 1 point VIP (le niveau reste acquis pour toujours).
## Les bonus comptent tant que le VIP est actif (jours achetés en or). Le premier VIP offre aussi l'île.
## xp, silver, gather, weapon_xp : bonus (0.10 = +10 %) ; title : titre offert en atteignant le niveau.
const VIP_LEVELS := [
	{"points": 0, "xp": 0.10, "silver": 0.10, "gather": 0.05, "weapon_xp": 0.05, "perk": "Ton île personnelle pour toujours"},
	{"points": 750, "xp": 0.13, "silver": 0.13, "gather": 0.07, "weapon_xp": 0.10, "perk": "Badge VIP argenté"},
	{"points": 2000, "xp": 0.16, "silver": 0.16, "gather": 0.09, "weapon_xp": 0.15, "perk": "Régénération hors combat plus rapide"},
	{"points": 4000, "xp": 0.19, "silver": 0.19, "gather": 0.11, "weapon_xp": 0.20, "perk": "Titre « Membre VIP »", "title": "vip_membre"},
	{"points": 7000, "xp": 0.22, "silver": 0.22, "gather": 0.13, "weapon_xp": 0.25, "perk": "Badge VIP doré"},
	{"points": 11000, "xp": 0.25, "silver": 0.25, "gather": 0.15, "weapon_xp": 0.30, "perk": "Relève plus rapide après une chute (3 s)"},
	{"points": 16000, "xp": 0.28, "silver": 0.28, "gather": 0.17, "weapon_xp": 0.35, "perk": "Charge portée +50 kg"},
	{"points": 23000, "xp": 0.31, "silver": 0.31, "gather": 0.19, "weapon_xp": 0.40, "perk": "Titre « Mécène de Vaelmyr »", "title": "vip_mecene"},
	{"points": 32000, "xp": 0.34, "silver": 0.34, "gather": 0.21, "weapon_xp": 0.45, "perk": "Badge VIP de rubis"},
	{"points": 45000, "xp": 0.37, "silver": 0.37, "gather": 0.23, "weapon_xp": 0.50, "perk": "Charge portée +100 kg"},
	{"points": 62000, "xp": 0.40, "silver": 0.40, "gather": 0.25, "weapon_xp": 0.55, "perk": "Badge VIP astral"},
	{"points": 85000, "xp": 0.45, "silver": 0.45, "gather": 0.28, "weapon_xp": 0.60, "perk": "Titre « Légende de Vaelmyr »", "title": "vip_legende"},
]
const VIP_COLORS := [Color(0.75, 0.78, 0.85), Color(0.82, 0.85, 0.92), Color(0.82, 0.85, 0.92), Color(0.82, 0.85, 0.92),
	Color(1.0, 0.8, 0.35), Color(1.0, 0.8, 0.35), Color(1.0, 0.8, 0.35), Color(1.0, 0.8, 0.35),
	Color(1.0, 0.4, 0.45), Color(1.0, 0.4, 0.45), Color(0.75, 0.55, 1.0), Color(0.75, 0.55, 1.0)]

## Durées de VIP achetables en or.
const PREMIUM_OFFERS := [
	{"days": 7, "gold": 750},
	{"days": 30, "gold": 2700},
	{"days": 90, "gold": 7500},
]
const MONTHS := ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]


static func date_text(date: Dictionary) -> String:
	if date.is_empty():
		return ""
	return "%d %s %d" % [int(date["day"]), MONTHS[clampi(int(date["month"]) - 1, 0, 11)], int(date["year"])]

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

## Tour de l'Ombre : un hall et quatre étages, chacun un donjon élémentaire de plusieurs salles
## (barrières qui tombent quand la salle est vidée, seigneur au bout). Chaque monstre lâche la poussière
## de l'étage ; le seigneur lâche une gemme de son élément. L'étage suivant s'ouvre quand le précédent est vaincu.
## rooms : monstres de chaque salle (sprite, beast, brute) ; la dernière salle est celle du seigneur.
const TOWER := {
	"abysses": {"name": "Abysses de Nérelle", "element": "water", "floor": 1, "tier": 3, "level": 6,
		"color": Color(0.35, 0.7, 1.0), "light": Color(0.35, 0.65, 1.0),
		"desc": "Un temple englouti où le corail a tout recouvert. Les ondines y chantent pour leur reine.",
		"rooms": [["beast", "beast", "sprite", "sprite", "beast", "sprite", "beast"],
			["brute", "sprite", "sprite", "beast", "beast", "beast", "sprite", "sprite"],
			["brute", "brute", "beast", "beast", "sprite", "sprite", "sprite", "beast", "beast"],
			["brute", "sprite", "sprite", "beast", "beast", "beast", "sprite", "sprite", "beast", "sprite", "beast"],
			["brute", "brute", "beast", "beast", "sprite", "sprite", "sprite", "beast", "beast", "brute", "sprite", "sprite"]],
		"adds": ["sprite", "beast"], "silver": [14, 26], "bonus": 900},
	"cimes": {"name": "Cimes de Zéphyrion", "element": "air", "floor": 2, "tier": 4, "level": 10,
		"color": Color(0.55, 0.95, 0.85), "light": Color(0.75, 0.95, 1.0),
		"desc": "Des terrasses battues par les vents, au-dessus des nuages. Le seigneur des vents n'y tolère personne.",
		"rooms": [["sprite", "sprite", "beast", "beast", "sprite", "beast", "sprite"],
			["brute", "beast", "beast", "sprite", "sprite", "sprite", "beast", "beast"],
			["brute", "brute", "sprite", "sprite", "beast", "beast", "beast", "sprite", "sprite", "beast"],
			["brute", "beast", "beast", "sprite", "sprite", "sprite", "beast", "beast", "beast", "sprite", "beast"],
			["brute", "brute", "sprite", "sprite", "beast", "beast", "beast", "sprite", "sprite", "beast", "brute", "sprite", "sprite"]],
		"adds": ["sprite", "sprite"], "silver": [30, 50], "bonus": 2000},
	"forge": {"name": "Forge d'Ignar", "element": "fire", "floor": 3, "tier": 5, "level": 14,
		"color": Color(1.0, 0.5, 0.18), "light": Color(1.0, 0.45, 0.15),
		"desc": "Une forge creusée dans un volcan éteint... pas tout à fait éteint. Les golems de magma y gardent l'enclume.",
		"rooms": [["beast", "beast", "beast", "sprite", "sprite", "beast", "sprite", "beast"],
			["brute", "brute", "sprite", "sprite", "beast", "beast", "beast", "sprite"],
			["brute", "brute", "brute", "beast", "beast", "beast", "sprite", "sprite", "sprite", "beast"],
			["brute", "brute", "sprite", "sprite", "beast", "beast", "beast", "sprite", "beast", "sprite", "beast"],
			["brute", "brute", "brute", "beast", "beast", "beast", "sprite", "sprite", "sprite", "beast", "brute", "sprite", "sprite"]],
		"adds": ["beast", "beast"], "silver": [55, 85], "bonus": 4500},
	"puits": {"name": "Puits de Vélyth", "element": "cosmic", "floor": 4, "tier": 6, "level": 18,
		"color": Color(0.7, 0.45, 1.0), "light": Color(0.6, 0.4, 1.0),
		"desc": "Le sommet de la tour s'ouvre sur le vide entre les étoiles. Quelque chose y ouvre un œil.",
		"rooms": [["sprite", "sprite", "sprite", "beast", "beast", "beast", "sprite", "beast"],
			["brute", "brute", "sprite", "sprite", "sprite", "beast", "beast", "beast", "sprite"],
			["brute", "brute", "brute", "sprite", "sprite", "sprite", "beast", "beast", "beast", "beast", "sprite"],
			["brute", "brute", "sprite", "sprite", "sprite", "beast", "beast", "beast", "sprite", "beast", "sprite", "beast"],
			["brute", "brute", "brute", "sprite", "sprite", "sprite", "beast", "beast", "beast", "beast", "sprite", "brute", "sprite", "sprite"]],
		"adds": ["sprite", "beast", "sprite"], "silver": [90, 140], "bonus": 9000},
}
const TOWER_ORDER := ["abysses", "cimes", "forge", "puits"]
const TOWER_HALL := "tour_hall"

## Gemmes : chaque élément a ses propres emplacements, une grosse gemme et quatre petites (vingt en tout).
## Une gemme a un élément, une taille et un niveau (1 à GEM_MAX) ; on la monte avec la poussière de son
## élément chez la joaillière. stats : bonus par niveau d'une petite gemme ; une grosse compte GEM_BIG_FACTOR fois.
const GEM_MAX := 15
const GEM_SMALL_SLOTS := 4
const GEM_BIG_FACTOR := 3.0
const GEMS := {
	"water": {"name": "Gemme des marées", "dust": "dust_water", "color": Color(0.35, 0.7, 1.0), "element": "Eau",
		"stats": {"max_hp": 0.007, "dr": 0.0015}},
	"air": {"name": "Gemme des vents", "dust": "dust_air", "color": Color(0.45, 0.95, 0.8), "element": "Air",
		"stats": {"crit": 0.002, "attack_speed": 0.004}},
	"fire": {"name": "Gemme de braise", "dust": "dust_fire", "color": Color(1.0, 0.45, 0.18), "element": "Feu",
		"stats": {"dmg": 0.008}},
	"cosmic": {"name": "Gemme astrale", "dust": "dust_cosmic", "color": Color(0.72, 0.45, 1.0), "element": "Cosmique",
		"stats": {"crit_dmg": 0.014, "mana": 1.5}},
}
## Tailler une petite gemme (poussière de l'élément + argent) ; fusionner trois petites en une grosse.
const GEM_CUT := {"dust": 40, "silver": 800}
const GEM_FUSE := {"count": 3, "silver": 2500}
## Chance qu'un seigneur de la tour lâche aussi une grosse gemme.
const GEM_BIG_DROP := 0.25
const GEM_ORDER := ["water", "air", "fire", "cosmic"]
const GEM_RANKS := [[1, "Brute"], [5, "Taillée"], [10, "Parfaite"], [15, "Légendaire"]]
const STAT_NAMES := {"max_hp": "Vie max", "dr": "Dégâts subis réduits", "crit": "Chance de critique",
	"attack_speed": "Vitesse d'attaque", "dmg": "Dégâts", "crit_dmg": "Dégâts critiques", "mana": "Mana max"}


static func gem_cost(level: int, big := false) -> Dictionary:
	var f := 2 if big else 1
	return {"dust": (8 + 6 * (level - 1)) * f, "silver": 150 * level * f}


static func gem_name(gem: Dictionary) -> String:
	var n: String = GEMS[gem["element"]]["name"]
	return ("Grande " + n.to_lower()) if gem.get("size", "small") == "big" else n


static func gem_icon(gem: Dictionary) -> String:
	return ("gem_big_" if gem.get("size", "small") == "big" else "gem_") + str(gem["element"])


static func gem_rank(level: int) -> String:
	var rank := ""
	for r in GEM_RANKS:
		if level >= int(r[0]):
			rank = r[1]
	return rank


## Valeur d'une statistique de gemme au niveau donné (« +12 % » ou « +8 »).
static func stat_text(stat: String, value: float) -> String:
	if stat == "mana":
		return "+%d %s" % [roundi(value), STAT_NAMES[stat]]
	return "+%s %% %s" % [String.num(value * 100.0, 1).trim_suffix(".0"), STAT_NAMES.get(stat, stat)]


## Poussière rendue quand on dissout une gemme : la moitié de ce qu'elle a coûté, plus 10.
static func gem_refund(level: int, big := false) -> int:
	var spent := 0
	for l in range(1, level):
		spent += int(gem_cost(l, big)["dust"])
	return (10 if not big else 60) + spent / 2


## Calendrier de l'Avent : une case par jour du 1er au 24 décembre.
## silver : pièces ; items : objets ; mount : monture.
const ADVENT := [
	{"silver": 100}, {"items": {"potion_health": 3}}, {"silver": 150}, {"items": {"berries": 10}},
	{"items": {"potion_mana": 3}}, {"silver": 250}, {"items": {"plank": 10}}, {"items": {"fish_stew": 3}},
	{"silver": 300}, {"items": {"potion_health": 5}}, {"items": {"block": 10}}, {"silver": 400, "title": "lutin"},
	{"items": {"cloth": 8}}, {"items": {"potion_mana": 5}}, {"silver": 500}, {"items": {"leather": 6}},
	{"silver": 600}, {"items": {"potion_health": 6, "potion_mana": 6}}, {"silver": 750}, {"items": {"plank_2": 8}},
	{"silver": 900}, {"items": {"fish_stew": 6}}, {"silver": 1200},
	{"mount": "renne", "skin": "pere_noel", "title": "esprit_noel", "silver": 2000},
]


static func mount_name(id: String) -> String:
	return MOUNTS[id]["name"] if MOUNTS.has(id) else id


static func advent_text(day: int) -> String:
	var reward: Dictionary = ADVENT[day - 1]
	var parts := []
	if reward.has("skin"):
		parts.append("Skin : " + SKINS[reward["skin"]]["name"])
	if reward.has("mount"):
		parts.append("Monture : " + mount_name(reward["mount"]))
	if reward.has("title"):
		parts.append("Titre : « %s »" % TITLES[reward["title"]]["name"])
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
