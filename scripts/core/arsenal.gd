class_name Arsenal
extends RefCounted
## Les armes de classe : six par héros (la première est celle de la quête de classe).
## Chaque arme a sa compétence (clic droit), son attaque de base (projectile et effets) et
## monte du niveau 1 au niveau 100 en combattant (Player.weapon_levels).
##
## Les modèles 3D viennent de tools/blender/build_character.py --weapons (assets/models/weapons/<id>.glb) ;
## la première arme de chaque classe garde le modèle du héros.

const MAX_LEVEL := 100
const HERO_ORDER := ["gardien", "berserker", "assassin", "archer", "mage", "pretre"]
const RANKS := [[1, "Commune", Color(0.82, 0.8, 0.76)], [25, "Éveillée", Color(0.45, 0.85, 0.5)],
	[50, "Héroïque", Color(0.4, 0.65, 1.0)], [75, "Légendaire", Color(0.75, 0.45, 1.0)], [100, "Mythique", Color(1.0, 0.62, 0.2)]]
const DAMAGE_PER_LEVEL := 0.012 ## +1,2 % de dégâts par niveau d'arme (x2,19 au niveau 100)
const RANK_CDR := 0.05 ## -5 % de recharge de la compétence d'arme par rang

## Éléments : couleur et nom affiché.
const ELEMENTS := {
	"steel": ["Acier", Color(0.78, 0.82, 0.9)], "holy": ["Lumière", Color(1.0, 0.86, 0.45)],
	"frost": ["Givre", Color(0.55, 0.85, 1.0)], "fire": ["Feu", Color(1.0, 0.5, 0.2)],
	"storm": ["Foudre", Color(0.55, 0.8, 1.0)], "shadow": ["Ombre", Color(0.65, 0.45, 1.0)],
	"blood": ["Sang", Color(0.9, 0.2, 0.25)], "earth": ["Terre", Color(0.75, 0.6, 0.35)],
	"poison": ["Venin", Color(0.5, 1.0, 0.35)], "wind": ["Vent", Color(0.6, 1.0, 0.85)],
	"cosmic": ["Astral", Color(0.8, 0.55, 1.0)], "nature": ["Nature", Color(0.45, 0.9, 0.4)],
	"water": ["Marées", Color(0.35, 0.75, 1.0)],
}

