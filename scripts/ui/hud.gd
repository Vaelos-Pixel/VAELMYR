extends CanvasLayer
## Interface du joueur, construite par code :
## - globes de vie et de mana (en bas, à la Diablo) et barre de compétences entre les deux ;
## - inventaire en grille avec l'équipement du personnage (touche I) ;
## - fenêtre de l'artisan (touche C, ou en parlant à l'artisan) ;
## - messages, barre de récolte et de fabrication.

const MAX_LOG_LINES := 7
const BAG_COLUMNS := 6
const BAG_SLOTS := 30
const SLOT_SIZE := 54.0
const ORB_SIZE := 168.0

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_DARK := Color(0.45, 0.34, 0.18)
const PANEL_BG := Color(0.09, 0.075, 0.065, 0.94)
const SLOT_BG := Color(0.05, 0.045, 0.04, 0.95)
const TEXT := Color(0.93, 0.89, 0.80)
const TEXT_DIM := Color(0.62, 0.58, 0.50)
const GOOD := Color(0.55, 0.88, 0.45)
const BAD := Color(0.95, 0.42, 0.36)

## Globe : liquide qui ondule, reflet de verre, bord sombre.
const ORB_SHADER := """
shader_type canvas_item;
uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform vec4 liquid_top : source_color = vec4(0.95, 0.2, 0.15, 1.0);
uniform vec4 liquid_bottom : source_color = vec4(0.35, 0.02, 0.02, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float level = 1.0 - fill * 2.0;
	float wave = sin(p.x * 6.0 + TIME * 2.2) * 0.025 + sin(p.x * 11.0 - TIME * 3.1) * 0.012;
	vec3 col = vec3(0.03, 0.025, 0.03);
	if (p.y > level + wave) {
		float t = clamp((p.y - level) / max(0.001, 1.0 - level), 0.0, 1.0);
		col = mix(liquid_top.rgb, liquid_bottom.rgb, t);
		float swirl = sin(p.x * 4.0 + p.y * 7.0 + TIME * 1.3) * 0.5 + 0.5;
		col += liquid_top.rgb * swirl * 0.12;
		col += vec3(1.0) * smoothstep(0.035, 0.0, abs(p.y - level - wave)) * 0.35;
	}
	col *= mix(1.0, 0.35, smoothstep(0.55, 1.0, r));
	float shine = smoothstep(0.42, 0.0, length(p - vec2(-0.32, -0.42)));
	col += vec3(1.0) * shine * 0.35;
	float alpha = smoothstep(1.0, 0.97, r);
	COLOR = vec4(col, alpha);
}
"""

var player: Player

var _orbs := {} ## "health"/"mana" -> {"mat": ShaderMaterial, "label": Label}
var _skill_slots := {} ## clé -> {"cool", "label", "count", "icon"}
var _progress_bar: ProgressBar
var _progress_label: Label
var _log: VBoxContainer

var _inventory_window: PanelContainer
var _bag_grid: GridContainer
var _equip_slots := {}
var _stats_label: RichTextLabel
var _details: RichTextLabel

var _craft_window: PanelContainer
var _recipe_list: VBoxContainer
var _craft_detail: VBoxContainer
var _craft_hint: Label
var _selected_recipe := "plank"
var _craft_amount := 1
var _craft_refresh_timer := 0.0


func setup(target: Player) -> void:
	player = target
	_build()
	player.health.changed.connect(_on_health_changed)
	player.mana_changed.connect(_on_mana_changed)
	player.inventory.changed.connect(_refresh_panels)
	player.equipment_changed.connect(_refresh_panels)
	player.message.connect(add_message)
	player.gather_progress.connect(_on_progress.bind("Récolte"))
	player.craft_progress.connect(_on_progress.bind("Fabrication"))
	player.station_opened.connect(_on_station_opened)
	player.quest_changed.connect(_refresh_quest)
	player.quest_completed.connect(_on_quest_completed)
	_on_health_changed(player.health.current, player.health.max_health)
	_on_mana_changed(player.mana, player.max_mana)
	_refresh_panels()
	add_message("Bienvenue à Vaelmyr, %s ! Joyeux Noël !" % GameData.player_name)
	add_message("Récolte du bois, de la pierre et des baies, puis va voir Brann l'artisan.")


func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("toggle_inventory"):
		_inventory_window.visible = not _inventory_window.visible
		_refresh_panels()
	elif event.is_action_pressed("toggle_craft"):
		_craft_window.visible = not _craft_window.visible
		_refresh_panels()
	elif event.is_action_pressed("ui_cancel"):
		_inventory_window.visible = false
		_craft_window.visible = false


