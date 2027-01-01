class_name HudController
extends CanvasLayer

var _game_manager: Node = null
var _wizard: WizardController = null

var _hp_bar: ProgressBar
var _mana_bar: ProgressBar
var _hp_label: Label
var _mana_label: Label
var _mana_rate_label: Label
var _souls_label: Label
var _army_label: Label
var _manahoars_label: Label
var _fountains_label: Label
var _enemy_altar_bar: ProgressBar
var _enemy_altar_label: Label
var _ghost_banner: PanelContainer
var _ghost_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0

var _joystick: TouchJoystick
var _order_buttons: Dictionary = {}
var _harvest_btn: Button
var _summon_btn: Button
var _manahoar_btn: Button
var _bolt_btn: Button
var _fireball_btn: Button

var _help_panel: PanelContainer
var _end_overlay: Control
var _end_title: Label
var _end_subtitle: Label

var _cam_touch_index: int = -1
var _cam_mouse_dragging: bool = false


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.visible = false

	if _wizard != null and _joystick != null:
		_wizard.touch_move_input = _joystick.output_vector


func connect_game_manager(gm: Node) -> void:
	_game_manager = gm
	if gm.has_signal("objectives_changed") and not gm.is_connected("objectives_changed", _on_objectives_changed):
		gm.connect("objectives_changed", _on_objectives_changed)
	if gm.has_signal("match_state_changed") and not gm.is_connected("match_state_changed", _on_match_state_changed):
		gm.connect("match_state_changed", _on_match_state_changed)
	if gm.has_signal("status_message") and not gm.is_connected("status_message", _on_feedback_message):
		gm.connect("status_message", _on_feedback_message)


