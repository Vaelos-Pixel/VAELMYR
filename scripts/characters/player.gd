class_name Player
extends CharacterBody3D
## Le personnage du joueur.
##
## Important pour le multijoueur plus tard : ce script ne lit jamais la souris
## ni le clavier. Il reçoit des "commandes" (move_to, interact, roll, use_ability,
## craft, equip, deposit...) envoyées par le PlayerController ou l'interface. En réseau,
## ces mêmes commandes seront envoyées au serveur, qui les validera.
##
## Physique : accélération et freinage progressifs, gravité, petit recul quand on
## est touché, roulade (invulnérable pendant la roulade).
## Combat : attaques de base enchaînées, coups critiques, 3 compétences par arme (Q W E).
## Progression : niveaux et expérience (monstres, récolte, artisanat, quêtes).

signal message(text: String)
signal gather_progress(ratio: float) ## -1 = rien en cours
signal equipment_changed
signal station_opened(kind: String)
signal bank_opened
signal mana_changed(current: float, maximum: float)
signal craft_progress(ratio: float) ## -1 = rien en cours
signal quests_changed
signal quest_finished(quest_id: String)
signal npc_dialog(npc: Node, quest_id: String, mode: String) ## mode : "offer" ou "turn_in"
signal xp_changed(xp: int, needed: int, level: int)
signal level_up(level: int)
signal zone_changed(zone: Dictionary)
signal buffs_changed
signal profession_changed(id: String)
signal skills_changed
signal skill_used(key: String)
signal hit_landed(damage: float, crit: bool) ## pour le compteur de combo
signal took_hit(amount: float)
signal killed_mob(mob: Node)
signal silver_changed(amount: int)
signal stable_opened
signal auction_opened
signal auction_changed
signal loot_received(loot: Dictionary)
signal weapon_progress(id: String) ## expérience ou niveau d'une arme de classe
signal downed(seconds: float) ## à terre : se relève tout seul après DOWN_TIME
signal revived
signal jeweler_opened ## Séraphine, la joaillière (atelier des gemmes)
signal portal_used(portal: Node)
signal mounts_changed
signal gems_changed
signal collection_changed
signal island_npc(npc: Node) ## la passeuse (ville) ou l'intendante (île)
signal gold_changed(amount: int)
signal premium_changed
signal island_changed
signal load_changed ## le poids porté ou la charge maximale a changé ## skins ou titres gagnés / changés
signal advent_changed

const BASE_DAMAGE := 5.0
const BASE_MAX_HEALTH := 100.0
const RESPAWN_DELAY := 3.0
const DOWN_TIME := 5.0 ## à terre, la vie remonte puis on se relève sur place
const IMMUNE_MAX := 15.0 ## immunité après la relève (s'arrête dès qu'on attaque)
const REGEN_DELAY := 5.0 ## hors combat depuis 5 s : la vie remonte
const CRAFT_RANGE_BONUS := 1.2
const BASE_MAX_MANA := 100.0
const MANA_REGEN := 4.5 ## par seconde
const BASE_SPEED := 5.6
const POTION_COOLDOWN := 4.0
const CRIT_CHANCE := 0.1
const CRIT_MULTIPLIER := 1.75
const BANK_RANGE := 4.5

const ACCELERATION := 70.0
const DECELERATION := 60.0
const TURN_SPEED := 18.0
const GRAVITY := 22.0
const ROLL_SPEED := 12.5
const ROLL_TIME := 0.45
const ROLL_COOLDOWN := 0.8
const COMBO_WINDOW := 1.6 ## secondes pour enchaîner le coup suivant
const SKILL_KEYS := ClassData.SKILL_KEYS

@export var move_speed := BASE_SPEED

var equipment := {"head": "", "weapon": "", "armor": "", "offhand": "", "feet": "", "mount": ""}
var mana := BASE_MAX_MANA
var max_mana := BASE_MAX_MANA
var level := 1
var xp := 0
var potion_cooldown := 0.0
var spawn_position := Vector3.ZERO
var skill_cooldowns := {} ## id de compétence -> secondes restantes
var roll_cooldown := 0.0
## Quêtes : id -> {"step": index, "progress": n, "state": "active" | "ready" | "done"}
var quests := {}
## Effets actifs : "guard", "rage", "poison", "blessing" -> {"time": s, "amount": x}
var buffs := {}
var shield := 0.0 ## bouclier (absorbe les dégâts)
var shield_max := 1.0
var shield_time := 0.0
var marked: Mob = null ## cible de la Marque du chasseur
var _riposte_cd := 0.0
var _sanctuary := {}
var _hold := 0.0 ## immobile pendant une incantation
var current_zone: Dictionary = {}

var _crafting: Dictionary = {} ## {"recipe": id, "left": n, "elapsed": s}
var _move_target: Variant = null
var _target: Node3D = null
var _gather_elapsed := 0.0
var _is_gathering := false
var _gather_family := "" ## ressource en cours de récolte (anim et outil)
var skill_choice: Array[int] = [0, 0, 0] ## compétence équipée par emplacement Q W E
var professions := {} ## métier -> {level, xp}
var tool_visuals := {} ## hatchet / pickaxe / sickle / knife / rod -> maillage dans la main
var _gather_checked: Node = null
var _attack_timer := 0.0
var _attack_anim_time := 0.0
var _pending_hit := {} ## {"target": Mob, "time": s, "damage": x, "power": bool, "effects": {}}
var _combo := 0
var _since_last_hit := 99.0
var _since_hurt := 99.0
var _dead := false
var _work_anim_time := 0.0
var _roll_time := 0.0
var _roll_dir := Vector3.ZERO
var _dash: Dictionary = {} ## bond en cours (charge, saut...)
var _invisible := 0.0
var _push := Vector3.ZERO ## recul reçu
var _skeleton: Skeleton3D
var _turn_rate := 0.0 ## vitesse de rotation (rad/s), pour pencher dans les virages
var _step_timer := 0.0 ## petites bouffées de neige sous les pas
var _zone_timer := 0.0
var _regen_tick := 0.0
# Chemin calculé sur la carte de navigation (contourne murs, maisons, arbres)
var _path := PackedVector3Array()
var _path_index := 0
var _path_goal := Vector3.INF
var _repath_timer := 0.0

@onready var health: Health = $Health
@onready var inventory: Inventory = $Inventory
var auction := {} ## hôtel des ventes (voir Auction)
@onready var model: Node3D = $Model
var bank: Inventory
## Le héros (assets/models/characters/<id>.glb) est chargé dans Model au démarrage.
var hero: Node3D
var silver := 0 ## pièces d'argent
var mounts: Array = [] ## montures possédées
var mount_id := "" ## monture choisie
var mounted: Mount = null ## monture sur laquelle on est assis
var advent_opened: Array = [] ## cases du calendrier de l'Avent déjà ouvertes (1 à 24)
var gold := 0 ## pièces d'or (monnaie premium)
var bank_chests := 1 ## coffres de banque achetés (1 à 6)
var premium_until := 0 ## fin du VIP (secondes Unix, 0 = jamais eu)
var vip_points := 0 ## points VIP : 1 par pièce d'or dépensée (le niveau VIP reste acquis)
var island_level := 0 ## 0 = pas encore d'île, puis 1 à 6
var garden_day := "" ## dernière récolte du potager (AAAA-MM-JJ)
## Parcelles de l'île : {"b": "" | "house" | "farm", "chests", "beds", "workers": [{"trade", "day"}], "crop", "planted"}
var island_plots: Array = []
var island_store: Inventory ## stockage de l'île : les petits coffres des maisons
## Gemmes : [{"uid": 1, "element": "water", "size": "small" | "big", "level": 1}, ...]
## gem_sockets : élément -> [grosse, petite ×4] (uid de la gemme, -1 = vide).
var gems: Array = []
var gem_sockets: Dictionary = empty_gem_sockets()
var _gem_uid := 0
var tower_cleared: Array = [] ## étages de la Tour de l'Ombre déjà vaincus
var god_mode := false ## panneau admin : invincible
var skins: Dictionary = {} ## skin -> date d'obtention {year, month, day}
var active_skin := "" ## "" = tenue de base
var titles: Dictionary = {} ## titre -> date d'obtention
var bought_packs: Array = [] ## packs de la boutique déjà achetés
var active_title := ""
var _nameplate: Label3D
const NAMEPLATE_Y := 2.8 ## au-dessus du chapeau ; plus haut encore en selle
var in_dungeon := "" ## identifiant du donjon en cours ("" = monde ouvert)
var weapon_visuals: Array[Node3D] = []
var weapon_levels := {} ## arme de classe -> {"level": 1..100, "xp": n}
var _weapon_default := {} ## modèle d'origine des armes du héros : nom du nœud -> [mesh, skin]
var _weapon_scenes := {}
var _down_time := 0.0
var _down_total := DOWN_TIME
var _immune := 0.0
var _getup_time := 0.0
var _regen_shown := 0.0
var _immune_bubble: MeshInstance3D
var anim: AnimationPlayer
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("players")
	spawn_position = global_position
	floor_snap_length = 0.4
	bank = Inventory.new()
	island_store = Inventory.new()
	bank.name = "Bank"
	add_child(bank)
	health.died.connect(_on_died)
	inventory.changed.connect(_update_quests)
	_load_hero(GameData.selected_hero)
	if anim:
		for anim_name in ["idle", "run", "work"]:
			if anim.has_animation(anim_name):
				anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	_refresh_equipment()
	_nameplate = Label3D.new()
	_nameplate.name = "Nameplate"
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.no_depth_test = true
	_nameplate.font_size = 34  # comme les noms des habitants
	_nameplate.pixel_size = 0.006
	_nameplate.outline_size = 10
	_nameplate.position.y = NAMEPLATE_Y
	add_child(_nameplate)
	if titles.is_empty():
		give_title("aventurier", {}, false)
	inventory.changed.connect(func(): load_changed.emit())
	_update_nameplate()


# --- Commandes (appelées par le PlayerController, plus tard par le réseau) ---

func move_to(point: Vector3) -> void:
	if _dead or is_dashing():
		return
	_clear_target()
	cancel_craft()
	if _pending_hit.is_empty():
		_attack_anim_time = 0.0  # on peut annuler la fin d'une animation de coup en bougeant
	_move_target = Vector3(point.x, global_position.y, point.z)


func interact(node: Node3D) -> void:
	if _dead or node == null:
		return
	if node != _target:
		_clear_target()
	_move_target = null
	_target = node


func get_target() -> Node3D:
	return _target if is_instance_valid(_target) else null


## Roulade dans une direction (vers la souris). Invulnérable pendant la roulade.
func roll(direction: Vector3) -> void:
	if _dead or is_rolling() or is_dashing() or roll_cooldown > 0.0:
		return
	dismount()
	direction.y = 0.0
	if direction.length() < 0.1:
		direction = -model.global_basis.z
	_roll_dir = direction.normalized()
	CombatFx.dust(self, global_position, 9, 1.4)
	_roll_time = ROLL_TIME
	roll_cooldown = ROLL_COOLDOWN + ROLL_TIME
	_pending_hit = {}
	_attack_anim_time = 0.0
	_stop_gathering()
	cancel_craft()
	model.rotation.y = atan2(-_roll_dir.x, -_roll_dir.z)
	if anim and anim.has_animation("roll"):
		anim.play("roll", 0.05)
		anim.speed_scale = anim.get_animation("roll").length / ROLL_TIME
	_snow_puff(0.6)


## Compétences de la classe : 6 au total, mais 3 jouables à la fois (Q W E) + le clic droit.
## skill_choice[i] = 0 ou 1 : laquelle des deux compétences de l'emplacement est équipée.
func skill_set() -> Array:
	return ClassData.kit(GameData.selected_hero)["skills"]


func skill_for_key(key: String) -> String:
	if key == "rmb":
		var w: String = equipment.get("weapon", "")
		if w != "" and GameData.ITEMS.get(w, {}).has("weapon_skill"):
			return GameData.ITEMS[w]["weapon_skill"]
		return ClassData.kit(GameData.selected_hero)["rmb"]
	var index := SKILL_KEYS.find(key)
	if index < 0:
		return ""
	return ClassData.slot_options(GameData.selected_hero, index)[skill_choice[index]]


func skill_unlock_level(key: String) -> int:
	var index := SKILL_KEYS.find(key)
	if index < 0 or skill_choice[index] == 0:
		return 1
	return ClassData.ALT_UNLOCK[index]


## Équipe l'une des deux compétences d'un emplacement (comme le choix de sort d'Albion).
func choose_skill(slot: int, option: int) -> bool:
	if slot < 0 or slot > 2 or option < 0 or option > 1:
		return false
	if option == 1 and level < ClassData.ALT_UNLOCK[slot]:
		message.emit("Se débloque au niveau %d." % ClassData.ALT_UNLOCK[slot])
		return false
	skill_choice[slot] = option
	skills_changed.emit()
	return true


func skill_cooldown(skill_id: String) -> float:
	return skill_cooldowns.get(skill_id, 0.0)


func skill_max_cooldown(skill_id: String) -> float:
	var base: float = ClassData.SKILLS[skill_id]["cooldown"]
	var per_skill: Variant = passive_value("skill_cdr")
	var cut := passive("cdr") + (float(per_skill.get(skill_id, 0.0)) if per_skill is Dictionary else 0.0)
	var w := active_weapon()
	if w != "" and skill_id == GameData.ITEMS[w].get("weapon_skill", ""):
		cut += Arsenal.RANK_CDR * Arsenal.rank(weapon_level(w))
	return base * (1.0 - cut)


## Lance la compétence de la touche (q w e r t f, ou "rmb" pour le clic droit).
## point : position visée à la souris ; picked : monstre sous la souris.
func use_ability(key: String, point: Variant = null, picked: Mob = null) -> bool:
	dismount()
	var skill_id := skill_for_key(key)
	if _dead or skill_id == "" or is_dashing():
		return false
	var skill: Dictionary = ClassData.SKILLS[skill_id]
	if level < skill_unlock_level(key):
		message.emit("%s se débloque au niveau %d." % [skill["name"], skill_unlock_level(key)])
		return false
	if skill_cooldown(skill_id) > 0.0:
		message.emit("%s pas encore prête (%.0f s)." % [skill["name"], ceilf(skill_cooldown(skill_id))])
		return false
	if mana < skill["mana"]:
		message.emit("Pas assez de mana pour %s." % skill["name"])
		return false
	if picked == null and _target is Mob and not (_target as Mob).is_dead():
		picked = _target
	var aim: Vector3 = point if point is Vector3 else (picked.global_position if picked else global_position - model.global_basis.z * 4.0)
	cancel_craft()
	_stop_gathering()
	var problem := PlayerSkills.cast(self, skill, aim, picked)
	if problem != "":
		message.emit(problem)
		FloatingText.spawn(self, problem, Color(1.0, 0.6, 0.5), 0.7)
		return false
	_set_mana(mana - skill["mana"])
	skill_cooldowns[skill_id] = skill_max_cooldown(skill_id)
	if skill["kind"] != "buff" and skill["kind"] != "shield" and skill["kind"] != "heal":
		_break_camouflage()
		_end_immunity()
	if picked and _target == null and skill["kind"] in ["strike", "shot", "shadowstrike", "mark", "taunt", "charge"]:
		_target = picked
	skill_used.emit(key)
	CombatFx.cast_flash(self, skill["color"])
	return true


# --- Métiers (Table de destinée) ------------------------------------------------------

## professions[id] = {"levels": [T1..T6], "xp": [T1..T6]} : 100 niveaux par tier.
func _prof_entry(id: String) -> Dictionary:
	if not professions.has(id):
		var levels := []
		var xps := []
		for t in Professions.TIERS:
			levels.append(1)
			xps.append(0)
		professions[id] = {"levels": levels, "xp": xps}
	return professions[id]


func profession_level(id: String, tier := 1) -> int:
	if not professions.has(id):
		return 1
	return int(professions[id]["levels"][clampi(tier, 1, Professions.TIERS) - 1])


func profession_xp(id: String, tier := 1) -> int:
	if not professions.has(id):
		return 0
	return int(professions[id]["xp"][clampi(tier, 1, Professions.TIERS) - 1])


## Le tier T s'ouvre quand le tier T-1 atteint Professions.UNLOCK_LEVEL (T1 et T2 sont ouverts).
func tier_unlocked(id: String, tier: int) -> bool:
	return tier <= 2 or profession_level(id, tier - 1) >= Professions.UNLOCK_LEVEL


## Niveaux cumulés de tous les tiers (pour l'affichage d'ensemble).
func profession_total(id: String) -> int:
	var total := 0
	for t in Professions.TIERS:
		total += profession_level(id, t + 1)
	return total


