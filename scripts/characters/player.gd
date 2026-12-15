class_name Player
extends CharacterBody3D
## Le personnage du joueur.
##
## Important pour le multijoueur plus tard : ce script ne lit jamais la souris
## ni le clavier. Il reçoit des "commandes" (move_to, interact, roll, use_ability,
## craft, equip) envoyées par le PlayerController. En réseau, ces mêmes
## commandes seront envoyées au serveur, qui les validera.
##
## Physique : accélération et freinage progressifs, gravité, petit recul quand on
## est touché, roulade (invulnérable pendant la roulade).
## Combat : attaques de base enchaînées selon la classe (corps à corps ou projectiles).

signal message(text: String)
signal gather_progress(ratio: float) ## -1 = rien en cours
signal equipment_changed
signal station_opened(station: Node)
signal mana_changed(current: float, maximum: float)
signal craft_progress(ratio: float) ## -1 = rien en cours
signal quest_changed
signal quest_completed(weapon_id: String)

const BASE_DAMAGE := 5.0
const BASE_MAX_HEALTH := 100.0
const RESPAWN_DELAY := 3.0
const CRAFT_RANGE_BONUS := 1.0
const BASE_MAX_MANA := 100.0
const MANA_REGEN := 4.0 ## par seconde
const BASE_SPEED := 5.5
const POTION_COOLDOWN := 4.0

const ACCELERATION := 40.0
const DECELERATION := 34.0
const TURN_SPEED := 14.0
const GRAVITY := 22.0
const ROLL_SPEED := 12.5
const ROLL_TIME := 0.5
const ROLL_COOLDOWN := 0.9
const COMBO_WINDOW := 1.6 ## secondes pour enchaîner le coup suivant

## Compétences : elles coûtent du mana. La frappe lourde demande une arme.
const ABILITIES := {
	"q": {"name": "Frappe lourde", "cooldown": 6.0, "mana": 20.0, "requires": "weapon",
		"desc": "Ton prochain coup fait x2,5 dégâts."},
	"w": {"name": "Second souffle", "cooldown": 15.0, "mana": 35.0, "requires": "",
		"desc": "Rend 40 points de vie."},
}

@export var move_speed := BASE_SPEED

var equipment := {"head": "", "weapon": "", "armor": "", "offhand": "", "feet": ""}
var mana := BASE_MAX_MANA
var max_mana := BASE_MAX_MANA
var potion_cooldown := 0.0
var spawn_position := Vector3.ZERO
var cooldowns := {"q": 0.0, "w": 0.0}
var roll_cooldown := 0.0
## Quête de classe : {"id": héros, "step": index, "kills": n, "done": bool}
var quest := {}

var _crafting: Dictionary = {} ## {"recipe": id, "left": n, "elapsed": s}
var _move_target: Variant = null
var _target: Node3D = null
var _gather_elapsed := 0.0
var _is_gathering := false
var _attack_timer := 0.0
var _attack_anim_time := 0.0
var _pending_hit := {} ## {"target": Mob, "time": s, "damage": x, "power": bool}
var _combo := 0
var _since_last_hit := 99.0
var _heavy_strike_ready := false
var _dead := false
var _work_anim_time := 0.0
var _roll_time := 0.0
var _roll_dir := Vector3.ZERO
var _push := Vector3.ZERO ## recul reçu
# Chemin calculé sur la carte de navigation (contourne murs, maisons, arbres)
var _path := PackedVector3Array()
var _path_index := 0
var _path_goal := Vector3.INF
var _repath_timer := 0.0

@onready var health: Health = $Health
@onready var inventory: Inventory = $Inventory
@onready var model: Node3D = $Model
## Le héros (assets/models/characters/<id>.glb) est chargé dans Model au démarrage.
var hero: Node3D
var weapon_visuals: Array[Node3D] = []
var anim: AnimationPlayer
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("players")
	spawn_position = global_position
	floor_snap_length = 0.4
	health.died.connect(_on_died)
	inventory.changed.connect(_check_quest)
	_load_hero(GameData.selected_hero)
	if anim:
		for anim_name in ["idle", "run", "work"]:
			if anim.has_animation(anim_name):
				anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	_refresh_equipment()


# --- Commandes (appelées par le PlayerController, plus tard par le réseau) ---

func move_to(point: Vector3) -> void:
	if _dead:
		return
	_clear_target()
	cancel_craft()
	_move_target = Vector3(point.x, global_position.y, point.z)


func interact(node: Node3D) -> void:
	if _dead or node == null:
		return
	if node != _target:
		_clear_target()
	_move_target = null
	_target = node


