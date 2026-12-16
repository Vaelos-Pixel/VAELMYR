class_name SettingsMenu
extends PanelContainer
## Fenêtre des paramètres : Audio, Graphismes, Jeu, Clavier, Manette.
## Chaque réglage s'applique tout de suite ; « Enregistrer » les garde pour les prochaines parties.

signal closed

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_LIGHT := Color(1.0, 0.88, 0.58)
const TEXT := Color(0.93, 0.89, 0.80)
const TEXT_DIM := Color(0.62, 0.58, 0.50)
const REBINDABLE := [["ability_q", "Compétence Q"], ["ability_w", "Compétence W"], ["ability_e", "Compétence E"],
	["roll", "Roulade"], ["attack_here", "Attaquer devant (sans cible)"], ["potion_health", "Potion de vie"], ["potion_mana", "Potion de mana"],
	["toggle_inventory", "Sac"], ["toggle_craft", "Ateliers"], ["toggle_quests", "Quêtes"],
	["toggle_destiny", "Panneau du destin"], ["toggle_map", "Carte"], ["toggle_mount", "Monture"],
	["toggle_calendar", "Calendrier de l'Avent"], ["toggle_shop", "Boutique"], ["toggle_auction", "Hôtel des ventes"]]

var _tabs: TabContainer
var _waiting_action := ""
var _waiting_button: Button
var _pad_box: VBoxContainer


func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.05, 0.97)
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.border_width_top = 3
	style.set_corner_radius_all(4)
	style.set_content_margin_all(18)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 18
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(760, 560)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	var header := HBoxContainer.new()
	var title := _label("Paramètres", 26, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_button("✕", _close, Vector2(36, 32)))
	body.add_child(header)
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(720, 420)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_tabs)
	_build_audio()
	_build_video()
	_build_game()
	_build_keys()
	_build_pad()
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	footer.add_child(_button("Valeurs par défaut", func():
		Settings.reset()
		_rebuild(), Vector2(180, 38)))
	footer.add_child(_button("Enregistrer", func():
		Settings.save()
		_close(), Vector2(160, 38), true))
	body.add_child(footer)


func _close() -> void:
	Settings.save()
	visible = false
	closed.emit()


func _rebuild() -> void:
	var current := _tabs.current_tab
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	_build_audio()
	_build_video()
	_build_game()
	_build_keys()
	_build_pad()
	_tabs.current_tab = current


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	margin.add_child(box)
	scroll.add_child(margin)
	_tabs.add_child(scroll)
	return box


func _build_audio() -> void:
	var box := _page("Audio")
	for entry in [["Master", "Volume général"], ["Musique", "Musique"], ["Effets", "Combats et récolte"],
			["Ambiance", "Ambiance (vent, neige)"], ["Interface", "Interface"]]:
		_slider(box, entry[1], "audio/" + entry[0], 0.0, 1.0, 0.05, true)
	_toggle(box, "Couper tout le son", "audio/mute")
	var test := _button("Tester un son", func(): Sfx.play("level"), Vector2(180, 34))
	box.add_child(test)


func _build_video() -> void:
	var box := _page("Graphismes")
	_choice(box, "Mode d'affichage", "video/window", ["Fenêtré", "Plein écran", "Plein écran exclusif"])
	_toggle(box, "Synchronisation verticale (V-Sync)", "video/vsync")
	_choice(box, "Images par seconde max.", "video/fps", ["Illimité", "30", "60", "120", "144", "240"], [0, 30, 60, 120, 144, 240])
	_slider(box, "Résolution 3D", "video/scale", 0.5, 1.0, 0.05, true)
	_choice(box, "Anticrénelage (MSAA)", "video/msaa", ["Désactivé", "2x", "4x", "8x"])
	_toggle(box, "Lissage FXAA", "video/fxaa")
	_choice(box, "Ombres", "video/shadows", ["Désactivées", "Basses", "Hautes"])
	_toggle(box, "Lueur (bloom)", "video/glow")
	_slider(box, "Luminosité", "video/brightness", 0.6, 1.5, 0.05, false)
	_slider(box, "Quantité de neige", "video/snow", 0.0, 1.0, 0.1, true)


func _build_game() -> void:
	var box := _page("Jeu")
	_slider(box, "Secousses de la caméra", "game/shake", 0.0, 1.5, 0.1, true)
	_toggle(box, "Chiffres de dégâts", "game/damage_numbers")
	_toggle(box, "Gel d'image à l'impact", "game/hitstop")
	_toggle(box, "Bulles d'aide", "game/hints")


