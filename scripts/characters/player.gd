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

const BASE_DAMAGE := 5.0
const BASE_MAX_HEALTH := 100.0
const RESPAWN_DELAY := 3.0
const CRAFT_RANGE_BONUS := 1.2
const BASE_MAX_MANA := 100.0
const MANA_REGEN := 4.5 ## par seconde
const BASE_SPEED := 5.6
const POTION_COOLDOWN := 4.0
const CRIT_CHANCE := 0.1
const CRIT_MULTIPLIER := 1.75
const BANK_RANGE := 4.5

const ACCELERATION := 55.0
const DECELERATION := 42.0
const TURN_SPEED := 18.0
const GRAVITY := 22.0
const ROLL_SPEED := 12.5
const ROLL_TIME := 0.45
const ROLL_COOLDOWN := 0.8
const COMBO_WINDOW := 1.6 ## secondes pour enchaîner le coup suivant
const SKILL_KEYS := ["q", "w", "e"]

@export var move_speed := BASE_SPEED

var equipment := {"head": "", "weapon": "", "armor": "", "offhand": "", "feet": ""}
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
var shield := 0.0 ## bouclier de la Bénédiction (absorbe les dégâts)
var current_zone: Dictionary = {}

var _crafting: Dictionary = {} ## {"recipe": id, "left": n, "elapsed": s}
var _move_target: Variant = null
var _target: Node3D = null
var _gather_elapsed := 0.0
var _is_gathering := false
var _gather_checked: Node = null
var _attack_timer := 0.0
var _attack_anim_time := 0.0
var _pending_hit := {} ## {"target": Mob, "time": s, "damage": x, "power": bool, "effects": {}}
var _combo := 0
var _since_last_hit := 99.0
var _empower: Dictionary = {} ## compétence qui renforce le prochain coup
var _dead := false
var _work_anim_time := 0.0
var _roll_time := 0.0
var _roll_dir := Vector3.ZERO
var _dash: Dictionary = {} ## bond en cours (charge, saut...)
var _invisible := 0.0
var _push := Vector3.ZERO ## recul reçu
var _zone_timer := 0.0
var _regen_tick := 0.0
# Chemin calculé sur la carte de navigation (contourne murs, maisons, arbres)
var _path := PackedVector3Array()
var _path_index := 0
var _path_goal := Vector3.INF
var _repath_timer := 0.0

@onready var health: Health = $Health
@onready var inventory: Inventory = $Inventory
@onready var model: Node3D = $Model
var bank: Inventory
## Le héros (assets/models/characters/<id>.glb) est chargé dans Model au démarrage.
var hero: Node3D
var weapon_visuals: Array[Node3D] = []
var anim: AnimationPlayer
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("players")
	spawn_position = global_position
	floor_snap_length = 0.4
	bank = Inventory.new()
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
	direction.y = 0.0
	if direction.length() < 0.1:
		direction = -model.global_basis.z
	_roll_dir = direction.normalized()
	_roll_time = ROLL_TIME
	roll_cooldown = ROLL_COOLDOWN + ROLL_TIME
	_pending_hit = {}
	_attack_anim_time = 0.0
	_stop_gathering()
	cancel_craft()
	_move_target = null
	model.rotation.y = atan2(-_roll_dir.x, -_roll_dir.z)
	if anim and anim.has_animation("roll"):
		anim.play("roll", 0.05)
		anim.speed_scale = anim.get_animation("roll").length / ROLL_TIME
	_snow_puff(0.6)


## Compétences de l'arme équipée : 3 par arme (Q, W, E).
func skill_set() -> Array:
	var weapon: String = equipment["weapon"]
	var hero_class: String = GameData.ITEMS.get(weapon, {}).get("class", "") if weapon != "" else ""
	if hero_class != "" and hero_class == GameData.selected_hero:
		return GameData.SKILL_SETS[hero_class]
	return GameData.SKILL_SETS["default"]


func skill_for_key(key: String) -> String:
	var index := SKILL_KEYS.find(key)
	return skill_set()[index] if index >= 0 else ""