func connect_wizard(wiz: WizardController) -> void:
	_wizard = wiz
	if not wiz.stats_changed.is_connected(_on_wizard_stats_changed):
		wiz.stats_changed.connect(_on_wizard_stats_changed)
	if not wiz.order_changed.is_connected(_on_order_changed):
		wiz.order_changed.connect(_on_order_changed)
	if not wiz.feedback_message.is_connected(_on_feedback_message):
		wiz.feedback_message.connect(_on_feedback_message)
	_on_order_changed(wiz.current_order)
	wiz.emit_stats()


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Full-screen camera drag layer behind interactive HUD buttons
	var cam_area := Control.new()
	cam_area.name = "CameraTouchArea"
	cam_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	cam_area.mouse_filter = Control.MOUSE_FILTER_PASS
	cam_area.focus_mode = Control.FOCUS_NONE
	cam_area.gui_input.connect(_on_camera_area_input)
	root.add_child(cam_area)

	# Top bar: player vitals (left), enemy altar (center-right), utility buttons (right)
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 12)
	top_margin.add_theme_constant_override("margin_right", 12)
	top_margin.add_theme_constant_override("margin_top", 10)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_margin)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 10)
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_hbox)

	# Player Vitals Card
	var vitals_card := _make_panel(Color(0.08, 0.11, 0.16, 0.78))
	top_hbox.add_child(vitals_card)
	var vitals_vbox := VBoxContainer.new()
	vitals_vbox.add_theme_constant_override("separation", 3)
	vitals_card.add_child(vitals_vbox)

	var hp_row := _make_bar_row("HP", Color(0.24, 0.78, 0.44), 150.0)
	_hp_bar = hp_row["bar"]
	_hp_label = hp_row["label"]
	vitals_vbox.add_child(hp_row["container"])

	var mp_row := _make_bar_row("MP", Color(0.24, 0.68, 1.0), 150.0)
	_mana_bar = mp_row["bar"]
	_mana_label = mp_row["label"]
	vitals_vbox.add_child(mp_row["container"])

	_mana_rate_label = _make_badge_label("+0.0/s • No Mana Source", Color(0.76, 0.80, 0.86))
	_mana_rate_label.add_theme_font_size_override("font_size", 11)
	vitals_vbox.add_child(_mana_rate_label)

	var stats_line := HBoxContainer.new()
	stats_line.add_theme_constant_override("separation", 9)
	vitals_vbox.add_child(stats_line)
	_souls_label = _make_badge_label("Souls: 3", GameConstants.COLOR_SOUL)
	_army_label = _make_badge_label("Army: 0", GameConstants.COLOR_PLAYER_BRIGHT)
	_manahoars_label = _make_badge_label("Mnh: 0", GameConstants.COLOR_MANAHOAR)
	_fountains_label = _make_badge_label("Fnt: 0/3", GameConstants.COLOR_MANA)
	stats_line.add_child(_souls_label)
	stats_line.add_child(_army_label)
	stats_line.add_child(_manahoars_label)
	stats_line.add_child(_fountains_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(spacer)

	# Enemy Altar Card
	var altar_card := _make_panel(Color(0.14, 0.08, 0.10, 0.78))
	top_hbox.add_child(altar_card)
	var altar_vbox := VBoxContainer.new()
	altar_vbox.add_theme_constant_override("separation", 3)
	altar_card.add_child(altar_vbox)
	var altar_title := _make_badge_label("ENEMY ALTAR", GameConstants.COLOR_ENEMY_BRIGHT)
	altar_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	altar_vbox.add_child(altar_title)
	var altar_row := _make_bar_row("", GameConstants.COLOR_ENEMY, 130.0)
	_enemy_altar_bar = altar_row["bar"]
	_enemy_altar_label = altar_row["label"]
	altar_vbox.add_child(altar_row["container"])

	# Help & Reset buttons
	var help_btn := _make_action_button("?", Color(0.28, 0.34, 0.44, 0.9), Vector2(44, 44))
	help_btn.pressed.connect(func() -> void: _help_panel.visible = not _help_panel.visible)
	top_hbox.add_child(help_btn)

	var reset_btn := _make_action_button("RST", Color(0.32, 0.36, 0.46, 0.9), Vector2(52, 44))
	reset_btn.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("restart_match")
	)
	top_hbox.add_child(reset_btn)

	# Toast message banner
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_label.offset_top = 112
	_toast_label.offset_bottom = 144
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	_toast_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	_toast_label.add_theme_constant_override("outline_size", 5)
	_toast_label.visible = false
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast_label)

	# Ghost Form resurrection banner
	_ghost_banner = _make_panel(Color(0.06, 0.24, 0.34, 0.88))
	_ghost_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_ghost_banner.offset_left = 16
	_ghost_banner.offset_right = -16
	_ghost_banner.offset_top = 148
	_ghost_banner.offset_bottom = 192
	_ghost_banner.visible = false
	_ghost_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_ghost_banner)

	_ghost_label = _make_badge_label("GHOST FORM — Run to a Mana Source to Revive (0%)", GameConstants.COLOR_MANA)
	_ghost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ghost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ghost_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ghost_label.add_theme_font_size_override("font_size", 14)
	_ghost_banner.add_child(_ghost_label)

	# Bottom-left virtual joystick
	_joystick = TouchJoystick.new()
	_joystick.name = "TouchJoystick"
	_joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick.offset_left = 18
	_joystick.offset_right = 166
	_joystick.offset_top = -168
	_joystick.offset_bottom = -20
	root.add_child(_joystick)

	# Army Order strip (bottom-center)
	var orders_hbox := HBoxContainer.new()
	orders_hbox.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	orders_hbox.offset_top = -66
	orders_hbox.offset_bottom = -16
	orders_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	orders_hbox.add_theme_constant_override("separation", 8)
	orders_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(orders_hbox)

	var order_specs: Array[Dictionary] = [
		{"id": GameConstants.ArmyOrder.FOLLOW, "label": "FOLLOW"},
		{"id": GameConstants.ArmyOrder.ATTACK, "label": "ATTACK"},
		{"id": GameConstants.ArmyOrder.GUARD, "label": "GUARD"},
	]
	for spec in order_specs:
		var oid: int = int(spec["id"])
		var btn := _make_action_button(String(spec["label"]), Color(0.18, 0.24, 0.34, 0.9), Vector2(84, 46))
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void:
			if _wizard != null:
				_wizard.set_army_order(oid)
		)
		orders_hbox.add_child(btn)
		_order_buttons[oid] = btn

	# Bottom-right Action / Spell Grid (3x2 touch buttons)
	var actions_grid := GridContainer.new()
	actions_grid.columns = 3
	actions_grid.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	actions_grid.offset_left = -268
	actions_grid.offset_right = -16
	actions_grid.offset_top = -176
	actions_grid.offset_bottom = -20
	actions_grid.add_theme_constant_override("h_separation", 8)
	actions_grid.add_theme_constant_override("v_separation", 8)
	actions_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(actions_grid)

	_fireball_btn = _make_action_button("NOVA\n25 MP", Color(0.84, 0.38, 0.14, 0.92), Vector2(78, 72))
	_fireball_btn.add_theme_font_size_override("font_size", 12)
	_fireball_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.cast_fireball()
	)
	actions_grid.add_child(_fireball_btn)

	_bolt_btn = _make_action_button("BOLT\n10 MP", Color(0.18, 0.56, 0.92, 0.92), Vector2(78, 72))
	_bolt_btn.add_theme_font_size_override("font_size", 12)
	_bolt_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.cast_arcane_bolt()
	)
	actions_grid.add_child(_bolt_btn)

	_manahoar_btn = _make_action_button("MANAHOAR\n1M 1S", Color(0.14, 0.68, 0.72, 0.92), Vector2(78, 72))
	_manahoar_btn.add_theme_font_size_override("font_size", 11)
	_manahoar_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.summon_manahoar()
	)
	actions_grid.add_child(_manahoar_btn)

	_harvest_btn = _make_action_button("HARVEST\nSOUL", Color(0.76, 0.62, 0.16, 0.92), Vector2(78, 72))
	_harvest_btn.add_theme_font_size_override("font_size", 12)
	_harvest_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.harvest_nearest_soul()
	)
	actions_grid.add_child(_harvest_btn)

	_summon_btn = _make_action_button("WARRIOR\n30M 1S", Color(0.24, 0.68, 0.46, 0.92), Vector2(78, 72))
	_summon_btn.add_theme_font_size_override("font_size", 12)
	_summon_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.summon_creature()
	)
	actions_grid.add_child(_summon_btn)

	# Controls Help Panel (toggled with ?)
	_help_panel = _make_panel(Color(0.07, 0.10, 0.15, 0.94))
	_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	_help_panel.offset_left = -220
	_help_panel.offset_right = 220
	_help_panel.offset_top = -170
	_help_panel.offset_bottom = 170
	_help_panel.visible = false
	root.add_child(_help_panel)

	var help_vbox := VBoxContainer.new()
	help_vbox.add_theme_constant_override("separation", 8)
	_help_panel.add_child(help_vbox)

	var help_title := _make_badge_label("SACRIFICE — CONTROLS & MANA", GameConstants.COLOR_PLAYER_BRIGHT)
	help_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_title.add_theme_font_size_override("font_size", 18)
	help_vbox.add_child(help_title)

	var help_text := Label.new()
	help_text.text = "MANA SOURCES (no open-field regen):\n• Altar: +2.5/s (safe home fallback)\n• Exposed Fountain: +4.0/s (shared neutral)\n• Constructed Manalith: +12.0/s (capture, 180 HP)\n• Manahoar (1M 1S, unarmed): 1.6 × units × Manaliths/s\n\nGHOST FORM:\n• When slain with Altar intact, you become a Ghost.\n• Move to Altar, Fountain, Manalith, or Manahoar\n  and fill Mana to 100% to revive on the spot.\n\nCONTROLS:\n• WASD / Left stick: Move | Q/E or Right-drag: Camera\n• 1/Click Bolt | 2 Nova | 3 Warrior | 4/F Harvest\n• 5/R Manahoar | Z Follow | X Attack | C Guard"
	help_text.add_theme_font_size_override("font_size", 12)
	help_text.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	help_vbox.add_child(help_text)

	var close_btn := _make_action_button("CLOSE", Color(0.24, 0.56, 0.88, 0.95), Vector2(100, 38))
	close_btn.pressed.connect(func() -> void: _help_panel.visible = false)
	help_vbox.add_child(close_btn)

	# Victory / Defeat overlay
	_end_overlay = ColorRect.new()
	(_end_overlay as ColorRect).color = Color(0.05, 0.07, 0.12, 0.78)
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.visible = false
	root.add_child(_end_overlay)

	var end_vbox := VBoxContainer.new()
	end_vbox.set_anchors_preset(Control.PRESET_CENTER)
	end_vbox.offset_left = -180
	end_vbox.offset_right = 180
	end_vbox.offset_top = -90
	end_vbox.offset_bottom = 90
	end_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	end_vbox.add_theme_constant_override("separation", 14)
	_end_overlay.add_child(end_vbox)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 38)
	end_vbox.add_child(_end_title)

	_end_subtitle = Label.new()
	_end_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_subtitle.add_theme_font_size_override("font_size", 16)
	end_vbox.add_child(_end_subtitle)

	var play_again := _make_action_button("PLAY AGAIN", Color(0.22, 0.62, 0.96, 0.96), Vector2(180, 52))
	play_again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play_again.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("restart_match")
	)
	end_vbox.add_child(play_again)


