class_name HudController
extends CanvasLayer

var _wizard: WizardController = null
var _game_manager: Node = null

var _god_badge_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _mana_bar: ProgressBar
var _mana_label: Label
var _mana_rate_label: Label
var _souls_label: Label
var _army_label: Label
var _manahoars_label: Label
var _fountains_label: Label
var _enemy_altar_bar: ProgressBar
var _enemy_altar_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0
var _ghost_banner: PanelContainer
var _ghost_label: Label

# Active casting progress bar
var _cast_panel: PanelContainer
var _cast_bar: ProgressBar
var _cast_label: Label
var _cast_cancel_btn: Button

var _joystick: TouchJoystick
var _cam_touch_index: int = -1
var _cam_mouse_dragging: bool = false

const TAB_COLOR_UNITS_ACTIVE := Color(0.22, 0.62, 0.44, 0.96)
const TAB_COLOR_UNITS_INACTIVE := Color(0.15, 0.36, 0.27, 0.88)
const TAB_COLOR_SPELLS_ACTIVE := Color(0.22, 0.48, 0.86, 0.96)
const TAB_COLOR_SPELLS_INACTIVE := Color(0.15, 0.27, 0.48, 0.88)
const TAB_COLOR_ORDERS_ACTIVE := Color(0.88, 0.48, 0.16, 0.96)
const TAB_COLOR_ORDERS_INACTIVE := Color(0.46, 0.27, 0.13, 0.88)

var focus_mode_enabled: bool = false
var is_fullscreen: bool = false
var _top_margin: MarginContainer
var _focus_guard_rect: Panel
var _fullscreen_btn: Button
var _focus_btn: Button
var _strategic_btn: Button
var _strategic_overlay: StrategicOverlay
var _strategic_bar: PanelContainer
var _strat_mode_btn: Button
var _strat_zoom_out_btn: Button
var _strat_zoom_in_btn: Button
var _strat_center_btn: Button
var _strat_fullmap_btn: Button
var _strat_touches: Dictionary = {}
var _strat_tap_start: Vector2 = Vector2.ZERO
var _strat_tap_moved: bool = false
var _strat_mouse_panning: bool = false
var _actions_grid: GridContainer
var _fs_sync_timer: float = 0.0

var _cast_btn: Button
var _heal_btn: Button
var _summon_btn: Button
var _harvest_btn: Button
var _manahoar_btn: Button
var _special_btn: Button
var _order_buttons: Dictionary = {}

# Collapsible 3-Tab Spellbook Strip
var _spellbook_panel: PanelContainer
var _spellbook_scroll: ScrollContainer
var _spellbook_row: HBoxContainer
var _spellbook_stat_label: Label
var _tab_creatures_btn: Button
var _tab_spells_btn: Button
var _tab_orders_btn: Button
var _tab_toggle_btn: Button
var _spellbook_mode: int = 0 # 0 = Creatures, 1 = Spells, 2 = Army Orders
var _spellbook_open: bool = true
var _spellbook_refresh_timer: float = 0.0

var _god_select_overlay: Control
var _help_panel: PanelContainer
var _end_overlay: Control
var _end_title: Label
var _end_subtitle: Label


func _ready() -> void:
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_F11 or (ke.keycode == KEY_ENTER and ke.alt_pressed)):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_spellbook_tab"):
		_spellbook_mode = (_spellbook_mode + 1) % 3
		_spellbook_open = true
		_refresh_spellbook()


func _process(delta: float) -> void:
	if _wizard != null and _joystick != null:
		_wizard.touch_move_input = _joystick.output_vector
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	if _wizard != null and _cast_panel != null:
		var casting: bool = _wizard.is_casting()
		_cast_panel.visible = casting and not _wizard.is_ghost and not _wizard.is_dead
		if _cast_panel.visible:
			_update_cast_bar_ui(
				_wizard.cast_display_name,
				_wizard.cast_elapsed,
				_wizard.cast_duration,
				_wizard.cast_is_stationary,
				_wizard.cast_color
			)
	if _wizard != null and _spellbook_open:
		_spellbook_refresh_timer += delta
		if _spellbook_refresh_timer >= 0.25:
			_spellbook_refresh_timer = 0.0
			_update_action_button_states()
	if OS.has_feature("web"):
		_fs_sync_timer += delta
		if _fs_sync_timer >= 0.4:
			_fs_sync_timer = 0.0
			var web_fs := bool(JavaScriptBridge.eval("Boolean(window.__sacrificeFullscreen && window.__sacrificeFullscreen.isFullscreen());"))
			if web_fs != is_fullscreen:
				is_fullscreen = web_fs
				_update_fullscreen_btn_ui()
			var web_focus := bool(JavaScriptBridge.eval("Boolean(window.__sacrificeFullscreen && window.__sacrificeFullscreen.isFocusActive());"))
			if web_focus != focus_mode_enabled:
				_apply_focus_ui_state(web_focus)


func connect_game_manager(gm: Node) -> void:
	_game_manager = gm
	if _strategic_overlay != null:
		_strategic_overlay.game_manager = gm
	if gm.has_signal("objectives_changed") and not gm.is_connected("objectives_changed", _on_objectives_changed):
		gm.connect("objectives_changed", _on_objectives_changed)
	if gm.has_signal("match_state_changed") and not gm.is_connected("match_state_changed", _on_match_state_changed):
		gm.connect("match_state_changed", _on_match_state_changed)
	if gm.has_signal("status_message") and not gm.is_connected("status_message", _on_feedback_message):
		gm.connect("status_message", _on_feedback_message)
	if gm.get("match_state") != null:
		_on_match_state_changed(int(gm.get("match_state")))