func skill_cooldown(skill_id: String) -> float:
	return skill_cooldowns.get(skill_id, 0.0)


## Lance la compétence de la touche (q, w, e). point : position visée à la souris.
func use_ability(key: String, point: Variant = null) -> void:
	var skill_id := skill_for_key(key)
	if _dead or skill_id == "" or is_dashing():
		return
	var skill: Dictionary = GameData.SKILLS[skill_id]
	if skill_cooldown(skill_id) > 0.0:
		message.emit("%s pas encore prête (%.0f s)." % [skill["name"], ceilf(skill_cooldown(skill_id))])
		return
	if mana < skill["mana"]:
		message.emit("Pas assez de mana pour %s." % skill["name"])
		return
	var aim: Vector3 = point if point is Vector3 else (_target.global_position if is_instance_valid(_target) else global_position - model.global_basis.z * 4.0)
	_set_mana(mana - skill["mana"])
	skill_cooldowns[skill_id] = skill["cooldown"]
	cancel_craft()
	_stop_gathering()
	match skill["kind"]:
		"empower":
			_empower = skill
			_attack_timer = 0.0
			_glow_weapon(skill["color"])
			FloatingText.spawn(self, skill["name"], skill["color"], 0.8)
		"aoe":
			_play_attack_anim("attack2")
			_ring_effect(global_position, skill["radius"], skill["color"])
			for mob in _mobs_in_radius(global_position, skill["radius"]):
				var effects := {}
				if skill.has("slow"):
					effects["slow"] = skill["slow"]
				apply_hit(mob, get_damage() * skill["power"], effects, global_position)
			_shake_camera(0.25)
		"blast":
			_play_attack_anim("attack2")
			_face_now(aim)
			_blast(aim, skill)
		"volley":
			_play_attack_anim("attack1")
			var mobs := _mobs_in_radius(global_position, skill["radius"])
			mobs.sort_custom(func(a, b): return _flat_distance(a.global_position) < _flat_distance(b.global_position))
			var hand := global_position + Vector3(0, 1.3, 0)
			for i in mini(skill["count"], mobs.size()):
				Projectile.launch(get_parent(), hand, mobs[i], self, get_damage() * skill["power"], "arrow")
			if mobs.is_empty():
				message.emit("Aucun ennemi à portée.")
		"dash":
			_start_dash(skill, aim)
		"buff":
			buffs[skill["buff"]] = {"time": skill["duration"], "amount": skill["amount"]}
			if skill["buff"] == "blessing":
				shield = 40.0
			_ring_effect(global_position, 1.6, skill["color"])
			FloatingText.spawn(self, skill["name"], skill["color"], 0.9)
			_refresh_buff_visual()
			buffs_changed.emit()
		"heal":
			var amount: float = skill["amount"] + 4.0 * (level - 1)
			health.heal(amount)
			FloatingText.spawn(self, "+%d" % roundi(amount), Color(0.45, 1.0, 0.5), 1.2)
			_ring_effect(global_position, 1.8, skill["color"])
			_celebrate_small(skill["color"])


func craft(recipe_id: String) -> bool:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty() or _dead:
		return false
	if recipe.has("class") and recipe["class"] != GameData.selected_hero:
		message.emit("Seul un %s peut faire forger cette arme." % GameData.hero_name(recipe["class"]))
		return false
	if not is_near_station(recipe["station"]):
		var st: Dictionary = GameData.STATIONS[recipe["station"]]
		message.emit("Va %s (%s, %s) pour fabriquer ça." % [st["at"], st["npc"], st["where"]])
		return false
	if not inventory.has_all(recipe["inputs"]):
		message.emit("Il manque des ressources : %s." % GameData.describe_inputs(recipe["inputs"]))
		return false
	for id in recipe["inputs"]:
		inventory.remove(id, recipe["inputs"][id])
	inventory.add(recipe["output"], recipe["amount"])
	message.emit("Fabriqué : %s." % GameData.item_name(recipe["output"]))
	gain_xp(3 + 3 * GameData.item_tier(recipe["output"]))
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
	if not inventory.remove(item_id):
		return
	if equipment[slot] != "":
		inventory.add(equipment[slot])
	equipment[slot] = item_id
	message.emit("Équipé : %s." % GameData.item_name(item_id))
	_empower = {}
	_refresh_equipment()