func gain_profession_xp(id: String, amount: int, tier := 1) -> void:
	if not Professions.LIST.has(id):
		return
	tier = clampi(tier, 1, Professions.TIERS)
	var entry := _prof_entry(id)
	var i := tier - 1
	entry["xp"][i] += amount
	var name_text: String = Professions.LIST[id]["name"]
	var was_open := tier_unlocked(id, tier + 1) if tier < Professions.TIERS else true
	while entry["levels"][i] < Professions.MAX_LEVEL and entry["xp"][i] >= Professions.xp_needed(entry["levels"][i], tier):
		entry["xp"][i] -= Professions.xp_needed(entry["levels"][i], tier)
		entry["levels"][i] += 1
		var lvl: int = entry["levels"][i]
		FloatingText.spawn(self, "%s T%d · niveau %d !" % [name_text, tier, lvl], Professions.LIST[id]["color"], 1.3)
		message.emit("%s T%d : niveau %d !" % [name_text, tier, lvl])
		for m in Professions.MASTERIES:
			if m["level"] == lvl and lvl > 1:
				message.emit("Maîtrise %s T%d : %s. %s" % [name_text, tier, m["name"].to_lower(), m["desc"]])
				_celebrate_small(Professions.LIST[id]["color"])
	if entry["levels"][i] >= Professions.MAX_LEVEL:
		entry["xp"][i] = 0
	if not was_open and tier_unlocked(id, tier + 1):
		message.emit("%s : le tier %d est débloqué !" % [name_text, tier + 1])
		_celebrate_small(Professions.LIST[id]["color"])
	profession_changed.emit(id)


# --- Passifs et statistiques -----------------------------------------------------------

func passive(key: String) -> float:
	var v: Variant = ClassData.passive_mod(GameData.selected_hero, key, 0.0)
	return (float(v) if (v is float or v is int) else 0.0) + gem_bonus(key)


func passive_value(key: String) -> Variant:
	return ClassData.passive_mod(GameData.selected_hero, key, null)


func buff_sum(key: String) -> float:
	var total := 0.0
	for id in buffs:
		total += float(buffs[id].get(key, 0.0))
	return total


func crit_chance() -> float:
	return CRIT_CHANCE + passive("crit")


func crit_multiplier() -> float:
	return CRIT_MULTIPLIER + passive("crit_dmg")


func range_bonus() -> float:
	return passive("range")


func attack_speed() -> float:
	return 1.0 + passive("attack_speed") + buff_sum("attack_speed")


func speed_multiplier() -> float:
	var bonus := passive("move") + buff_sum("move")
	if is_instance_valid(marked) and _target == marked:
		bonus += 0.15
	if _target is Mob and ((_target as Mob).has_status("poison") or (_target as Mob).has_status("bleed")):
		bonus += passive("chase_dot")
	if is_instance_valid(mounted):
		bonus += float(Content.MOUNTS[mounted.mount_id]["speed"])
	return (1.0 + bonus) * load_speed_factor()


# --- Gemmes et Tour de l'Ombre ------------------------------------------------------------

static func empty_gem_sockets() -> Dictionary:
	var d := {}
	for el in Content.GEM_ORDER:
		var row := []
		row.resize(1 + Content.GEM_SMALL_SLOTS)
		row.fill(-1)
		d[el] = row
	return d


## Bonus des gemmes équipées pour une statistique (une grosse gemme compte GEM_BIG_FACTOR fois).
func gem_bonus(stat: String) -> float:
	var total := 0.0
	for el in gem_sockets:
		for uid in gem_sockets[el]:
			if int(uid) >= 0:
				var gem := gem_by_uid(int(uid))
				if not gem.is_empty():
					total += gem_stat(gem, stat)
	return total


static func gem_stat(gem: Dictionary, stat: String) -> float:
	var per: Dictionary = Content.GEMS[gem["element"]]["stats"]
	var f := Content.GEM_BIG_FACTOR if gem.get("size", "small") == "big" else 1.0
	return float(per.get(stat, 0.0)) * int(gem["level"]) * f


func gem_by_uid(uid: int) -> Dictionary:
	for g in gems:
		if int(g["uid"]) == uid:
			return g
	return {}


## Emplacement d'une gemme : [élément, index] (index 0 = grosse), ou [] si elle n'est pas équipée.
func gem_slot_of(uid: int) -> Array:
	for el in gem_sockets:
		var i: int = gem_sockets[el].find(uid)
		if i >= 0:
			return [el, i]
	return []


func gem_equipped(uid: int) -> bool:
	return not gem_slot_of(uid).is_empty()


func add_gem(element: String, gem_level := 1, size := "small", announce := true) -> int:
	_gem_uid += 1
	var gem := {"uid": _gem_uid, "element": element, "size": size, "level": clampi(gem_level, 1, Content.GEM_MAX)}
	gems.append(gem)
	var auto := _free_gem_slot(element, size) >= 0
	if auto:
		equip_gem(_gem_uid, false)
	if announce:
		message.emit("Nouvelle gemme : %s !%s" % [Content.gem_name(gem), " Équipée automatiquement." if auto else " Elle t'attend dans l'inventaire (onglet Gemmes)."])
	gems_changed.emit()
	return _gem_uid


func _free_gem_slot(element: String, size: String) -> int:
	var row: Array = gem_sockets[element]
	if size == "big":
		return 0 if int(row[0]) < 0 else -1
	for i in range(1, row.size()):
		if int(row[i]) < 0:
			return i
	return -1


## Équipe une gemme dans un emplacement libre de son élément et de sa taille ; s'il n'y en a pas,
## elle remplace la plus faible de ces emplacements (si elle est plus forte).
func equip_gem(uid: int, notify := true) -> bool:
	var gem := gem_by_uid(uid)
	if gem.is_empty() or gem_equipped(uid):
		return false
	var el: String = gem["element"]
	var row: Array = gem_sockets[el]
	var slot := _free_gem_slot(el, gem["size"])
	if slot < 0:
		var weakest := -1
		var weakest_level := 999
		for i in ([0] if gem["size"] == "big" else range(1, row.size())):
			var other := gem_by_uid(int(row[i]))
			if int(other.get("level", 0)) < weakest_level:
				weakest_level = int(other.get("level", 0))
				weakest = i
		if weakest < 0 or weakest_level >= int(gem["level"]):
			if notify:
				message.emit("Les emplacements %s sont pleins : retire d'abord une gemme." % ("de grosse gemme" if gem["size"] == "big" else "de petites gemmes"))
			return false
		slot = weakest
	row[slot] = uid
	_refresh_equipment()
	if notify:
		gems_changed.emit()
	return true


func unequip_gem(uid: int) -> void:
	var where := gem_slot_of(uid)
	if where.is_empty():
		return
	gem_sockets[where[0]][where[1]] = -1
	_refresh_equipment()
	gems_changed.emit()


func _remove_gem(uid: int) -> void:
	var where := gem_slot_of(uid)
	if not where.is_empty():
		gem_sockets[where[0]][where[1]] = -1
	for i in gems.size():
		if int(gems[i]["uid"]) == uid:
			gems.remove_at(i)
			return


## Ce qui manque pour améliorer la gemme ("" si possible).
func gem_upgrade_problem(uid: int) -> String:
	var gem := gem_by_uid(uid)
	if gem.is_empty():
		return "Aucune gemme."
	if int(gem["level"]) >= Content.GEM_MAX:
		return "Niveau maximum atteint."
	var cost := Content.gem_cost(int(gem["level"]), gem["size"] == "big")
	var dust: String = Content.GEMS[gem["element"]]["dust"]
	if inventory.count(dust) < int(cost["dust"]):
		return "Il faut %d %s (tu en as %d)." % [cost["dust"], GameData.item_name(dust), inventory.count(dust)]
	if silver < int(cost["silver"]):
		return "Il faut %d argent." % cost["silver"]
	return ""


func upgrade_gem(uid: int) -> bool:
	var problem := gem_upgrade_problem(uid)
	if problem != "":
		message.emit(problem)
		return false
	var gem := gem_by_uid(uid)
	var cost := Content.gem_cost(int(gem["level"]), gem["size"] == "big")
	inventory.remove(Content.GEMS[gem["element"]]["dust"], int(cost["dust"]))
	add_silver(-int(cost["silver"]))
	gem["level"] = int(gem["level"]) + 1
	message.emit("%s : niveau %d (%s) !" % [Content.gem_name(gem), gem["level"], Content.gem_rank(gem["level"])])
	_refresh_equipment()
	gems_changed.emit()
	return true


## Dissout une gemme : elle disparaît et rend de la poussière de son élément.
func dissolve_gem(uid: int) -> int:
	var gem := gem_by_uid(uid)
	if gem.is_empty():
		return 0
	var dust := Content.gem_refund(int(gem["level"]), gem["size"] == "big")
	inventory.add(Content.GEMS[gem["element"]]["dust"], dust)
	_remove_gem(uid)
	message.emit("Gemme dissoute : +%d %s." % [dust, GameData.item_name(Content.GEMS[gem["element"]]["dust"])])
	_refresh_equipment()
	gems_changed.emit()
	return dust


func gem_cut_problem(element: String) -> String:
	var dust: String = Content.GEMS[element]["dust"]
	if inventory.count(dust) < int(Content.GEM_CUT["dust"]):
		return "Il faut %d %s." % [Content.GEM_CUT["dust"], GameData.item_name(dust)]
	if silver < int(Content.GEM_CUT["silver"]):
		return "Il faut %d argent." % Content.GEM_CUT["silver"]
	return ""


## Taille une petite gemme neuve avec la poussière de son élément.
func cut_gem(element: String) -> int:
	var problem := gem_cut_problem(element)
	if problem != "":
		message.emit(problem)
		return -1
	inventory.remove(Content.GEMS[element]["dust"], int(Content.GEM_CUT["dust"]))
	add_silver(-int(Content.GEM_CUT["silver"]))
	return add_gem(element)


## Petites gemmes de l'élément qui ne sont pas équipées (les plus faibles d'abord).
func loose_small_gems(element: String) -> Array:
	var list := []
	for g in gems:
		if g["element"] == element and g["size"] == "small" and not gem_equipped(int(g["uid"])):
			list.append(g)
	list.sort_custom(func(a, b): return int(a["level"]) < int(b["level"]))
	return list


func gem_fuse_problem(element: String) -> String:
	var n := int(Content.GEM_FUSE["count"])
	if loose_small_gems(element).size() < n:
		return "Il faut %d petites gemmes non équipées de cet élément." % n
	if silver < int(Content.GEM_FUSE["silver"]):
		return "Il faut %d argent." % Content.GEM_FUSE["silver"]
	return ""


## Fusionne trois petites gemmes non équipées en une grosse ; elle garde le niveau moyen des trois.
func fuse_gems(element: String) -> int:
	var problem := gem_fuse_problem(element)
	if problem != "":
		message.emit(problem)
		return -1
	var used: Array = loose_small_gems(element).slice(0, int(Content.GEM_FUSE["count"]))
	var total := 0
	for g in used:
		total += int(g["level"])
		_remove_gem(int(g["uid"]))
	add_silver(-int(Content.GEM_FUSE["silver"]))
	return add_gem(element, maxi(1, total / used.size()), "big")


## Un étage de la tour est ouvert si c'est le premier, ou si le précédent a été vaincu.
func tower_floor_open(id: String) -> bool:
	var i := Content.TOWER_ORDER.find(id)
	return i == 0 or (i > 0 and tower_cleared.has(Content.TOWER_ORDER[i - 1]))


func clear_tower_floor(id: String) -> void:
	if not tower_cleared.has(id):
		tower_cleared.append(id)
		var i := Content.TOWER_ORDER.find(id)
		if i + 1 < Content.TOWER_ORDER.size():
			message.emit("La Tour de l'Ombre : l'étage %d s'ouvre (%s)." % [i + 2, Content.TOWER[Content.TOWER_ORDER[i + 1]]["name"]])


# --- Poids et charge ---------------------------------------------------------------

## Charge maximale (kg) : le héros, plus la monture équipée.
func carry_capacity() -> float:
	var total := Content.BASE_CARRY + Content.CARRY_PER_LEVEL * (level - 1)
	if mount_id != "":
		total += float(Content.MOUNTS[mount_id]["carry"])
	if is_premium():
		total += 100.0 if vip_level() >= 10 else (50.0 if vip_level() >= 7 else 0.0)
	return total


## Poids du sac (l'équipement porté ne compte pas).
func carried_weight() -> float:
	var total := 0.0
	for id in inventory.items:
		total += GameData.item_weight(id) * int(inventory.items[id])
	return total


func load_ratio() -> float:
	return carried_weight() / maxf(1.0, carry_capacity())


## Surcharge : jusqu'à 100 % rien ne change, puis on ralentit (moitié de la vitesse à 150 %).
func load_speed_factor() -> float:
	var r := load_ratio()
	if r <= 1.0:
		return 1.0
	return maxf(0.3, 1.0 - (r - 1.0))


# --- Argent, montures, calendrier ---------------------------------------------------

func add_silver(amount: int, show := true) -> void:
	if amount == 0:
		return
	if show and amount > 0:
		amount = roundi(amount * (1.0 + vip_bonus("silver")))
	silver = maxi(0, silver + amount)
	silver_changed.emit(silver)
	if show and amount > 0:
		FloatingText.spawn(self, "+%d argent" % amount, Color(0.85, 0.9, 1.0))
		Sfx.play("coin")


func spend_silver(amount: int) -> bool:
	if silver < amount:
		message.emit("Pas assez d'argent : il te faut %d pièces (tu en as %d)." % [amount, silver])
		return false
	add_silver(-amount, false)
	return true


## Une monture gagnée arrive dans le sac comme objet « mount_<id> ». Si l'emplacement Monture
## est vide, elle y est équipée tout de suite.
func give_mount(id: String) -> void:
	if not Content.MOUNTS.has(id) or mounts.has(id):
		return
	mounts.append(id)
	inventory.add("mount_" + id)
	if equipment["mount"] == "":
		equip("mount_" + id)
	message.emit("Nouvelle monture : %s ! Elle est dans ton sac (charge +%d kg). Appuie sur %s pour monter en selle." % [
		Content.mount_name(id), int(Content.MOUNTS[id]["carry"]), Settings.key_of("toggle_mount")])
	give_title("cavalier")
	mounts_changed.emit()


func buy_mount(id: String) -> bool:
	var info: Dictionary = Content.MOUNTS.get(id, {})
	if info.is_empty() or mounts.has(id) or int(info["price"]) <= 0:
		return false
	if level < int(info.get("level", 1)):
		message.emit("Il faut être niveau %d pour monter le %s." % [info["level"], info["name"]])
		return false
	if not spend_silver(int(info["price"])):
		return false
	Sfx.play("coin_ui")
	give_mount(id)
	select_mount(id)
	return true


## Choisir sa monture = l'équiper depuis le sac (emplacement « Monture »).
func select_mount(id: String) -> void:
	if not mounts.has(id) or mount_id == id:
		return
	if inventory.count("mount_" + id) == 0:
		message.emit("%s n'est pas dans ton sac (regarde dans ton coffre)." % Content.mount_name(id))
		return
	var was_riding := is_instance_valid(mounted)
	dismount()
	equip("mount_" + id)
	if was_riding:
		mount_up()
	mounts_changed.emit()


## Monter en selle (pas en plein combat, ni mort, ni en roulade).
func mount_up() -> bool:
	if _dead or mount_id == "" or is_instance_valid(mounted) or is_rolling() or is_dashing():
		if mount_id == "":
			message.emit("Aucune monture équipée. Équipe-en une depuis ton sac, ou va voir Rurik à l'écurie (nord-est de la ville).")
		return false
	if _since_hurt < 3.0:
		message.emit("Impossible de monter en selle en plein combat.")
		return false
	cancel_craft()
	_clear_target()
	mounted = Mount.create(mount_id)
	model.add_child(mounted)
	if hero:
		hero.position = mounted.seat_offset()
	_nameplate.position.y = NAMEPLATE_Y + mounted.seat_offset().y
	if anim and anim.has_animation("ride"):
		anim.play("ride", 0.15)
	Sfx.play("portal", -10.0)
	mounts_changed.emit()
	return true


func dismount() -> void:
	if not is_instance_valid(mounted):
		return
	mounted.queue_free()
	mounted = null
	if hero:
		hero.position = Vector3.ZERO
	_nameplate.position.y = NAMEPLATE_Y
	mounts_changed.emit()


func toggle_mount() -> void:
	if is_instance_valid(mounted):
		dismount()
	else:
		mount_up()


func is_mounted() -> bool:
	return is_instance_valid(mounted)


func open_advent(day: int, date: Dictionary = {}) -> bool:
	if day < 1 or day > 24 or advent_opened.has(day) or not Content.advent_unlocked(day, date):
		return false
	advent_opened.append(day)
	var reward: Dictionary = Content.ADVENT[day - 1]
	if reward.has("silver"):
		add_silver(int(reward["silver"]))
	var items: Dictionary = reward.get("items", {})
	for id in items:
		inventory.add(id, items[id])
	if reward.has("mount"):
		give_mount(reward["mount"])
	if reward.has("skin"):
		give_skin(reward["skin"], date)
	if reward.has("title"):
		give_title(reward["title"], date)
	message.emit("Calendrier de l'Avent, jour %d : %s." % [day, Content.advent_text(day)])
	advent_changed.emit()
	return true


# --- Or, premium, île --------------------------------------------------------------