func _build_keys() -> void:
	var box := _page("Clavier")
	box.add_child(_label("Clique sur une touche puis appuie sur la nouvelle. Clic gauche : se déplacer et attaquer · clic droit : attaque secondaire.", 13, TEXT_DIM))
	for entry in REBINDABLE:
		if not InputMap.has_action(entry[0]):
			continue
		var row := HBoxContainer.new()
		var name_l := _label(entry[1], 16, TEXT)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		var key_button := _button(Settings.key_of(entry[0]), Callable(), Vector2(140, 32))
		var action: String = entry[0]
		key_button.pressed.connect(func():
			_waiting_action = action
			_waiting_button = key_button
			key_button.text = "Appuie..."
			Sfx.play("click"))
		row.add_child(key_button)
		box.add_child(row)


func _build_pad() -> void:
	var box := _page("Manette")
	_pad_box = box
	var status := _label("", 16, GOLD)
	status.name = "Status"
	box.add_child(status)
	box.add_child(_label("Manettes Xbox (One, Series) et PlayStation (PS4, PS5) reconnues automatiquement. Stick gauche : se déplacer. On vise le monstre le plus proche.", 13, TEXT_DIM))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	grid.add_child(_label("Action", 14, GOLD))
	grid.add_child(_label("Xbox", 14, GOLD))
	grid.add_child(_label("PlayStation", 14, GOLD))
	for action in Gamepad.ACTION_NAMES:
		grid.add_child(_label(Gamepad.ACTION_NAMES[action], 15, TEXT))
		grid.add_child(_label(Gamepad.label(action, false), 15, Color(0.55, 0.9, 0.45)))
		grid.add_child(_label(Gamepad.label(action, true), 15, Color(0.55, 0.7, 1.0)))
	box.add_child(grid)
	_refresh_pad()


func _refresh_pad() -> void:
	if _pad_box == null:
		return
	var status: Label = _pad_box.get_node_or_null("Status")
	if status:
		status.text = ("Manette connectée : %s" % Gamepad.pad_name()) if Gamepad.connected() else "Aucune manette branchée"


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting_action != "" and event is InputEventKey and event.pressed:
		if event.keycode != KEY_ESCAPE:
			Settings.rebind(_waiting_action, event.keycode)
		_waiting_button.text = Settings.key_of(_waiting_action)
		_waiting_action = ""
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		_refresh_pad()


# --- Widgets -------------------------------------------------------------------------

func _row(box: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var label := _label(title, 16, TEXT)
	label.custom_minimum_size.x = 300
	row.add_child(label)
	box.add_child(row)
	return row


func _slider(box: VBoxContainer, title: String, key: String, low: float, high: float, step: float, percent: bool) -> void:
	var row := _row(box, title)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = float(Settings.get_value(key))
	slider.custom_minimum_size = Vector2(260, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_l := _label("", 15, GOLD_LIGHT)
	value_l.custom_minimum_size.x = 60
	row.add_child(value_l)
	var show := func(v: float): value_l.text = ("%d %%" % roundi(v * 100)) if percent else ("%.2f" % v)
	show.call(slider.value)
	slider.value_changed.connect(func(v: float):
		show.call(v)
		Settings.set_value(key, v))
	slider.drag_ended.connect(func(_changed: bool):
		if key.begins_with("audio"):
			Sfx.play("click"))


func _toggle(box: VBoxContainer, title: String, key: String) -> void:
	var row := _row(box, title)
	var check := CheckButton.new()
	check.button_pressed = bool(Settings.get_value(key))
	check.toggled.connect(func(on: bool):
		Settings.set_value(key, on)
		Sfx.play("click"))
	row.add_child(check)


func _choice(box: VBoxContainer, title: String, key: String, labels: Array, values: Array = []) -> void:
	var row := _row(box, title)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(240, 32)
	for item in labels:
		option.add_item(item)
	var current: Variant = Settings.get_value(key)
	option.selected = values.find(current) if not values.is_empty() else int(current)
	option.item_selected.connect(func(i: int):
		Settings.set_value(key, values[i] if not values.is_empty() else i)
		Sfx.play("click"))
	row.add_child(option)


func _label(text: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if size_px <= 13 else TextServer.AUTOWRAP_OFF
	if size_px <= 13:
		label.custom_minimum_size.x = 660
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, callback: Callable, min_size: Vector2, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.42, 0.26, 0.12) if primary else Color(0.12, 0.1, 0.1)
	normal.border_color = GOLD if primary else Color(0.4, 0.32, 0.22)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(3)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.15)
	hover.border_color = GOLD_LIGHT
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_color_override("font_color", TEXT)
	if callback.is_valid():
		button.pressed.connect(callback)
	return button