func _process(delta: float) -> void:
	if player == null:
		return
	for key in Player.ABILITIES:
		var slot: Dictionary = _skill_slots[key]
		var ability: Dictionary = Player.ABILITIES[key]
		var ratio: float = player.cooldowns[key] / ability["cooldown"]
		slot["cool"].anchor_top = 1.0 - ratio
		var usable: bool = (ability["requires"] == "" or player.equipment[ability["requires"]] != "") and player.mana >= ability["mana"]
		slot["icon"].modulate = (Color.WHITE if key != "w" else Color(0.6, 1.0, 0.6)) if usable else Color(0.4, 0.4, 0.45)
		slot["label"].text = "%.0f" % ceilf(player.cooldowns[key]) if player.cooldowns[key] > 0.0 else ""
	var roll_ratio: float = player.roll_cooldown / (Player.ROLL_COOLDOWN + Player.ROLL_TIME)
	_skill_slots["roll"]["cool"].anchor_top = 1.0 - roll_ratio
	for key in ["1", "2"]:
		_skill_slots[key]["cool"].anchor_top = 1.0 - player.potion_cooldown / Player.POTION_COOLDOWN
	# L'artisanat dépend de la distance à l'artisan : on rafraîchit de temps en temps.
	if _craft_window.visible:
		_craft_refresh_timer -= delta
		if _craft_refresh_timer <= 0.0:
			_craft_refresh_timer = 0.4
			_refresh_craft()