## Pour chaque classe, dans l'ordre d'obtention. Les champs manquants des armes de quête
## (déjà définies dans GameData.BASE_ITEMS) sont complétés ici.
const WEAPONS := {
	"gardien": [
		{"id": "lame_gardien", "element": "steel", "skill": "g_rmb"},
		{"id": "lame_aurore", "name": "Lame de l'Aurore", "element": "holy", "damage": 19.0, "max_health": 30.0, "skill": "w_aurore",
			"basic_fx": {"lifesteal": 0.04}, "desc": "Son acier garde la chaleur du premier soleil. Chaque coup rend un peu de vie."},
		{"id": "lame_givre", "name": "Épée du Givre Éternel", "element": "frost", "damage": 22.0, "max_health": 25.0, "skill": "w_rempart_glace",
			"basic_fx": {"slow": [0.12, 1.5]}, "desc": "Une lame de glace qui ne fond jamais. Ses coups ralentissent l'ennemi."},
		{"id": "lame_braise", "name": "Épée de Braise", "element": "fire", "damage": 26.0, "skill": "w_taille_ardente",
			"basic_fx": {"dot": ["burn", 0.1, 3.0, 1]}, "desc": "Forgée dans la gueule d'un volcan. Ses coups brûlent."},
		{"id": "lame_tempete", "name": "Lame de la Tempête", "element": "storm", "damage": 29.0, "speed": 0.3, "skill": "w_fracas",
			"basic_fx": {"knockback": 4.5}, "desc": "Des éclairs courent le long du fil. Elle repousse tout ce qu'elle touche."},
		{"id": "lame_serment", "name": "Lame du Serment Brisé", "element": "shadow", "damage": 33.0, "max_health": 40.0, "skill": "w_etreinte",
			"basic_fx": {"lifesteal": 0.06}, "desc": "L'épée d'un paladin déchu. Elle boit la vie de ceux qu'elle frappe."},
	],
	"berserker": [
		{"id": "hache_nord", "element": "steel", "skill": "b_rmb"},
		{"id": "hache_sang", "name": "Hache Sanguinaire", "element": "blood", "damage": 25.0, "skill": "w_saignee",
			"basic_fx": {"lifesteal": 0.05}, "desc": "Rouge jusqu'au manche. Plus elle frappe, plus elle a soif."},
		{"id": "hache_givre", "name": "Hache du Blizzard", "element": "frost", "damage": 28.0, "skill": "w_blizzard",
			"basic_fx": {"slow": [0.15, 1.5]}, "desc": "Son tranchant gèle l'air autour de lui."},
		{"id": "hache_volcan", "name": "Hache Volcanique", "element": "fire", "damage": 32.0, "skill": "w_eruption",
			"basic_fx": {"dot": ["burn", 0.12, 3.0, 1]}, "desc": "Une lame d'obsidienne fendue de lave."},
		{"id": "marteau_tonnerre", "name": "Marteau du Tonnerre", "element": "storm", "damage": 36.0, "skill": "w_onde_choc",
			"basic_fx": {"knockback": 6.0}, "desc": "Chaque coup gronde comme l'orage."},
		{"id": "hache_titan", "name": "Hache des Titans", "element": "earth", "damage": 41.0, "max_health": 50.0, "skill": "w_fendoir_tellurique",
			"basic_fx": {"armor_break": [0.08, 3.0]}, "desc": "Taillée dans la roche d'une montagne. Elle brise les armures."},
	],
	"assassin": [
		{"id": "dagues_ombre", "element": "shadow", "skill": "a_rmb"},
		{"id": "dagues_venin", "name": "Crocs de Vipère", "element": "poison", "damage": 15.0, "speed": 0.5, "skill": "w_morsure",
			"basic_fx": {"dot": ["poison", 0.06, 3.0, 3]}, "desc": "Deux crochets creux remplis de venin."},
		{"id": "dagues_givre", "name": "Éclats de Givre", "element": "frost", "damage": 17.0, "speed": 0.5, "skill": "w_lames_gelees",
			"basic_fx": {"slow": [0.12, 1.5]}, "desc": "Fines comme des stalactites, et aussi froides."},
		{"id": "dagues_braise", "name": "Crocs de Braise", "element": "fire", "damage": 19.0, "speed": 0.5, "skill": "w_danse_flammes",
			"basic_fx": {"dot": ["burn", 0.08, 3.0, 1]}, "desc": "Leurs lames rougeoient encore de la forge."},
		{"id": "dagues_vent", "name": "Lames du Zéphyr", "element": "wind", "damage": 20.0, "speed": 0.9, "skill": "w_pas_vent",
			"basic_fx": {}, "desc": "Si légères que le vent les porte. Elles rendent plus rapide."},
		{"id": "dagues_lune", "name": "Croissants de Lune", "element": "cosmic", "damage": 23.0, "speed": 0.5, "skill": "w_eclipse",
			"basic_fx": {"weaken": [0.06, 3.0]}, "desc": "Deux lames d'argent courbes, bénies par la lune."},
	],
	"archer": [
		{"id": "arc_chasseur", "element": "steel", "skill": "r_rmb"},
		{"id": "arc_braise", "name": "Arc de Braise", "element": "fire", "damage": 18.0, "speed": 0.3, "skill": "w_fleche_incendiaire",
			"projectile": "fire", "basic_fx": {"dot": ["burn", 0.08, 3.0, 1]}, "desc": "Ses flèches s'enflamment en quittant la corde."},
		{"id": "arc_givre", "name": "Arc de Givre", "element": "frost", "damage": 20.0, "speed": 0.3, "skill": "w_fleche_gelee",
			"projectile": "frost", "basic_fx": {"slow": [0.12, 1.5]}, "desc": "Ses flèches de glace ralentissent les proies."},
		{"id": "arc_vent", "name": "Arc des Vents", "element": "wind", "damage": 21.0, "speed": 0.7, "skill": "w_rafale",
			"projectile": "wind", "basic_fx": {"knockback": 3.0}, "desc": "Bois de frêne et corde de nuage. Il tire très vite."},
		{"id": "arc_tonnerre", "name": "Arc du Tonnerre", "element": "storm", "damage": 25.0, "speed": 0.3, "skill": "w_foudre_celeste",
			"projectile": "storm", "basic_fx": {}, "desc": "La corde crépite. Ses flèches appellent la foudre."},
		{"id": "arc_sylvestre", "name": "Arc Sylvestre", "element": "nature", "damage": 27.0, "speed": 0.4, "skill": "w_pluie_epines",
			"projectile": "nature", "basic_fx": {"dot": ["poison", 0.06, 3.0, 2]}, "desc": "Une branche vivante de l'arbre-mère, encore en fleurs."},
	],
	"mage": [
		{"id": "baton_givre", "element": "frost", "skill": "m_rmb"},
		{"id": "baton_feu", "name": "Bâton de Feu", "element": "fire", "damage": 20.0, "skill": "w_torrent_flammes",
			"projectile": "fire", "basic_fx": {"dot": ["burn", 0.1, 3.0, 1]}, "desc": "Un cœur de magma prisonnier de trois griffes de fer."},
		{"id": "baton_vent", "name": "Bâton du Vent", "element": "wind", "damage": 22.0, "speed": 0.4, "skill": "w_bourrasque",
			"projectile": "wind", "basic_fx": {"knockback": 3.0}, "desc": "Des plumes d'aigle des cimes tournent autour de son cristal."},
		{"id": "baton_foudre", "name": "Bâton de Foudre", "element": "storm", "damage": 25.0, "skill": "w_chaine_eclairs",
			"projectile": "storm", "basic_fx": {}, "desc": "Une fourche de métal où l'orage s'est endormi."},
		{"id": "baton_tellurique", "name": "Bâton Tellurique", "element": "earth", "damage": 28.0, "max_health": 30.0, "skill": "w_seisme",
			"projectile": "earth", "basic_fx": {"slow": [0.1, 1.5]}, "desc": "Une pierre de la montagne, couverte de mousse et d'ambre."},
		{"id": "baton_astral", "name": "Bâton Astral", "element": "cosmic", "damage": 32.0, "skill": "w_comete",
			"projectile": "cosmic", "basic_fx": {}, "desc": "Une étoile tombée, tenue par un anneau d'or."},
	],
	"pretre": [
		{"id": "baton_sacre", "element": "holy", "skill": "p_rmb"},
		{"id": "baton_aube", "name": "Sceptre de l'Aube", "element": "holy", "damage": 15.0, "max_health": 20.0, "skill": "w_eclat_aube",
			"projectile": "holy", "basic_fx": {"lifesteal": 0.05}, "desc": "Ses rayons dorés soignent celui qui le porte."},
		{"id": "baton_marees", "name": "Bâton des Marées", "element": "water", "damage": 17.0, "skill": "w_vague",
			"projectile": "water", "basic_fx": {"slow": [0.1, 1.5]}, "desc": "Une vague figée dans le corail des Abysses."},
		{"id": "baton_vie", "name": "Bâton de Vie", "element": "nature", "damage": 19.0, "max_health": 30.0, "skill": "w_bosquet",
			"projectile": "nature", "basic_fx": {}, "desc": "Une branche qui fleurit encore. La vie pousse autour de toi."},
		{"id": "baton_jugement", "name": "Marteau du Jugement", "element": "fire", "damage": 22.0, "skill": "w_jugement",
			"projectile": "fire", "basic_fx": {"dot": ["burn", 0.08, 3.0, 1]}, "desc": "La lumière peut aussi brûler."},
		{"id": "baton_etoile", "name": "Bâton Étoilé", "element": "cosmic", "damage": 25.0, "max_health": 40.0, "skill": "w_benediction_stellaire",
			"projectile": "cosmic", "basic_fx": {}, "desc": "Une couronne d'étoiles qui protège son porteur."},
	],
}

