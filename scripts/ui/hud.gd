extends CanvasLayer
## Interface du joueur : vie, compétences, récolte, inventaire, artisanat, messages.
## Tout est construit par code pour rester simple à lire et à modifier.

const MAX_LOG_LINES := 6

var player: Player

var _health_bar: ProgressBar
var _health_label: Label
var _gather_bar: ProgressBar
var _ability_labels := {}
var _log: VBoxContainer
var _inventory_panel: PanelContainer
var _inventory_list: VBoxContainer
var _craft_panel: PanelContainer
var _craft_list: VBoxContainer
var _craft_status: Label
var _craft_refresh_timer := 0.0
var _key_names := {}


func setup(target: Player) -> void:
	player = target
	_build()
	player.health.changed.connect(_on_health_changed)
	player.inventory.changed.connect(_refresh_panels)
	player.equipment_changed.connect(_refresh_panels)
	player.message.connect(add_message)
	player.gather_progress.connect(_on_gather_progress)
	player.station_opened.connect(_on_station_opened)
	_on_health_changed(player.health.current, player.health.max_health)
	_refresh_panels()
	add_message("Bienvenue à Vaelmyr ! Coupe du bois, casse des pierres, puis va à l'établi.")


func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("toggle_inventory"):
		_inventory_panel.visible = not _inventory_panel.visible
	elif event.is_action_pressed("toggle_craft"):
		_craft_panel.visible = not _craft_panel.visible
		_refresh_panels()


func _process(delta: float) -> void:
	if player == null:
		return
	for key in _ability_labels:
		var ability: Dictionary = Player.ABILITIES[key]
		var label: Label = _ability_labels[key]
		var text := "[%s] %s" % [_key_name(key), ability["name"]]
		if player.equipment[ability["requires"]] == "":
			label.text = text + "\n(équipe une %s)" % GameData.SLOT_NAMES[ability["requires"]].to_lower()
			label.modulate = Color(1, 1, 1, 0.45)
		elif player.cooldowns[key] > 0.0:
			label.text = text + "\n%.1fs" % player.cooldowns[key]
			label.modulate = Color(1, 1, 1, 0.7)
		else:
			label.text = text + "\nprête"
			label.modulate = Color.WHITE
	if _craft_panel.visible:
		_craft_refresh_timer -= delta
		if _craft_refresh_timer <= 0.0:
			_craft_refresh_timer = 0.3
			_refresh_craft()