func connect_wizard(wiz: WizardController) -> void:
	_wizard = wiz
	if _strategic_overlay != null:
		_strategic_overlay.wizard = wiz
	if not wiz.stats_changed.is_connected(_on_wizard_stats_changed):
		wiz.stats_changed.connect(_on_wizard_stats_changed)
	if not wiz.order_changed.is_connected(_on_order_changed):
		wiz.order_changed.connect(_on_order_changed)
	if not wiz.feedback_message.is_connected(_on_feedback_message):
		wiz.feedback_message.connect(_on_feedback_message)
	if not wiz.spellbook_changed.is_connected(_refresh_spellbook):
		wiz.spellbook_changed.connect(_refresh_spellbook)
	if not wiz.casting_changed.is_connected(_on_casting_changed):
		wiz.casting_changed.connect(_on_casting_changed)
	if not wiz.camera_mode_changed.is_connected(_on_camera_mode_changed):
		wiz.camera_mode_changed.connect(_on_camera_mode_changed)
	if not wiz.strategic_tap_mode_changed.is_connected(_on_strategic_tap_mode_changed):
		wiz.strategic_tap_mode_changed.connect(_on_strategic_tap_mode_changed)
	if _god_badge_label != null:
		_god_badge_label.text = "%s • %s" % [String(wiz.god_id).to_upper(), GameConstants.god_wizard_class(wiz.god_id)]
		_god_badge_label.add_theme_color_override("font_color", GameConstants.god_accent_color(wiz.god_id))
	if _tab_spells_btn != null:
		_tab_spells_btn.text = "SPELLS\n%d" % wiz.available_spells.size()
	if _tab_creatures_btn != null:
		_tab_creatures_btn.text = "UNITS\n%d" % wiz.available_units.size()
	_on_order_changed(wiz.current_order)
	_on_camera_mode_changed(wiz.is_strategic_view)
	_on_strategic_tap_mode_changed(wiz.strategic_tap_mode)
	_refresh_spellbook()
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

	# Screen-projected 2D tactical overlay active only in Strategic View
	_strategic_overlay = StrategicOverlay.new()
	_strategic_overlay.name = "StrategicOverlay"
	_strategic_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_strategic_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strategic_overlay.visible = false
	_strategic_overlay.game_manager = _game_manager
	_strategic_overlay.wizard = _wizard
	root.add_child(_strategic_overlay)

	# Visual-only safe-edge exclusion frame shown while Focus Mode is active
	_focus_guard_rect = Panel.new()
	_focus_guard_rect.name = "FocusGuardRect"
	_focus_guard_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_focus_guard_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_guard_rect.visible = false
	var guard_style := StyleBoxFlat.new()
	guard_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	guard_style.border_width_left = 26
	guard_style.border_width_right = 26
	guard_style.border_width_bottom = 26
	guard_style.border_width_top = 12
	guard_style.border_color = Color(0.03, 0.05, 0.09, 0.36)
	_focus_guard_rect.add_theme_stylebox_override("panel", guard_style)
	root.add_child(_focus_guard_rect)

	# Top bar
	_top_margin = MarginContainer.new()
	_top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_margin.add_theme_constant_override("margin_left", 14)
	_top_margin.add_theme_constant_override("margin_right", 14)
	_top_margin.add_theme_constant_override("margin_top", 10)
	_top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_margin)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 8)
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_margin.add_child(top_hbox)

	# Player Vitals Card
	var vitals_card := _make_panel(Color(0.08, 0.11, 0.16, 0.82))
	top_hbox.add_child(vitals_card)
	var vitals_vbox := VBoxContainer.new()
	vitals_vbox.add_theme_constant_override("separation", 2)
	vitals_card.add_child(vitals_vbox)

	_god_badge_label = _make_badge_label("CHOOSE GOD", GameConstants.COLOR_SOUL)
	_god_badge_label.add_theme_font_size_override("font_size", 12)
	vitals_vbox.add_child(_god_badge_label)

	var hp_row := _make_bar_row("HP", Color(0.24, 0.78, 0.44), 140.0)
	_hp_bar = hp_row["bar"]
	_hp_label = hp_row["label"]
	vitals_vbox.add_child(hp_row["container"])

	var mp_row := _make_bar_row("MP", Color(0.24, 0.68, 1.0), 140.0)
	_mana_bar = mp_row["bar"]
	_mana_label = mp_row["label"]
	vitals_vbox.add_child(mp_row["container"])

	_mana_rate_label = _make_badge_label("+0.0/s • No Mana Source", Color(0.76, 0.80, 0.86))
	_mana_rate_label.add_theme_font_size_override("font_size", 11)
	vitals_vbox.add_child(_mana_rate_label)

	var stats_line := HBoxContainer.new()
	stats_line.add_theme_constant_override("separation", 8)
	vitals_vbox.add_child(stats_line)
	_souls_label = _make_badge_label("Souls: 5", GameConstants.COLOR_SOUL)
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
	var altar_card := _make_panel(Color(0.14, 0.08, 0.10, 0.82))
	top_hbox.add_child(altar_card)
	var altar_vbox := VBoxContainer.new()
	altar_vbox.add_theme_constant_override("separation", 3)
	altar_card.add_child(altar_vbox)
	var altar_title := _make_badge_label("ENEMY ALTAR", GameConstants.COLOR_ENEMY_BRIGHT)
	altar_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	altar_vbox.add_child(altar_title)
	var altar_row := _make_bar_row("", GameConstants.COLOR_ENEMY, 120.0)
	_enemy_altar_bar = altar_row["bar"]
	_enemy_altar_label = altar_row["label"]
	altar_vbox.add_child(altar_row["container"])

	# Strategic Top-Down Map toggle, Fullscreen Mode (native/desktop; web uses the top-center DOM button), Focus Mode, Switch God, Help & Reset buttons
	_strategic_btn = _make_action_button("MAP\n[M]", Color(0.20, 0.44, 0.56, 0.92), Vector2(62, 46))
	_strategic_btn.add_theme_font_size_override("font_size", 12)
	_strategic_btn.pressed.connect(toggle_strategic_view)
	top_hbox.add_child(_strategic_btn)

	_fullscreen_btn = _make_action_button("FULL", Color(0.20, 0.42, 0.62, 0.92), Vector2(66, 46))
	_fullscreen_btn.add_theme_font_size_override("font_size", 12)
	_fullscreen_btn.visible = not OS.has_feature("web")
	_fullscreen_btn.pressed.connect(toggle_fullscreen)
	top_hbox.add_child(_fullscreen_btn)

	_focus_btn = _make_action_button("FOCUS", Color(0.24, 0.34, 0.48, 0.92), Vector2(72, 46))
	_focus_btn.add_theme_font_size_override("font_size", 12)
	_focus_btn.pressed.connect(toggle_focus_mode)
	top_hbox.add_child(_focus_btn)

	var god_btn := _make_action_button("GOD", Color(0.42, 0.30, 0.56, 0.92), Vector2(56, 46))
	god_btn.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("open_god_selection")
	)
	top_hbox.add_child(god_btn)

	var help_btn := _make_action_button("?", Color(0.28, 0.34, 0.44, 0.92), Vector2(46, 46))
	help_btn.pressed.connect(func() -> void: _help_panel.visible = not _help_panel.visible)
	top_hbox.add_child(help_btn)

	var reset_btn := _make_action_button("RST", Color(0.32, 0.36, 0.46, 0.92), Vector2(56, 46))
	reset_btn.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("restart_match")
	)
	top_hbox.add_child(reset_btn)

	# Strategic View compact toolbar (shown while top-down strategic view is active)
	_strategic_bar = _make_panel(Color(0.06, 0.10, 0.16, 0.90))
	_strategic_bar.name = "StrategicToolbar"
	_strategic_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_strategic_bar.visible = false
	root.add_child(_strategic_bar)

	var strat_hbox := HBoxContainer.new()
	strat_hbox.add_theme_constant_override("separation", 6)
	_strategic_bar.add_child(strat_hbox)

	_strat_mode_btn = _make_action_button("TAP: MOVE", Color(0.16, 0.56, 0.72, 0.95), Vector2(96, 40))
	_strat_mode_btn.add_theme_font_size_override("font_size", 11)
	_strat_mode_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.cycle_strategic_tap_mode()
	)
	strat_hbox.add_child(_strat_mode_btn)

	_strat_zoom_out_btn = _make_action_button("-", Color(0.24, 0.32, 0.44, 0.92), Vector2(40, 40))
	_strat_zoom_out_btn.add_theme_font_size_override("font_size", 16)
	_strat_zoom_out_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.zoom_strategic_camera(16.0)
	)
	strat_hbox.add_child(_strat_zoom_out_btn)

	_strat_zoom_in_btn = _make_action_button("+", Color(0.24, 0.32, 0.44, 0.92), Vector2(40, 40))
	_strat_zoom_in_btn.add_theme_font_size_override("font_size", 16)
	_strat_zoom_in_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.zoom_strategic_camera(-16.0)
	)
	strat_hbox.add_child(_strat_zoom_in_btn)

	_strat_center_btn = _make_action_button("WIZ", Color(0.20, 0.48, 0.64, 0.92), Vector2(50, 40))
	_strat_center_btn.add_theme_font_size_override("font_size", 11)
	_strat_center_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.center_strategic_on_wizard()
	)
	strat_hbox.add_child(_strat_center_btn)

	_strat_fullmap_btn = _make_action_button("ALL", Color(0.26, 0.42, 0.62, 0.92), Vector2(50, 40))
	_strat_fullmap_btn.add_theme_font_size_override("font_size", 11)
	_strat_fullmap_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.frame_full_arena_strategic()
	)
	strat_hbox.add_child(_strat_fullmap_btn)

	# Toast message banner
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_label.offset_top = 122
	_toast_label.offset_bottom = 152
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 17)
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
	_ghost_banner.offset_top = 156
	_ghost_banner.offset_bottom = 198
	_ghost_banner.visible = false
	_ghost_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_ghost_banner)

	_ghost_label = _make_badge_label("GHOST FORM — Run to a Mana Source to Revive (0%)", GameConstants.COLOR_MANA)
	_ghost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ghost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ghost_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ghost_label.add_theme_font_size_override("font_size", 14)
	_ghost_banner.add_child(_ghost_label)

	# Active Casting Progress Bar (centered above spellbook strip)
	_cast_panel = _make_panel(Color(0.06, 0.09, 0.14, 0.92))
	_cast_panel.name = "CastProgressPanel"
	_cast_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cast_panel.visible = false
	root.add_child(_cast_panel)

	var cast_hbox := HBoxContainer.new()
	cast_hbox.add_theme_constant_override("separation", 8)
	_cast_panel.add_child(cast_hbox)

	var cast_vbox := VBoxContainer.new()
	cast_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cast_vbox.add_theme_constant_override("separation", 3)
	cast_hbox.add_child(cast_vbox)

	_cast_label = _make_badge_label("Casting...", GameConstants.COLOR_PLAYER_BRIGHT)
	_cast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cast_label.add_theme_font_size_override("font_size", 12)
	cast_vbox.add_child(_cast_label)

	_cast_bar = ProgressBar.new()
	_cast_bar.custom_minimum_size = Vector2(0, 14)
	_cast_bar.show_percentage = false
	var cbg := StyleBoxFlat.new()
	cbg.bg_color = Color(0.04, 0.05, 0.08, 0.92)
	cbg.corner_radius_top_left = 5
	cbg.corner_radius_top_right = 5
	cbg.corner_radius_bottom_left = 5
	cbg.corner_radius_bottom_right = 5
	var cfg := StyleBoxFlat.new()
	cfg.bg_color = GameConstants.COLOR_PLAYER_BRIGHT
	cfg.corner_radius_top_left = 5
	cfg.corner_radius_top_right = 5
	cfg.corner_radius_bottom_left = 5
	cfg.corner_radius_bottom_right = 5
	_cast_bar.add_theme_stylebox_override("background", cbg)
	_cast_bar.add_theme_stylebox_override("fill", cfg)
	cast_vbox.add_child(_cast_bar)

	_cast_cancel_btn = _make_action_button("X", Color(0.56, 0.22, 0.24, 0.92), Vector2(36, 32))
	_cast_cancel_btn.add_theme_font_size_override("font_size", 12)
	_cast_cancel_btn.pressed.connect(func() -> void:
		if _wizard != null and _wizard.is_casting():
			_wizard.cancel_cast(false)
	)
	cast_hbox.add_child(_cast_cancel_btn)

	# Bottom-left virtual joystick (sized & inset via _apply_layout_margins)
	_joystick = TouchJoystick.new()
	_joystick.name = "TouchJoystick"
	_joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	root.add_child(_joystick)

	# Collapsible 3-Tab Spellbook Strip (Units, Spells, Army Orders)
	_spellbook_panel = _make_panel(Color(0.07, 0.09, 0.14, 0.88))
	_spellbook_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	root.add_child(_spellbook_panel)

	var sb_vbox := VBoxContainer.new()
	sb_vbox.add_theme_constant_override("separation", 6)
	_spellbook_panel.add_child(sb_vbox)

	var sb_header := HBoxContainer.new()
	sb_header.add_theme_constant_override("separation", 8)
	sb_vbox.add_child(sb_header)

	_tab_creatures_btn = _make_action_button("UNITS\n11", TAB_COLOR_UNITS_ACTIVE, Vector2(54, 54))
	_tab_creatures_btn.add_theme_font_size_override("font_size", 11)
	_tab_creatures_btn.pressed.connect(func() -> void:
		_spellbook_mode = 0
		_spellbook_open = true
		_spellbook_scroll.visible = true
		_tab_toggle_btn.text = "HIDE"
		_apply_layout_margins()
		_refresh_spellbook()
	)
	sb_header.add_child(_tab_creatures_btn)

	_tab_spells_btn = _make_action_button("SPELLS\n12", TAB_COLOR_SPELLS_INACTIVE, Vector2(54, 54))
	_tab_spells_btn.add_theme_font_size_override("font_size", 11)
	_tab_spells_btn.pressed.connect(func() -> void:
		_spellbook_mode = 1
		_spellbook_open = true
		_spellbook_scroll.visible = true
		_tab_toggle_btn.text = "HIDE"
		_apply_layout_margins()
		_refresh_spellbook()
	)
	sb_header.add_child(_tab_spells_btn)

	_tab_orders_btn = _make_action_button("ARMY\nFLW", TAB_COLOR_ORDERS_INACTIVE, Vector2(54, 54))
	_tab_orders_btn.add_theme_font_size_override("font_size", 11)
	_tab_orders_btn.pressed.connect(func() -> void:
		_spellbook_mode = 2
		_spellbook_open = true
		_spellbook_scroll.visible = true
		_tab_toggle_btn.text = "HIDE"
		_apply_layout_margins()
		_refresh_spellbook()
	)
	sb_header.add_child(_tab_orders_btn)

	_spellbook_stat_label = _make_badge_label("Select a creature, spell, or order", Color(0.92, 0.94, 0.98))
	_spellbook_stat_label.add_theme_font_size_override("font_size", 12)
	_spellbook_stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spellbook_stat_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_spellbook_stat_label.clip_text = true
	sb_header.add_child(_spellbook_stat_label)

	_tab_toggle_btn = _make_action_button("HIDE", Color(0.26, 0.28, 0.34, 0.92), Vector2(54, 54))
	_tab_toggle_btn.add_theme_font_size_override("font_size", 11)
	_style_square_tab(_tab_toggle_btn, Color(0.26, 0.28, 0.34, 0.92), false)
	_tab_toggle_btn.pressed.connect(func() -> void:
		_spellbook_open = not _spellbook_open
		_spellbook_scroll.visible = _spellbook_open
		_tab_toggle_btn.text = "HIDE" if _spellbook_open else "OPEN"
		_apply_layout_margins()
	)
	sb_header.add_child(_tab_toggle_btn)

	_spellbook_scroll = ScrollContainer.new()
	_spellbook_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_spellbook_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_spellbook_scroll.custom_minimum_size = Vector2(0, 86)
	_spellbook_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb_vbox.add_child(_spellbook_scroll)

	_spellbook_row = HBoxContainer.new()
	_spellbook_row.add_theme_constant_override("separation", 8)
	_spellbook_scroll.add_child(_spellbook_row)

	# Bottom-right Action Grid (3x2)
	_actions_grid = GridContainer.new()
	_actions_grid.columns = 3
	_actions_grid.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_actions_grid.add_theme_constant_override("h_separation", 8)
	_actions_grid.add_theme_constant_override("v_separation", 8)
	_actions_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_actions_grid)

	_heal_btn = _make_action_button("HEAL\n300 MP", Color(0.20, 0.64, 0.44, 0.92), Vector2(86, 78))
	_heal_btn.add_theme_font_size_override("font_size", 12)
	_heal_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.cast_secondary_spell()
	)
	_actions_grid.add_child(_heal_btn)

	_cast_btn = _make_action_button("CAST\n300 MP", Color(0.18, 0.56, 0.92, 0.92), Vector2(86, 78))
	_cast_btn.add_theme_font_size_override("font_size", 12)
	_cast_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.cast_selected_spell()
	)
	_actions_grid.add_child(_cast_btn)

	_special_btn = _make_action_button("SPECIAL\n[V]", Color(0.56, 0.34, 0.78, 0.92), Vector2(86, 78))
	_special_btn.add_theme_font_size_override("font_size", 12)
	_special_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.trigger_army_specials()
	)
	_actions_grid.add_child(_special_btn)

	_manahoar_btn = _make_action_button("MANAHOAR\n1M 1S", Color(0.14, 0.72, 0.76, 0.92), Vector2(86, 78))
	_manahoar_btn.add_theme_font_size_override("font_size", 11)
	_manahoar_btn.icon = UnitCatalog.get_unit_icon(&"manahoar")
	_manahoar_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_manahoar_btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	_manahoar_btn.add_theme_constant_override("icon_max_width", 26)
	_manahoar_btn.add_theme_constant_override("v_separation", 2)
	_manahoar_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.summon_manahoar()
	)
	_actions_grid.add_child(_manahoar_btn)

	_harvest_btn = _make_action_button("HARVEST\nSOUL", Color(0.46, 0.40, 0.22, 0.85), Vector2(86, 78))
	_harvest_btn.add_theme_font_size_override("font_size", 12)
	_harvest_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.harvest_nearest_soul()
	)
	_actions_grid.add_child(_harvest_btn)

	_summon_btn = _make_action_button("SUMMON\n300M 1S", Color(0.24, 0.72, 0.46, 0.92), Vector2(86, 78))
	_summon_btn.add_theme_font_size_override("font_size", 11)
	_summon_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summon_btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	_summon_btn.add_theme_constant_override("icon_max_width", 26)
	_summon_btn.add_theme_constant_override("v_separation", 2)
	_summon_btn.pressed.connect(func() -> void:
		if _wizard != null:
			_wizard.summon_selected_unit()
	)
	_actions_grid.add_child(_summon_btn)

	_apply_layout_margins()

	# Help Panel
	_help_panel = _make_panel(Color(0.06, 0.08, 0.12, 0.94))
	_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	_help_panel.offset_left = -270
	_help_panel.offset_right = 270
	_help_panel.offset_top = -185
	_help_panel.offset_bottom = 185
	_help_panel.visible = false
	root.add_child(_help_panel)

	var help_vbox := VBoxContainer.new()
	help_vbox.add_theme_constant_override("separation", 8)
	_help_panel.add_child(help_vbox)

	var help_title := _make_badge_label("CONTROLS & SACRIFICE RULES", GameConstants.COLOR_SOUL)
	help_title.add_theme_font_size_override("font_size", 18)
	help_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_vbox.add_child(help_title)

	var help_body := Label.new()
	help_body.text = (
		"Choose one of the 5 Sacrifice Gods on start to unlock its 10 creatures + Manahoar and 9 spells + Heal/Speed Up/Convert.\n\n"
		+ "Casting Times: All spells & summons have Sacrifice Wiki cast times. Stationary spells lock movement; stun/ESC cancels & refunds.\n"
		+ "Blue & Red Souls: Blue (neutral/friendly) souls are harvested instantly on contact or [4/F]. Red (enemy) souls require Convert (800 MP, 5s).\n"
		+ "Sac Doctors: Operate on Red Souls, haul caged corpses to your Altar, and run a 4-doctor ritual. Defend them — killing one frees the enemy!\n"
		+ "PC: WASD Move | Q/E or Right-Drag Camera | Tab Cycle Book | Esc Cancel Cast\n"
		+ "M / MAP: Top-Down Strategic View (Drag pan, Wheel/Pinch zoom, Tap Move/Guard/Cast, Space/WIZ recenter)\n"
		+ "1/Click Cast | 2 Heal | 3 Summon | 4/F Harvest/Convert | 5/R Manahoar | V Specials\n"
		+ "Z/X/C: Army Follow / Attack / Guard\n\n"
		+ "Mana (no open-field regen): Altar +25/s | Fountain +40/s | Manalith +120/s\n"
		+ "Manahoar: 17.5 × Manahoars × Owned Manaliths mana/s within 9m, tapering to 50% at long distance; requires >=1 Manalith. Ghost Form revives at 100% mana."
	)
	help_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_body.add_theme_font_size_override("font_size", 12)
	help_body.add_theme_color_override("font_color", Color(0.90, 0.93, 0.98))
	help_vbox.add_child(help_body)

	var close_help := _make_action_button("GOT IT", GameConstants.COLOR_PLAYER, Vector2(120, 40))
	close_help.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_help.pressed.connect(func() -> void: _help_panel.visible = false)
	help_vbox.add_child(close_help)

	# Victory / Defeat Overlay
	_end_overlay = ColorRect.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.color = Color(0.03, 0.04, 0.07, 0.72)
	_end_overlay.visible = false
	root.add_child(_end_overlay)

	var end_vbox := VBoxContainer.new()
	end_vbox.set_anchors_preset(Control.PRESET_CENTER)
	end_vbox.offset_left = -220
	end_vbox.offset_right = 220
	end_vbox.offset_top = -110
	end_vbox.offset_bottom = 110
	end_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	end_vbox.add_theme_constant_override("separation", 12)
	_end_overlay.add_child(end_vbox)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 42)
	end_vbox.add_child(_end_title)

	_end_subtitle = Label.new()
	_end_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_subtitle.add_theme_font_size_override("font_size", 18)
	end_vbox.add_child(_end_subtitle)

	var end_btns := HBoxContainer.new()
	end_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	end_btns.add_theme_constant_override("separation", 12)
	end_vbox.add_child(end_btns)

	var play_again := _make_action_button("PLAY AGAIN", GameConstants.COLOR_PLAYER, Vector2(150, 48))
	play_again.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("restart_match")
	)
	end_btns.add_child(play_again)

	var change_god := _make_action_button("CHANGE GOD", Color(0.46, 0.30, 0.62, 0.96), Vector2(150, 48))
	change_god.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("open_god_selection")
	)
	end_btns.add_child(change_god)

	# Game-Start God Selection Overlay
	_build_god_select_overlay(root)