func unequip(slot: String) -> void:
	if equipment.get(slot, "") == "":
		return
	inventory.add(equipment[slot])
	equipment[slot] = ""
	_empower = {}
	_refresh_equipment()


# --- Banque --------------------------------------------------------------------------

func is_near_bank() -> bool:
	for npc in get_tree().get_nodes_in_group("npcs"):
		if npc.role == "bank" and _flat_distance(npc.global_position) <= BANK_RANGE:
			return true
	return false


## Dépose des objets du sac dans le coffre (amount <= 0 : toute la pile).
func deposit(item_id: String, amount := 0) -> bool:
	if not is_near_bank():
		message.emit("Va voir Aldric à la banque pour ouvrir ton coffre.")
		return false
	var count := inventory.count(item_id) if amount <= 0 else mini(amount, inventory.count(item_id))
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
	message.emit("Quête terminée : %s !" % quest["title"])
	if quest.has("weapon"):
		equip(quest["weapon"])
	_celebrate()
	quests_changed.emit()
	quest_finished.emit(quest_id)
	gain_xp(rewards.get("xp", 0), self)


func on_mob_killed(mob: Node) -> void:
	_count_step("kill", mob.get("mob_id"), 1)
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
	if recipe.is_empty() or (recipe.has("class") and recipe["class"] != GameData.selected_hero):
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
		"bank": bank.items.duplicate(), "level": level, "xp": xp}


func load_save(data: Dictionary) -> void:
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
	if buffs.has("rage"):
		value *= 1.0 + buffs["rage"]["amount"]
	return value


## Style d'attaque : celui de la classe avec son arme de classe, sinon corps à corps simple.
func attack_style() -> Dictionary:
	var weapon: String = equipment["weapon"]
	if weapon != "" and GameData.ITEMS[weapon].get("class", "") == GameData.selected_hero:
		return GameData.ATTACK_STYLES.get(GameData.selected_hero, GameData.ATTACK_STYLES["melee"])
	return GameData.ATTACK_STYLES["melee"]


func is_dead() -> bool:
	return _dead


func is_rolling() -> bool:
	return _roll_time > 0.0


func is_dashing() -> bool:
	return not _dash.is_empty()


func is_invisible() -> bool:
	return _invisible > 0.0


func take_damage(amount: float, source: Node = null) -> void:
	if _dead:
		return
	if is_rolling() or is_dashing():
		FloatingText.spawn(self, "Esquive !", Color(0.8, 0.9, 1.0))
		return
	if buffs.has("guard"):
		amount *= 1.0 - buffs["guard"]["amount"]
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
		if absorbed > 0.0:
			FloatingText.spawn(self, "(%d)" % roundi(absorbed), Color(1.0, 0.9, 0.5), 0.8)
	if amount <= 0.0:
		return
	health.damage(amount)
	FloatingText.spawn(self, "-%d" % roundi(amount), Color(1.0, 0.35, 0.3))
	_shake_camera(0.18)
	if source is Node3D:
		var away := global_position - (source as Node3D).global_position
		away.y = 0.0
		_push = away.normalized() * 3.5
		# Riposte automatique si on ne faisait rien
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


## Applique un coup sur un monstre : critiques, effets (ralentir, étourdir, poison), soin du Châtiment.
func apply_hit(mob: Node, damage: float, effects: Dictionary, from_point: Vector3) -> void:
	if not is_instance_valid(mob) or not mob.has_method("take_damage") or mob.is_dead():
		return
	var crit: bool = effects.get("crit", false) or randf() < CRIT_CHANCE
	if crit:
		damage *= CRIT_MULTIPLIER
	mob.take_damage(damage, self, crit)
	if effects.has("stun"):
		mob.apply_status("stun", effects["stun"], 0.0, self)
	if effects.has("slow"):
		mob.apply_status("slow", effects["slow"], 0.0, self)
	if buffs.has("poison"):
		mob.apply_status("poison", 4.0, buffs["poison"]["amount"], self)
	if effects.has("heal"):
		health.heal(effects["heal"])
		FloatingText.spawn(self, "+%d" % roundi(effects["heal"]), Color(0.45, 1.0, 0.5))
	if effects.has("knockback"):
		mob.knockback(mob.global_position - from_point, effects["knockback"])
	if crit:
		_shake_camera(0.2)