func add_message(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 440
	label.add_theme_color_override("font_color", TEXT)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	_log.add_child(label)
	while _log.get_child_count() > MAX_LOG_LINES:
		var old := _log.get_child(0)
		_log.remove_child(old)
		old.queue_free()
	var tween := label.create_tween()
	tween.tween_interval(9.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.5)


# --- Réactions aux signaux du joueur -----------------------------------------

func _on_health_changed(current: float, maximum: float) -> void:
	_set_orb("health", current, maximum)
	if _inventory_window.visible:
		_refresh_stats()


func _on_mana_changed(current: float, maximum: float) -> void:
	_set_orb("mana", current, maximum)


func _set_orb(orb: String, current: float, maximum: float) -> void:
	_orbs[orb]["mat"].set_shader_parameter("fill", current / maxf(1.0, maximum))
	_orbs[orb]["label"].text = "%d / %d" % [roundi(current), roundi(maximum)]


func _on_station_opened(_station: Node) -> void:
	var status := player.quest_status()
	if status.get("type", "") == "craft":
		_selected_recipe = player.quest_data()["steps"][player.quest["step"]]["recipe"]
		_craft_amount = 1
	_craft_window.visible = true
	_refresh_panels()


func _on_progress(ratio: float, what: String) -> void:
	_progress_bar.visible = ratio >= 0.0
	_progress_label.visible = ratio >= 0.0
	_progress_bar.value = clampf(ratio, 0.0, 1.0)
	_progress_label.text = what


func _refresh_panels() -> void:
	_refresh_skill_counts()
	_refresh_quest()
	if _inventory_window.visible:
		_refresh_inventory()
	if _craft_window.visible:
		_refresh_craft()


func _refresh_skill_counts() -> void:
	for pair in [["1", "potion_health"], ["2", "potion_mana"]]:
		var count := player.inventory.count(pair[1])
		_skill_slots[pair[0]]["count"].text = str(count)
		_skill_slots[pair[0]]["icon"].modulate = Color.WHITE if count > 0 else Color(0.4, 0.4, 0.45)


# --- Inventaire ---------------------------------------------------------------

func _refresh_inventory() -> void:
	for slot in _equip_slots:
		_fill_slot(_equip_slots[slot], player.equipment[slot], 0, GameData.SLOT_NAMES[slot])
	var ids: Array = []
	for id in player.inventory.items:
		if player.inventory.count(id) > 0:
			ids.append(id)
	ids.sort_custom(func(a, b): return _sort_key(a) < _sort_key(b))
	for i in BAG_SLOTS:
		var cell: Control = _bag_grid.get_child(i)
		if i < ids.size():
			_fill_slot(cell, ids[i], player.inventory.count(ids[i]))
		else:
			_fill_slot(cell, "", 0)
	_refresh_stats()


func _sort_key(id: String) -> String:
	var order := ["Arme", "Bouclier", "Tête", "Torse", "Pieds", "Potion", "Matériau", "Ressource"]
	return "%02d%s" % [order.find(GameData.ITEMS.get(id, {}).get("type", "")), id]


func _refresh_stats() -> void:
	if _stats_label == null:
		return
	var g := GOLD.to_html(false)
	_stats_label.text = "[color=#%s]Vie[/color]\n%d / %d\n[color=#%s]Mana[/color]\n%d / %d\n[color=#%s]Dégâts[/color]\n%d\n[color=#%s]Vitesse[/color]\n%.1f" % [
		g, roundi(player.health.current), roundi(player.health.max_health),
		g, roundi(player.mana), roundi(player.max_mana),
		g, roundi(player.get_damage()), g, player.move_speed]


func _on_bag_clicked(cell: Control) -> void:
	var id: String = cell.get_meta("item", "")
	if id == "":
		return
	if GameData.item_slot(id) != "":
		player.equip(id)
	elif GameData.ITEMS[id].has("use"):
		player.use_item(id)
	_show_details(id)


func _on_equip_clicked(slot: String) -> void:
	if player.equipment[slot] != "":
		player.unequip(slot)


func _show_details(id: String) -> void:
	if id == "":
		_details.text = "[color=#%s]Survole un objet pour voir ses détails.\nClic : équiper ou boire · Clic sur l'équipement : retirer.[/color]" % TEXT_DIM.to_html(false)
		return
	var item: Dictionary = GameData.ITEMS[id]
	var tier_color: Color = GameData.TIER_COLORS.get(item.get("tier", 1), TEXT)
	var lines: PackedStringArray = ["[font_size=19][color=#%s]%s[/color][/font_size]  [color=#%s]%s · Rang %d[/color]" % [
		tier_color.to_html(false), item["name"], TEXT_DIM.to_html(false), item.get("type", ""), item.get("tier", 1)]]
	for stat in [["damage", "+%d dégâts"], ["max_health", "+%d vie max"], ["speed", "+%.1f vitesse"]]:
		if item.has(stat[0]):
			lines.append("[color=#%s]%s[/color]" % [GOOD.to_html(false), stat[1] % item[stat[0]]])
	lines.append(item.get("desc", ""))
	_details.text = "\n".join(lines)


# --- Artisanat -----------------------------------------------------------------

func _refresh_craft() -> void:
	var near := player.is_near_crafting_station()
	_craft_hint.text = "Brann est à tes côtés : tu peux fabriquer." if near else "Rejoins Brann l'artisan ou l'établi, à l'ouest de la place."
	_craft_hint.add_theme_color_override("font_color", GOOD if near else BAD)
	_clear(_recipe_list)
	var category := ""
	for recipe in GameData.RECIPES:
		if recipe.has("class") and recipe["class"] != GameData.selected_hero:
			continue  # les armes des autres classes ne sont pas proposées
		if recipe["category"] != category:
			category = recipe["category"]
			_recipe_list.add_child(_label(category.to_upper(), 13, GOLD))
		_recipe_list.add_child(_recipe_row(recipe))
	_refresh_craft_detail()


func _recipe_row(recipe: Dictionary) -> Control:
	var button := Button.new()
	button.custom_minimum_size = Vector2(250, 46)
	button.focus_mode = Control.FOCUS_NONE
	var selected: bool = recipe["id"] == _selected_recipe
	var style := _flat_style(Color(0.26, 0.19, 0.11, 0.95) if selected else Color(0.13, 0.11, 0.09, 0.9), 4.0)
	style.border_color = GOLD if selected else Color(0.25, 0.2, 0.15)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	for state in ["normal", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.21, 0.16, 0.11, 0.95)
	button.add_theme_stylebox_override("hover", hover)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = GameData.item_icon(recipe["output"])
	icon.custom_minimum_size = Vector2(38, 38)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var ready := player.inventory.has_all(recipe["inputs"])
	var label := _label(GameData.item_name(recipe["output"]), 16, TEXT if ready else TEXT_DIM)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if ready:
		var mark := _label("●", 12, GOOD)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mark)
		var pad := Control.new()
		pad.custom_minimum_size.x = 6
		row.add_child(pad)
	button.add_child(row)
	button.pressed.connect(func():
		_selected_recipe = recipe["id"]
		_craft_amount = 1
		_refresh_craft())
	return button


