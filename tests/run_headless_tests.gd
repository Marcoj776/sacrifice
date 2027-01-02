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


func _run_tests() -> void:
	print("=== Sacrifice Headless Test Suite ===")

	# 1. Verify old generic basic unit ("warrior") is deleted
	_assert(not UnitCatalog.has_unit(&"warrior"), "Old generic warrior unit is deleted from UnitCatalog")
	_assert(UnitCatalog.get_all_summonable_units().size() == 51, "UnitCatalog contains exactly 51 summonable creatures")
	_assert(UnitCatalog.has_unit(&"dragon_hatchling"), "UnitCatalog includes helper dragon_hatchling")
	_assert(SpellCatalog.get_all_spells().size() == 47, "SpellCatalog contains 45 god spells + 2 universal spells")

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
				if other["id"] == "dragon_hatchling":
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
			_assert(mismatches == 0, "100%% stat parity verified across all %d reference creatures (mismatches=%d)" % [ref_list.size(), mismatches])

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
		_assert(wiz.available_spells.size() == 11, "%s grants 11 spells (9 + Heal/Speed Up)" % god_id)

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

		# Cast L1 BA spell, L2 Shield spell, Heal, and Speed Up
		var ba_sp := SpellCatalog.get_basic_attack_spell(god_id)
		var sh_sp := SpellCatalog.get_shield_spell(god_id)
		wiz.mana = wiz.max_mana
		wiz.hp = 1000.0
		_assert(wiz.cast_spell_by_id(ba_sp.spell_id), "%s cast L1 BA %s" % [god_id, ba_sp.display_name])
		_assert(wiz.cast_spell_by_id(sh_sp.spell_id), "%s cast L2 Shield %s" % [god_id, sh_sp.display_name])
		_assert(wiz.shield_timer > 0.0, "%s shield timer active after %s" % [god_id, sh_sp.display_name])
		_assert(wiz.cast_spell_by_id(&"heal") and wiz.hp > 1000.0, "%s cast Heal" % god_id)
		_assert(wiz.cast_spell_by_id(&"speed_up") and wiz.speed_buff_timer > 0.0, "%s cast Speed Up" % god_id)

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
	_assert(gm.get_army_count(GameConstants.Team.ENEMY) >= 1, "Enemy wizard actively summons creatures during opening")

	# Active combat check: place enemy within spell range and verify it damages the player
	e_wiz.global_position = p_wiz.global_position + Vector3(0.0, 0.0, -14.0)
	e_wiz.mana = 1200.0
	e_wiz._spell_cd = 0.0
	e_wiz._recharging_mana = false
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
	var unit_btn_ok: bool = (hud._spellbook_row.get_child_count() == 11 and (hud._spellbook_row.get_child(0) as Button).custom_minimum_size.y >= 74.0)
	_assert(unit_btn_ok, "Units spellbook renders 11 larger buttons (>=74px tall)")
	hud._spellbook_mode = 1
	hud._refresh_spellbook()
	var spell_btn_ok: bool = (hud._spellbook_row.get_child_count() == 11 and (hud._spellbook_row.get_child(0) as Button).custom_minimum_size.y >= 74.0)
	_assert(spell_btn_ok, "Spells spellbook renders 11 larger buttons (>=74px tall)")
	hud._spellbook_mode = 2
	hud._refresh_spellbook()
	_assert(hud._order_buttons.size() == 3 and hud._spellbook_row.get_child_count() == 4, "Army Orders tab renders 3 order buttons + Specials button")
	hud._spellbook_mode = 0
	hud._refresh_spellbook()
	_assert(hud._cast_btn.custom_minimum_size.x >= 84.0 and hud._cast_btn.custom_minimum_size.y >= 76.0, "Action grid buttons enlarged for mobile touch")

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

	# Dragon Titan drops 5 souls on death
	var souls_before: int = get_nodes_in_group("souls").size()
	var dragon := gm.spawn_creature(GameConstants.Team.PLAYER, Vector3(20.0, 0.0, 22.0), wiz, GameConstants.ArmyOrder.GUARD, &"dragon")
	await _wait_frames(1)
	dragon.take_damage(10000.0, "direct_ranged")
	await _wait_frames(1)
	_assert(get_nodes_in_group("souls").size() >= souls_before + 5, "5-soul Dragon Titan drops 5 souls on death")

	# Clean extra combat units before mana & ghost tests
	for node in get_nodes_in_group("creatures"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(3)

	# 7. Higher-tier God Spell tests (Healing Aura, Charm, Chain Lightning, Death)
	wiz.mana = wiz.max_mana
	_assert(wiz.cast_spell_by_id(&"healing_aura"), "Persephone cast Healing Aura zone")
	var victim_c := gm.spawn_creature(GameConstants.Team.ENEMY, wiz.global_position + wiz.get_forward_direction() * 8.0, gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"druid")
	await _wait_frames(2)
	wiz.mana = wiz.max_mana
	_assert(wiz.cast_spell_by_id(&"charm"), "Persephone cast Charm")
	_assert(victim_c.team == GameConstants.Team.PLAYER, "Charm converted enemy creature to PLAYER team")
	victim_c.queue_free()

	gm.select_god(GameConstants.GOD_STRATOS)
	await _wait_frames(3)
	wiz = gm.player_wizard
	wiz.mana = wiz.max_mana
	var cl_target := gm.spawn_creature(GameConstants.Team.ENEMY, wiz.global_position + wiz.get_forward_direction() * 8.0, gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, &"druid")
	await _wait_frames(1)
	var cl_hp0: float = cl_target.hp
	_assert(wiz.cast_spell_by_id(&"chain_lightning") and cl_target.hp < cl_hp0, "Stratos Chain Lightning damaged enemy")
	cl_target.queue_free()

	gm.select_god(GameConstants.GOD_CHARNEL)
	await _wait_frames(3)
	wiz = gm.player_wizard
	wiz.mana = wiz.max_mana
	_assert(wiz.cast_spell_by_id(&"death"), "Charnel cast Death ultimate reaper")

	# 8. Canonical Sacrifice Mana Sources & Manahoar Formula (25 / 40 / 120 / 17.5*N*M)
	for node in get_nodes_in_group("creatures"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(2)

	var open_pos := Vector3(24.0, 0.0, 24.0)
	var open_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(open_info["rate"]), 0.0), "Open field grants 0.0 mana/s")
	var altar_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, gm.player_altar.global_position + Vector3(0.0, 0.0, -3.0))
	_assert(is_equal_approx(float(altar_info["rate"]), 25.0), "Altar grants 25.0 mana/s")
	var f0 := gm.fountains[0]
	var f1 := gm.fountains[1]
	var exp_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, f0.global_position)
	_assert(is_equal_approx(float(exp_info["rate"]), 40.0), "Exposed Fountain grants 40.0 mana/s")

	f0.set_owner_team(GameConstants.Team.PLAYER)
	var ml_p: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, f0.global_position)
	var ml_e: Dictionary = gm.get_mana_regen_info(GameConstants.Team.ENEMY, f0.global_position)
	_assert(is_equal_approx(float(ml_p["rate"]), 120.0), "Constructed Manalith grants 120.0 mana/s to owner")
	_assert(is_equal_approx(float(ml_e["rate"]), 0.0), "Constructed Manalith grants 0.0 mana/s to enemy")

	for f in gm.fountains:
		f.set_owner_team(GameConstants.Team.NEUTRAL)
	wiz.global_position = open_pos
	wiz.souls = 4
	wiz.mana = 100.0
	_assert(wiz.summon_manahoar(), "summon_manahoar() succeeded")
	await _wait_frames(2)
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 0.0), "1 Manahoar x 0 Manaliths = 0.0/s")

	f0.set_owner_team(GameConstants.Team.PLAYER)
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 17.5), "1 Manahoar x 1 Manalith = 17.5/s")

	f1.set_owner_team(GameConstants.Team.PLAYER)
	var mnh2 := gm.spawn_creature(GameConstants.Team.PLAYER, open_pos + Vector3(1.5, 0.0, 0.0), wiz, GameConstants.ArmyOrder.FOLLOW, &"manahoar")
	await _wait_frames(2)
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 70.0), "2 Manahoars x 2 Manaliths = 70.0/s")

	# Manahoar resistances: 50% spell, 25% ranged
	var m_hp0: float = mnh2.hp
	mnh2.take_damage(100.0, "direct_spell")
	_assert(is_equal_approx(mnh2.hp, m_hp0 - 50.0), "Manahoar resists 50% spell damage")
	mnh2.take_damage(100.0, "direct_ranged")
	_assert(is_equal_approx(mnh2.hp, m_hp0 - 125.0), "Manahoar resists 25% ranged damage")

	# Destroy Manalith -> reverts to Exposed Fountain, halves Manahoar rate (70 -> 35)
	f1.take_damage(GameConstants.MANALITH_MAX_HP + 10.0, "melee")
	_assert(not f1.is_constructed(), "Destroyed Manalith reverted to Exposed Fountain")
	_assert(is_equal_approx(float(gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)["rate"]), 35.0), "2 Manahoars x 1 Manalith = 35.0/s after destruction")

	# 9. Ghost Form & Resurrection (Player & Enemy Wizards)
	for node in get_nodes_in_group("manahoars"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(2)

	wiz.global_position = open_pos
	wiz.take_damage(5000.0, "melee")
	_assert(wiz.is_ghost and wiz.is_dead, "Player wizard entered Ghost Form on lethal damage")
	_assert(not wiz.cast_selected_spell(), "Ghost cannot cast spells")
	wiz.global_position = f0.global_position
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

	# 10. Victory, Restart & Re-open God Selection
	gm.enemy_altar.take_damage(GameConstants.ALTAR_MAX_HP + 10.0)
	_assert(gm.match_state == GameConstants.MatchState.VICTORY, "Destroying Enemy Altar triggers VICTORY")
	gm.restart_match()
	await _wait_frames(3)
	_assert(gm.match_state == GameConstants.MatchState.PLAYING and gm.player_god == GameConstants.GOD_CHARNEL, "restart_match() keeps chosen god")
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