## Ce qu'il faut pour forger la k-ième arme (k = 1 à 5) et le niveau demandé.
const LEVEL_REQ := [1, 6, 10, 14, 18, 22]
const FORGE := [
	{},
	{"block_2": 6, "plank_2": 4, "wolf_fang": 5},
	{"block_3": 6, "leather_3": 4, "bear_claw": 3},
	{"block_4": 6, "cloth_4": 4, "frost_core": 2},
	{"block_5": 6, "plank_5": 4, "frost_core": 4, "dust_fire": 40},
	{"block_6": 6, "cloth_6": 4, "frost_core": 6, "dust_cosmic": 60},
]

## Compétences d'arme (clic droit), mêmes champs que ClassData.SKILLS.
const SKILLS := {
	# --- Gardien ---
	"w_aurore": {"name": "Jugement de l'Aurore", "kind": "strike", "mana": 14.0, "cooldown": 6.0, "range": 2.5, "power": 1.6,
		"fx": {"stun": 1.0, "threat": 80, "lifesteal": 0.2}, "glyph": "sun", "color": Color(1.0, 0.86, 0.45),
		"desc": "160 % des dégâts d'arme, étourdit 1 s et rend 20 % des dégâts en vie."},
	"w_rempart_glace": {"name": "Rempart Glacé", "kind": "nova", "mana": 20.0, "cooldown": 9.0, "radius": 3.5, "power": 0.9,
		"fx": {"root": 1.5, "threat": 90}, "glyph": "snow", "color": Color(0.55, 0.85, 1.0),
		"desc": "Onde de givre à 3,5 m : 90 % et immobilise 1,5 s."},
	"w_taille_ardente": {"name": "Taille Ardente", "kind": "strike", "mana": 16.0, "cooldown": 6.0, "range": 2.5, "power": 1.7,
		"cleave": [2.5, 0.8], "fx": {"dot": ["burn", 0.25, 4.0, 1], "threat": 70}, "glyph": "fire", "color": Color(1.0, 0.5, 0.2),
		"desc": "170 % des dégâts d'arme, 80 % à un second ennemi, et brûle 4 s."},
	"w_fracas": {"name": "Fracas du Tonnerre", "kind": "nova", "mana": 24.0, "cooldown": 10.0, "radius": 4.0, "power": 1.25,
		"fx": {"stun": 1.2, "knockback": 5.0, "threat": 110}, "glyph": "bolt", "color": Color(0.55, 0.8, 1.0),
		"desc": "La foudre frappe autour de toi (4 m) : 125 %, repousse et étourdit 1,2 s."},
	"w_etreinte": {"name": "Étreinte du Néant", "kind": "strike", "mana": 22.0, "cooldown": 8.0, "range": 2.5, "power": 1.9,
		"fx": {"lifesteal": 0.3, "weaken": [0.15, 4.0], "threat": 120}, "glyph": "moon", "color": Color(0.65, 0.45, 1.0),
		"desc": "190 % des dégâts d'arme, rend 30 % en vie et affaiblit la cible de 15 % pendant 4 s."},
	# --- Berserker ---
	"w_saignee": {"name": "Saignée", "kind": "strike", "mana": 14.0, "cooldown": 6.0, "range": 2.5, "power": 1.5,
		"fx": {"dot": ["bleed", 0.3, 4.0, 2], "lifesteal": 0.15}, "glyph": "drop", "color": Color(0.9, 0.2, 0.25),
		"desc": "150 % des dégâts d'arme, saignement de 4 s et 15 % des dégâts rendus en vie."},
	"w_blizzard": {"name": "Tempête de Givre", "kind": "nova", "mana": 24.0, "cooldown": 9.0, "radius": 4.0, "power": 1.2,
		"fx": {"slow": [0.4, 3.0]}, "glyph": "snow", "color": Color(0.55, 0.85, 1.0),
		"desc": "Tourbillon de glace à 4 m : 120 % et ralentit de 40 % pendant 3 s."},
	"w_eruption": {"name": "Éruption", "kind": "strike", "mana": 20.0, "cooldown": 8.0, "range": 2.5, "power": 1.7,
		"fx": {"explode": [3.5, 0.9], "dot": ["burn", 0.2, 3.0, 1]}, "glyph": "fire", "color": Color(1.0, 0.45, 0.15),
		"desc": "170 % des dégâts d'arme ; le sol explose autour de la cible (90 % à 3,5 m) et brûle."},
	"w_onde_choc": {"name": "Onde de Choc", "kind": "nova", "mana": 26.0, "cooldown": 10.0, "radius": 4.5, "power": 1.4,
		"fx": {"stun": 1.0, "knockback": 8.0}, "glyph": "bolt", "color": Color(0.6, 0.8, 1.0),
		"desc": "Frappe le sol : 140 % à 4,5 m, repousse loin et étourdit 1 s."},
	"w_fendoir_tellurique": {"name": "Fendoir Tellurique", "kind": "strike", "mana": 26.0, "cooldown": 9.0, "range": 2.5, "power": 2.1,
		"fx": {"armor_break": [0.25, 5.0], "stun": 0.6}, "glyph": "rock", "color": Color(0.8, 0.62, 0.35),
		"desc": "210 % des dégâts d'arme ; brise 25 % de l'armure pendant 5 s."},
	# --- Assassin ---
	"w_morsure": {"name": "Morsure Venimeuse", "kind": "strike", "mana": 12.0, "cooldown": 5.0, "range": 2.5, "power": 1.2,
		"fx": {"dot": ["poison", 0.35, 5.0, 3], "slow": [0.2, 3.0]}, "glyph": "drop", "color": Color(0.5, 1.0, 0.35),
		"desc": "120 % des dégâts d'arme et un poison puissant de 5 s."},
	"w_lames_gelees": {"name": "Lames Gelées", "kind": "shadowstrike", "mana": 16.0, "cooldown": 7.0, "range": 9.0, "power": 1.5, "back_power": 1.8,
		"fx": {"slow": [0.35, 3.0]}, "glyph": "snow", "color": Color(0.55, 0.85, 1.0),
		"desc": "Apparais derrière la cible : 150 % (180 % de dos) et ralentit de 35 %."},
	"w_danse_flammes": {"name": "Danse des Flammes", "kind": "nova", "mana": 22.0, "cooldown": 9.0, "radius": 3.5, "power": 1.3,
		"fx": {"dot": ["burn", 0.25, 4.0, 1]}, "glyph": "fire", "color": Color(1.0, 0.5, 0.2),
		"desc": "Tournoie dans les flammes : 130 % à 3,5 m et brûle 4 s."},
	"w_pas_vent": {"name": "Pas du Zéphyr", "kind": "charge", "mana": 14.0, "cooldown": 7.0, "range": 9.0, "radius": 2.5, "power": 1.1,
		"fx": {"knockback": 4.0}, "glyph": "wind", "color": Color(0.6, 1.0, 0.85),
		"desc": "Fonce jusqu'à 9 m porté par le vent : 110 % autour de toi à l'arrivée."},
	"w_eclipse": {"name": "Éclipse", "kind": "strike", "mana": 24.0, "cooldown": 9.0, "range": 2.5, "power": 2.2, "back_power": 2.8,
		"fx": {"weaken": [0.2, 4.0]}, "glyph": "moon", "color": Color(0.8, 0.55, 1.0),
		"desc": "220 % des dégâts d'arme (280 % de dos) et affaiblit la cible de 20 %."},
	# --- Archer ---
	"w_fleche_incendiaire": {"name": "Flèche Incendiaire", "kind": "shot", "projectile": "fire", "mana": 14.0, "cooldown": 6.0, "range": 15.0,
		"power": 1.5, "fx": {"explode": [3.0, 0.8], "dot": ["burn", 0.2, 3.0, 1]}, "glyph": "fire", "color": Color(1.0, 0.5, 0.2),
		"desc": "150 % ; la flèche explose (80 % à 3 m) et brûle."},
	"w_fleche_gelee": {"name": "Flèche Gelée", "kind": "shot", "projectile": "frost", "mana": 14.0, "cooldown": 6.0, "range": 15.0,
		"power": 1.5, "fx": {"slow": [0.45, 3.0], "root_if_slowed": 1.2}, "glyph": "snow", "color": Color(0.55, 0.85, 1.0),
		"desc": "150 % et ralentit de 45 % ; une cible déjà ralentie est immobilisée 1,2 s."},
	"w_rafale": {"name": "Rafale", "kind": "shot", "projectile": "wind", "mana": 12.0, "cooldown": 5.0, "range": 15.0,
		"power": 1.35, "fx": {"knockback": 7.0, "pierce": 0.8}, "glyph": "wind", "color": Color(0.6, 1.0, 0.85),
		"desc": "135 % ; la flèche traverse (80 %) et repousse fort."},
	"w_foudre_celeste": {"name": "Foudre Céleste", "kind": "zone", "mana": 24.0, "cooldown": 9.0, "range": 16.0, "radius": 3.5, "delay": 0.5,
		"ticks": 1, "tick_time": 0.0, "power": 1.9, "fx": {"stun": 1.2}, "glyph": "bolt", "color": Color(0.55, 0.8, 1.0),
		"desc": "La foudre tombe sur la zone visée (3,5 m) : 190 % et étourdit 1,2 s."},
	"w_pluie_epines": {"name": "Pluie d'Épines", "kind": "zone", "mana": 26.0, "cooldown": 10.0, "range": 16.0, "radius": 4.5, "delay": 0.7,
		"ticks": 5, "tick_time": 0.5, "power": 0.35, "fx": {"dot": ["poison", 0.1, 3.0, 3]}, "glyph": "leaf", "color": Color(0.45, 0.9, 0.4),
		"desc": "Une pluie d'épines (4,5 m) : 5 x 35 % et empoisonne."},
	# --- Mage ---
	"w_torrent_flammes": {"name": "Torrent de Flammes", "kind": "shot", "projectile": "fire", "mana": 14.0, "cooldown": 5.0, "range": 16.0,
		"power": 1.5, "fx": {"explode": [3.5, 0.8], "dot": ["burn", 0.2, 3.0, 1]}, "glyph": "fire", "color": Color(1.0, 0.5, 0.2),
		"desc": "Boule de feu : 150 %, explose (80 % à 3,5 m) et brûle."},
	"w_bourrasque": {"name": "Bourrasque", "kind": "nova", "mana": 20.0, "cooldown": 8.0, "radius": 5.0, "power": 1.0,
		"fx": {"knockback": 10.0, "slow": [0.3, 2.0]}, "glyph": "wind", "color": Color(0.6, 1.0, 0.85),
		"desc": "Souffle tout autour de toi (5 m) : 100 %, repousse très loin et ralentit."},
	"w_chaine_eclairs": {"name": "Chaîne d'Éclairs", "kind": "zone", "mana": 22.0, "cooldown": 7.0, "range": 16.0, "radius": 3.5, "delay": 0.35,
		"ticks": 3, "tick_time": 0.3, "power": 0.7, "fx": {"stun": 0.5}, "glyph": "bolt", "color": Color(0.55, 0.8, 1.0),
		"desc": "Trois éclairs sur la zone (3,5 m) : 3 x 70 % et de courts étourdissements."},
	"w_seisme": {"name": "Séisme", "kind": "zone", "mana": 26.0, "cooldown": 10.0, "range": 14.0, "radius": 4.5, "delay": 0.8,
		"ticks": 1, "tick_time": 0.0, "power": 1.8, "fx": {"root": 2.0}, "glyph": "rock", "color": Color(0.8, 0.62, 0.35),
		"desc": "La terre se soulève (4,5 m) : 180 % et immobilise 2 s."},
	"w_comete": {"name": "Comète", "kind": "shot", "projectile": "cosmic", "mana": 22.0, "cooldown": 7.0, "range": 16.0,
		"power": 2.0, "fx": {"explode": [4.0, 1.0]}, "glyph": "star", "color": Color(0.8, 0.55, 1.0),
		"desc": "Une étoile s'abat sur la cible : 200 % et explose (100 % à 4 m)."},
	# --- Prêtre ---
	"w_eclat_aube": {"name": "Éclat de l'Aube", "kind": "heal", "mana": 16.0, "cooldown": 6.0, "power": 1.6,
		"glyph": "sun", "color": Color(1.0, 0.86, 0.45), "desc": "Soin de 160 % de la puissance de soin."},
	"w_vague": {"name": "Vague Apaisante", "kind": "heal", "mana": 24.0, "cooldown": 9.0, "power": 1.15, "radius": 4.5,
		"glyph": "wave", "color": Color(0.35, 0.75, 1.0), "desc": "Une vague soigne tout le groupe à 4,5 m (115 %)."},
	"w_bosquet": {"name": "Bosquet Sacré", "kind": "sanctuary", "mana": 30.0, "cooldown": 16.0, "range": 12.0, "radius": 4.0,
		"duration": 5.0, "power": 0.4, "dr": 0.1, "glyph": "leaf", "color": Color(0.45, 0.9, 0.4),
		"desc": "Un bosquet pousse (4 m, 5 s) : soigne 40 %/s et -10 % de dégâts subis."},
	"w_jugement": {"name": "Jugement", "kind": "zone", "mana": 22.0, "cooldown": 8.0, "range": 15.0, "radius": 3.5, "delay": 0.6,
		"ticks": 1, "tick_time": 0.0, "power": 1.9, "fx": {"stun": 1.0}, "glyph": "sun", "color": Color(1.0, 0.6, 0.25),
		"desc": "Un marteau de lumière s'abat (3,5 m) : 190 % et étourdit 1 s."},
	"w_benediction_stellaire": {"name": "Bénédiction Stellaire", "kind": "shield", "mana": 25.0, "cooldown": 14.0, "duration": 6.0, "amount": 200.0,
		"glyph": "star", "color": Color(0.8, 0.55, 1.0), "desc": "Bouclier d'étoiles de 200 points pendant 6 s."},
}