func _build_god_select_overlay(root: Control) -> void:
	_god_select_overlay = ColorRect.new()
	_god_select_overlay.name = "GodSelectOverlay"
	_god_select_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_god_select_overlay.color = Color(0.03, 0.04, 0.08, 0.86)
	root.add_child(_god_select_overlay)

	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 24)
	outer.add_theme_constant_override("margin_right", 24)
	outer.add_theme_constant_override("margin_top", 44)
	outer.add_theme_constant_override("margin_bottom", 22)
	_god_select_overlay.add_child(outer)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	outer.add_child(vbox)

	var title := Label.new()
	title.text = "SACRIFICE — CHOOSE YOUR GOD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", GameConstants.COLOR_SOUL)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Pledge allegiance to receive that god's complete roster (10 creatures + Manahoar) and full spellbook (9 spells + Heal, Speed Up & Convert)."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	vbox.add_child(subtitle)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)

	var cards_row := HBoxContainer.new()
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 12)
	scroll.add_child(cards_row)

	for god_id in GameConstants.PLAYABLE_GODS:
		var card := _make_god_card(god_id)
		cards_row.add_child(card)


func _make_god_card(god_id: StringName) -> PanelContainer:
	var primary: Color = GameConstants.god_color(god_id)
	var accent: Color = GameConstants.god_accent_color(god_id)
	var card := _make_panel(Color(0.08, 0.10, 0.15, 0.96))
	card.custom_minimum_size = Vector2(226, 460)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.96)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 5
	sb.border_width_bottom = 2
	sb.border_color = primary
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	card.add_child(vbox)

	var name_lbl := Label.new()
	name_lbl.text = String(god_id).to_upper()
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", accent)
	vbox.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.text = "%s • %s" % [GameConstants.god_title(god_id), GameConstants.god_wizard_class(god_id)]
	role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_lbl.add_theme_font_size_override("font_size", 12)
	role_lbl.add_theme_color_override("font_color", primary.lightened(0.25))
	vbox.add_child(role_lbl)

	var mod_lbl := Label.new()
	mod_lbl.text = GameConstants.god_modifiers_line(god_id)
	mod_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mod_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mod_lbl.add_theme_font_size_override("font_size", 11)
	mod_lbl.add_theme_color_override("font_color", Color(0.96, 0.90, 0.68))
	vbox.add_child(mod_lbl)

	var sum_lbl := Label.new()
	sum_lbl.text = GameConstants.god_summary(god_id)
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_lbl.add_theme_font_size_override("font_size", 11)
	sum_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	vbox.add_child(sum_lbl)

	var unit_names: Array[String] = []
	for u in UnitCatalog.get_units_for_god(god_id, false):
		unit_names.append("L%d %s" % [u.level, u.display_name])
	var u_header := _make_badge_label("CREATURES (10 + Manahoar)", accent)
	u_header.add_theme_font_size_override("font_size", 11)
	vbox.add_child(u_header)
	var u_list := Label.new()
	u_list.text = ", ".join(unit_names)
	u_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	u_list.add_theme_font_size_override("font_size", 11)
	u_list.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92))
	vbox.add_child(u_list)

	var spell_names: Array[String] = []
	for sp in SpellCatalog.get_spells_for_god(god_id, false):
		spell_names.append(sp.display_name)
	var s_header := _make_badge_label("SPELLS (9 + Heal/Speed/Convert)", accent)
	s_header.add_theme_font_size_override("font_size", 11)
	vbox.add_child(s_header)
	var s_list := Label.new()
	s_list.text = ", ".join(spell_names)
	s_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s_list.add_theme_font_size_override("font_size", 11)
	s_list.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92))
	vbox.add_child(s_list)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var follow_btn := _make_action_button("FOLLOW %s" % String(god_id).to_upper(), primary, Vector2(0, 44))
	follow_btn.add_theme_font_size_override("font_size", 14)
	follow_btn.pressed.connect(func() -> void:
		if _game_manager != null:
			_game_manager.call("select_god", god_id)
	)
	vbox.add_child(follow_btn)

	return card