## Roulade dans une direction (vers la souris). Invulnérable pendant la roulade.
func roll(direction: Vector3) -> void:
	if _dead or is_rolling() or roll_cooldown > 0.0:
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


func use_ability(key: String) -> void:
	if _dead or not ABILITIES.has(key):
		return
	var ability: Dictionary = ABILITIES[key]
	if ability["requires"] != "" and equipment[ability["requires"]] == "":
		message.emit("%s : il faut équiper une %s." % [ability["name"], GameData.SLOT_NAMES[ability["requires"]].to_lower()])
		return
	if cooldowns[key] > 0.0:
		message.emit("%s pas encore prête (%.0fs)." % [ability["name"], ceilf(cooldowns[key])])
		return
	if mana < ability["mana"]:
		message.emit("Pas assez de mana pour %s." % ability["name"])
		return
	_set_mana(mana - ability["mana"])
	cooldowns[key] = ability["cooldown"]
	match key:
		"q":
			_heavy_strike_ready = true
			_attack_timer = 0.0
			message.emit("Frappe lourde prête : ton prochain coup fera x2,5 dégâts.")
		"w":
			health.heal(40.0)
			FloatingText.spawn(self, "+40", Color(0.4, 1.0, 0.5))


func craft(recipe_id: String) -> bool:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty() or _dead:
		return false
	if recipe.has("class") and recipe["class"] != GameData.selected_hero:
		message.emit("Seul un %s peut faire forger cette arme." % GameData.hero_name(recipe["class"]))
		return false
	if not is_near_crafting_station():
		message.emit("Va à côté de l'établi pour fabriquer.")
		return false
	if not inventory.has_all(recipe["inputs"]):
		message.emit("Il manque des ressources : %s." % GameData.describe_inputs(recipe["inputs"]))
		return false
	for id in recipe["inputs"]:
		inventory.remove(id, recipe["inputs"][id])
	inventory.add(recipe["output"], recipe["amount"])
	message.emit("Fabriqué : %s." % GameData.item_name(recipe["output"]))
	_on_crafted(recipe_id)
	return true


## Fabrication avec une barre de progression (fenêtre de l'artisan).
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


## Boire une potion (ou tout objet avec un effet "use").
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
	_refresh_equipment()


func unequip(slot: String) -> void:
	if equipment.get(slot, "") == "":
		return
	inventory.add(equipment[slot])
	equipment[slot] = ""
	_refresh_equipment()


# --- Quête de classe ---------------------------------------------------------------

## Donne la quête de la classe (à la création du personnage).
func start_class_quest() -> void:
	if not quest.is_empty() or not GameData.CLASS_QUESTS.has(GameData.selected_hero):
		return
	quest = {"id": GameData.selected_hero, "step": 0, "kills": 0, "done": false}
	quest_changed.emit()
	_check_quest()


func quest_data() -> Dictionary:
	return GameData.CLASS_QUESTS.get(quest.get("id", ""), {})


## Étape en cours : {"text", "current", "target"} ; vide si pas de quête ou terminée.
func quest_status() -> Dictionary:
	if quest.is_empty() or quest["done"]:
		return {}
	var step: Dictionary = quest_data()["steps"][quest["step"]]
	var current := 0
	var target := 1
	match step["type"]:
		"gather":
			current = mini(inventory.count(step["item"]), step["count"])
			target = step["count"]
		"kill":
			current = quest["kills"]
			target = step["count"]
	return {"text": GameData.quest_step_text(step), "current": current, "target": target, "type": step["type"]}


func on_mob_killed(mob: Node) -> void:
	if quest.is_empty() or quest["done"]:
		return
	var step: Dictionary = quest_data()["steps"][quest["step"]]
	if step["type"] == "kill" and mob.get("mob_id") == step["mob"]:
		quest["kills"] += 1
		quest_changed.emit()
		_check_quest()


func _on_crafted(recipe_id: String) -> void:
	if quest.is_empty() or quest["done"]:
		return
	var step: Dictionary = quest_data()["steps"][quest["step"]]
	if step["type"] == "craft" and step["recipe"] == recipe_id:
		quest["done"] = true
		var weapon: String = quest_data()["weapon"]
		message.emit("Quête terminée : %s ! Tu reçois %s." % [quest_data()["title"], GameData.item_name(weapon)])
		equip(weapon)
		_celebrate()
		quest_changed.emit()
		quest_completed.emit(weapon)