func _on_camera_area_input(event: InputEvent) -> void:
	if _wizard == null:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _cam_touch_index == -1:
			_cam_touch_index = st.index
		elif not st.pressed and st.index == _cam_touch_index:
			_cam_touch_index = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _cam_touch_index:
			_wizard.add_camera_drag(sd.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_cam_mouse_dragging = mb.pressed
	elif event is InputEventMouseMotion and _cam_mouse_dragging:
		var mm := event as InputEventMouseMotion
		_wizard.add_camera_drag(mm.relative)


func _on_wizard_stats_changed(
	hp: float,
	max_hp: float,
	mana: float,
	max_mana: float,
	mana_regen_rate: float,
	mana_source: String,
	souls: int,
	army_count: int,
	manahoar_count: int,
	soul_in_range: bool,
	is_ghost: bool
) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_label.text = "GHOST" if is_ghost else "%d" % int(round(hp))

	_mana_bar.max_value = max_mana
	_mana_bar.value = mana
	_mana_label.text = "%d" % int(round(mana))

	if _mana_rate_label != null:
		_mana_rate_label.text = "+%.1f/s • %s" % [mana_regen_rate, mana_source]
		var rate_col := GameConstants.COLOR_MANA if mana_regen_rate > 0.0 else Color(0.86, 0.72, 0.44)
		_mana_rate_label.add_theme_color_override("font_color", rate_col)

	_souls_label.text = "Souls: %d" % souls
	_army_label.text = "Army: %d" % army_count
	if _manahoars_label != null:
		_manahoars_label.text = "Mnh: %d" % manahoar_count

	if _ghost_banner != null and _ghost_label != null:
		_ghost_banner.visible = is_ghost
		if is_ghost:
			var pct: int = int(round(clampf(mana / maxf(max_mana, 1.0), 0.0, 1.0) * 100.0))
			if mana_regen_rate > 0.0:
				_ghost_label.text = "GHOST FORM — Recharging at %s (%d%%)" % [mana_source, pct]
			else:
				_ghost_label.text = "GHOST FORM — Run to a Mana Source to Revive (%d%%)" % pct

	if _bolt_btn != null:
		_set_button_color(_bolt_btn, Color(0.18, 0.56, 0.92, 0.92) if (not is_ghost and mana >= GameConstants.BOLT_MANA_COST) else Color(0.20, 0.28, 0.38, 0.65))
	if _fireball_btn != null:
		_set_button_color(_fireball_btn, Color(0.84, 0.38, 0.14, 0.92) if (not is_ghost and mana >= GameConstants.FIREBALL_MANA_COST) else Color(0.36, 0.24, 0.18, 0.65))
	if _harvest_btn != null:
		var h_col := Color(0.98, 0.80, 0.22, 0.98) if (not is_ghost and soul_in_range) else Color(0.46, 0.40, 0.22, 0.65 if is_ghost else 0.82)
		_set_button_color(_harvest_btn, h_col)
	if _summon_btn != null:
		var can_summon: bool = (not is_ghost) and souls >= GameConstants.SUMMON_SOUL_COST and mana >= GameConstants.SUMMON_MANA_COST
		_set_button_color(_summon_btn, Color(0.24, 0.72, 0.46, 0.95) if can_summon else Color(0.22, 0.34, 0.30, 0.65 if is_ghost else 0.80))
	if _manahoar_btn != null:
		var can_mnh: bool = (not is_ghost) and souls >= GameConstants.MANAHOAR_SOUL_COST and mana >= GameConstants.MANAHOAR_MANA_COST
		_set_button_color(_manahoar_btn, Color(0.14, 0.72, 0.76, 0.95) if can_mnh else Color(0.18, 0.30, 0.34, 0.65 if is_ghost else 0.80))


func _on_objectives_changed(
	player_fountains: int,
	total_fountains: int,
	_player_altar_hp: float,
	enemy_altar_hp: float,
	altar_max_hp: float
) -> void:
	_fountains_label.text = "Fnt: %d/%d" % [player_fountains, total_fountains]
	_enemy_altar_bar.max_value = altar_max_hp
	_enemy_altar_bar.value = enemy_altar_hp
	_enemy_altar_label.text = "%d" % int(round(enemy_altar_hp))


func _on_order_changed(order: int) -> void:
	for oid_variant in _order_buttons.keys():
		var oid: int = int(oid_variant)
		var btn := _order_buttons[oid] as Button
		if btn == null:
			continue
		if oid == order:
			var col := GameConstants.COLOR_PLAYER
			if oid == GameConstants.ArmyOrder.ATTACK:
				col = Color(0.94, 0.48, 0.16)
			elif oid == GameConstants.ArmyOrder.GUARD:
				col = Color(0.24, 0.78, 0.46)
			_set_button_color(btn, Color(col.r, col.g, col.b, 0.96))
		else:
			_set_button_color(btn, Color(0.18, 0.22, 0.30, 0.84))


func _on_match_state_changed(state: int) -> void:
	if _end_overlay == null:
		return
	if state == GameConstants.MatchState.PLAYING:
		_end_overlay.visible = false
	elif state == GameConstants.MatchState.VICTORY:
		_end_overlay.visible = true
		_end_title.text = "VICTORY!"
		_end_title.add_theme_color_override("font_color", GameConstants.COLOR_SOUL)
		_end_subtitle.text = "You shattered the Enemy Altar."
	elif state == GameConstants.MatchState.DEFEAT:
		_end_overlay.visible = true
		_end_title.text = "DEFEAT"
		_end_title.add_theme_color_override("font_color", GameConstants.COLOR_ENEMY_BRIGHT)
		_end_subtitle.text = "Your Altar has fallen."


func _on_feedback_message(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.visible = true
	_toast_timer = 2.6


func _make_panel(bg_color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func _make_bar_row(prefix: String, fill_color: Color, width: float) -> Dictionary:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)

	if prefix != "":
		var pl := Label.new()
		pl.text = prefix
		pl.custom_minimum_size = Vector2(26, 0)
		pl.add_theme_font_size_override("font_size", 12)
		pl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
		hbox.add_child(pl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, 16)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.09, 0.9)
	bg.corner_radius_top_left = 5
	bg.corner_radius_top_right = 5
	bg.corner_radius_bottom_left = 5
	bg.corner_radius_bottom_right = 5
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.corner_radius_top_left = 5
	fg.corner_radius_top_right = 5
	fg.corner_radius_bottom_left = 5
	fg.corner_radius_bottom_right = 5
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	hbox.add_child(bar)

	var val_label := Label.new()
	val_label.custom_minimum_size = Vector2(44, 0)
	val_label.add_theme_font_size_override("font_size", 12)
	val_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99))
	hbox.add_child(val_label)

	return {"container": hbox, "bar": bar, "label": val_label}


func _make_badge_label(text: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_action_button(text: String, bg_color: Color, min_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = min_size
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color.WHITE)
	_set_button_color(btn, bg_color)
	return btn


func _set_button_color(btn: Button, bg_color: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_color
	normal.border_width_left = 2
	normal.border_width_right = 2
	normal.border_width_top = 2
	normal.border_width_bottom = 2
	normal.border_color = Color(1.0, 1.0, 1.0, 0.35)
	normal.corner_radius_top_left = 12
	normal.corner_radius_top_right = 12
	normal.corner_radius_bottom_left = 12
	normal.corner_radius_bottom_right = 12

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_color.lightened(0.18)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("pressed", pressed)