func _refresh_spellbook() -> void:
	if _spellbook_row == null or _wizard == null:
		return
	for child in _spellbook_row.get_children():
		_spellbook_row.remove_child(child)
		child.queue_free()
	_order_buttons.clear()

	_style_square_tab(_tab_creatures_btn, TAB_COLOR_UNITS_ACTIVE if _spellbook_mode == 0 else TAB_COLOR_UNITS_INACTIVE, _spellbook_mode == 0)
	_style_square_tab(_tab_spells_btn, TAB_COLOR_SPELLS_ACTIVE if _spellbook_mode == 1 else TAB_COLOR_SPELLS_INACTIVE, _spellbook_mode == 1)
	_style_square_tab(_tab_orders_btn, TAB_COLOR_ORDERS_ACTIVE if _spellbook_mode == 2 else TAB_COLOR_ORDERS_INACTIVE, _spellbook_mode == 2)
	_update_orders_tab_label(_wizard.current_order)

	var active_border_col: Color = TAB_COLOR_UNITS_ACTIVE
	if _spellbook_mode == 1:
		active_border_col = TAB_COLOR_SPELLS_ACTIVE
	elif _spellbook_mode == 2:
		active_border_col = TAB_COLOR_ORDERS_ACTIVE
	_set_spellbook_panel_border(active_border_col)

	if _spellbook_mode == 0:
		var sel_u := _wizard.get_selected_unit_data()
		if sel_u != null:
			_spellbook_stat_label.text = sel_u.stats_line()
		for u in _wizard.available_units:
			var is_sel: bool = (u.unit_id == _wizard.selected_unit_id)
			var base_col: Color = GameConstants.god_color(u.god) if is_sel else Color(0.13, 0.21, 0.19, 0.94)
			var btn := _make_action_button("L%d %s\n%dM %dS" % [u.level, u.display_name, int(round(u.mana_cost)), u.soul_cost], base_col, Vector2(146, 78))
			btn.add_theme_font_size_override("font_size", 12)
			btn.icon = UnitCatalog.get_unit_icon(u.unit_id)
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
			btn.add_theme_constant_override("icon_max_width", 36)
			btn.add_theme_constant_override("h_separation", 6)
			_set_button_color(btn, base_col, 8, 3 if is_sel else 2, Color(1.0, 1.0, 1.0, 0.92 if is_sel else 0.30))
			var uid: StringName = u.unit_id
			btn.pressed.connect(func() -> void:
				if _wizard == null:
					return
				if _wizard.selected_unit_id == uid:
					_wizard.summon_unit_by_id(uid)
				else:
					_wizard.select_unit(uid)
			)
			_spellbook_row.add_child(btn)
	elif _spellbook_mode == 1:
		var sel_s := _wizard.get_selected_spell_data()
		if sel_s != null:
			_spellbook_stat_label.text = sel_s.stats_line()
		for sp in _wizard.available_spells:
			var is_sel_s: bool = (sp.spell_id == _wizard.selected_spell_id)
			var base_col_s: Color = GameConstants.god_color(sp.god) if is_sel_s else Color(0.13, 0.18, 0.28, 0.94)
			var btn_s := _make_action_button("L%d %s\n%d MP" % [sp.level, sp.display_name, int(round(sp.mana_cost))], base_col_s, Vector2(120, 78))
			btn_s.add_theme_font_size_override("font_size", 12)
			_set_button_color(btn_s, base_col_s, 8, 3 if is_sel_s else 2, Color(1.0, 1.0, 1.0, 0.92 if is_sel_s else 0.30))
			var sid: StringName = sp.spell_id
			btn_s.pressed.connect(func() -> void:
				if _wizard == null:
					return
				if _wizard.selected_spell_id == sid:
					_wizard.cast_spell_by_id(sid)
				else:
					_wizard.select_spell(sid)
			)
			_spellbook_row.add_child(btn_s)
	else:
		_spellbook_stat_label.text = "Army Order: %s — Tap an order or trigger creature specials" % GameConstants.order_name(_wizard.current_order)
		var order_specs: Array[Dictionary] = [
			{"id": GameConstants.ArmyOrder.FOLLOW, "label": "FOLLOW\n[Z]"},
			{"id": GameConstants.ArmyOrder.ATTACK, "label": "ATTACK\n[X]"},
			{"id": GameConstants.ArmyOrder.GUARD, "label": "GUARD\n[C]"},
		]
		for spec in order_specs:
			var oid: int = int(spec["id"])
			var obtn := _make_action_button(String(spec["label"]), Color(0.18, 0.22, 0.30, 0.90), Vector2(118, 78))
			obtn.add_theme_font_size_override("font_size", 13)
			obtn.pressed.connect(func() -> void:
				if _wizard != null:
					_wizard.set_army_order(oid)
			)
			_spellbook_row.add_child(obtn)
			_order_buttons[oid] = obtn
		var specials_btn := _make_action_button("SPECIALS\n[V]", Color(0.56, 0.34, 0.78, 0.94), Vector2(118, 78))
		specials_btn.add_theme_font_size_override("font_size", 13)
		_set_button_color(specials_btn, Color(0.56, 0.34, 0.78, 0.94), 8, 2, Color(1.0, 1.0, 1.0, 0.40))
		specials_btn.pressed.connect(func() -> void:
			if _wizard != null:
				_wizard.trigger_army_specials()
		)
		_spellbook_row.add_child(specials_btn)
		_on_order_changed(_wizard.current_order)

	_update_action_button_states()


