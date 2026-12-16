class_name ClassData
extends RefCounted
## Les six classes, d'après les notes de conception (Obsidian, « Classe de personnages ») :
## pour chaque classe une attaque au clic gauche, une au clic droit, six compétences (Q W E R T F)
## et trois passifs.
##
## Valeurs de référence :
## - « dégâts d'arme » et « puissance magique » = Player.get_damage() ;
## - « puissance de soin » = get_damage() x HEAL_POWER ;
## - boucliers : valeur des notes x (0,6 + 0,04 x niveau) (« ajustables selon la puissance »).
## Le jeu est en solo pour l'instant : les compétences d'allié (Égide, Lumière curative...) visent le joueur,
## et la Menace sert à attirer et garder les monstres sur soi.

const HEAL_POWER := 1.5
## Trois compétences jouables à la fois (Q W E), comme dans Albion : chaque emplacement propose
## deux compétences au choix. La 1re est connue d'emblée, la 2de se débloque au niveau ALT_UNLOCK.
const SKILL_KEYS := ["q", "w", "e"]
const ALL_SKILL_LABELS := ["Q", "W", "E", "Q", "W", "E"] ## emplacement de chacune des 6 compétences du kit
const UNLOCK_LEVELS := [1, 1, 1, 3, 5, 8] ## niveau requis pour chacune des 6 compétences du kit
const ALT_UNLOCK := [3, 5, 8]


## Les deux compétences au choix pour l'emplacement slot (0 = Q, 1 = W, 2 = E).
static func slot_options(hero: String, slot: int) -> Array:
	var skills: Array = kit(hero)["skills"]
	return [skills[slot], skills[slot + 3]]

## Attaque de base (clic gauche) : cadence, portée, puissance, projectile.
const BASIC := {
	"gardien": {"name": "Frappe du Rempart", "cooldown": 1.0, "range": 2.5, "power": 1.0, "projectile": "",
		"desc": "100 % des dégâts d'arme au corps à corps. Attire l'attention des monstres."},
	"berserker": {"name": "Coup Sauvage", "cooldown": 0.95, "range": 2.5, "power": 1.05, "projectile": "", "knockback": 5.0,
		"desc": "105 % des dégâts d'arme au corps à corps, frappe lourde."},
	"assassin": {"name": "Estoc Rapide", "cooldown": 0.7, "range": 2.5, "power": 0.95, "projectile": "",
		"desc": "95 % des dégâts d'arme, cadence très rapide."},
	"archer": {"name": "Tir Rapide", "cooldown": 0.85, "range": 14.0, "power": 1.0, "projectile": "arrow",
		"desc": "Flèche légère : 100 % des dégâts d'arme jusqu'à 14 m."},
	"mage": {"name": "Projectile Arcanique", "cooldown": 0.9, "range": 16.0, "power": 1.0, "projectile": "arcane",
		"desc": "Sphère arcanique : 100 % de la puissance magique jusqu'à 16 m."},
	"pretre": {"name": "Trait de Lumière", "cooldown": 0.95, "range": 15.0, "power": 0.95, "projectile": "holy",
		"desc": "Trait sacré : 95 % de la puissance magique jusqu'à 15 m."},
}