func _refresh_craft_detail() -> void:
	_clear(_craft_detail)
	var recipe := GameData.get_recipe(_selected_recipe)
	var item: Dictionary = GameData.ITEMS[recipe["output"]]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	var big := _make_slot(Vector2(88, 88))
	_fill_slot(big, recipe["output"], recipe["amount"])
	top.add_child(big)
	var info := VBoxContainer.new()
	info.add_child(_label(item["name"], 22, GameData.TIER_COLORS.get(item.get("tier", 1), TEXT)))
	info.add_child(_label("%s · Rang %d · %.1f s" % [item.get("type", ""), item.get("tier", 1), recipe["time"]], 14, TEXT_DIM))
	var desc := _label(item.get("desc", ""), 14, TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 240
	info.add_child(desc)
	for stat in [["damage", "+%d dégâts"], ["max_health", "+%d vie max"], ["speed", "+%.1f vitesse"]]:
		if item.has(stat[0]):
			info.add_child(_label(stat[1] % item[stat[0]], 14, GOOD))
	if item.has("use"):
		var effect: Dictionary = item["use"]
		info.add_child(_label("Rend %d points de %s" % [effect.values()[0], "vie" if effect.has("health") else "mana"], 14, GOOD))
	top.add_child(info)
	_craft_detail.add_child(top)

	_craft_detail.add_child(_separator())
	_craft_detail.add_child(_label("Ingrédients", 15, GOLD))
	var possible := 999
	for id in recipe["inputs"]:
		var per: int = recipe["inputs"][id]
		var need := per * _craft_amount
		var have := player.inventory.count(id)
		possible = mini(possible, have / per)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var slot := _make_slot(Vector2(44, 44))
		_fill_slot(slot, id, 0)
		row.add_child(slot)
		var name_l := _label(GameData.item_name(id), 15, TEXT)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_l)
		var count_l := _label("%d / %d" % [have, need], 16, GOOD if have >= need else BAD)
		count_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(count_l)
		_craft_detail.add_child(row)

	_craft_detail.add_child(_separator())
	var amount_row := HBoxContainer.new()
	amount_row.alignment = BoxContainer.ALIGNMENT_CENTER
	amount_row.add_theme_constant_override("separation", 8)
	amount_row.add_child(_button("−", func():
		_craft_amount = maxi(1, _craft_amount - 1)
		_refresh_craft_detail(), Vector2(40, 36)))
	var amount_l := _label("Quantité : %d" % _craft_amount, 16, TEXT)
	amount_l.custom_minimum_size.x = 120
	amount_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount_row.add_child(amount_l)
	amount_row.add_child(_button("+", func():
		_craft_amount = mini(99, _craft_amount + 1)
		_refresh_craft_detail(), Vector2(40, 36)))
	amount_row.add_child(_button("Max (%d)" % maxi(possible, 0), func():
		_craft_amount = maxi(1, possible)
		_refresh_craft_detail(), Vector2(90, 36)))
	_craft_detail.add_child(amount_row)

	var can := player.is_near_crafting_station() and possible >= _craft_amount
	var craft_button := _button("Arrêter" if player.is_crafting() else "Fabriquer", func():
		if player.is_crafting():
			player.cancel_craft()
		else:
			player.start_craft(_selected_recipe, _craft_amount)
		_refresh_craft_detail(), Vector2(260, 48), true)
	craft_button.disabled = not can and not player.is_crafting()
	craft_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_craft_detail.add_child(craft_button)


# --- Quête de classe --------------------------------------------------------------

var _quest_panel: PanelContainer
var _quest_title: Label
var _quest_steps: VBoxContainer


func _build_quest_tracker(root: Control) -> void:
	_quest_panel = PanelContainer.new()
	var style := _frame_style(12.0)
	style.bg_color = Color(0.07, 0.06, 0.05, 0.78)
	_quest_panel.add_theme_stylebox_override("panel", style)
	_quest_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_quest_panel.offset_left = -340
	_quest_panel.offset_right = -16
	_quest_panel.offset_top = 84
	_quest_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.add_child(_label("QUÊTE DE CLASSE", 12, TEXT_DIM))
	_quest_title = _label("", 18, GOLD)
	box.add_child(_quest_title)
	_quest_steps = VBoxContainer.new()
	_quest_steps.add_theme_constant_override("separation", 3)
	box.add_child(_quest_steps)
	_quest_panel.add_child(box)
	_quest_panel.visible = false
	root.add_child(_quest_panel)