func _update_action_button_states() -> void:
	if _wizard == null:
		return
	var is_ghost: bool = _wizard.is_ghost
	var mana: float = _wizard.mana
	var souls: int = _wizard.souls

	var sel_sp := _wizard.get_selected_spell_data()
	if _cast_btn != null and sel_sp != null:
		var cd_s: float = _wizard.get_spell_cooldown_left(sel_sp.spell_id)
		var short_n: String = sel_sp.display_name.left(10)
		_cast_btn.text = "%s\n%s" % [short_n, "%.0fs" % cd_s if cd_s > 0.1 else "%d MP" % int(round(sel_sp.mana_cost))]
		var ok_sp: bool = (not is_ghost) and cd_s <= 0.0 and mana >= sel_sp.mana_cost
		_set_button_color(_cast_btn, GameConstants.god_color(sel_sp.god) if ok_sp else Color(0.20, 0.24, 0.32, 0.7))

	var heal_sp := SpellCatalog.get_spell(_wizard.secondary_spell_id)
	if _heal_btn != null and heal_sp != null:
		var cd_h: float = _wizard.get_spell_cooldown_left(heal_sp.spell_id)
		_heal_btn.text = "HEAL\n%s" % ("%.0fs" % cd_h if cd_h > 0.1 else "%d MP" % int(round(heal_sp.mana_cost)))
		var ok_h: bool = (not is_ghost) and cd_h <= 0.0 and mana >= heal_sp.mana_cost
		_set_button_color(_heal_btn, Color(0.20, 0.68, 0.44, 0.94) if ok_h else Color(0.18, 0.28, 0.24, 0.7))

	var sel_u := _wizard.get_selected_unit_data()
	if _summon_btn != null and sel_u != null:
		var cd_u: float = _wizard.get_unit_cooldown_left(sel_u.unit_id)
		var short_u: String = sel_u.display_name.left(9)
		_summon_btn.icon = UnitCatalog.get_unit_icon(sel_u.unit_id)
		_summon_btn.text = "%s\n%s" % [short_u, "%.0fs" % cd_u if cd_u > 0.1 else "%dM %dS" % [int(round(sel_u.mana_cost)), sel_u.soul_cost]]
		var ok_u: bool = (not is_ghost) and cd_u <= 0.0 and mana >= sel_u.mana_cost and souls >= sel_u.soul_cost
		_set_button_color(_summon_btn, Color(0.24, 0.72, 0.46, 0.95) if ok_u else Color(0.22, 0.30, 0.28, 0.7))

	if _manahoar_btn != null:
		var m_cd: float = _wizard.get_unit_cooldown_left(&"manahoar")
		var can_mnh: bool = (not is_ghost) and m_cd <= 0.0 and souls >= 1 and mana >= 1.0
		_manahoar_btn.icon = UnitCatalog.get_unit_icon(&"manahoar")
		_manahoar_btn.text = "MANAHOAR\n%s" % ("%.0fs" % m_cd if m_cd > 0.1 else "1M 1S")
		_set_button_color(_manahoar_btn, Color(0.14, 0.72, 0.76, 0.95) if can_mnh else Color(0.18, 0.30, 0.34, 0.7))

	if _harvest_btn != null:
		if _wizard.blue_soul_in_range and not is_ghost:
			_harvest_btn.text = "HARVEST\nBLUE SOUL"
			_set_button_color(_harvest_btn, GameConstants.COLOR_BLUE_SOUL)
		elif _wizard.red_soul_in_range and not is_ghost:
			var conv_cd: float = _wizard.get_spell_cooldown_left(&"convert")
			var conv_sp := SpellCatalog.get_spell(&"convert")
			var conv_cost: float = conv_sp.mana_cost if conv_sp != null else 800.0
			var ok_conv: bool = conv_cd <= 0.0 and mana >= conv_cost
			_harvest_btn.text = "CONVERT\n%s" % ("%.0fs" % conv_cd if conv_cd > 0.1 else "%d MP" % int(round(conv_cost)))
			_set_button_color(_harvest_btn, GameConstants.COLOR_RED_SOUL if ok_conv else Color(0.46, 0.18, 0.20, 0.78))
		else:
			_harvest_btn.text = "HARVEST\nSOUL"
			_set_button_color(_harvest_btn, Color(0.28, 0.36, 0.46, 0.65 if is_ghost else 0.82))


