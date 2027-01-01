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

	# 7. Enemy Altar destruction -> Victory
	gm.enemy_altar.take_damage(GameConstants.ALTAR_MAX_HP + 10.0)
	_assert(gm.enemy_altar.is_destroyed, "Enemy altar destroyed")
	_assert(gm.match_state == GameConstants.MatchState.VICTORY, "Match state transitioned to VICTORY")

	# 8. Restart match resets state cleanly
	gm.restart_match()
	await _wait_frames(3)
	_assert(gm.match_state == GameConstants.MatchState.PLAYING, "restart_match() returned to PLAYING state")
	_assert(gm.player_wizard.souls == GameConstants.WIZARD_STARTING_SOULS, "restart_match() reset player souls")
	_assert(not gm.enemy_altar.is_destroyed, "restart_match() restored enemy altar")

	if _failures > 0:
		print("=== TEST SUITE FAILED (%d failures) ===" % _failures)
		quit(1)
	else:
		print("=== ALL TESTS PASSED ===")
		quit(0)