# --- Boucle de jeu ---

func _physics_process(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_attack_anim_time = maxf(0.0, _attack_anim_time - delta)
	_work_anim_time = maxf(0.0, _work_anim_time - delta)
	_since_last_hit += delta
	potion_cooldown = maxf(0.0, potion_cooldown - delta)
	roll_cooldown = maxf(0.0, roll_cooldown - delta)
	for key in skill_cooldowns:
		skill_cooldowns[key] = maxf(0.0, skill_cooldowns[key] - delta)
	_update_buffs(delta)
	if _dead:
		return
	if mana < max_mana:
		_set_mana(mana + MANA_REGEN * delta)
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
		var wanted := _desired_velocity(delta)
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
	if _invisible > 0.0:
		_invisible -= delta
		if _invisible <= 0.0:
			_refresh_buff_visual()
	if buffs.is_empty():
		return
	var changed := false
	for id in buffs.keys():
		buffs[id]["time"] -= delta
		if buffs[id]["time"] <= 0.0:
			buffs.erase(id)
			changed = true
	if buffs.has("blessing"):
		_regen_tick -= delta
		if _regen_tick <= 0.0:
			_regen_tick = 1.0
			health.heal(buffs["blessing"]["amount"])
	elif shield > 0.0:
		shield = 0.0
	if changed:
		_refresh_buff_visual()
		buffs_changed.emit()


func _update_zone(delta: float) -> void:
	_zone_timer -= delta
	if _zone_timer > 0.0:
		return
	_zone_timer = 0.4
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
			_clear_target()
			var next := _nearest_attacker(7.0)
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
	if destination == null or not _pending_hit.is_empty():
		return Vector3.ZERO
	var distance := _flat_distance(destination)
	var direction: Vector3 = _steer_point(destination, delta) - global_position
	direction.y = 0.0
	var speed := move_speed
	if _target == null:
		speed = minf(move_speed, maxf(1.5, distance * 6.0))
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


func _load_hero(id: String) -> void:
	var scene := load(GameData.hero_model_path(id)) as PackedScene
	if scene == null:
		scene = load(GameData.hero_model_path("gardien"))
	hero = scene.instantiate()
	hero.name = "Hero"
	model.add_child(hero)
	weapon_visuals.clear()
	for part in ["Weapon", "Offhand"]:
		var node := hero.find_child(part, true, false) as Node3D
		if node:
			weapon_visuals.append(node)
	anim = hero.find_child("AnimationPlayer", true, false)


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
	_crafting["elapsed"] += delta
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
	if hero and not is_rolling():
		hero.rotation.x = lerpf(hero.rotation.x, -0.08 * minf(ratio, 1.3), minf(1.0, delta * 8.0))
	if is_rolling() or is_dashing() or _attack_anim_time > 0.0:
		return  # l'animation de roulade ou de coup se joue jusqu'au bout
	var wanted := "idle"
	var speed := 1.0
	if ratio > 0.15:
		wanted = "run"
		speed = clampf(ratio, 0.6, 1.4)
	elif _is_gathering or _work_anim_time > 0.0:
		wanted = "work"
		speed = 1.3
	if anim.current_animation != wanted:
		anim.play(wanted, 0.12)
	anim.speed_scale = speed


func _act_on_target(delta: float) -> void:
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
	var duration := node.gather_time * (1.0 + 0.25 * (node.tier - 1)) / speed
	_is_gathering = true
	_gather_elapsed += delta
	gather_progress.emit(_gather_elapsed / duration)
	if _gather_elapsed >= duration:
		_gather_elapsed = 0.0
		var amount := node.gather()
		inventory.add(node.item_id, amount)
		FloatingText.spawn(self, "+%d %s" % [amount, GameData.item_name(node.item_id)], Color(0.6, 1.0, 0.6))
		gain_xp(2 + 2 * node.tier)
		if not node.can_gather():
			message.emit("%s épuisé." % node.display_name)


## Lance une attaque de base : animation, puis le coup (ou le projectile) part un peu après.
func _attack(mob: Mob) -> void:
	var style := attack_style()
	_combo = (_combo + 1) % 3 if _since_last_hit < COMBO_WINDOW else 0
	var power := _combo == 2  # 3e coup de l'enchaînement : plus fort
	var damage := get_damage() * (1.4 if power else 1.0)
	var effects := {}
	if not _empower.is_empty():
		damage *= _empower["power"]
		for key in ["stun", "slow", "crit", "heal"]:
			if _empower.has(key):
				effects[key] = _empower[key]
		_empower = {}
		power = true
		_glow_weapon(Color(0, 0, 0, 0))
	var cooldown: float = style["cooldown"] * (0.7 if buffs.has("rage") else 1.0)
	_attack_timer = cooldown
	_pending_hit = {"target": mob, "time": style["hit_delay"], "damage": damage, "power": power, "effects": effects}
	_play_attack_anim("attack1" if _combo != 1 else "attack2")
	if style["projectile"] == "":
		# Petit pas en avant pendant le coup
		_push = -model.global_basis.z * 2.2


func _play_attack_anim(anim_name: String) -> void:
	if anim and anim.has_animation(anim_name):
		anim.play(anim_name, 0.06)
		anim.seek(0.0, true)
		anim.speed_scale = 1.35
		_attack_anim_time = anim.get_animation(anim_name).length / 1.35 * 0.8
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
	_pending_hit = {}
	_since_last_hit = 0.0
	if not is_instance_valid(mob) or mob.is_dead():
		return
	var style := attack_style()
	if style["projectile"] != "":
		var hand := global_position + Vector3(0, 1.3, 0) - model.global_basis.z * 0.5
		Projectile.launch(get_parent(), hand, mob, self, damage, style["projectile"], effects)
		return
	if _flat_distance(mob.global_position) > _reach(mob) + 0.8:
		return  # la cible s'est éloignée : coup dans le vide
	effects["knockback"] = style.get("knockback", 3.0) * (1.8 if power else 1.0)
	apply_hit(mob, damage, effects, global_position)
	_shake_camera(0.1 if not power else 0.22)
	if power:
		FloatingText.spawn(mob, "Coup puissant !", Color(1.0, 0.6, 0.2), 0.8)


## Bond (charge, saut, pas de l'ombre, saut arrière).
func _start_dash(skill: Dictionary, aim: Vector3) -> void:
	var dir := aim - global_position
	dir.y = 0.0
	if dir.length() < 0.2:
		dir = -model.global_basis.z
	dir = dir.normalized()
	var distance: float = skill["distance"]
	if distance < 0.0:
		dir = -dir
		distance = -distance
	_dash = {"dir": dir, "time": 0.3, "speed": distance / 0.3, "skill": skill, "hit": []}
	_clear_target()
	_move_target = null
	_pending_hit = {}
	model.rotation.y = atan2(-dir.x, -dir.z) if skill["distance"] > 0.0 else atan2(dir.x, dir.z)
	if anim and anim.has_animation("roll"):
		anim.play("roll", 0.05)
		anim.speed_scale = anim.get_animation("roll").length / 0.3
	if skill.has("invisible"):
		_invisible = skill["invisible"]
		_refresh_buff_visual()
	if skill.has("slow") and not skill.has("radius"):
		for mob in _mobs_in_radius(global_position, 4.5):
			mob.apply_status("slow", skill["slow"], 0.0, self)
	_snow_puff(0.8)


func _update_dash(delta: float) -> Vector3:
	var skill: Dictionary = _dash["skill"]
	_dash["time"] -= delta
	# Les ennemis traversés sont frappés (charge, pas de l'ombre)
	if skill["power"] > 0.0 and not skill.has("radius"):
		for mob in _mobs_in_radius(global_position, 1.7):
			if not mob in _dash["hit"]:
				_dash["hit"].append(mob)
				var effects := {"knockback": 6.0}
				if skill.has("stun"):
					effects["stun"] = skill["stun"]
				apply_hit(mob, get_damage() * skill["power"], effects, global_position)
	var velocity_out: Vector3 = _dash["dir"] * _dash["speed"]
	if _dash["time"] <= 0.0:
		if skill.has("radius"):
			_ring_effect(global_position, skill["radius"], skill["color"])
			for mob in _mobs_in_radius(global_position, skill["radius"]):
				apply_hit(mob, get_damage() * skill["power"], {"knockback": 5.0}, global_position)
			_shake_camera(0.3)
		_dash = {}
		velocity_out *= 0.2
	return velocity_out


func _blast(point: Vector3, skill: Dictionary) -> void:
	point.y = 0.0
	_ring_effect(point, skill["radius"], skill["color"], 0.4)
	get_tree().create_timer(0.35).timeout.connect(func():
		if not is_inside_tree():
			return
		var bolt := MeshInstance3D.new()
		var column := CylinderMesh.new()
		column.top_radius = 0.35
		column.bottom_radius = 0.15
		column.height = 12.0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = skill["color"]
		mat.emission_enabled = true
		mat.emission = skill["color"]
		mat.emission_energy_multiplier = 4.0
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		column.material = mat
		bolt.mesh = column
		get_parent().add_child(bolt)
		bolt.global_position = point + Vector3(0, 6, 0)
		var tween := bolt.create_tween()
		tween.tween_property(bolt, "scale", Vector3(0.1, 1.0, 0.1), 0.3)
		tween.tween_callback(bolt.queue_free)
		_ring_effect(point, skill["radius"], skill["color"])
		for mob in _mobs_in_radius(point, skill["radius"]):
			apply_hit(mob, get_damage() * skill["power"], {"knockback": 4.0}, point)
		_shake_camera(0.3))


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


func _face(point: Vector3, delta: float) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length() < 0.01:
		return
	var yaw := atan2(-direction.x, -direction.z)
	model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, delta * TURN_SPEED))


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


