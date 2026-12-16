extends CanvasLayer
## Interface du joueur, construite par code :
## - barre centrale avec les 3 compétences de l'arme (Q W E), les potions et la roulade,
##   la barre d'expérience, et les globes de vie et de mana collés de chaque côté ;
## - portrait (nom, niveau), minimap avec la zone, suivi des quêtes, cadre de la cible ;
## - inventaire (I), ateliers par onglets (C), coffre de la banque, journal de quêtes (J) ;
## - infobulles détaillées sur les objets et les compétences, aide au survol du monde ;
## - fenêtres de dialogue des quêtes, bannières de zone et de niveau.

const MAX_LOG_LINES := 7
const BAG_COLUMNS := 8
const BAG_SLOTS := 40
const SLOT_SIZE := 52.0
const PANEL_W := 300.0
const PANEL_H := 150.0
const PANEL_X := 244.0
const ORB_FRAME := Vector2(282, 250)
const INV_WIDTH := 452.0 ## colonne du sac (mode compact)
const INV_FULL := 860.0 ## fenêtre complète : héros + sac
const INV_LEFT := 380.0
const BAG_FILTERS := [["all", "Tout", []], ["gear", "Équipement", ["Arme", "Arme de classe", "Bouclier", "Tête", "Torse", "Pieds", "Outil", "Monture"]],
	["use", "Consommables", ["Potion", "Nourriture"]], ["mat", "Matériaux", ["Matériau", "Ressource", "Trophée"]], ["misc", "Divers", []]]
const BAG_SLOT := 49.0
const SLOT_KEYS := ["q", "w", "e", "rmb"]
const BAR_W := 780.0
const BAR_H := 118.0
const ORB_R := 70.0
const ORB_Y := 82.0 ## hauteur du centre des globes depuis le bas
const FOODS := ["berries", "grilled_fish", "fish_stew"]

const GOLD := Color(0.86, 0.70, 0.38)
const GOLD_DARK := Color(0.45, 0.34, 0.18)
const PANEL_BG := Color(0.07, 0.062, 0.056, 0.96)
const SLOT_BG := Color(0.05, 0.045, 0.04, 0.95)
const TEXT := Color(0.93, 0.89, 0.80)
const TEXT_DIM := Color(0.62, 0.58, 0.50)
const GOOD := Color(0.55, 0.88, 0.45)
const BAD := Color(0.95, 0.42, 0.36)
const XP_COLOR := Color(0.72, 0.5, 1.0)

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
var root: Control

var _orbs := {} ## "health"/"mana" -> {"mat": ShaderMaterial, "label": Label}
var _skill_slots := {} ## clé -> {"cool", "label", "icon", "count", "slot"}
var _flasks: Array[Control] = []
var _food_slots := {}
var _attack_slot: ActionSlot
var _action_bar: ActionBar
var _skill_chooser: PanelContainer
var _pause_menu: PanelContainer
var _settings_menu: SettingsMenu
var _extra_windows: Array = []
var _silver_label: Label
var _dungeon_window: PanelContainer
var _dungeon_list: VBoxContainer
var _stable_window: PanelContainer
var _stable_list: VBoxContainer
var _calendar_window: PanelContainer
var _calendar: AdventBoard
var _dungeon_tracker: PanelContainer
var _dungeon_title: Label
var _dungeon_status: Label
var _dungeon_silver: Label
var _current_dungeon: Dungeon
var _combo := 0
var _combo_timer := 0.0
var _combo_best := 0
var _combo_box: Control
var _combo_count: Label
var _combo_title: Label
var _combo_bar: ColorRect
var _streak := 0
var _streak_timer := 0.0
var _hurt: ColorRect
var _hurt_amount := 0.0
var _xp_label: Label
var _level_label: Label
var _portrait_level: Label
var _progress_bar: ProgressBar
var _progress_label: Label
var _log: VBoxContainer
var _tooltip: PanelContainer
var _tooltip_text: RichTextLabel
var _hover_hint: Label
var _hover_timer := 0.0
var _target_frame: PanelContainer
var _target_name: Label
var _target_info: Label
var _target_fill: ColorRect
var _zone_label: Label
var _minimap: Minimap
var _world_map_window: PanelContainer
var _banner: VBoxContainer

var _inventory_window: PanelContainer
var _bag_grid: GridContainer
var _equip_slots := {}
var _destiny_window: PanelContainer
var _destiny: DestinyBoard
var _preview: CharacterPreview
var _inv_subtitle: Label
var _bag_count: Label
var _weight_label: Label
var _weight_bar: ProgressBar
var _bag_view: Control
var _collection_view: Control
var _collection_list: VBoxContainer
var _inv_tab := "bag"
var _inv_tab_buttons := {}
var _inv_left: VBoxContainer ## colonne du héros (cachée en mode compact)
var _inv_compact := false
var _inv_stats: GridContainer
var _inv_level_badge: Label
var _inv_xp_bar: ProgressBar
var _inv_money: HBoxContainer
var _inv_weapon_card: VBoxContainer
var _inv_hint: Label
var _bag_filter := "all"
var _bag_filter_buttons := {}
var _bag_selected := ""
var _bag_click_ms := 0
var _item_detail: PanelContainer
var _weapons_view: Control
var _weapons_list: VBoxContainer
var _inv_title: Label
var _portrait_title: Label
var _portrait: PortraitPlate
var _portrait_bust: CharacterPreview
var _portrait_vip: Label

var _craft_window: PanelContainer
var _craft_tabs: HBoxContainer
var _recipe_list: VBoxContainer
var _craft_detail: VBoxContainer
var _craft_hint: Label
var _craft_title: Label
var _station := "forge"
var _selected_recipe := "plank"
var _craft_amount := 1
var _craft_refresh_timer := 0.0

var _bank_window: PanelContainer
var _bank_grid: GridContainer
var _quest_window: PanelContainer
var _quest_log: VBoxContainer
var _quest_tracker: VBoxContainer
var _combat_meter: CombatMeter
var _dialog: PanelContainer


func setup(target: Player) -> void:
	add_to_group("hud")
	player = target
	_build()
	player.health.changed.connect(_on_health_changed)
	player.mana_changed.connect(_on_mana_changed)
	player.inventory.changed.connect(_refresh_panels)
	player.bank.changed.connect(_refresh_panels)
	player.equipment_changed.connect(_on_equipment_changed)
	player.weapon_progress.connect(func(_id): if _inventory_window.visible: _refresh_stats())
	player.message.connect(add_message)
	player.gather_progress.connect(_on_progress.bind("Récolte"))
	player.craft_progress.connect(_on_progress.bind("Fabrication"))
	player.station_opened.connect(_on_station_opened)
	player.bank_opened.connect(_on_bank_opened)
	player.quests_changed.connect(_refresh_quests)
	player.quest_finished.connect(_on_quest_finished)
	player.npc_dialog.connect(_on_npc_dialog)
	player.xp_changed.connect(_on_xp_changed)
	player.level_up.connect(_on_level_up)
	player.zone_changed.connect(_on_zone_changed)
	player.skills_changed.connect(_on_equipment_changed)
	player.hit_landed.connect(_on_hit_landed)
	player.killed_mob.connect(_on_killed_mob)
	player.silver_changed.connect(func(amount: int): _silver_label.text = _silver_text(amount))
	player.gold_changed.connect(func(_amount: int): _silver_label.text = _silver_text(player.silver))
	player.premium_changed.connect(func():
		_silver_label.text = _silver_text(player.silver)
		_refresh_portrait_vip()
		_refresh_admin())
	player.island_npc.connect(_on_island_npc)
	player.jeweler_opened.connect(open_gems)
	player.auction_opened.connect(open_auction)
	player.auction_changed.connect(func():
		if _auction_window and _auction_window.visible:
			_refresh_auction())
	player.stable_opened.connect(func():
		_refresh_stable()
		_stable_window.visible = true
		Sfx.play("open"))
	player.mounts_changed.connect(_refresh_stable)
	player.load_changed.connect(_refresh_weight)
	player.collection_changed.connect(_on_collection_changed)
	_on_collection_changed()
	_refresh_weight()
	_silver_label.text = _silver_text(player.silver)
	_refresh_portrait_vip()
	player.took_hit.connect(func(amount: float):
		_hurt_amount = clampf(_hurt_amount + 0.35 + amount / maxf(1.0, player.health.max_health) * 3.0, 0.0, 1.0))
	player.skill_used.connect(func(key: String):
		if _skill_slots.has(key):
			_skill_slots[key]["slot"].punch())
	_on_health_changed(player.health.current, player.health.max_health)
	_on_mana_changed(player.mana, player.max_mana)
	_on_xp_changed(player.xp, player.xp_needed(), player.level)
	_on_equipment_changed()
	_refresh_quests()
	add_message("Bienvenue à Vaelmyr, %s ! Joyeux Noël !" % GameData.player_name)
	add_message("Les « ! » au-dessus des habitants : ils ont une quête pour toi.")


func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("toggle_inventory"):
		_toggle(_inventory_window)
	elif event.is_action_pressed("toggle_craft"):
		if not _craft_window.visible:
			var near := player.nearby_station()
			if near != "":
				_station = near
		_toggle(_craft_window)
	elif event.is_action_pressed("toggle_quests"):
		_toggle(_quest_window)
	elif event.is_action_pressed("toggle_destiny"):
		_toggle(_destiny_window)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		_toggle(_admin_window)
		_refresh_admin()
	elif event.is_action_pressed("toggle_map"):
		_toggle(_world_map_window)
	elif event.is_action_pressed("toggle_mount"):
		player.toggle_mount()
	elif event.is_action_pressed("toggle_shop"):
		_toggle(_shop_window)
		_refresh_shop()
	elif event.is_action_pressed("toggle_character"):
		toggle_character_sheet()
	elif event.is_action_pressed("toggle_gems"):
		if _inventory_window.visible and _inv_tab == "gems":
			_inventory_window.visible = false
		else:
			open_inventory_tab("gems")
	elif event.is_action_pressed("toggle_auction"):
		if _auction_window.visible:
			_auction_window.visible = false
		else:
			open_auction()
	elif event.is_action_pressed("toggle_calendar"):
		if _calendar_window.visible:
			_calendar_window.visible = false
		else:
			open_calendar()
	elif event.is_action_pressed("pause_menu"):
		var any_open := false
		for window in _windows():
			if window and window.visible:
				any_open = true
				window.visible = false
		_hide_tooltip()
		if not any_open:
			_pause_menu.visible = true
			Sfx.play("open")
		get_viewport().set_input_as_handled()


## Une fenêtre ou un dialogue est ouvert : la molette ne zoome plus la caméra.
func is_busy() -> bool:
	if is_instance_valid(_dialog) and _dialog.visible:
		return true
	for window in _windows():
		if window and window.visible:
			return true
	return false


## Toutes les fenêtres qu'Échap (ou Start) referme.
func _windows() -> Array:
	return [_inventory_window, _craft_window, _bank_window, _quest_window, _destiny_window, _skill_chooser,
		_world_map_window, _pause_menu, _settings_menu, _dungeon_window, _stable_window, _calendar_window] + _extra_windows


## Menu Échap : reprendre, paramètres, retour à la sélection, quitter.
func _build_pause_menu() -> void:
	_pause_menu = PanelContainer.new()
	var style := _frame_style(22.0)
	style.border_color = GOLD
	style.bg_color = Color(0.05, 0.045, 0.05, 0.96)
	_pause_menu.add_theme_stylebox_override("panel", style)
	_pause_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause_menu.offset_left = -170
	_pause_menu.offset_right = 170
	_pause_menu.offset_top = -240
	_pause_menu.offset_bottom = 240
	_pause_menu.visible = false
	_pause_menu.z_index = 60
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var title := _label("Vaelmyr", 30, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(_separator())
	box.add_child(_button("Reprendre", func(): _pause_menu.visible = false, Vector2(280, 44), true))
	box.add_child(_button("Paramètres", func():
		_pause_menu.visible = false
		_settings_menu.visible = true, Vector2(280, 44)))
	box.add_child(_button("Boutique (B)", func():
		_pause_menu.visible = false
		_shop_window.visible = true
		_refresh_shop(), Vector2(280, 44)))
	box.add_child(_button("Panneau admin (F9)", func():
		_pause_menu.visible = false
		_admin_window.visible = true
		_refresh_admin(), Vector2(280, 44)))
	box.add_child(_button("Calendrier de l'Avent", func():
		_pause_menu.visible = false
		open_calendar(), Vector2(280, 44)))
	box.add_child(_button("Changer de personnage", func():
		var main := get_tree().current_scene
		if main.has_method("save_game"):
			main.save_game()
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/character_select.tscn"), Vector2(280, 44)))
	box.add_child(_button("Quitter le jeu", func():
		var main := get_tree().current_scene
		if main.has_method("save_game"):
			main.save_game()
		get_tree().quit(), Vector2(280, 44)))
	_pause_menu.add_child(box)
	root.add_child(_pause_menu)
	_settings_menu = SettingsMenu.new()
	_settings_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_settings_menu.offset_left = -380
	_settings_menu.offset_right = 380
	_settings_menu.offset_top = -300
	_settings_menu.offset_bottom = 300
	_settings_menu.visible = false
	_settings_menu.z_index = 70
	root.add_child(_settings_menu)


# --- Argent, donjons, écurie, calendrier ----------------------------------------------

func _silver_text(amount: int) -> String:
	var text := "◉ %s argent   ✦ %s or" % [_thousands(amount), _thousands(player.gold if player else 0)]
	if player and player.is_premium():
		text += "   ★ VIP %d" % player.vip_level()
	return text


static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


func _center_window(title: String, size: Vector2) -> PanelContainer:
	var window := _window(title, Vector2(0, 0), true)
	window.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	window.offset_left = -size.x * 0.5
	window.offset_right = size.x * 0.5
	window.offset_top = -size.y * 0.5
	window.offset_bottom = size.y * 0.5
	window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	window.grow_vertical = Control.GROW_DIRECTION_BOTH
	window.z_index = 20
	return window


func _build_dungeon_picker() -> void:
	_dungeon_window = _center_window("Portail des donjons", Vector2(820, 640))
	var body: VBoxContainer = _dungeon_window.get_node("Body")
	_dungeon_list = VBoxContainer.new()
	_dungeon_list.add_theme_constant_override("separation", 8)
	body.add_child(_dungeon_list)


func open_dungeon_picker() -> void:
	_clear(_dungeon_list)
	_dungeon_list.add_child(_section_title("Tour de l'Ombre"))
	_dungeon_list.add_child(_tower_card())
	_dungeon_list.add_child(_section_title("Donjons de la vallée"))
	for id in Content.DUNGEON_ORDER:
		var info: Dictionary = Content.DUNGEONS[id]
		var row := PanelContainer.new()
		var style := _flat_style(Color(0.1, 0.088, 0.078, 0.95), 8.0)
		style.border_color = Color(info["color"]).darkened(0.2)
		style.border_width_left = 4
		style.set_corner_radius_all(3)
		row.add_theme_stylebox_override("panel", style)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var badge := _outlined(_label("T%d" % info["tier"], 22, info["color"]))
		badge.custom_minimum_size = Vector2(44, 0)
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(badge)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override("separation", 0)
		text.add_child(_label(info["name"], 17, GOLD))
		var bosses: String = GameData.MOBS[info["boss"]]["name"]
		text.add_child(_label("Niveau %d · %d vagues + chef (%s) · coffre %d argent" % [
			info["level"], info["waves"].size(), bosses, info["bonus"]], 12, TEXT_DIM))
		h.add_child(text)
		var id_copy: String = id
		var enter := _button("Entrer", func():
			_dungeon_window.visible = false
			get_tree().current_scene.enter_dungeon(id_copy), Vector2(100, 36))
		enter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if player.level < int(info["level"]) - 2:
			enter.text = "Niv %d" % info["level"]
			enter.disabled = true
		h.add_child(enter)
		row.add_child(h)
		_dungeon_list.add_child(row)
	_dungeon_window.visible = true
	Sfx.play("open")


## Carte de la Tour de l'Ombre : la tour dessinée (un étage par élément), ses quatre étages et l'entrée.
func _tower_card() -> PanelContainer:
	var card := PanelContainer.new()
	var style := _flat_style(Color(0.075, 0.06, 0.1, 0.97), 12.0)
	style.border_color = Color(0.55, 0.4, 0.85)
	style.set_border_width_all(1)
	style.border_width_left = 4
	style.set_corner_radius_all(4)
	style.shadow_color = Color(0.45, 0.25, 0.85, 0.25)
	style.shadow_size = 10
	card.add_theme_stylebox_override("panel", style)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var art := Control.new()
	art.custom_minimum_size = Vector2(170, 300)
	art.draw.connect(_draw_tower.bind(art))
	h.add_child(art)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	right.add_child(_outlined(_label("Tour de l'Ombre", 24, Color(0.82, 0.7, 1.0))))
	right.add_child(_wrap_label("Quatre étages, quatre donjons élémentaires. Chaque monstre lâche la poussière de son étage, et chaque seigneur une gemme. Les poussières améliorent tes gemmes (atelier des gemmes, touche G).", 13, TEXT))
	for i in Content.TOWER_ORDER.size():
		var id: String = Content.TOWER_ORDER[i]
		var info: Dictionary = Content.TOWER[id]
		var open := player.tower_floor_open(id)
		var cleared := player.tower_cleared.has(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dust := TextureRect.new()
		dust.texture = GameData.item_icon("dust_" + info["element"])
		dust.custom_minimum_size = Vector2(30, 30)
		dust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dust.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dust.modulate = Color.WHITE if open else Color(0.4, 0.4, 0.45)
		row.add_child(dust)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_label("Étage %d · %s" % [i + 1, info["name"]], 15, info["color"] if open else TEXT_DIM))
		var state := "vaincu ✓" if cleared else ("ouvert" if open else "scellé : vaincs l'étage %d" % i)
		col.add_child(_label("Tier %d · niveau %d · %s · %s" % [info["tier"], info["level"],
			GameData.item_name("dust_" + info["element"]), state], 12, GOOD if cleared else TEXT_DIM))
		row.add_child(col)
		var id_copy := id
		var go := _button("Entrer", func():
			_dungeon_window.visible = false
			get_tree().current_scene.enter_dungeon(id_copy), Vector2(84, 30))
		go.disabled = not open
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(go)
		right.add_child(row)
	var hall := _button("Entrer dans la tour", func():
		_dungeon_window.visible = false
		get_tree().current_scene.enter_dungeon(Content.TOWER_HALL), Vector2(240, 40), true)
	hall.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.add_child(hall)
	h.add_child(right)
	card.add_child(h)
	return card


func _draw_tower(art: Control) -> void:
	var w := art.size.x
	var base_y := art.size.y - 8.0
	var t := Time.get_ticks_msec() * 0.001
	# Lune et étoiles
	art.draw_circle(Vector2(w - 26, 26), 14.0, Color(0.85, 0.82, 1.0, 0.85))
	art.draw_circle(Vector2(w - 20, 22), 12.0, Color(0.075, 0.06, 0.1))
	for k in 14:
		var p := Vector2(fmod(k * 53.7, w), fmod(k * 29.3, 120.0))
		art.draw_circle(p, 1.0 + (k % 3) * 0.4, Color(1, 1, 1, 0.35 + 0.3 * sin(t * 2.0 + k)))
	# Socle rocheux
	art.draw_colored_polygon(PackedVector2Array([Vector2(8, base_y), Vector2(w - 8, base_y), Vector2(w - 30, base_y - 22),
		Vector2(30, base_y - 26)]), Color(0.16, 0.13, 0.2))
	# Quatre étages qui s'affinent, chacun à la couleur de son élément
	var floor_h := 52.0
	for i in Content.TOWER_ORDER.size():
		var id: String = Content.TOWER_ORDER[i]
		var info: Dictionary = Content.TOWER[id]
		var open := player.tower_floor_open(id)
		var half := 44.0 - i * 6.0
		var y1 := base_y - 22.0 - i * floor_h
		var y0 := y1 - floor_h
		var cx := w * 0.5
		var stone := Color(0.2, 0.17, 0.26).lerp(Color(info["color"]), 0.12 if open else 0.0)
		art.draw_colored_polygon(PackedVector2Array([Vector2(cx - half, y1), Vector2(cx + half, y1),
			Vector2(cx + half - 4, y0), Vector2(cx - half + 4, y0)]), stone)
		art.draw_line(Vector2(cx - half - 4, y0 + 2), Vector2(cx + half + 4, y0 + 2), Color(0.32, 0.27, 0.4), 4.0)
		# Fenêtre de l'étage : lumière de l'élément si ouvert
		var glow: Color = info["color"] if open else Color(0.25, 0.23, 0.3)
		var win := Rect2(cx - 8, y0 + 16, 16, 22)
		if open:
			art.draw_circle(win.get_center(), 18.0, Color(glow, 0.16 + 0.06 * sin(t * 2.5 + i)))
		art.draw_rect(win, glow)
		art.draw_circle(Vector2(cx, y0 + 16), 8.0, glow)
		art.draw_rect(Rect2(cx - 1, y0 + 12, 2, 26), Color(0.1, 0.08, 0.12))
		if player.tower_cleared.has(id):
			art.draw_string(art.get_theme_default_font(), Vector2(cx + half - 2, y0 + 30), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOOD)
	# Flèche et œil au sommet
	var top := base_y - 22.0 - 4 * floor_h
	art.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5 - 22, top), Vector2(w * 0.5 + 22, top), Vector2(w * 0.5, top - 46)]),
		Color(0.24, 0.18, 0.34))
	art.draw_circle(Vector2(w * 0.5, top - 14), 5.0, Color(0.85, 0.5, 1.0, 0.7 + 0.3 * sin(t * 3.0)))
	art.queue_redraw()


func _build_dungeon_tracker() -> void:
	_dungeon_tracker = PanelContainer.new()
	var style := _frame_style(10.0)
	style.border_color = GOLD
	_dungeon_tracker.add_theme_stylebox_override("panel", style)
	_dungeon_tracker.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_dungeon_tracker.offset_left = -200
	_dungeon_tracker.offset_right = 200
	_dungeon_tracker.offset_top = 14
	_dungeon_tracker.visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_dungeon_title = _outlined(_label("", 20, GOLD))
	_dungeon_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_dungeon_title)
	_dungeon_status = _outlined(_label("", 15, TEXT))
	_dungeon_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_dungeon_status)
	_dungeon_silver = _outlined(_label("", 14, Color(0.85, 0.9, 1.0)))
	_dungeon_silver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_dungeon_silver)
	_dungeon_tracker.add_child(box)
	root.add_child(_dungeon_tracker)


func on_dungeon_entered(dungeon: Dungeon) -> void:
	_current_dungeon = dungeon
	_dungeon_tracker.visible = true
	if _combat_meter:
		_combat_meter.reset()
		_combat_meter.in_dungeon = true
	dungeon.progress_changed.connect(_update_dungeon_tracker)
	_update_dungeon_tracker()
	_show_banner(dungeon.info["name"], dungeon.banner_text(), dungeon.info["color"])
	Sfx.play("portal")


func _update_dungeon_tracker() -> void:
	if not is_instance_valid(_current_dungeon):
		return
	_dungeon_title.text = _current_dungeon.info["name"]
	_dungeon_status.text = _current_dungeon.status_text()
	_dungeon_silver.text = "Argent gagné : %d" % _current_dungeon.silver_earned


func on_dungeon_finished(success: bool) -> void:
	if success:
		_show_banner("Donjon terminé !", "Le portail doré te ramène en ville", GOLD)
		Sfx.play("level")
	else:
		_show_banner("Donjon perdu", "Tu te réveilles en ville...", BAD)
	_update_dungeon_tracker()


func on_dungeon_left() -> void:
	_current_dungeon = null
	_dungeon_tracker.visible = false
	if _combat_meter:
		_combat_meter.in_dungeon = false


func _build_stable() -> void:
	_stable_window = _window("Écurie de Rurik", Vector2(520, 110), true)
	var body: VBoxContainer = _stable_window.get_node("Body")
	body.add_child(_label("Monte en selle avec A (ou le bouton de la barre). Un coup reçu te fait tomber.", 13, TEXT_DIM))
	_stable_list = VBoxContainer.new()
	_stable_list.add_theme_constant_override("separation", 8)
	body.add_child(_stable_list)


func _refresh_stable() -> void:
	if _stable_list == null or player == null:
		return
	_clear(_stable_list)
	for id in Content.MOUNT_ORDER:
		var info: Dictionary = Content.MOUNTS[id]
		var owned: bool = player.mounts.has(id)
		var row := PanelContainer.new()
		var style := _flat_style(Color(0.12, 0.1, 0.09, 0.95), 8.0)
		style.border_color = GOLD if player.mount_id == id else GOLD_DARK
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		row.add_theme_stylebox_override("panel", style)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(_label("%s  · vitesse +%d %% · charge +%d kg" % [info["name"], roundi(info["speed"] * 100), int(info["carry"])], 17, GOLD if owned else TEXT))
		var desc := _label(info["desc"], 12, TEXT_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 300
		text.add_child(desc)
		text.add_child(_label(info["source"], 12, Color(0.85, 0.9, 1.0)))
		h.add_child(text)
		var mount_copy: String = id
		if owned:
			var chosen: bool = player.mount_id == id
			var b := _button("Choisie" if chosen else "Choisir", func(): player.select_mount(mount_copy), Vector2(110, 38), not chosen)
			b.disabled = chosen
			h.add_child(b)
			if id == "ane":
				h.add_child(_button("Sacoches", func(): player.bank_opened.emit(), Vector2(100, 38)))
		elif int(info["price"]) > 0:
			var buy := _button("%s argent" % _thousands(int(info["price"])), func():
				player.buy_mount(mount_copy)
				_refresh_stable(), Vector2(140, 38), true)
			buy.disabled = player.silver < int(info["price"]) or player.level < int(info.get("level", 1))
			h.add_child(buy)
		else:
			h.add_child(_label("À gagner", 14, TEXT_DIM))
		row.add_child(h)
		_stable_list.add_child(row)


func _build_calendar() -> void:
	_calendar_window = _center_window("Calendrier de l'Avent", Vector2(860, 650))
	var body: VBoxContainer = _calendar_window.get_node("Body")
	_calendar = AdventBoard.new()
	_calendar.hovered.connect(func(text: String):
		if text == "":
			_hide_tooltip()
		else:
			_show_tooltip(text))
	body.add_child(_calendar)


func open_calendar() -> void:
	_calendar.player = player
	_calendar_window.visible = true
	Sfx.play("open")


func _toggle(window: Control) -> void:
	window.visible = not window.visible
	if window.visible:
		Sfx.play("open")
	if window == _destiny_window and window.visible:
		_destiny.refresh()
	if window == _craft_window and window.visible:
		_bank_window.visible = false
		_quest_window.visible = false
	elif window == _quest_window and window.visible:
		_craft_window.visible = false
		_bank_window.visible = false
	_refresh_panels()


func _process(delta: float) -> void:
	if player == null:
		return
	_update_down_overlay()
	_auction_timer -= delta
	if _auction_timer <= 0.0:
		_auction_timer = 5.0
		Auction.tick(player)
	# Compétences : recharge, mana suffisant
	for key in SLOT_KEYS:
		var slot: Dictionary = _skill_slots[key]
		var skill_id := player.skill_for_key(key)
		var skill: Dictionary = ClassData.SKILLS[skill_id]
		var left := player.skill_cooldown(skill_id)
		var locked := player.level < player.skill_unlock_level(key)
		var action: ActionSlot = slot["slot"]
		action.locked_text = "Nv %d" % player.skill_unlock_level(key) if locked else ""
		action.dimmed = player.mana < skill["mana"]
		action.set_cooldown(left / player.skill_max_cooldown(skill_id), ("%.1f" % left if left < 1.0 else "%.0f" % ceilf(left)) if left > 0.0 else "")
	var roll_ratio: float = player.roll_cooldown / (Player.ROLL_COOLDOWN + Player.ROLL_TIME)
	_skill_slots["roll"]["slot"].set_cooldown(roll_ratio, "")
	for flask in _flasks:
		flask.queue_redraw()
	_orbs["health"]["frame"].gem_ratio = player.shield_ratio() if player.shield > 0.0 else 0.0
	# Les ateliers et la banque dépendent de la distance : on rafraîchit de temps en temps.
	_craft_refresh_timer -= delta
	if _craft_refresh_timer <= 0.0:
		_craft_refresh_timer = 0.4
		if _craft_window.visible:
			_refresh_craft()
		if _bank_window.visible and not player.is_near_bank():
			_bank_window.visible = false
		if _plot_window and _plot_window.visible:
			var spot := _plot_spot(_plot_index)
			if spot == null or player.global_position.distance_to(spot.global_position) > 6.0:
				_plot_window.visible = false
			elif player.plot(_plot_index)["crop"] != "":
				_refresh_plot()
	if _tooltip.visible:
		_place_tooltip()
	_update_target_frame()
	_update_combo(delta)
	_hurt_amount = maxf(0.0, _hurt_amount - delta * 1.6)
	var low := 1.0 - player.health.ratio()
	var pulse := 0.0
	if low > 0.7:
		pulse = (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)) * (low - 0.7) * 1.6
	(_hurt.material as ShaderMaterial).set_shader_parameter("amount", clampf(_hurt_amount + pulse, 0.0, 1.0))
	_hover_timer -= delta
	if _hover_timer <= 0.0:
		_hover_timer = 0.1
		_update_hover_hint()