func _check_quest() -> void:
	if quest.is_empty() or quest["done"]:
		return
	var steps: Array = quest_data()["steps"]
	var step: Dictionary = steps[quest["step"]]
	var finished := false
	match step["type"]:
		"gather":
			finished = inventory.count(step["item"]) >= step["count"]
		"kill":
			finished = quest["kills"] >= step["count"]
	if finished and quest["step"] < steps.size() - 1:
		quest["step"] += 1
		quest["kills"] = 0
		message.emit("Quête : %s." % GameData.quest_step_text(steps[quest["step"]]))
		quest_changed.emit()
		_check_quest()
	else:
		quest_changed.emit()


# --- Informations utiles pour l'interface ---

func can_craft(recipe_id: String) -> bool:
	var recipe := GameData.get_recipe(recipe_id)
	if recipe.is_empty() or (recipe.has("class") and recipe["class"] != GameData.selected_hero):
		return false
	return is_near_crafting_station() and inventory.has_all(recipe["inputs"])


func is_near_crafting_station() -> bool:
	for station in get_tree().get_nodes_in_group("crafting_stations"):
		if _flat_distance(station.global_position) <= station.interact_range + CRAFT_RANGE_BONUS:
			return true
	return false


## État à sauvegarder (inventaire, équipement, quête).
func to_save() -> Dictionary:
	return {"inventory": inventory.items.duplicate(), "equipment": equipment.duplicate(), "quest": quest.duplicate()}


func load_save(data: Dictionary) -> void:
	var items: Dictionary = data.get("inventory", {})
	for id in items:
		if GameData.ITEMS.has(id):
			inventory.add(id, int(items[id]))
	var gear: Dictionary = data.get("equipment", {})
	for slot in gear:
		if equipment.has(slot) and GameData.ITEMS.has(gear[slot]):
			equipment[slot] = gear[slot]
	var saved_quest: Dictionary = data.get("quest", {})
	if saved_quest.get("id", "") == GameData.selected_hero:
		quest = {"id": saved_quest["id"], "step": int(saved_quest.get("step", 0)),
			"kills": int(saved_quest.get("kills", 0)), "done": bool(saved_quest.get("done", false))}
	_refresh_equipment()
	health.reset()
	quest_changed.emit()


func get_damage() -> float:
	var weapon: String = equipment["weapon"]
	return BASE_DAMAGE + (GameData.ITEMS[weapon].get("damage", 0.0) if weapon != "" else 0.0)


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


func take_damage(amount: float, source: Node = null) -> void:
	if _dead:
		return
	if is_rolling():
		FloatingText.spawn(self, "Esquive !", Color(0.8, 0.9, 1.0))
		return
	health.damage(amount)
	FloatingText.spawn(self, "-%d" % roundi(amount), Color(1.0, 0.35, 0.3))
	_shake_camera(0.18)
	if source is Node3D:
		var away := global_position - (source as Node3D).global_position
		away.y = 0.0
		_push = away.normalized() * 4.0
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


# --- Boucle de jeu ---