func add_gold(amount: int) -> void:
	gold = maxi(0, gold + amount)
	gold_changed.emit(gold)
	if amount < 0:
		add_vip_points(-amount)


## Niveau VIP (1 à 12), 0 si jamais VIP. Il dépend des points, même quand le VIP a expiré.
func vip_level() -> int:
	if premium_until <= 0 and vip_points <= 0:
		return 0
	var lvl := 1
	for i in Content.VIP_LEVELS.size():
		if vip_points >= int(Content.VIP_LEVELS[i]["points"]):
			lvl = i + 1
	return lvl


## Bonus VIP (0.15 = +15 %), seulement tant que le VIP est actif.
func vip_bonus(stat: String) -> float:
	if not is_premium():
		return 0.0
	return float(Content.VIP_LEVELS[maxi(1, vip_level()) - 1].get(stat, 0.0))


func vip_next_points() -> int:
	var lvl := vip_level()
	if lvl >= Content.VIP_LEVELS.size():
		return -1
	return int(Content.VIP_LEVELS[maxi(1, lvl)]["points"])


func add_vip_points(amount: int) -> void:
	var before := vip_level()
	vip_points += amount
	var after := vip_level()
	for l in range(maxi(before, 1) + 1, after + 1):
		var info: Dictionary = Content.VIP_LEVELS[l - 1]
		message.emit("VIP niveau %d ! %s." % [l, info["perk"]])
		if info.has("title"):
			give_title(info["title"])
		_celebrate_small(Content.VIP_COLORS[l - 1])
	if after != before:
		premium_changed.emit()


func is_premium() -> bool:
	return premium_until > int(Time.get_unix_time_from_system())


func premium_days_left() -> float:
	return maxf(0.0, (premium_until - Time.get_unix_time_from_system()) / 86400.0)


## 7 jours de premium contre des pièces d'or (prolonge le premium en cours).
func buy_premium(days := Content.PREMIUM_DAYS) -> bool:
	var price := Content.PREMIUM_GOLD
	for offer in Content.PREMIUM_OFFERS:
		if int(offer["days"]) == days:
			price = int(offer["gold"])
	if gold < price:
		message.emit("Il te faut %d pièces d'or pour %d jours de VIP (tu en as %d)." % [price, days, gold])
		return false
	add_gold(-price)
	grant_premium(days)
	Sfx.play("level")
	return true


## Un seul premium suffit : l'île reste à toi pour toujours, même quand le premium expire.
func has_island() -> bool:
	return island_level >= 1


func grant_premium(days: float) -> void:
	var now := int(Time.get_unix_time_from_system())
	premium_until = maxi(premium_until, now) + int(days * 86400.0)
	if island_level == 0:
		island_level = 1
	message.emit("VIP %d actif : encore %.0f jours. Ton île est à toi pour toujours (parle à Maren, la passeuse)." % [maxi(1, vip_level()), premium_days_left()])
	premium_changed.emit()


func upgrade_island() -> bool:
	if island_level <= 0 or island_level >= Content.ISLAND_LEVELS.size():
		return false
	var next: Dictionary = Content.ISLAND_LEVELS[island_level]
	if not spend_silver(int(next["cost"])):
		return false
	island_level += 1
	message.emit("Ton île passe au niveau %d : %s" % [island_level, next["adds"]])
	Sfx.play("level")
	premium_changed.emit()
	return true


# --- Parcelles de l'île : maisons, fermes, coffres, lits, travailleurs --------------------

func island_plot_count() -> int:
	return int(Content.ISLAND_LEVELS[island_level - 1]["plots"]) if island_level >= 1 else 0


func plot(index: int) -> Dictionary:
	while island_plots.size() <= index:
		island_plots.append({"b": "", "chests": 0, "beds": 0, "workers": [], "crop": "", "planted": 0})
	return island_plots[index]


## Coût : {"silver": n, "items": {id: n}}. Texte des manques, "" si tout y est.
func cost_problem(cost: Dictionary) -> String:
	var missing := []
	if silver < int(cost.get("silver", 0)):
		missing.append("%d argent" % (int(cost["silver"]) - silver))
	var items: Dictionary = cost.get("items", {})
	for id in items:
		if inventory.count(id) < int(items[id]):
			missing.append("%d %s" % [int(items[id]) - inventory.count(id), GameData.item_name(id)])
	return "" if missing.is_empty() else "Il manque : " + ", ".join(missing) + "."


func _pay(cost: Dictionary) -> bool:
	var problem := cost_problem(cost)
	if problem != "":
		message.emit(problem)
		return false
	spend_silver(int(cost.get("silver", 0)))
	var items: Dictionary = cost.get("items", {})
	for id in items:
		inventory.remove(id, int(items[id]))
	return true


func build_on_plot(index: int, kind: String) -> bool:
	if index < 0 or index >= island_plot_count() or not Content.ISLAND_BUILDINGS.has(kind) or plot(index)["b"] != "":
		return false
	if not _pay(Content.ISLAND_BUILDINGS[kind]):
		return false
	plot(index)["b"] = kind
	message.emit("%s construite sur la parcelle %d." % [Content.ISLAND_BUILDINGS[kind]["name"], index + 1])
	Sfx.play("level")
	island_changed.emit()
	return true


## Rase le bâtiment : les meubles sont perdus, le stockage doit tenir dans les coffres restants.
func demolish_plot(index: int) -> bool:
	var p := plot(index)
	if p["b"] == "":
		return false
	var chests_after := island_chest_count() - int(p["chests"])
	if island_store.items.size() > chests_after * Content.ISLAND_CHEST_SLOTS or island_store_weight() > chests_after * Content.ISLAND_CHEST_KG + 0.01:
		message.emit("Vide d'abord les coffres de cette maison.")
		return false
	island_plots[index] = {"b": "", "chests": 0, "beds": 0, "workers": [], "crop": "", "planted": 0}
	island_changed.emit()
	return true


func add_furniture(index: int, kind: String) -> bool:
	var p := plot(index)
	var info: Dictionary = Content.HOUSE_FURNITURE.get(kind, {})
	var key := "chests" if kind == "chest" else "beds"
	if p["b"] != "house" or info.is_empty():
		return false
	if int(p[key]) >= int(info["max"]):
		message.emit("Cette maison a déjà %d %s." % [int(info["max"]), info["name"].to_lower() + "s"])
		return false
	if not _pay(info):
		return false
	p[key] = int(p[key]) + 1
	message.emit("%s installé dans la maison." % info["name"])
	island_changed.emit()
	return true


func hire_worker(index: int, trade: String) -> bool:
	var p := plot(index)
	if p["b"] != "house" or not Content.WORKERS.has(trade):
		return false
	if p["workers"].size() >= int(p["beds"]):
		message.emit("Chaque travailleur a besoin d'un lit : installe un lit de plus.")
		return false
	if not _pay({"silver": Content.WORKER_COST}):
		return false
	p["workers"].append({"trade": trade, "day": Time.get_date_string_from_system()})
	message.emit("%s embauché : il ramènera des ressources chaque jour." % Content.WORKERS[trade]["name"])
	island_changed.emit()
	return true


## Ressource ramenée par un travailleur : tier selon le niveau de l'île.
func worker_item(trade: String) -> String:
	var family: String = Content.WORKERS[trade]["family"]
	var tier := clampi(1 + island_level / 2, 1, 4)
	return family if tier == 1 else "%s_%d" % [family, tier]


func worker_yield() -> int:
	return 12 + 3 * island_level


## Ramasse le travail du jour de chaque travailleur de la maison. Renvoie le nombre de travailleurs payés.
func collect_workers(index: int, today := "") -> int:
	var day := today if today != "" else Time.get_date_string_from_system()
	var done := 0
	for w in plot(index)["workers"]:
		if w["day"] == day:
			continue
		w["day"] = day
		var item := worker_item(w["trade"])
		inventory.add(item, worker_yield())
		message.emit("%s ramène %d %s." % [Content.WORKERS[w["trade"]]["name"], worker_yield(), GameData.item_name(item)])
		done += 1
	if done == 0:
		message.emit("Les travailleurs reviennent demain avec leur récolte.")
	island_changed.emit()
	return done


func plant(index: int, crop: String) -> bool:
	var p := plot(index)
	if p["b"] != "farm" or p["crop"] != "" or not Content.FARM_CROPS.has(crop):
		return false
	p["crop"] = crop
	p["planted"] = int(Time.get_unix_time_from_system())
	message.emit("%s semé. Récolte dans %d minutes." % [Content.FARM_CROPS[crop]["name"], int(Content.FARM_CROPS[crop]["minutes"])])
	island_changed.emit()
	return true


## Pousse de 0 à 1.
func crop_progress(index: int) -> float:
	var p := plot(index)
	if p["crop"] == "":
		return 0.0
	var minutes: float = Content.FARM_CROPS[p["crop"]]["minutes"]
	return clampf((Time.get_unix_time_from_system() - float(p["planted"])) / (minutes * 60.0), 0.0, 1.0)


func harvest_farm(index: int) -> bool:
	var p := plot(index)
	if p["crop"] == "" or crop_progress(index) < 1.0:
		message.emit("Ce n'est pas encore mûr.")
		return false
	var info: Dictionary = Content.FARM_CROPS[p["crop"]]
	inventory.add(info["item"], int(info["yield"]))
	message.emit("Récolte : %d %s." % [int(info["yield"]), GameData.item_name(info["item"])])
	p["crop"] = ""
	p["planted"] = 0
	island_changed.emit()
	return true


func island_chest_count() -> int:
	var total := 0
	for p in island_plots:
		if p["b"] == "house":
			total += int(p["chests"])
	return total


func island_store_weight() -> float:
	var total := 0.0
	for id in island_store.items:
		total += GameData.item_weight(id) * int(island_store.items[id])
	return total


func island_store_deposit(item_id: String, amount := 0) -> bool:
	var count := inventory.count(item_id) if amount <= 0 else mini(amount, inventory.count(item_id))
	if not island_store.items.has(item_id) and island_store.items.size() >= island_chest_count() * Content.ISLAND_CHEST_SLOTS:
		message.emit("Les coffres de l'île sont pleins : installe un petit coffre de plus dans une maison.")
		return false
	var each := GameData.item_weight(item_id)
	if each > 0.0:
		count = mini(count, int(floor((island_chest_count() * Content.ISLAND_CHEST_KG - island_store_weight()) / each + 0.0001)))
	if count <= 0 or not inventory.remove(item_id, count):
		if count <= 0:
			message.emit("Les coffres de l'île sont trop lourds.")
		return false
	island_store.add(item_id, count)
	island_changed.emit()
	return true


func island_store_withdraw(item_id: String, amount := 0) -> bool:
	var count := island_store.count(item_id) if amount <= 0 else mini(amount, island_store.count(item_id))
	if count <= 0 or not island_store.remove(item_id, count):
		return false
	inventory.add(item_id, count)
	island_changed.emit()
	return true


## Potager de l'île (niveau 2) : une récolte de baies par jour.
func harvest_garden(today := "") -> bool:
	if island_level < 2:
		return false
	var day := today if today != "" else Time.get_date_string_from_system()
	if garden_day == day:
		message.emit("Le potager a déjà été récolté aujourd'hui. Reviens demain !")
		return false
	garden_day = day
	inventory.add("berries", 10 + 4 * island_level)
	message.emit("Récolte du potager : %d baies." % (10 + 4 * island_level))
	return true


# --- Skins et titres -------------------------------------------------------------

static func _today(date: Dictionary = {}) -> Dictionary:
	var d := date if not date.is_empty() else Time.get_date_dict_from_system()
	return {"year": int(d.get("year", 2026)), "month": int(d.get("month", 12)), "day": int(d.get("day", 1))}


func give_skin(id: String, date: Dictionary = {}) -> void:
	if not Content.SKINS.has(id) or skins.has(id):
		return
	skins[id] = _today(date)
	message.emit("Nouveau skin : %s ! Inventaire → onglet Skins pour le porter." % Content.SKINS[id]["name"])
	collection_changed.emit()


## Achète un skin de la boutique avec des pièces d'or.
func buy_skin(id: String) -> bool:
	var info: Dictionary = Content.SKINS.get(id, {})
	if info.is_empty() or skins.has(id) or int(info.get("gold", 0)) <= 0:
		return false
	if gold < int(info["gold"]):
		message.emit("Il te faut %d pièces d'or (tu en as %d)." % [info["gold"], gold])
		return false
	add_gold(-int(info["gold"]))
	give_skin(id)
	Sfx.play("level")
	return true


func pack_owned(pack_id: String) -> bool:
	return bought_packs.has(pack_id)


func buy_pack(pack_id: String) -> bool:
	var pack: Dictionary = {}
	for p in Content.SHOP_PACKS:
		if p["id"] == pack_id:
			pack = p
	if pack.is_empty() or bought_packs.has(pack_id):
		return false
	if gold < int(pack["gold"]):
		message.emit("Il te faut %d pièces d'or (tu en as %d)." % [pack["gold"], gold])
		return false
	add_gold(-int(pack["gold"]))
	bought_packs.append(pack_id)
	var gives: Dictionary = pack["gives"]
	if gives.has("skin"):
		give_skin(gives["skin"])
	if gives.has("title"):
		give_title(gives["title"])
	if gives.has("mount") and not mounts.has(gives["mount"]):
		give_mount(gives["mount"])
	if gives.has("silver"):
		add_silver(int(gives["silver"]))
	if gives.has("premium"):
		grant_premium(int(gives["premium"]))
	for el in gives.get("dust", {}):
		inventory.add(Content.GEMS[el]["dust"], int(gives["dust"][el]))
	for el in gives.get("gems", []):
		add_gem(el)
	for el in gives.get("big_gems", []):
		add_gem(el, 1, "big")
	message.emit("%s acheté : tout est dans ton inventaire !" % pack["name"])
	Sfx.play("level")
	return true


func wear_skin(id: String) -> void:
	if id != "" and not skins.has(id):
		return
	active_skin = id
	GameData.selected_skin = id
	if is_instance_valid(hero):
		var pos := hero.position
		model.remove_child(hero)
		hero.queue_free()
		_load_hero(GameData.selected_hero)
		hero.position = pos
		if anim:
			for anim_name in ["idle", "run", "work"]:
				if anim.has_animation(anim_name):
					anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
			anim.play("ride" if is_instance_valid(mounted) and anim.has_animation("ride") else "idle")
		_refresh_weapon_visibility()
		_apply_weapon_model()
	collection_changed.emit()


func give_title(id: String, date: Dictionary = {}, announce := true) -> void:
	if not Content.TITLES.has(id) or titles.has(id):
		return
	titles[id] = _today(date)
	if active_title == "" or active_title == "aventurier":
		active_title = id
	if announce:
		message.emit("Nouveau titre : « %s » !" % Content.TITLES[id]["name"])
	_update_nameplate()
	collection_changed.emit()


func set_title(id: String) -> void:
	if id != "" and not titles.has(id):
		return
	active_title = id
	_update_nameplate()
	collection_changed.emit()


func title_text() -> String:
	return Content.TITLES[active_title]["name"] if Content.TITLES.has(active_title) else ""


func _update_nameplate() -> void:
	if _nameplate == null:
		return
	var t := title_text()
	_nameplate.text = GameData.player_name + ("\n« %s »" % t if t != "" else "")
	_nameplate.modulate = Color(1.0, 0.86, 0.5)


## Bonus de dégâts selon la cible (passifs : cible blessée, cible lointaine).
func damage_vs(mob: Node) -> float:
	var mult := 1.0
	var low: Variant = passive_value("vs_low")
	if low is Array and mob.health.ratio() < low[0]:
		mult += low[1]
	var far: Variant = passive_value("far")
	if far is Array and _flat_distance(mob.global_position) > far[0]:
		mult += far[1]
	return mult


func damage_taken_multiplier() -> float:
	var dr := passive("dr")
	var low: Variant = passive_value("dr_low")
	if low is Array and health.ratio() < low[0]:
		dr = maxf(dr, low[1])
	dr += buff_sum("dr")
	if in_sanctuary():
		dr += _sanctuary["dr"]
	return maxf(0.1, 1.0 - dr + buff_sum("taken"))


func heal_amount(power: float) -> float:
	var bonus := passive("heal")
	if buffs.has("radiant"):
		bonus += buffs["radiant"].get("heal", 0.0)
		buffs.erase("radiant")
		buffs_changed.emit()
	return get_damage() * ClassData.HEAL_POWER * power * (1.0 + bonus)


func shield_ratio() -> float:
	return clampf(shield / maxf(1.0, shield_max), 0.0, 1.0)


func in_sanctuary() -> bool:
	return not _sanctuary.is_empty() and _flat_distance(_sanctuary["point"]) <= _sanctuary["radius"]


# --- Outils des compétences (utilisés par PlayerSkills) -----------------------------------

