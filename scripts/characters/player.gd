class_name Player
extends CharacterBody3D
## Le personnage du joueur.
##
## Important pour le multijoueur plus tard : ce script ne lit jamais la souris
## ni le clavier. Il reçoit des "commandes" (move_to, interact, use_ability,
## craft, equip) envoyées par le PlayerController. En réseau, ces mêmes
## commandes seront envoyées au serveur, qui les validera.

signal message(text: String)
signal gather_progress(ratio: float) ## -1 = rien en cours
signal equipment_changed
signal station_opened(station: Node)
signal mana_changed(current: float, maximum: float)
signal craft_progress(ratio: float) ## -1 = rien en cours

const BASE_DAMAGE := 5.0
const BASE_MAX_HEALTH := 100.0
const ATTACK_RANGE := 1.9
const ATTACK_COOLDOWN := 1.0
const RESPAWN_DELAY := 3.0
const CRAFT_RANGE_BONUS := 1.0
const BASE_MAX_MANA := 100.0
const MANA_REGEN := 4.0 ## par seconde
const BASE_SPEED := 5.5
const POTION_COOLDOWN := 4.0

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
var _crafting: Dictionary = {} ## {"recipe": id, "left": n, "elapsed": s}
var spawn_position := Vector3.ZERO
var cooldowns := {"q": 0.0, "w": 0.0}

var _move_target: Variant = null
var _target: Node3D = null
var _gather_elapsed := 0.0
var _is_gathering := false
var _attack_timer := 0.0
var _heavy_strike_ready := false
var _dead := false
var _action_anim_time := 0.0 ## garde l'animation de coup affichée après une attaque

@onready var health: Health = $Health
@onready var inventory: Inventory = $Inventory
@onready var model: Node3D = $Model
## Le héros (assets/models/characters/<id>.glb) est chargé dans Model au démarrage.
var weapon_visuals: Array[Node3D] = []
var anim: AnimationPlayer
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("players")
	spawn_position = global_position
	health.died.connect(_on_died)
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
	if slot == "" or not inventory.remove(item_id):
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


# --- Informations utiles pour l'interface ---

func can_craft(recipe_id: String) -> bool:
	var recipe := GameData.get_recipe(recipe_id)
	return not recipe.is_empty() and is_near_crafting_station() and inventory.has_all(recipe["inputs"])


func is_near_crafting_station() -> bool:
	for station in get_tree().get_nodes_in_group("crafting_stations"):
		if _flat_distance(station.global_position) <= station.interact_range + CRAFT_RANGE_BONUS:
			return true
	return false


## État à sauvegarder (inventaire et équipement).
func to_save() -> Dictionary:
	return {"inventory": inventory.items.duplicate(), "equipment": equipment.duplicate()}


func load_save(data: Dictionary) -> void:
	var items: Dictionary = data.get("inventory", {})
	for id in items:
		if GameData.ITEMS.has(id):
			inventory.add(id, int(items[id]))
	var gear: Dictionary = data.get("equipment", {})
	for slot in gear:
		if equipment.has(slot) and GameData.ITEMS.has(gear[slot]):
			equipment[slot] = gear[slot]
	_refresh_equipment()
	health.reset()


func get_damage() -> float:
	var weapon: String = equipment["weapon"]
	return BASE_DAMAGE + (GameData.ITEMS[weapon].get("damage", 0.0) if weapon != "" else 0.0)


func is_dead() -> bool:
	return _dead


func take_damage(amount: float, _source: Node = null) -> void:
	if _dead:
		return
	health.damage(amount)
	FloatingText.spawn(self, "-%d" % roundi(amount), Color(1.0, 0.35, 0.3))


func receive_loot(loot: Dictionary) -> void:
	for id in loot:
		inventory.add(id, loot[id])
		FloatingText.spawn(self, "+%d %s" % [loot[id], GameData.item_name(id)], Color(1.0, 0.85, 0.3))
	message.emit("Butin : %s." % GameData.describe_inputs(loot))


# --- Boucle de jeu ---

func _physics_process(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_action_anim_time = maxf(0.0, _action_anim_time - delta)
	potion_cooldown = maxf(0.0, potion_cooldown - delta)
	for key in cooldowns:
		cooldowns[key] = maxf(0.0, cooldowns[key] - delta)
	if _dead:
		return
	if mana < max_mana:
		_set_mana(mana + MANA_REGEN * delta)
	_update_crafting(delta)

	var destination: Variant = null
	if _target != null:
		if not _target_is_valid():
			_clear_target()
		elif _flat_distance(_target.global_position) > _target.interact_range:
			_stop_gathering()
			destination = _target.global_position
		else:
			_face(_target.global_position, delta)
			_act_on_target(delta)
	elif _move_target != null:
		if _flat_distance(_move_target) < 0.2:
			_move_target = null
		else:
			destination = _move_target

	if destination != null:
		var direction: Vector3 = destination - global_position
		direction.y = 0.0
		velocity = direction.normalized() * move_speed
		_face(destination, delta)
	else:
		velocity = Vector3.ZERO
	move_and_slide()
	_update_animation()


func _load_hero(id: String) -> void:
	var scene := load(GameData.hero_model_path(id)) as PackedScene
	if scene == null:
		scene = load(GameData.hero_model_path("gardien"))
	var hero: Node3D = scene.instantiate()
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
	_action_anim_time = 0.2
	craft_progress.emit(_crafting["elapsed"] / recipe["time"])
	if _crafting["elapsed"] >= recipe["time"]:
		craft(_crafting["recipe"])
		FloatingText.spawn(self, "+%d %s" % [recipe["amount"], GameData.item_name(recipe["output"])], Color(1.0, 0.85, 0.3))
		_crafting["left"] -= 1
		_crafting["elapsed"] = 0.0
		if _crafting["left"] <= 0:
			cancel_craft()


func _update_animation() -> void:
	if anim == null:
		return
	var wanted := "idle"
	var speed := 1.0
	if velocity.length() > 0.1:
		wanted = "run"
		speed = move_speed / 5.5
	elif _is_gathering or _action_anim_time > 0.0:
		wanted = "work"
		speed = 1.3
	if anim.current_animation != wanted:
		anim.play(wanted, 0.15)
	anim.speed_scale = speed


func _act_on_target(delta: float) -> void:
	if _target is ResourceNode:
		_gather(_target as ResourceNode, delta)
	elif _target is Mob:
		if _attack_timer <= 0.0:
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


func _attack(mob: Mob) -> void:
	var damage := get_damage()
	if _heavy_strike_ready:
		damage *= 2.5
		_heavy_strike_ready = false
	_attack_timer = ATTACK_COOLDOWN
	mob.take_damage(damage, self)
	_action_anim_time = 0.6
	if anim and anim.current_animation == "work":
		anim.seek(0.0)
	var tween := create_tween()
	tween.tween_property(model, "position", model.basis.z * -0.35, 0.08)
	tween.tween_property(model, "position", Vector3.ZERO, 0.15)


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
	model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, delta * 12.0))


func _flat_distance(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()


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