func _physics_process(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_attack_anim_time = maxf(0.0, _attack_anim_time - delta)
	_work_anim_time = maxf(0.0, _work_anim_time - delta)
	_since_last_hit += delta
	potion_cooldown = maxf(0.0, potion_cooldown - delta)
	roll_cooldown = maxf(0.0, roll_cooldown - delta)
	for key in cooldowns:
		cooldowns[key] = maxf(0.0, cooldowns[key] - delta)
	if _dead:
		return
	if mana < max_mana:
		_set_mana(mana + MANA_REGEN * delta)
	_update_crafting(delta)
	_update_pending_hit(delta)

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if is_rolling():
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


## Vitesse voulue selon la cible ou le point de destination (freine en arrivant).
func _desired_velocity(delta: float) -> Vector3:
	var destination: Variant = null
	if _target != null:
		if not _target_is_valid():
			_clear_target()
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
	if destination == null or _attack_anim_time > 0.15:
		return Vector3.ZERO
	var distance := _flat_distance(destination)
	var direction: Vector3 = _steer_point(destination, delta) - global_position
	direction.y = 0.0
	var speed := move_speed
	if _target == null:
		speed = minf(move_speed, maxf(1.5, distance * 5.0))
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
		hero.rotation.x = lerpf(hero.rotation.x, -0.07 * minf(ratio, 1.3), minf(1.0, delta * 8.0))
	if is_rolling() or _attack_anim_time > 0.0:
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
		anim.play(wanted, 0.15)
	anim.speed_scale = speed


func _act_on_target(delta: float) -> void:
	if _target is ResourceNode:
		_gather(_target as ResourceNode, delta)
	elif _target is Mob:
		if _attack_timer <= 0.0 and _pending_hit.is_empty():
			_attack(_target as Mob)
	elif _target is Workbench:
		station_opened.emit(_target)
		_clear_target()
	elif _target is Npc:
		(_target as Npc).talk(self)
		_clear_target()


func _gather(node: ResourceNode, delta: float) -> void:
	_is_gathering = true
	_gather_elapsed += delta
	gather_progress.emit(_gather_elapsed / node.gather_time)
	if _gather_elapsed >= node.gather_time:
		_gather_elapsed = 0.0
		var amount := node.gather()
		inventory.add(node.item_id, amount)
		FloatingText.spawn(self, "+%d %s" % [amount, GameData.item_name(node.item_id)], Color(0.6, 1.0, 0.6))
		if not node.can_gather():
			message.emit("%s épuisé." % node.display_name)


## Lance une attaque de base : animation, puis le coup (ou le projectile) part un peu après.
func _attack(mob: Mob) -> void:
	var style := attack_style()
	_combo = (_combo + 1) % 3 if _since_last_hit < COMBO_WINDOW else 0
	var power := _combo == 2  # 3e coup de l'enchaînement : plus fort
	var damage := get_damage() * (1.5 if power else 1.0)
	if _heavy_strike_ready:
		damage *= 2.5
		_heavy_strike_ready = false
		power = true
	_attack_timer = style["cooldown"]
	_pending_hit = {"target": mob, "time": style["hit_delay"], "damage": damage, "power": power}
	var anim_name := "attack1" if _combo != 1 else "attack2"
	if anim and anim.has_animation(anim_name):
		anim.play(anim_name, 0.08)
		anim.seek(0.0, true)
		anim.speed_scale = 1.25
		_attack_anim_time = anim.get_animation(anim_name).length / 1.25 * 0.85
	else:
		_attack_anim_time = 0.5
	if style["projectile"] == "":
		# Petit pas en avant pendant le coup
		var forward := -model.global_basis.z
		_push = forward * 2.5


func _update_pending_hit(delta: float) -> void:
	if _pending_hit.is_empty():
		return
	_pending_hit["time"] -= delta
	if _pending_hit["time"] > 0.0:
		return
	var mob: Mob = _pending_hit["target"]
	var damage: float = _pending_hit["damage"]
	var power: bool = _pending_hit["power"]
	_pending_hit = {}
	_since_last_hit = 0.0
	if not is_instance_valid(mob) or mob.is_dead():
		return
	var style := attack_style()
	if style["projectile"] != "":
		var hand := global_position + Vector3(0, 1.3, 0) - model.global_basis.z * 0.5
		Projectile.launch(get_parent(), hand, mob, self, damage, style["projectile"])
		return
	if _flat_distance(mob.global_position) > style["range"] + 0.8:
		return  # la cible s'est éloignée : coup dans le vide
	mob.take_damage(damage, self)
	var push: float = style.get("knockback", 3.5) * (1.8 if power else 1.0)
	mob.knockback(mob.global_position - global_position, push)
	_shake_camera(0.12 if not power else 0.25)
	if power:
		FloatingText.spawn(mob, "Coup puissant !", Color(1.0, 0.6, 0.2))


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


func _flat_distance(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()


func _shake_camera(amount: float) -> void:
	var rig := get_viewport().get_camera_3d()
	if rig and rig.get_parent().has_method("shake"):
		rig.get_parent().shake(amount)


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
	if anim and anim.has_animation("select"):
		anim.play("select", 0.2)
		_attack_anim_time = 1.6


func _refresh_equipment() -> void:
	var bonus := 0.0
	var speed := 0.0
	for slot in equipment:
		if equipment[slot] != "":
			bonus += GameData.ITEMS[equipment[slot]].get("max_health", 0.0)
			speed += GameData.ITEMS[equipment[slot]].get("speed", 0.0)
	health.set_max(BASE_MAX_HEALTH + bonus)
	move_speed = BASE_SPEED + speed
	for node in weapon_visuals:
		node.visible = equipment["weapon"] != ""
	equipment_changed.emit()


func _on_died() -> void:
	_dead = true
	_clear_target()
	_move_target = null
	velocity = Vector3.ZERO
	model.visible = false
	collision.set_deferred("disabled", true)
	message.emit("Tu es mort... retour au point de départ dans %d secondes." % RESPAWN_DELAY)
	get_tree().create_timer(RESPAWN_DELAY).timeout.connect(_respawn)


func _respawn() -> void:
	global_position = spawn_position
	health.reset()
	model.visible = true
	collision.set_deferred("disabled", false)
	_dead = false
	_set_mana(max_mana)
	message.emit("Tu es de retour.")