func _refresh_quest() -> void:
	if _quest_panel == null or player.quest.is_empty():
		return
	var data := player.quest_data()
	_quest_panel.visible = true
	_quest_title.text = data["title"]
	_clear(_quest_steps)
	var steps: Array = data["steps"]
	var status := player.quest_status()
	for i in steps.size():
		var done: bool = player.quest["done"] or i < player.quest["step"]
		var current: bool = not done and i == player.quest["step"]
		var text := GameData.quest_step_text(steps[i])
		if current and status.get("target", 1) > 1:
			text += "  %d/%d" % [status["current"], status["target"]]
		var row := _label(("✔  " if done else "▸  " if current else "·  ") + text, 14,
			GOOD if done else TEXT if current else TEXT_DIM)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size.x = 296
		_quest_steps.add_child(row)
	if player.quest["done"]:
		_quest_steps.add_child(_label("Récompense obtenue : %s" % GameData.item_name(data["weapon"]), 14, GOLD))
	else:
		var reward := HBoxContainer.new()
		reward.add_theme_constant_override("separation", 8)
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(data["weapon"])
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		reward.add_child(icon)
		var reward_label := _label("Récompense : %s" % GameData.item_name(data["weapon"]), 14, GameData.TIER_COLORS[3])
		reward_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		reward.add_child(reward_label)
		_quest_steps.add_child(reward)


## Fenêtre d'introduction de la quête (au premier lancement du personnage).
func show_quest_intro() -> void:
	var data := player.quest_data()
	if data.is_empty():
		return
	var popup := _story_popup(data["title"], "Brann l'artisan", data["intro"], data["weapon"], "Accepter la quête")
	popup.name = "QuestIntro"


func _on_quest_completed(weapon_id: String) -> void:
	_story_popup("Quête terminée !", "Brann l'artisan",
		"Voilà ton arme, forgée pour toi seul. Elle est déjà dans ta main : va montrer aux loups de quoi tu es capable !",
		weapon_id, "Merci, Brann !")