static func list(hero: String) -> Array:
	return WEAPONS.get(hero, [])


static func entry(id: String) -> Dictionary:
	for hero in WEAPONS:
		for w in WEAPONS[hero]:
			if w["id"] == id:
				return w
	return {}


static func is_class_weapon(id: String) -> bool:
	return not entry(id).is_empty()


static func index_of(id: String) -> int:
	for hero in WEAPONS:
		var l: Array = WEAPONS[hero]
		for i in l.size():
			if l[i]["id"] == id:
				return i
	return -1


static func element_name(id: String) -> String:
	return ELEMENTS.get(entry(id).get("element", "steel"), ["", Color.WHITE])[0]


static func color(id: String) -> Color:
	return ELEMENTS.get(entry(id).get("element", "steel"), ["", Color.WHITE])[1]


## Points d'expérience pour passer du niveau lvl au suivant.
static func xp_to_next(lvl: int) -> int:
	return 30 + 8 * lvl + int(0.5 * lvl * lvl)


static func rank(lvl: int) -> int:
	var r := 0
	for i in RANKS.size():
		if lvl >= int(RANKS[i][0]):
			r = i
	return r


static func rank_name(lvl: int) -> String:
	return RANKS[rank(lvl)][1]


static func rank_color(lvl: int) -> Color:
	return RANKS[rank(lvl)][2]