func add_message(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_log.add_child(label)
	while _log.get_child_count() > MAX_LOG_LINES:
		var oldest := _log.get_child(0)
		_log.remove_child(oldest)
		oldest.queue_free()


# --- Mises à jour ---

func _on_health_changed(current: float, maximum: float) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "Vie  %d / %d" % [ceili(current), roundi(maximum)]


func _on_station_opened(_station: Node) -> void:
	_craft_panel.visible = true
	_refresh_panels()


func _on_gather_progress(ratio: float) -> void:
	_gather_bar.visible = ratio >= 0.0
	_gather_bar.value = clampf(ratio, 0.0, 1.0)


func _refresh_panels() -> void:
	_refresh_inventory()
	_refresh_craft()


func _refresh_inventory() -> void:
	_clear(_inventory_list)
	_inventory_list.add_child(_title("Équipement"))
	for slot in player.equipment:
		var item: String = player.equipment[slot]
		var row := HBoxContainer.new()
		row.add_child(_expanding_label("%s : %s" % [GameData.SLOT_NAMES[slot], GameData.item_name(item) if item != "" else "—"]))
		if item != "":
			row.add_child(_button("Retirer", player.unequip.bind(slot)))
		_inventory_list.add_child(row)
	_inventory_list.add_child(HSeparator.new())
	_inventory_list.add_child(_title("Sac"))
	if player.inventory.items.is_empty():
		_inventory_list.add_child(_expanding_label("(vide)"))
	for id in player.inventory.items:
		var row := HBoxContainer.new()
		row.add_child(_expanding_label("%s  x%d" % [GameData.item_name(id), player.inventory.count(id)]))
		if GameData.item_slot(id) != "":
			row.add_child(_button("Équiper", player.equip.bind(id)))
		_inventory_list.add_child(row)


func _refresh_craft() -> void:
	if not _craft_panel.visible:
		return
	var near := player.is_near_crafting_station()
	_craft_status.text = "À côté de l'établi ✓" if near else "Clique sur l'établi pour t'en approcher."
	_craft_status.modulate = Color(0.6, 1, 0.6) if near else Color(1, 0.8, 0.5)
	# On reconstruit seulement si l'état des boutons a changé, pour ne pas gêner les clics.
	var signature := str(near) + str(player.inventory.items)
	if _craft_list.get_meta("signature", "") == signature:
		return
	_craft_list.set_meta("signature", signature)
	_clear(_craft_list)
	for recipe in GameData.RECIPES:
		var row := HBoxContainer.new()
		row.add_child(_expanding_label("%s\n   ← %s" % [GameData.item_name(recipe["output"]), GameData.describe_inputs(recipe["inputs"])]))
		var button := _button("Fabriquer", player.craft.bind(recipe["id"]))
		button.disabled = not player.can_craft(recipe["id"])
		row.add_child(button)
		_craft_list.add_child(row)


# --- Construction de l'interface ---

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Vie (en haut à gauche)
	var health_box := _panel(root, Control.PRESET_TOP_LEFT, Vector2(16, 16))
	var health_vbox := VBoxContainer.new()
	health_box.add_child(health_vbox)
	_health_label = Label.new()
	health_vbox.add_child(_health_label)
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(260, 18)
	_health_bar.show_percentage = false
	_health_bar.add_theme_stylebox_override("fill", _flat_style(Color(0.8, 0.2, 0.2)))
	_health_bar.add_theme_stylebox_override("background", _flat_style(Color(0.15, 0.1, 0.1)))
	health_vbox.add_child(_health_bar)

	# Aide (en haut à droite)
	var help_box := _panel(root, Control.PRESET_TOP_RIGHT, Vector2(-16, 16))
	var help := Label.new()
	help.text = "Clic gauche : se déplacer / récolter / attaquer\n%s, %s : compétences (données par l'équipement)\nI : inventaire    C : artisanat    Molette : zoom" % [_key_name("q"), _key_name("w")]
	help_box.add_child(help)

	# Compétences (en bas au centre)
	var abilities := HBoxContainer.new()
	abilities.add_theme_constant_override("separation", 12)
	abilities.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	abilities.grow_horizontal = Control.GROW_DIRECTION_BOTH
	abilities.grow_vertical = Control.GROW_DIRECTION_BEGIN
	abilities.position.y -= 16
	abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(abilities)
	for key in Player.ABILITIES:
		var slot := PanelContainer.new()
		slot.add_theme_stylebox_override("panel", _flat_style(Color(0.08, 0.1, 0.14, 0.85), 8))
		slot.custom_minimum_size = Vector2(190, 56)
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.add_child(label)
		abilities.add_child(slot)
		_ability_labels[key] = label

	# Barre de récolte (au-dessus des compétences)
	_gather_bar = ProgressBar.new()
	_gather_bar.max_value = 1.0
	_gather_bar.show_percentage = false
	_gather_bar.custom_minimum_size = Vector2(240, 14)
	_gather_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_gather_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_gather_bar.position.y -= 110
	_gather_bar.add_theme_stylebox_override("fill", _flat_style(Color(0.35, 0.75, 0.35)))
	_gather_bar.add_theme_stylebox_override("background", _flat_style(Color(0.1, 0.12, 0.1, 0.8)))
	_gather_bar.visible = false
	root.add_child(_gather_bar)

	# Messages (en bas à gauche)
	_log = VBoxContainer.new()
	_log.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.position += Vector2(16, -16)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log)

	# Inventaire (à droite)
	_inventory_panel = _panel(root, Control.PRESET_CENTER_RIGHT, Vector2(-16, 0))
	_inventory_panel.custom_minimum_size = Vector2(300, 0)
	_inventory_list = VBoxContainer.new()
	_inventory_panel.add_child(_inventory_list)

	# Artisanat (à gauche)
	_craft_panel = _panel(root, Control.PRESET_CENTER_LEFT, Vector2(16, 0))
	_craft_panel.custom_minimum_size = Vector2(340, 0)
	var craft_vbox := VBoxContainer.new()
	_craft_panel.add_child(craft_vbox)
	craft_vbox.add_child(_title("Artisanat"))
	_craft_status = Label.new()
	craft_vbox.add_child(_craft_status)
	_craft_list = VBoxContainer.new()
	craft_vbox.add_child(_craft_list)
	_craft_panel.visible = false


func _panel(root: Control, preset: Control.LayoutPreset, offset: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat_style(Color(0.08, 0.1, 0.14, 0.85), 10))
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	match preset:
		Control.PRESET_TOP_RIGHT, Control.PRESET_CENTER_RIGHT:
			panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	match preset:
		Control.PRESET_CENTER_LEFT, Control.PRESET_CENTER_RIGHT:
			panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position += offset
	return panel


func _flat_style(color: Color, padding: float = 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.set_content_margin_all(padding)
	return style


func _title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.95, 0.8, 0.4))
	return label


func _expanding_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Affiche la vraie touche du clavier de l'utilisateur (A/Z sur un clavier AZERTY).
func _key_name(ability_key: String) -> String:
	if _key_names.has(ability_key):
		return _key_names[ability_key]
	var physical := KEY_Q if ability_key == "q" else KEY_W
	var keycode := KEY_NONE
	if DisplayServer.get_name() != "headless":
		keycode = DisplayServer.keyboard_get_keycode_from_physical(physical)
	_key_names[ability_key] = OS.get_keycode_string(keycode if keycode != KEY_NONE else physical)
	return _key_names[ability_key]