func _story_popup(title: String, speaker: String, text: String, item_id: String, button_text: String) -> PanelContainer:
	var root: Control = get_child(0)
	var panel := PanelContainer.new()
	var style := _frame_style(22.0)
	style.border_color = GOLD
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = -190
	panel.offset_bottom = 150
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := _label(title, 26, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	box.add_child(_separator())
	box.add_child(_label(speaker, 15, TEXT_DIM))
	var body := _label("« %s »" % text, 16, TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 550
	box.add_child(body)
	var reward := HBoxContainer.new()
	reward.alignment = BoxContainer.ALIGNMENT_CENTER
	reward.add_theme_constant_override("separation", 12)
	var slot := _make_slot(Vector2(64, 64))
	_fill_slot(slot, item_id, 0)
	reward.add_child(slot)
	var info := VBoxContainer.new()
	info.add_child(_label(GameData.item_name(item_id), 19, GameData.TIER_COLORS[3]))
	info.add_child(_label("+%d dégâts · arme de %s" % [GameData.ITEMS[item_id].get("damage", 0), GameData.hero_name(GameData.selected_hero)], 14, GOOD))
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reward.add_child(info)
	box.add_child(reward)
	var ok := _button(button_text, func(): panel.queue_free(), Vector2(240, 46), true)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(ok)
	root.add_child(panel)
	panel.modulate.a = 0.0
	panel.create_tween().tween_property(panel, "modulate:a", 1.0, 0.35)
	return panel


# --- Construction de l'interface -----------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Nom du personnage en haut à gauche
	var name_panel := PanelContainer.new()
	name_panel.add_theme_stylebox_override("panel", _frame_style(10.0))
	name_panel.position = Vector2(16, 14)
	var name_box := VBoxContainer.new()
	name_box.add_child(_label(GameData.player_name, 20, GOLD))
	name_box.add_child(_label("%s · Niveau 1" % GameData.hero_name(GameData.selected_hero), 14, TEXT_DIM))
	name_panel.add_child(name_box)
	root.add_child(name_panel)

	# Aide (haut droite)
	var help := _label("Clic : bouger, récolter, attaquer, parler\nEspace : roulade · Q W : compétences · 1 2 : potions\nI : inventaire · C : artisan · Molette : zoom", 13, TEXT)
	help.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help.offset_left = -400
	help.offset_right = -16
	help.offset_top = 14
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	help.add_theme_constant_override("outline_size", 5)
	root.add_child(help)

	_build_bottom_bar(root)

	# Messages (au-dessus du globe de vie)
	_log = VBoxContainer.new()
	_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.offset_left = 20
	_log.offset_bottom = -ORB_SIZE - 40
	_log.offset_top = _log.offset_bottom
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log)

	# Barre de récolte / fabrication
	var progress_box := VBoxContainer.new()
	progress_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	progress_box.offset_left = -150
	progress_box.offset_right = 150
	progress_box.offset_top = -150
	progress_box.offset_bottom = -106
	progress_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_label = _label("", 14, TEXT)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_progress_label.add_theme_constant_override("outline_size", 5)
	_progress_label.visible = false
	_progress_bar = ProgressBar.new()
	_progress_bar.max_value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size.y = 14
	_progress_bar.add_theme_stylebox_override("background", _flat_style(Color(0, 0, 0, 0.7)))
	_progress_bar.add_theme_stylebox_override("fill", _flat_style(GOLD))
	_progress_bar.visible = false
	progress_box.add_child(_progress_label)
	progress_box.add_child(_progress_bar)
	root.add_child(progress_box)

	_build_inventory(root)
	_build_craft(root)
	_build_quest_tracker(root)
	_show_details("")


func _build_bottom_bar(root: Control) -> void:
	# Bandeau entre les deux globes
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -360
	bar.offset_right = 360
	bar.offset_top = -92
	bar.offset_bottom = -12
	bar.add_theme_stylebox_override("panel", _frame_style(10.0))
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 10)
	bar.add_child(slots)
	root.add_child(bar)

	_skill_slots["q"] = _skill_slot(slots, "Q", GameData.item_icon("stone_sword"), Player.ABILITIES["q"])
	_skill_slots["w"] = _skill_slot(slots, "W", GameData.item_icon("leather_armor"), Player.ABILITIES["w"])
	slots.add_child(_spacer(18))
	_skill_slots["1"] = _skill_slot(slots, "1", GameData.item_icon("potion_health"), {"name": "Potion de soin", "desc": "Rend 45 points de vie."})
	_skill_slots["2"] = _skill_slot(slots, "2", GameData.item_icon("potion_mana"), {"name": "Potion de mana", "desc": "Rend 45 points de mana."})
	_skill_slots["roll"] = _skill_slot(slots, "Espace", GameData.item_icon("leather_boots"), {"name": "Roulade", "desc": "Roule vers la souris. Tu es invulnérable pendant la roulade."})
	slots.add_child(_spacer(12))
	slots.add_child(_button("Sac (I)", func():
		_inventory_window.visible = not _inventory_window.visible
		_refresh_panels(), Vector2(100, 56)))
	slots.add_child(_button("Artisan (C)", func():
		_craft_window.visible = not _craft_window.visible
		_refresh_panels(), Vector2(110, 56)))

	_orbs["health"] = _orb(root, true, Color(0.95, 0.18, 0.14), Color(0.32, 0.02, 0.03), "Vie")
	_orbs["mana"] = _orb(root, false, Color(0.25, 0.45, 1.0), Color(0.03, 0.05, 0.3), "Mana")


