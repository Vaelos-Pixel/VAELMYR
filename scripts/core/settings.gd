class_name Settings
extends RefCounted
## Paramètres du jeu, enregistrés dans user://parametres.cfg :
## audio (volumes par bus), graphismes (fenêtre, synchro, limite d'images, résolution 3D, anticrénelage,
## ombres, lueur, luminosité, neige), jeu (secousses, chiffres de dégâts, gel d'image, aide) et commandes.

const PATH := "user://parametres.cfg"
const DEFAULTS := {
	"audio/Master": 0.8, "audio/Musique": 0.6, "audio/Effets": 0.8, "audio/Ambiance": 0.6, "audio/Interface": 0.7,
	"audio/mute": false,
	"video/window": 0, ## 0 fenêtré, 1 plein écran, 2 plein écran exclusif
	"video/vsync": true, "video/fps": 0, ## 0 = illimité
	"video/scale": 1.0, "video/msaa": 1, ## 0 non, 1 = 2x, 2 = 4x, 3 = 8x
	"video/shadows": 2, ## 0 non, 1 basses, 2 hautes
	"video/glow": true, "video/brightness": 1.0, "video/snow": 1.0, "video/fxaa": false,
	"game/shake": 1.0, "game/damage_numbers": true, "game/hitstop": true, "game/hints": true,
}

static var values := {}
static var _booted := false
static var bindings := {} ## action -> keycode personnalisé


static func boot() -> void:
	if _booted:
		return
	_booted = true
	load_file()
	apply_global()
	Gamepad.setup_input()


static func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


static func set_value(key: String, value: Variant) -> void:
	values[key] = value
	apply_global()
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.current_scene:
		apply_world(tree.current_scene)


static func load_file() -> void:
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for key in DEFAULTS:
		var parts: PackedStringArray = key.split("/")
		if cfg.has_section_key(parts[0], parts[1]):
			values[key] = cfg.get_value(parts[0], parts[1])
	if cfg.has_section("keys"):
		for action in cfg.get_section_keys("keys"):
			bindings[action] = int(cfg.get_value("keys", action))
			rebind(action, bindings[action], false)


static func save() -> void:
	var cfg := ConfigFile.new()
	for key in values:
		var parts: PackedStringArray = str(key).split("/")
		cfg.set_value(parts[0], parts[1], values[key])
	for action in bindings:
		cfg.set_value("keys", action, bindings[action])
	cfg.save(PATH)


static func reset() -> void:
	values = DEFAULTS.duplicate()
	for action in bindings:
		InputMap.action_erase_events(action)
	bindings.clear()
	InputMap.load_from_project_settings()
	Gamepad.setup_input(true)
	apply_global()


## Change la touche clavier d'une action (les boutons de manette restent).
static func rebind(action: String, keycode: int, remember := true) -> void:
	if not InputMap.has_action(action):
		return
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)
	var key := InputEventKey.new()
	key.keycode = keycode as Key
	InputMap.action_add_event(action, key)
	if remember:
		bindings[action] = keycode


static func key_of(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var code: int = event.keycode if event.keycode != 0 else event.physical_keycode
			return OS.get_keycode_string(code)
	return "—"


## Réglages valables partout (fenêtre, synchro, volumes...).
static func apply_global() -> void:
	for bus in ["Master", "Musique", "Effets", "Ambiance", "Interface"]:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			var v: float = float(get_value("audio/" + bus))
			AudioServer.set_bus_volume_db(index, linear_to_db(maxf(v, 0.0001)))
			AudioServer.set_bus_mute(index, v <= 0.001 or (bus == "Master" and bool(get_value("audio/mute"))))
	if DisplayServer.get_name() == "headless":
		return
	var mode: int = int(get_value("video/window"))
	var wanted: int = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][clampi(mode, 0, 2)]
	if DisplayServer.window_get_mode() != wanted:
		DisplayServer.window_set_mode(wanted)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("video/vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(get_value("video/fps"))
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		var viewport := tree.root
		viewport.scaling_3d_scale = float(get_value("video/scale"))
		viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][clampi(int(get_value("video/msaa")), 0, 3)]
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if get_value("video/fxaa") else Viewport.SCREEN_SPACE_AA_DISABLED


## Réglages qui touchent la scène en cours (lumière, lueur, neige).
static func apply_world(scene: Node) -> void:
	if scene == null:
		return
	for env_node in scene.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (env_node as WorldEnvironment).environment
		if env:
			env.glow_enabled = bool(get_value("video/glow"))
			env.adjustment_enabled = true
			env.adjustment_brightness = float(get_value("video/brightness"))
	var shadows: int = int(get_value("video/shadows"))
	for light in scene.find_children("*", "DirectionalLight3D", true, false):
		(light as DirectionalLight3D).shadow_enabled = shadows > 0
	RenderingServer.directional_shadow_atlas_set_size(4096 if shadows >= 2 else 2048, true)
	var snow: float = float(get_value("video/snow"))
	for particles in scene.find_children("Snow*", "GPUParticles3D", true, false):
		var p := particles as GPUParticles3D
		if not p.has_meta("base_amount"):
			p.set_meta("base_amount", p.amount)
		p.amount_ratio = snow
		p.visible = snow > 0.01
