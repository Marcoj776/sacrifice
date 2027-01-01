extends SceneTree

var _failures: int = 0


func _init() -> void:
	call_deferred("_run_tests")


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("ASSERT FAILED: " + message)
		print("FAIL: " + message)
	else:
		print("PASS: " + message)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _run_tests() -> void:
	print("=== Sacrifice Headless Test Suite ===")
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_assert(main_scene != null, "Loaded res://scenes/main.tscn")
	if main_scene == null:
		quit(1)
		return

	var gm := main_scene.instantiate() as GameManager
	root.add_child(gm)
	await _wait_frames(5)

	# 1. Verify initial arena & entity state
	_assert(gm.player_wizard != null, "Player wizard spawned")
	_assert(gm.enemy_wizard != null, "Enemy wizard spawned")
	_assert(gm.player_altar != null, "Player altar spawned")
	_assert(gm.enemy_altar != null, "Enemy altar spawned")
	_assert(gm.fountains.size() == 3, "3 Mana Fountains spawned")
	_assert(get_nodes_in_group("souls").size() >= 5, "Initial Soul Orbs spawned")
	_assert(gm.player_wizard.souls == GameConstants.WIZARD_STARTING_SOULS, "Player starts with 3 souls")
	_assert(is_equal_approx(gm.player_wizard.mana, GameConstants.WIZARD_MAX_MANA), "Player starts with full mana")

	var wiz := gm.player_wizard

	# 2. Arcane Bolt casting
	var mana_before_bolt: float = wiz.mana
	var bolt_ok: bool = wiz.cast_arcane_bolt()
	_assert(bolt_ok, "cast_arcane_bolt() returned true")
	_assert(wiz.mana < mana_before_bolt, "Arcane Bolt deducted mana")

	# 3. Fireball AoE casting
	var mana_before_fb: float = wiz.mana
	var fb_ok: bool = wiz.cast_fireball()
	_assert(fb_ok, "cast_fireball() returned true")
	_assert(wiz.mana < mana_before_fb, "Fireball deducted mana")

	# 4. Summon creature
	var souls_before: int = wiz.souls
	var army_before: int = gm.get_army_count(GameConstants.Team.PLAYER)
	var summon_ok: bool = wiz.summon_creature()
	await _wait_frames(2)
	_assert(summon_ok, "summon_creature() returned true")
	_assert(wiz.souls == souls_before - 1, "Summon deducted 1 soul")
	_assert(gm.get_army_count(GameConstants.Team.PLAYER) == army_before + 1, "Summon incremented player army count")

	# 5. Army Orders (FOLLOW, ATTACK, GUARD)
	wiz.set_army_order(GameConstants.ArmyOrder.ATTACK)
	var all_attack: bool = true
	for node in get_nodes_in_group("creatures"):
		var u := node as CreatureUnit
		if u != null and u.team == GameConstants.Team.PLAYER and u.current_order != GameConstants.ArmyOrder.ATTACK:
			all_attack = false
	_assert(all_attack, "ATTACK order propagated to all player creatures")

	wiz.set_army_order(GameConstants.ArmyOrder.GUARD)
	var all_guard: bool = true
	for node in get_nodes_in_group("creatures"):
		var u := node as CreatureUnit
		if u != null and u.team == GameConstants.Team.PLAYER and u.current_order != GameConstants.ArmyOrder.GUARD:
			all_guard = false
	_assert(all_guard, "GUARD order propagated to all player creatures")

	wiz.set_army_order(GameConstants.ArmyOrder.FOLLOW)
	var all_follow: bool = true
	for node in get_nodes_in_group("creatures"):
		var u := node as CreatureUnit
		if u != null and u.team == GameConstants.Team.PLAYER and u.current_order != GameConstants.ArmyOrder.FOLLOW:
			all_follow = false
	_assert(all_follow, "FOLLOW order propagated to all player creatures")

	# 6. Harvest Soul
	var test_soul := gm.spawn_soul(wiz.global_position + Vector3(2.0, 0.0, 0.0), GameConstants.Team.NEUTRAL)
	await _wait_frames(2)
	var souls_pre_harvest: int = wiz.souls
	var harvest_ok: bool = wiz.harvest_nearest_soul()
	_assert(test_soul != null, "Test soul spawned near wizard")
	_assert(harvest_ok, "harvest_nearest_soul() returned true")
	_assert(wiz.souls == souls_pre_harvest + 1, "Harvesting soul increased soul count")

	# 7. Mana Source Rates (Open Field, Altar, Exposed Fountain, Constructed Manalith)
	var open_pos := Vector3(24.0, 0.0, 18.0)
	var open_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(open_info["rate"]), 0.0), "Open field mana regen is 0.0/s")

	var altar_info: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, gm.player_altar.global_position + Vector3(0.0, 0.0, -3.0))
	_assert(is_equal_approx(float(altar_info["rate"]), GameConstants.ALTAR_MANA_REGEN), "Own Altar mana regen is 2.5/s")

	var f0 := gm.fountains[0]
	var f1 := gm.fountains[1]
	f0.set_owner_team(GameConstants.Team.NEUTRAL)
	f1.set_owner_team(GameConstants.Team.NEUTRAL)
	var exp_p: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, f0.global_position)
	var exp_e: Dictionary = gm.get_mana_regen_info(GameConstants.Team.ENEMY, f0.global_position)
	_assert(is_equal_approx(float(exp_p["rate"]), GameConstants.EXPOSED_FOUNTAIN_MANA_REGEN), "Exposed Fountain gives 4.0/s to Player")
	_assert(is_equal_approx(float(exp_e["rate"]), GameConstants.EXPOSED_FOUNTAIN_MANA_REGEN), "Exposed Fountain gives 4.0/s to Enemy")

	f0.set_owner_team(GameConstants.Team.PLAYER)
	var ml_p: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, f0.global_position)
	var ml_e: Dictionary = gm.get_mana_regen_info(GameConstants.Team.ENEMY, f0.global_position)
	_assert(f0.is_constructed(), "f0 constructed as Player Manalith")
	_assert(is_equal_approx(float(ml_p["rate"]), GameConstants.MANALITH_MANA_REGEN), "Constructed Manalith gives 12.0/s to owner")
	_assert(is_equal_approx(float(ml_e["rate"]), 0.0), "Constructed Manalith gives 0.0/s to enemy")

	# 8. Manahoar Pacifism, Channeling Formula, Resistances & Manalith Destruction
	f0.set_owner_team(GameConstants.Team.NEUTRAL)
	f1.set_owner_team(GameConstants.Team.NEUTRAL)
	gm.fountains[2].set_owner_team(GameConstants.Team.NEUTRAL)
	wiz.global_position = open_pos
	wiz.souls = 4
	wiz.mana = 50.0
	wiz._manahoar_cd = 0.0
	await _wait_frames(1)

	var mnh_ok: bool = wiz.summon_manahoar()
	await _wait_frames(2)
	_assert(mnh_ok, "summon_manahoar() returned true")
	_assert(wiz.souls == 3, "Manahoar deducted 1 soul")
	_assert(is_equal_approx(wiz.mana, 49.0), "Manahoar deducted 1 mana")
	_assert(gm.get_manahoar_count(GameConstants.Team.PLAYER) == 1, "1 Player Manahoar active")

	var mnh_zero: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(mnh_zero["rate"]), 0.0), "Manahoar yields 0.0/s with 0 owned Manaliths")

	f0.set_owner_team(GameConstants.Team.PLAYER)
	var mnh_1x1: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(mnh_1x1["rate"]), 1.6), "1 Manahoar x 1 Manalith yields 1.6/s")

	f1.set_owner_team(GameConstants.Team.PLAYER)
	var mnh2 := gm.spawn_creature(GameConstants.Team.PLAYER, open_pos + Vector3(1.5, 0.0, 0.0), wiz, GameConstants.ArmyOrder.FOLLOW, GameConstants.UnitKind.MANAHOAR)
	await _wait_frames(2)
	var mnh_2x2: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(mnh_2x2["rate"]), 6.4), "2 Manahoars x 2 Manaliths yields 6.4/s")

	# Spell & ranged resistance check on Manahoar
	var mnh_hp_0: float = mnh2.hp
	mnh2.take_damage(20.0, "spell")
	_assert(is_equal_approx(mnh2.hp, mnh_hp_0 - 10.0), "Manahoar resists 50% spell damage")
	mnh2.take_damage(20.0, "ranged")
	_assert(is_equal_approx(mnh2.hp, mnh_hp_0 - 25.0), "Manahoar resists 25% ranged damage")

	# Pacifism check: isolate Manahoar from Warriors and verify it does not attack adjacent enemy
	for node in get_nodes_in_group("creatures"):
		var u := node as CreatureUnit
		if u != null and not u.is_manahoar() and u.team == GameConstants.Team.PLAYER:
			u.set_order(GameConstants.ArmyOrder.GUARD, Vector3(-28.0, 0.0, 26.0))
			u.global_position = Vector3(-28.0, 0.0, 26.0)
	var dummy_enemy := gm.spawn_creature(GameConstants.Team.ENEMY, mnh2.global_position + Vector3(1.0, 0.0, 0.0), gm.enemy_wizard, GameConstants.ArmyOrder.GUARD, GameConstants.UnitKind.WARRIOR)
	await _wait_frames(1)
	var dummy_start_hp: float = dummy_enemy.hp
	mnh2.set_order(GameConstants.ArmyOrder.GUARD, mnh2.global_position)
	await _wait_frames(20)
	_assert(mnh2.is_manahoar() and is_equal_approx(dummy_enemy.hp, dummy_start_hp), "Manahoar stayed pacifist (did not damage adjacent enemy)")
	dummy_enemy.queue_free()

	# Destroy Manalith -> reverts to Exposed Fountain and cuts Manahoar rate in half (6.4 -> 3.2)
	f1.take_damage(GameConstants.MANALITH_MAX_HP + 10.0, "melee")
	_assert(not f1.is_constructed(), "Destroyed Manalith reverted to Exposed Fountain")
	var mnh_2x1: Dictionary = gm.get_mana_regen_info(GameConstants.Team.PLAYER, open_pos)
	_assert(is_equal_approx(float(mnh_2x1["rate"]), 3.2), "2 Manahoars x 1 Manalith yields 3.2/s after destruction")

	# 9. Ghost Form & Resurrection (Player Wizard)
	# Remove nearby Manahoars first so open_pos has zero mana regen
	for node in get_nodes_in_group("manahoars"):
		if is_instance_valid(node):
			node.queue_free()
	await _wait_frames(2)

	wiz.global_position = open_pos
	wiz.mana = 75.0
	wiz.take_damage(500.0)
	_assert(wiz.is_ghost, "Player wizard entered Ghost Form on lethal damage")
	_assert(wiz.is_dead, "Player ghost is flagged is_dead (untargetable)")
	_assert(is_equal_approx(wiz.mana, 0.0), "Player ghost resets mana to 0 on death")
	_assert(not wiz.cast_arcane_bolt(), "Ghost cannot cast Arcane Bolt")
	_assert(not wiz.summon_manahoar(), "Ghost cannot summon Manahoar")

	await _wait_frames(10)
	_assert(wiz.is_ghost and is_equal_approx(wiz.mana, 0.0), "Ghost gets 0 mana regen in open field")

	# Move ghost onto Player Manalith -> recharges and resurrects in place once mana reaches max
	var revive_pos: Vector3 = f0.global_position
	wiz.global_position = revive_pos
	await _wait_frames(12)
	_assert(wiz.mana > 0.0, "Ghost recharges mana at owned Manalith")
	wiz.mana = wiz.max_mana - 0.05
	await _wait_frames(3)
	_assert(not wiz.is_ghost and not wiz.is_dead, "Player ghost resurrected at full mana")
	_assert(is_equal_approx(wiz.hp, wiz.max_hp), "Player wizard resurrected at full HP")
	_assert(is_equal_approx(wiz.mana, wiz.max_mana), "Player wizard resurrected at 100% mana")
	_assert(wiz.global_position.distance_to(revive_pos) < 0.5, "Player ghost resurrected in place at mana source")

	# 10. Ghost Form & Resurrection (Enemy Wizard)
	var ewiz := gm.enemy_wizard
	ewiz.take_damage(500.0)
	_assert(ewiz.is_ghost and ewiz.is_dead, "Enemy wizard entered Ghost Form on lethal damage")
	ewiz.global_position = gm.enemy_altar.global_position + Vector3(0.0, 0.0, 3.0)
	await _wait_frames(8)
	_assert(ewiz.mana > 0.0, "Enemy ghost recharges mana at Enemy Altar")
	ewiz.mana = ewiz.max_mana - 0.01
	await _wait_frames(3)
	_assert(not ewiz.is_ghost and not ewiz.is_dead, "Enemy ghost resurrected at full mana")

	# 11. Enemy Altar destruction -> Victory
	gm.enemy_altar.take_damage(GameConstants.ALTAR_MAX_HP + 10.0)
	_assert(gm.enemy_altar.is_destroyed, "Enemy altar destroyed")
	_assert(gm.match_state == GameConstants.MatchState.VICTORY, "Match state transitioned to VICTORY")

	# 12. Restart match resets state cleanly
	gm.restart_match()
	await _wait_frames(3)
	_assert(gm.match_state == GameConstants.MatchState.PLAYING, "restart_match() returned to PLAYING state")
	_assert(gm.player_wizard.souls == GameConstants.WIZARD_STARTING_SOULS, "restart_match() reset player souls")
	_assert(not gm.player_wizard.is_ghost, "restart_match() reset ghost state")
	_assert(not gm.enemy_altar.is_destroyed, "restart_match() restored enemy altar")

	if _failures > 0:
		print("=== TEST SUITE FAILED (%d failures) ===" % _failures)
		quit(1)
	else:
		print("=== ALL TESTS PASSED ===")
		quit(0)