func _orb(root: Control, left: bool, top: Color, bottom: Color, title: String) -> Dictionary:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT if left else Control.PRESET_BOTTOM_RIGHT)
	var margin := 18.0
	if left:
		holder.offset_left = margin
		holder.offset_right = margin + ORB_SIZE
	else:
		holder.offset_left = -margin - ORB_SIZE
		holder.offset_right = -margin
	holder.offset_top = -margin - ORB_SIZE
	holder.offset_bottom = -margin
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	# Cadre doré
	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = -8
	frame.offset_top = -8
	frame.offset_right = 8
	frame.offset_bottom = 8
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.1, 0.08, 0.06)
	frame_style.set_corner_radius_all(int(ORB_SIZE))
	frame_style.corner_detail = 24
	frame_style.border_color = GOLD
	frame_style.set_border_width_all(4)
	frame_style.shadow_color = Color(0, 0, 0, 0.6)
	frame_style.shadow_size = 10
	frame.add_theme_stylebox_override("panel", frame_style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	var orb := ColorRect.new()
	orb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = ORB_SHADER
	mat.set_shader_parameter("liquid_top", top)
	mat.set_shader_parameter("liquid_bottom", bottom)
	orb.material = mat
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(orb)
	var title_l := _label(title.to_upper(), 13, GOLD)
	title_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title_l.offset_left = -60
	title_l.offset_right = 60
	title_l.offset_top = -26
	title_l.offset_bottom = -6
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	title_l.add_theme_constant_override("outline_size", 5)
	holder.add_child(title_l)
	var label := _label("", 18, Color.WHITE)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.offset_left = -80
	label.offset_right = 80
	label.offset_top = -6
	label.offset_bottom = 20
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	holder.add_child(label)
	return {"mat": mat, "label": label}


func _skill_slot(parent: Control, key_text: String, icon_tex: Texture2D, info: Dictionary) -> Dictionary:
	var slot := _make_slot(Vector2(SLOT_SIZE, SLOT_SIZE))
	var icon: TextureRect = slot.get_node("Icon")
	icon.texture = icon_tex
	var cool := ColorRect.new()
	cool.color = Color(0, 0, 0, 0.65)
	cool.anchor_right = 1.0
	cool.anchor_bottom = 1.0
	cool.anchor_top = 1.0
	cool.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(cool)
	var key_l := _label(key_text, 13, GOLD)
	key_l.position = Vector2(5, 2)
	key_l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	key_l.add_theme_constant_override("outline_size", 4)
	slot.add_child(key_l)
	var cd := _label("", 22, Color.WHITE)
	cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cd.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	cd.add_theme_constant_override("outline_size", 5)
	slot.add_child(cd)
	var count: Label = slot.get_node("Count")
	slot.move_child(count, slot.get_child_count() - 1)
	if info.has("mana"):
		count.text = "%d" % info["mana"]
		count.add_theme_color_override("font_color", Color(0.55, 0.7, 1.0))
	var extra := "\nMana : %d · Recharge : %d s" % [info["mana"], info["cooldown"]] if info.has("mana") else ""
	slot.tooltip_text = "%s\n%s%s" % [info["name"], info["desc"], extra]
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if key_text == "Espace":
				player.roll(Vector3.ZERO)
			elif key_text in ["1", "2"]:
				player.use_item("potion_health" if key_text == "1" else "potion_mana")
			else:
				player.use_ability(key_text.to_lower()))
	parent.add_child(slot)
	return {"cool": cool, "label": cd, "count": count, "icon": icon}


func _build_inventory(root: Control) -> void:
	_inventory_window = _window(root, "Inventaire", Vector2(410, 58), false)
	var body: VBoxContainer = _inventory_window.get_node("Body")

	# Équipement : 5 emplacements en silhouette, statistiques à gauche
	var doll := Control.new()
	doll.custom_minimum_size = Vector2(380, 178)
	body.add_child(doll)
	var positions := {"head": Vector2(190, 0), "weapon": Vector2(120, 62), "armor": Vector2(190, 62),
		"offhand": Vector2(260, 62), "feet": Vector2(190, 124)}
	for slot in positions:
		var cell := _make_slot(Vector2(SLOT_SIZE, SLOT_SIZE))
		cell.position = positions[slot]
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		var slot_name: String = slot
		cell.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed:
				_on_equip_clicked(slot_name))
		cell.mouse_entered.connect(func(): _show_details(cell.get_meta("item", "")))
		doll.add_child(cell)
		_equip_slots[slot] = cell
	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.position = Vector2(0, 0)
	_stats_label.size = Vector2(110, 178)
	_stats_label.add_theme_font_size_override("normal_font_size", 13)
	_stats_label.add_theme_color_override("default_color", TEXT)
	_stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	doll.add_child(_stats_label)

	body.add_child(_separator())
	_bag_grid = GridContainer.new()
	_bag_grid.columns = BAG_COLUMNS
	_bag_grid.add_theme_constant_override("h_separation", 6)
	_bag_grid.add_theme_constant_override("v_separation", 6)
	for i in BAG_SLOTS:
		var cell := _make_slot(Vector2(SLOT_SIZE, SLOT_SIZE))
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				_on_bag_clicked(cell))
		cell.mouse_entered.connect(func(): _show_details(cell.get_meta("item", "")))
		_bag_grid.add_child(cell)
	var center := CenterContainer.new()
	center.add_child(_bag_grid)
	body.add_child(center)
	body.add_child(_separator())
	_details = RichTextLabel.new()
	_details.bbcode_enabled = true
	_details.scroll_active = false
	_details.custom_minimum_size = Vector2(380, 64)
	_details.add_theme_font_size_override("normal_font_size", 14)
	_details.add_theme_font_size_override("bold_font_size", 14)
	_details.add_theme_color_override("default_color", TEXT)
	body.add_child(_details)