func add_message(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 330
	label.add_theme_font_size_override("font_size", 15)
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


func _on_xp_changed(xp: int, needed: int, level: int) -> void:
	_action_bar.xp_ratio = float(xp) / maxf(1.0, needed)
	_action_bar.level = level
	_xp_label.text = "%d / %d XP" % [xp, needed]
	_level_label.text = str(level)
	_portrait_level.text = "%s · Niveau %d" % [GameData.hero_name(GameData.selected_hero), level]
	if _portrait:
		_portrait.xp_ratio = float(xp) / maxf(1.0, needed)


func _on_level_up(level: int) -> void:
	Sfx.play("level")
	_show_banner("Niveau %d !" % level, "Vie +8 · Mana +4 · Dégâts +0,8", XP_COLOR.lightened(0.2))


func _on_zone_changed(zone: Dictionary) -> void:
	_zone_label.text = zone["name"] + ("" if int(zone["tier"]) == 0 else "  ·  " + WorldMap.tier_text(zone))
	_zone_label.add_theme_color_override("font_color", zone["color"])
	_show_banner(zone["name"], zone["desc"], zone["color"])


## Fondu au noir très bref quand on change de zone.
func flash_travel() -> void:
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 1)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(veil)
	var tween := veil.create_tween()
	tween.tween_property(veil, "color:a", 0.0, 0.6).set_delay(0.1)
	tween.tween_callback(veil.queue_free)


func _show_banner(title: String, subtitle: String, color: Color) -> void:
	_clear(_banner)
	var t := _label(title, 38, color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	t.add_theme_constant_override("outline_size", 10)
	_banner.add_child(t)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(360, 2)
	line.color = Color(color, 0.7)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner.add_child(line)
	var sub := _label(subtitle, 17, TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	sub.add_theme_constant_override("outline_size", 6)
	_banner.add_child(sub)
	_banner.modulate.a = 0.0
	var tween := _banner.create_tween()
	tween.tween_property(_banner, "modulate:a", 1.0, 0.4)
	tween.tween_interval(2.6)
	tween.tween_property(_banner, "modulate:a", 0.0, 0.8)


func _on_equipment_changed() -> void:
	# Les compétences changent avec l'arme équipée
	for key in SLOT_KEYS:
		var skill: Dictionary = ClassData.SKILLS[player.skill_for_key(key)]
		_skill_slots[key]["icon"].setup(skill["glyph"], skill["color"])
		_skill_slots[key]["slot"].cost_text = "%d" % skill["mana"] if skill["mana"] > 0 else ""
		_skill_slots[key]["slot"].accent = skill["color"]
	_refresh_panels()


func _on_station_opened(kind: String) -> void:
	if kind.begins_with("plot_"):
		open_plot(int(kind.trim_prefix("plot_")))
		return
	_station = kind
	_select_quest_recipe()
	_craft_window.visible = true
	_bank_window.visible = false
	_quest_window.visible = false
	_refresh_panels()


## Si la quête de classe attend l'arme, on la sélectionne directement à la forge.
func _select_quest_recipe() -> void:
	for quest_id in player.quests:
		var status := player.quest_status(quest_id)
		if status.get("type", "") == "craft":
			var recipe := GameData.recipe_for(status["step"]["item"])
			if recipe.get("station", "") == _station:
				_selected_recipe = recipe["id"]
				_craft_amount = 1
				return
	if GameData.get_recipe(_selected_recipe).get("station", "") != _station:
		for recipe in GameData.RECIPES:
			if recipe["station"] == _station:
				_selected_recipe = recipe["id"]
				break


func _on_bank_opened() -> void:
	_bank_window.visible = true
	_inventory_window.visible = true
	_craft_window.visible = false
	_quest_window.visible = false
	_refresh_panels()


func _on_progress(ratio: float, what: String) -> void:
	_progress_bar.visible = ratio >= 0.0
	_progress_label.visible = ratio >= 0.0
	_progress_bar.value = clampf(ratio, 0.0, 1.0)
	_progress_label.text = what


func _refresh_panels() -> void:
	if player == null or _bag_grid == null:
		return
	_refresh_skill_counts()
	if _inventory_window.visible:
		_refresh_inventory()
	if _craft_window.visible:
		_refresh_craft()
	if _bank_window.visible:
		_refresh_bank()
	if _quest_window.visible:
		_refresh_quest_log()


func _refresh_skill_counts() -> void:
	for flask in _flasks:
		flask.queue_redraw()
	for id in _food_slots:
		var count := player.inventory.count(id)
		_fill_slot(_food_slots[id], id, count)
		_food_slots[id].get_node("Count").text = str(count)
		_food_slots[id].get_node("Icon").modulate = Color.WHITE if count > 0 else Color(0.35, 0.35, 0.38)
	if _attack_slot:
		var weapon: String = player.equipment["weapon"]
		(_attack_slot.icon as TextureRect).texture = GameData.item_icon(weapon if weapon != "" else "stone_sword")
		_attack_slot.dimmed = weapon == ""


# --- Inventaire ---------------------------------------------------------------

func _refresh_inventory() -> void:
	var compact := _bank_window.visible or _store_open()
	if compact != _inv_compact:
		_set_inv_compact(compact)
	for slot in _equip_slots:
		_fill_slot(_equip_slots[slot], player.equipment[slot], 0, GameData.SLOT_NAMES[slot])
	var ids := _bag_ids()
	for i in _bag_grid.get_child_count():
		var cell: Control = _bag_grid.get_child(i)
		if i < ids.size():
			_fill_slot(cell, ids[i], player.inventory.count(ids[i]))
		else:
			_fill_slot(cell, "", 0)
		if i < ids.size() and ids[i] == _bag_selected and not _inv_compact:
			var st := _slot_style(GOLD, true)
			st.set_border_width_all(2)
			st.border_width_bottom = 3
			cell.add_theme_stylebox_override("panel", st)
	for f in _bag_filter_buttons:
		_style_tab(_bag_filter_buttons[f], f == _bag_filter)
	if _bag_selected != "" and player.inventory.count(_bag_selected) <= 0:
		_bag_selected = ""
	_refresh_item_detail()
	_refresh_stats()
	if _gem_view and _gem_view.visible:
		_refresh_gem_tab()
	elif _dust_view and _dust_view.visible:
		_refresh_dust_tab()
	elif _weapons_view and _weapons_view.visible:
		_refresh_weapons_tab()


## Objets du sac à afficher (sans les poussières, rangées dans leur onglet), selon le filtre choisi.
func _bag_ids() -> Array:
	var ids: Array = []
	var allowed: Array = []
	for entry in BAG_FILTERS:
		if entry[0] == _bag_filter:
			allowed = entry[2]
	for id in player.inventory.items:
		if player.inventory.count(id) <= 0:
			continue
		var t: String = GameData.ITEMS.get(id, {}).get("type", "")
		if t == "Poussière":
			continue
		if _bag_filter == "misc":
			var known := false
			for entry in BAG_FILTERS:
				if (entry[2] as Array).has(t):
					known = true
			if known:
				continue
		elif not allowed.is_empty() and not allowed.has(t):
			continue
		ids.append(id)
	ids.sort_custom(func(a, b): return _sort_key(a) < _sort_key(b))
	return ids


func _fill_grid(grid: GridContainer, inv: Inventory, first := 0, hide_types: Array = []) -> void:
	var ids: Array = []
	for id in inv.items:
		if inv.count(id) > 0 and not hide_types.has(GameData.ITEMS.get(id, {}).get("type", "")):
			ids.append(id)
	ids.sort_custom(func(a, b): return _sort_key(a) < _sort_key(b))
	ids = ids.slice(first)
	for i in grid.get_child_count():
		var cell: Control = grid.get_child(i)
		if i < ids.size():
			_fill_slot(cell, ids[i], inv.count(ids[i]))
		else:
			_fill_slot(cell, "", 0)


func _sort_key(id: String) -> String:
	var order := ["Monture", "Arme de classe", "Arme", "Bouclier", "Tête", "Torse", "Pieds", "Outil", "Potion", "Nourriture",
		"Trophée", "Matériau", "Ressource"]
	var item: Dictionary = GameData.ITEMS.get(id, {})
	return "%02d%s%d%s" % [order.find(item.get("type", "")), item.get("family", ""), item.get("tier", 1), id]


func _refresh_stats() -> void:
	if _inv_stats == null:
		return
	_inv_subtitle.text = "%s · Niveau %d · %d / %d XP" % [GameData.hero_name(GameData.selected_hero), player.level, player.xp, player.xp_needed()]
	_inv_level_badge.text = str(player.level)
	_inv_xp_bar.value = float(player.xp) / maxf(1.0, player.xp_needed()) * 100.0
	_clear(_inv_money)
	_inv_money.add_child(_pill("◉ %s argent" % _thousands(player.silver), Color(0.85, 0.85, 0.9)))
	_inv_money.add_child(_pill("✦ %s or" % _thousands(player.gold), GOLD))
	_clear(_inv_stats)
	var spd := player.attack_speed() if player.has_method("attack_speed") else 1.0
	for t in [["♥", "Vie", "%d / %d" % [roundi(player.health.current), roundi(player.health.max_health)], Color(1.0, 0.42, 0.38)],
			["◆", "Mana", "%d / %d" % [roundi(player.mana), roundi(player.max_mana)], Color(0.45, 0.6, 1.0)],
			["⚔", "Dégâts", str(roundi(player.get_damage())), Color(0.95, 0.72, 0.4)],
			["✦", "Critique", "%d %%" % roundi(player.crit_chance() * 100), Color(1.0, 0.85, 0.4)],
			["»", "Vitesse d'attaque", "%d %%" % roundi(spd * 100), Color(0.6, 1.0, 0.8)],
			["➶", "Déplacement", "%.1f" % (player.move_speed * player.speed_multiplier()), Color(0.75, 0.9, 1.0)],
			["⛨", "Réduction", "%d %%" % roundi((1.0 - player.damage_taken_multiplier()) * 100), Color(0.7, 0.8, 1.0)],
			["◈", "Bouclier", str(roundi(player.shield)), Color(1.0, 0.9, 0.55)]]:
		var tile := _stat_tile(t[0], t[1], t[2], t[3])
		_inv_stats.add_child(tile)
	var used := 0
	for id in player.inventory.items:
		if player.inventory.count(id) > 0 and GameData.ITEMS.get(id, {}).get("type", "") != "Poussière":
			used += 1
	_bag_count.text = "%d / %d emplacements" % [used, BAG_SLOTS]
	if _preview:
		_preview.show_weapon(player.equipment["weapon"] != "", player.equipment["offhand"] != "" or (GameData.selected_hero == "assassin" and player.equipment["weapon"] != ""))
		_preview.set_weapon(player.active_weapon())
	_refresh_inv_weapon_card()


## Petite carte de l'arme de classe équipée (colonne de gauche).
func _refresh_inv_weapon_card() -> void:
	if _inv_weapon_card == null:
		return
	_clear(_inv_weapon_card)
	var w := player.active_weapon()
	if w == "":
		var none := _label("Aucune arme de classe équipée. Onglet « Armes » pour voir les six armes de ton héros.", 12, TEXT_DIM)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inv_weapon_card.add_child(none)
		return
	_inv_weapon_card.add_child(_weapon_progress_row(w, true))


## Ligne « icône, nom, rang, niveau et barre d'expérience » d'une arme de classe.
func _weapon_progress_row(w: String, compact: bool) -> Control:
	var lvl := player.weapon_level(w)
	var tint := Arsenal.color(w)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var cell := _make_slot(Vector2(56, 56) if compact else Vector2(76, 76))
	_fill_slot(cell, w, 0)
	var cs := _slot_style(tint, true)
	cs.set_border_width_all(2)
	cell.add_theme_stylebox_override("panel", cs)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	_attach_item_tooltip(cell)
	row.add_child(cell)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	var title := _label(GameData.item_name(w), 16 if compact else 18, tint.lightened(0.25))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(title)
	name_row.add_child(_pill("%s · %s" % [Arsenal.element_name(w), Arsenal.rank_name(lvl)], Arsenal.rank_color(lvl)))
	v.add_child(name_row)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 8)
	bar_row.add_child(_label("Niv. %d" % lvl, 13, TEXT))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _flat_style(Color(0.03, 0.03, 0.03)))
	var fill := _flat_style(Arsenal.rank_color(lvl))
	bar.add_theme_stylebox_override("fill", fill)
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = 1.0 if lvl >= Arsenal.MAX_LEVEL else float(player.weapon_xp(w)) / Arsenal.xp_to_next(lvl)
	bar_row.add_child(bar)
	bar_row.add_child(_label("MAX" if lvl >= Arsenal.MAX_LEVEL else "%d / %d" % [player.weapon_xp(w), Arsenal.xp_to_next(lvl)], 11, TEXT_DIM))
	v.add_child(bar_row)
	var skill_id: String = GameData.ITEMS[w].get("weapon_skill", "")
	if skill_id != "":
		var sk: Dictionary = ClassData.SKILLS[skill_id]
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 6)
		var icon := SkillIcon.new()
		icon.custom_minimum_size = Vector2(22, 22)
		icon.setup(sk["glyph"], sk["color"])
		srow.add_child(icon)
		srow.add_child(_label("%s  ·  +%d %% de dégâts" % [sk["name"], roundi((Arsenal.damage_mult(lvl) - 1.0) * 100)], 12, TEXT_DIM))
		v.add_child(srow)
	row.add_child(v)
	return row