func _on_casting_changed(active: bool, label: String, elapsed: float, duration: float, is_stationary: bool, color: Color) -> void:
	if _cast_panel == null:
		return
	_cast_panel.visible = active
	if active:
		_update_cast_bar_ui(label, elapsed, duration, is_stationary, color)


func _update_cast_bar_ui(label: String, elapsed: float, duration: float, is_stationary: bool, color: Color) -> void:
	if _cast_bar == null or _cast_label == null:
		return
	var safe_dur: float = maxf(duration, 0.01)
	_cast_bar.max_value = safe_dur
	_cast_bar.value = clampf(elapsed, 0.0, safe_dur)
	var rem: float = maxf(safe_dur - elapsed, 0.0)
	_cast_label.text = "%s%s  %.1fs" % [label, " [STATIONARY]" if is_stationary else "", rem]
	_cast_label.add_theme_color_override("font_color", color.lightened(0.25))
	var fill_sb := _cast_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill_sb != null:
		fill_sb.bg_color = color


func _on_camera_area_input(event: InputEvent) -> void:
	if _wizard == null:
		return
	if _god_select_overlay != null and _god_select_overlay.visible:
		return
	if _wizard.is_strategic_view:
		var vp_h: float = maxf(get_viewport().get_visible_rect().size.y, 1.0)
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				_wizard.zoom_strategic_camera(-10.0)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_wizard.zoom_strategic_camera(10.0)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
				_strat_mouse_panning = mb.pressed
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_wizard.handle_strategic_tap(mb.position)
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _strat_mouse_panning:
				_wizard.pan_strategic_by_screen_delta(mm.relative, vp_h)
				get_viewport().set_input_as_handled()
			else:
				_wizard.set_strategic_cursor_from_screen(mm.position)
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				_strat_touches[st.index] = st.position
				if _strat_touches.size() == 1:
					_strat_tap_start = st.position
					_strat_tap_moved = false
				else:
					_strat_tap_moved = true
			else:
				var had_touch: bool = _strat_touches.has(st.index)
				_strat_touches.erase(st.index)
				if had_touch and not _strat_tap_moved and _strat_touches.is_empty():
					_wizard.handle_strategic_tap(st.position)
					get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag:
			var sd := event as InputEventScreenDrag
			if _strat_touches.size() >= 2 and _strat_touches.has(sd.index):
				var keys: Array = _strat_touches.keys()
				var prev_d: float = (_strat_touches[keys[0]] as Vector2).distance_to(_strat_touches[keys[1]] as Vector2)
				_strat_touches[sd.index] = sd.position
				var curr_d: float = (_strat_touches[keys[0]] as Vector2).distance_to(_strat_touches[keys[1]] as Vector2)
				_wizard.zoom_strategic_camera((prev_d - curr_d) * 0.25)
				_strat_tap_moved = true
				get_viewport().set_input_as_handled()
			elif _strat_touches.has(sd.index):
				_strat_touches[sd.index] = sd.position
				if sd.position.distance_to(_strat_tap_start) > GameConstants.STRATEGIC_TAP_DRAG_THRESHOLD_PX:
					_strat_tap_moved = true
				if _strat_tap_moved:
					_wizard.pan_strategic_by_screen_delta(sd.relative, vp_h)
					get_viewport().set_input_as_handled()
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
	_soul_in_range: bool,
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

	_update_action_button_states()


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
	_update_orders_tab_label(order)
	if _spellbook_mode == 2 and _spellbook_stat_label != null:
		_spellbook_stat_label.text = "Army Order: %s — Tap an order or trigger creature specials" % GameConstants.order_name(order)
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
			_set_button_color(btn, Color(col.r, col.g, col.b, 0.96), 8, 3, Color(1.0, 1.0, 1.0, 0.92))
		else:
			_set_button_color(btn, Color(0.18, 0.22, 0.30, 0.88), 8, 2, Color(1.0, 1.0, 1.0, 0.30))