## Compétences. kind :
## strike (coup au corps à corps sur la cible), shot (projectile sur la cible), nova (zone autour de soi),
## zone (zone au sol à la souris, avec délai et impacts), charge (fonce vers la cible ou la souris),
## blink (téléportation vers la souris), backstep (bond en arrière), shadowstrike (derrière la cible),
## buff (effet sur soi), shield (bouclier), heal (soin), sanctuary (cercle de soin au sol),
## cleanse (purification + petit soin), mark (marque la cible), taunt (provocation), converge (attire et étourdit).
## fx : effets appliqués aux monstres touchés (voir Player.apply_hit).
const BASE_SKILLS := {
	# --- Gardien ---
	"g_rmb": {"name": "Coup de Bouclier", "kind": "strike", "mana": 10.0, "cooldown": 4.0, "range": 2.5, "power": 1.15,
		"fx": {"slow": [0.25, 2.0], "threat": 55}, "glyph": "shield", "color": Color(0.6, 0.78, 1.0),
		"desc": "115 % des dégâts d'arme et ralentit de 25 % pendant 2 s."},
	"g_convergence": {"name": "Convergence du Gardien", "kind": "converge", "mana": 25.0, "cooldown": 18.0, "radius": 6.0,
		"fx": {"stun": 2.5, "threat": 150}, "glyph": "nova", "color": Color(1.0, 0.85, 0.4),
		"desc": "Attire les ennemis à 6 m et les étourdit 2,5 s. Les boss n'y sont pas sensibles."},
	"g_bastion": {"name": "Bastion d'Acier", "kind": "buff", "mana": 30.0, "cooldown": 20.0, "duration": 6.0,
		"buff": {"id": "bastion", "dr": 0.4, "cc_immune": true}, "taunt_radius": 5.0, "glyph": "wall", "color": Color(0.95, 0.85, 0.45),
		"desc": "6 s : -40 % de dégâts subis, immunisé aux reculs et ralentissements."},
	"g_defi": {"name": "Cri de Défi", "kind": "taunt", "mana": 15.0, "cooldown": 12.0, "range": 10.0, "radius": 3.0, "duration": 4.0,
		"fx": {"threat": 250}, "glyph": "star", "color": Color(1.0, 0.55, 0.3),
		"desc": "Force la cible et les ennemis à 3 m autour d'elle à t'attaquer pendant 4 s."},
	"g_egide": {"name": "Égide Protectrice", "kind": "shield", "mana": 25.0, "cooldown": 16.0, "duration": 5.0, "amount": 150.0,
		"glyph": "shield", "color": Color(0.55, 0.85, 1.0),
		"desc": "Barrière de 150 points pendant 5 s (sur un allié en groupe, sur toi en solo)."},
	"g_charge": {"name": "Charge du Rempart", "kind": "charge", "mana": 20.0, "cooldown": 14.0, "range": 12.0, "radius": 2.5, "power": 0.6,
		"fx": {"slow": [0.35, 3.0], "threat": 120}, "glyph": "dash", "color": Color(1.0, 0.95, 0.7),
		"desc": "Fonce jusqu'à 12 m, dégâts légers et ralentit de 35 % pendant 3 s à l'arrivée."},
	"g_heurt": {"name": "Heurt Assourdissant", "kind": "strike", "mana": 15.0, "cooldown": 10.0, "range": 2.5, "power": 0.5,
		"fx": {"stun": 1.5, "threat": 110}, "glyph": "sword", "color": Color(0.9, 0.8, 1.0),
		"desc": "Coup de bouclier : interrompt et étourdit 1,5 s."},
	# --- Berserker ---
	"b_rmb": {"name": "Fendoir Brutal", "kind": "strike", "mana": 12.0, "cooldown": 4.0, "range": 2.5, "power": 1.45,
		"cleave": [2.5, 0.85], "glyph": "sword", "color": Color(1.0, 0.55, 0.3),
		"desc": "145 % des dégâts d'arme, et 85 % à un second ennemi devant toi."},
	"b_sanguinaire": {"name": "Frappe Sanguinaire", "kind": "strike", "mana": 20.0, "cooldown": 7.0, "range": 2.5, "power": 1.5,
		"fx": {"lifesteal": 0.2}, "glyph": "drop", "color": Color(0.95, 0.2, 0.2),
		"desc": "150 % des dégâts d'arme ; rends 20 % des dégâts infligés en vie."},
	"b_tourbillon": {"name": "Tourbillon de Fureur", "kind": "nova", "mana": 30.0, "cooldown": 10.0, "radius": 4.0, "power": 1.4,
		"fx": {"knockback": 6.0}, "glyph": "whirl", "color": Color(1.0, 0.45, 0.3),
		"desc": "140 % des dégâts d'arme à 4 m autour de toi, repousse un peu."},
	"b_rugissement": {"name": "Rugissement Bestial", "kind": "buff", "mana": 25.0, "cooldown": 16.0, "duration": 6.0,
		"buff": {"id": "roar", "dmg": 0.2}, "radius": 5.0, "fx": {"weaken": [0.15, 4.0], "fear": 1.0},
		"glyph": "fire", "color": Color(1.0, 0.35, 0.2),
		"desc": "+20 % de dégâts pendant 6 s ; les ennemis à 5 m font 15 % de dégâts en moins et reculent de peur."},
	"b_bond": {"name": "Bond Dévastateur", "kind": "charge", "leap": true, "mana": 22.0, "cooldown": 13.0, "range": 11.0, "radius": 3.0,
		"power": 1.25, "fx": {"slow": [0.3, 2.5]}, "glyph": "leap", "color": Color(1.0, 0.7, 0.3),
		"desc": "Bondit jusqu'à 11 m : 125 % des dégâts à 3 m et ralentit de 30 %."},
	"b_frenesie": {"name": "Frénésie Sanglante", "kind": "buff", "mana": 20.0, "cooldown": 18.0, "duration": 6.0,
		"buff": {"id": "frenzy", "attack_speed": 0.3, "move": 0.15, "taken": 0.1}, "glyph": "fire", "color": Color(0.9, 0.15, 0.25),
		"desc": "6 s : +30 % de vitesse d'attaque, +15 % de vitesse, mais +10 % de dégâts subis."},
	"b_couperet": {"name": "Couperet du Titan", "kind": "strike", "mana": 38.0, "cooldown": 20.0, "range": 2.5, "power": 2.3,
		"fx": {"armor_break": [0.2, 5.0]}, "glyph": "sword", "color": Color(1.0, 0.8, 0.4),
		"desc": "230 % des dégâts d'arme et brise la garde : armure -20 % pendant 5 s."},
	# --- Assassin ---
	"a_rmb": {"name": "Lame Sournoise", "kind": "strike", "mana": 10.0, "cooldown": 3.5, "range": 2.5, "power": 1.35, "back_power": 1.7,
		"glyph": "dagger", "color": Color(0.8, 0.45, 1.0),
		"desc": "135 % des dégâts d'arme, 170 % dans le dos."},
	"a_dos": {"name": "Frappe dans le Dos", "kind": "shadowstrike", "mana": 20.0, "cooldown": 8.0, "range": 10.0, "power": 1.55, "back_power": 1.95,
		"glyph": "dagger", "color": Color(0.65, 0.4, 1.0),
		"desc": "Se téléporte derrière la cible (10 m) : 195 % des dégâts d'arme dans le dos."},
	"a_poison": {"name": "Lame Empoisonnée", "kind": "strike", "mana": 18.0, "cooldown": 7.0, "range": 2.5, "power": 0.95,
		"fx": {"dot": ["poison", 0.25, 5.0, 2], "slow": [0.2, 5.0]}, "glyph": "drop", "color": Color(0.5, 1.0, 0.35),
		"desc": "95 % des dégâts, puis poison : 25 %/s pendant 5 s (2 charges), ralentit de 20 %."},
	"a_voile": {"name": "Voile d'Ombre", "kind": "buff", "mana": 25.0, "cooldown": 16.0, "duration": 4.0,
		"buff": {"id": "veil", "move": 0.3, "camouflage": true}, "glyph": "wings", "color": Color(0.5, 0.4, 0.8),
		"desc": "4 s camouflé : les monstres te perdent de vue, +30 % de vitesse."},
	"a_dagues": {"name": "Dagues Tourbillonnantes", "kind": "nova", "mana": 30.0, "cooldown": 11.0, "radius": 4.0, "power": 1.3,
		"fx": {"dot": ["bleed", 0.15, 3.0, 1]}, "glyph": "whirl", "color": Color(0.85, 0.3, 0.45),
		"desc": "130 % des dégâts d'arme à 4 m et saignement (15 %/s pendant 3 s)."},
	"a_eclair": {"name": "Pas de l'Éclair", "kind": "charge", "mana": 15.0, "cooldown": 9.0, "range": 9.0, "power": 0.0,
		"after": {"id": "swift", "attack_speed": 0.2, "duration": 3.0}, "glyph": "dash", "color": Color(0.75, 0.6, 1.0),
		"desc": "Ruée de 9 m (esquive pendant la ruée), puis +20 % de vitesse d'attaque pendant 3 s."},
	"a_grace": {"name": "Coup de Grâce", "kind": "strike", "mana": 40.0, "cooldown": 20.0, "range": 2.5, "power": 1.8,
		"execute": [0.3, 2.7], "glyph": "dagger", "color": Color(1.0, 0.3, 0.4),
		"desc": "180 % des dégâts d'arme, 270 % si la cible a moins de 30 % de vie."},
	# --- Archer ---
	"r_rmb": {"name": "Tir Puissant", "kind": "shot", "projectile": "arrow", "mana": 8.0, "cooldown": 3.0, "range": 14.0, "power": 1.45,
		"fx": {"slow": [0.15, 1.5]}, "glyph": "arrow", "color": Color(1.0, 0.85, 0.45),
		"desc": "Flèche lourde : 145 % des dégâts et ralentit de 15 %."},
	"r_perforant": {"name": "Tir Perforant", "kind": "shot", "projectile": "arrow", "mana": 18.0, "cooldown": 5.0, "range": 15.0, "power": 1.35,
		"fx": {"armor_break": [0.15, 5.0], "pierce": 0.85}, "glyph": "arrow", "color": Color(0.9, 0.95, 1.0),
		"desc": "135 % des dégâts, traverse (85 % à la 2e cible), armure -15 % pendant 5 s."},
	"r_pluie": {"name": "Pluie de Flèches", "kind": "zone", "mana": 35.0, "cooldown": 12.0, "range": 16.0, "radius": 4.5, "delay": 0.9,
		"ticks": 6, "tick_time": 0.5, "power": 0.32, "fx": {"slow": [0.25, 1.0]}, "glyph": "arrows", "color": Color(0.75, 1.0, 0.5),
		"desc": "Après 0,9 s, 6 volées sur 4,5 m (32 % chacune) qui ralentissent de 25 %."},
	"r_givre": {"name": "Flèche de Givre", "kind": "shot", "projectile": "frost", "mana": 22.0, "cooldown": 8.0, "range": 14.0, "power": 1.45,
		"fx": {"slow": [0.45, 3.0], "root_if_slowed": 1.5, "splash_slow": [2.0, 0.25, 2.0]}, "glyph": "snow", "color": Color(0.55, 0.9, 1.0),
		"desc": "145 % des dégâts, ralentit de 45 % ; une cible déjà ralentie est enracinée 1,5 s."},
	"r_lynx": {"name": "Bond du Lynx", "kind": "backstep", "mana": 15.0, "cooldown": 10.0, "range": 8.0, "radius": 2.5,
		"fx": {"knockback": 5.0}, "glyph": "back", "color": Color(0.6, 0.85, 1.0),
		"desc": "Bondit de 8 m en arrière et repousse les monstres collés à toi."},
	"r_marque": {"name": "Marque du Chasseur", "kind": "mark", "mana": 20.0, "cooldown": 14.0, "range": 16.0, "duration": 8.0, "amount": 0.12,
		"glyph": "star", "color": Color(1.0, 0.4, 0.3),
		"desc": "Marque la cible 8 s : +12 % de dégâts reçus, +15 % de vitesse vers elle."},
	"r_salve": {"name": "Salve du Crépuscule", "kind": "shot", "projectile": "arrow", "mana": 45.0, "cooldown": 22.0, "range": 15.0, "power": 2.2,
		"cast": 0.6, "execute": [0.35, 2.97], "execute_mark": true, "glyph": "arrows", "color": Color(1.0, 0.6, 0.3),
		"desc": "Visée 0,6 s : 220 % des dégâts, 297 % sous 35 % de vie ou sur une cible marquée."},
	# --- Mage ---
	"m_rmb": {"name": "Lance de Givre", "kind": "shot", "projectile": "frost", "mana": 10.0, "cooldown": 3.5, "range": 16.0, "power": 1.4,
		"fx": {"slow": [0.2, 2.0]}, "glyph": "snow", "color": Color(0.6, 0.9, 1.0),
		"desc": "Pic de glace : 140 % de la puissance magique, ralentit de 20 %."},
	"m_givre": {"name": "Éclair de Givre", "kind": "shot", "projectile": "frost", "mana": 20.0, "cooldown": 5.0, "range": 16.0, "power": 1.3,
		"fx": {"slow": [0.35, 3.0]}, "glyph": "snow", "color": Color(0.5, 0.85, 1.0),
		"desc": "130 % de la puissance magique et ralentit de 35 % pendant 3 s."},
	"m_feu": {"name": "Boule de Feu", "kind": "shot", "projectile": "fire", "mana": 35.0, "cooldown": 9.0, "range": 16.0, "power": 1.55,
		"fx": {"explode": [4.0, 1.15], "dot": ["burn", 0.2, 3.0, 1]}, "glyph": "fire", "color": Color(1.0, 0.5, 0.2),
		"desc": "155 % à la cible, 115 % à 4 m autour, et brûlure (20 %/s pendant 3 s)."},
	"m_nova": {"name": "Nova Arcanique", "kind": "nova", "mana": 28.0, "cooldown": 14.0, "radius": 4.5, "power": 1.1,
		"fx": {"knockback": 9.0, "root": 1.5}, "glyph": "nova", "color": Color(0.75, 0.5, 1.0),
		"desc": "110 % à 4,5 m autour de toi, repousse de 3 m et enracine 1,5 s."},
	"m_transfert": {"name": "Transfert Arcanique", "kind": "blink", "mana": 22.0, "cooldown": 12.0, "range": 10.0,
		"after": {"id": "ether", "move": 0.2, "duration": 2.0}, "glyph": "dash", "color": Color(0.7, 0.55, 1.0),
		"desc": "Téléportation de 10 m vers la souris, puis +20 % de vitesse pendant 2 s."},
	"m_bouclier": {"name": "Bouclier de Mana", "kind": "shield", "mana": 25.0, "cooldown": 18.0, "duration": 6.0, "amount": 160.0,
		"glyph": "shield", "color": Color(0.45, 0.6, 1.0),
		"desc": "Barrière qui absorbe 160 points de dégâts pendant 6 s."},
	"m_cataclysme": {"name": "Cataclysme Céleste", "kind": "zone", "mana": 48.0, "cooldown": 24.0, "range": 16.0, "radius": 5.0, "delay": 0.7,
		"ticks": 1, "tick_time": 0.0, "power": 2.1, "fx": {"stun": 1.5}, "glyph": "star", "color": Color(0.85, 0.6, 1.0),
		"desc": "Canalise 0,7 s puis frappe la zone (5 m) : 210 % et étourdit 1,5 s."},
	# --- Prêtre ---
	"p_rmb": {"name": "Éclat Sacré", "kind": "shot", "projectile": "holy", "mana": 10.0, "cooldown": 4.0, "range": 15.0, "power": 1.35,
		"self_heal_if_no_target": 0.75, "glyph": "sun", "color": Color(1.0, 0.9, 0.5),
		"desc": "135 % de dégâts sacrés à un ennemi, ou petit soin (75 %) sur toi sans cible."},
	"p_lumiere": {"name": "Lumière Curative", "kind": "heal", "mana": 22.0, "cooldown": 4.0, "power": 1.45,
		"glyph": "cross", "color": Color(1.0, 0.95, 0.6),
		"desc": "Soin de 145 % de la puissance de soin."},
	"p_aube": {"name": "Aube Radieuse", "kind": "heal", "mana": 36.0, "cooldown": 11.0, "power": 1.05, "radius": 4.5,
		"glyph": "sun", "color": Color(1.0, 0.85, 0.45),
		"desc": "Vague de lumière : soigne tout le groupe à 4,5 m (105 %)."},
	"p_benediction": {"name": "Bénédiction de Vigueur", "kind": "shield", "mana": 25.0, "cooldown": 14.0, "duration": 6.0, "amount": 140.0,
		"buff": {"id": "vigor", "dr": 0.1}, "glyph": "wings", "color": Color(1.0, 0.85, 0.4),
		"desc": "Bouclier de 140 points et -10 % de dégâts subis pendant 6 s."},
	"p_rayon": {"name": "Rayon Purificateur", "kind": "shot", "projectile": "holy", "mana": 20.0, "cooldown": 6.0, "range": 15.0, "power": 1.25,
		"after": {"id": "radiant", "heal": 0.1, "duration": 3.0}, "glyph": "sun", "color": Color(1.0, 0.95, 0.7),
		"desc": "125 % de dégâts sacrés ; ton prochain soin dans les 3 s est 10 % plus fort."},
	"p_dissipation": {"name": "Dissipation Sacrée", "kind": "cleanse", "mana": 18.0, "cooldown": 10.0, "power": 0.5,
		"glyph": "cross", "color": Color(0.85, 1.0, 0.85),
		"desc": "Retire un effet néfaste et rend un petit soin (50 %)."},
	"p_sanctuaire": {"name": "Sanctuaire de Lumière", "kind": "sanctuary", "mana": 42.0, "cooldown": 22.0, "range": 14.0, "radius": 4.5,
		"duration": 5.0, "power": 0.45, "dr": 0.15, "glyph": "wings", "color": Color(1.0, 0.95, 0.55),
		"desc": "Cercle de 4,5 m pendant 5 s : soigne 45 %/s et -15 % de dégâts subis à l'intérieur."},
}