## Cible d'un coup au corps à corps : le monstre visé (ou le plus proche) jusqu'à 3 m au-delà de l'allonge.
## S'il est un peu loin, le héros fait un pas d'élan jusqu'à lui.
func melee_target(picked: Mob, reach: float) -> Mob:
	var best: Mob = null
	if is_instance_valid(picked) and not picked.is_dead() and _flat_distance(picked.global_position) <= reach + 3.5:
		best = picked
	else:
		for mob in _mobs_in_radius(global_position, reach + 3.0):
			if best == null or _flat_distance(mob.global_position) < _flat_distance(best.global_position):
				best = mob
	if best and _flat_distance(best.global_position) > reach + 0.3:
		var dir: Vector3 = best.global_position - global_position
		dir.y = 0.0
		var stop: Vector3 = best.global_position - dir.normalized() * 1.4
		stop.y = global_position.y
		create_tween().tween_property(self, "global_position", stop, 0.12)
	return best


func ranged_target(picked: Mob, reach: float, aim: Vector3) -> Mob:
	if is_instance_valid(picked) and not picked.is_dead() and _flat_distance(picked.global_position) <= reach + 1.0:
		return picked
	var best: Mob = null
	var best_score := INF
	for mob in _mobs_in_radius(global_position, reach):
		var score := Vector2(mob.global_position.x - aim.x, mob.global_position.z - aim.z).length()
		if score < best_score:
			best = mob
			best_score = score
	return best


func skill_effects(s: Dictionary, power: float) -> Dictionary:
	var effects: Dictionary = s.get("fx", {}).duplicate(true)
	effects["base"] = get_damage()
	if s.has("execute") and power > 0.0:
		effects["execute"] = [s["execute"][0], s["execute"][1] / s["power"]]
		if s.get("execute_mark", false):
			effects["execute_mark"] = true
	if s.has("back_power"):
		effects["back_mult"] = s["back_power"] / s["power"]
	return effects


func hit_with(mob: Mob, s: Dictionary, power: float) -> void:
	apply_hit(mob, get_damage() * power, skill_effects(s, power), global_position)


func face_now(point: Vector3) -> void:
	_face_now(point)


func play_attack(anim_name: String) -> void:
	_play_attack_anim(anim_name)


func push_forward(force: float) -> void:
	_push = -model.global_basis.z * force


## Point de départ des sorts : le cristal du bâton (mage, prêtre), sinon la main.
func cast_origin() -> Vector3:
	var fallback := global_position + Vector3(0, 1.3, 0) - model.global_basis.z * 0.4
	if hero == null:
		return fallback
	if not is_instance_valid(_skeleton) or not hero.is_ancestor_of(_skeleton):
		var found := hero.find_children("*", "Skeleton3D", true, false)
		_skeleton = found[0] if not found.is_empty() else null
	if _skeleton == null:
		return fallback
	var bone := _skeleton.find_bone("forearm.R")
	if bone < 0:
		bone = _skeleton.find_bone("forearm_R")
	if bone < 0 or GameData.selected_hero not in ["mage", "pretre"]:
		return fallback
	# Cristal du bâton en pose de repos (Blender (-0.315, 0.92, 1.58) -> Godot)
	var tip_rest := Vector3(-0.315, 1.59, -0.93)
	var pose := _skeleton.get_bone_global_pose(bone) * _skeleton.get_bone_global_rest(bone).affine_inverse()
	return _skeleton.global_transform * (pose * tip_rest)


func ring_effect(center: Vector3, radius: float, color: Color, duration := 0.5) -> void:
	_ring_effect(center, radius, color, duration)


func mobs_in_radius(center: Vector3, radius: float) -> Array:
	return _mobs_in_radius(center, radius)


func shake(amount: float) -> void:
	_shake_camera(amount)


## Le joueur reste sur place le temps d'une incantation.
func hold(duration: float) -> void:
	_attack_anim_time = maxf(_attack_anim_time, duration)
	_hold = maxf(_hold, duration)


func zone_strike(point: Vector3, s: Dictionary, first: bool) -> void:
	_ring_effect(point, s["radius"], s["color"], 0.35)
	for mob in _mobs_in_radius(point, s["radius"]):
		hit_with(mob, s, s["power"])
	if first:
		_shake_camera(0.25 if s["ticks"] > 1 else 0.4)


func dash_to(destination: Vector3, s: Dictionary, backwards := false) -> void:
	var dir := destination - global_position
	dir.y = 0.0
	var distance := dir.length()
	if distance < 0.3:
		dir = -model.global_basis.z
		distance = 0.3
	dir = dir.normalized()
	var duration := 0.25 if not s.get("leap", false) else 0.45
	_dash = {"dir": dir, "time": duration, "total": duration, "speed": distance / duration, "skill": s}
	_clear_target()
	_move_target = null
	_pending_hit = {}
	model.rotation.y = atan2(dir.x, dir.z) if backwards else atan2(-dir.x, -dir.z)
	if anim and anim.has_animation("roll") and not s.get("leap", false):
		anim.play("roll", 0.05)
		anim.speed_scale = anim.get_animation("roll").length / duration
	_snow_puff(0.8)


func teleport(point: Vector3) -> void:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		point = NavigationServer3D.map_get_closest_point(map, point)
	point.y = global_position.y
	global_position = point
	_move_target = null
	_path = PackedVector3Array()
	_path_goal = Vector3.INF


func add_after_buff(s: Dictionary) -> void:
	if s.has("after"):
		add_buff(s["after"], s["after"]["duration"], s["color"])


func add_buff(buff: Dictionary, duration: float, color: Color) -> void:
	var entry := buff.duplicate()
	entry["time"] = duration
	entry["color"] = color
	buffs[buff["id"]] = entry
	_ring_effect(global_position, 1.6, color)
	_refresh_buff_visual()
	buffs_changed.emit()


func set_camouflage(duration: float) -> void:
	_invisible = duration
	_refresh_buff_visual()


func _break_camouflage() -> void:
	if _invisible > 0.0:
		_invisible = 0.0
		buffs.erase("veil")
		_refresh_buff_visual()
		buffs_changed.emit()


func add_shield(amount: float, duration: float, color: Color) -> void:
	shield = amount * (0.6 + 0.04 * level) * (1.0 + passive("shield"))
	shield_max = shield
	shield_time = duration
	FloatingText.spawn(self, "Bouclier %d" % roundi(shield), color, 1.0)
	_ring_effect(global_position, 1.4, color)


func heal_self(amount: float, color: Color, show_ring := true) -> void:
	if amount <= 0.0:
		return
	health.heal(amount)
	FloatingText.spawn(self, "+%d" % roundi(amount), Color(0.45, 1.0, 0.5), 1.1 if show_ring else 0.8)
	if show_ring:
		_ring_effect(global_position, 1.8, color)
		_celebrate_small(color)


func cleanse() -> void:
	_push = Vector3.ZERO
	message.emit("Tu es purifié.")


func start_sanctuary(point: Vector3, s: Dictionary) -> void:
	if _sanctuary.has("node") and is_instance_valid(_sanctuary["node"]):
		_sanctuary["node"].queue_free()
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = s["radius"]
	mesh.bottom_radius = s["radius"]
	mesh.height = 0.03
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(s["color"], 0.28)
	mat.emission_enabled = true
	mat.emission = s["color"]
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	disc.mesh = mesh
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(disc)
	disc.global_position = Vector3(point.x, 0.06, point.z)
	_sanctuary = {"point": point, "radius": s["radius"], "time": s["duration"], "heal": heal_amount(s["power"]),
		"dr": s["dr"], "tick": 0.0, "node": disc}
	_ring_effect(point, s["radius"], s["color"])


func _is_behind(mob: Node) -> bool:
	var forward: Vector3 = -mob.model.global_basis.z
	var to_me: Vector3 = global_position - mob.global_position
	forward.y = 0.0
	to_me.y = 0.0
	return forward.normalized().dot(to_me.normalized()) < -0.2


func craft(recipe_id: String) -> bool:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty() or _dead:
		return false
	if level < int(recipe.get("level", 1)):
		message.emit("Il faut être niveau %d pour forger %s." % [recipe["level"], GameData.item_name(recipe["output"])])
		return false
	if not is_near_station(recipe["station"]):
		var st: Dictionary = GameData.STATIONS[recipe["station"]]
		message.emit("Va %s (%s, %s) pour fabriquer ça." % [st["at"], st["npc"], st["where"]])
		return false
	var prof := Professions.for_station(recipe["station"])
	var tier := GameData.item_tier(recipe["output"])
	if prof != "" and not recipe.has("class") and not tier_unlocked(prof, tier):
		message.emit("Il faut %s T%d niveau %d pour fabriquer un objet de tier %d." % [Professions.LIST[prof]["name"], tier - 1, Professions.UNLOCK_LEVEL, tier])
		return false
	if not inventory.has_all(recipe["inputs"]):
		message.emit("Il manque des ressources : %s." % GameData.describe_inputs(recipe["inputs"]))
		return false
	for id in recipe["inputs"]:
		inventory.remove(id, recipe["inputs"][id])
	var made: int = recipe["amount"]
	if prof != "" and GameData.item_slot(recipe["output"]) == "" and randf() < Professions.double_chance(profession_level(prof, tier)):
		made *= 2
		FloatingText.spawn(self, "Fabrication double !", Color(1.0, 0.85, 0.3), 0.9)
	inventory.add(recipe["output"], made)
	message.emit("Fabriqué : %s." % GameData.item_name(recipe["output"]))
	gain_xp(3 + 3 * tier)
	if prof != "":
		gain_profession_xp(prof, 5 + 5 * tier, tier)
	_on_crafted(recipe["output"], recipe["amount"])
	return true


## Fabrication avec une barre de progression (fenêtre de l'atelier).
func start_craft(recipe_id: String, count: int) -> void:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty() or count <= 0 or not can_craft(recipe_id):
		craft(recipe_id)  # affiche la raison du refus
		return
	_crafting = {"recipe": recipe_id, "left": count, "elapsed": 0.0}


func cancel_craft() -> void:
	if not _crafting.is_empty():
		_crafting = {}
		craft_progress.emit(-1.0)


func is_crafting() -> bool:
	return not _crafting.is_empty()


## Boire une potion ou manger (tout objet avec un effet "use").
func use_item(item_id: String) -> void:
	var effect: Dictionary = GameData.ITEMS.get(item_id, {}).get("use", {})
	if _dead or effect.is_empty():
		return
	if not inventory.has_all({item_id: 1}):
		message.emit("Tu n'as plus de %s." % GameData.item_name(item_id).to_lower())
		return
	if potion_cooldown > 0.0:
		return
	inventory.remove(item_id)
	potion_cooldown = POTION_COOLDOWN
	if effect.has("health"):
		health.heal(effect["health"])
		FloatingText.spawn(self, "+%d" % effect["health"], Color(1.0, 0.4, 0.4))
	if effect.has("mana"):
		_set_mana(mana + effect["mana"])
		FloatingText.spawn(self, "+%d mana" % effect["mana"], Color(0.45, 0.6, 1.0))


func equip(item_id: String) -> void:
	var slot := GameData.item_slot(item_id)
	if slot == "":
		return
	var needed: String = GameData.ITEMS[item_id].get("class", "")
	if needed != "" and needed != GameData.selected_hero:
		message.emit("Cette arme est réservée au %s." % GameData.hero_name(needed))
		return
	var req := int(GameData.ITEMS[item_id].get("level_req", 1))
	if level < req:
		message.emit("Il faut être niveau %d pour manier %s." % [req, GameData.item_name(item_id)])
		return
	if not inventory.remove(item_id):
		return
	if equipment[slot] != "":
		inventory.add(equipment[slot])
	equipment[slot] = item_id
	message.emit("Équipé : %s." % GameData.item_name(item_id))
	_refresh_equipment()


func unequip(slot: String) -> void:
	if equipment.get(slot, "") == "":
		return
	inventory.add(equipment[slot])
	equipment[slot] = ""
	_refresh_equipment()


# --- Banque --------------------------------------------------------------------------

func is_near_bank() -> bool:
	for npc in get_tree().get_nodes_in_group("npcs"):
		if npc.role == "bank" and _flat_distance(npc.global_position) <= BANK_RANGE:
			return true
	return false


## Dépose des objets du sac dans le coffre (amount <= 0 : toute la pile).
func bank_weight() -> float:
	var total := 0.0
	for id in bank.items:
		total += GameData.item_weight(id) * int(bank.items[id])
	return total


func bank_capacity() -> float:
	return Content.BANK_CHEST_KG * bank_chests


func bank_slots() -> int:
	return Content.BANK_CHEST_SLOTS * bank_chests


func next_chest_cost() -> int:
	return -1 if bank_chests >= Content.BANK_CHEST_COSTS.size() else int(Content.BANK_CHEST_COSTS[bank_chests])


func buy_bank_chest() -> bool:
	var cost := next_chest_cost()
	if cost < 0:
		message.emit("Tu as déjà tous les coffres.")
		return false
	if not spend_silver(cost):
		return false
	bank_chests += 1
	message.emit("Nouveau coffre ! La banque garde maintenant %d emplacements et %d kg." % [bank_slots(), int(bank_capacity())])
	Sfx.play("level")
	bank.changed.emit()
	return true


func deposit(item_id: String, amount := 0) -> bool:
	if not is_near_bank():
		message.emit("Va voir Aldric à la banque pour ouvrir ton coffre.")
		return false
	var count := inventory.count(item_id) if amount <= 0 else mini(amount, inventory.count(item_id))
	if not bank.items.has(item_id) and bank.items.size() >= bank_slots():
		message.emit("Tes coffres sont pleins (%d emplacements). Achète un coffre de plus à la banque." % bank_slots())
		return false
	var each := GameData.item_weight(item_id)
	if each > 0.0:
		var room := int(floor((bank_capacity() - bank_weight()) / each + 0.0001))
		if room <= 0:
			message.emit("Tes coffres sont trop lourds (%d kg au plus). Achète un coffre de plus à la banque." % int(bank_capacity()))
			return false
		count = mini(count, room)
	if count <= 0 or not inventory.remove(item_id, count):
		return false
	bank.add(item_id, count)
	_on_deposit()
	return true


func withdraw(item_id: String, amount := 0) -> bool:
	if not is_near_bank():
		message.emit("Va voir Aldric à la banque pour ouvrir ton coffre.")
		return false
	var count := bank.count(item_id) if amount <= 0 else mini(amount, bank.count(item_id))
	if count <= 0 or not bank.remove(item_id, count):
		return false
	inventory.add(item_id, count)
	return true


# --- Niveaux et expérience -----------------------------------------------------------

func xp_needed() -> int:
	return GameData.xp_to_next(level)


func gain_xp(amount: int, from: Node = null) -> void:
	amount = roundi(amount * (1.0 + vip_bonus("xp")))
	gain_weapon_xp(roundi(amount * (1.0 + vip_bonus("weapon_xp"))))
	if amount <= 0 or level >= GameData.MAX_LEVEL:
		return
	xp += amount
	if from:
		FloatingText.spawn(from, "+%d XP" % amount, Color(0.75, 0.55, 1.0), 0.8)
	while level < GameData.MAX_LEVEL and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		_refresh_equipment()
		health.reset()
		_set_mana(max_mana)
		message.emit("Niveau %d ! Vie, mana et dégâts augmentent." % level)
		_celebrate()
		level_up.emit(level)
		_update_quests()
	xp_changed.emit(xp, xp_needed(), level)


# --- Armes de classe : niveau 1 à 100 -------------------------------------------------

## Arme de classe équipée ("" si aucune).
func active_weapon() -> String:
	var w: String = equipment.get("weapon", "")
	return w if w != "" and GameData.ITEMS.get(w, {}).has("weapon_skill") else ""


func weapon_level(id: String) -> int:
	return int(weapon_levels.get(id, {}).get("level", 1))


func weapon_xp(id: String) -> int:
	return int(weapon_levels.get(id, {}).get("xp", 0))


## Toutes les armes de classe que le héros possède (équipée, au sac ou au coffre).
func owns_weapon(id: String) -> bool:
	return equipment.get("weapon", "") == id or inventory.count(id) > 0 or bank.count(id) > 0


## L'arme équipée gagne autant d'expérience que le héros (même au niveau maximum du héros).
func gain_weapon_xp(amount: int) -> void:
	var w := active_weapon()
	if w == "" or amount <= 0:
		return
	var entry: Dictionary = weapon_levels.get(w, {"level": 1, "xp": 0})
	if int(entry["level"]) >= Arsenal.MAX_LEVEL:
		return
	var old_rank := Arsenal.rank(int(entry["level"]))
	entry["xp"] = int(entry["xp"]) + amount
	var gained := false
	while int(entry["level"]) < Arsenal.MAX_LEVEL and int(entry["xp"]) >= Arsenal.xp_to_next(int(entry["level"])):
		entry["xp"] = int(entry["xp"]) - Arsenal.xp_to_next(int(entry["level"]))
		entry["level"] = int(entry["level"]) + 1
		gained = true
	if int(entry["level"]) >= Arsenal.MAX_LEVEL:
		entry["xp"] = 0
	weapon_levels[w] = entry
	if gained:
		var lvl: int = entry["level"]
		var tint := Arsenal.color(w)
		FloatingText.spawn(self, "%s · niveau %d" % [GameData.item_name(w), lvl], tint.lightened(0.3), 1.3)
		message.emit("%s passe au niveau %d : +%d %% de dégâts." % [GameData.item_name(w), lvl, roundi((Arsenal.damage_mult(lvl) - 1.0) * 100)])
		if Arsenal.rank(lvl) > old_rank:
			message.emit("%s devient %s ! Sa compétence se recharge plus vite." % [GameData.item_name(w), Arsenal.rank_name(lvl).to_lower()])
			_celebrate_small(Arsenal.rank_color(lvl))
		_apply_weapon_glow()
		equipment_changed.emit()
	weapon_progress.emit(w)