func _build_craft(root: Control) -> void:
	_craft_window = _window(root, "Brann l'artisan", Vector2(700, 104), true)
	var body: VBoxContainer = _craft_window.get_node("Body")
	_craft_hint = _label("", 14, GOOD)
	body.add_child(_craft_hint)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(270, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_recipe_list = VBoxContainer.new()
	_recipe_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_recipe_list)
	columns.add_child(scroll)
	var detail_panel := PanelContainer.new()
	detail_panel.add_theme_stylebox_override("panel", _flat_style(Color(0.05, 0.04, 0.035, 0.7), 12.0))
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_detail = VBoxContainer.new()
	_craft_detail.add_theme_constant_override("separation", 8)
	detail_panel.add_child(_craft_detail)
	columns.add_child(detail_panel)


## Fenêtre ancrée en haut à gauche ou à droite. size.x : largeur, size.y : marge du haut.
func _window(root: Control, title: String, size: Vector2, left: bool) -> PanelContainer:
	var window := PanelContainer.new()
	window.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if left else Control.PRESET_TOP_RIGHT)
	if left:
		window.offset_left = 24
		window.offset_right = 24 + size.x
	else:
		window.offset_left = -24 - size.x
		window.offset_right = -24
		window.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	window.offset_top = size.y
	window.offset_bottom = size.y
	window.add_theme_stylebox_override("panel", _frame_style(14.0))
	window.visible = false
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	var title_l := _label(title, 22, GOLD)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_l)
	header.add_child(_button("✕", func(): window.visible = false, Vector2(34, 30)))
	body.add_child(header)
	body.add_child(_separator())
	window.add_child(body)
	root.add_child(window)
	return window


## Case d'objet : fond sombre, icône, quantité en bas à droite.
func _make_slot(size: Vector2) -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = size
	slot.size = size
	slot.add_theme_stylebox_override("panel", _slot_style(Color(0.3, 0.25, 0.18)))
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 3
	icon.offset_top = 3
	icon.offset_right = -3
	icon.offset_bottom = -3
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	var placeholder := _label("", 11, Color(0.45, 0.4, 0.33))
	placeholder.name = "Placeholder"
	placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot.add_child(placeholder)
	var count := _label("", 14, Color.WHITE)
	count.name = "Count"
	count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	count.offset_left = -40
	count.offset_top = -21
	count.offset_right = -4
	count.offset_bottom = -2
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	count.add_theme_constant_override("outline_size", 5)
	slot.add_child(count)
	return slot


func _fill_slot(slot: Control, id: String, count: int, placeholder := "") -> void:
	slot.set_meta("item", id)
	(slot.get_node("Icon") as TextureRect).texture = GameData.item_icon(id) if id != "" else null
	(slot.get_node("Count") as Label).text = str(count) if count > 1 else ""
	(slot.get_node("Placeholder") as Label).text = placeholder if id == "" else ""
	var border := Color(0.3, 0.25, 0.18)
	if id != "":
		border = GameData.TIER_COLORS.get(GameData.ITEMS.get(id, {}).get("tier", 1), border).darkened(0.3)
	slot.add_theme_stylebox_override("panel", _slot_style(border))
	slot.tooltip_text = "" if id == "" else GameData.item_name(id)


func _slot_style(border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SLOT_BG
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	return style


func _frame_style(padding: float) -> StyleBoxFlat:
	var style := _flat_style(PANEL_BG, padding)
	style.border_color = GOLD_DARK
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 8
	return style


func _flat_style(color: Color, padding: float = 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(padding)
	return style


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _spacer(width: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.x = width
	return gap


func _separator() -> HSeparator:
	var sep := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = GOLD_DARK
	line.thickness = 1
	sep.add_theme_stylebox_override("separator", line)
	return sep


func _button(text: String, callback: Callable, min_size := Vector2(0, 32), primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	var base := _flat_style(Color(0.42, 0.28, 0.12) if primary else Color(0.2, 0.16, 0.12), 6.0)
	base.border_color = GOLD if primary else GOLD_DARK
	base.set_border_width_all(1)
	base.set_corner_radius_all(4)
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = base.bg_color.lightened(0.15)
	var disabled := base.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.14, 0.13, 0.12)
	disabled.border_color = Color(0.25, 0.22, 0.2)
	button.add_theme_stylebox_override("normal", base)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", TEXT_DIM.darkened(0.3))
	button.pressed.connect(callback)
	return button


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