## Personnage semi-transparent quand il est invisible, aura colorée sous les effets.
func _refresh_buff_visual() -> void:
	if hero == null:
		return
	for mesh in hero.find_children("*", "MeshInstance3D", true, false):
		(mesh as GeometryInstance3D).transparency = 0.65 if is_invisible() else 0.0
	var aura := model.get_node_or_null("Aura") as MeshInstance3D
	var color := Color(0, 0, 0, 0)
	if buffs.has("rage"):
		color = Color(1.0, 0.3, 0.2)
	elif buffs.has("guard"):
		color = Color(0.95, 0.85, 0.4)
	elif buffs.has("blessing"):
		color = Color(1.0, 0.9, 0.5)
	elif buffs.has("poison"):
		color = Color(0.5, 1.0, 0.35)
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
	health.set_max(BASE_MAX_HEALTH + 8.0 * (level - 1) + bonus)
	max_mana = BASE_MAX_MANA + 4.0 * (level - 1)
	_set_mana(mana)
	move_speed = BASE_SPEED + speed
	for node in weapon_visuals:
		node.visible = equipment["weapon"] != ""
	equipment_changed.emit()


func _on_died() -> void:
	_dead = true
	_clear_target()
	_move_target = null
	_dash = {}
	_empower = {}
	velocity = Vector3.ZERO
	model.visible = false
	collision.set_deferred("disabled", true)
	message.emit("Tu es mort... retour en ville dans %d secondes." % RESPAWN_DELAY)
	get_tree().create_timer(RESPAWN_DELAY).timeout.connect(_respawn)


func _respawn() -> void:
	global_position = spawn_position
	health.reset()
	model.visible = true
	collision.set_deferred("disabled", false)
	_dead = false
	_set_mana(max_mana)
	message.emit("Tu es de retour.")