## Modèle 3D de l'arme équipée : les armes de classe (sauf la première) ont leur propre .glb,
## monté sur le même squelette que le héros.
func _apply_weapon_model() -> void:
	var id := active_weapon()
	var scene: PackedScene = null
	if id != "" and Arsenal.index_of(id) > 0:
		if not _weapon_scenes.has(id):
			var path := "res://assets/models/weapons/%s.glb" % id
			_weapon_scenes[id] = load(path) if ResourceLoader.exists(path) else null
		scene = _weapon_scenes[id]
	var inst: Node = scene.instantiate() if scene else null
	for node in weapon_visuals:
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		if not _weapon_default.has(node.name):
			_weapon_default[node.name] = [mi.mesh, mi.skin]
		var mesh: Mesh = _weapon_default[node.name][0]
		var skin: Skin = _weapon_default[node.name][1]
		if inst:
			var src := inst.find_child(node.name, true, false) as MeshInstance3D
			if src:
				mesh = src.mesh
				skin = src.skin
		mi.mesh = mesh
		mi.skin = skin
	if inst:
		inst.free()
	_apply_weapon_glow()


const WEAPON_GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 1.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 2.2);
	ALBEDO = tint.rgb * (rim * 1.2 + 0.12) * strength * pulse;
}
"""


## Lueur de l'arme selon son rang (éveillée, héroïque, légendaire, mythique).
func _apply_weapon_glow() -> void:
	var w := active_weapon()
	var r := Arsenal.rank(weapon_level(w)) if w != "" else 0
	for node in weapon_visuals:
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		if r == 0:
			mi.material_overlay = null
			continue
		var mat := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = WEAPON_GLOW
		mat.shader = shader
		mat.set_shader_parameter("tint", Arsenal.color(w))
		mat.set_shader_parameter("strength", [0.0, 0.45, 0.8, 1.2, 1.8][r])
		mi.material_overlay = mat


# --- Quêtes ------------------------------------------------------------------------------

## Prend une quête (proposée par un PNJ, ou la quête de classe au début).
func accept_quest(quest_id: String) -> void:
	if not GameData.QUESTS.has(quest_id) or quests.has(quest_id):
		return
	quests[quest_id] = {"step": 0, "progress": 0, "state": "active"}
	message.emit("Nouvelle quête : %s." % GameData.QUESTS[quest_id]["title"])
	_update_quests()
	quests_changed.emit()


## Donne la quête de la classe (à la création du personnage).
func start_class_quest() -> void:
	var quest_id := "class_" + GameData.selected_hero
	if not quests.has(quest_id):
		accept_quest(quest_id)


func class_quest_id() -> String:
	return "class_" + GameData.selected_hero


func quest_state(quest_id: String) -> String:
	return quests.get(quest_id, {}).get("state", "")


## Étape en cours : {"text", "current", "target", "type"} ; vide si pas de quête ou terminée.
func quest_status(quest_id: String) -> Dictionary:
	if not quests.has(quest_id) or quests[quest_id]["state"] != "active":
		return {}
	var steps: Array = GameData.QUESTS[quest_id]["steps"]
	var step: Dictionary = steps[quests[quest_id]["step"]]
	return {"text": GameData.quest_step_text(step), "current": _step_progress(quest_id, step),
		"target": step.get("count", 1), "type": step["type"], "step": step}


## Quêtes à afficher (en cours puis à rendre), sans les quêtes terminées.
func tracked_quests() -> Array:
	var list: Array = []
	for quest_id in quests:
		if quests[quest_id]["state"] != "done":
			list.append(quest_id)
	list.sort_custom(func(a, b): return int(quests[a]["state"] == "ready") > int(quests[b]["state"] == "ready"))
	return list


## Quête que ce PNJ peut proposer maintenant ("" s'il n'en a pas).
func quest_to_offer(npc_name: String) -> String:
	for quest_id in GameData.QUESTS:
		var quest: Dictionary = GameData.QUESTS[quest_id]
		if quest["giver"] != npc_name or quests.has(quest_id) or quest.has("class"):
			continue
		if level < quest.get("level", 1):
			continue
		if quest.has("requires") and quest_state(quest["requires"]) != "done":
			continue
		return quest_id
	return ""


func quest_to_turn_in(npc_name: String) -> String:
	for quest_id in quests:
		if quests[quest_id]["state"] == "ready" and GameData.QUESTS[quest_id]["giver"] == npc_name:
			return quest_id
	return ""


## Marque au-dessus d'un PNJ : « ? » quête à rendre, « ! » quête à prendre ou arme à forger.
func npc_marker(npc_name: String) -> String:
	if quest_to_turn_in(npc_name) != "":
		return "?"
	if quest_to_offer(npc_name) != "":
		return "!"
	var cq := class_quest_id()
	if GameData.QUESTS.get(cq, {}).get("giver", "") == npc_name and quest_status(cq).get("type", "") == "craft":
		return "!"
	return ""


## Rend une quête terminée : reprend les objets demandés, donne l'expérience et les objets.
func turn_in_quest(quest_id: String) -> bool:
	if quest_state(quest_id) != "ready":
		return false
	var quest: Dictionary = GameData.QUESTS[quest_id]
	if quest.get("consume", false):
		for step in quest["steps"]:
			if step["type"] == "gather" and inventory.count(step["item"]) < step["count"]:
				quests[quest_id]["state"] = "active"
				_update_quests()
				message.emit("Il te manque : %s." % GameData.quest_step_text(step))
				return false
		for step in quest["steps"]:
			if step["type"] == "gather":
				inventory.remove(step["item"], step["count"])
	_finish_quest(quest_id)
	return true


func _finish_quest(quest_id: String) -> void:
	var quest: Dictionary = GameData.QUESTS[quest_id]
	quests[quest_id]["state"] = "done"
	var rewards: Dictionary = quest.get("rewards", {})
	var items: Dictionary = rewards.get("items", {})
	for id in items:
		inventory.add(id, items[id])
	if rewards.has("silver"):
		add_silver(int(rewards["silver"]))
	if rewards.has("mount"):
		give_mount(rewards["mount"])
	message.emit("Quête terminée : %s !" % quest["title"])
	if quest.has("weapon"):
		equip(quest["weapon"])
	_celebrate()
	quests_changed.emit()
	quest_finished.emit(quest_id)
	gain_xp(rewards.get("xp", 0), self)


func on_mob_killed(mob: Node) -> void:
	_count_step("kill", mob.get("mob_id"), 1)
	killed_mob.emit(mob)
	# Enchaîne sur un autre monstre qui nous attaque
	if _target == mob or _target == null:
		var next := _nearest_attacker(7.0)
		if next:
			interact(next)


func _on_crafted(item_id: String, amount: int) -> void:
	_count_step("craft", item_id, amount)


func _on_deposit() -> void:
	_count_step("deposit", "", 1)


## Fait avancer les étapes « kill », « craft », « deposit » qui correspondent.
func _count_step(kind: String, what: Variant, amount: int) -> void:
	var touched := false
	for quest_id in quests:
		var status := quest_status(quest_id)
		if status.get("type", "") != kind:
			continue
		var step: Dictionary = status["step"]
		var match_key: String = {"kill": "mob", "craft": "item"}.get(kind, "")
		if match_key != "" and step.get(match_key, "") != what:
			continue
		quests[quest_id]["progress"] += amount
		touched = true
	if touched:
		_update_quests()


func _step_progress(quest_id: String, step: Dictionary) -> int:
	var count: int = step.get("count", 1)
	match step["type"]:
		"gather":
			return mini(inventory.count(step["item"]), count)
		"reach":
			return 1 if current_zone.get("id", "") == step["zone"] else 0
	return mini(quests[quest_id]["progress"], count)


## Vérifie toutes les quêtes et passe aux étapes suivantes quand c'est fait.
func _update_quests() -> void:
	for quest_id in quests.keys():
		var guard := 0
		while quests[quest_id]["state"] == "active" and guard < 10:
			guard += 1
			var quest: Dictionary = GameData.QUESTS[quest_id]
			var steps: Array = quest["steps"]
			var step: Dictionary = steps[quests[quest_id]["step"]]
			if _step_progress(quest_id, step) < step.get("count", 1):
				break
			if quests[quest_id]["step"] < steps.size() - 1:
				quests[quest_id]["step"] += 1
				quests[quest_id]["progress"] = 0
				message.emit("%s : %s." % [quest["title"], GameData.quest_step_text(steps[quests[quest_id]["step"]])])
			elif quest.get("auto", false):
				_finish_quest(quest_id)
			else:
				quests[quest_id]["state"] = "ready"
				message.emit("%s : retourne voir %s." % [quest["title"], quest["giver"]])
	quests_changed.emit()


# --- Informations utiles pour l'interface ---

func can_craft(recipe_id: String) -> bool:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty():
		return false
	if level < int(recipe.get("level", 1)):
		return false
	var prof := Professions.for_station(recipe["station"])
	if prof != "" and not recipe.has("class") and not tier_unlocked(prof, GameData.item_tier(recipe["output"])):
		return false
	return is_near_station(recipe["station"]) and inventory.has_all(recipe["inputs"])


func is_near_station(kind: String) -> bool:
	for station in get_tree().get_nodes_in_group("crafting_stations"):
		if station.station_kind == kind and _flat_distance(station.global_position) <= station.interact_range + CRAFT_RANGE_BONUS:
			return true
	return false


## Atelier le plus proche à portée ("" si aucun).
func nearby_station() -> String:
	for station in get_tree().get_nodes_in_group("crafting_stations"):
		if _flat_distance(station.global_position) <= station.interact_range + CRAFT_RANGE_BONUS:
			return station.station_kind
	return ""


## Meilleur outil de ce type dans le sac ("" si aucun).
func best_tool(kind: String) -> String:
	for t in range(GameData.MAX_TIER, 0, -1):
		var id := "%s_%d" % [kind, t]
		if inventory.count(id) > 0:
			return id
	return ""


## Raison pour laquelle on ne peut pas récolter ("" si c'est possible).
func gather_problem(node: ResourceNode) -> String:
	var prof := Professions.for_family(node.family)
	if prof != "" and not tier_unlocked(prof, node.tier):
		return "Il faut %s T%d niveau %d pour récolter : %s (T%d)." % [Professions.LIST[prof]["name"],
			node.tier - 1, Professions.UNLOCK_LEVEL, node.display_name, node.tier]
	var tool_kind := node.tool_kind()
	if not node.needs_tool():
		return ""
	var tool := best_tool(tool_kind)
	var tool_tier := GameData.item_tier(tool) if tool != "" else 0
	if tool_tier >= node.tier:
		return ""
	var needed := "%s_%d" % [tool_kind, node.tier]
	return "%s demande : %s (T%d). Fabrique-la chez %s." % [node.display_name, GameData.item_name(needed), node.tier,
		"Nils" if tool_kind == "rod" else "Olaf"]


## État à sauvegarder.
func to_save() -> Dictionary:
	return {"inventory": inventory.items.duplicate(), "equipment": equipment.duplicate(), "quests": quests.duplicate(true),
		"bank": bank.items.duplicate(), "level": level, "xp": xp, "professions": professions.duplicate(true),
		"skill_choice": skill_choice.duplicate(), "silver": silver, "bank_chests": bank_chests, "mounts": mounts.duplicate(), "mount_id": mount_id,
		"advent": advent_opened.duplicate(), "skins": skins.duplicate(true), "active_skin": active_skin,
		"titles": titles.duplicate(true), "active_title": active_title, "gold": gold, "premium_until": premium_until, "vip_points": vip_points,
		"island_level": island_level, "garden_day": garden_day,
		"island_plots": island_plots.duplicate(true), "island_store": island_store.items.duplicate(),
		"gems": gems.duplicate(true), "gem_sockets": gem_sockets.duplicate(true), "tower_cleared": tower_cleared.duplicate(),
		"bought_packs": bought_packs.duplicate(), "weapon_levels": weapon_levels.duplicate(true), "auction": auction.duplicate(true)}


func load_save(data: Dictionary) -> void:
	auction = (data.get("auction", {}) as Dictionary).duplicate(true)
	var items: Dictionary = data.get("inventory", {})
	for id in items:
		if GameData.ITEMS.has(id):
			inventory.add(id, int(items[id]))
	var stored: Dictionary = data.get("bank", {})
	for id in stored:
		if GameData.ITEMS.has(id):
			bank.add(id, int(stored[id]))
	var gear: Dictionary = data.get("equipment", {})
	for slot in gear:
		if equipment.has(slot) and GameData.ITEMS.has(gear[slot]):
			equipment[slot] = gear[slot]
	level = clampi(int(data.get("level", 1)), 1, GameData.MAX_LEVEL)
	xp = int(data.get("xp", 0))
	weapon_levels = {}
	var wl: Dictionary = data.get("weapon_levels", {})
	for id in wl:
		if GameData.ITEMS.has(id) and wl[id] is Dictionary:
			weapon_levels[id] = {"level": clampi(int(wl[id].get("level", 1)), 1, Arsenal.MAX_LEVEL), "xp": maxi(0, int(wl[id].get("xp", 0)))}
	silver = maxi(0, int(data.get("silver", 0)))
	gold = maxi(0, int(data.get("gold", 0)))
	bank_chests = clampi(int(data.get("bank_chests", 1)), 1, Content.BANK_CHEST_COSTS.size())
	premium_until = int(data.get("premium_until", 0))
	vip_points = int(data.get("vip_points", 0))
	island_level = clampi(int(data.get("island_level", 0)), 0, Content.ISLAND_LEVELS.size())
	garden_day = str(data.get("garden_day", ""))
	island_plots = []
	for p in data.get("island_plots", []):
		if p is Dictionary:
			island_plots.append({"b": str(p.get("b", "")), "chests": int(p.get("chests", 0)), "beds": int(p.get("beds", 0)),
				"workers": (p.get("workers", []) as Array).duplicate(true), "crop": str(p.get("crop", "")), "planted": int(p.get("planted", 0))})
	island_store.items.clear()
	var isle_items: Dictionary = data.get("island_store", {})
	for id in isle_items:
		if GameData.ITEMS.has(id):
			island_store.items[id] = int(isle_items[id])
	gems = []
	gem_sockets = empty_gem_sockets()
	_gem_uid = 0
	for g in data.get("gems", []):
		if g is Dictionary and Content.GEMS.has(str(g.get("element", ""))):
			_gem_uid = maxi(_gem_uid, int(g.get("uid", 0)))
	var legacy_gems := false
	for g in data.get("gems", []):
		if g is Dictionary and Content.GEMS.has(str(g.get("element", ""))):
			var uid := int(g.get("uid", 0))
			if uid <= 0:
				_gem_uid += 1
				uid = _gem_uid
				legacy_gems = true
			gems.append({"uid": uid, "element": str(g["element"]), "size": "big" if str(g.get("size", "")) == "big" else "small",
				"level": clampi(int(g.get("level", 1)), 1, Content.GEM_MAX)})
	var saved_sockets = data.get("gem_sockets", {})
	if saved_sockets is Dictionary and not legacy_gems:
		for el in saved_sockets:
			if gem_sockets.has(el):
				var row: Array = saved_sockets[el]
				for i in mini(row.size(), 1 + Content.GEM_SMALL_SLOTS):
					var gem := gem_by_uid(int(row[i]))
					if not gem.is_empty() and gem["element"] == el and (gem["size"] == "big") == (i == 0) and not gem_equipped(int(row[i])):
						gem_sockets[el][i] = int(row[i])
	else:  # anciennes sauvegardes : on équipe tout ce qui rentre
		for g in gems:
			if _free_gem_slot(g["element"], g["size"]) >= 0:
				gem_sockets[g["element"]][_free_gem_slot(g["element"], g["size"])] = int(g["uid"])
	bought_packs = []
	for id in data.get("bought_packs", []):
		bought_packs.append(str(id))
	tower_cleared = []
	for id in data.get("tower_cleared", []):
		if Content.TOWER.has(id) and not tower_cleared.has(id):
			tower_cleared.append(id)
	mounts.clear()
	for id in data.get("mounts", []):
		if Content.MOUNTS.has(id) and not mounts.has(id):
			mounts.append(id)
	# Anciennes sauvegardes : les montures n'étaient pas encore des objets
	for id in mounts:
		var item: String = "mount_" + id
		if inventory.count(item) == 0 and bank.count(item) == 0 and equipment["mount"] != item:
			inventory.add(item)
	if equipment["mount"] == "" and mounts.has(str(data.get("mount_id", ""))):
		var legacy: String = "mount_" + str(data.get("mount_id", ""))
		if inventory.remove(legacy):
			equipment["mount"] = legacy
	skins.clear()
	var saved_skins: Dictionary = data.get("skins", {})
	for id in saved_skins:
		if Content.SKINS.has(id):
			skins[id] = _today(saved_skins[id])
	var saved_titles: Dictionary = data.get("titles", {})
	for id in saved_titles:
		if Content.TITLES.has(id):
			titles[id] = _today(saved_titles[id])
	if titles.is_empty():
		give_title("aventurier", {}, false)
	active_title = str(data.get("active_title", active_title))
	if not titles.has(active_title):
		active_title = "aventurier"
	var skin_id := str(data.get("active_skin", ""))
	if skins.has(skin_id) and skin_id != active_skin:
		wear_skin(skin_id)
	_update_nameplate()
	advent_opened.clear()
	for d in data.get("advent", []):
		advent_opened.append(int(d))
	var choice: Array = data.get("skill_choice", [0, 0, 0])
	for i in mini(3, choice.size()):
		skill_choice[i] = clampi(int(choice[i]), 0, 1)
	var saved_prof: Dictionary = data.get("professions", {})
	for id in saved_prof:
		if not Professions.LIST.has(id):
			continue
		var src: Dictionary = saved_prof[id]
		var entry := _prof_entry(id)
		if src.has("levels"):
			for t in mini(Professions.TIERS, src["levels"].size()):
				entry["levels"][t] = clampi(int(src["levels"][t]), 1, Professions.MAX_LEVEL)
				entry["xp"][t] = maxi(0, int(src.get("xp", [])[t]) if t < src.get("xp", []).size() else 0)
		else:  # ancienne sauvegarde (un seul niveau sur 40) : reportée sur le T1
			entry["levels"][0] = clampi(int(src.get("level", 1)) * 2, 1, Professions.MAX_LEVEL)
	var saved: Dictionary = data.get("quests", {})
	for quest_id in saved:
		if GameData.QUESTS.has(quest_id):
			var q: Dictionary = saved[quest_id]
			quests[quest_id] = {"step": int(q.get("step", 0)), "progress": int(q.get("progress", 0)), "state": str(q.get("state", "active"))}
	# Anciennes sauvegardes : une seule quête de classe
	var old: Dictionary = data.get("quest", {})
	if saved.is_empty() and old.get("id", "") == GameData.selected_hero:
		quests[class_quest_id()] = {"step": int(old.get("step", 0)), "progress": int(old.get("kills", 0)),
			"state": "done" if bool(old.get("done", false)) else "active"}
	_refresh_equipment()
	health.reset()
	_set_mana(max_mana)
	_update_quests()
	xp_changed.emit(xp, xp_needed(), level)


func get_damage() -> float:
	var weapon: String = equipment["weapon"]
	var value: float = BASE_DAMAGE + 0.8 * (level - 1) + (GameData.ITEMS[weapon].get("damage", 0.0) if weapon != "" else 0.0)
	if weapon != "" and GameData.ITEMS[weapon].has("weapon_skill"):
		value *= Arsenal.damage_mult(weapon_level(weapon))
	value *= 1.0 + passive("dmg") + buff_sum("dmg")
	var rage := passive("rage")
	if rage > 0.0:
		value *= 1.0 + rage * (1.0 - health.ratio())
	return value


## Attaque de base de la classe (clic gauche) : cadence, portée, projectile.
func attack_style() -> Dictionary:
	var style := ClassData.basic(GameData.selected_hero).duplicate()
	var w := active_weapon()
	if w != "" and style["projectile"] != "" and GameData.ITEMS[w].has("projectile"):
		style["projectile"] = GameData.ITEMS[w]["projectile"]
	if style["projectile"] != "":
		style["range"] += range_bonus()
	style["hit_delay"] = 0.2 if style["projectile"] != "" else 0.16
	return style


func is_dead() -> bool:
	return _dead


func is_rolling() -> bool:
	return _roll_time > 0.0


func is_dashing() -> bool:
	return not _dash.is_empty()


func is_invisible() -> bool:
	return _invisible > 0.0


## Les monstres ignorent un héros invisible ou immunisé (juste après s'être relevé).
func is_untargetable() -> bool:
	return _invisible > 0.0 or _immune > 0.0


func is_immune() -> bool:
	return _immune > 0.0


func down_time_left() -> float:
	return _down_time


## Durée au sol : 5 s, 3 s avec le VIP niveau 6.
func down_duration() -> float:
	return 3.0 if is_premium() and vip_level() >= 6 else DOWN_TIME


func take_damage(amount: float, source: Node = null) -> void:
	if _dead or god_mode:
		return
	if _immune > 0.0:
		FloatingText.spawn(self, "Immunisé", Color(1.0, 0.88, 0.45), 0.7)
		return
	if is_rolling() or is_dashing():
		FloatingText.spawn(self, "Esquive !", Color(0.8, 0.9, 1.0))
		return
	amount *= damage_taken_multiplier()
	_since_hurt = 0.0
	if is_instance_valid(mounted):
		dismount()
		message.emit("Tu es tombé de ta monture !")
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
		if absorbed > 0.0:
			FloatingText.spawn(self, "(%d)" % roundi(absorbed), Color(1.0, 0.9, 0.5), 0.8)
	# Repoussoir d'acier (Gardien) : riposte sur l'assaillant
	var riposte: Variant = passive_value("riposte")
	if riposte is Array and _riposte_cd <= 0.0 and source is Mob and _flat_distance((source as Mob).global_position) < 3.5:
		_riposte_cd = riposte[0]
		apply_hit(source, get_damage() * riposte[1], {"threat": 60}, global_position)
		FloatingText.spawn(self, "Riposte !", Color(0.95, 0.85, 0.45), 0.8)
	if amount <= 0.0:
		return
	health.damage(amount)
	FloatingText.spawn(self, "-%d" % roundi(amount), Color(1.0, 0.35, 0.3))
	_shake_camera(0.18)
	took_hit.emit(amount)
	Sfx.play("hurt", -3.0)
	if source is Mob and _target == null and _move_target == null and not is_crafting():
		interact(source)
	# Petit sursaut du modèle
	if hero:
		var tween := create_tween()
		tween.tween_property(hero, "scale", Vector3(1.08, 0.92, 1.08), 0.05)
		tween.tween_property(hero, "scale", Vector3.ONE, 0.12)


func receive_loot(loot: Dictionary) -> void:
	for id in loot:
		inventory.add(id, loot[id])
		FloatingText.spawn(self, "+%d %s" % [loot[id], GameData.item_name(id)], Color(1.0, 0.85, 0.3))
	message.emit("Butin : %s." % GameData.describe_inputs(loot))
	loot_received.emit(loot)


## Applique un coup sur un monstre : bonus des passifs, exécution, dos, critique, puis les effets
## (ralentir, enraciner, étourdir, peur, poison/saignement/brûlure, armure brisée, explosion, flèche qui traverse...).
## Les boss résistent aux contrôles (étourdissement, peur, recul) et aux ralentissements.
func apply_hit(mob: Node, damage: float, effects: Dictionary, from_point: Vector3) -> void:
	if not is_instance_valid(mob) or not mob.has_method("take_damage") or mob.is_dead():
		return
	var boss: bool = mob.is_boss()
	var base: float = effects.get("base", get_damage())
	var was_slowed: bool = mob.has_status("slow")
	if damage > 0.0:
		damage *= damage_vs(mob)
		if effects.has("execute"):
			var ex: Array = effects["execute"]
			if mob.health.ratio() < ex[0] or (effects.get("execute_mark", false) and mob.has_status("mark")):
				damage *= ex[1]
				FloatingText.spawn(mob, "Exécution !", Color(1.0, 0.35, 0.3), 0.9)
		if effects.has("back_mult") and _is_behind(mob):
			damage *= effects["back_mult"]
			FloatingText.spawn(mob, "Dans le dos !", Color(0.8, 0.5, 1.0), 0.8)
		var crit := randf() < crit_chance()
		if crit:
			damage *= crit_multiplier()
		mob.take_damage(damage, self, crit)
		if effects.has("lifesteal"):
			heal_self(damage * effects["lifesteal"] * (0.75 if boss else 1.0), Color(0.9, 0.2, 0.25), false)
		if crit:
			_shake_camera(0.2)
	if mob.is_dead():
		return
	var extend := passive("dot_extend")
	if effects.has("slow"):
		var slow: Array = effects["slow"]
		mob.apply_status("slow", slow[1] + extend, slow[0] * (0.45 if boss else 1.0), self)
	if effects.has("root_if_slowed") and was_slowed and not boss:
		mob.apply_status("root", effects["root_if_slowed"], 0.0, self)
		FloatingText.spawn(mob, "Enraciné !", Color(0.6, 0.9, 1.0), 0.8)
	if effects.has("splash_slow"):
		var splash: Array = effects["splash_slow"]
		for other in _mobs_in_radius(mob.global_position, splash[0]):
			if other != mob:
				other.apply_status("slow", splash[2] + extend, splash[1], self)
	if not boss:
		for kind in ["stun", "root", "fear"]:
			if effects.has(kind):
				mob.apply_status(kind, effects[kind], 0.0, self)
		if effects.has("knockback"):
			mob.knockback(mob.global_position - from_point, effects["knockback"])
	if effects.has("dot"):
		var dot: Array = effects["dot"]
		mob.apply_dot(dot[0], base * dot[1], dot[2] + (extend if dot[0] == "burn" else 0.0), int(dot[3]), self)
	for kind in ["armor_break", "weaken"]:
		if effects.has(kind):
			mob.apply_status(kind, effects[kind][1], effects[kind][0], self)
	if effects.has("threat"):
		mob.taunt(self, 0.0)
	if effects.has("explode"):
		var boom: Array = effects["explode"]
		_ring_effect(mob.global_position, boom[0], Color(1.0, 0.5, 0.2), 0.4)
		var splash_fx := {"base": base}
		if effects.has("dot"):
			splash_fx["dot"] = effects["dot"]
		for other in _mobs_in_radius(mob.global_position, boom[0]):
			if other != mob:
				apply_hit(other, base * boom[1], splash_fx, mob.global_position)
		_shake_camera(0.25)
	if effects.has("pierce"):
		var dir: Vector3 = mob.global_position - global_position
		dir.y = 0.0
		dir = dir.normalized()
		var best: Node = null
		for other in _mobs_in_radius(mob.global_position, 6.0):
			if other == mob:
				continue
			var rel: Vector3 = other.global_position - mob.global_position
			rel.y = 0.0
			var along := rel.dot(dir)
			if along > 0.0 and (rel - dir * along).length() < 1.3 and (best == null or along < (best.global_position - mob.global_position).dot(dir)):
				best = other
		if best:
			var second := {"base": base}
			if effects.has("armor_break"):
				second["armor_break"] = effects["armor_break"]
			apply_hit(best, base * effects["pierce"], second, mob.global_position)


# --- Boucle de jeu ---

func _physics_process(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_attack_anim_time = maxf(0.0, _attack_anim_time - delta)
	_work_anim_time = maxf(0.0, _work_anim_time - delta)
	_since_last_hit += delta
	_since_hurt += delta
	potion_cooldown = maxf(0.0, potion_cooldown - delta)
	roll_cooldown = maxf(0.0, roll_cooldown - delta)
	for key in skill_cooldowns:
		skill_cooldowns[key] = maxf(0.0, skill_cooldowns[key] - delta)
	_update_buffs(delta)
	if _dead:
		_update_down(delta)
		return
	_getup_time = maxf(0.0, _getup_time - delta)
	if _immune > 0.0:
		_immune -= delta
		if _immune <= 0.0:
			_end_immunity()
	if mana < max_mana:
		_set_mana(mana + MANA_REGEN * (1.0 + passive("mana_regen")) * delta)
	_update_regen(delta)
	_update_zone(delta)
	_update_crafting(delta)
	_update_pending_hit(delta)

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if is_dashing():
		horizontal = _update_dash(delta)
	elif is_rolling():
		_roll_time -= delta
		var t := 1.0 - _roll_time / ROLL_TIME
		horizontal = _roll_dir * ROLL_SPEED * (1.0 - 0.55 * t * t)
	else:
		var wanted := _desired_velocity(delta) if _getup_time <= 0.0 else Vector3.ZERO
		var rate := ACCELERATION if wanted.length() > horizontal.length() else DECELERATION
		horizontal = horizontal.move_toward(wanted, rate * delta)
		if horizontal.length() > 0.3 and _attack_anim_time <= 0.0:
			_face(global_position + horizontal, delta)
	horizontal += _push
	_push = _push.move_toward(Vector3.ZERO, 20.0 * delta)

	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if global_position.y < -10.0:
		global_position = spawn_position
	_update_animation(delta)


func _update_buffs(delta: float) -> void:
	_riposte_cd = maxf(0.0, _riposte_cd - delta)
	_hold = maxf(0.0, _hold - delta)
	if _invisible > 0.0:
		_invisible -= delta
		if _invisible <= 0.0:
			_refresh_buff_visual()
	if shield > 0.0:
		shield_time -= delta
		if shield_time <= 0.0:
			shield = 0.0
	if not _sanctuary.is_empty():
		_sanctuary["time"] -= delta
		_sanctuary["tick"] -= delta
		if _sanctuary["tick"] <= 0.0:
			_sanctuary["tick"] = 1.0
			if in_sanctuary() and not _dead:
				heal_self(_sanctuary["heal"], Color(1.0, 0.95, 0.55), false)
		if _sanctuary["time"] <= 0.0:
			if is_instance_valid(_sanctuary["node"]):
				_sanctuary["node"].queue_free()
			_sanctuary = {}
	if marked != null and (not is_instance_valid(marked) or marked.is_dead() or not marked.has_status("mark")):
		marked = null
	if buffs.is_empty():
		return
	var changed := false
	for id in buffs.keys():
		buffs[id]["time"] -= delta
		if buffs[id]["time"] <= 0.0:
			buffs.erase(id)
			changed = true
	if changed:
		_refresh_buff_visual()
		buffs_changed.emit()


func _update_zone(delta: float) -> void:
	_zone_timer -= delta
	if _zone_timer > 0.0:
		return
	_zone_timer = 0.4
	if in_dungeon != "":
		return
	var zone := GameData.zone_at(global_position)
	if zone.get("id", "") != current_zone.get("id", ""):
		var first := current_zone.is_empty()
		current_zone = zone
		zone_changed.emit(zone)
		if not first:
			_update_quests()


## Vitesse voulue selon la cible ou le point de destination (freine en arrivant).
func _desired_velocity(delta: float) -> Vector3:
	var destination: Variant = null
	if _target != null:
		if not _target_is_valid():
			var was_fighting := _target is Mob
			_clear_target()
			var next := _nearest_attacker(7.0)
			if next == null and was_fighting:
				next = _nearest_mob(5.5)  # on enchaîne sur le monstre le plus proche
			if next:
				_target = next
		elif _flat_distance(_target.global_position) > _reach(_target):
			_stop_gathering()
			destination = _target.global_position
		else:
			_face(_target.global_position, delta)
			_act_on_target(delta)
	elif _move_target != null:
		if _flat_distance(_move_target) < 0.25:
			_move_target = null
		else:
			destination = _move_target
	# On reste sur place pendant l'élan d'un coup, puis on peut bouger tout de suite.
	if destination == null or not _pending_hit.is_empty() or _hold > 0.0:
		return Vector3.ZERO
	var distance := _flat_distance(destination)
	var direction: Vector3 = _steer_point(destination, delta) - global_position
	direction.y = 0.0
	var speed := move_speed * speed_multiplier()
	if _target == null:
		speed = minf(speed, maxf(1.5, distance * 6.0))
	return direction.normalized() * speed


## Prochain point de passage vers goal, en suivant la carte de navigation si elle existe.
func _steer_point(goal: Vector3, delta: float) -> Vector3:
	_repath_timer -= delta
	if _repath_timer <= 0.0 or _flat_distance_between(goal, _path_goal) > 0.5:
		_repath_timer = 0.5
		_path_goal = goal
		var map := get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			_path = NavigationServer3D.map_get_path(map, global_position, goal, true)
		else:
			_path = PackedVector3Array()
		_path_index = 1 if _path.size() > 1 else 0
	if in_dungeon != "" and not Content.TOWER.has(in_dungeon) and in_dungeon != Content.TOWER_HALL:
		return goal  # pas de carte de navigation dans les arènes : on va tout droit
	if _path.is_empty():
		return goal
	while _path_index < _path.size() - 1 and _flat_distance(_path[_path_index]) < 0.4:
		_path_index += 1
	if _path_index >= _path.size() - 1:
		return goal  # dernier tronçon : on vise la vraie cible
	return _path[_path_index]


func _flat_distance_between(a: Vector3, b: Vector3) -> float:
	if b == Vector3.INF:
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


## Distance à laquelle on peut agir sur une cible (portée d'attaque pour les monstres).
func _reach(target: Node3D) -> float:
	if target is Mob:
		return maxf(target.interact_range, attack_style()["range"])
	return target.interact_range


## L'arme s'affiche si une arme est équipée ; la pièce de main gauche (bouclier, orbe de mana,
## reliquaire, carquois, brassard) si un objet est équipé en main gauche. Tout se range pendant la récolte.
func _refresh_weapon_visibility() -> void:
	for node in weapon_visuals:
		var shown: bool = equipment["weapon"] != ""
		if node.name == "Offhand":
			shown = equipment["offhand"] != "" or (GameData.selected_hero == "assassin" and equipment["weapon"] != "")
		node.visible = shown and _gather_family == ""


func _load_hero(id: String) -> void:
	GameData.apply_class_gear(id)
	var scene := load(GameData.hero_model_path(id)) as PackedScene
	if scene == null:
		scene = load(GameData.hero_model_path("gardien"))
	hero = scene.instantiate()
	hero.name = "Hero"
	model.add_child(hero)
	weapon_visuals.clear()
	_weapon_default.clear()
	for part in ["Weapon", "Offhand"]:
		var node := hero.find_child(part, true, false) as Node3D
		if node:
			weapon_visuals.append(node)
	tool_visuals.clear()
	for tool_name in ["hatchet", "pickaxe", "sickle", "knife", "rod"]:
		var node := hero.find_child("Tool_" + tool_name, true, false) as Node3D
		if node:
			node.visible = false
			tool_visuals[tool_name] = node
	anim = hero.find_child("AnimationPlayer", true, false)
	_build_down_animations()
	if anim:
		for anim_name in ["chop", "mine", "harvest", "skin", "fish"]:
			if anim.has_animation(anim_name):
				anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR


func _set_mana(value: float) -> void:
	mana = clampf(value, 0.0, max_mana)
	mana_changed.emit(mana, max_mana)


func _update_crafting(delta: float) -> void:
	if _crafting.is_empty():
		return
	var recipe := GameData.get_recipe(_crafting["recipe"])
	if not can_craft(_crafting["recipe"]):
		cancel_craft()
		return
	var prof := Professions.for_station(recipe["station"])
	_crafting["elapsed"] += delta * (Professions.speed_bonus(profession_level(prof, GameData.item_tier(recipe["output"]))) if prof != "" else 1.0)
	_work_anim_time = 0.2
	craft_progress.emit(_crafting["elapsed"] / recipe["time"])
	if _crafting["elapsed"] >= recipe["time"]:
		_crafting["left"] -= 1
		_crafting["elapsed"] = 0.0
		var recipe_id: String = _crafting["recipe"]
		if _crafting["left"] <= 0:
			cancel_craft()
		craft(recipe_id)
		FloatingText.spawn(self, "+%d %s" % [recipe["amount"], GameData.item_name(recipe["output"])], Color(1.0, 0.85, 0.3))


func _update_animation(delta: float) -> void:
	if anim == null:
		return
	# Le corps penche un peu vers l'avant quand on court.
	var ratio := Vector2(velocity.x, velocity.z).length() / BASE_SPEED
	if _getup_time > 0.0:
		return  # on se relève : l'animation et la bascule du corps se jouent jusqu'au bout
	if hero and not is_rolling():
		hero.rotation.x = lerpf(hero.rotation.x, -0.08 * minf(ratio, 1.3), minf(1.0, delta * 8.0))
		# On penche dans les virages, comme en vrai quand on court.
		_turn_rate = move_toward(_turn_rate, 0.0, delta * 12.0)
		var lean := clampf(_turn_rate * 0.035, -0.2, 0.2) * minf(ratio, 1.0)
		hero.rotation.z = lerpf(hero.rotation.z, lean, minf(1.0, delta * 9.0))
	# Bouffées de neige sous les pas quand on court
	if ratio > 0.55 and is_on_floor() and not is_instance_valid(mounted) and not is_rolling():
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.32 / clampf(ratio, 0.8, 1.6)
			CombatFx.dust(self, global_position, 4, 0.7)
	elif is_instance_valid(mounted) and ratio > 0.5:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.22
			CombatFx.dust(self, global_position - model.global_transform.basis.z * -0.6, 6, 1.0)
	if is_instance_valid(mounted):
		hero.rotation.x = 0.0
		mounted.animate(ratio, delta)
		hero.position = mounted.rider_offset()
		if anim.current_animation != "ride" and anim.has_animation("ride"):
			anim.play("ride", 0.15)
		anim.speed_scale = 1.0 + ratio * 0.6
		return
	if is_rolling() or is_dashing() or _attack_anim_time > 0.0:
		return  # l'animation de roulade ou de coup se joue jusqu'au bout
	var wanted := "idle"
	var speed := 1.0
	if ratio > 0.15:
		wanted = "run"
		speed = clampf(ratio, 0.6, 1.4)
	elif _is_gathering:
		wanted = _gather_anim() if anim.has_animation(_gather_anim()) else "work"
		speed = 1.1 if wanted != "fish" else 1.0
	elif _work_anim_time > 0.0:
		wanted = "work"
		speed = 1.3
	if anim.current_animation != wanted:
		anim.play(wanted, 0.12)
	anim.speed_scale = speed


func _act_on_target(delta: float) -> void:
	if is_instance_valid(mounted) and (_target is ResourceNode or _target is Mob or _target is Carcass):
		dismount()
	if _target is ResourceNode:
		_gather(_target as ResourceNode, delta)
	elif _target is Mob:
		if _attack_timer <= 0.0 and _pending_hit.is_empty():
			_attack(_target as Mob)
	elif _target is Workbench:
		station_opened.emit((_target as Workbench).station_kind)
		_clear_target()
	elif _target is Npc:
		(_target as Npc).talk(self)
		_clear_target()
	elif _target is Portal:
		portal_used.emit(_target)
		Sfx.play("portal")
		_clear_target()


func _gather(node: ResourceNode, delta: float) -> void:
	if _gather_checked != node:
		var problem := gather_problem(node)
		if problem != "":
			message.emit(problem)
			FloatingText.spawn(self, "Outil requis", Color(1.0, 0.5, 0.4), 0.8)
			_clear_target()
			return
		_gather_checked = node
	var tool := best_tool(node.tool_kind()) if node.tool_kind() != "" else ""
	var speed: float = GameData.ITEMS[tool]["gather_speed"] if tool != "" else 1.0
	var prof := Professions.for_family(node.family)
	var prof_level := profession_level(prof, node.tier) if prof != "" else 1
	var duration := node.gather_time * (1.0 + 0.25 * (node.tier - 1)) / speed / Professions.speed_bonus(prof_level) / (1.0 + vip_bonus("gather"))
	if not _is_gathering:
		_set_gather_family(node.family if node.family != "" else "berries")
	_is_gathering = true
	_gather_elapsed += delta
	gather_progress.emit(_gather_elapsed / duration)
	if _gather_elapsed >= duration:
		_gather_elapsed = 0.0
		var amount := node.gather()
		if randf() < Professions.double_chance(prof_level):
			amount *= 2
			FloatingText.spawn(self, "Récolte double !", Color(1.0, 0.85, 0.3), 0.9)
		inventory.add(node.item_id, amount)
		FloatingText.spawn(self, "+%d %s" % [amount, GameData.item_name(node.item_id)], Color(0.6, 1.0, 0.6))
		gain_xp(2 + 2 * node.tier)
		if prof != "":
			gain_profession_xp(prof, 6 + 6 * node.tier, node.tier)
		if not node.can_gather():
			message.emit("%s épuisé." % node.display_name)


## Attaque de base sans cible (Maj + clic, touche X, ou A à la manette) : vers le point visé.
## S'il y a un monstre tout près du point, on l'attaque normalement.
func attack_at(point: Vector3) -> void:
	if _dead or is_dashing() or _getup_time > 0.0 or _attack_timer > 0.0 or not _pending_hit.is_empty():
		return
	dismount()
	cancel_craft()
	_stop_gathering()
	var style := attack_style()
	var best: Mob = null
	var best_d := 2.2
	for m in _mobs_in_radius(point, 2.2):
		var d: float = _flat_distance(m.global_position) if style["projectile"] == "" else (m.global_position - point).length()
		if style["projectile"] == "" and d > _reach(m) + 1.0:
			continue
		if d < best_d or style["projectile"] != "":
			best_d = d
			best = m
	if best:
		_target = best
		_attack(best)
		return
	_move_target = null
	velocity = Vector3.ZERO
	face_now(point)
	_attack(null, point)


## Monstres vivants devant le héros (dans un cône vers le point), à portée.
func mobs_in_front(point: Vector3, reach: float) -> Array:
	var dir := point - global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = -model.global_basis.z
	dir = dir.normalized()
	var out := []
	for m in _mobs_in_radius(global_position, reach):
		var to: Vector3 = m.global_position - global_position
		to.y = 0.0
		if to.length() < 0.6 or to.normalized().dot(dir) > 0.35:
			out.append(m)
	return out


## Coup d'arme dans le vide (traînée) vers le point visé.
func swing_free(point: Vector3, _reach_len: float, color: Color, power: bool) -> void:
	var dir := point - global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = -model.global_basis.z
	CombatFx.swing(self, dir.normalized() * 1.5, color, power)


## Lance une attaque de base : animation, puis le coup (ou le projectile) part un peu après.
func _attack(mob: Mob, free_point: Variant = null) -> void:
	var style := attack_style()
	_combo = (_combo + 1) % 3 if _since_last_hit < COMBO_WINDOW else 0
	var power := _combo == 2  # 3e coup de l'enchaînement : plus fort
	var damage: float = get_damage() * style["power"] * (1.25 if power else 1.0)
	var effects := {"base": get_damage()}
	if GameData.selected_hero == "gardien":
		effects["threat"] = 25
	var w := active_weapon()
	if w != "":
		effects.merge(GameData.ITEMS[w].get("basic_fx", {}).duplicate(true))
	_break_camouflage()
	_end_immunity()
	_attack_timer = style["cooldown"] * 0.85 / attack_speed()  # rythme plus vif
	_pending_hit = {"target": mob, "time": style["hit_delay"], "damage": damage, "power": power, "effects": effects,
		"point": free_point}
	_play_attack_anim("attack1" if _combo != 1 else "attack2")
	if style["projectile"] == "":
		# Petit pas en avant pendant le coup
		_push = -model.global_basis.z * 2.2


func _play_attack_anim(anim_name: String) -> void:
	if anim and anim.has_animation(anim_name):
		anim.play(anim_name, 0.06)
		anim.seek(0.0, true)
		anim.speed_scale = 1.6
		_attack_anim_time = anim.get_animation(anim_name).length / 1.6 * 0.62
	else:
		_attack_anim_time = 0.45


func _update_pending_hit(delta: float) -> void:
	if _pending_hit.is_empty():
		return
	_pending_hit["time"] -= delta
	if _pending_hit["time"] > 0.0:
		return
	var mob: Mob = _pending_hit["target"]
	var damage: float = _pending_hit["damage"]
	var power: bool = _pending_hit["power"]
	var effects: Dictionary = _pending_hit["effects"]
	var free_point: Variant = _pending_hit.get("point")
	_pending_hit = {}
	_since_last_hit = 0.0
	if mob == null and free_point is Vector3:
		_free_hit(free_point, damage, power, effects)
		return
	if not is_instance_valid(mob) or mob.is_dead():
		return
	var style := attack_style()
	if style["projectile"] != "":
		var hand := global_position + Vector3(0, 1.3, 0) - model.global_basis.z * 0.5
		Projectile.launch(get_parent(), hand, mob, self, damage, style["projectile"], effects)
		return
	if _flat_distance(mob.global_position) > _reach(mob) + 0.8:
		return  # la cible s'est éloignée : coup dans le vide
	effects["knockback"] = maxf(float(effects.get("knockback", 0.0)), style.get("knockback", 3.0)) * (1.8 if power else 1.0)
	CombatFx.swing(self, mob.global_position - global_position, Color(1.0, 0.8, 0.45) if power else Color(1.0, 0.95, 0.85), power)
	apply_hit(mob, damage, effects, global_position)
	_shake_camera(0.1 if not power else 0.22)
	if power:
		FloatingText.spawn(mob, "Coup puissant !", Color(1.0, 0.6, 0.2), 0.8)


## Coup de base dans le vide : projectile tout droit, ou coup en arc qui touche ce qui est devant.
func _free_hit(point: Vector3, damage: float, power: bool, effects: Dictionary) -> void:
	var style := attack_style()
	if style["projectile"] != "":
		var dir := point - global_position
		dir.y = 0.0
		if dir.length() < 0.5:
			dir = -model.global_basis.z
		var dest := global_position + dir.normalized() * float(style["range"])
		var hand := global_position + Vector3(0, 1.3, 0) - model.global_basis.z * 0.5
		Projectile.launch_free(get_parent(), hand, dest, self, damage, style["projectile"], effects)
		return
	var reach := 2.6
	effects["knockback"] = maxf(float(effects.get("knockback", 0.0)), style.get("knockback", 3.0)) * (1.8 if power else 1.0)
	swing_free(point, reach, Color(1.0, 0.8, 0.45) if power else Color(1.0, 0.95, 0.85), power)
	var touched := false
	for m in mobs_in_front(point, reach):
		apply_hit(m, damage, effects.duplicate(), global_position)
		touched = true
	if touched:
		_shake_camera(0.1 if not power else 0.22)


func _update_dash(delta: float) -> Vector3:
	var skill: Dictionary = _dash["skill"]
	_dash["time"] -= delta
	if skill.get("leap", false) and hero:
		var t: float = 1.0 - _dash["time"] / _dash["total"]
		hero.position.y = sin(clampf(t, 0.0, 1.0) * PI) * 1.4
	var velocity_out: Vector3 = _dash["dir"] * _dash["speed"]
	if _dash["time"] <= 0.0:
		if hero:
			hero.position.y = 0.0
		if skill.has("radius") and skill["kind"] == "charge":
			_ring_effect(global_position, skill["radius"], skill["color"])
			for mob in _mobs_in_radius(global_position, skill["radius"]):
				hit_with(mob, skill, skill.get("power", 0.0))
			_shake_camera(0.3)
			_play_attack_anim("attack2")
		_dash = {}
		velocity_out *= 0.2
	return velocity_out


func _mobs_in_radius(center: Vector3, radius: float) -> Array:
	var list: Array = []
	for mob in get_tree().get_nodes_in_group("mobs"):
		if mob.is_dead():
			continue
		var d := Vector2(mob.global_position.x - center.x, mob.global_position.z - center.z).length()
		if d <= radius + 0.4:
			list.append(mob)
	return list


func _nearest_attacker(radius: float) -> Mob:
	var best: Mob = null
	for mob in _mobs_in_radius(global_position, radius):
		if mob.is_targeting(self) and (best == null or _flat_distance(mob.global_position) < _flat_distance(best.global_position)):
			best = mob
	return best


func _nearest_mob(radius: float) -> Mob:
	var best: Mob = null
	for mob in _mobs_in_radius(global_position, radius):
		if best == null or _flat_distance(mob.global_position) < _flat_distance(best.global_position):
			best = mob
	return best


func _target_is_valid() -> bool:
	if not is_instance_valid(_target):
		return false
	if _target is ResourceNode:
		return (_target as ResourceNode).can_gather()
	if _target is Mob:
		return not (_target as Mob).is_dead()
	return true


func _clear_target() -> void:
	_target = null
	_gather_checked = null
	_stop_gathering()


func _stop_gathering() -> void:
	if _is_gathering:
		_is_gathering = false
		_gather_elapsed = 0.0
		gather_progress.emit(-1.0)
		_set_gather_family("")


## Sort l'outil de la ressource (et range l'arme) pendant la récolte ; "" range tout.
func _set_gather_family(family: String) -> void:
	_gather_family = family
	var tool_name: String = {"wood": "hatchet", "stone": "pickaxe", "fiber": "sickle", "hide": "knife", "fish": "rod"}.get(family, "")
	for key in tool_visuals:
		tool_visuals[key].visible = key == tool_name
	_refresh_weapon_visibility()


## Animation de récolte selon la ressource.
func _gather_anim() -> String:
	return {"wood": "chop", "stone": "mine", "fiber": "harvest", "berries": "harvest", "hide": "skin", "fish": "fish"}.get(_gather_family, "work")


func _face(point: Vector3, delta: float) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length() < 0.01:
		return
	var yaw := atan2(-direction.x, -direction.z)
	var before := model.rotation.y
	model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, delta * TURN_SPEED))
	if delta > 0.0:
		_turn_rate = lerpf(_turn_rate, angle_difference(before, model.rotation.y) / delta, minf(1.0, delta * 10.0))


func _face_now(point: Vector3) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length() > 0.01:
		model.rotation.y = atan2(-direction.x, -direction.z)


func _flat_distance(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()


func _shake_camera(amount: float) -> void:
	var rig := get_viewport().get_camera_3d()
	if rig and rig.get_parent().has_method("shake"):
		rig.get_parent().shake(amount)


# --- Effets visuels ---

## Anneau lumineux au sol qui s'agrandit (zones des compétences).
func _ring_effect(center: Vector3, radius: float, color: Color, duration := 0.45) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color, 0.85)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(ring)
	ring.global_position = Vector3(center.x, 0.08, center.z)
	ring.scale = Vector3(0.2, 0.3, 0.2)
	var tween := ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(radius, 0.3, radius), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration).set_delay(duration * 0.4)
	tween.chain().tween_callback(ring.queue_free)


## Lueur sur l'arme quand une compétence renforce le prochain coup.
func _glow_weapon(color: Color) -> void:
	for node in weapon_visuals:
		for mesh in node.find_children("*", "MeshInstance3D", true, true) + ([node] if node is MeshInstance3D else []):
			var mi := mesh as MeshInstance3D
			if color.a <= 0.0:
				mi.material_overlay = null
				continue
			var overlay := StandardMaterial3D.new()
			overlay.albedo_color = Color(color, 0.45)
			overlay.emission_enabled = true
			overlay.emission = color
			overlay.emission_energy_multiplier = 2.0
			overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mi.material_overlay = overlay
	if color.a <= 0.0:
		_apply_weapon_glow()


func _refresh_buff_visual() -> void:
	if hero == null:
		return
	for mesh in hero.find_children("*", "MeshInstance3D", true, false):
		(mesh as GeometryInstance3D).transparency = 0.65 if is_invisible() else 0.0
	var aura := model.get_node_or_null("Aura") as MeshInstance3D
	var color := Color(0, 0, 0, 0)
	for id in buffs:
		if buffs[id].has("color"):
			color = buffs[id]["color"]
	if color.a <= 0.0:
		if aura:
			aura.queue_free()
		return
	if aura == null:
		aura = MeshInstance3D.new()
		aura.name = "Aura"
		var disc := CylinderMesh.new()
		disc.top_radius = 0.9
		disc.bottom_radius = 0.9
		disc.height = 0.02
		aura.mesh = disc
		aura.position.y = 0.05
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(aura)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color, 0.35)
	mat.emission_enabled = true
	mat.emission = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	(aura.mesh as CylinderMesh).material = mat


func _snow_puff(strength: float) -> void:
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.emitting = true
	puff.amount = int(20 * strength) + 4
	puff.lifetime = 0.6
	puff.explosiveness = 0.9
	puff.direction = Vector3.UP
	puff.spread = 80.0
	puff.initial_velocity_min = 1.0
	puff.initial_velocity_max = 2.5
	puff.gravity = Vector3(0, -3, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	mesh.material = mat
	puff.mesh = mesh
	get_parent().add_child(puff)
	puff.global_position = global_position + Vector3(0, 0.1, 0)
	get_tree().create_timer(1.2).timeout.connect(puff.queue_free)


func _celebrate_small(color: Color) -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.emitting = true
	sparks.amount = 24
	sparks.lifetime = 0.9
	sparks.explosiveness = 0.6
	sparks.direction = Vector3.UP
	sparks.spread = 40.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 3.0
	sparks.gravity = Vector3(0, 0.5, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.07
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mesh.material = mat
	sparks.mesh = mesh
	add_child(sparks)
	sparks.position = Vector3(0, 0.6, 0)
	get_tree().create_timer(1.5).timeout.connect(sparks.queue_free)


func _celebrate() -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.emitting = true
	sparks.amount = 60
	sparks.lifetime = 1.4
	sparks.explosiveness = 0.8
	sparks.direction = Vector3.UP
	sparks.spread = 50.0
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 6.0
	sparks.gravity = Vector3(0, -5, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.75, 0.25)
	mat.emission_energy_multiplier = 2.0
	mesh.material = mat
	sparks.mesh = mesh
	add_child(sparks)
	sparks.position = Vector3(0, 1.2, 0)
	get_tree().create_timer(2.0).timeout.connect(sparks.queue_free)
	if anim and anim.has_animation("select") and _target == null:
		anim.play("select", 0.2)
		_attack_anim_time = 1.2


func _refresh_equipment() -> void:
	var bonus := 0.0
	var speed := 0.0
	for slot in equipment:
		if equipment[slot] != "":
			bonus += GameData.ITEMS[equipment[slot]].get("max_health", 0.0)
			speed += GameData.ITEMS[equipment[slot]].get("speed", 0.0)
	health.set_max((BASE_MAX_HEALTH + 8.0 * (level - 1) + bonus) * (1.0 + passive("max_hp")))
	max_mana = BASE_MAX_MANA + 4.0 * (level - 1) + gem_bonus("mana")
	_set_mana(mana)
	move_speed = BASE_SPEED + speed
	var new_mount: String = GameData.ITEMS[equipment["mount"]]["mount"] if equipment["mount"] != "" else ""
	if new_mount != mount_id:
		dismount()
		mount_id = new_mount
		mounts_changed.emit()
	load_changed.emit()
	_refresh_weapon_visibility()
	_apply_weapon_model()
	equipment_changed.emit()


func _on_died() -> void:
	dismount()
	_dead = true
	_clear_target()
	_move_target = null
	_dash = {}
	_pending_hit = {}
	_roll_time = 0.0
	buffs.clear()
	shield = 0.0
	velocity = Vector3.ZERO
	cancel_craft()
	_stop_gathering()
	_end_immunity()
	_down_total = down_duration()
	_down_time = _down_total
	_play_fall()
	message.emit("Tu es à terre... tu te relèves dans %d secondes." % roundi(_down_total))
	downed.emit(_down_total)


## À terre : la vie remonte doucement, puis on se relève sur place.
func _update_down(delta: float) -> void:
	if _down_time <= 0.0:
		return
	_down_time -= delta
	var t := clampf(1.0 - _down_time / _down_total, 0.0, 1.0)
	health.current = maxf(health.current, health.max_health * t * t)
	health.changed.emit(health.current, health.max_health)
	if _down_time <= 0.0:
		_revive()


func _revive() -> void:
	_dead = false
	_down_time = 0.0
	health.reset()
	_set_mana(max_mana)
	_immune = IMMUNE_MAX
	_getup_time = 1.0
	_attack_anim_time = 1.0
	_play_getup()
	_show_immunity(true)
	CombatFx._shock_ring(get_parent(), global_position + Vector3(0, 0.15, 0), Color(1.0, 0.85, 0.45), 4.0, 0.6, true)
	FloatingText.spawn(self, "Relevé !", Color(1.0, 0.88, 0.45), 1.2)
	message.emit("Tu te relèves ! Immunisé jusqu'à ta prochaine attaque.")
	Sfx.play("level", -6.0)
	revived.emit()


func _end_immunity() -> void:
	if _immune <= 0.0 and not is_instance_valid(_immune_bubble):
		return
	var had := _immune > 0.0
	_immune = 0.0
	_show_immunity(false)
	if had and not _dead:
		FloatingText.spawn(self, "Fin de l'immunité", Color(0.9, 0.8, 0.6), 0.8)
	buffs_changed.emit()


const IMMUNE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.45, 1.0);
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float bands = 0.5 + 0.5 * sin(UV.y * 40.0 - TIME * 3.0);
	ALBEDO = tint.rgb * (rim * 0.9 + bands * rim * 0.4 + 0.03);
}
"""