static func damage_mult(lvl: int) -> float:
	return 1.0 + DAMAGE_PER_LEVEL * (clampi(lvl, 1, MAX_LEVEL) - 1)


## Objets ajoutés à GameData.ITEMS (les armes de quête existent déjà : on complète leurs champs).
static func items(base: Dictionary) -> Dictionary:
	var out := {}
	for hero in WEAPONS:
		var l: Array = WEAPONS[hero]
		for i in l.size():
			var w: Dictionary = l[i]
			var item: Dictionary = base.get(w["id"], {}).duplicate(true)
			if item.is_empty():
				item = {"name": w["name"], "tier": mini(3 + i, 6), "type": "Arme de classe", "slot": "weapon", "class": hero,
					"damage": w["damage"], "desc": w["desc"]}
				for stat in ["max_health", "speed"]:
					if w.has(stat):
						item[stat] = w[stat]
			item["element"] = w["element"]
			item["weapon_skill"] = w["skill"]
			item["level_req"] = LEVEL_REQ[i]
			if w.has("projectile"):
				item["projectile"] = w["projectile"]
			item["basic_fx"] = w.get("basic_fx", {})
			out[w["id"]] = item
	return out


static func recipes() -> Array:
	var out: Array = []
	for hero in WEAPONS:
		var l: Array = WEAPONS[hero]
		for i in range(1, l.size()):
			out.append({"id": l[i]["id"], "station": "forge", "category": "Arme de héros", "class": hero, "level": LEVEL_REQ[i],
				"inputs": FORGE[i], "output": l[i]["id"], "amount": 1, "time": 4.0})
	return out
