class_name Gamepad
extends RefCounted
## Manettes Xbox et PlayStation (4 et 5) : Godot utilise la même disposition pour les deux
## (bouton du bas = A / Croix, droite = B / Rond, gauche = X / Carré, haut = Y / Triangle).
##
## Stick gauche : se déplacer · A/Croix : attaquer ou interagir avec le plus proche
## X/Carré : Q · Y/Triangle : W · B/Rond : E · RB/R1 : attaque secondaire · LB/L1 : roulade
## LT/L2 : potion de vie · RT/R2 : potion de mana · Start/Options : menu · Back/Share : sac
## Croix directionnelle : haut carte, bas quêtes, gauche ateliers, droite panneau du destin.

const BUTTONS := {
	"pad_attack": JOY_BUTTON_A, "ability_q": JOY_BUTTON_X, "ability_w": JOY_BUTTON_Y, "ability_e": JOY_BUTTON_B,
	"pad_secondary": JOY_BUTTON_RIGHT_SHOULDER, "roll": JOY_BUTTON_LEFT_SHOULDER,
	"pause_menu": JOY_BUTTON_START, "toggle_inventory": JOY_BUTTON_BACK,
	"toggle_map": JOY_BUTTON_DPAD_UP, "toggle_quests": JOY_BUTTON_DPAD_DOWN,
	"toggle_craft": JOY_BUTTON_DPAD_LEFT, "toggle_destiny": JOY_BUTTON_DPAD_RIGHT,
	"toggle_mount": JOY_BUTTON_LEFT_STICK,
}
const TRIGGERS := {"potion_health": JOY_AXIS_TRIGGER_LEFT, "potion_mana": JOY_AXIS_TRIGGER_RIGHT}
const XBOX := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_START: "Menu", JOY_BUTTON_BACK: "Vue", JOY_BUTTON_DPAD_UP: "Croix ↑",
	JOY_BUTTON_DPAD_DOWN: "Croix ↓", JOY_BUTTON_DPAD_LEFT: "Croix ←", JOY_BUTTON_DPAD_RIGHT: "Croix →", JOY_BUTTON_LEFT_STICK: "LS (clic)"}
const PLAYSTATION := {JOY_BUTTON_A: "Croix", JOY_BUTTON_B: "Rond", JOY_BUTTON_X: "Carré", JOY_BUTTON_Y: "Triangle",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_START: "Options", JOY_BUTTON_BACK: "Share",
	JOY_BUTTON_DPAD_UP: "Croix ↑", JOY_BUTTON_DPAD_DOWN: "Croix ↓", JOY_BUTTON_DPAD_LEFT: "Croix ←", JOY_BUTTON_DPAD_RIGHT: "Croix →", JOY_BUTTON_LEFT_STICK: "L3"}
const ACTION_NAMES := {
	"pad_attack": "Attaquer / interagir", "ability_q": "Compétence Q", "ability_w": "Compétence W", "ability_e": "Compétence E",
	"pad_secondary": "Attaque secondaire (clic droit)", "roll": "Roulade", "potion_health": "Potion de vie",
	"potion_mana": "Potion de mana", "pause_menu": "Menu", "toggle_inventory": "Sac", "toggle_map": "Carte",
	"toggle_quests": "Quêtes", "toggle_craft": "Ateliers", "toggle_destiny": "Panneau du destin", "toggle_mount": "Monter / descendre",
}

static var _done := false


static func setup_input(force := false) -> void:
	if _done and not force:
		return
	_done = true
	for action in BUTTONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.4)
		var event := InputEventJoypadButton.new()
		event.button_index = BUTTONS[action]
		event.device = -1
		InputMap.action_add_event(action, event)
	for action in TRIGGERS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.5)
		var axis := InputEventJoypadMotion.new()
		axis.axis = TRIGGERS[action]
		axis.axis_value = 1.0
		axis.device = -1
		InputMap.action_add_event(action, axis)
	# Échap ouvre aussi le menu
	if InputMap.action_get_events("pause_menu").filter(func(e): return e is InputEventKey).is_empty():
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		InputMap.action_add_event("pause_menu", key)


static func connected() -> bool:
	return not Input.get_connected_joypads().is_empty()


static func is_playstation() -> bool:
	for id in Input.get_connected_joypads():
		var name := Input.get_joy_name(id).to_lower()
		if name.contains("ps4") or name.contains("ps5") or name.contains("dualshock") or name.contains("dualsense") or name.contains("sony") or name.contains("playstation"):
			return true
	return false


static func pad_name() -> String:
	var pads := Input.get_connected_joypads()
	return Input.get_joy_name(pads[0]) if not pads.is_empty() else ""


## Nom du bouton pour une action, en Xbox et en PlayStation.
static func label(action: String, playstation: bool) -> String:
	if TRIGGERS.has(action):
		if playstation:
			return "L2" if action == "potion_health" else "R2"
		return "LT" if action == "potion_health" else "RT"
	if BUTTONS.has(action):
		return (PLAYSTATION if playstation else XBOX).get(BUTTONS[action], "?")
	return "?"


## Stick gauche (zone morte 0,2).
static func move_vector() -> Vector2:
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	return v if v.length() > 0.2 else Vector2.ZERO