func _update_orders_tab_label(order: int) -> void:
	if _tab_orders_btn == null:
		return
	var code: String = "FLW"
	if order == GameConstants.ArmyOrder.ATTACK:
		code = "ATK"
	elif order == GameConstants.ArmyOrder.GUARD:
		code = "GRD"
	_tab_orders_btn.text = "ARMY\n%s" % code


func toggle_strategic_view() -> void:
	if _wizard != null:
		_wizard.toggle_strategic_view()


func _on_camera_mode_changed(is_strategic: bool) -> void:
	_strat_touches.clear()
	_strat_mouse_panning = false
	_strat_tap_moved = false
	_cam_touch_index = -1
	_cam_mouse_dragging = false
	var show_strategic: bool = is_strategic and (_god_select_overlay == null or not _god_select_overlay.visible)
	if _strategic_overlay != null:
		_strategic_overlay.visible = show_strategic
	if _strategic_bar != null:
		_strategic_bar.visible = show_strategic
	if _strategic_btn != null:
		_strategic_btn.text = "3RD\n[M]" if is_strategic else "MAP\n[M]"
		_set_button_color(_strategic_btn, Color(0.14, 0.66, 0.80, 0.96) if is_strategic else Color(0.20, 0.44, 0.56, 0.92))


func _on_strategic_tap_mode_changed(mode: int) -> void:
	if _strat_mode_btn == null:
		return
	var label: String = GameConstants.strategic_tap_mode_name(mode)
	_strat_mode_btn.text = "TAP: %s" % label
	var col := Color(0.16, 0.56, 0.72, 0.95)
	if mode == GameConstants.StrategicTapMode.GUARD:
		col = Color(0.22, 0.68, 0.42, 0.95)
	elif mode == GameConstants.StrategicTapMode.CAST:
		col = Color(0.76, 0.34, 0.62, 0.95)
	_set_button_color(_strat_mode_btn, col)


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen)


func set_fullscreen(enabled: bool) -> void:
	is_fullscreen = enabled
	_update_fullscreen_btn_ui()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__sacrificeFullscreen && window.__sacrificeFullscreen.set(" + ("true" if enabled else "false") + ");")
	elif DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)
	_on_feedback_message("Fullscreen ON" if enabled else "Fullscreen OFF")


func _update_fullscreen_btn_ui() -> void:
	if _fullscreen_btn == null:
		return
	_fullscreen_btn.text = "EXIT\nFULL" if is_fullscreen else "FULL"
	_set_button_color(_fullscreen_btn, Color(0.18, 0.62, 0.86, 0.96) if is_fullscreen else Color(0.20, 0.42, 0.62, 0.92))