## Kit de chaque classe : clic droit, puis les 6 compétences (Q W E R T F).
const KITS := {
	"gardien": {"rmb": "g_rmb", "skills": ["g_heurt", "g_bastion", "g_charge", "g_defi", "g_egide", "g_convergence"]},
	"berserker": {"rmb": "b_rmb", "skills": ["b_sanguinaire", "b_tourbillon", "b_bond", "b_rugissement", "b_frenesie", "b_couperet"]},
	"assassin": {"rmb": "a_rmb", "skills": ["a_dos", "a_poison", "a_eclair", "a_dagues", "a_voile", "a_grace"]},
	"archer": {"rmb": "r_rmb", "skills": ["r_perforant", "r_givre", "r_lynx", "r_pluie", "r_marque", "r_salve"]},
	"mage": {"rmb": "m_rmb", "skills": ["m_givre", "m_feu", "m_nova", "m_transfert", "m_bouclier", "m_cataclysme"]},
	"pretre": {"rmb": "p_rmb", "skills": ["p_lumiere", "p_rayon", "p_benediction", "p_aube", "p_dissipation", "p_sanctuaire"]},
}

## Passifs (toujours actifs). mods : bonus lus par Player (voir Player.passive()).
const PASSIVES := {
	"gardien": [
		{"name": "Cœur de Rempart", "desc": "+15 % de vie max et d'armure (-10 % de dégâts subis), +25 % de Menace.",
			"mods": {"max_hp": 0.15, "dr": 0.1}},
		{"name": "Repoussoir d'Acier", "desc": "Quand tu es frappé : riposte légère sur l'assaillant (toutes les 4 s).",
			"mods": {"riposte": [4.0, 0.5]}},
		{"name": "Serment du Protecteur", "desc": "Les alliés à 10 m génèrent 15 % de Menace en moins et subissent 5 % de dégâts en moins (en groupe).",
			"mods": {}},
	],
	"berserker": [
		{"name": "Chair Endurcie", "desc": "-5 % de dégâts subis, -18 % sous 40 % de vie.", "mods": {"dr": 0.05, "dr_low": [0.4, 0.18]}},
		{"name": "Rage Croissante", "desc": "Jusqu'à +18 % de dégâts selon la vie manquante.", "mods": {"rage": 0.18}},
		{"name": "Coups Brutaux", "desc": "+5 % de chances de critique, +20 % de dégâts critiques.", "mods": {"crit": 0.05, "crit_dmg": 0.2}},
	],
	"assassin": [
		{"name": "Instinct du Prédateur", "desc": "+12 % de dégâts sur les cibles sous 50 % de vie, +10 % de vitesse vers une cible empoisonnée ou qui saigne.",
			"mods": {"vs_low": [0.5, 0.12], "chase_dot": 0.1}},
		{"name": "Mains Agiles", "desc": "+10 % de vitesse d'attaque, -12 % de recharge des compétences.", "mods": {"attack_speed": 0.1, "cdr": 0.12}},
		{"name": "Sang-Froid", "desc": "+9 % de chances de critique, +15 % de dégâts critiques.", "mods": {"crit": 0.09, "crit_dmg": 0.15}},
	],
	"archer": [
		{"name": "Œil de Lynx", "desc": "+2 m de portée, +10 % de dégâts sur les cibles à plus de 8 m.", "mods": {"range": 2.0, "far": [8.0, 0.1]}},
		{"name": "Foulée Légère", "desc": "+8 % de vitesse, Bond du Lynx recharge 15 % plus vite, ralentissements subis -20 %.",
			"mods": {"move": 0.08, "skill_cdr": {"r_lynx": 0.15}}},
		{"name": "Précision Mortelle", "desc": "+8 % de chances de critique, +15 % de dégâts critiques.", "mods": {"crit": 0.08, "crit_dmg": 0.15}},
	],
	"mage": [
		{"name": "Maîtrise des Éléments", "desc": "+10 % de dégâts magiques, brûlures et ralentissements durent 1 s de plus.",
			"mods": {"dmg": 0.1, "dot_extend": 1.0}},
		{"name": "Flux d'Éther", "desc": "+15 % de régénération de mana, -10 % de recharge des sorts.", "mods": {"mana_regen": 0.15, "cdr": 0.1}},
		{"name": "Étincelle Critique", "desc": "+8 % de chances de critique, +18 % de dégâts critiques.", "mods": {"crit": 0.08, "crit_dmg": 0.18}},
	],
	"pretre": [
		{"name": "Grâce Soutenue", "desc": "+12 % aux soins, +10 % aux boucliers.", "mods": {"heal": 0.12, "shield": 0.1}},
		{"name": "Ferveur Intérieure", "desc": "+15 % de régénération de mana, -10 % de recharge des sorts.", "mods": {"mana_regen": 0.15, "cdr": 0.1}},
		{"name": "Résilience Pieuse", "desc": "-8 % de dégâts subis, ralentissements subis -25 %.", "mods": {"dr": 0.08}},
	],
}


## Toutes les compétences : celles des classes et celles des armes (Arsenal.SKILLS).
static var SKILLS := _all_skills()


static func _all_skills() -> Dictionary:
	var all := BASE_SKILLS.duplicate()
	all.merge(Arsenal.SKILLS)
	return all


static func kit(hero: String) -> Dictionary:
	return KITS.get(hero, KITS["gardien"])


static func basic(hero: String) -> Dictionary:
	return BASIC.get(hero, BASIC["gardien"])


## Somme des bonus des trois passifs de la classe pour une clé (nombre) ; les autres types sont renvoyés tels quels.
static func passive_mod(hero: String, key: String, default: Variant = 0.0) -> Variant:
	var total: Variant = null
	for p in PASSIVES.get(hero, []):
		if p["mods"].has(key):
			var v: Variant = p["mods"][key]
			if v is float or v is int:
				total = (0.0 if total == null else total) + float(v)
			else:
				total = v
	return default if total == null else total