## Onglet « Armes » : les six armes de la classe, leur niveau, leur compétence et comment les obtenir.
func _refresh_weapons_tab() -> void:
	_clear(_weapons_list)
	var intro := _label("Chaque arme a sa propre compétence (clic droit) et monte jusqu'au niveau 100 en combattant : +1,2 % de dégâts par niveau, et un rang tous les 25 niveaux (recharge plus rapide, lueur de l'arme).", 12, TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weapons_list.add_child(intro)
	var l := Arsenal.list(GameData.selected_hero)
	for i in l.size():
		_weapons_list.add_child(_weapon_card(l[i]["id"], i))


func _weapon_card(w: String, index: int) -> PanelContainer:
	var item: Dictionary = GameData.ITEMS[w]
	var tint := Arsenal.color(w)
	var equipped: bool = player.equipment["weapon"] == w
	var in_bag := player.inventory.count(w) > 0
	var in_bank := player.bank.count(w) > 0
	var owned := equipped or in_bag or in_bank
	var card := PanelContainer.new()
	var st := _flat_style(Color(0.1, 0.085, 0.07, 0.98) if owned else Color(0.06, 0.055, 0.05, 0.96), 10.0)
	st.border_color = GOLD if equipped else (Color(tint, 0.55) if owned else Color(0.26, 0.22, 0.18))
	st.set_border_width_all(2 if equipped else 1)
	st.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	v.add_child(_weapon_progress_row(w, false))
	var desc := _label(String(item.get("desc", "")), 12, TEXT_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	var skill_id: String = item.get("weapon_skill", "")
	if skill_id != "":
		var sk: Dictionary = ClassData.SKILLS[skill_id]
		var sdesc := _label("Compétence · %s : %s" % [sk["name"], sk["desc"]], 12, Color(sk["color"]).lightened(0.35))
		sdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(sdesc)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var stats := "⚔ %d dégâts" % roundi(float(item.get("damage", 0.0)))
	if item.has("max_health"):
		stats += "  ·  ♥ +%d vie" % roundi(float(item["max_health"]))
	if item.has("speed"):
		stats += "  ·  ➶ +%.1f vitesse" % float(item["speed"])
	var req := int(item.get("level_req", 1))
	var status := _label(stats, 12, TEXT)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(status)
	if equipped:
		foot.add_child(_pill("Équipée", GOOD))
	elif in_bag:
		var b := _button("Équiper", func():
			player.equip(w)
			Sfx.play("equip")
			_refresh_weapons_tab(), Vector2(110, 30), true)
		b.disabled = player.level < req
		if b.disabled:
			b.text = "Niveau %d" % req
		foot.add_child(b)
	elif in_bank:
		foot.add_child(_pill("Au coffre de la banque", TEXT_DIM))
	elif index == 0:
		foot.add_child(_pill("Quête de classe chez Brann", GOLD))
	else:
		var recipe := GameData.get_recipe(w)
		var need := "Forge de Brann · niveau %d\n%s" % [req, GameData.describe_inputs(recipe.get("inputs", {}))]
		var lab := _label(need, 11, Color(0.95, 0.75, 0.45) if player.level >= req else TEXT_DIM)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size.x = 210
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		foot.add_child(lab)
	v.add_child(foot)
	return card


## Fiche de l'objet choisi dans le sac : icône, description complète et actions.
func _refresh_item_detail() -> void:
	if _item_detail == null:
		return
	_clear(_item_detail)
	var id := _bag_selected
	if id == "" or _inv_compact:
		_item_detail.visible = not _inv_compact
		var empty := _label("Choisis un objet pour voir ses détails.", 13, TEXT_DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_item_detail.add_child(empty)
		return
	_item_detail.visible = true
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_item_detail.add_child(row)
	var cell := _make_slot(Vector2(72, 72))
	_fill_slot(cell, id, player.inventory.count(id))
	cell.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(cell)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = false
	text.scroll_active = true
	text.custom_minimum_size = Vector2(0, 108)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 12)
	text.add_theme_color_override("default_color", TEXT)
	text.text = _item_tooltip(id)
	row.add_child(text)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var verb := _item_action_name(id)
	if verb != "":
		actions.add_child(_button(verb, func(): _item_action(id), Vector2(120, 32), true))
	row.add_child(actions)


func _item_action_name(id: String) -> String:
	if GameData.item_slot(id) != "":
		return "Équiper"
	if GameData.ITEMS.get(id, {}).has("use"):
		return "Utiliser"
	return ""


func _item_action(id: String) -> void:
	if GameData.item_slot(id) != "":
		player.equip(id)
		Sfx.play("equip")
	elif GameData.ITEMS.get(id, {}).has("use"):
		player.use_item(id)
	_hide_tooltip()


func _on_bag_clicked(cell: Control, button: int) -> void:
	var id: String = cell.get_meta("item", "")
	if id == "":
		return
	if _bank_window.visible:
		player.deposit(id, 1 if button == MOUSE_BUTTON_RIGHT else 0)
	elif _store_open():
		player.island_store_deposit(id, 1 if button == MOUSE_BUTTON_RIGHT else 0)
	elif button == MOUSE_BUTTON_RIGHT:
		_item_action(id)
	else:
		var now := Time.get_ticks_msec()
		if id == _bag_selected and now - _bag_click_ms < 380:
			_item_action(id)
		_bag_selected = id
		_bag_click_ms = now
		Sfx.play("click", -10.0)
		_refresh_inventory()
	_hide_tooltip()


func _on_bank_clicked(cell: Control, button: int) -> void:
	var id: String = cell.get_meta("item", "")
	if id != "":
		player.withdraw(id, 1 if button == MOUSE_BUTTON_RIGHT else 0)
		_hide_tooltip()


func _on_equip_clicked(slot: String) -> void:
	if player.equipment[slot] != "":
		player.unequip(slot)
		_hide_tooltip()


# --- Infobulles ---------------------------------------------------------------

## Texte détaillé d'un objet (nom, tier, type, statistiques, effets, où le fabriquer...).
func _item_tooltip(id: String) -> String:
	var item: Dictionary = GameData.ITEMS[id]
	var tier: int = item.get("tier", 1)
	var tier_color: Color = GameData.TIER_COLORS.get(tier, TEXT)
	var dim := TEXT_DIM.to_html(false)
	var good := GOOD.to_html(false)
	var lines: PackedStringArray = []
	lines.append("[font_size=19][color=#%s]%s[/color][/font_size]" % [tier_color.to_html(false), item["name"]])
	lines.append("[color=#%s]%s · Tier %d[/color]" % [dim, item.get("type", ""), tier])
	for stat in [["damage", "+%d dégâts"], ["max_health", "+%d vie max"], ["speed", "+%.1f vitesse"]]:
		if item.has(stat[0]):
			lines.append("[color=#%s]%s[/color]" % [good, stat[1] % item[stat[0]]])
	if item.has("use"):
		var effect: Dictionary = item["use"]
		for key in effect:
			lines.append("[color=#%s]Rend %d points de %s[/color]" % [good, effect[key], "vie" if key == "health" else "mana"])
	if item.has("class"):
		lines.append("[color=#%s]Réservée au %s[/color]" % [dim, GameData.hero_name(item["class"])])
	if item.has("tool"):
		lines.append("[color=#%s]Vitesse de récolte x%.2f[/color]" % [good, item["gather_speed"]])
	if item.has("carry"):
		lines.append("[color=#%s]+%d kg de charge (équipée)[/color]" % [good, item["carry"]])
	lines.append(item.get("desc", ""))
	lines.append("[color=#%s]Poids : %s kg[/color]" % [dim, _kg(GameData.item_weight(id))])
	var recipe := GameData.recipe_for(id)
	if not recipe.is_empty():
		var station: Dictionary = GameData.STATIONS[recipe["station"]]
		lines.append("[color=#%s]Fabriqué %s (%s) : %s[/color]" % [dim, station["at"], station["npc"],
			GameData.describe_inputs(recipe["inputs"])])
	var family: String = item.get("family", "")
	if GameData.RESOURCES.has(family) and item.get("type", "") == "Ressource":
		var tool_kind: String = GameData.RESOURCES[family]["tool"]
		if tool_kind != "" and (tier > 1 or family == "fish"):
			lines.append("[color=#%s]Récolte : %s requise[/color]" % [GameData.TIER_COLORS[tier].to_html(false), GameData.item_name("%s_%d" % [tool_kind, tier])])
		elif tool_kind != "":
			lines.append("[color=#%s]Récolte : à la main (plus vite avec un outil)[/color]" % dim)
	var have := player.inventory.count(id)
	var stored := player.bank.count(id)
	if have > 0 or stored > 0:
		lines.append("[color=#%s]Sac : %d · Coffre : %d[/color]" % [dim, have, stored])
	return "\n".join(lines)


func _skill_tooltip(skill_id: String, key: String) -> String:
	var skill: Dictionary = ClassData.SKILLS[skill_id]
	var text := "[font_size=19][color=#%s]%s[/color][/font_size]  [color=#%s](%s)[/color]\n%s\n[color=#%s]Mana : %d · Recharge : %.1f s[/color]" % [
		skill["color"].lightened(0.2).to_html(false), skill["name"], TEXT_DIM.to_html(false), key, skill["desc"],
		Color(0.55, 0.7, 1.0).to_html(false), skill["mana"], player.skill_max_cooldown(skill_id)]
	var unlock := player.skill_unlock_level(_slot_key(key))
	if player.level < unlock:
		text += "\n[color=#e06050]Se débloque au niveau %d[/color]" % unlock
	return text


## Texte de la touche affichée -> identifiant (« Droit » = clic droit).
func _slot_key(key_text: String) -> String:
	return "rmb" if key_text == "Droit" else key_text.to_lower()


func _show_tooltip(text: String) -> void:
	if text == "":
		_hide_tooltip()
		return
	_tooltip_text.text = text
	_tooltip.visible = true
	_tooltip.reset_size()
	_place_tooltip()


func _hide_tooltip() -> void:
	if _tooltip:
		_tooltip.visible = false


func _place_tooltip() -> void:
	var mouse := root.get_global_mouse_position()
	var screen := root.size
	var pos := mouse + Vector2(18, 18)
	var s := _tooltip.size
	if pos.x + s.x > screen.x - 8:
		pos.x = mouse.x - s.x - 12
	if pos.y + s.y > screen.y - 8:
		pos.y = mouse.y - s.y - 12
	_tooltip.position = pos


func _attach_item_tooltip(cell: Control) -> void:
	cell.mouse_entered.connect(func():
		var id: String = cell.get_meta("item", "")
		_show_tooltip(_item_tooltip(id) if id != "" else ""))
	cell.mouse_exited.connect(_hide_tooltip)


## Petite aide qui suit la souris quand elle passe sur une ressource, un monstre ou un habitant.
func _update_hover_hint() -> void:
	var viewport := root.get_viewport()
	if viewport.gui_get_hovered_control() != null and viewport.gui_get_hovered_control() != root:
		_hover_hint.visible = false
		return
	var camera := viewport.get_camera_3d()
	if camera == null:
		return
	var mouse := viewport.get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(mouse) * 500.0, 4 | 8)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var text := ""
	var color := TEXT
	if not hit.is_empty():
		var node: Object = hit["collider"]
		if node is ResourceNode:
			var res := node as ResourceNode
			text = "%s · T%d" % [res.display_name, res.tier]
			color = GameData.TIER_COLORS.get(res.tier, TEXT)
			var problem := player.gather_problem(res)
			if problem != "":
				text += "\n%s requise" % GameData.item_name("%s_%d" % [res.tool_kind(), res.tier])
				color = BAD
			elif res.tool_kind() != "" and player.best_tool(res.tool_kind()) != "":
				text += "\nAvec : %s" % GameData.item_name(player.best_tool(res.tool_kind()))
		elif node is Mob:
			var mob := node as Mob
			text = "%s · Niveau %d · T%d\n%d / %d PV" % [mob.display_name, mob.level, mob.tier, roundi(mob.health.current), roundi(mob.health.max_health)]
			color = GameData.TIER_COLORS.get(mob.tier, TEXT)
			if mob.level >= player.level + 3:
				text += "\nTrès dangereux !"
				color = BAD
		elif node is Npc:
			var npc := node as Npc
			text = "%s · %s" % [npc.display_name, npc.title]
			if npc.station != "":
				text += "\n%s" % GameData.STATIONS[npc.station]["name"]
			color = GOLD
		elif node is Workbench:
			text = (node as Workbench).display_name
			color = GOLD
	_hover_hint.visible = text != ""
	_hover_hint.text = text
	_hover_hint.add_theme_color_override("font_color", color)
	_hover_hint.position = mouse + Vector2(20, 10)


func _update_target_frame() -> void:
	var target := player.get_target()
	if not (target is Mob) or (target as Mob).is_dead():
		_target_frame.visible = false
		return
	var mob := target as Mob
	_target_frame.visible = true
	_target_name.text = mob.display_name
	_target_name.add_theme_color_override("font_color", GameData.TIER_COLORS.get(mob.tier, TEXT).lightened(0.2))
	var states: PackedStringArray = []
	for status in mob.statuses:
		var state_name: String = {"slow": "Ralenti", "stun": "Étourdi", "poison": "Empoisonné", "root": "Enraciné", "fear": "Effrayé",
			"bleed": "Saigne", "burn": "Brûle", "armor_break": "Armure brisée", "weaken": "Affaibli", "mark": "Marqué"}.get(status, "")
		if state_name != "":
			states.append(state_name)
	_target_info.text = "Niveau %d · Tier %d · %d / %d PV%s" % [mob.level, mob.tier, roundi(mob.health.current),
		roundi(mob.health.max_health), "" if states.is_empty() else " · " + ", ".join(states)]
	_target_fill.anchor_right = mob.health.ratio()


# --- Artisanat -----------------------------------------------------------------

func _refresh_craft() -> void:
	var station: Dictionary = GameData.STATIONS[_station]
	_craft_title.text = "%s · %s" % [station["name"], station["npc"]]
	for button in _craft_tabs.get_children():
		var kind: String = button.get_meta("station")
		var style := _flat_style(Color(0.36, 0.25, 0.11) if kind == _station else Color(0.16, 0.13, 0.1), 6.0)
		style.border_color = GOLD if kind == _station else GOLD_DARK
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		button.add_theme_stylebox_override("normal", style)
	var near := player.is_near_station(_station)
	_craft_hint.text = ("Tu es %s : tu peux fabriquer." % station["at"]) if near \
		else "Va voir %s %s (%s) pour fabriquer ici." % [station["npc"], station["at"], station["where"]]
	_craft_hint.add_theme_color_override("font_color", GOOD if near else BAD)
	_clear(_recipe_list)
	var category := ""
	# Les armes de ta classe d'abord, puis celles des autres classes (à forger pour les vendre ou les offrir)
	var ordered: Array = []
	var others: Array = []
	for recipe in GameData.RECIPES:
		if recipe["station"] != _station:
			continue
		if recipe.has("class") and recipe["class"] != GameData.selected_hero:
			others.append(recipe)
		else:
			ordered.append(recipe)
	others.sort_custom(func(a, b): return Arsenal.HERO_ORDER.find(a["class"]) < Arsenal.HERO_ORDER.find(b["class"]))
	ordered.append_array(others)
	for recipe in ordered:
		var cat: String = recipe["category"]
		if recipe.has("class"):
			cat = "Armes du %s" % GameData.hero_name(recipe["class"]) if recipe["class"] != GameData.selected_hero else "Armes de ta classe"
		if cat != category:
			category = cat
			_recipe_list.add_child(_label(category.to_upper(), 13, GOLD))
		_recipe_list.add_child(_recipe_row(recipe))
	if GameData.get_recipe(_selected_recipe).get("station", "") != _station:
		_select_quest_recipe()
	_refresh_craft_detail()


func _recipe_row(recipe: Dictionary) -> Control:
	var button := Button.new()
	button.custom_minimum_size = Vector2(270, 46)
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
	var tier := GameData.item_tier(recipe["output"])
	var tier_l := _label("T%d" % tier, 12, GameData.TIER_COLORS[tier])
	tier_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tier_l)
	var label := _label(GameData.item_name(recipe["output"]), 15, TEXT if ready else TEXT_DIM)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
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
	if recipe.is_empty():
		return
	var item: Dictionary = GameData.ITEMS[recipe["output"]]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	var big := _make_slot(Vector2(88, 88))
	_fill_slot(big, recipe["output"], recipe["amount"])
	big.mouse_filter = Control.MOUSE_FILTER_STOP
	_attach_item_tooltip(big)
	top.add_child(big)
	var info := VBoxContainer.new()
	info.add_child(_label(item["name"], 21, GameData.TIER_COLORS.get(item.get("tier", 1), TEXT)))
	info.add_child(_label("%s · Tier %d · %.1f s" % [item.get("type", ""), item.get("tier", 1), recipe["time"]], 14, TEXT_DIM))
	var desc := _label(item.get("desc", ""), 14, TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 250
	info.add_child(desc)
	for stat in [["damage", "+%d dégâts"], ["max_health", "+%d vie max"], ["speed", "+%.1f vitesse"]]:
		if item.has(stat[0]):
			info.add_child(_label(stat[1] % item[stat[0]], 14, GOOD))
	if item.has("use"):
		for key in item["use"]:
			info.add_child(_label("Rend %d points de %s" % [item["use"][key], "vie" if key == "health" else "mana"], 14, GOOD))
	if item.has("tool"):
		info.add_child(_label("Récolte jusqu'au tier %d · vitesse x%.2f" % [item["tier"], item["gather_speed"]], 14, GOOD))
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
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		_attach_item_tooltip(slot)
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

	var can := player.is_near_station(_station) and possible >= _craft_amount
	var craft_button := _button("Arrêter" if player.is_crafting() else "Fabriquer", func():
		if player.is_crafting():
			player.cancel_craft()
		else:
			player.start_craft(_selected_recipe, _craft_amount)
		_refresh_craft_detail(), Vector2(260, 48), true)
	craft_button.disabled = not can and not player.is_crafting()
	craft_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_craft_detail.add_child(craft_button)


# --- Banque -------------------------------------------------------------------------

func _refresh_bank() -> void:
	_bank_page = clampi(_bank_page, 0, player.bank_chests - 1)
	_fill_grid(_bank_grid, player.bank, _bank_page * Content.BANK_CHEST_SLOTS)
	var w := player.bank_weight()
	var cap := player.bank_capacity()
	var r := w / maxf(1.0, cap)
	_bank_weight.text = "Poids  %s / %s kg   ·   %d / %d emplacements" % [_kg(w), _kg(cap), player.bank.items.size(), player.bank_slots()]
	_bank_weight.add_theme_color_override("font_color", TEXT if r <= 0.8 else (Color(0.95, 0.75, 0.3) if r <= 1.0 else Color(0.95, 0.35, 0.3)))
	_bank_bar.value = r * 100.0
	_clear(_bank_tabs)
	for i in Content.BANK_CHEST_COSTS.size():
		if i < player.bank_chests:
			var page := i
			var tab := _button("Coffre %d" % (i + 1), func():
				_bank_page = page
				_refresh_bank(), Vector2(84, 30), i == _bank_page)
			_bank_tabs.add_child(tab)
		else:
			var lock := _label("🔒", 15, TEXT_DIM)
			lock.custom_minimum_size = Vector2(30, 30)
			lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lock.tooltip_text = "Coffre %d : %s argent" % [i + 1, _thousands(int(Content.BANK_CHEST_COSTS[i]))]
			lock.mouse_filter = Control.MOUSE_FILTER_STOP
			_bank_tabs.add_child(lock)
	var cost := player.next_chest_cost()
	_bank_buy.visible = cost >= 0
	if cost >= 0:
		_bank_buy.text = "Acheter le coffre %d · %s argent" % [player.bank_chests + 1, _thousands(cost)]
		_bank_buy.disabled = player.silver < cost


# --- Quêtes ---------------------------------------------------------------------------

func _refresh_quests() -> void:
	if _quest_tracker == null:
		return
	_clear(_quest_tracker)
	var list := player.tracked_quests()
	for quest_id in list.slice(0, 4):
		var quest: Dictionary = GameData.QUESTS[quest_id]
		var ready := player.quest_state(quest_id) == "ready"
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		box.add_child(_outlined(_label(("✔ " if ready else "") + quest["title"], 15, GOOD if ready else GOLD)))
		var text := ""
		if ready:
			text = "Retourne voir %s" % quest["giver"]
		else:
			var status := player.quest_status(quest_id)
			text = "▸ " + status.get("text", "")
			if status.get("target", 1) > 1:
				text += "  %d/%d" % [status["current"], status["target"]]
		var step := _outlined(_label(text, 13, TEXT))
		step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		step.custom_minimum_size.x = 250
		box.add_child(step)
		_quest_tracker.add_child(box)
	if list.size() > 4:
		_quest_tracker.add_child(_outlined(_label("+ %d autres quêtes (J)" % (list.size() - 4), 12, TEXT_DIM)))
	if _quest_window and _quest_window.visible:
		_refresh_quest_log()


func _refresh_quest_log() -> void:
	_clear(_quest_log)
	var sections := [["En cours", ["active", "ready"]], ["Terminées", ["done"]]]
	for section in sections:
		var ids := []
		for quest_id in player.quests:
			if player.quest_state(quest_id) in section[1]:
				ids.append(quest_id)
		if ids.is_empty():
			continue
		_quest_log.add_child(_section_title("%s  (%d)" % [section[0], ids.size()]))
		for quest_id in ids:
			_quest_log.add_child(_quest_card(quest_id))
	# Quêtes que l'on peut encore aller chercher
	var hints: PackedStringArray = []
	for npc_name in GameData.NPCS:
		if player.quest_to_offer(npc_name) != "":
			hints.append(npc_name)
	if not hints.is_empty():
		_quest_log.add_child(_section_title("Disponibles"))
		var hint := _label("Va parler à : %s" % ", ".join(hints), 14, TEXT)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = 380
		_quest_log.add_child(hint)


## Titre de section : petites capitales dorées suivies d'un filet.
func _section_title(text: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var label := _label(text.to_upper(), 12, Color(GOLD, 0.9))
	box.add_child(label)
	var line := _separator()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(line)
	return box


## Carte d'une quête : bandeau coloré à gauche, titre, donneur, étapes et récompense.
func _quest_card(quest_id: String) -> PanelContainer:
	var quest: Dictionary = GameData.QUESTS[quest_id]
	var state := player.quest_state(quest_id)
	var done := state == "done"
	var ready := state == "ready"
	var accent := GOOD if ready else (TEXT_DIM if done else GOLD)
	var card := PanelContainer.new()
	var style := _flat_style(Color(0.1, 0.088, 0.078, 0.95), 10.0)
	style.content_margin_left = 16
	style.border_color = accent.darkened(0.2)
	style.border_width_left = 4
	style.set_corner_radius_all(3)
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var head := HBoxContainer.new()
	var title := _label(quest["title"], 16, TEXT_DIM if done else Color(0.98, 0.86, 0.6))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var tag := _label("À rendre" if ready else ("Terminée" if done else "En cours"), 11, accent)
	head.add_child(tag)
	box.add_child(head)
	box.add_child(_label("Donnée par %s" % quest["giver"], 12, TEXT_DIM))
	if not done:
		var steps: Array = quest["steps"]
		var current: int = player.quests[quest_id]["step"]
		for i in steps.size():
			var finished := ready or i < current
			var text := GameData.quest_step_text(steps[i])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			row.add_child(_label("✔" if finished else ("◆" if i == current else "◇"), 12, GOOD if finished else (GOLD if i == current else TEXT_DIM)))
			var step := _label(text, 14, GOOD if finished else (TEXT if i == current else TEXT_DIM))
			step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			step.custom_minimum_size.x = 300
			row.add_child(step)
			box.add_child(row)
			if i == current and not ready:
				var status := player.quest_status(quest_id)
				var target: int = status.get("target", 1)
				if target > 1:
					var bar := ProgressBar.new()
					bar.max_value = target
					bar.value = status.get("current", 0)
					bar.show_percentage = false
					bar.custom_minimum_size = Vector2(0, 8)
					var bg := _flat_style(Color(0.04, 0.035, 0.03))
					bg.set_corner_radius_all(2)
					var fill := _flat_style(GOLD.darkened(0.1))
					fill.set_corner_radius_all(2)
					bar.add_theme_stylebox_override("background", bg)
					bar.add_theme_stylebox_override("fill", fill)
					var prog := HBoxContainer.new()
					prog.add_theme_constant_override("separation", 8)
					bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					prog.add_child(bar)
					prog.add_child(_label("%d / %d" % [status.get("current", 0), target], 12, TEXT))
					box.add_child(prog)
		var reward := _label(_rewards_text(quest), 12, XP_COLOR)
		reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(reward)
	card.add_child(box)
	return card


func _rewards_text(quest: Dictionary) -> String:
	var rewards: Dictionary = quest.get("rewards", {})
	var parts: PackedStringArray = ["%d XP" % rewards.get("xp", 0)]
	var items: Dictionary = rewards.get("items", {})
	for id in items:
		parts.append("%d %s" % [items[id], GameData.item_name(id)])
	if quest.has("weapon"):
		parts.append(GameData.item_name(quest["weapon"]))
	return "Récompense : " + ", ".join(parts)


## Fenêtre d'introduction de la quête de classe (au premier lancement du personnage).
func show_quest_intro(quest_id: String) -> void:
	var quest: Dictionary = GameData.QUESTS.get(quest_id, {})
	if quest.is_empty():
		return
	var popup := _story_popup(quest["title"], "%s · %s" % [quest["giver"], GameData.NPCS[quest["giver"]]["title"]], quest["intro"],
		quest_id, [["Accepter la quête", Callable()]])
	popup.name = "QuestIntro"


func _on_npc_dialog(npc: Node, quest_id: String, mode: String) -> void:
	var quest: Dictionary = GameData.QUESTS[quest_id]
	var speaker := "%s · %s" % [npc.display_name, npc.title]
	var buttons := []
	if mode == "offer":
		buttons.append(["Accepter", func(): player.accept_quest(quest_id)])
		buttons.append(["Plus tard", Callable()])
		if npc.station != "":
			buttons.append(["Atelier", func(): _on_station_opened(npc.station)])
		_story_popup(quest["title"], speaker, quest["intro"], quest_id, buttons)
	else:
		_story_popup(quest["title"], speaker, quest.get("outro", "Merci !"), quest_id,
			[["Rendre la quête", func(): player.turn_in_quest(quest_id)]], true)


func _on_quest_finished(quest_id: String) -> void:
	var quest: Dictionary = GameData.QUESTS[quest_id]
	_show_banner("Quête terminée", quest["title"], GOLD)
	if quest.has("weapon"):
		_story_popup("Quête terminée !", "Brann · Forgeron",
			"Voilà ton arme, forgée pour toi seul. Elle est déjà dans ta main, avec ses trois compétences (Q, W, E). Va montrer aux loups de quoi tu es capable !",
			quest_id, [["Merci, Brann !", Callable()]], true)


func _story_popup(title: String, speaker: String, text: String, quest_id: String, buttons: Array, completed := false) -> PanelContainer:
	if is_instance_valid(_dialog):
		_dialog.queue_free()
	var panel := PanelContainer.new()
	var style := _frame_style(22.0)
	style.border_color = GOLD
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -310
	panel.offset_right = 310
	panel.offset_top = -200
	panel.offset_bottom = 120
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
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
	body.custom_minimum_size.x = 570
	box.add_child(body)
	var quest: Dictionary = GameData.QUESTS.get(quest_id, {})
	if not quest.is_empty() and not completed:
		box.add_child(_label("Objectifs", 15, GOLD))
		for step in quest["steps"]:
			box.add_child(_label("▸  " + GameData.quest_step_text(step), 14, TEXT))
	if not quest.is_empty():
		var reward := HBoxContainer.new()
		reward.alignment = BoxContainer.ALIGNMENT_CENTER
		reward.add_theme_constant_override("separation", 10)
		var items: Dictionary = quest.get("rewards", {}).get("items", {})
		var shown: Array = items.keys()
		if quest.has("weapon"):
			shown = [quest["weapon"]]
		for id in shown:
			var slot := _make_slot(Vector2(56, 56))
			_fill_slot(slot, id, items.get(id, 1))
			slot.mouse_filter = Control.MOUSE_FILTER_STOP
			_attach_item_tooltip(slot)
			reward.add_child(slot)
		var info := _label(_rewards_text(quest), 15, XP_COLOR)
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = 300
		reward.add_child(info)
		box.add_child(reward)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	for i in buttons.size():
		var entry: Array = buttons[i]
		var callback: Callable = entry[1]
		row.add_child(_button(entry[0], func():
			panel.queue_free()
			_hide_tooltip()
			if callback.is_valid():
				callback.call(), Vector2(170, 44), i == 0))
	box.add_child(row)
	root.add_child(panel)
	_dialog = panel
	panel.modulate.a = 0.0
	panel.create_tween().tween_property(panel, "modulate:a", 1.0, 0.3)
	return panel


# --- Construction de l'interface -----------------------------------------------

func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_build_hurt_vignette()
	_build_portrait()
	_build_minimap()
	_build_target_frame()
	_build_bottom_bar()

	# Messages (en bas à gauche)
	_log = VBoxContainer.new()
	_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.offset_left = 18
	_log.offset_bottom = -262
	_log.offset_top = _log.offset_bottom
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log)

	# Barre de récolte / fabrication (au-dessus de la barre centrale)
	var progress_box := VBoxContainer.new()
	progress_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	progress_box.offset_left = -150
	progress_box.offset_right = 150
	progress_box.offset_top = -190
	progress_box.offset_bottom = -150
	progress_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_label = _outlined(_label("", 14, TEXT))
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_label.visible = false
	_progress_bar = ProgressBar.new()
	_progress_bar.max_value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size.y = 14
	var bg := _flat_style(Color(0, 0, 0, 0.7))
	bg.border_color = GOLD_DARK
	bg.set_border_width_all(1)
	_progress_bar.add_theme_stylebox_override("background", bg)
	_progress_bar.add_theme_stylebox_override("fill", _flat_style(GOLD))
	_progress_bar.visible = false
	progress_box.add_child(_progress_label)
	progress_box.add_child(_progress_bar)
	root.add_child(progress_box)

	# Bannière (zone, niveau, quête)
	_banner = VBoxContainer.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.offset_top = 120
	_banner.offset_bottom = 220
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_constant_override("separation", 6)
	root.add_child(_banner)

	_build_combo()
	_build_inventory()
	_build_craft()
	_build_bank()
	_build_quest_log()
	_build_world_map()
	_build_pause_menu()
	_build_dungeon_picker()
	_build_stable()
	_build_admin()
	_build_shop()
	_build_auction()
	_build_gems()
	_build_character_sheet()
	_build_plot()
	_build_calendar()
	_build_dungeon_tracker()

	_hover_hint = _outlined(_label("", 14, TEXT))
	_hover_hint.visible = false
	root.add_child(_hover_hint)

	_tooltip = PanelContainer.new()
	var tip_style := _frame_style(10.0)
	tip_style.border_color = GOLD
	tip_style.bg_color = Color(0.06, 0.05, 0.045, 0.97)
	_tooltip.add_theme_stylebox_override("panel", tip_style)
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_text = RichTextLabel.new()
	_tooltip_text.bbcode_enabled = true
	_tooltip_text.fit_content = true
	_tooltip_text.scroll_active = false
	_tooltip_text.custom_minimum_size.x = 300
	_tooltip_text.add_theme_font_size_override("normal_font_size", 14)
	_tooltip_text.add_theme_color_override("default_color", TEXT)
	_tooltip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.add_child(_tooltip_text)
	_tooltip.visible = false
	_tooltip.z_index = 100
	root.add_child(_tooltip)


## Bords de l'écran rougis quand on est touché (et qui battent quand la vie est basse).
func _build_hurt_vignette() -> void:
	_hurt = ColorRect.new()
	_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.75, 1.45, length(p * vec2(0.92, 1.12)));
	COLOR = vec4(0.6, 0.02, 0.02, edge * amount * 0.6);
}
"""
	_hurt.material = mat
	root.add_child(_hurt)


## Compteur de combo (à droite) : grimpe à chaque coup, retombe après 3 s sans frapper.
func _build_combo() -> void:
	_combo_box = Control.new()
	_combo_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_combo_box.offset_left = -330
	_combo_box.offset_right = -60
	_combo_box.offset_top = 40
	_combo_box.offset_bottom = 140
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_box.modulate.a = 0.0
	root.add_child(_combo_box)
	_combo_count = _label("0", 64, Color(1.0, 0.85, 0.45))
	_combo_count.add_theme_color_override("font_outline_color", Color(0.2, 0.05, 0.0))
	_combo_count.add_theme_constant_override("outline_size", 14)
	_combo_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_count.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_combo_count.offset_bottom = 70
	_combo_count.pivot_offset = Vector2(260, 40)
	_combo_box.add_child(_combo_count)
	_combo_title = _outlined(_label("COMBO", 18, Color(0.95, 0.9, 0.8)))
	_combo_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_combo_title.offset_top = 68
	_combo_title.offset_bottom = 92
	_combo_box.add_child(_combo_title)
	var track := ColorRect.new()
	track.color = Color(0, 0, 0, 0.6)
	track.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	track.offset_left = -160
	track.offset_top = 94
	track.offset_bottom = 99
	_combo_box.add_child(track)
	_combo_bar = ColorRect.new()
	_combo_bar.color = Color(1.0, 0.7, 0.3)
	_combo_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track.add_child(_combo_bar)


func _on_hit_landed(_damage: float, crit: bool) -> void:
	_combo += 1
	_combo_timer = 3.0
	_combo_best = maxi(_combo_best, _combo)
	_combo_count.text = str(_combo)
	var rank := _combo_rank(_combo)
	_combo_title.text = ("CRITIQUE ! · " if crit else "") + rank[0]
	_combo_count.add_theme_color_override("font_color", rank[1])
	_combo_box.modulate.a = 1.0 if _combo >= 3 else 0.0
	var tween := _combo_count.create_tween()
	_combo_count.scale = Vector2.ONE * (1.45 if crit else 1.25)
	tween.tween_property(_combo_count, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _combo in [10, 25, 50, 100]:
		_show_banner(rank[0], "%d coups sans t'arrêter" % _combo, rank[1])


func _combo_rank(count: int) -> Array:
	if count >= 50:
		return ["LÉGENDAIRE", Color(1.0, 0.45, 0.95)]
	if count >= 25:
		return ["DÉCHAÎNÉ", Color(1.0, 0.35, 0.2)]
	if count >= 10:
		return ["BRUTAL", Color(1.0, 0.62, 0.2)]
	return ["COMBO", Color(1.0, 0.88, 0.5)]


func _on_killed_mob(_mob: Node) -> void:
	_streak = _streak + 1 if _streak_timer > 0.0 else 1
	_streak_timer = 4.0
	var names := {2: "Double élimination !", 3: "Triple élimination !", 4: "Carnage !", 5: "Massacre !"}
	if _streak >= 2:
		var text: String = names.get(mini(_streak, 5), "Massacre !")
		var label := _label(text.to_upper(), 34, Color(1.0, 0.5, 0.25))
		label.add_theme_color_override("font_outline_color", Color(0.15, 0.02, 0.0))
		label.add_theme_constant_override("outline_size", 12)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		label.offset_left = -300
		label.offset_right = 300
		label.offset_top = -170
		label.offset_bottom = -120
		label.pivot_offset = Vector2(300, 25)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(label)
		label.scale = Vector2.ONE * 1.8
		var tween := label.create_tween()
		tween.tween_property(label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(1.0)
		tween.tween_property(label, "modulate:a", 0.0, 0.5)
		tween.tween_callback(label.queue_free)


func _update_combo(delta: float) -> void:
	_streak_timer = maxf(0.0, _streak_timer - delta)
	if _combo <= 0:
		return
	_combo_timer -= delta
	_combo_bar.anchor_right = clampf(_combo_timer / 3.0, 0.0, 1.0)
	if _combo_timer <= 0.0:
		_combo = 0
		var tween := _combo_box.create_tween()
		tween.tween_property(_combo_box, "modulate:a", 0.0, 0.4)


func _build_portrait() -> void:
	# Plaque dessinée (PortraitPlate) : médaillon rond avec le buste 3D du héros, anneau d'expérience,
	# écu du niveau, puis nom, titre, classe, monnaies et badge VIP.
	_portrait = PortraitPlate.new()
	_portrait.accent = _hero_color()
	_portrait.position = Vector2(8, 6)
	_portrait.size = Vector2(390, 136)
	_portrait.custom_minimum_size = _portrait.size
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_portrait)
	var bust := CharacterPreview.new()
	bust.position = PortraitPlate.MEDAL_C - Vector2.ONE * PortraitPlate.MEDAL_R
	bust.size = Vector2.ONE * PortraitPlate.MEDAL_R * 2
	bust.custom_minimum_size = bust.size
	bust.setup(GameData.selected_hero)
	bust.bust_mode()
	var mask := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tc.a *= smoothstep(0.5, 0.47, distance(UV, vec2(0.5)));\n\tCOLOR = c;\n}"
	mask.shader = shader
	bust.material = mask
	_portrait.add_child(bust)
	_portrait_bust = bust
	_level_label = _outlined(_label("1", 17, Color(1.0, 0.92, 0.7)))
	_level_label.position = PortraitPlate.MEDAL_C + Vector2(-20, PortraitPlate.MEDAL_R - 8)
	_level_label.size = Vector2(40, 22)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait.add_child(_level_label)
	_portrait_vip = _outlined(_label("", 11, Color.WHITE))
	_portrait_vip.position = Vector2(PortraitPlate.MEDAL_C.x + PortraitPlate.MEDAL_R - 15, PortraitPlate.MEDAL_C.y - PortraitPlate.MEDAL_R - 4)
	_portrait_vip.size = Vector2(26, 16)
	_portrait_vip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait.add_child(_portrait_vip)
	var name_label := _outlined(_label(GameData.player_name, 22, Color(0.99, 0.87, 0.6)))
	name_label.position = Vector2(122, 16)
	_portrait.add_child(name_label)
	_portrait_title = _label("", 12, Color(0.95, 0.78, 0.5))
	_portrait_title.position = Vector2(124, 48)
	_portrait.add_child(_portrait_title)
	_portrait_level = _label("", 13, TEXT_DIM)
	_portrait_level.position = Vector2(124, 66)
	_portrait.add_child(_portrait_level)
	_silver_label = _label("", 14, Color(0.85, 0.9, 1.0))
	_silver_label.position = Vector2(124, 90)
	_portrait.add_child(_silver_label)


func _refresh_portrait_vip() -> void:
	if _portrait == null or player == null:
		return
	var lvl := player.vip_level()
	_portrait.vip_level = lvl
	if lvl > 0:
		var c: Color = Content.VIP_COLORS[lvl - 1]
		_portrait.vip_color = c if player.is_premium() else Color(0.45, 0.43, 0.4)
		_portrait_vip.text = "V%d" % lvl
		_portrait_vip.add_theme_color_override("font_color", _portrait.vip_color.lightened(0.2))
	else:
		_portrait_vip.text = ""
	_portrait.queue_redraw()


func _build_minimap() -> void:
	const MAP_D := 196.0
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	holder.offset_left = -MAP_D - 44
	holder.offset_right = -18
	holder.offset_top = 10
	holder.offset_bottom = 10 + MAP_D + 70
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var c := Vector2((MAP_D + 26) * 0.5, MAP_D * 0.5 + 16)
	# Masque rond : la carte n'est visible qu'à l'intérieur du cercle
	var mask := Control.new()
	mask.position = c - Vector2(MAP_D, MAP_D) * 0.5
	mask.size = Vector2(MAP_D, MAP_D)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.draw.connect(func(): mask.draw_circle(mask.size * 0.5, MAP_D * 0.5, Color.WHITE))
	holder.add_child(mask)
	_minimap = Minimap.new()
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap.player = player
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(_minimap)
	# Anneau ciselé, boussole et ombre intérieure
	var ring := Control.new()
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func():
		var r := MAP_D * 0.5
		for i in 6:
			ring.draw_arc(c, r - 2 - i * 2.0, 0, TAU, 64, Color(0, 0, 0, 0.12 - i * 0.018), 2.0, true)
		ring.draw_arc(c, r + 7, 0, TAU, 72, OrbFrame.METAL, 14.0, true)
		ring.draw_arc(c, r + 14, 0, TAU, 72, Color(0, 0, 0, 0.9), 2.0, true)
		ring.draw_arc(c, r + 13, 0, TAU, 72, OrbFrame.GOLD, 1.4, true)
		ring.draw_arc(c, r + 0.5, 0, TAU, 72, OrbFrame.GOLD_DARK, 2.5, true)
		ring.draw_arc(c, r + 1, 0, TAU, 72, OrbFrame.GOLD, 1.0, true)
		for i in 36:
			var a := TAU * i / 36.0
			var dir := Vector2.from_angle(a)
			ring.draw_line(c + dir * (r + 4), c + dir * (r + (10 if i % 9 == 0 else 6)), Color(OrbFrame.GOLD, 0.5 if i % 9 == 0 else 0.2), 1.2)
		var font := ring.get_theme_default_font()
		for entry in [["N", -PI / 2], ["E", 0.0], ["S", PI / 2], ["O", PI]]:
			var dir: Vector2 = Vector2.from_angle(entry[1])
			var at: Vector2 = c + dir * (r + 7)
			ring.draw_circle(at, 9.0, Color(0.06, 0.05, 0.05))
			ring.draw_arc(at, 9.0, 0, TAU, 20, OrbFrame.GOLD, 1.2, true)
			ring.draw_string(font, at + Vector2(-8, 5), entry[0], HORIZONTAL_ALIGNMENT_CENTER, 16, 12,
				Color(1.0, 0.45, 0.35) if entry[0] == "N" else ActionSlot.GOLD_LIGHT))
	holder.add_child(ring)
	# Nom de la zone sur un ruban sous la carte
	var ribbon := Control.new()
	ribbon.position = Vector2(c.x - 118, c.y + MAP_D * 0.5 + 12)
	ribbon.size = Vector2(236, 28)
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.draw.connect(func():
		var w := ribbon.size.x
		var h := ribbon.size.y
		var shape := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - 12, h * 0.5), Vector2(w, h), Vector2(0, h), Vector2(12, h * 0.5)])
		ribbon.draw_colored_polygon(shape, Color(0.07, 0.06, 0.06, 0.92))
		var line := shape.duplicate()
		line.append(shape[0])
		ribbon.draw_polyline(line, OrbFrame.GOLD_DARK, 2.0, true)
		ribbon.draw_line(Vector2(16, 3), Vector2(w - 16, 3), Color(OrbFrame.GOLD, 0.5), 1.0))
	holder.add_child(ribbon)
	_zone_label = _outlined(_label("Vaelmyr", 15, GOLD))
	_zone_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ribbon.add_child(_zone_label)
	# Zoom et grande carte
	var buttons := VBoxContainer.new()
	buttons.position = Vector2(c.x + MAP_D * 0.5 - 4, c.y + MAP_D * 0.5 - 70)
	buttons.add_theme_constant_override("separation", 3)
	holder.add_child(buttons)
	for entry in [["+", -1.0], ["-", 1.0], ["M", 0.0]]:
		var b := _button(entry[0], func():
			if entry[1] == 0.0:
				_toggle(_world_map_window)
			else:
				_minimap.view_radius = clampf(_minimap.view_radius + entry[1] * 12.0, 24.0, 96.0), Vector2(24, 22))
		b.add_theme_font_size_override("font_size", 13)
		b.mouse_entered.connect(func(): _show_tooltip("Grande carte (M)" if entry[1] == 0.0 else "Zoom de la carte"))
		b.mouse_exited.connect(_hide_tooltip)
		buttons.add_child(b)
	# Suivi des quêtes sous la carte
	var tracker_holder := VBoxContainer.new()
	tracker_holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tracker_holder.offset_left = -256
	tracker_holder.offset_right = -18
	tracker_holder.offset_top = MAP_D + 76
	tracker_holder.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tracker_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker_holder.add_theme_constant_override("separation", 6)
	tracker_holder.add_child(_outlined(_label("I sac · G gemmes · J quêtes · N destinée · M carte", 11, TEXT_DIM)))
	_combat_meter = CombatMeter.new()
	_combat_meter.setup(player)
	tracker_holder.add_child(_combat_meter)
	_quest_tracker = VBoxContainer.new()
	_quest_tracker.add_theme_constant_override("separation", 8)
	_quest_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker_holder.add_child(_quest_tracker)
	root.add_child(tracker_holder)


## Grande carte du monde (M).
func _build_world_map() -> void:
	_world_map_window = _window("Carte de Vaelmyr", Vector2(760, 0), true)
	_world_map_window.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_world_map_window.offset_left = -390
	_world_map_window.offset_right = 390
	_world_map_window.offset_top = -400
	_world_map_window.offset_bottom = 380
	var body: VBoxContainer = _world_map_window.get_node("Body")
	var frame := PanelContainer.new()
	var style := _flat_style(Color(0.05, 0.045, 0.04))
	style.border_color = OrbFrame.GOLD_DARK
	style.set_border_width_all(3)
	frame.add_theme_stylebox_override("panel", style)
	var map := Minimap.new()
	map.centered = false
	map.player = player
	map.custom_minimum_size = Vector2(700, 640)
	map.clip_contents = true
	frame.add_child(map)
	body.add_child(frame)
	body.add_child(_label("Ville au centre, fermée · ses portes mènent aux zones T1 · plus on s’éloigne, plus le tier monte (jusqu’au T6) · en bas à droite : tout le monde", 13, TEXT_DIM))


func _build_target_frame() -> void:
	_target_frame = PanelContainer.new()
	_target_frame.add_theme_stylebox_override("panel", _frame_style(8.0))
	_target_frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_target_frame.offset_left = -170
	_target_frame.offset_right = 170
	_target_frame.offset_top = 14
	_target_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_target_name = _label("", 18, TEXT)
	_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_target_name)
	var bar := Panel.new()
	bar.custom_minimum_size = Vector2(320, 14)
	var bar_style := _flat_style(Color(0, 0, 0, 0.8))
	bar_style.border_color = GOLD_DARK
	bar_style.set_border_width_all(1)
	bar.add_theme_stylebox_override("panel", bar_style)
	_target_fill = ColorRect.new()
	_target_fill.color = Color(0.82, 0.18, 0.15)
	_target_fill.anchor_bottom = 1.0
	_target_fill.offset_left = 1
	_target_fill.offset_top = 1
	_target_fill.offset_bottom = -1
	bar.add_child(_target_fill)
	box.add_child(bar)
	_target_info = _label("", 13, TEXT_DIM)
	_target_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_target_info)
	_target_frame.add_child(box)
	_target_frame.visible = false
	root.add_child(_target_frame)


func _build_bottom_bar() -> void:
	# Plaque centrale : fioles et attaques à gauche, Q W E au centre (plus grands), roulade et nourriture à droite
	_action_bar = ActionBar.new()
	_action_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_action_bar.offset_left = -BAR_W * 0.5
	_action_bar.offset_right = BAR_W * 0.5
	_action_bar.offset_top = -BAR_H - 8
	_action_bar.offset_bottom = -8
	_action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_bar.dividers = PackedFloat32Array([110.0, BAR_W - 172.0])
	root.add_child(_action_bar)
	_action_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_action_bar.gui_input.connect(func(_e): pass)
	var xp_hover := Control.new()
	xp_hover.position = Vector2(BAR_W * 0.5 - 127, 4)
	xp_hover.size = Vector2(254, 22)
	xp_hover.mouse_filter = Control.MOUSE_FILTER_STOP
	xp_hover.mouse_entered.connect(func(): _show_tooltip("[color=#%s]Expérience · niveau %d[/color]\n%s\nTuer des monstres, récolter, fabriquer et rendre des quêtes fait gagner de l'expérience." % [XP_COLOR.to_html(false), player.level, _xp_label.text]))
	xp_hover.mouse_exited.connect(_hide_tooltip)
	_action_bar.add_child(xp_hover)
	_xp_label = _label("", 11, Color.WHITE)
	_xp_label.visible = false
	_action_bar.add_child(_xp_label)

	# Fioles 1 et 2
	for k in 2:
		var flask := _flask(_action_bar, "potion_health" if k == 0 else "potion_mana", str(k + 1),
			Color(0.95, 0.16, 0.12) if k == 0 else Color(0.22, 0.42, 1.0))
		flask.position = Vector2(14 + k * 46, 42)
		_flasks.append(flask)
	# Attaque de base (clic gauche) et clic droit
	_attack_slot = ActionSlot.make(52, "Clic", false)
	_attack_slot.position = Vector2(124, 52)
	_attack_slot.mouse_entered.connect(func(): _show_tooltip(_attack_tooltip()))
	_attack_slot.mouse_exited.connect(_hide_tooltip)
	_action_bar.add_child(_attack_slot)
	_skill_slots["rmb"] = _skill_slot(_action_bar, "Droit", "skill", 52.0, Vector2(184, 52))
	# Q W E : les trois compétences jouables, au centre
	for i in Player.SKILL_KEYS.size():
		var key: String = Player.SKILL_KEYS[i]
		var entry := _skill_slot(_action_bar, key.to_upper(), "skill", 66.0, Vector2(BAR_W * 0.5 - 108 + i * 75, 38))
		entry["slot"].big = true
		_skill_slots[key] = entry
	# Roulade, puis la nourriture
	_skill_slots["roll"] = _skill_slot(_action_bar, "Espace", "roll", 52.0, Vector2(BAR_W - 240, 52))
	var fx := BAR_W - 160.0
	for id in FOODS:
		var cell := _make_slot(Vector2(44, 44))
		cell.position = Vector2(fx, 56)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		_fill_slot(cell, id, 0)
		_attach_item_tooltip(cell)
		var food_id: String = id
		cell.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				player.use_item(food_id))
		_action_bar.add_child(cell)
		_food_slots[id] = cell
		fx += 48.0

	# Globes de part et d'autre de la plaque
	_orbs["health"] = _orb(false, Color(0.95, 0.18, 0.14), Color(0.32, 0.02, 0.03), "Vie")
	_orbs["mana"] = _orb(true, Color(0.25, 0.45, 1.0), Color(0.03, 0.05, 0.3), "Mana")

	# Menus (sac, ateliers, quêtes, destinée) : petit plateau en bas à droite
	var tray := PanelContainer.new()
	var tray_style := _frame_style(6.0)
	tray_style.bg_color = Color(0.06, 0.055, 0.06, 0.92)
	tray.add_theme_stylebox_override("panel", tray_style)
	tray.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	tray.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tray.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tray.offset_right = -14
	tray.offset_bottom = -12
	var menus := GridContainer.new()
	menus.columns = 3
	menus.add_theme_constant_override("h_separation", 5)
	menus.add_theme_constant_override("v_separation", 5)
	menus.add_child(_menu_button("bag", "Sac (I)", func(): _toggle(_inventory_window)))
	menus.add_child(_menu_button("hammer", "Ateliers (C)", func(): _toggle(_craft_window)))
	menus.add_child(_menu_button("scroll", "Journal de quêtes (J)", func(): _toggle(_quest_window)))
	menus.add_child(_menu_button("tree", "Panneau du destin : métiers et compétences (N)", func(): _toggle(_destiny_window)))
	menus.add_child(_menu_button("horse", "Monture : monter / descendre (A)", func(): player.toggle_mount()))
	menus.add_child(_menu_button("coin", "Boutique : pièces d'or et VIP (B)", func():
		_toggle(_shop_window)
		_refresh_shop()))
	menus.add_child(_menu_button("skills", "Personnage et compétences (P)", toggle_character_sheet))
	menus.add_child(_menu_button("gem", "Gemmes équipées (G)", func():
		if _inventory_window.visible and _inv_tab == "gems":
			_inventory_window.visible = false
		else:
			open_inventory_tab("gems")))
	menus.add_child(_menu_button("gift", "Calendrier de l'Avent (K)", func():
		if _calendar_window.visible:
			_calendar_window.visible = false
		else:
			open_calendar()))
	tray.add_child(menus)
	root.add_child(tray)
	_build_skill_chooser()


## Cadre en fer forgé ancré en bas à gauche (left = true) ou en bas à droite.
func _ornate(kind: String, mirrored: bool, from: Vector2, to: Vector2, left: bool) -> OrnateFrame:
	var frame := OrnateFrame.new()
	frame.kind = kind
	frame.mirrored = mirrored
	frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT if left else Control.PRESET_BOTTOM_RIGHT)
	frame.offset_left = from.x
	frame.offset_top = from.y
	frame.offset_right = to.x
	frame.offset_bottom = to.y
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	return frame


## Globe de vie (à gauche) ou de mana (à droite), dans le coin de l'écran.
func _orb(right: bool, top: Color, bottom: Color, title: String) -> Dictionary:
	var r := ORB_R
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	var cx := (BAR_W * 0.5 + r - 6.0) * (1.0 if right else -1.0)
	holder.offset_left = cx - r - 22
	holder.offset_right = cx + r + 22
	holder.offset_top = -ORB_Y - r - 22
	holder.offset_bottom = -ORB_Y + r + 22
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var frame := OrbFrame.new()
	frame.radius = r
	frame.right = right
	frame.accent = top
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	var orb := ColorRect.new()
	orb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	orb.offset_left = 22
	orb.offset_top = 22
	orb.offset_right = -22
	orb.offset_bottom = -22
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = ORB_SHADER
	mat.set_shader_parameter("liquid_top", top)
	mat.set_shader_parameter("liquid_bottom", bottom)
	orb.material = mat
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(orb)
	var title_l := _outlined(_label(title.to_upper(), 12, Color(0.9, 0.8, 0.6)))
	title_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title_l.offset_left = -60
	title_l.offset_right = 60
	title_l.offset_top = -24
	title_l.offset_bottom = -6
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(title_l)
	var label := _outlined(_label("", 18, Color.WHITE))
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.offset_left = -80
	label.offset_right = 80
	label.offset_top = -6
	label.offset_bottom = 20
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(label)
	# Survol : détail de la vie ou du mana
	var hover := Control.new()
	hover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hover.offset_left = 22
	hover.offset_top = 22
	hover.offset_right = -22
	hover.offset_bottom = -22
	hover.mouse_filter = Control.MOUSE_FILTER_STOP
	hover.mouse_entered.connect(func():
		if right:
			_show_tooltip("[font_size=19][color=#6a8cff]Mana[/color][/font_size]\n%s\nSert à lancer les compétences Q, W, E. Se régénère tout seul ; la potion bleue (2) en rend d'un coup." % label.text)
		else:
			_show_tooltip("[font_size=19][color=#ff5a48]Vie[/color][/font_size]\n%s\nLa potion rouge (1) et la nourriture la rendent. Les gemmes bleues montrent ton bouclier." % label.text))
	hover.mouse_exited.connect(_hide_tooltip)
	holder.add_child(hover)
	return {"mat": mat, "label": label, "frame": frame}


## Fiole ronde dessinée : verre sombre, liquide qui baisse avec le nombre de potions, bouchon.
func _flask(parent: Control, item: String, key: String, color: Color) -> Control:
	var flask := Control.new()
	flask.size = Vector2(40, 72)
	flask.mouse_filter = Control.MOUSE_FILTER_STOP
	flask.set_meta("item", item)
	flask.draw.connect(func():
		var count := player.inventory.count(item) if player else 0
		var c := Vector2(20, 38)
		var r := 18.0
		flask.draw_circle(c + Vector2(0, 3), r + 3, Color(0, 0, 0, 0.5))
		flask.draw_rect(Rect2(14, 8, 12, 14), Color(0.1, 0.1, 0.13))
		flask.draw_rect(Rect2(14, 8, 12, 14), ActionBar.GOLD_DARK, false, 1.5)
		flask.draw_rect(Rect2(12, 1, 16, 9), Color(0.45, 0.3, 0.17))
		flask.draw_rect(Rect2(12, 1, 16, 3), Color(0.6, 0.42, 0.25))
		flask.draw_circle(c, r, Color(0.04, 0.04, 0.06))
		var fill := clampf(count / 5.0, 0.0, 1.0)
		if count > 0:
			fill = maxf(fill, 0.35)
		if fill > 0.0:
			var level := c.y + r - 2.0 * r * fill
			var pts := PackedVector2Array()
			for i in 25:
				var a := TAU * i / 24.0
				var p := c + Vector2(cos(a), sin(a)) * (r - 2.5)
				pts.append(Vector2(p.x, maxf(p.y, level)))
			flask.draw_colored_polygon(pts, color.darkened(0.2))
			flask.draw_line(Vector2(c.x - sqrt(maxf(0.0, (r - 2.5) * (r - 2.5) - pow(level - c.y, 2))), level),
				Vector2(c.x + sqrt(maxf(0.0, (r - 2.5) * (r - 2.5) - pow(level - c.y, 2))), level), color.lightened(0.35), 2.0)
		var cooldown := player.potion_cooldown / Player.POTION_COOLDOWN if player else 0.0
		if cooldown > 0.0:
			flask.draw_arc(c, r - 1, -PI / 2, -PI / 2 + TAU * cooldown, 24, Color(0, 0, 0, 0.7), 4.0)
		flask.draw_arc(c + Vector2(-5, -5), r * 0.55, PI * 1.05, PI * 1.45, 8, Color(1, 1, 1, 0.35), 2.0)
		flask.draw_arc(c, r, 0, TAU, 32, ActionBar.GOLD_DARK, 2.5, true)
		flask.draw_arc(c, r + 1, 0, TAU, 32, Color(ActionBar.GOLD, 0.6), 1.0, true)
		var font := flask.get_theme_default_font()
		flask.draw_string_outline(font, Vector2(0, 46), str(count), HORIZONTAL_ALIGNMENT_CENTER, 40, 15, 4, Color.BLACK)
		flask.draw_string(font, Vector2(0, 46), str(count), HORIZONTAL_ALIGNMENT_CENTER, 40, 15, Color.WHITE)
		var badge := Rect2(Vector2(11, 58), Vector2(18, 14))
		flask.draw_rect(badge, Color(0.06, 0.05, 0.05))
		flask.draw_rect(badge, ActionBar.GOLD_DARK.lightened(0.15), false, 1.0)
		flask.draw_string(font, Vector2(11, 69), key, HORIZONTAL_ALIGNMENT_CENTER, 18, 11, ActionSlot.GOLD_LIGHT))
	flask.mouse_entered.connect(func(): _show_tooltip(_item_tooltip(item)))
	flask.mouse_exited.connect(_hide_tooltip)
	flask.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			player.use_item(item))
	parent.add_child(flask)
	return flask


## Bouton de menu carré avec un petit dessin (sac, marteau, parchemin).
func _menu_button(glyph: String, tip: String, callback: Callable) -> Button:
	var button := _button("", callback, Vector2(42, 42))
	button.mouse_entered.connect(func(): _show_tooltip("[color=#%s]%s[/color]" % [GOLD.to_html(false), tip]))
	button.mouse_exited.connect(_hide_tooltip)
	var art := Control.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_menu_glyph.bind(art, glyph))
	button.add_child(art)
	return button


func _draw_menu_glyph(art: Control, glyph: String) -> void:
	var c := art.size * 0.5
	var ink := Color(0.86, 0.72, 0.45)
	match glyph:
		"bag":
			art.draw_circle(c + Vector2(0, 4), 10.0, ink.darkened(0.35))
			art.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -4), c + Vector2(6, -4), c + Vector2(3, -10), c + Vector2(-3, -10)]), ink.darkened(0.35))
			art.draw_line(c + Vector2(-6, -4), c + Vector2(6, -4), ink, 2.0)
			art.draw_circle(c + Vector2(-3, 1), 2.5, Color(1, 1, 1, 0.25))
		"hammer":
			art.draw_line(c + Vector2(-8, 10), c + Vector2(5, -3), Color(0.55, 0.38, 0.2), 3.0)
			art.draw_colored_polygon(PackedVector2Array([c + Vector2(-1, -9), c + Vector2(6, -14), c + Vector2(13, -6), c + Vector2(6, -1)]), ink)
		"horse":
			var body := Color(0.86, 0.72, 0.45)
			art.draw_rect(Rect2(c + Vector2(-10, -3), Vector2(16, 8)), body)
			for x in [-9.0, -5.0, 2.0, 5.0]:
				art.draw_line(c + Vector2(x, 5), c + Vector2(x, 12), body, 2.0)
			art.draw_line(c + Vector2(5, -2), c + Vector2(9, -10), body, 4.0)
			art.draw_rect(Rect2(c + Vector2(7, -13), Vector2(8, 5)), body)
			art.draw_line(c + Vector2(-10, -2), c + Vector2(-14, 6), body.darkened(0.3), 2.0)
			art.draw_rect(Rect2(c + Vector2(-6, -6), Vector2(8, 4)), Color(0.7, 0.25, 0.2))
		"coin":
			art.draw_circle(c + Vector2(3, 3), 9.0, Color(0.72, 0.52, 0.16))
			art.draw_circle(c + Vector2(-2, -2), 9.0, Color(0.97, 0.8, 0.36))
			art.draw_arc(c + Vector2(-2, -2), 6.0, 0, TAU, 16, Color(0.72, 0.52, 0.16), 1.5)
			art.draw_line(c + Vector2(-2, -6), c + Vector2(-2, 2), Color(0.72, 0.52, 0.16), 2.0)
		"skills":
			var star := PackedVector2Array()
			for k in 10:
				var r := 11.0 if k % 2 == 0 else 4.5
				var ang := -PI / 2 + k * PI / 5
				star.append(c + Vector2(cos(ang), sin(ang)) * r)
			art.draw_colored_polygon(star, Color(0.98, 0.78, 0.35))
			star.append(star[0])
			art.draw_polyline(star, ink, 1.4)
		"gem":
			var pts := PackedVector2Array([c + Vector2(-10, -4), c + Vector2(-5, -10), c + Vector2(5, -10), c + Vector2(10, -4), c + Vector2(0, 11)])
			art.draw_colored_polygon(pts, Color(0.55, 0.4, 0.95))
			art.draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -4), c + Vector2(10, -4), c + Vector2(0, 11)]), Color(0.4, 0.28, 0.8))
			art.draw_polyline(PackedVector2Array([c + Vector2(-10, -4), c + Vector2(-5, -10), c + Vector2(5, -10), c + Vector2(10, -4), c + Vector2(0, 11), c + Vector2(-10, -4)]), ink, 1.5)
			art.draw_line(c + Vector2(-10, -4), c + Vector2(10, -4), ink, 1.2)
		"gift":
			art.draw_rect(Rect2(c + Vector2(-10, -5), Vector2(20, 15)), Color(0.75, 0.2, 0.2))
			art.draw_rect(Rect2(c + Vector2(-11, -9), Vector2(22, 5)), Color(0.85, 0.25, 0.25))
			art.draw_rect(Rect2(c + Vector2(-2, -9), Vector2(4, 19)), ink)
			art.draw_circle(c + Vector2(-4, -11), 3.5, ink)
			art.draw_circle(c + Vector2(4, -11), 3.5, ink)
		"tree":
			var pts := [c + Vector2(-9, 8), c + Vector2(0, 0), c + Vector2(9, 8), c + Vector2(0, -10), c + Vector2(-9, -6), c + Vector2(9, -6)]
			for k in [[1, 0], [1, 2], [1, 3], [3, 4], [3, 5]]:
				art.draw_line(pts[k[0]], pts[k[1]], ink.darkened(0.3), 2.0)
			for p in pts:
				art.draw_circle(p, 3.2, ink)
		_:
			art.draw_rect(Rect2(c + Vector2(-8, -9), Vector2(16, 18)), Color(0.85, 0.78, 0.6))
			art.draw_circle(c + Vector2(-8, -9), 3.0, ink.darkened(0.3))
			art.draw_circle(c + Vector2(8, 9), 3.0, ink.darkened(0.3))
			for y in [-4.0, 0.0, 4.0]:
				art.draw_line(c + Vector2(-5, y), c + Vector2(5, y), Color(0.35, 0.28, 0.2), 1.2)


func _attack_tooltip() -> String:
	var weapon: String = player.equipment["weapon"]
	var weapon_name := GameData.item_name(weapon) if weapon != "" else "Mains nues"
	var basic := ClassData.basic(GameData.selected_hero)
	var style := player.attack_style()
	return "[font_size=19][color=#%s]%s[/color][/font_size]  [color=#%s](clic gauche)[/color]\n%s\n[color=#%s]%s · %d dégâts · une attaque toutes les %.2f s · portée %d m[/color]" % [
		GOLD.to_html(false), basic["name"], TEXT_DIM.to_html(false), basic["desc"], TEXT_DIM.to_html(false),
		weapon_name, roundi(player.get_damage() * basic["power"]), style["cooldown"] / player.attack_speed(), roundi(style["range"])]


func _skill_slot(parent: Control, key_text: String, kind: String, slot_size: float, at: Vector2) -> Dictionary:
	var slot := ActionSlot.make(slot_size, key_text)
	slot.position = at
	if kind == "roll":
		(slot.icon as SkillIcon).setup("roll", Color(0.7, 0.85, 1.0))
	slot.mouse_entered.connect(_on_slot_hover.bind(kind, key_text))
	slot.mouse_exited.connect(_hide_tooltip)
	slot.pressed.connect(func():
		if kind == "roll":
			player.roll(Vector3.ZERO)
		else:
			player.use_ability(_slot_key(key_text)))
	if kind == "skill" and key_text.length() == 1:
		slot.alt_pressed.connect(_open_skill_chooser.bind(_slot_key(key_text), slot))
	parent.add_child(slot)
	return {"slot": slot, "icon": slot.icon}


## Choix de la compétence d'un emplacement (clic droit sur Q, W ou E) : deux compétences au choix.
func _build_skill_chooser() -> void:
	_skill_chooser = PanelContainer.new()
	var style := _frame_style(10.0)
	style.border_color = GOLD
	style.bg_color = Color(0.05, 0.045, 0.05, 0.97)
	_skill_chooser.add_theme_stylebox_override("panel", style)
	_skill_chooser.visible = false
	_skill_chooser.z_index = 50
	root.add_child(_skill_chooser)


func _open_skill_chooser(key: String, slot: Control) -> void:
	_hide_tooltip()
	_clear(_skill_chooser)
	var index := Player.SKILL_KEYS.find(key)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(_label("Compétence %s : choisis-en une" % key.to_upper(), 15, GOLD))
	var options := ClassData.slot_options(GameData.selected_hero, index)
	for option in 2:
		var skill: Dictionary = ClassData.SKILLS[options[option]]
		var unlock: int = 1 if option == 0 else ClassData.ALT_UNLOCK[index]
		var chosen: bool = player.skill_choice[index] == option
		var button := Button.new()
		button.custom_minimum_size = Vector2(360, 64)
		var bstyle := _flat_style(Color(0.16, 0.11, 0.06, 0.95) if chosen else Color(0.08, 0.07, 0.07, 0.95))
		bstyle.border_color = GOLD if chosen else Color(0.3, 0.25, 0.18)
		bstyle.set_border_width_all(2)
		button.add_theme_stylebox_override("normal", bstyle)
		var hover := bstyle.duplicate() as StyleBoxFlat
		hover.border_color = ActionSlot.GOLD_LIGHT
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_right = -8
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := SkillIcon.new()
		icon.custom_minimum_size = Vector2(48, 48)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.setup(skill["glyph"], skill["color"])
		icon.set_dimmed(player.level < unlock)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var text := RichTextLabel.new()
		text.bbcode_enabled = true
		text.fit_content = true
		text.scroll_active = false
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_theme_font_size_override("normal_font_size", 13)
		var status := "[color=#9ad070]équipée[/color]" if chosen else ("[color=#e06050]niveau %d[/color]" % unlock if player.level < unlock else "[color=#a8a090]clic pour équiper[/color]")
		text.text = "[color=#%s][font_size=16]%s[/font_size][/color]  %s\n[color=#c8c0b0]%s[/color]" % [skill["color"].lightened(0.3).to_html(false), skill["name"], status, skill["desc"]]
		row.add_child(text)
		button.add_child(row)
		button.custom_minimum_size.x = 420
		var pick := option
		button.pressed.connect(func():
			if player.choose_skill(index, pick):
				_skill_chooser.visible = false)
		box.add_child(button)
	box.add_child(_label("Clic droit sur Q, W ou E pour changer · la touche lance la compétence", 12, TEXT_DIM))
	_skill_chooser.add_child(box)
	_skill_chooser.visible = true
	_skill_chooser.reset_size()
	var at := slot.global_position + Vector2(slot.size.x * 0.5, 0)
	_skill_chooser.position = Vector2(clampf(at.x - _skill_chooser.size.x * 0.5, 8, root.size.x - _skill_chooser.size.x - 8), at.y - _skill_chooser.size.y - 18)


func _on_slot_hover(kind: String, key_text: String) -> void:
	if kind == "skill":
		var text := _skill_tooltip(player.skill_for_key(_slot_key(key_text)), "Clic droit" if key_text == "Droit" else key_text)
		if key_text.length() == 1:
			text += "\n[color=#%s]Clic droit : changer de compétence[/color]" % GOLD.to_html(false)
		_show_tooltip(text)
	elif kind == "roll":
		_show_tooltip("[font_size=19][color=#%s]Roulade[/color][/font_size]  [color=#%s](Espace)[/color]\nRoule vers la souris. Tu es invulnérable pendant la roulade : parfait pour éviter un coup quand un monstre prend son élan (zone rouge)." % [GOLD.to_html(false), TEXT_DIM.to_html(false)])
	else:
		_show_tooltip(_item_tooltip(kind))


func _build_inventory() -> void:
	# Grande fenêtre à droite de l'écran : le héros et ses statistiques à gauche, le sac à droite.
	# Avec la banque ou un coffre d'île ouverts, seule la colonne du sac reste (mode compact).
	_inventory_window = PanelContainer.new()
	_inventory_window.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_inventory_window.anchor_left = 1.0
	_inventory_window.offset_right = -12
	_inventory_window.offset_top = 12
	var frame := _frame_style(14.0)
	frame.bg_color = Color(0.065, 0.058, 0.052, 0.98)
	frame.border_color = OrnateFrame.BRONZE
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(5)
	_inventory_window.add_theme_stylebox_override("panel", frame)
	_inventory_window.visible = false
	_inventory_window.visibility_changed.connect(func():
		if _inventory_window.visible:
			_set_inv_compact(_bank_window.visible or _store_open()))
	root.add_child(_inventory_window)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 10)
	_inventory_window.add_child(body)

	# En-tête : nom, titre, classe et niveau ; monnaies ; fermer
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var crest := PanelContainer.new()
	var crest_style := _flat_style(Color(0.12, 0.09, 0.06), 0.0)
	crest_style.border_color = GOLD
	crest_style.set_border_width_all(2)
	crest_style.set_corner_radius_all(22)
	crest.add_theme_stylebox_override("panel", crest_style)
	crest.custom_minimum_size = Vector2(44, 44)
	_inv_level_badge = _outlined(_label("1", 20, Color(0.98, 0.86, 0.6)))
	_inv_level_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_level_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crest.add_child(_inv_level_badge)
	header.add_child(crest)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	name_row.add_child(_outlined(_label(GameData.player_name, 22, Color(0.98, 0.86, 0.6))))
	_inv_title = _label("", 13, Color(0.95, 0.8, 0.55))
	_inv_title.size_flags_vertical = Control.SIZE_SHRINK_END
	name_row.add_child(_inv_title)
	titles.add_child(name_row)
	_inv_subtitle = _label("", 13, TEXT_DIM)
	titles.add_child(_inv_subtitle)
	_inv_xp_bar = ProgressBar.new()
	_inv_xp_bar.show_percentage = false
	_inv_xp_bar.custom_minimum_size = Vector2(260, 5)
	_inv_xp_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_inv_xp_bar.add_theme_stylebox_override("background", _flat_style(Color(0.03, 0.03, 0.03)))
	_inv_xp_bar.add_theme_stylebox_override("fill", _flat_style(Color(0.62, 0.45, 0.95)))
	titles.add_child(_inv_xp_bar)
	header.add_child(titles)
	_inv_money = HBoxContainer.new()
	_inv_money.add_theme_constant_override("separation", 6)
	_inv_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_inv_money)
	header.add_child(_close_button(func():
		_inventory_window.visible = false
		_hide_tooltip()))
	body.add_child(header)
	body.add_child(_separator())
	_add_chrome(_inventory_window, 14.0)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)

	# --- Colonne gauche : poupée, statistiques, passifs, arme de classe ---
	_inv_left = VBoxContainer.new()
	_inv_left.custom_minimum_size.x = INV_LEFT
	_inv_left.add_theme_constant_override("separation", 10)
	columns.add_child(_inv_left)
	var doll := HBoxContainer.new()
	doll.add_theme_constant_override("separation", 8)
	doll.alignment = BoxContainer.ALIGNMENT_CENTER
	_inv_left.add_child(doll)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	doll.add_child(left)
	var stage := Panel.new()
	stage.custom_minimum_size = Vector2(INV_LEFT - 2 * 64 - 24, 236)
	var stage_style := _flat_style(Color(0.03, 0.028, 0.03))
	stage_style.border_color = OrnateFrame.BRONZE_DARK
	stage_style.set_border_width_all(1)
	stage_style.set_corner_radius_all(4)
	stage.add_theme_stylebox_override("panel", stage_style)
	var glow := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.36, 0.29, 0.2, 0.6))
	gradient.set_color(1, Color(0, 0, 0, 0))
	var glow_tex := GradientTexture2D.new()
	glow_tex.gradient = gradient
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.6)
	glow_tex.fill_to = Vector2(0.5, 0.0)
	glow.texture = glow_tex
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(glow)
	_preview = CharacterPreview.new()
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.setup(GameData.selected_hero)
	stage.add_child(_preview)
	var hint := _outlined(_label("⟲ glisse pour tourner", 11, TEXT_DIM))
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -80
	hint.offset_right = 80
	hint.offset_top = -20
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(hint)
	doll.add_child(stage)
	doll.add_child(right)
	for slot in ["head", "armor", "feet", "weapon", "offhand", "mount"]:
		var cell := _make_slot(Vector2(60, 60))
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		var slot_name: String = slot
		cell.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed:
				_on_equip_clicked(slot_name))
		_attach_item_tooltip(cell)
		(left if slot in ["head", "armor", "feet"] else right).add_child(cell)
		_equip_slots[slot] = cell
	_inv_left.add_child(_section_title("Statistiques"))
	_inv_stats = GridContainer.new()
	_inv_stats.columns = 2
	_inv_stats.add_theme_constant_override("h_separation", 6)
	_inv_stats.add_theme_constant_override("v_separation", 6)
	_inv_left.add_child(_inv_stats)
	# Les trois passifs de la classe (survol = description)
	var passive_row := HFlowContainer.new()
	passive_row.add_theme_constant_override("h_separation", 6)
	passive_row.add_theme_constant_override("v_separation", 4)
	_inv_left.add_child(passive_row)
	for passive in ClassData.PASSIVES.get(GameData.selected_hero, []):
		var badge := PanelContainer.new()
		var badge_style := _flat_style(Color(0.09, 0.075, 0.06, 0.95))
		badge_style.border_color = OrnateFrame.BRONZE_DARK
		badge_style.set_border_width_all(1)
		badge_style.set_corner_radius_all(3)
		badge_style.content_margin_left = 7
		badge_style.content_margin_right = 7
		badge_style.content_margin_top = 2
		badge_style.content_margin_bottom = 2
		badge.add_theme_stylebox_override("panel", badge_style)
		badge.add_child(_label("✦ " + passive["name"], 11, GOLD))
		badge.mouse_filter = Control.MOUSE_FILTER_STOP
		var text := "[font_size=18][color=#%s]%s[/color][/font_size]  [color=#%s](passif)[/color]\n%s" % [
			GOLD.to_html(false), passive["name"], TEXT_DIM.to_html(false), passive["desc"]]
		badge.mouse_entered.connect(func(): _show_tooltip(text))
		badge.mouse_exited.connect(_hide_tooltip)
		passive_row.add_child(badge)
	_inv_left.add_child(_section_title("Arme de classe"))
	_inv_weapon_card = VBoxContainer.new()
	_inv_left.add_child(_inv_weapon_card)

	# --- Colonne droite : onglets ---
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.custom_minimum_size.x = INV_WIDTH - 28
	side.clip_contents = true
	side.add_theme_constant_override("separation", 8)
	columns.add_child(side)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	for entry in [["bag", "Sac"], ["weapons", "Armes"], ["gems", "Gemmes"], ["dust", "Poussières"], ["skins", "Skins"], ["titles", "Titres"]]:
		var tab_id: String = entry[0]
		var tab := _button(entry[1], func(): _set_inv_tab(tab_id), Vector2(0, 32))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 13)
		tabs.add_child(tab)
		_inv_tab_buttons[tab_id] = tab
	side.add_child(tabs)

	# Sac : filtres, poids, grille, fiche de l'objet choisi
	var bag_view := VBoxContainer.new()
	bag_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bag_view.add_theme_constant_override("separation", 7)
	_bag_view = bag_view
	side.add_child(bag_view)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 4)
	for entry in BAG_FILTERS:
		var f: String = entry[0]
		var chip := _button(entry[1], func():
			_bag_filter = f
			_refresh_inventory(), Vector2(0, 26))
		chip.add_theme_font_size_override("font_size", 12)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chips.add_child(chip)
		_bag_filter_buttons[f] = chip
	bag_view.add_child(chips)
	var bag_head := HBoxContainer.new()
	_weight_label = _label("", 13, TEXT)
	_weight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_head.add_child(_weight_label)
	_bag_count = _label("", 13, TEXT_DIM)
	bag_head.add_child(_bag_count)
	bag_view.add_child(bag_head)
	_weight_bar = ProgressBar.new()
	_weight_bar.show_percentage = false
	_weight_bar.custom_minimum_size = Vector2(0, 7)
	_weight_bar.max_value = 1.5
	_weight_bar.step = 0.001
	_weight_bar.add_theme_stylebox_override("background", _flat_style(Color(0.03, 0.03, 0.03)))
	_weight_bar.add_theme_stylebox_override("fill", _flat_style(GOOD))
	_weight_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_weight_bar.mouse_entered.connect(func(): _show_tooltip(_weight_tooltip()))
	_weight_bar.mouse_exited.connect(_hide_tooltip)
	bag_view.add_child(_weight_bar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bag_grid = _grid(func(cell, button): _on_bag_clicked(cell, button), BAG_SLOT)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(_bag_grid)
	scroll.add_child(center)
	bag_view.add_child(scroll)
	# Fiche de l'objet sélectionné
	_item_detail = PanelContainer.new()
	var detail_style := _flat_style(Color(0.09, 0.078, 0.066, 0.97), 10.0)
	detail_style.border_color = OrnateFrame.BRONZE_DARK
	detail_style.set_border_width_all(1)
	detail_style.set_corner_radius_all(5)
	_item_detail.add_theme_stylebox_override("panel", detail_style)
	_item_detail.custom_minimum_size.y = 128
	bag_view.add_child(_item_detail)
	_inv_hint = _label("Clic : détails · double-clic : équiper ou utiliser · clic droit : action rapide", 11, TEXT_DIM)
	bag_view.add_child(_inv_hint)

	# Armes de classe : les six armes du héros
	var weapons_scroll := ScrollContainer.new()
	weapons_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	weapons_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_weapons_list = VBoxContainer.new()
	_weapons_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapons_list.add_theme_constant_override("separation", 8)
	weapons_scroll.add_child(_weapons_list)
	weapons_scroll.visible = false
	_weapons_view = weapons_scroll
	side.add_child(weapons_scroll)

	# Collection : skins et titres
	var coll_scroll := ScrollContainer.new()
	coll_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coll_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_collection_list = VBoxContainer.new()
	_collection_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_collection_list.add_theme_constant_override("separation", 6)
	coll_scroll.add_child(_collection_list)
	coll_scroll.visible = false
	_collection_view = coll_scroll
	side.add_child(coll_scroll)
	_build_inventory_gem_tabs(side)
	_set_inv_compact(false)
	_set_inv_tab("bag")


## Mode compact (banque, coffre d'île) : seule la colonne du sac reste, collée au bord droit.
func _set_inv_compact(compact: bool) -> void:
	_inv_compact = compact
	if _inv_left:
		_inv_left.visible = not compact
	_inventory_window.offset_left = -(INV_WIDTH if compact else INV_FULL) - 12
	_inventory_window.offset_bottom = -262 if compact else -164


func _set_inv_tab(tab: String) -> void:
	_inv_tab = tab
	_bag_view.visible = tab == "bag"
	_weapons_view.visible = tab == "weapons"
	_collection_view.visible = tab == "skins" or tab == "titles"
	if _gem_view:
		_gem_view.visible = tab == "gems"
		_dust_view.visible = tab == "dust"
	for id in _inv_tab_buttons:
		_style_tab(_inv_tab_buttons[id], id == tab)
	if tab == "skins" or tab == "titles":
		_refresh_collection()
	elif tab == "gems":
		_refresh_gem_tab()
	elif tab == "dust":
		_refresh_dust_tab()
	elif tab == "weapons":
		_refresh_weapons_tab()


## Onglet : doré quand il est actif, sobre sinon.
func _style_tab(b: Button, active: bool) -> void:
	b.modulate = Color.WHITE if active else Color(0.62, 0.6, 0.58)
	b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.65) if active else TEXT_DIM)


func _refresh_weight() -> void:
	if _weight_label == null or player == null:
		return
	var w := player.carried_weight()
	var cap := player.carry_capacity()
	var r := w / maxf(1.0, cap)
	var color := GOOD if r <= 0.8 else (Color(0.95, 0.75, 0.3) if r <= 1.0 else Color(0.95, 0.35, 0.3))
	_weight_label.text = "Poids  %s / %s kg%s" % [_kg(w), _kg(cap), "  · surchargé !" if r > 1.0 else ""]
	_weight_label.add_theme_color_override("font_color", color if r > 0.8 else TEXT)
	_weight_bar.value = minf(r, 1.5)
	(_weight_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = color


func _kg(value: float) -> String:
	return ("%.1f" % value).replace(".", ",").trim_suffix(",0")


func _weight_tooltip() -> String:
	var g := TEXT_DIM.to_html(false)
	var lines := "[font_size=18][color=#%s]Charge[/color][/font_size]\n" % GOLD.to_html(false)
	lines += "[color=#%s]Héros (niveau %d)[/color]  %s kg\n" % [g, player.level, _kg(Content.BASE_CARRY + Content.CARRY_PER_LEVEL * (player.level - 1))]
	if player.mount_id != "":
		lines += "[color=#%s]%s[/color]  +%d kg\n" % [g, Content.mount_name(player.mount_id), int(Content.MOUNTS[player.mount_id]["carry"])]
	else:
		lines += "[color=#%s]Aucune monture équipée[/color]\n" % g
	lines += "Au-delà de 100 %, tu ralentis (vitesse ×%.2f)." % player.load_speed_factor()
	return lines


func _on_collection_changed() -> void:
	var t := player.title_text()
	var shown := "« %s »" % t if t != "" else ""
	if _portrait_title:
		_portrait_title.text = shown
	if _inv_title:
		_inv_title.text = shown
	if _preview and _preview.hero and GameData.selected_skin != str(_preview.get_meta("skin", "")):
		_preview.setup(GameData.selected_hero)
		_preview.set_meta("skin", GameData.selected_skin)
		_preview.show_weapon(player.equipment["weapon"] != "", player.equipment["offhand"] != "" or (GameData.selected_hero == "assassin" and player.equipment["weapon"] != ""))
	if _collection_view and _collection_view.visible:
		_refresh_collection()


func _refresh_collection() -> void:
	_clear(_collection_list)
	if _inv_tab == "skins":
		_collection_list.add_child(_collection_row("", "Tenue de base", "La tenue de ta classe.", "", {}, true,
			player.active_skin == "", func(): player.wear_skin("")))
		for id in Content.SKINS:
			var info: Dictionary = Content.SKINS[id]
			var skin_id: String = id
			_collection_list.add_child(_collection_row("skin_" + id, info["name"], info["desc"], info["source"],
				player.skins.get(id, {}), player.skins.has(id), player.active_skin == id, func(): player.wear_skin(skin_id)))
	else:
		for id in Content.TITLES:
			var info: Dictionary = Content.TITLES[id]
			var title_id: String = id
			_collection_list.add_child(_collection_row("", "« %s »" % info["name"], info["desc"], info["source"],
				player.titles.get(id, {}), player.titles.has(id), player.active_title == id, func(): player.set_title(title_id)))


func _collection_row(icon: String, title: String, desc: String, source: String, date: Dictionary, owned: bool,
		active: bool, on_use: Callable) -> Control:
	var row := PanelContainer.new()
	var style := _flat_style(Color(0.12, 0.1, 0.09, 0.95) if owned else Color(0.07, 0.065, 0.06, 0.9), 7.0)
	style.border_color = GOLD if active else (GOLD_DARK if owned else Color(0.2, 0.18, 0.16))
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	row.add_theme_stylebox_override("panel", style)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	if icon != "":
		var tex := TextureRect.new()
		tex.texture = load("res://assets/icons/items/%s.png" % icon) as Texture2D
		tex.custom_minimum_size = Vector2(52, 52)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if not owned:
			tex.modulate = Color(0.25, 0.25, 0.28)
		h.add_child(tex)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	text.add_child(_label(title, 15, GOLD if owned else TEXT_DIM))
	var d := _label(desc, 11, TEXT_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 180
	text.add_child(d)
	if owned and not date.is_empty():
		text.add_child(_label("Obtenu le " + Content.date_text(date), 11, Color(0.6, 0.85, 1.0)))
	elif not owned:
		text.add_child(_label("🔒 " + source, 11, Color(0.75, 0.6, 0.5)))
	h.add_child(text)
	if owned:
		var b := _button("Actif" if active else "Choisir", func():
			on_use.call()
			Sfx.play("click"), Vector2(76, 32), not active)
		b.disabled = active
		h.add_child(b)
	row.add_child(h)
	return row


func _grid(on_click: Callable, cell_size := SLOT_SIZE) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = BAG_COLUMNS
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	for i in BAG_SLOTS:
		var cell := _make_slot(Vector2(cell_size, cell_size))
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				on_click.call(cell, event.button_index))
		_attach_item_tooltip(cell)
		grid.add_child(cell)
	return grid


func _build_craft() -> void:
	_craft_window = _window("Ateliers", Vector2(720, 96), true)
	var body: VBoxContainer = _craft_window.get_node("Body")
	_craft_title = (_craft_window.get_node("Body/Header/Title") as Label)
	_craft_tabs = HBoxContainer.new()
	_craft_tabs.add_theme_constant_override("separation", 6)
	for kind in GameData.STATION_ORDER:
		var station: Dictionary = GameData.STATIONS[kind]
		var tab := _button(station["name"], func():
			_station = kind
			_select_quest_recipe()
			_refresh_craft(), Vector2(0, 34))
		tab.set_meta("station", kind)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 13)
		_craft_tabs.add_child(tab)
	body.add_child(_craft_tabs)
	_craft_hint = _label("", 14, GOOD)
	body.add_child(_craft_hint)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(290, 470)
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


func _build_bank() -> void:
	_bank_window = _window("Coffre de la banque · Aldric", Vector2(BAG_COLUMNS * (SLOT_SIZE + 6) + 36, 96), true)
	var body: VBoxContainer = _bank_window.get_node("Body")
	body.add_child(_label("Clique sur un objet de ton sac pour le ranger ici, et sur un objet du coffre pour le reprendre.\nClic droit : un seul objet. Chaque coffre garde 40 objets et 1 000 kg, même quand tu meurs.", 13, TEXT_DIM))
	_bank_tabs = HBoxContainer.new()
	_bank_tabs.add_theme_constant_override("separation", 5)
	body.add_child(_bank_tabs)
	_bank_weight = _label("", 14, TEXT)
	body.add_child(_bank_weight)
	_bank_bar = ProgressBar.new()
	_bank_bar.show_percentage = false
	_bank_bar.custom_minimum_size = Vector2(0, 8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.85, 0.7, 0.35)
	fill.set_corner_radius_all(3)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.1, 0.08)
	bg.set_corner_radius_all(3)
	_bank_bar.add_theme_stylebox_override("fill", fill)
	_bank_bar.add_theme_stylebox_override("background", bg)
	body.add_child(_bank_bar)
	_bank_grid = _grid(func(cell, button): _on_bank_clicked(cell, button))
	var center := CenterContainer.new()
	center.add_child(_bank_grid)
	body.add_child(center)
	_bank_buy = _button("", func():
		if player.buy_bank_chest():
			_bank_page = player.bank_chests - 1
		_refresh_bank(), Vector2(0, 36), true)
	body.add_child(_bank_buy)


func _build_quest_log() -> void:
	_build_destiny()
	_quest_window = _window("Journal de quêtes", Vector2(460, 96), true)
	var body: VBoxContainer = _quest_window.get_node("Body")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_quest_log = VBoxContainer.new()
	_quest_log.add_theme_constant_override("separation", 5)
	scroll.add_child(_quest_log)
	body.add_child(scroll)


## Fenêtre ancrée en haut à gauche ou à droite. size.x : largeur, size.y : marge du haut.
## Table de destinée : fenêtre centrée avec l'arbre des métiers et des compétences.
func _build_destiny() -> void:
	_destiny_window = _window("Panneau du destin", Vector2(0, 60), true)
	_destiny_window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_destiny_window.offset_left = -620
	_destiny_window.offset_right = 620
	_destiny_window.offset_top = 24
	var body: VBoxContainer = _destiny_window.get_node("Body")
	_destiny = DestinyBoard.new()
	_destiny.player = player
	_destiny.hovered.connect(func(text: String):
		if text == "":
			_hide_tooltip()
		else:
			_show_tooltip(text))
	_destiny.mouse_exited.connect(_hide_tooltip)
	body.add_child(_destiny)
	player.profession_changed.connect(func(_id: String):
		if _destiny_window.visible:
			_destiny.refresh())
	player.skills_changed.connect(func():
		if _destiny_window.visible:
			_destiny.refresh())
	var night := _frame_style(14.0)
	night.bg_color = Color(0.035, 0.04, 0.07, 0.97)
	_destiny_window.add_theme_stylebox_override("panel", night)


func _window(title: String, size: Vector2, left: bool) -> PanelContainer:
	var window := PanelContainer.new()
	window.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if left else Control.PRESET_TOP_RIGHT)
	if left:
		window.offset_left = 24
		window.offset_right = 24 + size.x
	else:
		window.offset_left = -290 - size.x
		window.offset_right = -290
		window.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	window.offset_top = size.y
	window.offset_bottom = size.y
	window.add_theme_stylebox_override("panel", _frame_style(14.0))
	window.visible = false
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	header.name = "Header"
	var title_l := _outlined(_label(title, 21, Color(0.98, 0.86, 0.6)))
	title_l.name = "Title"
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_l)
	header.add_child(_close_button(func():
		window.visible = false
		_hide_tooltip()))
	body.add_child(header)
	body.add_child(_separator())
	window.add_child(body)
	# Habillage : bandeau de titre, double filet et équerres dorées aux coins
	_add_chrome(window, 14.0)
	root.add_child(window)
	return window


func _add_chrome(window: PanelContainer, padding: float) -> void:
	var chrome := Control.new()
	chrome.name = "Chrome"
	chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chrome.draw.connect(_draw_chrome.bind(chrome, padding))
	window.add_child(chrome)


func _draw_chrome(c: Control, p: float) -> void:
	var outer := Rect2(Vector2(-p, -p), c.size + Vector2(p, p) * 2.0)
	# Bandeau du titre : dégradé doré qui s'efface vers le bas
	for i in 12:
		c.draw_rect(Rect2(outer.position + Vector2(2, 2 + i * 4), Vector2(outer.size.x - 4, 4)), Color(0.85, 0.62, 0.3, 0.075 * (1.0 - i / 12.0)))
	# Filet intérieur
	c.draw_rect(outer.grow(-5), Color(GOLD, 0.14), false, 1.0)
	# Équerres et losanges aux quatre coins
	var arm := 22.0
	for corner in [outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]:
		var sx := 1.0 if corner.x <= outer.position.x + 1 else -1.0
		var sy := 1.0 if corner.y <= outer.position.y + 1 else -1.0
		var k: Vector2 = corner + Vector2(sx, sy) * 1.0
		c.draw_line(k, k + Vector2(arm * sx, 0), GOLD, 2.0)
		c.draw_line(k, k + Vector2(0, arm * sy), GOLD, 2.0)
		c.draw_line(k + Vector2(4 * sx, 4 * sy), k + Vector2(arm * 0.6 * sx, 4 * sy), Color(GOLD, 0.5), 1.0)
		c.draw_line(k + Vector2(4 * sx, 4 * sy), k + Vector2(4 * sx, arm * 0.6 * sy), Color(GOLD, 0.5), 1.0)
		var d: Vector2 = k + Vector2(sx, sy) * 2.0
		c.draw_colored_polygon(PackedVector2Array([d + Vector2(0, -3), d + Vector2(3, 0), d + Vector2(0, 3), d + Vector2(-3, 0)]), Color(1.0, 0.9, 0.62))


func _close_button(callback: Callable) -> Button:
	var button := _button("✕", callback, Vector2(30, 30))
	var base := _flat_style(Color(0.12, 0.09, 0.08), 2.0)
	base.border_color = Color(0.45, 0.3, 0.2)
	base.set_border_width_all(1)
	base.set_corner_radius_all(15)
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.55, 0.16, 0.12)
	hover.border_color = Color(1.0, 0.6, 0.45)
	button.add_theme_stylebox_override("normal", base)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	return button


## Case d'objet : fond sombre, icône, quantité en bas à droite, badge du tier.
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
	var tier := _outlined(_label("", 10, Color.WHITE))
	tier.name = "Tier"
	tier.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tier.offset_left = -24
	tier.offset_right = -3
	tier.offset_top = 1
	tier.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.add_child(tier)
	var count := _outlined(_label("", 14, Color.WHITE))
	count.name = "Count"
	count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	count.offset_left = -40
	count.offset_top = -21
	count.offset_right = -4
	count.offset_bottom = -2
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.add_child(count)
	return slot


func _fill_slot(slot: Control, id: String, count: int, placeholder := "") -> void:
	slot.set_meta("item", id)
	(slot.get_node("Icon") as TextureRect).texture = GameData.item_icon(id) if id != "" else null
	(slot.get_node("Count") as Label).text = str(count) if count > 1 else ""
	(slot.get_node("Placeholder") as Label).text = placeholder if id == "" else ""
	var tier_label := slot.get_node("Tier") as Label
	var border := Color(0.3, 0.25, 0.18)
	tier_label.text = ""
	if id != "":
		var tier := GameData.item_tier(id)
		border = GameData.TIER_COLORS.get(tier, border).darkened(0.15)
		tier_label.text = "T%d" % tier
		tier_label.add_theme_color_override("font_color", GameData.TIER_COLORS.get(tier, Color.WHITE))
	slot.add_theme_stylebox_override("panel", _slot_style(border, id != ""))


## Case : fond sombre légèrement bombé, filet fin, et liseré épais en bas à la couleur du tier.
func _slot_style(border: Color, filled := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.085, 0.075, 0.068, 0.96) if filled else SLOT_BG
	style.border_color = border
	style.set_border_width_all(1)
	style.border_width_bottom = 3 if filled else 1
	style.set_corner_radius_all(3)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 2
	style.shadow_offset = Vector2(0, 1)
	return style


func _frame_style(padding: float) -> StyleBoxFlat:
	var style := _flat_style(PANEL_BG, padding)
	style.border_color = Color(0.36, 0.27, 0.15)
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 5)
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


func _outlined(label: Label) -> Label:
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	return label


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
	var base := _flat_style(Color(0.46, 0.31, 0.12) if primary else Color(0.15, 0.125, 0.1), 6.0)
	base.content_margin_left = 10
	base.content_margin_right = 10
	base.border_color = GOLD if primary else Color(0.42, 0.32, 0.18)
	base.set_border_width_all(1)
	base.border_width_bottom = 2
	base.set_corner_radius_all(3)
	base.shadow_color = Color(0, 0, 0, 0.35)
	base.shadow_size = 2
	base.shadow_offset = Vector2(0, 1)
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = base.bg_color.lightened(0.12)
	hover.border_color = Color(1.0, 0.86, 0.55)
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


# --- Île personnelle : la passeuse (ville) et l'intendante (île) -----------------------

func _on_island_npc(npc: Node) -> void:
	var speaker := "%s · %s" % [npc.display_name, npc.title]
	var main := get_tree().current_scene
	if npc.role == "island":
		if player.has_island():
			var lvl: Dictionary = Content.ISLAND_LEVELS[player.island_level - 1]
			_story_popup("Traversée vers ton île", speaker,
				"Ton île est à toi pour toujours. Je t'y emmène ? (%s, niveau %d, %d parcelles)" % [lvl["name"], player.island_level, player.island_plot_count()],
				"", [["Embarquer", func(): main.travel("island")], ["Plus tard", Callable()]])
		else:
			var text := "Ton île t'attend au large. Il suffit d'avoir été VIP une seule fois : ensuite elle est à toi pour toujours. Le VIP dure %d jours et coûte %s pièces d'or : tu en as %s." % [
				Content.PREMIUM_DAYS, _thousands(Content.PREMIUM_GOLD), _thousands(player.gold)]
			text += " La boutique (touche B) vend aussi le VIP."
			var buttons := [["Plus tard", Callable()]]
			if player.gold >= Content.PREMIUM_GOLD:
				buttons.push_front(["VIP 7 jours (%s or)" % _thousands(Content.PREMIUM_GOLD), func():
					if player.buy_premium():
						_on_island_npc(npc)])
			_story_popup("Île personnelle · VIP", speaker, text, "", buttons)
		return
	# Hedda, l'intendante de l'île
	var level := player.island_level
	var now: Dictionary = Content.ISLAND_LEVELS[level - 1]
	var text := "Ton île est au niveau %d sur %d : %s." % [level, Content.ISLAND_LEVELS.size(), now["name"]]
	var buttons := []
	if level < Content.ISLAND_LEVELS.size():
		var next: Dictionary = Content.ISLAND_LEVELS[level]
		text += " Niveau suivant, %s : %s Il coûte %s argent (tu en as %s)." % [next["name"], next["adds"], _thousands(int(next["cost"])), _thousands(player.silver)]
		buttons.append(["Construire la passerelle (%s argent)" % _thousands(int(next["cost"])), func():
			if player.upgrade_island():
				main.rebuild_island()
				_on_island_npc(npc)])
	else:
		text += " Elle est complète : bravo !"
	if level >= 2:
		buttons.append(["Récolter le potager", func(): player.harvest_garden()])
	buttons.append(["Retour en ville", func(): main.travel("town")])
	buttons.append(["Fermer", Callable()])
	var popup := _story_popup("Ton île", speaker, text, "", buttons)
	popup.offset_left = -400
	popup.offset_right = 400


func _days_text(days: float) -> String:
	if days >= 1.0:
		return "%d jour%s" % [int(days), "s" if int(days) > 1 else ""]
	return "%d heures" % maxi(1, int(days * 24.0))


# --- Panneau admin (tests) ---------------------------------------------------------------

var _bank_page := 0
var _bank_tabs: HBoxContainer
var _bank_weight: Label
var _bank_bar: ProgressBar
var _bank_buy: Button
var _admin_window: PanelContainer
var _admin_status: Label
var _admin_zones: OptionButton
var _admin_zone_ids: Array = []


func _build_admin() -> void:
	_admin_window = _window("Panneau admin · test", Vector2(560, 80), true)
	_admin_window.z_index = 60
	_extra_windows.append(_admin_window)
	var body: VBoxContainer = _admin_window.get_node("Body")
	body.add_child(_label("Outils de test (F9). Ils n'existeront pas pour les joueurs.", 13, TEXT_DIM))
	_admin_status = _label("", 14, TEXT)
	_admin_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_admin_status.custom_minimum_size.x = 520
	body.add_child(_admin_status)
	var sections := [
		["Monnaies", [["+1 000 or", "gold"], ["+10 000 argent", "silver"], ["+250 000 argent", "silver_big"]]],
		["VIP et île", [["VIP 7 jours", "premium"], ["Retirer le VIP", "premium_off"], ["VIP +1 niveau", "vip_up"], ["VIP niveau 0", "vip_reset"], ["Île +1 niveau", "island_up"], ["Aller sur l'île", "island_go"]]],
		["Personnage", [["+5 niveaux", "level5"], ["Niveau max", "level_max"], ["Soins complets", "heal"], ["Invincible", "god"]]],
		["Objets", [["Équipement T6", "gear6"], ["Outils T6", "tools6"], ["Ressources T6 ×50", "res6"], ["Montures, skins, titres", "unlock"]]],
		["Tour de l'Ombre", [["Poussières ×200", "dust"], ["4 gemmes", "gems"], ["Ouvrir les 4 étages", "tower_open"], ["Aller au hall", "tower_go"]]],
	]
	for section in sections:
		body.add_child(_label(section[0], 15, GOLD))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		for entry in section[1]:
			row.add_child(_button(entry[0], _admin_action.bind(entry[1]), Vector2(124, 34)))
		body.add_child(row)
	body.add_child(_label("Téléportation", 15, GOLD))
	var tp := HBoxContainer.new()
	tp.add_theme_constant_override("separation", 8)
	_admin_zones = OptionButton.new()
	_admin_zones.custom_minimum_size = Vector2(380, 34)
	_admin_zone_ids = ["town", "island"]
	_admin_zones.add_item("Ville de Vaelmyr")
	_admin_zones.add_item("Ton île (VIP)")
	var ids: Array = WorldMap.zones.keys()
	ids.sort_custom(func(a, b):
		var za: Dictionary = WorldMap.zones[a]
		var zb: Dictionary = WorldMap.zones[b]
		return [za["tier"], za["name"]] < [zb["tier"], zb["name"]])
	for id in ids:
		var info: Dictionary = WorldMap.zones[id]
		_admin_zones.add_item("%s · %s" % [WorldMap.tier_text(info), info["name"]])
		_admin_zone_ids.append(id)
	tp.add_child(_admin_zones)
	tp.add_child(_button("Y aller", func():
		var target: String = _admin_zone_ids[_admin_zones.selected]
		var main := get_tree().current_scene
		main._travel_cooldown = 0.0
		main.travel(target)
		_refresh_admin(), Vector2(124, 34), true))
	body.add_child(tp)


func _admin_action(action: String) -> void:
	var main := get_tree().current_scene
	match action:
		"gold":
			player.add_gold(1000)
		"silver":
			player.add_silver(10000)
		"silver_big":
			player.add_silver(250000)
		"premium":
			player.grant_premium(Content.PREMIUM_DAYS)
		"vip_up":
			var nxt := player.vip_next_points()
			if nxt > 0:
				player.add_vip_points(nxt - player.vip_points)
		"vip_reset":
			player.vip_points = 0
			player.premium_changed.emit()
		"premium_off":
			player.premium_until = 0
			player.premium_changed.emit()
		"island_up":
			player.island_level = clampi(player.island_level + 1, 1, Content.ISLAND_LEVELS.size())
			player.premium_changed.emit()
			main.rebuild_island()
		"dust":
			for el in Content.GEM_ORDER:
				player.inventory.add(Content.GEMS[el]["dust"], 200)
		"gems":
			for el in Content.GEM_ORDER:
				player.add_gem(el)
		"tower_open":
			for id in Content.TOWER_ORDER:
				if not player.tower_cleared.has(id):
					player.tower_cleared.append(id)
		"tower_go":
			_admin_window.visible = false
			if main.dungeon != null and not main.is_tower(main.dungeon.dungeon_id):
				main.leave_dungeon()
			main.enter_dungeon(Content.TOWER_HALL)
		"island_go":
			if not player.has_island():
				player.grant_premium(Content.PREMIUM_DAYS)
			main._travel_cooldown = 0.0
			main.travel("island")
		"level5", "level_max":
			var goal := GameData.MAX_LEVEL if action == "level_max" else mini(GameData.MAX_LEVEL, player.level + 5)
			var guard := 0
			while player.level < goal and guard < 500:
				player.gain_xp(2000)
				guard += 1
		"heal":
			player.health.heal(INF)
			player.mana = player.max_mana
		"god":
			player.god_mode = not player.god_mode
			player.message.emit("Invincible : %s" % ("oui" if player.god_mode else "non"))
		"gear6":
			for base in GameData.GEAR:
				var id: String = "%s_6" % base
				if player.inventory.count(id) == 0:
					player.inventory.add(id)
				player.equip(id)
		"tools6":
			for tool_name in GameData.TOOLS:
				player.inventory.add("%s_6" % tool_name)
		"res6":
			for family in ["wood", "stone", "fiber", "hide", "fish"]:
				player.inventory.add(GameData.tier_id(family, 6), 50)
			for family in ["plank", "block", "cloth", "leather"]:
				player.inventory.add(GameData.tier_id(family, 6), 20)
		"unlock":
			for id in Content.MOUNTS:
				player.give_mount(id)
			for id in Content.SKINS:
				player.give_skin(id)
			for id in Content.TITLES:
				player.give_title(id, {}, false)
	_refresh_admin()


func _refresh_admin() -> void:
	if _admin_status == null or player == null:
		return
	var premium := ("niveau %d, " % player.vip_level()) + ("inactif" if not player.is_premium() else "actif (%s)" % _days_text(player.premium_days_left()))
	_admin_status.text = "Or %s · Argent %s · VIP %s · Île niveau %d · Niveau %d · Invincible %s · Zone : %s" % [
		_thousands(player.gold), _thousands(player.silver), premium, player.island_level, player.level,
		"oui" if player.god_mode else "non", WorldMap.zone(WorldMap.active).get("name", "?")]


# --- Boutique : pièces d'or et premium ------------------------------------------------

var _shop_window: PanelContainer
# Hôtel des ventes
const AUCTION_TABS := [["buy", "Acheter"], ["sell", "Vendre"], ["mine", "Mes annonces"], ["history", "Historique"]]
var _auction_window: PanelContainer
var _auction_tab := "buy"
var _auction_tab_buttons := {}
var _auction_status: HBoxContainer
var _auction_filters: HBoxContainer
var _auction_list: VBoxContainer
var _auction_query := ""
var _auction_cat := "all"
var _auction_tier := 0
var _auction_sort := "price_up"
var _auction_sel := ""
var _auction_amount := 1
var _auction_price := 1
var _auction_hours := 8
var _auction_preview: Label
var _auction_timer := 5.0
var _shop_status: HBoxContainer
var _shop_offers: VBoxContainer
var _shop_tab := "featured"
var _shop_tab_buttons := {}
const SHOP_TABS := [["featured", "À la une"], ["skins", "Skins"], ["packs", "Packs"], ["premium", "VIP"], ["gold", "Pièces d'or"]]


func _build_auction() -> void:
	_auction_window = _center_window("Hôtel des ventes d'Octave", Vector2(1060, 640))
	_auction_window.z_index = 55
	_extra_windows.append(_auction_window)
	var body: VBoxContainer = _auction_window.get_node("Body")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	for entry in AUCTION_TABS:
		var id: String = entry[0]
		var b := _button(entry[1], func():
			_auction_tab = id
			_refresh_auction(), Vector2(130, 34))
		_auction_tab_buttons[id] = b
		top.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_auction_status = HBoxContainer.new()
	_auction_status.add_theme_constant_override("separation", 8)
	top.add_child(_auction_status)
	body.add_child(top)
	# Barre de recherche (onglet Acheter)
	_auction_filters = HBoxContainer.new()
	_auction_filters.add_theme_constant_override("separation", 8)
	var search := LineEdit.new()
	search.placeholder_text = "Rechercher un objet…"
	search.custom_minimum_size = Vector2(260, 32)
	search.clear_button_enabled = true
	search.text_changed.connect(func(t: String):
		_auction_query = t
		_refresh_auction_list())
	_auction_filters.add_child(search)
	var cat := OptionButton.new()
	for c in Auction.CATEGORIES:
		cat.add_item(c[1])
	cat.item_selected.connect(func(i: int):
		_auction_cat = Auction.CATEGORIES[i][0]
		_refresh_auction_list())
	_auction_filters.add_child(cat)
	var tier := OptionButton.new()
	tier.add_item("Tous les tiers")
	for t in range(1, GameData.MAX_TIER + 1):
		tier.add_item("Tier %d" % t)
	tier.item_selected.connect(func(i: int):
		_auction_tier = i
		_refresh_auction_list())
	_auction_filters.add_child(tier)
	var sort := OptionButton.new()
	for c in Auction.SORTS:
		sort.add_item(c[1])
	sort.item_selected.connect(func(i: int):
		_auction_sort = Auction.SORTS[i][0]
		_refresh_auction_list())
	_auction_filters.add_child(sort)
	body.add_child(_auction_filters)
	body.add_child(_separator())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 470
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_auction_list = VBoxContainer.new()
	_auction_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auction_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_auction_list)
	body.add_child(scroll)
	var note := _label("Vaelmyr se joue en solo : les vendeurs et les acheteurs de l'hôtel sont des marchands du royaume. Nouvelles annonces chaque heure.", 11, TEXT_DIM)
	body.add_child(note)


func open_auction() -> void:
	_auction_window.visible = true
	Auction.tick(player)
	_refresh_auction()
	Sfx.play("open")


func _refresh_auction() -> void:
	if _auction_list == null or player == null:
		return
	for id in _auction_tab_buttons:
		(_auction_tab_buttons[id] as Button).modulate = Color.WHITE if id == _auction_tab else Color(0.62, 0.62, 0.62)
	var mine: Array = Auction.state_of(player)["mine"]
	(_auction_tab_buttons["mine"] as Button).text = "Mes annonces (%d)" % mine.size()
	_clear(_auction_status)
	_auction_status.add_child(_pill("◉ %s argent" % _thousands(player.silver), Color(0.85, 0.9, 1.0)))
	var earnings := int(Auction.state_of(player)["earnings"])
	if earnings > 0:
		_auction_status.add_child(_button("Récupérer %s" % _thousands(earnings), func():
			var got := Auction.collect(player)
			if got > 0:
				Sfx.play("coin")
				_show_banner("Ventes encaissées", "+%s pièces d'argent" % _thousands(got), GOLD), Vector2(0, 32), true))
	_auction_filters.visible = _auction_tab == "buy"
	_refresh_auction_list()


func _refresh_auction_list() -> void:
	_clear(_auction_list)
	match _auction_tab:
		"buy":
			_auction_buy_tab()
		"sell":
			_auction_sell_tab()
		"mine":
			_auction_mine_tab()
		"history":
			_auction_history_tab()


## Une ligne d'annonce : icône, nom coloré au tier, quantité, prix, puis ce qu'on veut à droite.
func _auction_row(id: String, amount: int, lines: Array, right: Array, highlight := false) -> PanelContainer:
	var row := PanelContainer.new()
	var tier := GameData.item_tier(id)
	var tc: Color = GameData.TIER_COLORS.get(tier, TEXT)
	var st := _flat_style(Color(0.11, 0.095, 0.08, 0.96) if not highlight else Color(0.16, 0.13, 0.08, 0.98), 7.0)
	st.border_color = Color(tc, 0.55) if highlight else Color(0.26, 0.22, 0.17)
	st.set_border_width_all(1)
	st.border_width_left = 4
	st.set_corner_radius_all(4)
	row.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(46, 46)
	slot.add_theme_stylebox_override("panel", _slot_style(tc, true))
	var icon := TextureRect.new()
	icon.texture = GameData.item_icon(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4
	icon.offset_top = 4
	icon.offset_right = -4
	icon.offset_bottom = -4
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	if amount > 1:
		var n := _outlined(_label(str(amount), 12, Color.WHITE))
		n.position = Vector2(24, 28)
		slot.add_child(n)
	slot.mouse_entered.connect(func(): _show_tooltip(_item_tooltip(id)))
	slot.mouse_exited.connect(_hide_tooltip)
	h.add_child(slot)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.add_child(_label("%s%s" % [GameData.item_name(id), "  ×%d" % amount if amount > 1 else ""], 16, tc))
	for l in lines:
		col.add_child(_label(l, 12, TEXT_DIM))
	h.add_child(col)
	for r in right:
		h.add_child(r)
	row.add_child(h)
	return row


func _auction_price_box(unit: int, amount: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 150
	box.add_theme_constant_override("separation", 0)
	var total := _label("%s ◉" % _thousands(unit * amount), 17, Color(0.85, 0.9, 1.0))
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(total)
	if amount > 1:
		var each := _label("%s l'unité" % _thousands(unit), 11, TEXT_DIM)
		each.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(each)
	return box


static func _time_left(seconds: int) -> String:
	if seconds >= 3600:
		return "%d h %02d" % [seconds / 3600, (seconds % 3600) / 60]
	return "%d min" % maxi(1, seconds / 60)


func _auction_buy_tab() -> void:
	var listings := Auction.filter(Auction.market(player), _auction_query, _auction_cat, _auction_tier, _auction_sort)
	var t := Auction.now()
	var head := HBoxContainer.new()
	head.add_child(_label("%d annonces" % listings.size(), 13, TEXT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_label("Nouvelles annonces dans %s" % _time_left(3600 - t % 3600), 12, TEXT_DIM))
	_auction_list.add_child(head)
	if listings.is_empty():
		_auction_list.add_child(_label("Aucune annonce ne correspond. Essaie une autre catégorie ou un autre tier.", 13, TEXT_DIM))
		return
	for l in listings:
		var id: String = l["id"]
		var amount := int(l["amount"])
		var unit := int(l["price"])
		var market := Auction.market_price(id)
		var diff := float(unit) / float(market) - 1.0
		var deal := "bonne affaire" if diff < -0.08 else ("cher" if diff > 0.18 else "prix du marché")
		var info := "Tier %d · %s · vendu par %s · %s" % [GameData.item_tier(id), GameData.ITEMS[id].get("type", ""), l["seller"],
			_time_left(maxi(60, int(l["ends"]) - t))]
		var tag := _label(deal, 11, GOOD if diff < -0.08 else (BAD if diff > 0.18 else TEXT_DIM))
		tag.custom_minimum_size.x = 100
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var copy: Dictionary = l
		var buy := _button("Acheter", func():
			if Auction.buy(player, copy):
				Sfx.play("coin")
				_refresh_auction(), Vector2(100, 36), true)
		buy.disabled = player.silver < unit * amount
		_auction_list.add_child(_auction_row(id, amount, [info], [tag, _auction_price_box(unit, amount), buy]))


func _auction_sell_tab() -> void:
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 14)
	# Le sac : ce qui peut se vendre
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 470
	left.add_child(_section_title("Ton sac"))
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	var ids: Array = []
	for id in player.inventory.items:
		if Auction.tradeable(id) and int(player.inventory.items[id]) > 0:
			ids.append(id)
	ids.sort_custom(func(a, b): return GameData.item_tier(a) > GameData.item_tier(b) if GameData.item_tier(a) != GameData.item_tier(b) else GameData.item_name(a) < GameData.item_name(b))
	if not ids.has(_auction_sel):
		_auction_sel = ids[0] if not ids.is_empty() else ""
		_auction_reset_form()
	for id in ids:
		var tc: Color = GameData.TIER_COLORS.get(GameData.item_tier(id), TEXT)
		var b := Button.new()
		b.custom_minimum_size = Vector2(52, 52)
		b.icon = GameData.item_icon(id)
		b.expand_icon = true
		b.add_theme_stylebox_override("normal", _slot_style(GOLD if id == _auction_sel else tc, id == _auction_sel))
		b.add_theme_stylebox_override("hover", _slot_style(GOLD, true))
		b.add_theme_stylebox_override("pressed", _slot_style(GOLD, true))
		var n := _outlined(_label(str(player.inventory.count(id)), 11, Color.WHITE))
		n.position = Vector2(30, 34)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(n)
		var copy: String = id
		b.pressed.connect(func():
			_auction_sel = copy
			_auction_reset_form()
			_refresh_auction_list())
		b.mouse_entered.connect(func(): _show_tooltip(_item_tooltip(copy)))
		b.mouse_exited.connect(_hide_tooltip)
		grid.add_child(b)
	left.add_child(grid)
	if ids.is_empty():
		left.add_child(_label("Ton sac ne contient rien à vendre.", 13, TEXT_DIM))
	split.add_child(left)
	# Le formulaire de mise en vente
	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rs := _flat_style(Color(0.1, 0.085, 0.07, 0.97), 14.0)
	rs.border_color = GOLD_DARK
	rs.set_border_width_all(1)
	rs.set_corner_radius_all(6)
	right.add_theme_stylebox_override("panel", rs)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 8)
	right.add_child(form)
	split.add_child(right)
	_auction_list.add_child(split)
	if _auction_sel == "":
		form.add_child(_label("Choisis un objet dans ton sac.", 14, TEXT_DIM))
		return
	var id := _auction_sel
	var market := Auction.market_price(id)
	var lowest := Auction.lowest_price(player, id)
	form.add_child(_auction_row(id, 1, ["Tier %d · %s" % [GameData.item_tier(id), GameData.ITEMS[id].get("type", "")],
		"Prix du marché : %s ◉ l'unité%s" % [_thousands(market), " · plus bas affiché : %s ◉" % _thousands(lowest) if lowest > 0 else ""]], [], true))
	var have := player.inventory.count(id)
	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 8)
	amount_row.add_child(_label("Quantité", 14, TEXT))
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = have
	qty.value = clampi(_auction_amount, 1, have)
	qty.custom_minimum_size.x = 110
	qty.value_changed.connect(func(v: float):
		_auction_amount = int(v)
		_auction_update_preview())
	amount_row.add_child(qty)
	amount_row.add_child(_label("sur %d" % have, 12, TEXT_DIM))
	form.add_child(amount_row)
	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 8)
	price_row.add_child(_label("Prix à l'unité", 14, TEXT))
	var price := SpinBox.new()
	price.min_value = 1
	price.max_value = 9999999
	price.value = _auction_price
	price.custom_minimum_size.x = 130
	price.value_changed.connect(func(v: float):
		_auction_price = int(v)
		_auction_update_preview())
	price_row.add_child(price)
	for preset in [[0.85, "-15 %"], [1.0, "Marché"], [1.2, "+20 %"]]:
		var f: float = preset[0]
		price_row.add_child(_button(preset[1], func():
			price.value = maxi(1, roundi(market * f)), Vector2(78, 30)))
	form.add_child(price_row)
	var dur_row := HBoxContainer.new()
	dur_row.add_theme_constant_override("separation", 6)
	dur_row.add_child(_label("Durée", 14, TEXT))
	for d in Auction.DURATIONS:
		var hours: int = d[0]
		var b := _button(d[1], func():
			_auction_hours = hours
			_refresh_auction_list(), Vector2(70, 30), hours == _auction_hours)
		b.modulate = Color.WHITE if hours == _auction_hours else Color(0.65, 0.65, 0.65)
		dur_row.add_child(b)
	form.add_child(dur_row)
	_auction_preview = _label("", 13, TEXT)
	_auction_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auction_preview.custom_minimum_size.x = 380
	form.add_child(_auction_preview)
	form.add_child(_button("Mettre en vente", func():
		if Auction.post(player, id, _auction_amount, _auction_price, _auction_hours):
			Sfx.play("coin")
			_auction_amount = 1
			_refresh_auction(), Vector2(0, 40), true))
	_auction_update_preview()


func _auction_reset_form() -> void:
	_auction_amount = 1 if _auction_sel == "" else player.inventory.count(_auction_sel)
	_auction_price = 1 if _auction_sel == "" else Auction.market_price(_auction_sel)


func _auction_update_preview() -> void:
	if _auction_preview == null or _auction_sel == "":
		return
	var total := _auction_amount * _auction_price
	var fee := Auction.deposit_fee(_auction_sel, _auction_amount, _auction_price, _auction_hours)
	var tax := roundi(total * Auction.tax_rate(player))
	var ratio := float(_auction_price) / float(Auction.market_price(_auction_sel))
	var chance := "Un acheteur passera très vite." if ratio <= 0.95 else ("Ça devrait se vendre." if ratio <= 1.25 \
		else ("Trop cher : ça risque de ne pas se vendre." if ratio <= 1.7 else "Bien trop cher : personne n'achètera."))
	_auction_preview.text = "Total %s ◉ · dépôt %s ◉ (perdu si tu retires l'annonce) · taxe %d %% : %s ◉\nTu toucheras %s ◉. %s" % [
		_thousands(total), _thousands(fee), roundi(Auction.tax_rate(player) * 100), _thousands(tax), _thousands(total - tax), chance]
	_auction_preview.add_theme_color_override("font_color", GOOD if ratio <= 1.25 else (TEXT if ratio <= 1.7 else BAD))


func _auction_mine_tab() -> void:
	var mine: Array = Auction.state_of(player)["mine"]
	_auction_list.add_child(_label("%d / %d annonces en cours. Les ventes sont encaissées chez Octave (bouton Récupérer en haut)." % [
		mine.size(), Auction.MAX_LISTINGS], 13, TEXT))
	if mine.is_empty():
		_auction_list.add_child(_label("Tu n'as rien en vente. Va dans l'onglet Vendre.", 13, TEXT_DIM))
		return
	var t := Auction.now()
	for l in mine:
		var id: String = l["id"]
		var ratio := float(l["price"]) / float(Auction.market_price(id))
		var status := "En attente d'un acheteur" if ratio <= 1.7 else "Trop cher : personne n'achètera"
		var copy: Dictionary = l
		var cancel := _button("Retirer", func():
			Auction.cancel(player, copy)
			_refresh_auction(), Vector2(96, 36))
		_auction_list.add_child(_auction_row(id, int(l["amount"]), ["%s · expire dans %s" % [status, _time_left(int(l["ends"]) - t)]],
			[_auction_price_box(int(l["price"]), int(l["amount"])), cancel]))


func _auction_history_tab() -> void:
	var history: Array = Auction.state_of(player)["history"]
	if history.is_empty():
		_auction_list.add_child(_label("Aucune opération pour l'instant.", 13, TEXT_DIM))
		return
	var t := Auction.now()
	for h in history:
		var kind: String = h["kind"]
		var what := {"buy": "Acheté", "sell": "Vendu", "expire": "Expiré (rendu)"}.get(kind, kind) as String
		var ago := _time_left(maxi(60, t - int(h["at"])))
		var amount := _label(("-%s ◉" if kind == "buy" else "+%s ◉") % _thousands(int(h["total"])) if kind != "expire" else "—", 16,
			BAD if kind == "buy" else (GOOD if kind == "sell" else TEXT_DIM))
		amount.custom_minimum_size.x = 140
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_auction_list.add_child(_auction_row(h["id"], int(h["amount"]), ["%s · il y a %s" % [what, ago]], [amount]))


func _build_shop() -> void:
	_shop_window = _center_window("Boutique de Vaelmyr", Vector2(1040, 680))
	_shop_window.z_index = 55
	_extra_windows.append(_shop_window)
	var body: VBoxContainer = _shop_window.get_node("Body")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	for entry in SHOP_TABS:
		var id: String = entry[0]
		var b := _button(entry[1], func():
			_shop_tab = id
			_refresh_shop(), Vector2(118, 34))
		_shop_tab_buttons[id] = b
		top.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_shop_status = HBoxContainer.new()
	_shop_status.add_theme_constant_override("separation", 8)
	top.add_child(_shop_status)
	body.add_child(top)
	body.add_child(_separator())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 560
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shop_offers = VBoxContainer.new()
	_shop_offers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_offers.add_theme_constant_override("separation", 10)
	scroll.add_child(_shop_offers)
	body.add_child(scroll)
	player.gold_changed.connect(func(_g):
		if _shop_window.visible:
			_refresh_shop())


func _refresh_shop() -> void:
	if _shop_offers == null or player == null:
		return
	for id in _shop_tab_buttons:
		(_shop_tab_buttons[id] as Button).modulate = Color.WHITE if id == _shop_tab else Color(0.62, 0.62, 0.62)
	_clear(_shop_status)
	_shop_status.add_child(_pill("✦ %s or" % _thousands(player.gold), GOLD))
	_shop_status.add_child(_pill("★ VIP %d : %s" % [player.vip_level(), _days_text(player.premium_days_left()) if player.is_premium() else "inactif"],
		Color(0.75, 0.85, 1.0) if player.is_premium() else TEXT_DIM))
	_clear(_shop_offers)
	match _shop_tab:
		"featured":
			_shop_featured()
		"skins":
			_shop_skins()
		"packs":
			_shop_packs()
		"premium":
			_shop_premium()
		"gold":
			_shop_gold()


## Grande bannière : le dernier pack, avec son skin en grand.
func _shop_featured() -> void:
	var pack: Dictionary = Content.SHOP_PACKS[Content.SHOP_PACKS.size() - 1]
	var color: Color = pack["color"]
	var banner := PanelContainer.new()
	var bs := _flat_style(Color(color.darkened(0.85), 0.98), 16.0)
	bs.border_color = color.darkened(0.2)
	bs.set_border_width_all(1)
	bs.border_width_top = 3
	bs.set_corner_radius_all(6)
	banner.add_theme_stylebox_override("panel", bs)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.add_child(_shop_art(pack["icon"], color, Vector2(260, 260)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	v.add_child(_pill("NOUVEAU", color.lightened(0.3)))
	v.add_child(_outlined(_label(pack["name"], 32, color.lightened(0.4))))
	var d := _wrap_label(pack["desc"], 15, TEXT)
	d.custom_minimum_size.x = 520
	v.add_child(d)
	v.add_child(_pack_contents(pack))
	v.add_child(_price_row(pack))
	h.add_child(v)
	banner.add_child(h)
	_shop_offers.add_child(banner)
	_shop_offers.add_child(_section_title("Également en boutique"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for i in range(1, 4):
		row.add_child(_pack_card(Content.SHOP_PACKS[i], true))
	_shop_offers.add_child(row)


func _shop_skins() -> void:
	_shop_offers.add_child(_wrap_label("Les skins changent l'apparence de ton héros, quelle que soit ta classe : ton arme reste visible. On les porte depuis l'inventaire, onglet Skins.", 13, TEXT_DIM))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id in Content.SKIN_ORDER:
		var info: Dictionary = Content.SKINS[id]
		var skin_id: String = id
		var color: Color = info["color"]
		var card := PanelContainer.new()
		var cs := _flat_style(Color(0.08, 0.07, 0.065, 0.97), 10.0)
		cs.border_color = color.darkened(0.3)
		cs.set_border_width_all(1)
		cs.border_width_bottom = 3
		cs.set_corner_radius_all(6)
		card.add_theme_stylebox_override("panel", cs)
		card.custom_minimum_size = Vector2(236, 0)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.add_child(_shop_art("skin_" + id, color, Vector2(214, 190)))
		v.add_child(_label(info["name"], 17, color.lightened(0.35)))
		var d := _wrap_label(info["desc"], 12, TEXT_DIM)
		d.custom_minimum_size = Vector2(214, 50)
		v.add_child(d)
		if player.skins.has(id):
			var wearing: bool = player.active_skin == id
			var b := _button("Porté" if wearing else "Porter", func():
				player.wear_skin(skin_id)
				_refresh_shop(), Vector2(0, 36), not wearing)
			b.disabled = wearing
			v.add_child(b)
		elif int(info.get("gold", 0)) > 0:
			var price := int(info["gold"])
			var b := _button("✦ %s or" % _thousands(price), func():
				if player.buy_skin(skin_id):
					_show_banner("Nouveau skin", info["name"], color)
				_refresh_shop(), Vector2(0, 36), true)
			b.disabled = player.gold < price
			v.add_child(b)
		else:
			v.add_child(_pill("🔒 " + str(info["source"]), Color(0.8, 0.65, 0.5)))
		card.add_child(v)
		grid.add_child(card)
	_shop_offers.add_child(grid)


func _shop_packs() -> void:
	_shop_offers.add_child(_wrap_label("Chaque pack ne s'achète qu'une fois. Son contenu arrive directement dans ton inventaire.", 13, TEXT_DIM))
	for pack in Content.SHOP_PACKS:
		_shop_offers.add_child(_pack_card(pack, false))


func _shop_premium() -> void:
	var lvl := player.vip_level()
	var shown := maxi(1, lvl)
	var color: Color = Content.VIP_COLORS[shown - 1]
	# En-tête : niveau actuel, points, barre vers le niveau suivant, jours restants
	var head := PanelContainer.new()
	var hs := _flat_style(Color(color.darkened(0.82), 0.96), 12.0)
	hs.border_color = color.darkened(0.2)
	hs.set_border_width_all(2)
	hs.set_corner_radius_all(6)
	head.add_theme_stylebox_override("panel", hs)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 16)
	var crest := _outlined(_label("VIP\n%d" % lvl if lvl > 0 else "VIP\n–", 26, color.lightened(0.2)))
	crest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest.custom_minimum_size = Vector2(80, 0)
	hrow.add_child(crest)
	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_theme_constant_override("separation", 4)
	var state := "Actif encore %s" % _days_text(player.premium_days_left()) if player.is_premium() \
		else ("Inactif : tes avantages reprennent dès que tu rachètes des jours" if lvl > 0 else "Pas encore VIP")
	hcol.add_child(_label(state, 15, GOOD if player.is_premium() else TEXT_DIM))
	var nxt := player.vip_next_points()
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.add_theme_stylebox_override("background", _flat_style(Color(0.03, 0.03, 0.03)))
	bar.add_theme_stylebox_override("fill", _flat_style(color))
	var prev := int(Content.VIP_LEVELS[shown - 1]["points"]) if lvl > 0 else 0
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = 1.0 if nxt < 0 else float(player.vip_points - prev) / maxf(1.0, nxt - prev)
	hcol.add_child(bar)
	hcol.add_child(_label("Niveau maximum atteint !" if nxt < 0 else "%s / %s points · 1 point par pièce d'or dépensée" % [
		_thousands(player.vip_points), _thousands(nxt)], 12, TEXT_DIM))
	hrow.add_child(hcol)
	head.add_child(hrow)
	_shop_offers.add_child(head)
	# Achat de jours
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for offer in Content.PREMIUM_OFFERS:
		var days := int(offer["days"])
		var price := int(offer["gold"])
		var card := _shop_offer_card("★ %d jours de VIP" % days, "%s or" % _thousands(price), Color(0.6, 0.75, 1.0),
			"+%s points VIP" % _thousands(price), player.gold >= price, func():
				if player.buy_premium(days):
					_show_banner("VIP %d activé" % player.vip_level(), "Encore %s · tes bonus sont actifs" % _days_text(player.premium_days_left()), GOLD)
				_refresh_shop())
		row.add_child(card)
	_shop_offers.add_child(row)
	# Les 12 niveaux
	_shop_offers.add_child(_section_title("Les 12 niveaux VIP"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for i in Content.VIP_LEVELS.size():
		var info: Dictionary = Content.VIP_LEVELS[i]
		var c: Color = Content.VIP_COLORS[i]
		var reached := lvl >= i + 1
		var card := PanelContainer.new()
		var cs := _flat_style(Color(0.1, 0.085, 0.07, 0.98) if reached else Color(0.06, 0.055, 0.05, 0.96), 9.0)
		cs.border_color = c if i + 1 == lvl else (Color(c, 0.45) if reached else Color(0.24, 0.21, 0.18))
		cs.set_border_width_all(2 if i + 1 == lvl else 1)
		cs.set_corner_radius_all(5)
		card.add_theme_stylebox_override("panel", cs)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		var top := HBoxContainer.new()
		var t := _outlined(_label("VIP %d" % (i + 1), 17, c if reached else c.darkened(0.35)))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		top.add_child(_label("✓" if reached else "%s pts" % _thousands(int(info["points"])), 12, GOOD if reached else TEXT_DIM))
		v.add_child(top)
		v.add_child(_label("+%d %% XP · +%d %% argent" % [roundi(info["xp"] * 100), roundi(info["silver"] * 100)], 12, TEXT))
		v.add_child(_label("+%d %% récolte · +%d %% XP d'arme" % [roundi(info["gather"] * 100), roundi(info["weapon_xp"] * 100)], 12, TEXT))
		var perk := _label("★ " + String(info["perk"]), 11, Color(0.95, 0.82, 0.55) if reached else TEXT_DIM)
		perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		perk.custom_minimum_size.x = 200
		v.add_child(perk)
		card.add_child(v)
		grid.add_child(card)
	_shop_offers.add_child(grid)
	_shop_offers.add_child(_wrap_label("Le niveau VIP reste acquis pour toujours. Les bonus (XP, argent, récolte, XP d'arme et avantages) comptent tant que le VIP est actif.", 12, TEXT_DIM))


func _shop_gold() -> void:
	var note := _wrap_label("L'achat avec de l'argent réel n'est pas encore branché : il faudra un vrai service de paiement (Stripe, Steam…) et un serveur de jeu. Les boutons montrent la future boutique ; aucun argent n'est demandé. Pour tester, le panneau admin (F9) donne de l'or.", 13, Color(0.95, 0.7, 0.45))
	_shop_offers.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for pack in Content.GOLD_PACKS:
		var title := "✦ %s or" % _thousands(int(pack["gold"]))
		row.add_child(_shop_offer_card(title, str(pack["price"]), GOLD, (str(pack["bonus"]) + " offert") if pack.has("bonus") else "", true, func():
			_story_popup("Paiement pas encore disponible", "Boutique de Vaelmyr",
				"Le paiement par carte n'est pas encore branché : aucun argent n'est demandé ni débité. Il faudra un prestataire de paiement et un serveur pour que l'or acheté soit sécurisé. En attendant, le panneau admin (F9) donne de l'or pour tester.",
				"", [["Compris", Callable()], ["Ouvrir le panneau admin", func():
					_admin_window.visible = true
					_refresh_admin()]])))
	_shop_offers.add_child(row)


## Illustration d'une offre : l'icône rendue sur un halo de sa couleur.
func _shop_art(icon_id: String, color: Color, size: Vector2) -> Control:
	var art := Panel.new()
	art.custom_minimum_size = size
	var st := _flat_style(Color(0.03, 0.028, 0.03))
	st.set_corner_radius_all(5)
	art.add_theme_stylebox_override("panel", st)
	var glow := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color, 0.55))
	gradient.set_color(1, Color(color, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.55)
	tex.fill_to = Vector2(0.5, 0.0)
	glow.texture = tex
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(glow)
	var icon := TextureRect.new()
	icon.texture = GameData.item_icon(icon_id)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 8
	icon.offset_top = 8
	icon.offset_right = -8
	icon.offset_bottom = -8
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(icon)
	return art


func _pack_contents(pack: Dictionary) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	var gives: Dictionary = pack["gives"]
	if gives.has("skin"):
		flow.add_child(_pill("Skin · " + str(Content.SKINS[gives["skin"]]["name"]), Color(0.9, 0.8, 1.0)))
	if gives.has("title"):
		flow.add_child(_pill("Titre « %s »" % Content.TITLES[gives["title"]]["name"], Color(0.95, 0.82, 0.55)))
	if gives.has("mount"):
		flow.add_child(_pill("Monture · " + Content.mount_name(gives["mount"]), Color(0.85, 0.75, 0.6)))
	if gives.has("premium"):
		flow.add_child(_pill("★ %d jours de VIP" % gives["premium"], Color(0.7, 0.82, 1.0)))
	if gives.has("silver"):
		flow.add_child(_pill("◉ %s argent" % _thousands(int(gives["silver"])), Color(0.85, 0.85, 0.9)))
	for el in gives.get("dust", {}):
		flow.add_child(_pill("%d %s" % [gives["dust"][el], GameData.item_name(Content.GEMS[el]["dust"]).to_lower()], Color(Content.GEMS[el]["color"]).lightened(0.3)))
	var gem_count := {}
	for el in gives.get("gems", []):
		gem_count[el] = int(gem_count.get(el, 0)) + 1
	for el in gem_count:
		flow.add_child(_pill("%d× %s" % [gem_count[el], Content.GEMS[el]["name"].to_lower()], Color(Content.GEMS[el]["color"]).lightened(0.3)))
	for el in gives.get("big_gems", []):
		flow.add_child(_pill("Grande " + Content.GEMS[el]["name"].to_lower(), Color(Content.GEMS[el]["color"]).lightened(0.3)))
	return flow


func _price_row(pack: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var owned := player.pack_owned(pack["id"])
	if owned:
		row.add_child(_pill("✔ Déjà acheté", GOOD))
		return row
	var worth := _label("valeur %s or" % _thousands(int(pack["worth"])), 13, TEXT_DIM)
	row.add_child(worth)
	var off := roundi(100.0 * (1.0 - float(pack["gold"]) / float(pack["worth"])))
	row.add_child(_pill("−%d %%" % off, Color(0.5, 0.95, 0.6)))
	var pack_id: String = pack["id"]
	var b := _button("✦ %s or" % _thousands(int(pack["gold"])), func():
		if player.buy_pack(pack_id):
			_show_banner(pack["name"], "Le contenu est dans ton inventaire", pack["color"])
		_refresh_shop(), Vector2(170, 40), true)
	b.disabled = player.gold < int(pack["gold"])
	row.add_child(b)
	return row


func _pack_card(pack: Dictionary, compact: bool) -> PanelContainer:
	var color: Color = pack["color"]
	var card := PanelContainer.new()
	var cs := _flat_style(Color(0.085, 0.075, 0.068, 0.97), 10.0)
	cs.border_color = color.darkened(0.35)
	cs.set_border_width_all(1)
	cs.border_width_left = 4
	cs.set_corner_radius_all(5)
	card.add_theme_stylebox_override("panel", cs)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(_shop_art(pack["icon"], color, Vector2(140, 120) if compact else Vector2(150, 150)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	v.add_child(_label(pack["name"], 19, color.lightened(0.35)))
	if not compact:
		var d := _wrap_label(pack["desc"], 13, TEXT_DIM)
		d.custom_minimum_size.x = 560
		v.add_child(d)
	v.add_child(_pack_contents(pack))
	v.add_child(_price_row(pack))
	h.add_child(v)
	card.add_child(h)
	return card


func _shop_offer_card(title: String, price: String, color: Color, sub: String, enabled: bool, callback: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	var st := _flat_style(Color(0.085, 0.075, 0.068, 0.97), 14.0)
	st.border_color = color.darkened(0.35)
	st.set_border_width_all(1)
	st.border_width_top = 3
	st.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", st)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var head := _outlined(_label(title, 22, color.lightened(0.2)))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var s := _label(sub, 12, TEXT_DIM)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(s)
	var buy := _button(price, callback, Vector2(0, 40), true)
	buy.disabled = not enabled
	box.add_child(buy)
	card.add_child(box)
	return card


# --- Parcelles de l'île : construire, meubler, embaucher, semer -----------------------------

var _plot_window: PanelContainer
var _plot_body: VBoxContainer
var _plot_index := -1
var _store_grid: GridContainer


func _build_plot() -> void:
	_plot_window = _center_window("Parcelle", Vector2(760, 240))
	_plot_window.z_index = 25
	_extra_windows.append(_plot_window)
	var body: VBoxContainer = _plot_window.get_node("Body")
	_plot_body = VBoxContainer.new()
	_plot_body.add_theme_constant_override("separation", 10)
	body.add_child(_plot_body)
	player.island_changed.connect(func():
		if _plot_window.visible:
			_refresh_plot())


func open_plot(index: int) -> void:
	_plot_index = index
	_plot_window.visible = true
	if player.plot(index)["b"] == "house" and player.island_chest_count() > 0:
		_inventory_window.visible = true
		_refresh_inventory()
	_refresh_plot()
	Sfx.play("open")


func _plot_spot(index: int) -> Node3D:
	for spot in get_tree().get_nodes_in_group("island_plots"):
		if spot.index == index:
			return spot
	return null


func _store_open() -> bool:
	return _plot_window != null and _plot_window.visible and _plot_index >= 0 and player.plot(_plot_index)["b"] == "house" \
		and player.island_chest_count() > 0


func _refresh_plot() -> void:
	_clear(_plot_body)
	_store_grid = null
	var index := _plot_index
	var title := _plot_window.get_node("Body/Header/Title") as Label
	if index >= player.island_plot_count():
		title.text = "Parcelle %d · verrouillée" % (index + 1)
		_plot_body.add_child(_wrap_label("Agrandis ton île auprès de Hedda, l'intendante, pour débloquer cette parcelle.", 14, TEXT_DIM))
		return
	var data := player.plot(index)
	match data["b"]:
		"":
			title.text = "Parcelle %d · libre" % (index + 1)
			_plot_body.add_child(_wrap_label("Une parcelle carrée de 6 m sur 6. Choisis ce que tu veux y bâtir : les matériaux sont pris dans ton sac.", 14, TEXT_DIM))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			for kind in ["house", "farm"]:
				var info: Dictionary = Content.ISLAND_BUILDINGS[kind]
				row.add_child(_offer_card(info["name"], info["desc"], info, "Construire", func(): player.build_on_plot(index, kind)))
			_plot_body.add_child(row)
		"house":
			title.text = "Maison · parcelle %d" % (index + 1)
			_house_panel(index, data)
		"farm":
			title.text = "Ferme · parcelle %d" % (index + 1)
			_farm_panel(index, data)
	if data["b"] != "":
		var bottom := HBoxContainer.new()
		bottom.alignment = BoxContainer.ALIGNMENT_END
		bottom.add_child(_button("Raser le bâtiment", func():
			_story_popup("Raser le bâtiment ?", "Parcelle %d" % (index + 1),
				"Le bâtiment et ses meubles seront perdus (les ressources ne sont pas rendues).", "",
				[["Raser", func(): player.demolish_plot(index)], ["Annuler", Callable()]]), Vector2(0, 30)))
		_plot_body.add_child(bottom)


func _house_panel(index: int, data: Dictionary) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	for kind in ["chest", "bed"]:
		var info: Dictionary = Content.HOUSE_FURNITURE[kind]
		var have := int(data["chests" if kind == "chest" else "beds"])
		var card := _offer_card("%s  %d / %d" % [info["name"], have, int(info["max"])], info["desc"], info,
			"Installer" if have < int(info["max"]) else "Complet", func(): player.add_furniture(index, kind))
		if have >= int(info["max"]):
			(card.get_node("Box/Buy") as Button).disabled = true
		top.add_child(card)
	_plot_body.add_child(top)
	# Travailleurs
	_plot_body.add_child(_section_title("Travailleurs  %d / %d lits" % [data["workers"].size(), int(data["beds"])]))
	var workers := HBoxContainer.new()
	workers.add_theme_constant_override("separation", 8)
	for w in data["workers"]:
		var info: Dictionary = Content.WORKERS[w["trade"]]
		var ready: bool = w["day"] != Time.get_date_string_from_system()
		workers.add_child(_label("%s %s" % ["●" if ready else "○", info["name"]], 14, GOOD if ready else TEXT_DIM))
	if data["workers"].is_empty():
		workers.add_child(_label("Personne pour l'instant.", 14, TEXT_DIM))
	_plot_body.add_child(workers)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	if data["workers"].size() > 0:
		actions.add_child(_button("Récolter le travail du jour", func(): player.collect_workers(index), Vector2(0, 32), true))
	if data["workers"].size() < int(data["beds"]):
		for trade in Content.WORKERS:
			var t: String = trade
			var b := _button("Embaucher %s" % Content.WORKERS[t]["name"].to_lower(), func(): player.hire_worker(index, t), Vector2(0, 30))
			b.tooltip_text = "%s argent · ramène %d %s par jour" % [_thousands(Content.WORKER_COST), player.worker_yield(), GameData.item_name(player.worker_item(t))]
			b.disabled = player.silver < Content.WORKER_COST
			actions.add_child(b)
	elif data["workers"].size() >= int(data["beds"]):
		actions.add_child(_label("Installe un lit pour loger un travailleur de plus (%s argent l'embauche)." % _thousands(Content.WORKER_COST), 13, TEXT_DIM))
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(720, 44)
	scroll.add_child(actions)
	_plot_body.add_child(scroll)
	# Stockage de l'île (tous les petits coffres des maisons)
	var chests := player.island_chest_count()
	_plot_body.add_child(_section_title("Coffres de l'île  ·  %.0f / %.0f kg  ·  %d / %d emplacements" % [player.island_store_weight(),
		chests * Content.ISLAND_CHEST_KG, player.island_store.items.size(), chests * Content.ISLAND_CHEST_SLOTS]))
	if chests == 0:
		_plot_body.add_child(_label("Installe un petit coffre pour ranger des objets sur ton île.", 13, TEXT_DIM))
		return
	_plot_body.add_child(_label("Clic sur un objet de ton sac pour le ranger, sur un objet du coffre pour le reprendre (clic droit : un seul).", 12, TEXT_DIM))
	_store_grid = _grid(func(cell, button):
		var id: String = cell.get_meta("item", "")
		if id != "":
			player.island_store_withdraw(id, 1 if button == MOUSE_BUTTON_RIGHT else 0)
			_hide_tooltip(), 46.0)
	for i in range(_store_grid.get_child_count() - 1, chests * Content.ISLAND_CHEST_SLOTS - 1, -1):
		_store_grid.get_child(i).queue_free()
	_store_grid.columns = 12
	_fill_grid(_store_grid, player.island_store)
	_plot_body.add_child(_store_grid)


func _farm_panel(index: int, data: Dictionary) -> void:
	if data["crop"] == "":
		_plot_body.add_child(_wrap_label("La terre est prête. Que veux-tu semer ?", 14, TEXT))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		for crop in Content.FARM_CROPS:
			var info: Dictionary = Content.FARM_CROPS[crop]
			var c: String = crop
			row.add_child(_offer_card(info["name"], "%d %s en %d minutes." % [int(info["yield"]), GameData.item_name(info["item"]), int(info["minutes"])],
				{}, "Semer", func(): player.plant(index, c)))
		_plot_body.add_child(row)
		return
	var info: Dictionary = Content.FARM_CROPS[data["crop"]]
	var progress := player.crop_progress(index)
	_plot_body.add_child(_label("%s · %d %%" % [info["name"], roundi(progress * 100)], 18, GOLD))
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.value = progress
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(700, 14)
	var bg := _flat_style(Color(0.04, 0.035, 0.03))
	var fill := _flat_style(Color(0.45, 0.75, 0.35))
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	_plot_body.add_child(bar)
	if progress >= 1.0:
		_plot_body.add_child(_button("Récolter %d %s" % [int(info["yield"]), GameData.item_name(info["item"])], func(): player.harvest_farm(index), Vector2(260, 36), true))
	else:
		var left := int(ceil((1.0 - progress) * float(info["minutes"]) * 60.0))
		_plot_body.add_child(_label("Mûr dans %d min %02d s." % [left / 60, left % 60], 14, TEXT_DIM))


func _wrap_label(text: String, size: int, color: Color, width := 700.0) -> Label:
	var label := _label(text, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = width
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## Carte d'achat : titre, description, coût (argent + matériaux, en rouge s'il manque) et bouton.
func _offer_card(title: String, desc: String, cost: Dictionary, action: String, callback: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	var style := _flat_style(Color(0.1, 0.088, 0.078, 0.95), 12.0)
	style.border_color = Color(0.36, 0.27, 0.15)
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_corner_radius_all(3)
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(220, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 6)
	box.add_child(_label(title, 17, Color(0.98, 0.86, 0.6)))
	var d := _label(desc, 12, TEXT_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 190
	box.add_child(d)
	if not cost.is_empty():
		var parts := []
		var silver_cost := int(cost.get("silver", 0))
		if silver_cost > 0:
			parts.append("[color=#%s]%s argent[/color]" % ["e8e0d0" if player.silver >= silver_cost else "e07060", _thousands(silver_cost)])
		var items: Dictionary = cost.get("items", {})
		for id in items:
			parts.append("[color=#%s]%d %s[/color]" % ["e8e0d0" if player.inventory.count(id) >= int(items[id]) else "e07060", int(items[id]), GameData.item_name(id)])
		var price := RichTextLabel.new()
		price.bbcode_enabled = true
		price.fit_content = true
		price.scroll_active = false
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price.custom_minimum_size.x = 190
		price.add_theme_font_size_override("normal_font_size", 13)
		price.text = " · ".join(parts)
		box.add_child(price)
	var buy := _button(action, callback, Vector2(0, 34), true)
	buy.name = "Buy"
	if not cost.is_empty():
		buy.disabled = player.cost_problem(cost) != ""
	box.add_child(buy)
	card.add_child(box)
	return card


# --- Gemmes : onglets de l'inventaire et atelier de la joaillière -------------------------------
# Les gemmes s'équipent depuis l'inventaire (onglet Gemmes : une grosse et quatre petites par élément).
# Séraphine, la joaillière de la ville, les améliore, en taille de nouvelles et en fusionne.

var _gem_view: ScrollContainer
var _gem_view_box: VBoxContainer
var _dust_view: ScrollContainer
var _dust_view_box: VBoxContainer
var _gem_window: PanelContainer
var _gem_dust: HBoxContainer
var _gem_filter := "all"
var _gem_filter_buttons := {}
var _gem_list: VBoxContainer
var _gem_detail: VBoxContainer
var _gem_showcase: Control
var _gem_forge: HBoxContainer
var _gem_selected := -1 ## uid de la gemme choisie chez la joaillière
var _gem_flash := 0.0
const GEM_ELEMENT_ICONS := {"water": "≈", "air": "≋", "fire": "♨", "cosmic": "✦"}


func _gem_color(gem: Dictionary) -> Color:
	return Content.GEMS[gem["element"]]["color"]


func _rank_color(level: int) -> Color:
	if level >= Content.GEM_MAX:
		return Color(1.0, 0.62, 0.2)
	if level >= 10:
		return Color(0.78, 0.5, 1.0)
	if level >= 5:
		return Color(0.4, 0.7, 1.0)
	return Color(0.75, 0.75, 0.72)


func _gem_tooltip(gem: Dictionary) -> String:
	var level := int(gem["level"])
	var color := _gem_color(gem)
	var lines := PackedStringArray()
	lines.append("[font_size=18][color=#%s]%s[/color][/font_size]" % [color.lightened(0.2).to_html(false), Content.gem_name(gem)])
	lines.append("[color=#%s]%s · niveau %d / %d · %s[/color]" % [_rank_color(level).to_html(false),
		"Grosse gemme" if gem["size"] == "big" else "Petite gemme", level, Content.GEM_MAX, Content.gem_rank(level)])
	for stat in Content.GEMS[gem["element"]]["stats"]:
		lines.append("[color=#%s]%s[/color]" % [GOOD.to_html(false), Content.stat_text(stat, Player.gem_stat(gem, stat))])
	var equipped := player.gem_equipped(int(gem["uid"]))
	lines.append("[color=#%s]%s[/color]" % [TEXT_DIM.to_html(false),
		"Équipée · clic pour la retirer" if equipped else "Clic pour l'équiper"])
	return "\n".join(lines)


## Case d'une gemme (vide si gem est vide) : icône, niveau, liseré à la couleur de l'élément.
func _gem_cell(gem: Dictionary, cell: float, element: String, big: bool) -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(cell, cell)
	var color: Color = Content.GEMS[element]["color"]
	var style := _slot_style(color.darkened(0.3) if not gem.is_empty() else Color(0.26, 0.22, 0.17), not gem.is_empty())
	if big:
		style.border_color = GOLD if not gem.is_empty() else GOLD_DARK
		style.set_border_width_all(2)
		style.border_width_bottom = 3
		style.set_corner_radius_all(int(cell * 0.5))
	slot.add_theme_stylebox_override("panel", style)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	if gem.is_empty():
		var hint := _label("◆" if big else "◇", int(cell * 0.32), Color(color, 0.28))
		hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(hint)
		var el_name: String = Content.GEMS[element]["element"]
		slot.mouse_entered.connect(func(): _show_tooltip("[color=#%s]Emplacement %s · %s[/color]\nÉquipe une %s gemme de cet élément depuis ta réserve." % [
			TEXT_DIM.to_html(false), "de grosse gemme" if big else "de petite gemme", el_name, "grosse" if big else "petite"]))
		slot.mouse_exited.connect(_hide_tooltip)
		return slot
	var glow := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color, 0.45))
	gradient.set_color(1, Color(color, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	glow.texture = tex
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(glow)
	var icon := TextureRect.new()
	icon.texture = GameData.item_icon(Content.gem_icon(gem))
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := cell * 0.1
	icon.offset_left = m
	icon.offset_top = m
	icon.offset_right = -m
	icon.offset_bottom = -m
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	var level := int(gem["level"])
	var lv := _outlined(_label("+%d" % level, 12 if cell < 50 else 14, _rank_color(level)))
	lv.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	lv.offset_left = -34
	lv.offset_top = -19
	lv.offset_right = -3.0 if not big else -cell * 0.18
	lv.offset_bottom = -1
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.add_child(lv)
	slot.mouse_entered.connect(func(): _show_tooltip(_gem_tooltip(gem)))
	slot.mouse_exited.connect(_hide_tooltip)
	return slot


func _build_inventory_gem_tabs(body: Container) -> void:
	_gem_view = ScrollContainer.new()
	_gem_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_gem_view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gem_view_box = VBoxContainer.new()
	_gem_view_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gem_view_box.add_theme_constant_override("separation", 6)
	_gem_view.add_child(_gem_view_box)
	_gem_view.visible = false
	body.add_child(_gem_view)
	_dust_view = ScrollContainer.new()
	_dust_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dust_view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dust_view_box = VBoxContainer.new()
	_dust_view_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dust_view_box.add_theme_constant_override("separation", 6)
	_dust_view.add_child(_dust_view_box)
	_dust_view.visible = false
	body.add_child(_dust_view)
	player.gems_changed.connect(func():
		if _inventory_window.visible and _inv_tab == "gems":
			_refresh_gem_tab()
		if _gem_window and _gem_window.visible:
			_refresh_gems())
	player.inventory.changed.connect(func():
		if _inventory_window.visible and _inv_tab == "dust":
			_refresh_dust_tab()
		if _gem_window and _gem_window.visible:
			_refresh_gems())


## Ouvre l'inventaire directement sur un onglet (G : les gemmes).
func open_inventory_tab(tab: String) -> void:
	_inventory_window.visible = true
	_refresh_inventory()
	_set_inv_tab(tab)
	Sfx.play("open")


func _refresh_gem_tab() -> void:
	_clear(_gem_view_box)
	# Bonus cumulés, en une ligne de pastilles
	var bonus := HFlowContainer.new()
	bonus.add_theme_constant_override("h_separation", 6)
	bonus.add_theme_constant_override("v_separation", 4)
	var any := false
	for stat in Content.STAT_NAMES:
		var v := player.gem_bonus(stat)
		if v > 0.0:
			any = true
			bonus.add_child(_pill(Content.stat_text(stat, v), GOOD))
	if not any:
		bonus.add_child(_pill("Aucune gemme équipée", TEXT_DIM))
	_gem_view_box.add_child(bonus)
	for el in Content.GEM_ORDER:
		var info: Dictionary = Content.GEMS[el]
		var color: Color = info["color"]
		var row := PanelContainer.new()
		var rs := _flat_style(Color(color.darkened(0.82), 0.95), 6.0)
		rs.border_color = color.darkened(0.45)
		rs.border_width_left = 3
		rs.set_corner_radius_all(3)
		row.add_theme_stylebox_override("panel", rs)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var name_col := VBoxContainer.new()
		name_col.custom_minimum_size.x = 92
		name_col.add_theme_constant_override("separation", -2)
		name_col.alignment = BoxContainer.ALIGNMENT_CENTER
		name_col.add_child(_outlined(_label("%s %s" % [GEM_ELEMENT_ICONS[el], info["element"]], 15, color.lightened(0.25))))
		var count := 0
		for uid in player.gem_sockets[el]:
			if int(uid) >= 0:
				count += 1
		name_col.add_child(_label("%d / %d équipées" % [count, 1 + Content.GEM_SMALL_SLOTS], 11, TEXT_DIM))
		h.add_child(name_col)
		var sockets: Array = player.gem_sockets[el]
		for i in sockets.size():
			var gem := player.gem_by_uid(int(sockets[i]))
			var cell := _gem_cell(gem, 58.0 if i == 0 else 46.0, el, i == 0)
			cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if not gem.is_empty():
				var uid := int(gem["uid"])
				cell.gui_input.connect(func(event: InputEvent):
					if event is InputEventMouseButton and event.pressed:
						player.unequip_gem(uid)
						Sfx.play("equip")
						_hide_tooltip())
			h.add_child(cell)
			if i == 0:
				var sep := VSeparator.new()
				sep.custom_minimum_size.x = 4
				h.add_child(sep)
		row.add_child(h)
		_gem_view_box.add_child(row)
	_gem_view_box.add_child(_section_title("Réserve"))
	var loose := []
	for g in player.gems:
		if not player.gem_equipped(int(g["uid"])):
			loose.append(g)
	loose.sort_custom(func(a, b):
		var ka := "%d%s%02d" % [Content.GEM_ORDER.find(a["element"]), "0" if a["size"] == "big" else "1", 99 - int(a["level"])]
		var kb := "%d%s%02d" % [Content.GEM_ORDER.find(b["element"]), "0" if b["size"] == "big" else "1", 99 - int(b["level"])]
		return ka < kb)
	if loose.is_empty():
		_gem_view_box.add_child(_wrap_label("Aucune gemme en réserve. Les seigneurs de la Tour de l'Ombre en lâchent, et Séraphine la joaillière (en ville) en taille avec tes poussières.", 12, TEXT_DIM, 300.0))
	else:
		var grid := GridContainer.new()
		grid.columns = 8
		grid.add_theme_constant_override("h_separation", 5)
		grid.add_theme_constant_override("v_separation", 5)
		for g in loose:
			var gem: Dictionary = g
			var cell := _gem_cell(gem, 48.0, gem["element"], false)
			if gem["size"] == "big":
				var st := cell.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
				st.border_color = GOLD
				st.set_border_width_all(2)
				cell.add_theme_stylebox_override("panel", st)
			var uid := int(gem["uid"])
			cell.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.pressed:
					if player.equip_gem(uid):
						Sfx.play("equip")
					_hide_tooltip())
			grid.add_child(cell)
		_gem_view_box.add_child(grid)
	_gem_view_box.add_child(_label("Clic : équiper ou retirer · améliorations chez Séraphine, en ville", 11, TEXT_DIM))


func _pill(text: String, color: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	var st := _flat_style(Color(0.1, 0.09, 0.08, 0.95))
	st.border_color = Color(color, 0.5)
	st.set_border_width_all(1)
	st.set_corner_radius_all(9)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 1
	st.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", st)
	pill.add_child(_label(text, 12, color))
	return pill


func _refresh_dust_tab() -> void:
	_clear(_dust_view_box)
	_dust_view_box.add_child(_wrap_label("Les poussières tombent des monstres de la Tour de l'Ombre, une par étage. Elles servent à améliorer et à tailler les gemmes chez Séraphine, la joaillière.", 12, TEXT_DIM, 300.0))
	for el in Content.GEM_ORDER:
		var info: Dictionary = Content.GEMS[el]
		var dust: String = info["dust"]
		var color: Color = info["color"]
		var card := PanelContainer.new()
		var cs := _flat_style(Color(color.darkened(0.82), 0.95), 8.0)
		cs.border_color = color.darkened(0.4)
		cs.set_border_width_all(1)
		cs.border_width_left = 4
		cs.set_corner_radius_all(4)
		card.add_theme_stylebox_override("panel", cs)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var cell := _make_slot(Vector2(56, 56))
		_fill_slot(cell, dust, 0)
		_attach_item_tooltip(cell)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		h.add_child(cell)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		col.add_child(_label(GameData.item_name(dust), 16, color.lightened(0.25)))
		var floor_name := ""
		for id in Content.TOWER_ORDER:
			if Content.TOWER[id]["element"] == el:
				floor_name = "Étage %d · %s" % [Content.TOWER[id]["floor"], Content.TOWER[id]["name"]]
		col.add_child(_label(floor_name, 12, TEXT_DIM))
		var best := -1
		for g in player.gems:
			if g["element"] == el and player.gem_equipped(int(g["uid"])) and int(g["level"]) < Content.GEM_MAX:
				var c := int(Content.gem_cost(int(g["level"]), g["size"] == "big")["dust"])
				if best < 0 or c < best:
					best = c
		var next := "Prochaine amélioration : %d" % best if best > 0 else "Tailler une gemme : %d" % Content.GEM_CUT["dust"]
		col.add_child(_label(next, 12, Color(0.75, 0.7, 0.6)))
		h.add_child(col)
		h.add_child(_outlined(_label(_thousands(player.inventory.count(dust)), 26, TEXT)))
		card.add_child(h)
		_dust_view_box.add_child(card)


# --- Atelier d'Séraphine, la joaillière ------------------------------------------------------------

func _build_gems() -> void:
	_gem_window = _center_window("Séraphine · Joaillière de Vaelmyr", Vector2(960, 640))
	_gem_window.z_index = 24
	_extra_windows.append(_gem_window)
	var body: VBoxContainer = _gem_window.get_node("Body")
	_gem_dust = HBoxContainer.new()
	_gem_dust.add_theme_constant_override("separation", 8)
	body.add_child(_gem_dust)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	# Colonne de gauche : filtres et liste
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 330
	left.add_theme_constant_override("separation", 6)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 3)
	for entry in [["all", "Toutes"], ["water", "Eau"], ["air", "Air"], ["fire", "Feu"], ["cosmic", "Cosmique"]]:
		var id: String = entry[0]
		var b := _button(entry[1], func():
			_gem_filter = id
			_gem_selected = -1
			_refresh_gems(), Vector2(0, 28))
		b.add_theme_font_size_override("font_size", 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_gem_filter_buttons[id] = b
		filters.add_child(b)
	left.add_child(filters)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 420
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gem_list = VBoxContainer.new()
	_gem_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gem_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_gem_list)
	left.add_child(scroll)
	h.add_child(left)
	# Colonne de droite : vitrine de la gemme, amélioration, puis l'établi (tailler, fusionner)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	var show := HBoxContainer.new()
	show.add_theme_constant_override("separation", 12)
	_gem_showcase = Control.new()
	_gem_showcase.custom_minimum_size = Vector2(210, 230)
	_gem_showcase.draw.connect(_draw_gem_showcase)
	show.add_child(_gem_showcase)
	_gem_detail = VBoxContainer.new()
	_gem_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gem_detail.add_theme_constant_override("separation", 6)
	show.add_child(_gem_detail)
	right.add_child(show)
	right.add_child(_section_title("Établi"))
	_gem_forge = HBoxContainer.new()
	_gem_forge.add_theme_constant_override("separation", 10)
	right.add_child(_gem_forge)
	h.add_child(right)


func open_gems() -> void:
	if player.gem_by_uid(_gem_selected).is_empty():
		_gem_selected = int(player.gems[0]["uid"]) if not player.gems.is_empty() else -1
	_gem_window.visible = true
	_refresh_gems()
	Sfx.play("open")


func _gem_focus_element() -> String:
	if _gem_filter != "all":
		return _gem_filter
	var gem := player.gem_by_uid(_gem_selected)
	return gem["element"] if not gem.is_empty() else "water"


func _refresh_gems() -> void:
	if _gem_window == null or player == null:
		return
	if player.gem_by_uid(_gem_selected).is_empty():
		_gem_selected = -1
	if _gem_selected < 0:
		for g in player.gems:
			if _gem_filter == "all" or g["element"] == _gem_filter:
				_gem_selected = int(g["uid"])
				break
	for id in _gem_filter_buttons:
		(_gem_filter_buttons[id] as Button).modulate = Color.WHITE if id == _gem_filter else Color(0.6, 0.6, 0.6)
	# Poussières
	_clear(_gem_dust)
	for el in Content.GEM_ORDER:
		var info: Dictionary = Content.GEMS[el]
		var chip := PanelContainer.new()
		var cs := _flat_style(Color(Color(info["color"]).darkened(0.8), 0.95), 4.0)
		cs.border_color = Color(info["color"]).darkened(0.35)
		cs.set_border_width_all(1)
		cs.set_corner_radius_all(4)
		cs.content_margin_left = 8
		cs.content_margin_right = 12
		chip.add_theme_stylebox_override("panel", cs)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(info["dust"])
		icon.custom_minimum_size = Vector2(34, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -3)
		col.add_child(_label(GameData.item_name(info["dust"]), 11, TEXT_DIM))
		col.add_child(_label(_thousands(player.inventory.count(info["dust"])), 17, Color(info["color"]).lightened(0.3)))
		row.add_child(col)
		chip.add_child(row)
		_gem_dust.add_child(chip)
	# Liste
	_clear(_gem_list)
	var shown := 0
	for el in Content.GEM_ORDER:
		if _gem_filter != "all" and _gem_filter != el:
			continue
		var group := []
		for g in player.gems:
			if g["element"] == el:
				group.append(g)
		if group.is_empty():
			continue
		group.sort_custom(func(a, b):
			if a["size"] != b["size"]:
				return a["size"] == "big"
			return int(a["level"]) > int(b["level"]))
		_gem_list.add_child(_section_title("%s %s · %d" % [GEM_ELEMENT_ICONS[el], Content.GEMS[el]["element"], group.size()]))
		for g in group:
			_gem_list.add_child(_gem_row(g))
			shown += 1
	if shown == 0:
		_gem_list.add_child(_wrap_label("Aucune gemme ici. Les seigneurs de la Tour de l'Ombre en lâchent, et l'établi permet d'en tailler avec tes poussières.", 13, TEXT_DIM))
	_refresh_gem_detail()
	_refresh_gem_forge()
	_gem_showcase.queue_redraw()


func _gem_row(gem: Dictionary) -> PanelContainer:
	var uid := int(gem["uid"])
	var color := _gem_color(gem)
	var selected := uid == _gem_selected
	var card := PanelContainer.new()
	var style := _flat_style(Color(0.17, 0.14, 0.1, 0.98) if selected else Color(0.1, 0.088, 0.078, 0.96), 5.0)
	style.set_border_width_all(1)
	style.border_width_left = 4
	style.border_color = GOLD if selected else color.darkened(0.4)
	style.set_corner_radius_all(3)
	card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = GameData.item_icon(Content.gem_icon(gem))
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_label(Content.gem_name(gem), 14, color.lightened(0.25)))
	var level := int(gem["level"])
	col.add_child(_label("%s · %s" % ["Grosse" if gem["size"] == "big" else "Petite", Content.gem_rank(level)], 11, TEXT_DIM))
	row.add_child(col)
	if player.gem_equipped(uid):
		row.add_child(_pill("équipée", GOOD))
	row.add_child(_outlined(_label("+%d" % level, 17, _rank_color(level))))
	card.add_child(row)
	card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_gem_selected = uid
			Sfx.play("click")
			_refresh_gems())
	return card


func _refresh_gem_detail() -> void:
	_clear(_gem_detail)
	var gem := player.gem_by_uid(_gem_selected)
	if gem.is_empty():
		_gem_detail.add_child(_wrap_label("Choisis une gemme dans la liste pour l'améliorer, ou taille-en une à l'établi.", 14, TEXT_DIM))
		return
	var uid := int(gem["uid"])
	var level := int(gem["level"])
	var big: bool = gem["size"] == "big"
	var color := _gem_color(gem)
	_gem_detail.add_child(_outlined(_label(Content.gem_name(gem), 22, color.lightened(0.3))))
	_gem_detail.add_child(_label("%s gemme · %s · %s" % ["Grosse" if big else "Petite", Content.GEMS[gem["element"]]["element"],
		"équipée" if player.gem_equipped(uid) else "en réserve"], 13, TEXT_DIM))
	# Niveau : une rangée de losanges
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 1)
	for k in Content.GEM_MAX:
		pips.add_child(_label("◆" if k < level else "◇", 14, _rank_color(level) if k < level else Color(0.32, 0.29, 0.25)))
	pips.add_child(_label("  %d / %d · %s" % [level, Content.GEM_MAX, Content.gem_rank(level)], 13, _rank_color(level)))
	_gem_detail.add_child(pips)
	# Statistiques
	var table := GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override("h_separation", 14)
	for stat in Content.GEMS[gem["element"]]["stats"]:
		table.add_child(_label(Content.STAT_NAMES[stat], 13, TEXT_DIM))
		table.add_child(_label(Content.stat_text(stat, Player.gem_stat(gem, stat)).split(" ")[0] + (" %" if stat != "mana" else ""), 15, TEXT))
		if level < Content.GEM_MAX:
			var next := gem.duplicate()
			next["level"] = level + 1
			table.add_child(_label("→ " + Content.stat_text(stat, Player.gem_stat(next, stat)).split(" ")[0] + (" %" if stat != "mana" else ""), 15, GOOD))
		else:
			table.add_child(_label("max", 13, Color(1.0, 0.62, 0.2)))
	_gem_detail.add_child(table)
	if big:
		_gem_detail.add_child(_label("Grosse gemme : ses bonus comptent ×%s." % String.num(Content.GEM_BIG_FACTOR, 1).trim_suffix(".0"), 12, TEXT_DIM))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	if level < Content.GEM_MAX:
		var cost := Content.gem_cost(level, big)
		var dust: String = Content.GEMS[gem["element"]]["dust"]
		var ok := player.gem_upgrade_problem(uid) == ""
		var cost_row := HBoxContainer.new()
		cost_row.add_theme_constant_override("separation", 6)
		cost_row.add_child(_label("Coût :", 13, TEXT_DIM))
		var icon := TextureRect.new()
		icon.texture = GameData.item_icon(dust)
		icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_row.add_child(icon)
		cost_row.add_child(_label("%d / %d" % [player.inventory.count(dust), cost["dust"]], 14,
			GOOD if player.inventory.count(dust) >= int(cost["dust"]) else BAD))
		cost_row.add_child(_label("·  ◉ %s argent" % _thousands(int(cost["silver"])), 14, GOOD if player.silver >= int(cost["silver"]) else BAD))
		_gem_detail.add_child(cost_row)
		var up := _button("Améliorer", func():
			if player.upgrade_gem(uid):
				Sfx.play("level")
				_animate_gem_flash()
			_refresh_gems(), Vector2(160, 38), true)
		up.disabled = not ok
		actions.add_child(up)
	else:
		_gem_detail.add_child(_label("Niveau maximum : cette gemme est légendaire.", 13, Color(1.0, 0.62, 0.2)))
	var refund := Content.gem_refund(level, big)
	actions.add_child(_button("Dissoudre (+%d)" % refund, func():
		_story_popup("Dissoudre la gemme ?", "Séraphine, joaillière",
			"La gemme disparaît et rend %d %s. Ce n'est pas réversible." % [refund, GameData.item_name(Content.GEMS[gem["element"]]["dust"]).to_lower()],
			"", [["Annuler", Callable()], ["Dissoudre", func():
				player.dissolve_gem(uid)
				_gem_selected = -1
				_refresh_gems()]]), Vector2(0, 38)))
	_gem_detail.add_child(actions)


func _refresh_gem_forge() -> void:
	_clear(_gem_forge)
	var el := _gem_focus_element()
	var info: Dictionary = Content.GEMS[el]
	_gem_forge.add_child(_forge_card("Tailler une petite gemme", "gem_" + el,
		"%d %s  ·  ◉ %s argent" % [Content.GEM_CUT["dust"], GameData.item_name(info["dust"]).to_lower(), _thousands(int(Content.GEM_CUT["silver"]))],
		player.gem_cut_problem(el), "Tailler", func():
			var uid := player.cut_gem(el)
			if uid >= 0:
				_gem_selected = uid
				Sfx.play("craft")
				_animate_gem_flash()
			_refresh_gems()))
	var loose := player.loose_small_gems(el).size()
	_gem_forge.add_child(_forge_card("Fusionner en grosse gemme", "gem_big_" + el,
		"%d petites en réserve (tu en as %d)  ·  ◉ %s argent" % [Content.GEM_FUSE["count"], loose, _thousands(int(Content.GEM_FUSE["silver"]))],
		player.gem_fuse_problem(el), "Fusionner", func():
			var uid := player.fuse_gems(el)
			if uid >= 0:
				_gem_selected = uid
				Sfx.play("level")
				_animate_gem_flash()
			_refresh_gems()))


func _forge_card(title: String, icon_id: String, cost: String, problem: String, verb: String, action: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	var st := _flat_style(Color(0.1, 0.088, 0.075, 0.97), 8.0)
	st.border_color = OrnateFrame.BRONZE_DARK
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	card.add_theme_stylebox_override("panel", st)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = GameData.item_icon(icon_id)
	icon.custom_minimum_size = Vector2(46, 46)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.add_child(_label(title, 14, GOLD))
	var c := _wrap_label(cost, 11, TEXT_DIM)
	c.custom_minimum_size.x = 150
	col.add_child(c)
	if problem != "":
		var p := _wrap_label(problem, 11, Color(0.9, 0.55, 0.45))
		p.custom_minimum_size.x = 150
		col.add_child(p)
	h.add_child(col)
	var b := _button(verb, action, Vector2(92, 34), problem == "")
	b.disabled = problem != ""
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	card.add_child(h)
	return card


func _animate_gem_flash() -> void:
	var tween := create_tween()
	tween.tween_method(func(v: float):
		_gem_flash = v
		_gem_showcase.queue_redraw(), 1.0, 0.0, 0.9)


## Vitrine : la gemme choisie sur un coussin, avec halo, rayons qui tournent et éclats.
func _draw_gem_showcase() -> void:
	var a := _gem_showcase
	var c := a.size * 0.5 + Vector2(0, -6)
	var t := Time.get_ticks_msec() * 0.001
	var gem := player.gem_by_uid(_gem_selected)
	var tint: Color = _gem_color(gem) if not gem.is_empty() else Color(0.4, 0.36, 0.3)
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color(0.035, 0.03, 0.03))
	for ring in 6:
		a.draw_circle(c, 92.0 - ring * 12.0, Color(tint, 0.035 + 0.025 * ring + 0.12 * _gem_flash))
	for k in 12:
		var ang := t * 0.35 + TAU * k / 12.0
		var p1 := c + Vector2(cos(ang), sin(ang)) * 40.0
		var p2 := c + Vector2(cos(ang + 0.08), sin(ang + 0.08)) * (96.0 + 8.0 * sin(t * 2.0 + k))
		var p3 := c + Vector2(cos(ang - 0.08), sin(ang - 0.08)) * (96.0 + 8.0 * sin(t * 2.0 + k))
		a.draw_colored_polygon(PackedVector2Array([p1, p2, p3]), Color(tint, 0.06 + 0.2 * _gem_flash))
	# Coussin
	a.draw_colored_polygon(PackedVector2Array([c + Vector2(-70, 62), c + Vector2(70, 62), c + Vector2(56, 80), c + Vector2(-56, 80)]), Color(0.28, 0.08, 0.1))
	a.draw_line(c + Vector2(-70, 62), c + Vector2(70, 62), Color(0.75, 0.55, 0.25), 2.0)
	if not gem.is_empty():
		var tex := GameData.item_icon(Content.gem_icon(gem))
		var bob := sin(t * 1.8) * 4.0
		var s := (150.0 if gem["size"] == "big" else 124.0) * (1.0 + 0.12 * _gem_flash)
		if tex:
			a.draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5 + Vector2(0, bob - 6), Vector2(s, s)), false)
		for k in 5:
			var ph := t * 1.4 + k * 1.3
			var sp := c + Vector2(cos(ph * 0.7 + k), sin(ph)) * (38.0 + 10.0 * k)
			var al := 0.5 + 0.5 * sin(ph * 2.3)
			a.draw_line(sp + Vector2(-4, 0), sp + Vector2(4, 0), Color(1, 1, 1, al), 1.5)
			a.draw_line(sp + Vector2(0, -4), sp + Vector2(0, 4), Color(1, 1, 1, al), 1.5)
	else:
		a.draw_string(a.get_theme_default_font(), c + Vector2(-90, 6), "Aucune gemme", HORIZONTAL_ALIGNMENT_CENTER, 180, 15, TEXT_DIM)
	a.draw_rect(Rect2(Vector2.ZERO, a.size), OrnateFrame.BRONZE_DARK, false, 1.0)
	if _gem_window.visible:
		a.queue_redraw()


# --- Personnage et compétences (P) ---------------------------------------------------------------
# À gauche le héros : classe, niveau, statistiques et passifs. À droite le kit : l'attaque de base,
# le clic droit, puis Q, W et E avec leurs deux variantes côte à côte (celle équipée est en or).

var _char_window: PanelContainer
var _char_body: HBoxContainer


func _build_character_sheet() -> void:
	_char_window = _center_window("Personnage et compétences", Vector2(1080, 680))
	_char_window.z_index = 23
	_extra_windows.append(_char_window)
	var body: VBoxContainer = _char_window.get_node("Body")
	_char_body = HBoxContainer.new()
	_char_body.add_theme_constant_override("separation", 16)
	_char_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_char_body)
	player.skills_changed.connect(func():
		if _char_window.visible:
			_refresh_character_sheet())
	player.gems_changed.connect(func():
		if _char_window.visible:
			_refresh_character_sheet())


func toggle_character_sheet() -> void:
	if _char_window.visible:
		_char_window.visible = false
		return
	_char_window.visible = true
	_refresh_character_sheet()
	Sfx.play("open")


func _hero_color() -> Color:
	match GameData.selected_hero:
		"gardien": return Color(0.55, 0.72, 1.0)
		"berserker": return Color(1.0, 0.45, 0.3)
		"assassin": return Color(0.7, 0.5, 1.0)
		"archer": return Color(0.5, 0.9, 0.5)
		"mage": return Color(0.45, 0.75, 1.0)
		"pretre": return Color(1.0, 0.88, 0.5)
	return GOLD


func _refresh_character_sheet() -> void:
	_clear(_char_body)
	var accent := _hero_color()
	var hero_info: Dictionary = {}
	for h in GameData.HEROES:
		if h["id"] == GameData.selected_hero:
			hero_info = h
	# --- Colonne du héros
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 330
	left.add_theme_constant_override("separation", 8)
	var banner := PanelContainer.new()
	var bs := _flat_style(Color(accent.darkened(0.82), 0.98), 12.0)
	bs.border_color = accent.darkened(0.3)
	bs.set_border_width_all(1)
	bs.border_width_top = 3
	bs.set_corner_radius_all(4)
	banner.add_theme_stylebox_override("panel", bs)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 0)
	bv.add_child(_outlined(_label(GameData.player_name, 24, Color(0.98, 0.88, 0.62))))
	var title := player.title_text()
	if title != "":
		bv.add_child(_label("« %s »" % title, 13, Color(0.95, 0.8, 0.55)))
	bv.add_child(_label("%s · %s" % [hero_info.get("name", ""), hero_info.get("role", "")], 14, accent.lightened(0.25)))
	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 8)
	lv_row.add_child(_outlined(_label("Niveau %d" % player.level, 18, TEXT)))
	var xp := ProgressBar.new()
	xp.show_percentage = false
	xp.custom_minimum_size = Vector2(0, 10)
	xp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp.max_value = maxf(1.0, player.xp_needed())
	xp.value = player.xp
	xp.add_theme_stylebox_override("background", _flat_style(Color(0.03, 0.03, 0.03)))
	xp.add_theme_stylebox_override("fill", _flat_style(Color(0.62, 0.45, 0.95)))
	lv_row.add_child(xp)
	bv.add_child(lv_row)
	banner.add_child(bv)
	left.add_child(banner)
	left.add_child(_section_title("Statistiques"))
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 8)
	stats.add_theme_constant_override("v_separation", 6)
	var entries := [
		["♥", "Vie", "%d" % roundi(player.health.max_health), Color(1.0, 0.42, 0.36)],
		["◆", "Mana", "%d" % roundi(player.max_mana), Color(0.42, 0.56, 1.0)],
		["⚔", "Dégâts", "%d" % roundi(player.get_damage()), Color(0.95, 0.72, 0.38)],
		["✦", "Critique", "%d %%" % roundi(player.crit_chance() * 100.0), Color(1.0, 0.86, 0.4)],
		["✸", "Dégâts critiques", "×%s" % String.num(player.crit_multiplier(), 2), Color(1.0, 0.6, 0.3)],
		["≫", "Vitesse d'attaque", "%d %%" % roundi(player.attack_speed() * 100.0), Color(0.5, 0.95, 0.8)],
		["⛨", "Réduction", "%d %%" % roundi(player.passive("dr") * 100.0), Color(0.6, 0.75, 0.9)],
		["➶", "Vitesse", String.num(player.move_speed * player.speed_multiplier(), 1), Color(0.75, 0.9, 0.6)],
	]
	for e in entries:
		stats.add_child(_stat_tile(e[0], e[1], e[2], e[3]))
	left.add_child(stats)
	left.add_child(_section_title("Passifs de classe"))
	for passive in ClassData.PASSIVES.get(GameData.selected_hero, []):
		var card := PanelContainer.new()
		var cs := _flat_style(Color(0.1, 0.085, 0.07, 0.96), 7.0)
		cs.border_color = GOLD_DARK
		cs.border_width_left = 3
		cs.set_corner_radius_all(3)
		card.add_theme_stylebox_override("panel", cs)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 0)
		pv.add_child(_label("✦ " + passive["name"], 14, GOLD))
		var d := _wrap_label(passive["desc"], 12, TEXT_DIM)
		d.custom_minimum_size.x = 300
		pv.add_child(d)
		card.add_child(pv)
		left.add_child(card)
	_char_body.add_child(left)
	# --- Colonne des compétences
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	right_scroll.add_child(right)
	right.add_child(_section_title("Attaques"))
	var basics := HBoxContainer.new()
	basics.add_theme_constant_override("separation", 8)
	var basic: Dictionary = ClassData.basic(GameData.selected_hero)
	basics.add_child(_skill_card({"name": basic["name"], "desc": basic["desc"], "glyph": "sword", "color": accent,
		"cooldown": basic["cooldown"], "mana": 0.0}, "Clic", "Attaque de base", true, true, Callable()))
	var rmb_id: String = ClassData.kit(GameData.selected_hero)["rmb"]
	basics.add_child(_skill_card(ClassData.SKILLS[rmb_id], "Droit", "Clic droit", true, true, Callable(), rmb_id))
	right.add_child(basics)
	for slot in 3:
		var key: String = ClassData.SKILL_KEYS[slot].to_upper()
		right.add_child(_section_title("Emplacement %s · choisis une compétence" % key))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var options := ClassData.slot_options(GameData.selected_hero, slot)
		for option in 2:
			var unlock: int = 1 if option == 0 else ClassData.ALT_UNLOCK[slot]
			var s := slot
			var o := option
			row.add_child(_skill_card(ClassData.SKILLS[options[option]], key, "Variante %s" % ("A" if option == 0 else "B"),
				player.skill_choice[slot] == option, player.level >= unlock, func():
					if player.choose_skill(s, o):
						Sfx.play("equip"), options[option], unlock))
		right.add_child(row)
	right.add_child(_label("Clic sur une variante pour l'équiper · la barre d'action se met à jour tout de suite", 12, TEXT_DIM))
	_char_body.add_child(right_scroll)


func _stat_tile(glyph: String, name: String, value: String, color: Color) -> PanelContainer:
	var tile := PanelContainer.new()
	var st := _flat_style(Color(0.085, 0.075, 0.068, 0.96), 6.0)
	st.border_color = Color(color, 0.35)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	tile.add_theme_stylebox_override("panel", st)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var g := _label(glyph, 18, color)
	g.custom_minimum_size.x = 20
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(g)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	v.add_child(_label(name, 11, TEXT_DIM))
	v.add_child(_label(value, 16, TEXT))
	h.add_child(v)
	tile.add_child(h)
	return tile


## Carte d'une compétence : icône, touche, nom, coût, recharge, description et état.
func _skill_card(skill: Dictionary, key: String, tag: String, equipped: bool, unlocked: bool, on_pick: Callable,
		skill_id := "", unlock := 1) -> PanelContainer:
	var color: Color = skill.get("color", GOLD)
	var card := PanelContainer.new()
	var st := _flat_style(Color(0.15, 0.12, 0.08, 0.98) if equipped else Color(0.075, 0.068, 0.062, 0.96), 9.0)
	st.border_color = GOLD if equipped else Color(0.28, 0.24, 0.19)
	st.set_border_width_all(2 if equipped else 1)
	st.set_corner_radius_all(5)
	if equipped:
		st.shadow_color = Color(GOLD, 0.18)
		st.shadow_size = 6
	card.add_theme_stylebox_override("panel", st)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(320, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var icon_box := VBoxContainer.new()
	icon_box.add_theme_constant_override("separation", 2)
	var icon := SkillIcon.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.setup(skill.get("glyph", "sword"), color)
	icon.set_dimmed(not unlocked)
	icon_box.add_child(icon)
	var k := _outlined(_label(key, 13, GOLD))
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_box.add_child(k)
	h.add_child(icon_box)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	var n := _label(skill["name"], 16, color.lightened(0.35) if unlocked else TEXT_DIM)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n)
	top.add_child(_label(tag, 11, TEXT_DIM))
	v.add_child(top)
	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 10)
	if float(skill.get("mana", 0.0)) > 0.0:
		meta.add_child(_label("◆ %d mana" % roundi(skill["mana"]), 12, Color(0.55, 0.7, 1.0)))
	var cd := float(skill.get("cooldown", 0.0))
	if skill_id != "":
		cd = player.skill_max_cooldown(skill_id)
	meta.add_child(_label("⟳ %s s" % String.num(cd, 1).trim_suffix(".0"), 12, Color(0.8, 0.78, 0.7)))
	v.add_child(meta)
	var d := _wrap_label(skill["desc"], 12, Color(0.8, 0.76, 0.68))
	d.custom_minimum_size.x = 220
	v.add_child(d)
	if on_pick.is_valid():
		if equipped:
			v.add_child(_pill("✔ équipée", GOOD))
		elif not unlocked:
			v.add_child(_pill("🔒 niveau %d" % unlock, Color(0.9, 0.5, 0.42)))
		else:
			var b := _button("Équiper", on_pick, Vector2(110, 30), true)
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			v.add_child(b)
	h.add_child(v)
	card.add_child(h)
	return card


# --- À terre : compte à rebours avant de se relever ; immunité ensuite ---------------------

var _down_panel: PanelContainer
var _down_title: Label
var _down_sub: Label
var _down_bar: ProgressBar


func _build_down_overlay() -> void:
	_down_panel = PanelContainer.new()
	var st := _flat_style(Color(0.06, 0.04, 0.04, 0.82), 14.0)
	st.border_color = Color(0.75, 0.3, 0.25)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	_down_panel.add_theme_stylebox_override("panel", st)
	_down_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_down_panel.offset_left = -190
	_down_panel.offset_right = 190
	_down_panel.offset_top = 250
	_down_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_down_title = _outlined(_label("À TERRE", 28, Color(1.0, 0.55, 0.45)))
	_down_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_down_title)
	_down_sub = _label("", 14, TEXT)
	_down_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_down_sub)
	_down_bar = ProgressBar.new()
	_down_bar.show_percentage = false
	_down_bar.custom_minimum_size = Vector2(0, 8)
	_down_bar.max_value = 1.0
	_down_bar.step = 0.001
	_down_bar.add_theme_stylebox_override("background", _flat_style(Color(0.03, 0.03, 0.03)))
	_down_bar.add_theme_stylebox_override("fill", _flat_style(Color(1.0, 0.82, 0.4)))
	v.add_child(_down_bar)
	_down_panel.add_child(v)
	_down_panel.visible = false
	root.add_child(_down_panel)


func _update_down_overlay() -> void:
	if _down_panel == null:
		_build_down_overlay()
	if player.is_dead() and player.down_time_left() > 0.0:
		_down_panel.visible = true
		var left := player.down_time_left()
		_down_title.text = "À TERRE"
		_down_title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
		_down_sub.text = "Tu te relèves dans %.1f s · ta vie remonte" % left
		_down_bar.visible = true
		_down_bar.value = 1.0 - left / player.down_duration()
	elif player.is_immune():
		_down_panel.visible = true
		_down_title.text = "IMMUNISÉ"
		_down_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
		_down_sub.text = "Les ennemis t'ignorent jusqu'à ta prochaine attaque"
		_down_bar.visible = false
	else:
		_down_panel.visible = false