func _apply_focus_ui_state(enabled: bool) -> void:
	focus_mode_enabled = enabled
	_apply_layout_margins()
	if _focus_btn != null:
		_focus_btn.text = "FOCUS\nON" if enabled else "FOCUS"
		_set_button_color(_focus_btn, Color(0.14, 0.64, 0.80, 0.96) if enabled else Color(0.24, 0.34, 0.48, 0.92))
	if _focus_guard_rect != null:
		_focus_guard_rect.visible = enabled


func toggle_focus_mode() -> void:
	set_focus_mode(not focus_mode_enabled)


func set_focus_mode(enabled: bool) -> void:
	_apply_focus_ui_state(enabled)
	is_fullscreen = enabled
	_update_fullscreen_btn_ui()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__sacrificeFullscreen && window.__sacrificeFullscreen.setFocus(" + ("true" if enabled else "false") + ");")
	elif DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)
	_on_feedback_message("Focus Mode ON — Fullscreen, Landscape Lock & edge-safe controls" if enabled else "Focus Mode OFF")


func _apply_layout_margins() -> void:
	if _focus_guard_rect != null:
		_focus_guard_rect.visible = focus_mode_enabled
	if _top_margin != null:
		_top_margin.add_theme_constant_override("margin_left", 44 if focus_mode_enabled else 14)
		_top_margin.add_theme_constant_override("margin_right", 44 if focus_mode_enabled else 14)
		_top_margin.add_theme_constant_override("margin_top", 24 if focus_mode_enabled else 10)
	if _strategic_bar != null:
		if focus_mode_enabled:
			_strategic_bar.offset_right = -44
			_strategic_bar.offset_left = -366
			_strategic_bar.offset_top = 80
			_strategic_bar.offset_bottom = 132
		else:
			_strategic_bar.offset_right = -14
			_strategic_bar.offset_left = -336
			_strategic_bar.offset_top = 66
			_strategic_bar.offset_bottom = 118
	if _joystick != null:
		if focus_mode_enabled:
			_joystick.offset_left = 76
			_joystick.offset_right = 252
			_joystick.offset_top = -244
			_joystick.offset_bottom = -68
		else:
			_joystick.offset_left = 42
			_joystick.offset_right = 218
			_joystick.offset_top = -216
			_joystick.offset_bottom = -40
	if _actions_grid != null:
		if focus_mode_enabled:
			_actions_grid.offset_left = -338
			_actions_grid.offset_right = -64
			_actions_grid.offset_top = -228
			_actions_grid.offset_bottom = -64
		else:
			_actions_grid.offset_left = -302
			_actions_grid.offset_right = -28
			_actions_grid.offset_top = -198
			_actions_grid.offset_bottom = -34
	if _spellbook_panel != null:
		var bottom_off: float = -64.0 if focus_mode_enabled else -34.0
		var panel_h: float = 164.0 if _spellbook_open else 72.0
		_spellbook_panel.offset_left = 266.0 if focus_mode_enabled else 232.0
		_spellbook_panel.offset_right = -352.0 if focus_mode_enabled else -316.0
		_spellbook_panel.offset_bottom = bottom_off
		_spellbook_panel.offset_top = bottom_off - panel_h
		if _cast_panel != null:
			var cast_bottom: float = _spellbook_panel.offset_top - 8.0
			_cast_panel.offset_left = _spellbook_panel.offset_left + 40.0
			_cast_panel.offset_right = _spellbook_panel.offset_right - 40.0
			_cast_panel.offset_bottom = cast_bottom
			_cast_panel.offset_top = cast_bottom - 52.0


func _on_match_state_changed(state: int) -> void:
	if _god_select_overlay != null:
		_god_select_overlay.visible = (state == GameConstants.MatchState.SELECT_GOD)
	if state == GameConstants.MatchState.SELECT_GOD:
		if _strategic_bar != null:
			_strategic_bar.visible = false
		if _strategic_overlay != null:
			_strategic_overlay.visible = false
	elif _wizard != null:
		_on_camera_mode_changed(_wizard.is_strategic_view)
	if _spellbook_panel != null:
		_spellbook_panel.visible = (state != GameConstants.MatchState.SELECT_GOD)
	if _cast_panel != null and state == GameConstants.MatchState.SELECT_GOD:
		_cast_panel.visible = false
	if _joystick != null:
		_joystick.visible = (state != GameConstants.MatchState.SELECT_GOD)
	if _actions_grid != null:
		_actions_grid.visible = (state != GameConstants.MatchState.SELECT_GOD)
	if _end_overlay == null:
		return
	if state == GameConstants.MatchState.PLAYING or state == GameConstants.MatchState.SELECT_GOD:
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


func _set_spellbook_panel_border(border_color: Color) -> void:
	if _spellbook_panel == null:
		return
	var sb := _spellbook_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb == null:
		return
	var updated := sb.duplicate() as StyleBoxFlat
	updated.border_width_left = 2
	updated.border_width_right = 2
	updated.border_width_top = 3
	updated.border_width_bottom = 2
	updated.border_color = Color(border_color.r, border_color.g, border_color.b, 0.78)
	_spellbook_panel.add_theme_stylebox_override("panel", updated)


func _make_bar_row(prefix: String, fill_color: Color, width: float) -> Dictionary:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)

	if prefix != "":
		var pl := Label.new()
		pl.text = prefix
		pl.custom_minimum_size = Vector2(24, 0)
		pl.add_theme_font_size_override("font_size", 11)
		pl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
		hbox.add_child(pl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, 14)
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
	val_label.add_theme_font_size_override("font_size", 11)
	val_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99))
	hbox.add_child(val_label)

	return {"container": hbox, "bar": bar, "label": val_label}


func _make_badge_label(text: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_action_button(text: String, bg_color: Color, min_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = min_size
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", Color.WHITE)
	_set_button_color(btn, bg_color)
	return btn


func _style_square_tab(btn: Button, bg_color: Color, is_active: bool) -> void:
	if btn == null:
		return
	var b_width: int = 3 if is_active else 2
	var b_col: Color = Color(1.0, 1.0, 1.0, 0.92) if is_active else Color(1.0, 1.0, 1.0, 0.30)
	_set_button_color(btn, bg_color, 6, b_width, b_col)


func _set_button_color(
	btn: Button,
	bg_color: Color,
	corner_radius: int = 10,
	border_width: int = 2,
	border_color: Color = Color(1.0, 1.0, 1.0, 0.35)
) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_color
	normal.border_width_left = border_width
	normal.border_width_right = border_width
	normal.border_width_top = border_width
	normal.border_width_bottom = border_width
	normal.border_color = border_color
	normal.corner_radius_top_left = corner_radius
	normal.corner_radius_top_right = corner_radius
	normal.corner_radius_bottom_left = corner_radius
	normal.corner_radius_bottom_right = corner_radius

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_color.lightened(0.18)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("pressed", pressed)