## Bulle dorée autour du héros tant qu'il est immunisé.
func _show_immunity(on: bool) -> void:
	if on:
		if not is_instance_valid(_immune_bubble):
			_immune_bubble = MeshInstance3D.new()
			_immune_bubble.name = "ImmuneBubble"
			var sphere := SphereMesh.new()
			sphere.radius = 1.0
			sphere.height = 2.2
			sphere.radial_segments = 24
			sphere.rings = 12
			_immune_bubble.mesh = sphere
			var mat := ShaderMaterial.new()
			var shader := Shader.new()
			shader.code = IMMUNE_SHADER
			mat.shader = shader
			_immune_bubble.material_override = mat
			_immune_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_immune_bubble.position.y = 1.0
			add_child(_immune_bubble)
		_immune_bubble.scale = Vector3.ONE * 0.2
		create_tween().tween_property(_immune_bubble, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		buffs_changed.emit()
	elif is_instance_valid(_immune_bubble):
		var bubble := _immune_bubble
		_immune_bubble = null
		var tween := create_tween()
		tween.tween_property(bubble, "scale", Vector3.ONE * 1.4, 0.25)
		tween.parallel().tween_property(bubble, "transparency", 1.0, 0.25)
		tween.tween_callback(bubble.queue_free)


## Hors combat (5 s sans coup donné ni reçu) : la vie remonte, de plus en plus vite.
func _update_regen(delta: float) -> void:
	if health.current >= health.max_health or god_mode:
		_regen_shown = 0.0
		return
	var calm := minf(_since_hurt, _since_last_hit)
	if calm < REGEN_DELAY or _target is Mob:
		_regen_shown = 0.0
		return
	var rate := 0.03 + 0.05 * clampf((calm - REGEN_DELAY) / 4.0, 0.0, 1.0)  # 3 % puis 8 % de la vie par seconde
	if is_premium() and vip_level() >= 3:
		rate *= 1.5
	var amount := health.max_health * rate * delta
	health.heal(amount)
	_regen_shown += amount
	if _regen_shown >= health.max_health * 0.06:
		FloatingText.spawn(self, "+%d" % roundi(_regen_shown), Color(0.45, 1.0, 0.55), 0.7)
		_regen_shown = 0.0


# --- Animations « à terre » et « se relever » (construites sur le squelette du héros) ----------

const DOWN_POSES := [
	[0.0, {}, 0.0],
	[0.18, {"spine": [["X", 16]], "head": [["X", 28]], "thigh.L": [["X", 28]], "thigh.R": [["X", 6]], "shin.L": [["X", -40]],
		"shin.R": [["X", -12]], "upper_arm.L": [["X", 55], ["Y", -25]], "upper_arm.R": [["X", 50], ["Y", 25]],
		"forearm.L": [["X", 55]], "forearm.R": [["X", 50]], "cape": [["X", -25]]}, -0.1],
	[0.5, {"spine": [["X", 8]], "head": [["X", -22]], "thigh.L": [["X", 40]], "thigh.R": [["X", 30]], "shin.L": [["X", -35]],
		"shin.R": [["X", -25]], "upper_arm.L": [["X", 70], ["Y", -60]], "upper_arm.R": [["X", 65], ["Y", 60]],
		"forearm.L": [["X", 40]], "forearm.R": [["X", 45]], "cape": [["X", -10]]}, -0.04],
	[0.66, {"spine": [["X", -4]], "head": [["X", 34]], "thigh.L": [["X", 24]], "thigh.R": [["X", 14]], "shin.L": [["X", -20]],
		"shin.R": [["X", -10]], "upper_arm.L": [["X", 25], ["Y", -85]], "upper_arm.R": [["X", 20], ["Y", 85]],
		"forearm.L": [["X", 20]], "forearm.R": [["X", 25]], "cape": [["X", 5]]}, 0.0],
	[0.9, {"spine": [["X", 3]], "head": [["X", 22], ["Z", 28]], "thigh.L": [["X", 34]], "thigh.R": [["X", 8], ["Z", 8]],
		"shin.L": [["X", -55]], "shin.R": [["X", -8]], "upper_arm.L": [["X", 12], ["Y", -78]], "upper_arm.R": [["X", 40], ["Y", 62]],
		"forearm.L": [["X", 30]], "forearm.R": [["X", 75]], "cape": [["X", 2]]}, 0.0],
]
const GETUP_POSES := [
	[0.0, {"spine": [["X", 3]], "head": [["X", 22], ["Z", 28]], "thigh.L": [["X", 34]], "thigh.R": [["X", 8], ["Z", 8]],
		"shin.L": [["X", -55]], "shin.R": [["X", -8]], "upper_arm.L": [["X", 12], ["Y", -78]], "upper_arm.R": [["X", 40], ["Y", 62]],
		"forearm.L": [["X", 30]], "forearm.R": [["X", 75]], "cape": [["X", 2]]}, 0.0],
	[0.3, {"spine": [["X", -30]], "head": [["X", -10]], "thigh.L": [["X", 95]], "thigh.R": [["X", 70]], "shin.L": [["X", -120]],
		"shin.R": [["X", -90]], "upper_arm.L": [["X", -35], ["Y", -20]], "upper_arm.R": [["X", -35], ["Y", 20]],
		"forearm.L": [["X", 10]], "forearm.R": [["X", 10]], "cape": [["X", -30]]}, -0.2],
	[0.62, {"spine": [["X", -28]], "head": [["X", -6]], "thigh.L": [["X", 95]], "thigh.R": [["X", 85]], "shin.L": [["X", -125]],
		"shin.R": [["X", -115]], "upper_arm.L": [["X", 30], ["Y", -15]], "upper_arm.R": [["X", 35], ["Y", 15]],
		"forearm.L": [["X", 40]], "forearm.R": [["X", 40]], "cape": [["X", -25]]}, -0.45],
	[0.85, {"spine": [["X", 6]], "head": [["X", 6]], "thigh.L": [["X", 14]], "thigh.R": [["X", 10]], "shin.L": [["X", -16]],
		"shin.R": [["X", -12]], "upper_arm.L": [["X", 20], ["Y", -30]], "upper_arm.R": [["X", 20], ["Y", 30]],
		"forearm.L": [["X", 30]], "forearm.R": [["X", 30]], "cape": [["X", -12]]}, -0.05],
	[1.0, {}, 0.0],
]


func _build_down_animations() -> void:
	if anim == null or anim.has_animation("down"):
		return
	var found := hero.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	var lib := anim.get_animation_library("")
	if lib == null:
		return
	var prefix := String(anim.get_node(anim.root_node).get_path_to(sk))
	for spec in [["down", DOWN_POSES], ["getup", GETUP_POSES]]:
		var a := Animation.new()
		var poses: Array = spec[1]
		a.length = poses[-1][0]
		a.loop_mode = Animation.LOOP_NONE
		for b in sk.get_bone_count():
			var bone := sk.get_bone_name(b)
			var track := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(track, NodePath("%s:%s" % [prefix, bone]))
			for key in poses:
				a.rotation_track_insert_key(track, key[0], _bone_pose(sk, b, (key[1] as Dictionary).get(bone, [])))
		var hips := sk.find_bone("hips")
		if hips >= 0:
			var track := a.add_track(Animation.TYPE_POSITION_3D)
			a.track_set_path(track, NodePath("%s:hips" % prefix))
			for key in poses:
				a.position_track_insert_key(track, key[0], sk.get_bone_rest(hips).origin + Vector3(0, float(key[2]), 0))
		lib.add_animation(spec[0], a)


## Même convention que pose() dans build_character.py : axes du monde de Blender (X à gauche du héros,
## Y vers l'avant, Z vers le haut), appliqués dans le repère de repos de l'os.
func _bone_pose(sk: Skeleton3D, bone: int, rots: Array) -> Quaternion:
	var g := sk.get_bone_global_rest(bone).basis.orthonormalized()
	var q := Quaternion.IDENTITY
	for r in rots:
		var axis: Vector3 = {"X": Vector3(1, 0, 0), "Y": Vector3(0, 0, -1), "Z": Vector3(0, 1, 0)}[r[0]]
		q = Quaternion((g.inverse() * axis).normalized(), deg_to_rad(float(r[1]))) * q
	return sk.get_bone_rest(bone).basis.get_rotation_quaternion() * q


## Chute en arrière : le corps bascule autour des pieds, rebondit un peu et reste au sol.
func _play_fall() -> void:
	if anim and anim.has_animation("down"):
		anim.speed_scale = 1.0
		anim.play("down", 0.08)
	if hero == null:
		return
	hero.rotation.z = 0.0
	var tween := create_tween()
	tween.tween_property(hero, "rotation:x", -0.12, 0.18)
	tween.tween_property(hero, "rotation:x", PI * 0.5 + 0.08, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(hero, "position:y", 0.16, 0.46)
	tween.tween_callback(func():
		CombatFx.dust(self, global_position + model.global_basis.z * 1.0, 14, 1.4)
		_shake_camera(0.25))
	tween.tween_property(hero, "rotation:x", PI * 0.5 - 0.06, 0.12).set_trans(Tween.TRANS_SINE)
	tween.tween_property(hero, "rotation:x", PI * 0.5, 0.14).set_trans(Tween.TRANS_SINE)


func _play_getup() -> void:
	if anim and anim.has_animation("getup"):
		anim.speed_scale = 1.0
		anim.play("getup", 0.05)
	if hero == null:
		return
	var tween := create_tween()
	tween.tween_property(hero, "rotation:x", 0.75, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(hero, "position:y", 0.05, 0.3)
	tween.tween_property(hero, "rotation:x", 0.15, 0.32).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(hero, "position:y", 0.0, 0.32)
	tween.tween_property(hero, "rotation:x", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func():
		if anim and anim.has_animation("idle"):
			anim.play("idle", 0.15))


func _respawn() -> void:
	global_position = spawn_position
	reset_physics_interpolation()
	health.reset()
	model.visible = true
	collision.set_deferred("disabled", false)
	_dead = false
	_set_mana(max_mana)
	message.emit("Tu es de retour.")
