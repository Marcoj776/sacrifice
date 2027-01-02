extends SceneTree

var _failures: int = 0
var _checks: int = 0


func _init() -> void:
	_run_tests.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[FAIL] " + msg)
	else:
		print("[PASS] " + msg)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _advance_wizard_cast(wiz: Node, step: float = 0.25, max_time: float = 20.0) -> void:
	var t: float = 0.0
	while wiz != null and is_instance_valid(wiz) and wiz.call("is_casting") and t < max_time:
		wiz.call("_tick_casting", step)
		t += step


func _advance_doctor(doc: SacDoctor, step: float = 0.25, max_time: float = 200.0, stop_state: int = -1) -> void:
	var t: float = 0.0
	while doc != null and is_instance_valid(doc) and not doc.is_dead and not doc._ritual_ended and t < max_time:
		if stop_state != -1 and doc.state == stop_state:
			return
		doc._physics_process(step)
		t += step


func _run_tests() -> void:
	print("=== Sacrifice Headless Test Suite ===")

	# 1. Verify old generic basic unit ("warrior") is deleted
	_assert(not UnitCatalog.has_unit(&"warrior"), "Old generic warrior unit is deleted from UnitCatalog")
	_assert(UnitCatalog.get_all_summonable_units().size() == 51, "UnitCatalog contains exactly 51 summonable creatures")
	_assert(UnitCatalog.has_unit(&"dragon_hatchling"), "UnitCatalog includes helper dragon_hatchling")
	_assert(UnitCatalog.has_unit(&"sac_doctor"), "UnitCatalog includes helper sac_doctor")
	_assert(SpellCatalog.get_all_spells().size() == 48, "SpellCatalog contains 45 god spells + 3 universal spells (incl. Convert)")
	_assert(FileAccess.file_exists("res://scripts/tools/fetch_wiki_icons.py"), "Local Sacrifice Wiki icon scraper script exists")

	var icon_units: Array[UnitData] = UnitCatalog.get_all_summonable_units()
	icon_units.append(UnitCatalog.get_unit(&"dragon_hatchling"))
	icon_units.append(UnitCatalog.get_unit(&"sac_doctor"))
	var icon_mismatches: int = 0
	for iu in icon_units:
		var expected_path: String = "res://assets/icons/units/%s.png" % String(iu.unit_id)
		if iu.icon_path != expected_path:
			printerr("icon_path mismatch on %s: %s != %s" % [iu.unit_id, iu.icon_path, expected_path])
			icon_mismatches += 1
			continue
		var tex: Texture2D = UnitCatalog.get_unit_icon(iu.unit_id)
		if tex == null or tex.get_width() < 32 or tex.get_height() < 32:
			printerr("icon texture invalid for %s" % iu.unit_id)
			icon_mismatches += 1
	_assert(icon_units.size() == 53 and icon_mismatches == 0, "All 53 unit icons resolve with valid >=32x32 Texture2D (mismatches=%d)" % icon_mismatches)

	# 2. Verify 100% parity against docs/reference/sacrifice_units.json
	var json_file := FileAccess.open("res://docs/reference/sacrifice_units.json", FileAccess.READ)
	_assert(json_file != null, "Opened docs/reference/sacrifice_units.json for parity check")
	if json_file != null:
		var parsed = JSON.parse_string(json_file.get_as_text())
		json_file.close()
		_assert(parsed is Dictionary, "Parsed sacrifice_units.json cleanly")
		if parsed is Dictionary:
			var ref_list: Array = []
			ref_list.append_array(parsed["creatures"])
			for other in parsed["other_units"]:
				if other["id"] in ["dragon_hatchling", "sac_doctor"]:
					ref_list.append(other)
			var mismatches: int = 0
			for entry in ref_list:
				var uid: StringName = StringName(entry["id"])
				var u := UnitCatalog.get_unit(uid)
				if u == null:
					printerr("[FAIL] Missing unit in catalog: %s" % uid)
					mismatches += 1
					continue
				var st: Dictionary = entry["stats"]
				var su: Dictionary = entry["summon"]
				var res: Dictionary = entry["resistances"]
				if u.god != StringName(entry["god"]):
					printerr("god mismatch on %s: %s != %s" % [uid, u.god, entry["god"]])
					mismatches += 1
				if entry.get("level") != null and u.level != int(entry["level"]):
					printerr("level mismatch on %s" % uid)
					mismatches += 1
				if st.get("health") != null and not is_equal_approx(u.max_hp, float(st["health"])):
					printerr("hp mismatch on %s: %f != %f" % [uid, u.max_hp, float(st["health"])])
					mismatches += 1
				if su.get("mana_cost") != null and not is_equal_approx(u.mana_cost, float(su["mana_cost"])):
					printerr("mana_cost mismatch on %s" % uid)
					mismatches += 1
				if su.get("soul_cost") != null and u.soul_cost != int(su["soul_cost"]):
					printerr("soul_cost mismatch on %s" % uid)
					mismatches += 1
				if su.get("casting_time_s") != null and not is_equal_approx(u.casting_time_s, float(su["casting_time_s"])):
					printerr("casting_time_s mismatch on %s: %f != %f" % [uid, u.casting_time_s, float(su["casting_time_s"])])
					mismatches += 1
				if u.movement_class != String(entry["movement_class"]) or u.attack_class != String(entry["attack_class"]):
					printerr("class mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.health_regen_per_sec, float(st["health_regen_per_sec"])):
					printerr("regen mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.life_drain_pct, float(st["life_drain_pct"])):
					printerr("drain mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.resist_melee_mult, float(res["melee"]["damage_multiplier"])):
					printerr("melee resist mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.resist_direct_ranged_mult, float(res["direct_ranged"]["damage_multiplier"])):
					printerr("direct_ranged resist mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.resist_splash_ranged_mult, float(res["splash_ranged"]["damage_multiplier"])):
					printerr("splash_ranged resist mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.resist_direct_spell_mult, float(res["direct_spell"]["damage_multiplier"])):
					printerr("direct_spell resist mismatch on %s" % uid)
					mismatches += 1
				if not is_equal_approx(u.resist_splash_spell_mult, float(res["splash_spell"]["damage_multiplier"])):
					printerr("splash_spell resist mismatch on %s" % uid)
					mismatches += 1
			_assert(mismatches == 0, "100%% stat parity verified across all %d reference creatures + helpers (mismatches=%d)" % [ref_list.size(), mismatches])

	# 2b. Verify spell casting_time_s & casting_mode parity against docs/reference/sacrifice_spells.json
	var sp_file := FileAccess.open("res://docs/reference/sacrifice_spells.json", FileAccess.READ)
	_assert(sp_file != null, "Opened docs/reference/sacrifice_spells.json for parity check")
	if sp_file != null:
		var sp_parsed = JSON.parse_string(sp_file.get_as_text())
		sp_file.close()
		var sp_mismatches: int = 0
		if sp_parsed is Dictionary:
			for entry in sp_parsed["spells"]:
				var sid: StringName = StringName(entry["id"])
				var sp := SpellCatalog.get_spell(sid)
				if sp == null:
					sp_mismatches += 1
					continue
				if not is_equal_approx(sp.casting_time_s, float(entry["casting_time_s"])):
					printerr("spell casting_time_s mismatch on %s: %f != %f" % [sid, sp.casting_time_s, float(entry["casting_time_s"])])
					sp_mismatches += 1
				if sp.casting_mode != String(entry.get("casting_mode", "Mobile")):
					printerr("spell casting_mode mismatch on %s" % sid)
					sp_mismatches += 1
			_assert(sp_mismatches == 0, "100%% casting_time_s & casting_mode parity across all %d spells (mismatches=%d)" % [sp_parsed["spells"].size(), sp_mismatches])

	# 3. Boot Main scene and verify SELECT_GOD initial state
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_assert(main_scene != null, "Loaded res://scenes/main.tscn")
	var gm := main_scene.instantiate() as GameManager
	root.add_child(gm)
	await _wait_frames(3)
	_assert(gm.match_state == GameConstants.MatchState.SELECT_GOD, "Game starts in SELECT_GOD state")
	_assert(gm.player_wizard == null, "No player wizard spawned before god selection")

	# 4. Test God Allegiance selection for ALL 5 gods
	for god_id in GameConstants.PLAYABLE_GODS:
		gm.select_god(god_id)
		await _wait_frames(3)
		_assert(gm.match_state == GameConstants.MatchState.PLAYING, "select_god(%s) enters PLAYING" % god_id)
		_assert(gm.player_god == god_id, "player_god set to %s" % god_id)
		_assert(gm.enemy_god != god_id and gm.enemy_god != &"", "enemy_god (%s) differs from player_god (%s)" % [gm.enemy_god, god_id])
		var wiz := gm.player_wizard
		_assert(wiz != null and wiz.god_id == god_id, "Player wizard configured for %s" % god_id)
		_assert(is_equal_approx(wiz.max_hp, GameConstants.WIZARD_MAX_HP), "Level 9 wizard HP = 1950")
		_assert(is_equal_approx(wiz.max_mana, GameConstants.WIZARD_MAX_MANA), "Level 9 wizard MP = 1900")
		_assert(wiz.available_units.size() == 11, "%s grants 11 creatures (10 + Manahoar)" % god_id)
		_assert(wiz.available_spells.size() == 12, "%s grants 12 spells (9 + Heal/Speed Up/Convert)" % god_id)

		# Verify cross-god summon/cast restrictions
		var other_god: StringName = GameConstants.rival_god_for(god_id)
		var other_unit: StringName = UnitCatalog.get_starter_guards_for_god(other_god)[0]
		var other_spell: StringName = SpellCatalog.get_basic_attack_spell(other_god).spell_id
		wiz.souls = 10
		wiz.mana = wiz.max_mana
		_assert(not wiz.summon_unit_by_id(other_unit), "%s cannot summon %s's %s" % [god_id, other_god, other_unit])
		_assert(not wiz.cast_spell_by_id(other_spell), "%s cannot cast %s's %s" % [god_id, other_god, other_spell])

		# Verify enemy starter guards belong to enemy_god
		var enemy_starters: Array[StringName] = UnitCatalog.get_starter_guards_for_god(gm.enemy_god)
		var guard_ok: bool = true
		var enemy_guard_count: int = 0
		for node in get_nodes_in_group("creatures"):
			var cu := node as CreatureUnit
			if cu != null and cu.team == GameConstants.Team.ENEMY:
				enemy_guard_count += 1
				if not enemy_starters.has(cu.unit_id):
					guard_ok = false
		_assert(enemy_guard_count == GameConstants.ENEMY_STARTER_GUARDS and guard_ok, "Enemy spawned %d starter guard(s) belonging to %s" % [GameConstants.ENEMY_STARTER_GUARDS, gm.enemy_god])

		# Cast L1 BA spell, L2 Shield spell, Heal, and Speed Up through REAL casting times
		var ba_sp := SpellCatalog.get_basic_attack_spell(god_id)
		var sh_sp := SpellCatalog.get_shield_spell(god_id)
		wiz.mana = wiz.max_mana
		wiz.hp = 1000.0
		_assert(wiz.cast_spell_by_id(ba_sp.spell_id) and wiz.is_casting(), "%s begins casting L1 BA %s" % [god_id, ba_sp.display_name])
		_advance_wizard_cast(wiz)
		_assert(not wiz.is_casting() and wiz.get_spell_cooldown_left(ba_sp.spell_id) > 0.0, "%s finished casting L1 BA %s" % [god_id, ba_sp.display_name])
		_assert(wiz.cast_spell_by_id(sh_sp.spell_id) and wiz.shield_timer <= 0.0, "%s shield not active before cast completes" % god_id)
		_advance_wizard_cast(wiz)
		_assert(wiz.shield_timer > 0.0, "%s shield timer active after %s cast completes" % [god_id, sh_sp.display_name])
		_assert(wiz.cast_spell_by_id(&"heal") and is_equal_approx(wiz.hp, 1000.0), "%s Heal waits for 3.5s cast time" % god_id)
		_advance_wizard_cast(wiz)
		_assert(wiz.hp > 1000.0, "%s Heal applied after cast completes" % god_id)
		_assert(wiz.cast_spell_by_id(&"speed_up") and wiz.speed_buff_timer <= 0.0, "%s Speed Up waits for 4.0s cast time" % god_id)
		_advance_wizard_cast(wiz)
		_assert(wiz.speed_buff_timer > 0.0, "%s Speed Up applied after cast completes" % god_id)

	# 4b. Verify doubled arena dimensions, symmetrical neutral fountains, equal starting resources, and active enemy AI
	gm.select_god(GameConstants.GOD_PERSEPHONE)
	await _wait_frames(3)
	var p_wiz := gm.player_wizard
	var e_wiz := gm.enemy_wizard
	_assert(is_equal_approx(GameConstants.ARENA_HALF_EXTENT, 72.0), "ARENA_HALF_EXTENT doubled to 72.0")
	_assert(is_equal_approx(GameConstants.ARENA_SIZE, 148.0), "ARENA_SIZE doubled to 148.0")
	_assert(is_equal_approx(gm.player_altar.global_position.z, 60.0) and is_equal_approx(gm.enemy_altar.global_position.z, -60.0), "Altars positioned 120m apart at z = ±60")
	_assert(p_wiz.global_position.distance_to(e_wiz.global_position) >= 90.0, "Wizards spawn at least 90m apart")
	var fountains_neutral_and_mid: bool = (gm.fountains.size() == 3)
	for f in gm.fountains:
		if f.owner_team != GameConstants.Team.NEUTRAL or not is_equal_approx(f.global_position.z, 0.0):
			fountains_neutral_and_mid = false
		if f.global_position.distance_to(p_wiz.global_position) < 40.0 or f.global_position.distance_to(e_wiz.global_position) < 40.0:
			fountains_neutral_and_mid = false
	_assert(fountains_neutral_and_mid, "All 3 fountains start NEUTRAL at midfield z=0 and >=40m from both wizards")
	_assert(gm.get_owned_manalith_count(GameConstants.Team.PLAYER) == 0 and gm.get_owned_manalith_count(GameConstants.Team.ENEMY) == 0, "Both teams start with 0 Manaliths")
	_assert(
		is_equal_approx(e_wiz.max_hp, p_wiz.max_hp)
		and is_equal_approx(e_wiz.hp, p_wiz.hp)
		and is_equal_approx(e_wiz.max_mana, p_wiz.max_mana)
		and is_equal_approx(e_wiz.mana, p_wiz.mana)
		and e_wiz.souls == p_wiz.souls
		and gm.get_army_count(GameConstants.Team.PLAYER) == 0
		and gm.get_army_count(GameConstants.Team.ENEMY) == 0,
		"Enemy wizard starting resources exactly match player (HP/Mana/Souls/0 units)"
	)
	var enemy_start_z: float = e_wiz.global_position.z
	await _wait_frames(120)
	_assert(e_wiz.global_position.z > enemy_start_z + 10.0, "Enemy wizard actively leaves base toward midfield")
	_assert(e_wiz.is_casting() or gm.get_army_count(GameConstants.Team.ENEMY) >= 1, "Enemy wizard begins summoning creatures during opening")
	if e_wiz.is_casting():
		_advance_wizard_cast(e_wiz)
		await _wait_frames(2)
	_assert(gm.get_army_count(GameConstants.Team.ENEMY) >= 1, "Enemy wizard actively summons creatures during opening")

	# Active combat check: place enemy within spell range and verify it casts an offensive spell and damages the player
	e_wiz.cancel_cast(true)
	e_wiz.global_position = p_wiz.global_position + Vector3(0.0, 0.0, -14.0)
	e_wiz.mana = 1200.0
	e_wiz._spell_cd = 0.0
	e_wiz._recharging_mana = false
	await _wait_frames(5)
	_assert(e_wiz.is_casting(), "Enemy wizard actively starts casting offensive spell in range")
	_advance_wizard_cast(e_wiz)
	await _wait_frames(35)
	_assert(p_wiz.hp < p_wiz.max_hp, "Enemy wizard actively casts offensive spells and damages player")

	# Mana recharge hysteresis check
	e_wiz.mana = 100.0
	await _wait_frames(2)
	_assert(e_wiz._recharging_mana == true, "Enemy enters mana recharge state below 260 mana")
	e_wiz.mana = 950.0
	await _wait_frames(2)
	_assert(e_wiz._recharging_mana == false, "Enemy exits mana recharge state once >= 900 mana")

	# 4c. Verify mobile HUD overhaul: enlarged corner-inset joystick, Focus Mode, 3 colored square spellbook tabs, larger buttons
	var hud := gm.hud
	_assert(hud != null and hud._joystick != null, "HUD and TouchJoystick initialized")
	_assert(hud._joystick.custom_minimum_size.x >= 170.0 and hud._joystick.max_radius >= 64.0, "TouchJoystick enlarged for mobile play")
	_assert(hud._joystick.offset_left >= 36.0 and hud._joystick.offset_bottom <= -36.0, "TouchJoystick moved further away from screen corner")
	var normal_left: float = hud._joystick.offset_left
	var normal_bottom: float = hud._joystick.offset_bottom
	var normal_grid_right: float = hud._actions_grid.offset_right
	var normal_grid_bottom: float = hud._actions_grid.offset_bottom
	hud.set_focus_mode(true)
	_assert(
		hud.focus_mode_enabled
		and hud._joystick.offset_left >= 72.0 and hud._joystick.offset_bottom <= -64.0
		and hud._actions_grid.offset_right <= -60.0 and hud._actions_grid.offset_bottom <= -60.0
		and hud._focus_guard_rect != null and hud._focus_guard_rect.visible,
		"Focus Mode enables extra Android edge-safe margins and safe-edge frame"
	)
	hud.set_focus_mode(false)
	_assert(
		not hud.focus_mode_enabled
		and is_equal_approx(hud._joystick.offset_left, normal_left)
		and is_equal_approx(hud._joystick.offset_bottom, normal_bottom)
		and is_equal_approx(hud._actions_grid.offset_right, normal_grid_right)
		and is_equal_approx(hud._actions_grid.offset_bottom, normal_grid_bottom)
		and not hud._focus_guard_rect.visible,
		"Focus Mode disables, restores normal margins, and hides safe-edge frame"
	)
	_assert(hud._fullscreen_btn != null and not hud.is_fullscreen, "Fullscreen button exists and starts windowed")
	hud.set_fullscreen(true)
	_assert(hud.is_fullscreen and hud._fullscreen_btn.text == "EXIT\nFULL", "set_fullscreen(true) activates fullscreen UI state")
	hud.toggle_fullscreen()
	_assert(not hud.is_fullscreen and hud._fullscreen_btn.text == "FULL", "toggle_fullscreen() exits fullscreen UI state")
	var preset_file := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	var preset_text: String = preset_file.get_as_text() if preset_file != null else ""
	if preset_file != null:
		preset_file.close()
	_assert(
		preset_text.contains("window.__sacrificeFullscreen")
		and preset_text.contains("sacrifice-fs-btn")
		and preset_text.contains("manifest.webmanifest")
		and preset_text.contains("screen.orientation.lock")
		and preset_text.contains("sacrifice-rotate-banner"),
		"export_presets.cfg defines fullscreen, landscape lock, rotate prompt, and manifest"
	)
	var t_units := hud._tab_creatures_btn
	var t_spells := hud._tab_spells_btn
	var t_orders := hud._tab_orders_btn
	_assert(t_units != null and t_spells != null and t_orders != null, "All 3 spellbook tab buttons exist")
	_assert(
		is_equal_approx(t_units.custom_minimum_size.x, t_units.custom_minimum_size.y) and t_units.custom_minimum_size.x >= 50.0
		and is_equal_approx(t_spells.custom_minimum_size.x, t_spells.custom_minimum_size.y) and t_spells.custom_minimum_size.x >= 50.0
		and is_equal_approx(t_orders.custom_minimum_size.x, t_orders.custom_minimum_size.y) and t_orders.custom_minimum_size.x >= 50.0,
		"All 3 spellbook tabs are square (>=50x50)"
	)
	var col_u: Color = (t_units.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	var col_s: Color = (t_spells.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	var col_o: Color = (t_orders.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	_assert(col_u != col_s and col_s != col_o and col_u != col_o, "3 square spellbook tabs have 3 distinct colors")
	hud._spellbook_mode = 0
	hud._refresh_spellbook()
	var unit_btn0 := hud._spellbook_row.get_child(0) as Button
	var unit_btn_ok: bool = (hud._spellbook_row.get_child_count() == 11 and unit_btn0.custom_minimum_size.y >= 74.0)
	_assert(unit_btn_ok, "Units spellbook renders 11 larger buttons (>=74px tall)")
	_assert(unit_btn0.icon != null, "Units spellbook buttons display unit icon")
	hud._spellbook_mode = 1
	hud._refresh_spellbook()
	var spell_btn_ok: bool = (hud._spellbook_row.get_child_count() == 12 and (hud._spellbook_row.get_child(0) as Button).custom_minimum_size.y >= 74.0)
	_assert(spell_btn_ok, "Spells spellbook renders 12 larger buttons (>=74px tall)")
	hud._spellbook_mode = 2
	hud._refresh_spellbook()
	_assert(hud._order_buttons.size() == 3 and hud._spellbook_row.get_child_count() == 4, "Army Orders tab renders 3 order buttons + Specials button")
	hud._spellbook_mode = 0
	hud._refresh_spellbook()
	_assert(hud._cast_btn.custom_minimum_size.x >= 84.0 and hud._cast_btn.custom_minimum_size.y >= 76.0, "Action grid buttons enlarged for mobile touch")
	_assert(hud._summon_btn.icon != null and hud._manahoar_btn.icon != null, "Summon and Manahoar action buttons display unit icons")

	# 5. Select Persephone and verify ALL 51 summonable creatures instantiate cleanly as CreatureUnit
	gm.select_god(GameConstants.GOD_PERSEPHONE)
	await _wait_frames(3)
	var wiz := gm.player_wizard
	var spawned_ok: int = 0
	for u in UnitCatalog.get_all_summonable_units():
		var cu := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-26.0, 0.0, 20.0), wiz, GameConstants.ArmyOrder.GUARD, u.unit_id)
		if cu != null:
			spawned_ok += 1
			cu.queue_free()
	await _wait_frames(2)
	_assert(spawned_ok == 51, "All 51 summonable creatures instantiated cleanly as CreatureUnit")

	# 6. Verify resistance multipliers, regen, life drain, passives & death effects
	var trogg := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(0.0, 0.0, 8.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"trogg")
	var ranger := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(6.0, 0.0, 8.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"ranger")
	var fallen := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(12.0, 0.0, 8.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"fallen")
	var shrike := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(18.0, 0.0, 8.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"shrike")
	var gremlin := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(24.0, 0.0, 8.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"gremlin")
	var locust := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-12.0, 0.0, 12.0), wiz, GameConstants.ArmyOrder.GUARD, &"locust")
	var troll := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-18.0, 0.0, 12.0), wiz, GameConstants.ArmyOrder.GUARD, &"troll")
	var scythe := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-24.0, 0.0, 12.0), wiz, GameConstants.ArmyOrder.GUARD, &"scythe")
	await _wait_frames(2)

	var t_hp: float = trogg.hp
	trogg.take_damage(500.0, "direct_spell")
	_assert(is_equal_approx(trogg.hp, t_hp), "Trogg Magic Immunity blocks 100% spell damage")

	var r_hp: float = ranger.hp
	ranger.take_damage(100.0, "melee")
	_assert(is_equal_approx(ranger.hp, r_hp - 400.0), "Ranger takes 4x melee damage (-300% resist)")

	var f_hp: float = fallen.hp
	fallen.take_damage(100.0, "melee")
	_assert(is_equal_approx(fallen.hp, f_hp - 600.0), "Fallen takes 6x melee damage (-500% resist)")

	var sh_hp: float = shrike.hp
	shrike.take_damage(100.0, "direct_ranged")
	_assert(is_equal_approx(shrike.hp, sh_hp - 200.0), "Shrike L1 Flyer takes 2x ranged damage")

	var g_hp: float = gremlin.hp
	gremlin.take_damage(100.0, "melee")
	_assert(is_equal_approx(gremlin.hp, g_hp - 10.0), "Gremlin Bomber resists 90% melee damage (0.1x)")

	# Locust 87.5% life drain
	locust.hp = 100.0
	locust.on_dealt_damage(200.0)
	_assert(is_equal_approx(locust.hp, 275.0), "Locust drains 87.5% of damage dealt (+175 HP)")

	# Charnel Scythe 0 standing regen & 50% drain
	scythe.hp = 200.0
	scythe.time_since_combat = 5.0
	await _wait_frames(15)
	_assert(is_equal_approx(scythe.hp, 200.0), "Charnel Scythe has 0 standing health regen")
	scythe.on_dealt_damage(200.0)
	_assert(is_equal_approx(scythe.hp, 300.0), "Charnel Scythe drains 50% damage dealt (+100 HP)")

	# Troll Constant Regeneration
	troll.hp = 1000.0
	troll.time_since_combat = 0.0
	await _wait_frames(30)
	_assert(troll.hp > 1000.0, "Persephone Troll regenerates HP constantly even during combat")

	# Scarab pacifist Healing Beam
	if is_instance_valid(locust) and not locust.is_dead:
		locust.hp = locust.max_hp
	if is_instance_valid(scythe) and not scythe.is_dead:
		scythe.hp = scythe.max_hp
	troll.hp = 800.0
	var scarab := gm.spawn_creature(GameConstants.Team.PLAYER, troll.global_position + Vector3(0.0, 0.0, 2.0), wiz, GameConstants.ArmyOrder.GUARD, &"scarab")
	await _wait_frames(10)
	_assert(troll.hp > 1050.0, "Scarab Healing Beam heals wounded ally")
	scarab.queue_free()

	# Basilisk Petrifying Attack reduces damage taken by 50%
	var basilisk_victim := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(28.0, 0.0, 18.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"taurock")
	await _wait_frames(1)
	basilisk_victim.apply_petrify(5.0)
	var bv_hp: float = basilisk_victim.hp
	basilisk_victim.take_damage(100.0, "direct_ranged") # Taurock direct_ranged = 0.9x, petrify = 0.5x => 45
	_assert(basilisk_victim.is_immobile() and is_equal_approx(basilisk_victim.hp, bv_hp - 45.0), "Petrified unit is immobile and takes 50% damage")

	# Poison blocks regeneration
	troll.apply_poison(10.0, 5.0)
	var tp_hp: float = troll.hp
	troll.heal(200.0)
	_assert(is_equal_approx(troll.hp, tp_hp), "Poison blocks healing and regeneration")

	# Cog Steaming Death AoE damage on death
	var cog := gm.spawn_creature(GameConstants.Team.PLAYER, basilisk_victim.global_position + Vector3(1.5, 0.0, 0.0), wiz, GameConstants.ArmyOrder.GUARD, &"cog")
	await _wait_frames(1)
	var pre_cog_hp: float = basilisk_victim.hp
	cog.take_damage(2000.0, "melee")
	_assert(basilisk_victim.hp < pre_cog_hp, "Cog Steaming Death damages nearby enemy on death")

	# Mutant Healing Death AoE heal on death
	var hurt_ally := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-28.0, 0.0, 22.0), wiz, GameConstants.ArmyOrder.GUARD, &"ent")
	var mutant := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-26.5, 0.0, 22.0), wiz, GameConstants.ArmyOrder.GUARD, &"mutant")
	await _wait_frames(1)
	hurt_ally.hp = 1000.0
	mutant.take_damage(5000.0, "melee")
	_assert(is_equal_approx(hurt_ally.hp, 1450.0), "Mutant Healing Death heals nearby ally by 450 HP")

	# Netherfiend Devour boosts max HP using nearby soul
	var nf := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(0.0, 0.0, 22.0), wiz, GameConstants.ArmyOrder.GUARD, &"netherfiend")
	gm.spawn_soul(Vector3(1.0, 0.0, 22.0), GameConstants.Team.NEUTRAL)
	await _wait_frames(2)
	var nf_base_max: float = nf.max_hp
	nf.special_cd = 0.0
	_assert(nf.trigger_special() and nf.max_hp > nf_base_max, "Netherfiend Devour consumed soul and increased max HP")

	# Dragon Titan drops 5-soul corpse orb on death
	var total_souls_before: int = gm.get_total_field_souls()
	var dragon := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(20.0, 0.0, 22.0), wiz, GameConstants.ArmyOrder.GUARD, &"dragon")
	dragon.special_cd = 10.0
	await _wait_frames(1)
	dragon.take_damage(10000.0, "direct_ranged")
	await _wait_frames(1)
	_assert(gm.get_total_field_souls() == total_souls_before + 5, "5-soul Dragon Titan drops 5 total souls on death")

	# Clean extra combat units before mana & ghost tests
	for node in get_nodes_in_group("creatures"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(3)

	# 6b. Dragon Breath of Life resurrection (up to 6 souls, medium radius, highest soul value first)
	var bol_origin := Vector3(-42.0, 0.0, 35.0)
	var bol_dragon := gm.spawn_creature(GameConstants.Team.PLAYER, bol_origin, wiz, GameConstants.ArmyOrder.GUARD, &"dragon")
	await _wait_frames(1)
	bol_dragon.special_cd = 0.0
	_assert(not bol_dragon.trigger_special(), "Breath of Life does not trigger when no allied corpses are in range")
	var bol_hatchlings_empty: int = 0
	for node in get_nodes_in_group("creatures"):
		var cu := node as CreatureUnit
		if cu != null and is_instance_valid(cu) and not cu.is_dead and cu.unit_id == &"dragon_hatchling":
			bol_hatchlings_empty += 1
	_assert(bol_hatchlings_empty == 0, "Breath of Life does not spawn dragon_hatchling units")

	bol_dragon.special_cd = 10.0
	var s_ent: SoulOrb = gm.spawn_soul(bol_origin + Vector3(4.0, 0.0, 0.0), GameConstants.Team.PLAYER, 4, &"ent", 2400.0, wiz)
	var s_grem: SoulOrb = gm.spawn_soul(bol_origin + Vector3(2.0, 0.0, 0.0), GameConstants.Team.PLAYER, 3, &"gremlin", 1200.0, wiz)
	var s_troll: SoulOrb = gm.spawn_soul(bol_origin + Vector3(5.0, 0.0, 0.0), GameConstants.Team.PLAYER, 2, &"troll", 1300.0, wiz)
	var s_druid: SoulOrb = gm.spawn_soul(bol_origin + Vector3(1.5, 0.0, 0.0), GameConstants.Team.PLAYER, 1, &"druid", 800.0, wiz)
	var s_far_dragon: SoulOrb = gm.spawn_soul(bol_origin + Vector3(GameConstants.BREATH_OF_LIFE_RADIUS + 4.0, 0.0, 0.0), GameConstants.Team.PLAYER, 5, &"dragon", 5500.0, wiz)
	var s_enemy_dragon: SoulOrb = gm.spawn_soul(bol_origin + Vector3(-2.0, 0.0, 0.0), GameConstants.Team.ENEMY, 5, &"dragon", 5500.0, gm.enemy_wizard)
	var s_neutral: SoulOrb = gm.spawn_soul(bol_origin + Vector3(0.0, 0.0, 2.0), GameConstants.Team.NEUTRAL, 1, &"", 550.0, null)
	await _wait_frames(1)

	bol_dragon.special_cd = 0.0
	bol_dragon.creature_mana = bol_dragon.max_mana
	_assert(bol_dragon.trigger_special(), "Breath of Life succeeds when allied corpses are in range")
	await _wait_frames(1)
	_assert((not is_instance_valid(s_ent) or not s_ent.is_harvestable) and (not is_instance_valid(s_troll) or not s_troll.is_harvestable), "Breath of Life revives 4-soul Ent and 2-soul Troll first (6 soul budget)")
	_assert(is_instance_valid(s_grem) and s_grem.is_harvestable and is_instance_valid(s_druid) and s_druid.is_harvestable, "Breath of Life skips closer 3-soul Gremlin and leaves 1-soul Druid when budget is full")
	_assert(is_instance_valid(s_far_dragon) and s_far_dragon.is_harvestable and is_instance_valid(s_enemy_dragon) and s_enemy_dragon.is_harvestable and is_instance_valid(s_neutral) and s_neutral.is_harvestable, "Breath of Life ignores out-of-range, enemy Red, and neutral souls")

	var bol_counts: Dictionary = {}
	for node in get_nodes_in_group("creatures"):
		var cu := node as CreatureUnit
		if cu != null and is_instance_valid(cu) and not cu.is_dead and cu.team == GameConstants.Team.PLAYER:
			bol_counts[cu.unit_id] = int(bol_counts.get(cu.unit_id, 0)) + 1
	_assert(int(bol_counts.get(&"ent", 0)) == 1 and int(bol_counts.get(&"troll", 0)) == 1, "Resurrected Ent and Troll spawned as PLAYER creatures")
	_assert(int(bol_counts.get(&"gremlin", 0)) == 0 and int(bol_counts.get(&"druid", 0)) == 0 and int(bol_counts.get(&"dragon_hatchling", 0)) == 0 and int(bol_counts.get(&"dragon", 0)) == 1, "No unbudgeted units, hatchlings, or extra dragons spawned on first Breath of Life")

	# Auto-cast out of combat revives remaining Gremlin (3) + Druid (1) = 4 souls
	bol_dragon.special_cd = 0.0
	bol_dragon.creature_mana = bol_dragon.max_mana
	await _wait_frames(2)
	_assert((not is_instance_valid(s_grem) or not s_grem.is_harvestable) and (not is_instance_valid(s_druid) or not s_druid.is_harvestable), "Breath of Life auto-casts out of combat to revive remaining Gremlin and Druid")
	_assert(is_instance_valid(s_far_dragon) and s_far_dragon.is_harvestable and is_instance_valid(s_enemy_dragon) and s_enemy_dragon.is_harvestable and is_instance_valid(s_neutral) and s_neutral.is_harvestable, "Auto-cast Breath of Life still ignores out-of-range, enemy, and neutral souls")

	for node in get_nodes_in_group("creatures"):
		if is_instance_valid(node):
			node.queue_free()
	for leftover_orb in [s_far_dragon, s_enemy_dragon, s_neutral]:
		if is_instance_valid(leftover_orb):
			leftover_orb.queue_free()
	await _wait_frames(2)

	# 7. Higher-tier God Spell tests (Healing Aura, Charm, Chain Lightning, Death) with real casting times
	wiz.mana = wiz.max_mana
	_assert(wiz.cast_spell_by_id(&"healing_aura") and wiz.is_casting(), "Persephone begins casting Healing Aura zone")
	_advance_wizard_cast(wiz)
	_assert(not wiz.is_casting() and wiz.get_spell_cooldown_left(&"healing_aura") > 0.0, "Persephone finished casting Healing Aura zone")
	var victim_c := gm.spawn_creature(GameConstants.Team.ENEMY, wiz.global_position + wiz.get_forward_direction() * 8.0, gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"druid")
	await _wait_frames(2)
	wiz.mana = wiz.max_mana
	_assert(wiz.cast_spell_by_id(&"charm") and victim_c.team == GameConstants.Team.ENEMY, "Persephone Charm waits for 11.0s cast time")
	_advance_wizard_cast(wiz)
	_assert(victim_c.team == GameConstants.Team.PLAYER, "Charm converted enemy creature to PLAYER team after cast completes")
	victim_c.queue_free()

	gm.select_god(GameConstants.GOD_STRATOS)
	await _wait_frames(3)
	wiz = gm.player_wizard
	wiz.mana = wiz.max_mana
	var cl_target := gm.spawn_creature(GameConstants.Team.ENEMY, wiz.global_position + wiz.get_forward_direction() * 8.0, gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"druid")
	await _wait_frames(1)
	var cl_hp0: float = cl_target.hp
	_assert(wiz.cast_spell_by_id(&"chain_lightning") and is_equal_approx(cl_target.hp, cl_hp0), "Stratos Chain Lightning waits for 5.0s cast time")
	_advance_wizard_cast(wiz)
	_assert(cl_target.hp < cl_hp0, "Stratos Chain Lightning damaged enemy after cast completes")
	cl_target.queue_free()

	gm.select_god(GameConstants.GOD_CHARNEL)
	await _wait_frames(3)
	wiz = gm.player_wizard
	wiz.mana = wiz.max_mana
	_assert(wiz.cast_spell_by_id(&"death") and wiz.is_casting(), "Charnel begins casting Death ultimate reaper")
	_advance_wizard_cast(wiz)
	_assert(not wiz.is_casting() and wiz.get_spell_cooldown_left(&"death") > 0.0, "Charnel finished casting Death ultimate reaper")

	# 8. Canonical Sacrifice Mana Sources & Manahoar Formula (25 / 40 / 120 / 17.5*N*sum(prox))
	for node in get_nodes_in_group("creatures"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(2)

	var open_pos := Vector3(18.0, 0.0, 18.0)
	var open_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(open_info["rate"]), 0.0), "Open field grants 0.0 mana/s")
	var altar_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, gm.player_altar.global_position + Vector3(0.0, 0.0, -3.0))
	_assert(is_equal_approx(float(altar_info["rate"]), 25.0), "Altar grants 25.0 mana/s")
	var f0 := gm.fountains[0]
	var f1 := gm.fountains[1] # (36, 0, 0) — 25.5m from open_pos (<= MANAHOAR_MANALITH_FULL_RANGE)
	var f2 := gm.fountains[2] # (0, 0, 0) — 25.5m from open_pos (<= MANAHOAR_MANALITH_FULL_RANGE)
	var exp_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, f1.global_position)
	_assert(is_equal_approx(float(exp_info["rate"]), 40.0), "Exposed Fountain grants 40.0 mana/s")

	f1.set_owner_team(GameConstants.Team.PLAYER)
	var ml_p: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, f1.global_position)
	var ml_e: Dictionary = gm.get_mana_regen_info(GameConstants.Team.ENEMY, f1.global_position)
	_assert(is_equal_approx(float(ml_p["rate"]), 120.0), "Constructed Manalith grants 120.0 mana/s to owner")
	_assert(is_equal_approx(float(ml_e["rate"]), 0.0), "Constructed Manalith grants 0.0 mana/s to enemy")

	for f in gm.fountains:
		f.set_owner_team(GameConstants.Team.NEUTRAL)
	wiz.global_position = open_pos
	wiz.souls = 4
	wiz.mana = 100.0
	_assert(wiz.summon_manahoar() and wiz.is_casting(), "summon_manahoar() starts 2.0s summon cast")
	_advance_wizard_cast(wiz)
	await _wait_frames(2)
	_assert(gm.get_manahoar_count(GameConstants.Team.PLAYER) == 1, "Manahoar spawned after 2.0s cast completes")
	var mnh_no_ml: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(mnh_no_ml["rate"]), 0.0) and String(mnh_no_ml["source"]) == "Manahoar (No Manalith)", "1 Manahoar x 0 Manaliths = 0.0/s (Manahoar (No Manalith))")

	# Near Altar with Manahoar and 0 Manaliths shows hint
	var mnh_nodes := get_nodes_in_group("manahoars")
	var mnh1 := mnh_nodes[0] as CreatureUnit
	var altar_mnh_pos: Vector3 = gm.player_altar.global_position + Vector3(0.0, 0.0, -3.0)
	var prev_mnh1_pos: Vector3 = mnh1.global_position
	mnh1.global_position = altar_mnh_pos
	var altar_mnh_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, altar_mnh_pos)
	_assert(is_equal_approx(float(altar_mnh_info["rate"]), 25.0) and String(altar_mnh_info["source"]).contains("Manahoar needs Manalith"), "Altar + Manahoar with 0 Manaliths grants 25.0/s with hint")
	mnh1.global_position = prev_mnh1_pos

	f1.set_owner_team(GameConstants.Team.PLAYER)
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 17.5), "1 Manahoar x 1 nearby Manalith = 17.5/s")

	# Aura radius boundary check
	var mnh1_pos: Vector3 = mnh1.global_position
	var in_aura: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, mnh1_pos + Vector3(GameConstants.MANAHOAR_AURA_RADIUS - 0.5, 0.0, 0.0))
	var out_aura: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, mnh1_pos + Vector3(GameConstants.MANAHOAR_AURA_RADIUS + 2.0, 0.0, 0.0))
	_assert(float(in_aura["rate"]) > 0.0 and is_equal_approx(float(out_aura["rate"]), 0.0), "Manahoar aura radius boundary matches MANAHOAR_AURA_RADIUS (9.0m)")

	# Manalith proximity influence check (far from f1 tapers between 50% and 100%, back near restores 17.5/s)
	var far_pos := Vector3(-56.0, 0.0, 56.0)
	var saved_mnh1_order: int = mnh1.current_order
	mnh1.set_order(GameConstants.ArmyOrder.GUARD, far_pos)
	mnh1.global_position = far_pos
	wiz.global_position = far_pos
	var far_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, far_pos)
	var far_rate: float = float(far_info["rate"])
	_assert(
		far_rate > 0.0 and far_rate < 17.5 and far_rate >= 17.5 * GameConstants.MANAHOAR_MANALITH_MIN_FACTOR - 0.01,
		"Distant Manalith tapers Manahoar rate (got %.2f/s, expected [8.75, 17.5))" % far_rate
	)
	mnh1.global_position = open_pos
	wiz.global_position = open_pos
	mnh1.set_order(saved_mnh1_order, open_pos)
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 17.5), "Moving back within MANAHOAR_MANALITH_FULL_RANGE restores 17.5/s")

	f2.set_owner_team(GameConstants.Team.PLAYER)
	var mnh2 := gm.spawn_creature(GameConstants.Team.PLAYER, open_pos + Vector3(1.5, 0.0, 0.0), wiz, GameConstants.ArmyOrder.FOLLOW, &"manahoar")
	await _wait_frames(2)
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 70.0), "2 Manahoars x 2 nearby Manaliths = 70.0/s")

	# Manahoar resistances: 50% spell, 25% ranged
	var m_hp0: float = mnh2.hp
	mnh2.take_damage(100.0, "direct_spell")
	_assert(is_equal_approx(mnh2.hp, m_hp0 - 50.0), "Manahoar resists 50% spell damage")
	mnh2.take_damage(100.0, "direct_ranged")
	_assert(is_equal_approx(mnh2.hp, m_hp0 - 125.0), "Manahoar resists 25% ranged damage")

	# Destroy Manalith -> reverts to Exposed Fountain, halves Manahoar rate (70 -> 35)
	f2.take_damage(GameConstants.MANALITH_MAX_HP + 10.0, "melee")
	_assert(not f2.is_constructed(), "Destroyed Manalith reverted to Exposed Fountain")
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 35.0), "2 Manahoars x 1 Manalith = 35.0/s after destruction")

	# Actual wizard mana recharge over physics frames in open field with Manahoars + owned Manalith
	wiz.global_position = open_pos
	wiz.mana = 500.0
	await _wait_frames(15)
	_assert(wiz.mana > 505.0, "Wizard mana actively recharges via Manahoars over physics frames (mana=%.1f)" % wiz.mana)

	# Army GUARD order preserves Manahoar FOLLOW escort
	var escort_scythe := gm.spawn_creature(GameConstants.Team.PLAYER, open_pos + Vector3(2.0, 0.0, 0.0), wiz, GameConstants.ArmyOrder.FOLLOW, &"scythe")
	await _wait_frames(1)
	wiz.set_army_order(GameConstants.ArmyOrder.GUARD, Vector3(-40.0, 0.0, -40.0))
	_assert(
		escort_scythe.current_order == GameConstants.ArmyOrder.GUARD and mnh1.current_order == GameConstants.ArmyOrder.FOLLOW and mnh2.current_order == GameConstants.ArmyOrder.FOLLOW,
		"Army GUARD order sends combat units to guard while Manahoars stay in FOLLOW escort"
	)
	escort_scythe.queue_free()

	# Creature mana recharge near Manahoars scales faster than CREATURE_BASE_MANA_REGEN
	var test_dragon := gm.spawn_creature(GameConstants.Team.PLAYER, open_pos + Vector3(1.0, 0.0, 1.0), wiz, GameConstants.ArmyOrder.GUARD, &"dragon")
	await _wait_frames(1)
	test_dragon.creature_mana = 0.0
	test_dragon.special_cd = 20.0
	await _wait_frames(15)
	var base_gain_15f: float = GameConstants.CREATURE_BASE_MANA_REGEN * (15.0 / 60.0)
	_assert(test_dragon.creature_mana > base_gain_15f + 2.0, "Dragon mana recharges faster than base rate near Manahoars (got %.2f > %.2f)" % [test_dragon.creature_mana, base_gain_15f])
	test_dragon.queue_free()

	# Ghost Form resurrection via Manahoar (while >=1 Manalith stands)
	wiz.global_position = open_pos
	wiz.take_damage(5000.0, "melee")
	_assert(wiz.is_ghost and wiz.is_dead, "Player wizard entered Ghost Form near Manahoars")
	await _wait_frames(10)
	_assert(wiz.mana > 0.0, "Ghost wizard recharges mana directly from Manahoars on battlefield")
	wiz._resurrect()

	# 9. Ghost Form & Resurrection (Player & Enemy Wizards at structures)
	for node in get_nodes_in_group("manahoars"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(2)

	wiz.global_position = open_pos
	wiz.take_damage(5000.0, "melee")
	_assert(wiz.is_ghost and wiz.is_dead, "Player wizard entered Ghost Form on lethal damage")
	_assert(not wiz.cast_selected_spell(), "Ghost cannot cast spells")
	wiz.global_position = f1.global_position
	await _wait_frames(10)
	_assert(wiz.mana > 0.0, "Ghost recharges mana at Manalith")
	wiz.mana = wiz.max_mana - 0.05
	await _wait_frames(3)
	_assert(not wiz.is_ghost and not wiz.is_dead and is_equal_approx(wiz.hp, wiz.max_hp), "Player ghost resurrected at full HP")

	var ewiz := gm.enemy_wizard
	ewiz.take_damage(5000.0, "melee")
	_assert(ewiz.is_ghost and ewiz.is_dead, "Enemy wizard entered Ghost Form on lethal damage")
	ewiz.global_position = gm.enemy_altar.global_position + Vector3(0.0, 0.0, 3.0)
	await _wait_frames(8)
	_assert(ewiz.mana > 0.0, "Enemy ghost recharges mana at Enemy Altar")
	ewiz.mana = ewiz.max_mana - 0.01
	await _wait_frames(3)
	_assert(not ewiz.is_ghost and not ewiz.is_dead, "Enemy ghost resurrected at full mana")

	# 10. Casting Times: Mobile vs Stationary, double-cast lock, stun & cancel refunds, Enemy AI
	gm.select_god(GameConstants.GOD_PERSEPHONE)
	await _wait_frames(3)
	wiz = gm.player_wizard
	wiz.global_position = Vector3(0.0, 0.0, 26.0)
	wiz.mana = wiz.max_mana
	wiz.souls = 5
	wiz.stun_timer = 0.0
	wiz.freeze_timer = 0.0
	wiz.entangle_timer = 0.0
	_assert(wiz.cast_spell_by_id(&"wrath") and wiz.is_casting() and not wiz.cast_is_stationary, "Wrath is Mobile cast (4.0s)")
	_assert(is_equal_approx(wiz.cast_duration, 4.0), "Wrath cast_duration matches wiki 4.0s")
	_assert(not wiz.cast_spell_by_id(&"heal"), "Cannot double-cast while already casting")
	Input.action_press("move_right")
	var pre_mob_x: float = wiz.global_position.x
	await _wait_frames(5)
	_assert(wiz.global_position.x > pre_mob_x + 0.2, "Wizard can move while casting Mobile spell")
	Input.action_release("move_right")
	var mana_before_cancel: float = wiz.mana
	wiz.cancel_cast(false)
	_assert(not wiz.is_casting() and is_equal_approx(wiz.mana, wiz.max_mana), "Manual cancel refunds reserved mana")
	_assert(wiz.mana > mana_before_cancel, "Mana increased back on manual cancel")

	# Stationary spell locks movement & stun interrupts with refund
	_assert(wiz.cast_spell_by_id(&"healing_aura") and wiz.cast_is_stationary, "Healing Aura is Stationary cast (5.5s)")
	Input.action_press("move_right")
	var pre_stn_x: float = wiz.global_position.x
	await _wait_frames(5)
	_assert(is_equal_approx(wiz.global_position.x, pre_stn_x), "Wizard movement locked during Stationary cast")
	Input.action_release("move_right")
	wiz.apply_stun(1.0)
	_assert(not wiz.is_casting() and is_equal_approx(wiz.mana, wiz.max_mana), "Stun interrupts active cast and refunds mana")
	wiz.stun_timer = 0.0

	# Summon cast reserves souls & refunds on cancel
	_assert(wiz.summon_unit_by_id(&"druid") and wiz.souls == 4 and is_equal_approx(wiz.cast_duration, 2.0), "Druid summon reserves 1 soul with 2.0s cast")
	wiz.cancel_cast(false)
	_assert(wiz.souls == 5 and is_equal_approx(wiz.mana, wiz.max_mana), "Canceled summon refunds reserved soul and mana")

	# Cast bar UI appears while casting and hides when canceled
	wiz.cast_spell_by_id(&"wrath")
	hud._process(0.05)
	_assert(hud._cast_panel != null and hud._cast_panel.visible, "HUD cast progress bar visible while casting")
	wiz.cancel_cast(false)
	hud._process(0.05)
	_assert(not hud._cast_panel.visible, "HUD cast progress bar hides when cast ends")

	# Enemy Wizard AI uses casting times and drops 0 souls on death
	ewiz = gm.enemy_wizard
	ewiz.mana = ewiz.max_mana
	ewiz.souls = 3
	var enemy_sp := SpellCatalog.get_basic_attack_spell(ewiz.god_id)
	ewiz._begin_spell_cast(enemy_sp, wiz.global_position, null)
	_assert(ewiz.is_casting() and is_equal_approx(ewiz.cast_duration, enemy_sp.casting_time_s), "EnemyWizardAI respects spell casting_time_s")
	ewiz.apply_stun(0.5)
	_assert(not ewiz.is_casting(), "Stun interrupts EnemyWizardAI cast")
	ewiz.stun_timer = 0.0
	var field_before_wiz_die: int = gm.get_total_field_souls()
	ewiz.take_damage(5000.0, "melee")
	await _wait_frames(1)
	_assert(gm.get_total_field_souls() == field_before_wiz_die, "Wizards are Soulless Ones (drop 0 souls on death)")
	ewiz._resurrect()

	# 11. Red & Blue Souls system
	gm.select_god(GameConstants.GOD_JAMES)
	await _wait_frames(3)
	wiz = gm.player_wizard
	ewiz = gm.enemy_wizard
	var start_blue: int = 0
	for node in get_nodes_in_group("souls"):
		var s := node as SoulOrb
		if s != null and s.is_blue_for(GameConstants.Team.PLAYER) and s.dropped_team == GameConstants.Team.NEUTRAL:
			start_blue += 1
	_assert(start_blue == 14, "Battlefield starts with 14 Neutral Blue Souls")

	# Player creature drops Blue for Player / Red for Enemy
	var p_trogg := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(-10.0, 0.0, 52.0), wiz, GameConstants.ArmyOrder.GUARD, &"trogg")
	await _wait_frames(1)
	p_trogg.take_damage(5000.0, "melee")
	await _wait_frames(1)
	var p_dropped: SoulOrb = gm.get_nearest_blue_soul(GameConstants.Team.PLAYER, Vector3(-10.0, 0.0, 52.0), 2.0)
	_assert(p_dropped != null and p_dropped.is_red_for(GameConstants.Team.ENEMY), "Fallen player unit drops Blue soul for Player / Red soul for Enemy")
	var pre_pickup_souls: int = wiz.souls
	wiz.global_position = p_dropped.global_position + Vector3(0.5, 0.0, 0.0)
	wiz._auto_pickup_blue_souls()
	_assert(wiz.souls == pre_pickup_souls + 1, "Walking over Blue Soul auto-harvests it")

	# Multi-soul Dragon corpse credits +5 souls on harvest
	var d_corpse: SoulOrb = gm.spawn_soul(Vector3(10.0, 0.0, 52.0), GameConstants.Team.PLAYER, 5, &"dragon", 5500.0, wiz)
	await _wait_frames(1)
	pre_pickup_souls = wiz.souls
	wiz.global_position = d_corpse.global_position + Vector3(4.0, 0.0, 0.0)
	_assert(wiz.harvest_nearest_soul() and wiz.souls == pre_pickup_souls + 5, "Harvesting 5-soul Blue Dragon corpse credits +5 souls")

	# Enemy creature drops Red Soul for Player (cannot directly harvest)
	var e_cog := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(0.0, 0.0, 52.0), ewiz, GameConstants.ArmyOrder.GUARD, &"cog")
	await _wait_frames(1)
	e_cog.take_damage(5000.0, "melee")
	await _wait_frames(1)
	var red_s: SoulOrb = gm.get_nearest_red_soul(GameConstants.Team.PLAYER, Vector3(0.0, 0.0, 52.0), 2.0)
	_assert(red_s != null and not red_s.is_blue_for(GameConstants.Team.PLAYER), "Fallen enemy unit drops Red Soul for Player")
	_assert(not red_s.claim(wiz.global_position, GameConstants.Team.PLAYER), "Player cannot directly claim enemy Red Soul")

	# Bovine Intervention gibs enemy into Neutral Blue Souls
	var gib_victim := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(20.0, 0.0, 52.0), ewiz, GameConstants.ArmyOrder.GUARD, &"taurock")
	await _wait_frames(1)
	wiz.global_position = Vector3(20.0, 0.0, 57.0)
	wiz.mana = wiz.max_mana
	var sp_bovine := SpellCatalog.get_spell(&"bovine_intervention")
	SpellExecutor.cast_spell(gm, wiz, GameConstants.Team.PLAYER, sp_bovine, gib_victim.global_position)
	await _wait_frames(1)
	var gibbed_blue: SoulOrb = gm.get_nearest_blue_soul(GameConstants.Team.PLAYER, Vector3(20.0, 0.0, 52.0), 3.0)
	_assert(gibbed_blue != null and gibbed_blue.dropped_team == GameConstants.Team.NEUTRAL, "Bovine Intervention gibs enemy into Neutral Blue Souls")

	# 12. Convert Spell & Sac Doctors full lifecycle
	# A) Kill during OPERATING -> Red Soul reappears on ground
	wiz.global_position = Vector3(0.0, 0.0, 55.0)
	wiz.mana = wiz.max_mana
	wiz._harvest_cd = 0.0
	wiz._spell_cooldowns.clear()
	_assert(wiz.harvest_nearest_soul() and wiz.is_casting() and wiz.cast_id == &"convert", "harvest_nearest_soul() casts Convert (5.0s) when only Red Soul in range")
	_assert(is_equal_approx(wiz.cast_duration, 5.0), "Convert cast_duration is 5.0s")
	_advance_wizard_cast(wiz)
	await _wait_frames(2)
	var docs := get_nodes_in_group("sac_doctors")
	_assert(docs.size() == 1, "Convert spawns 1 Sac Doctor")
	var doc_op := docs[0] as SacDoctor
	_assert(doc_op.state == SacDoctor.State.OPERATING and is_equal_approx(doc_op.max_hp, 400.0) and is_equal_approx(doc_op.move_speed, 10.0), "Sac Doctor starts OPERATING with 400 HP and 10 m/s")
	_assert(is_equal_approx(doc_op.op_duration, 10.0), "1-soul creature operation time = (1+1)*5 = 10s")
	var field_before_doc_die: int = gm.get_total_field_souls()
	doc_op.take_damage(500.0, "melee")
	await _wait_frames(2)
	_assert(gm.get_total_field_souls() == field_before_doc_die + 1, "Killing Sac Doctor during OPERATING restores Red Soul")
	var restored_red: SoulOrb = gm.get_nearest_red_soul(GameConstants.Team.PLAYER, Vector3(0.0, 0.0, 52.0), 3.0)
	_assert(restored_red != null and restored_red.is_harvestable, "Restored Red Soul is harvestable/convertible again")

	# B) Complete OPERATING -> CARRYING -> kill during CARRYING frees creature at 50% HP
	wiz.mana = wiz.max_mana
	wiz._spell_cooldowns.clear()
	wiz.cast_spell_by_id(&"convert")
	_advance_wizard_cast(wiz)
	await _wait_frames(2)
	var doc_carry := get_nodes_in_group("sac_doctors")[0] as SacDoctor
	_advance_doctor(doc_carry, 0.25, 20.0, SacDoctor.State.CARRYING)
	_assert(doc_carry.state == SacDoctor.State.CARRYING, "Sac Doctor transitioned to CARRYING after OPERATING")
	var enemy_count_before: int = gm.get_army_count(GameConstants.Team.ENEMY)
	doc_carry.take_damage(500.0, "melee")
	await _wait_frames(2)
	_assert(gm.get_army_count(GameConstants.Team.ENEMY) == enemy_count_before + 1, "Killing Sac Doctor during CARRYING frees captive enemy creature")

	# C) Complete full ritual (4 Sac Doctors at Altar) -> kill assistant disrupts ritual
	var e_troll := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(-4.0, 0.0, 52.0), ewiz, GameConstants.ArmyOrder.GUARD, &"troll")
	await _wait_frames(1)
	e_troll.take_damage(5000.0, "melee")
	await _wait_frames(1)
	var red_s2: SoulOrb = gm.get_nearest_red_soul(GameConstants.Team.PLAYER, Vector3(-4.0, 0.0, 52.0), 3.0)
	wiz.global_position = red_s2.global_position + Vector3(0.0, 0.0, 2.0)
	wiz.mana = wiz.max_mana
	wiz._spell_cooldowns.clear()
	wiz.cast_spell_by_id(&"convert")
	_advance_wizard_cast(wiz)
	await _wait_frames(2)
	var doc_rit := get_nodes_in_group("sac_doctors")[0] as SacDoctor
	_advance_doctor(doc_rit, 0.25, 30.0, SacDoctor.State.RITUAL)
	await _wait_frames(1)
	_assert(doc_rit.state == SacDoctor.State.RITUAL and get_nodes_in_group("sac_doctors").size() == 4, "Altar RITUAL summons 3 assistants (4 Sac Doctors total)")
	var assistant_doc: SacDoctor = doc_rit._assistants[0]
	var enemy_before_disrupt: int = gm.get_army_count(GameConstants.Team.ENEMY)
	assistant_doc.take_damage(500.0, "melee")
	await _wait_frames(2)
	_assert(get_nodes_in_group("sac_doctors").size() == 0, "Killing an assistant Sac Doctor ends the ritual and cleans up all 4 doctors")
	_assert(gm.get_army_count(GameConstants.Team.ENEMY) == enemy_before_disrupt + 1, "Disrupting ritual frees the captive creature at 50% HP")
	_assert(gm.player_altar.active_ritual_doctor == null, "Disrupting ritual clears Altar active_ritual_doctor slot")

	# D) Full successful purification ritual credits purified souls to caster
	var e_2soul := gm.spawn_creature(GameConstants.Team.ENEMY, Vector3(4.0, 0.0, 52.0), ewiz, GameConstants.ArmyOrder.GUARD, &"scarab")
	await _wait_frames(1)
	e_2soul.take_damage(5000.0, "melee")
	await _wait_frames(1)
	var red_s3: SoulOrb = gm.get_nearest_red_soul(GameConstants.Team.PLAYER, Vector3(4.0, 0.0, 52.0), 3.0)
	_assert(red_s3 != null and red_s3.soul_count == 2, "Fallen 2-soul Scarab drops 2-soul Red Soul orb")
	wiz.global_position = red_s3.global_position + Vector3(0.0, 0.0, 2.0)
	wiz.mana = wiz.max_mana
	wiz._spell_cooldowns.clear()
	var souls_pre_conv: int = wiz.souls
	wiz.cast_spell_by_id(&"convert")
	_advance_wizard_cast(wiz)
	await _wait_frames(2)
	var doc_ok := get_nodes_in_group("sac_doctors")[0] as SacDoctor
	_assert(is_equal_approx(doc_ok.op_duration, 15.0), "2-soul Scarab operation time = (2+1)*5 = 15s")
	_advance_doctor(doc_ok, 0.5, 120.0)
	await _wait_frames(2)
	_assert(wiz.souls == souls_pre_conv + 2, "Completed Altar ritual purified and awarded +2 souls to Player")
	_assert(get_nodes_in_group("sac_doctors").size() == 0, "All 4 Sac Doctors cleaned up after ritual completes")

	# 13. Top-Down Strategic View
	_assert(InputMap.has_action("toggle_strategic_view"), "InputMap defines toggle_strategic_view action")
	gm.select_god(GameConstants.GOD_PERSEPHONE)
	await _wait_frames(3)
	wiz = gm.player_wizard
	hud = gm.hud
	_assert(
		not wiz.is_strategic_view
		and hud._strategic_bar != null and not hud._strategic_bar.visible
		and hud._strategic_overlay != null and not hud._strategic_overlay.visible
		and is_equal_approx(gm._environment.fog_density, GameConstants.DEFAULT_FOG_DENSITY),
		"Game starts in third-person view with strategic HUD hidden and default fog"
	)

	# Instant toggle ON
	wiz.set_strategic_view(true, true)
	await _wait_frames(2)
	_assert(
		wiz.is_strategic_view
		and wiz._camera.global_position.y >= GameConstants.STRATEGIC_MIN_HEIGHT
		and is_equal_approx(wiz._camera.fov, GameConstants.STRATEGIC_CAMERA_FOV)
		and is_equal_approx(gm._environment.fog_density, GameConstants.STRATEGIC_FOG_DENSITY)
		and hud._strategic_bar.visible
		and hud._strategic_overlay.visible
		and hud._strategic_btn.text == "3RD\n[M]",
		"Strategic View ON moves camera overhead, lowers fog, and shows strategic HUD"
	)

	# Smooth animated transition back to third-person
	wiz.set_strategic_view(false)
	await _wait_frames(40)
	_assert(
		not wiz.is_strategic_view
		and is_equal_approx(wiz._camera.fov, GameConstants.THIRD_PERSON_CAMERA_FOV)
		and wiz._camera.global_position.y < 10.0
		and not hud._strategic_bar.visible
		and not hud._strategic_overlay.visible
		and hud._strategic_btn.text == "MAP\n[M]",
		"Exiting Strategic View smoothly transitions back to third-person camera and hides HUD"
	)

	# Re-enter via HUD toggle and test pan/zoom/presets
	hud.toggle_strategic_view()
	wiz._snap_camera_to_active_mode()
	wiz.pan_strategic_world(Vector2(200.0, -200.0))
	_assert(
		not wiz.strategic_follow_wizard
		and is_equal_approx(wiz.strategic_focus.x, GameConstants.ARENA_HALF_EXTENT)
		and is_equal_approx(wiz.strategic_focus.z, -GameConstants.ARENA_HALF_EXTENT),
		"Panning disables follow mode and clamps focus inside arena bounds"
	)
	wiz.zoom_strategic_camera(-500.0)
	_assert(is_equal_approx(wiz.strategic_height, GameConstants.STRATEGIC_MIN_HEIGHT), "Zoom in clamps to STRATEGIC_MIN_HEIGHT")
	wiz.zoom_strategic_camera(500.0)
	_assert(is_equal_approx(wiz.strategic_height, GameConstants.STRATEGIC_MAX_HEIGHT), "Zoom out clamps to STRATEGIC_MAX_HEIGHT")
	wiz.frame_full_arena_strategic()
	_assert(
		not wiz.strategic_follow_wizard
		and wiz.strategic_focus.is_equal_approx(Vector3.ZERO)
		and is_equal_approx(wiz.strategic_height, GameConstants.STRATEGIC_FULL_MAP_HEIGHT),
		"frame_full_arena_strategic() centers arena at full overview height"
	)
	wiz.center_strategic_on_wizard()
	_assert(
		wiz.strategic_follow_wizard
		and is_equal_approx(wiz.strategic_focus.x, wiz.global_position.x)
		and is_equal_approx(wiz.strategic_focus.z, wiz.global_position.z)
		and is_equal_approx(wiz.strategic_height, GameConstants.STRATEGIC_DEFAULT_HEIGHT),
		"center_strategic_on_wizard() re-enables follow and snaps focus to wizard"
	)

	# North-Up movement regardless of wizard _yaw
	wiz.global_position = Vector3(0.0, 0.0, 20.0)
	wiz._yaw = PI * 0.5
	var pre_n_pos: Vector3 = wiz.global_position
	Input.action_press("move_forward")
	await _wait_frames(8)
	Input.action_release("move_forward")
	_assert(
		wiz.global_position.z < pre_n_pos.z - 0.5 and absf(wiz.global_position.x - pre_n_pos.x) < 0.2,
		"Strategic View movement is North-Up (-Z) independent of wizard yaw"
	)

	# Strategic tap mode: MOVE
	wiz.set_strategic_tap_mode(GameConstants.StrategicTapMode.MOVE)
	var wp_target := Vector3(12.0, 0.0, 20.0)
	var wp_start_dist: float = wiz.global_position.distance_to(wp_target)
	_assert(wiz.handle_strategic_world_tap(wp_target) and wiz.has_move_waypoint, "MOVE tap sets strategic move waypoint")
	await _wait_frames(15)
	_assert(wiz.global_position.distance_to(wp_target) < wp_start_dist - 0.5, "Wizard walks toward strategic move waypoint")
	Input.action_press("move_left")
	await _wait_frames(2)
	Input.action_release("move_left")
	_assert(not wiz.has_move_waypoint, "Manual movement input cancels strategic move waypoint")

	# Strategic tap mode: GUARD
	var strat_unit := gm.spawn_creature(GameConstants.Team.PLAYER, wiz.global_position + Vector3(2.0, 0.0, 0.0), wiz, GameConstants.ArmyOrder.FOLLOW, &"druid")
	await _wait_frames(2)
	wiz.set_strategic_tap_mode(GameConstants.StrategicTapMode.GUARD)
	var guard_target := Vector3(-20.0, 0.0, 10.0)
	_assert(wiz.handle_strategic_world_tap(guard_target), "GUARD tap issues army guard order")
	_assert(
		strat_unit.current_order == GameConstants.ArmyOrder.GUARD
		and is_equal_approx(strat_unit.guard_position.x, guard_target.x)
		and is_equal_approx(strat_unit.guard_position.z, guard_target.z)
		and wiz._guard_marker.visible
		and is_equal_approx(wiz._guard_marker.global_position.x, guard_target.x),
		"GUARD tap assigns creature guard_position and shows guard marker at tapped point"
	)
	strat_unit.queue_free()

	# Strategic tap mode: CAST
	wiz.mana = wiz.max_mana
	wiz._spell_cooldowns.clear()
	wiz.cancel_cast(true)
	wiz.set_strategic_tap_mode(GameConstants.StrategicTapMode.CAST)
	var far_cast_target: Vector3 = wiz.global_position + Vector3(40.0, 0.0, 0.0)
	_assert(wiz.handle_strategic_world_tap(far_cast_target) and wiz.is_casting(), "CAST tap begins casting selected spell")
	var cast_dist: float = Vector2(wiz.cast_target_pos.x - wiz.global_position.x, wiz.cast_target_pos.z - wiz.global_position.z).length()
	_assert(cast_dist <= 26.2, "Strategic cast target is clamped within 26m range")
	wiz.cancel_cast(false)

	# Overhead safe billboard & Ghost Form compatibility
	var bill_unit := gm.spawn_creature(GameConstants.Team.ENEMY, wiz.global_position, gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"druid")
	wiz.strategic_focus = Vector3(wiz.global_position.x, 0.0, wiz.global_position.z)
	wiz._camera.global_position = wiz.global_position + Vector3(0.0, 50.0, 0.0)
	await _wait_frames(3)
	bill_unit.queue_free()
	wiz.take_damage(5000.0, "melee")
	_assert(wiz.is_ghost, "Wizard entered Ghost Form for strategic compatibility check")
	wiz.set_strategic_view(false, true)
	wiz.toggle_strategic_view()
	_assert(wiz.is_strategic_view, "Ghost Form wizard can toggle Strategic View ON")
	wiz.set_strategic_view(false, true)

	# Clean reset back to SELECT_GOD clears strategic HUD and fog
	wiz.set_strategic_view(true, true)
	gm.open_god_selection()
	await _wait_frames(2)
	_assert(
		is_equal_approx(gm._environment.fog_density, GameConstants.DEFAULT_FOG_DENSITY)
		and not hud._strategic_bar.visible
		and not hud._strategic_overlay.visible,
		"open_god_selection() resets fog density and hides strategic HUD"
	)

	# 14. Victory, Restart & Re-open God Selection
	gm.select_god(GameConstants.GOD_JAMES)
	await _wait_frames(3)
	gm.enemy_altar.take_damage(GameConstants.ALTAR_MAX_HP + 10.0)
	_assert(gm.match_state == GameConstants.MatchState.VICTORY, "Destroying Enemy Altar triggers VICTORY")
	gm.restart_match()
	await _wait_frames(3)
	_assert(gm.match_state == GameConstants.MatchState.PLAYING and gm.player_god == GameConstants.GOD_JAMES, "restart_match() keeps chosen god")
	gm.open_god_selection()
	await _wait_frames(2)
	_assert(gm.match_state == GameConstants.MatchState.SELECT_GOD, "open_god_selection() returns to SELECT_GOD")

	print("Total checks: %d, failures: %d" % [_checks, _failures])
	if _failures > 0:
		print("=== TEST SUITE FAILED (%d failures) ===" % _failures)
		quit(1)
	else:
		print("=== ALL TESTS PASSED ===")
		quit(0)
