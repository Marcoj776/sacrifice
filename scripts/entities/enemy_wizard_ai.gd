class_name EnemyWizardAI
extends CharacterBody3D

var team: int = GameConstants.Team.ENEMY
var god_id: StringName = GameConstants.GOD_PYRO
var last_dead_unit_id: StringName = &""

var max_hp: float = GameConstants.WIZARD_MAX_HP
var hp: float = GameConstants.WIZARD_MAX_HP
var max_mana: float = GameConstants.WIZARD_MAX_MANA
var mana: float = GameConstants.WIZARD_MAX_MANA
var mana_regen: float = 0.0
var active_mana_source: String = "No Mana Source"
var souls: int = GameConstants.ENEMY_STARTING_SOULS
var is_dead: bool = false
var is_ghost: bool = false

var shield_timer: float = 0.0
var shield_reduction: float = 0.0
var shield_spell_id: StringName = &""
var speed_buff_timer: float = 0.0
var speed_buff_mult: float = 1.0
var stun_timer: float = 0.0
var entangle_timer: float = 0.0
var freeze_timer: float = 0.0
var pending_thaw_damage: float = 0.0
var burn_timer: float = 0.0
var burn_dps: float = 0.0
var poison_timer: float = 0.0
var poison_dps: float = 0.0

var game_manager: Node = null

enum CastKind {
	NONE = 0,
	SPELL = 1,
	SUMMON = 2,
}

var cast_kind: int = CastKind.NONE
var cast_id: StringName = &""
var cast_display_name: String = ""
var cast_elapsed: float = 0.0
var cast_duration: float = 0.0
var cast_is_stationary: bool = false
var cast_target_pos: Vector3 = Vector3.ZERO
var cast_target_node: Node3D = null
var cast_target_soul: SoulOrb = null
var cast_mana_reserved: float = 0.0
var cast_souls_reserved: int = 0
var cast_color: Color = Color(1.0, 0.45, 0.36)

var _spell_cd: float = 1.0
var _cc_spell_cd: float = 4.0
var _summon_cd: float = 1.2
var _convert_cd: float = 0.0
var _harvest_cd: float = 0.5
var _order_cd: float = 0.0
var _recharging_mana: bool = false
var _current_army_order: int = GameConstants.ArmyOrder.FOLLOW
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0
var _ghost_bob_time: float = 0.0
var _knockback: Vector3 = Vector3.ZERO
var _visual_root: Node3D
var _robe_mat: StandardMaterial3D
var _ghost_visual_root: Node3D
var _cast_ring: MeshInstance3D
var _cast_ring_mat: StandardMaterial3D
var _hp_bar_root: Node3D
var _hp_fill: MeshInstance3D


func _ready() -> void:
	hp = max_hp
	mana = minf(GameConstants.ENEMY_STARTING_MANA, max_mana)
	collision_layer = GameConstants.LAYER_ENEMY
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_PLAYER
	_build_collision()
	_build_visuals()
	_build_ghost_visuals()
	configure_god(god_id)
	_update_hp_bar()


func configure_god(new_god_id: StringName) -> void:
	god_id = new_god_id
	last_dead_unit_id = &""
	if _robe_mat != null:
		_robe_mat.albedo_color = GameConstants.god_color(god_id)
		_robe_mat.emission = GameConstants.god_color(god_id)


func _physics_process(delta: float) -> void:
	if is_dead and not is_ghost:
		return

	_update_mana_from_sources()
	mana = minf(mana + mana_regen * delta, max_mana)

	if is_ghost:
		_ghost_bob_time += delta * 3.5
		if _ghost_visual_root != null:
			_ghost_visual_root.position.y = 0.55 + sin(_ghost_bob_time) * 0.22
		if mana >= max_mana - 0.01:
			_resurrect()
			return
		var target_src: Vector3 = global_position
		if game_manager != null and game_manager.has_method("get_nearest_mana_source_pos"):
			target_src = game_manager.call("get_nearest_mana_source_pos", team, global_position)
		var to_src: Vector3 = target_src - global_position
		to_src.y = 0.0
		velocity = to_src.normalized() * GameConstants.WIZARD_GHOST_MOVE_SPEED if to_src.length() > 1.8 else Vector3.ZERO
		velocity.y = 0.0
		move_and_slide()
		global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
		global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
		global_position.y = 0.0
		return

	_tick_statuses(delta)
	_spell_cd = maxf(_spell_cd - delta, 0.0)
	_cc_spell_cd = maxf(_cc_spell_cd - delta, 0.0)
	_summon_cd = maxf(_summon_cd - delta, 0.0)
	_convert_cd = maxf(_convert_cd - delta, 0.0)
	_harvest_cd = maxf(_harvest_cd - delta, 0.0)
	_order_cd = maxf(_order_cd - delta, 0.0)
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = 2.2
		_strafe_dir = -_strafe_dir
	_knockback = _knockback.move_toward(Vector3.ZERO, 20.0 * delta)

	if game_manager == null:
		return

	_tick_casting(delta)

	# Harvest ONLY Blue Souls (neutral or friendly) fairly using the same range & cooldown as the player
	if _harvest_cd <= 0.0 and game_manager.has_method("get_nearest_blue_soul"):
		var blue_obj: SoulOrb = game_manager.call("get_nearest_blue_soul", team, global_position, GameConstants.HARVEST_RANGE)
		if blue_obj != null and is_instance_valid(blue_obj):
			var count: int = maxi(blue_obj.soul_count, 1)
			if blue_obj.claim(global_position, team):
				souls += count
				_harvest_cd = GameConstants.HARVEST_COOLDOWN

	# Mana recharge hysteresis: retreat to recharge below 260, resume fight once >= 900
	if not _recharging_mana and mana < 260.0:
		_recharging_mana = true
	elif _recharging_mana and mana >= 900.0:
		_recharging_mana = false

	var owned_manaliths: int = int(game_manager.call("get_owned_manalith_count", team))
	var manahoar_count: int = int(game_manager.call("get_manahoar_count", team))
	var combat_count: int = int(game_manager.call("get_army_count", team)) - manahoar_count

	var nearest_threat := _find_nearest_player_entity(28.0)
	var altar_threat := _find_threat_near_own_altar(24.0)
	var combat_target: Node3D = altar_threat if altar_threat != null else nearest_threat

	var can_start_cast: bool = (not is_casting() and stun_timer <= 0.0 and freeze_timer <= 0.0)

	# Summon a Manahoar once the AI owns a Manalith, else summon a god-aligned creature
	if can_start_cast and _summon_cd <= 0.0 and owned_manaliths >= 1 and manahoar_count < 1 and souls >= 1 and mana >= 1.0:
		var mnh := UnitCatalog.get_unit(&"manahoar")
		if mnh != null:
			_begin_summon_cast(mnh)
			can_start_cast = false
	elif can_start_cast and _summon_cd <= 0.0 and not _recharging_mana and combat_count < GameConstants.ENEMY_MAX_CREATURES:
		var chosen := _choose_creature_to_summon(combat_count, owned_manaliths)
		if chosen != null:
			_begin_summon_cast(chosen)
			can_start_cast = false

	# Convert nearby Red Soul (fallen player creature) if affordable and altar intact
	if can_start_cast and _convert_cd <= 0.0 and not _recharging_mana and game_manager.has_method("get_nearest_red_soul"):
		var altar_ok: bool = false
		if game_manager.has_method("get_altar"):
			var own_altar: Node3D = game_manager.call("get_altar", team)
			altar_ok = (own_altar != null and is_instance_valid(own_altar) and own_altar.get("is_destroyed") != true)
		var conv_sp := SpellCatalog.get_spell(&"convert")
		if altar_ok and conv_sp != null and mana >= conv_sp.mana_cost:
			var red_obj: SoulOrb = game_manager.call("get_nearest_red_soul", team, global_position, GameConstants.HARVEST_RANGE)
			if red_obj != null and is_instance_valid(red_obj) and not red_obj.is_converting:
				_begin_spell_cast(conv_sp, red_obj.global_position, red_obj, null)
				can_start_cast = false

	# Dynamic army orders (Manahoars keep following the wizard on both FOLLOW and ATTACK)
	var desired_order: int = GameConstants.ArmyOrder.FOLLOW
	if combat_count >= 3 or nearest_threat != null or altar_threat != null or _is_player_wizard_incapacitated():
		desired_order = GameConstants.ArmyOrder.ATTACK
	var order_changed: bool = (desired_order != _current_army_order)
	if order_changed or _order_cd <= 0.0:
		_current_army_order = desired_order
		_order_cd = 1.0 if order_changed else 1.5
		game_manager.call("issue_army_order", team, _current_army_order, global_position)

	# Self-Heal and Self-Shield when wounded
	if can_start_cast and _spell_cd <= 0.0 and hp < max_hp * 0.65:
		var heal_sp := SpellCatalog.get_spell(&"heal")
		if heal_sp != null and mana >= heal_sp.mana_cost:
			_begin_spell_cast(heal_sp, global_position, null, null)
			can_start_cast = false
	elif can_start_cast and _spell_cd <= 0.0 and hp < max_hp * 0.78 and shield_timer <= 0.0 and (nearest_threat != null or altar_threat != null):
		var shield_sp := SpellCatalog.get_shield_spell(god_id)
		if shield_sp != null and mana >= shield_sp.mana_cost:
			_begin_spell_cast(shield_sp, global_position, null, null)
			can_start_cast = false

	# Offensive spells (Level 3 CC when healthy on mana, otherwise Basic Attack spell)
	if can_start_cast and combat_target != null and _spell_cd <= 0.0:
		var d_cast: float = _horiz_dist(global_position, combat_target.global_position)
		if d_cast <= 22.0:
			if _cc_spell_cd <= 0.0 and mana >= 750.0 and not (combat_target is Altar) and not (combat_target is ManaFountain):
				var cc_sp := _get_cc_spell()
				if cc_sp != null and mana >= cc_sp.mana_cost:
					_begin_spell_cast(cc_sp, combat_target.global_position, null, combat_target)
					can_start_cast = false
			if can_start_cast and _spell_cd <= 0.0:
				var atk_sp := SpellCatalog.get_basic_attack_spell(god_id)
				if atk_sp != null and mana >= atk_sp.mana_cost:
					_begin_spell_cast(atk_sp, combat_target.global_position, null, combat_target)
					can_start_cast = false

	# Active movement priority (never camps in base)
	var desired_pos: Vector3 = global_position
	var has_move_target: bool = false
	var capturing_neutral: bool = _is_capturing_neutral_fountain()

	if _recharging_mana:
		desired_pos = _find_best_recharge_pos()
		has_move_target = true
	elif altar_threat != null:
		desired_pos = _compute_combat_move_pos(altar_threat, 8.5, 16.0, false)
		has_move_target = true
	elif nearest_threat != null and (mana >= 200.0 or combat_count >= 1):
		desired_pos = _compute_combat_move_pos(nearest_threat, 8.5, 18.0, capturing_neutral)
		has_move_target = true
	elif owned_manaliths == 0:
		var first_fountain: Vector3 = _find_nearest_unowned_fountain_pos(false)
		if first_fountain != Vector3.INF:
			desired_pos = first_fountain
			has_move_target = true

	if not has_move_target and souls < 2 and combat_count < 3 and game_manager.has_method("get_nearest_blue_soul"):
		var map_soul: SoulOrb = game_manager.call("get_nearest_blue_soul", team, global_position, 45.0)
		if map_soul != null and is_instance_valid(map_soul):
			desired_pos = map_soul.global_position
			has_move_target = true

	if not has_move_target and owned_manaliths < 2:
		var second_fountain: Vector3 = _find_nearest_unowned_fountain_pos(true)
		if second_fountain != Vector3.INF and _horiz_dist(global_position, second_fountain) <= 55.0:
			desired_pos = second_fountain
			has_move_target = true

	if not has_move_target:
		desired_pos = _find_offensive_push_target()

	var immobile: bool = stun_timer > 0.0 or entangle_timer > 0.0 or freeze_timer > 0.0 or (is_casting() and cast_is_stationary)
	var to_dest: Vector3 = desired_pos - global_position
	to_dest.y = 0.0
	var move_vel := Vector3.ZERO
	if not immobile and to_dest.length() > 1.2:
		var spd: float = GameConstants.ENEMY_MOVE_SPEED * (speed_buff_mult if speed_buff_timer > 0.0 else 1.0)
		var move_dir: Vector3 = to_dest.normalized()
		if is_on_wall():
			var side := Vector3(-move_dir.z, 0.0, move_dir.x) * _strafe_dir
			move_dir = (move_dir * 0.35 + side).normalized()
		move_vel = move_dir * spd

	if combat_target != null and _horiz_dist(global_position, combat_target.global_position) <= 24.0:
		var to_e: Vector3 = combat_target.global_position - global_position
		to_e.y = 0.0
		if to_e.length_squared() > 0.05 and _visual_root != null:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-to_e.x, -to_e.z), 8.0 * delta)
	elif move_vel.length_squared() > 0.05 and _visual_root != null:
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-move_vel.x, -move_vel.z), 8.0 * delta)

	velocity = move_vel + _knockback
	velocity.y = 0.0
	move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
	global_position.y = 0.0

	if _cast_ring != null:
		_cast_ring.visible = is_casting()
		if _cast_ring.visible:
			var p: float = clampf(cast_elapsed / maxf(cast_duration, 0.01), 0.0, 1.0)
			var sc: float = lerpf(0.85, 1.55, p)
			_cast_ring.scale = Vector3(sc, 0.16, sc)
			if _cast_ring_mat != null:
				_cast_ring_mat.albedo_color = Color(cast_color.r, cast_color.g, cast_color.b, 0.78)
				_cast_ring_mat.emission = cast_color

	if _hp_bar_root != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_hp_bar_root.look_at(cam.global_position, Vector3.UP)


func is_casting() -> bool:
	return cast_kind != CastKind.NONE


func cancel_cast(_interrupted: bool = false) -> void:
	if cast_kind == CastKind.NONE:
		return
	mana = minf(mana + cast_mana_reserved, max_mana)
	souls += cast_souls_reserved
	cast_kind = CastKind.NONE
	cast_id = &""
	cast_display_name = ""
	cast_elapsed = 0.0
	cast_duration = 0.0
	cast_is_stationary = false
	cast_target_node = null
	cast_target_soul = null
	cast_mana_reserved = 0.0
	cast_souls_reserved = 0


func _begin_spell_cast(sp: SpellData, target_pos: Vector3, locked_soul: SoulOrb = null, target_node: Node3D = null) -> void:
	mana -= sp.mana_cost
	cast_kind = CastKind.SPELL
	cast_id = sp.spell_id
	cast_display_name = sp.display_name
	cast_elapsed = 0.0
	cast_duration = maxf(sp.casting_time_s, 0.0)
	cast_is_stationary = sp.is_stationary()
	cast_target_pos = target_pos
	cast_target_node = target_node
	cast_target_soul = locked_soul
	cast_mana_reserved = sp.mana_cost
	cast_souls_reserved = 0
	cast_color = sp.accent_color
	if cast_duration <= 0.0:
		_complete_cast()


func _begin_summon_cast(u: UnitData) -> void:
	mana -= u.mana_cost
	souls -= u.soul_cost
	cast_kind = CastKind.SUMMON
	cast_id = u.unit_id
	cast_display_name = u.display_name
	cast_elapsed = 0.0
	cast_duration = maxf(u.casting_time_s, 0.0)
	cast_is_stationary = false
	cast_target_pos = global_position
	cast_target_node = null
	cast_target_soul = null
	cast_mana_reserved = u.mana_cost
	cast_souls_reserved = u.soul_cost
	cast_color = GameConstants.COLOR_MANAHOAR if u.is_manahoar() else GameConstants.god_color(u.god)
	if cast_duration <= 0.0:
		_complete_cast()


func _tick_casting(delta: float) -> void:
	if cast_kind == CastKind.NONE:
		return
	cast_elapsed += delta
	if cast_elapsed >= cast_duration:
		_complete_cast()


func _complete_cast() -> void:
	var kind: int = cast_kind
	var cid: StringName = cast_id
	var cpos: Vector3 = cast_target_pos
	var cnode: Node3D = cast_target_node
	var csoul: SoulOrb = cast_target_soul
	var m_res: float = cast_mana_reserved
	var s_res: int = cast_souls_reserved

	cast_kind = CastKind.NONE
	cast_id = &""
	cast_display_name = ""
	cast_elapsed = 0.0
	cast_duration = 0.0
	cast_is_stationary = false
	cast_target_node = null
	cast_mana_reserved = 0.0
	cast_souls_reserved = 0

	if kind == CastKind.SPELL:
		var sp := SpellCatalog.get_spell(cid)
		if sp != null and cid != &"heal" and cid != &"convert" and sp.spell_type != "Shield":
			if cnode != null and is_instance_valid(cnode) and cnode.get("is_dead") != true and cnode.get("is_ghost") != true:
				cpos = cnode.global_position
		elif cid == &"heal" or (sp != null and sp.spell_type == "Shield"):
			cpos = global_position
		cast_target_soul = csoul
		var ok: bool = sp != null and SpellExecutor.cast_spell(game_manager, self, team, sp, cpos)
		cast_target_soul = null
		if ok:
			if cid == &"convert":
				_convert_cd = maxf(sp.cooldown_s, 6.0)
			elif cid == &"heal":
				_spell_cd = 4.0
			elif sp.spell_type == "Shield":
				_spell_cd = 3.5
			elif sp.level == 3:
				_spell_cd = 2.6
				_cc_spell_cd = 10.0
			else:
				_spell_cd = 2.4
		else:
			mana = minf(mana + m_res, max_mana)
			souls += s_res
	elif kind == CastKind.SUMMON:
		var u := UnitCatalog.get_unit(cid)
		cast_target_soul = null
		if u != null and game_manager != null:
			if u.is_manahoar():
				_summon_cd = 3.5
				var m_pos := global_position + Vector3(randf_range(-2.0, 2.0), 0.0, -2.5)
				game_manager.call("spawn_creature", team, m_pos, self, GameConstants.ArmyOrder.FOLLOW, &"manahoar")
			else:
				_summon_cd = 4.5
				var spawn_pos := global_position + Vector3(randf_range(-2.8, 2.8), 0.0, 3.2)
				game_manager.call("spawn_creature", team, spawn_pos, self, _current_army_order, cid)
		else:
			mana = minf(mana + m_res, max_mana)
			souls += s_res


func _choose_creature_to_summon(combat_count: int, owned_manaliths: int) -> UnitData:
	var roster: Array[UnitData] = UnitCatalog.get_units_for_god(god_id, false)
	var affordable: Array[UnitData] = []
	for u in roster:
		if u.is_pacifist():
			continue
		if souls >= u.soul_cost and mana >= u.mana_cost:
			affordable.append(u)
	if affordable.is_empty():
		return null
	var pool: Array[UnitData] = affordable
	if combat_count < 2 and owned_manaliths == 0:
		var openers: Array[UnitData] = []
		for u in affordable:
			if u.mana_cost <= 700.0 and u.soul_cost <= 2:
				openers.append(u)
		if not openers.is_empty():
			pool = openers
	# Prefer higher-tier units within the chosen pool
	if pool.size() >= 2 and randf() < 0.65:
		return pool[pool.size() - 1]
	return pool[randi() % pool.size()]


func _tick_statuses(delta: float) -> void:
	if shield_timer > 0.0:
		shield_timer = maxf(shield_timer - delta, 0.0)
		if shield_timer <= 0.0:
			shield_reduction = 0.0
	if speed_buff_timer > 0.0:
		speed_buff_timer = maxf(speed_buff_timer - delta, 0.0)
		if speed_buff_timer <= 0.0:
			speed_buff_mult = 1.0
	if stun_timer > 0.0:
		stun_timer = maxf(stun_timer - delta, 0.0)
	if entangle_timer > 0.0:
		entangle_timer = maxf(entangle_timer - delta, 0.0)
	if freeze_timer > 0.0:
		freeze_timer = maxf(freeze_timer - delta, 0.0)
		if freeze_timer <= 0.0 and pending_thaw_damage > 0.0:
			var thaw: float = pending_thaw_damage
			pending_thaw_damage = 0.0
			take_damage(thaw, "direct_spell", false)
	if burn_timer > 0.0:
		burn_timer = maxf(burn_timer - delta, 0.0)
		take_damage(burn_dps * delta, "splash_spell", false)
	if poison_timer > 0.0:
		poison_timer = maxf(poison_timer - delta, 0.0)
		take_damage(poison_dps * delta, "direct_spell", false)


func _update_mana_from_sources() -> void:
	if game_manager != null and game_manager.has_method("get_mana_regen_info"):
		var info: Dictionary = game_manager.call("get_mana_regen_info", team, global_position)
		mana_regen = float(info.get("rate", 0.0))
		active_mana_source = String(info.get("source", "No Mana Source"))
	else:
		mana_regen = 0.0
		active_mana_source = "No Mana Source"


func heal(amount: float) -> void:
	if is_dead or is_ghost or amount <= 0.0:
		return
	hp = minf(hp + amount, max_hp)
	_update_hp_bar()


func apply_shield(reduction: float, dur: float, sp_id: StringName = &"") -> void:
	shield_reduction = clampf(reduction, 0.0, 1.0)
	shield_timer = maxf(shield_timer, dur)
	shield_spell_id = sp_id


func apply_speed_buff(mult: float, dur: float) -> void:
	speed_buff_mult = maxf(speed_buff_mult, mult)
	speed_buff_timer = maxf(speed_buff_timer, dur)


func apply_stun(dur: float) -> void:
	stun_timer = maxf(stun_timer, dur)
	if dur > 0.0 and is_casting():
		cancel_cast(true)


func apply_entangle(dur: float) -> void:
	entangle_timer = maxf(entangle_timer, dur)


func apply_freeze(dur: float, thaw_dmg: float = 150.0) -> void:
	freeze_timer = maxf(freeze_timer, dur)
	pending_thaw_damage = maxf(pending_thaw_damage, thaw_dmg)
	if dur > 0.0 and is_casting():
		cancel_cast(true)


func apply_burn(dps: float, dur: float) -> void:
	burn_dps = maxf(burn_dps, dps)
	burn_timer = maxf(burn_timer, dur)


func apply_poison(dps: float, dur: float) -> void:
	poison_dps = maxf(poison_dps, dps)
	poison_timer = maxf(poison_timer, dur)


func drain_mana(amount: float) -> float:
	if is_dead or is_ghost or amount <= 0.0:
		return 0.0
	var taken: float = minf(mana, amount)
	mana = maxf(mana - amount, 0.0)
	return taken


func restore_mana(amount: float) -> void:
	if is_dead or is_ghost or amount <= 0.0:
		return
	mana = minf(mana + amount, max_mana)


func take_damage(amount: float, damage_type: String = "melee", _is_lightning: bool = false) -> float:
	if is_dead or is_ghost or amount <= 0.0:
		return 0.0
	var dmg: float = amount
	if damage_type in ["direct_spell", "splash_spell", "spell"]:
		dmg *= GameConstants.WIZARD_SPELL_DAMAGE_MULT
	if shield_timer > 0.0:
		dmg *= (1.0 - shield_reduction)
	var actual: float = minf(hp, maxf(dmg, 0.0))
	hp = maxf(hp - dmg, 0.0)
	_update_hp_bar()
	if hp <= 0.0:
		_die()
	return actual


func apply_knockback(impulse: Vector3) -> void:
	if is_dead or is_ghost:
		return
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


func _die() -> void:
	if is_casting():
		cancel_cast(true)
	VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.3, 0.0), GameConstants.COLOR_ENEMY, 0.6, 3.8, 0.45)

	var altar_intact: bool = false
	if game_manager != null and game_manager.has_method("get_altar"):
		var altar: Node3D = game_manager.call("get_altar", team)
		altar_intact = (altar != null and is_instance_valid(altar) and altar.get("is_destroyed") != true)

	if not altar_intact:
		is_dead = true
		is_ghost = false
		visible = false
		collision_layer = 0
		return

	is_dead = true
	is_ghost = true
	hp = 0.0
	mana = 0.0
	_knockback = Vector3.ZERO
	collision_layer = 0
	collision_mask = GameConstants.LAYER_WORLD
	visible = true
	if _visual_root != null:
		_visual_root.visible = false
	if _ghost_visual_root != null:
		_ghost_visual_root.visible = true
	if _hp_bar_root != null:
		_hp_bar_root.visible = false
	if _cast_ring != null:
		_cast_ring.visible = false
	VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_ENEMY_BRIGHT, 0.5, 4.0, 0.5)


func _resurrect() -> void:
	hp = max_hp
	mana = max_mana
	is_dead = false
	is_ghost = false
	_recharging_mana = false
	visible = true
	collision_layer = GameConstants.LAYER_ENEMY
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_PLAYER
	if _visual_root != null:
		_visual_root.visible = true
	if _ghost_visual_root != null:
		_ghost_visual_root.visible = false
	if _hp_bar_root != null:
		_hp_bar_root.visible = true
	_update_hp_bar()
	VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_ENEMY_BRIGHT, 0.6, 3.8, 0.45)


func _get_cc_spell() -> SpellData:
	var fallback: SpellData = null
	for sp in SpellCatalog.get_spells_for_god(god_id, false):
		if sp.level == 3:
			if sp.spell_type == "Stun":
				return sp
			if fallback == null:
				fallback = sp
	return fallback


func _is_player_wizard_incapacitated() -> bool:
	if game_manager == null:
		return false
	var pw: Node3D = game_manager.get("player_wizard")
	if pw == null or not is_instance_valid(pw):
		return false
	return pw.get("is_dead") == true or pw.get("is_ghost") == true


func _is_capturing_neutral_fountain() -> bool:
	if game_manager == null:
		return false
	var fountains_var = game_manager.get("fountains")
	if not (fountains_var is Array):
		return false
	for f_obj in fountains_var:
		var f := f_obj as ManaFountain
		if f == null or not is_instance_valid(f):
			continue
		if not f.is_constructed() and _horiz_dist(global_position, f.global_position) <= GameConstants.FOUNTAIN_CAPTURE_RADIUS:
			return true
	return false


func _compute_combat_move_pos(target: Node3D, min_dist: float, max_dist: float, hold_position: bool) -> Vector3:
	var diff: Vector3 = global_position - target.global_position
	diff.y = 0.0
	var d: float = diff.length()
	if d < min_dist:
		var away: Vector3 = diff.normalized() if d > 0.01 else Vector3(0.0, 0.0, -1.0)
		return global_position + away * 5.0
	if hold_position:
		return global_position
	if d > max_dist:
		return target.global_position
	var to_target: Vector3 = (-diff).normalized() if d > 0.01 else Vector3(0.0, 0.0, 1.0)
	var strafe := Vector3(-to_target.z, 0.0, to_target.x) * _strafe_dir
	return global_position + strafe * 5.0


func _find_best_recharge_pos() -> Vector3:
	if game_manager == null:
		return global_position
	var fountains_var = game_manager.get("fountains")
	if fountains_var is Array:
		var best_own: Vector3 = Vector3.INF
		var best_own_d: float = INF
		var best_neutral: Vector3 = Vector3.INF
		var best_neutral_d: float = INF
		for f_obj in fountains_var:
			var f := f_obj as ManaFountain
			if f == null or not is_instance_valid(f):
				continue
			var d: float = _horiz_dist(global_position, f.global_position)
			if f.is_constructed() and f.owner_team == team:
				if d < best_own_d:
					best_own_d = d
					best_own = f.global_position
			elif not f.is_constructed():
				if d < best_neutral_d:
					best_neutral_d = d
					best_neutral = f.global_position
		if best_own != Vector3.INF:
			return best_own
		if hp >= max_hp * 0.4 and best_neutral != Vector3.INF:
			return best_neutral
	if game_manager.has_method("get_nearest_mana_source_pos"):
		return game_manager.call("get_nearest_mana_source_pos", team, global_position)
	return global_position


func _find_threat_near_own_altar(max_range: float) -> Node3D:
	if game_manager == null or not game_manager.has_method("get_altar"):
		return null
	var own_altar: Node3D = game_manager.call("get_altar", team)
	if own_altar == null or not is_instance_valid(own_altar) or own_altar.get("is_destroyed") == true:
		return null
	var enemies: Array = game_manager.call("get_enemies_of", team)
	var best: Node3D = null
	var best_d: float = max_range
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar or e is ManaFountain:
			continue
		if e.get("is_dead") == true or e.get("is_ghost") == true:
			continue
		var d: float = _horiz_dist(own_altar.global_position, e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _find_nearest_player_entity(max_range: float) -> Node3D:
	var enemies: Array = game_manager.call("get_enemies_of", team)
	var best_unit: Node3D = null
	var best_unit_d: float = max_range
	var best_struct: Node3D = null
	var best_struct_d: float = max_range
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e):
			continue
		if e is Altar:
			if e.get("is_destroyed") == true:
				continue
			var d_a: float = _horiz_dist(global_position, e.global_position)
			if d_a < best_struct_d:
				best_struct_d = d_a
				best_struct = e
			continue
		if e is ManaFountain:
			if not (e as ManaFountain).is_constructed():
				continue
			var d_f: float = _horiz_dist(global_position, e.global_position)
			if d_f < best_struct_d:
				best_struct_d = d_f
				best_struct = e
			continue
		if e.get("is_dead") == true or e.get("is_ghost") == true:
			continue
		var d: float = _horiz_dist(global_position, e.global_position)
		if d < best_unit_d:
			best_unit_d = d
			best_unit = e
	return best_unit if best_unit != null else best_struct


func _find_offensive_push_target() -> Vector3:
	if game_manager == null:
		return global_position
	var pw: Node3D = game_manager.get("player_wizard")
	if pw != null and is_instance_valid(pw) and pw.get("is_dead") != true and pw.get("is_ghost") != true:
		return pw.global_position
	var fountains_var = game_manager.get("fountains")
	if fountains_var is Array:
		var best_pos: Vector3 = Vector3.INF
		var best_d: float = INF
		for f_obj in fountains_var:
			var f := f_obj as ManaFountain
			if f == null or not is_instance_valid(f):
				continue
			if f.is_constructed() and f.owner_team != team:
				var d: float = _horiz_dist(global_position, f.global_position)
				if d < best_d:
					best_d = d
					best_pos = f.global_position
		if best_pos != Vector3.INF:
			return best_pos
	var p_altar: Node3D = game_manager.call("get_altar", GameConstants.Team.PLAYER)
	if p_altar != null and is_instance_valid(p_altar) and p_altar.get("is_destroyed") != true:
		return p_altar.global_position
	return global_position


func _find_nearest_unowned_fountain_pos(neutral_only: bool = false) -> Vector3:
	if game_manager == null:
		return Vector3.INF
	var fountains_var = game_manager.get("fountains")
	if not (fountains_var is Array):
		return Vector3.INF
	var best_pos: Vector3 = Vector3.INF
	var best_dist: float = INF
	for f_obj in fountains_var:
		var f := f_obj as ManaFountain
		if f == null or not is_instance_valid(f):
			continue
		if neutral_only:
			if f.is_constructed():
				continue
		elif f.owner_team == team:
			continue
		var d: float = _horiz_dist(global_position, f.global_position)
		if d < best_dist:
			best_dist = d
			best_pos = f.global_position
	return best_pos


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _build_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.55
		cap.height = 2.0
		col.shape = cap
		col.position = Vector3(0.0, 1.0, 0.0)
		add_child(col)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	_robe_mat = GameConstants.make_simple_material(GameConstants.god_color(god_id), 0.35, 0.6)
	var hat_mat := GameConstants.make_simple_material(GameConstants.COLOR_ENEMY.darkened(0.3), 0.2, 0.6)

	var robe := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.52
	cap.height = 1.85
	robe.mesh = cap
	robe.position = Vector3(0.0, 0.95, 0.0)
	robe.material_override = _robe_mat
	_visual_root.add_child(robe)

	var head := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.5, 0.5, 0.5)
	head.mesh = hbox
	head.position = Vector3(0.0, 2.05, 0.0)
	head.material_override = GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.72)
	_visual_root.add_child(head)

	var crown := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 0.38
	cone.height = 0.75
	crown.mesh = cone
	crown.position = Vector3(0.0, 2.65, 0.0)
	crown.material_override = hat_mat
	_visual_root.add_child(crown)

	_cast_ring = MeshInstance3D.new()
	var c_torus := TorusMesh.new()
	c_torus.inner_radius = 1.05
	c_torus.outer_radius = 1.28
	c_torus.rings = 28
	c_torus.ring_segments = 6
	_cast_ring.mesh = c_torus
	_cast_ring.position = Vector3(0.0, 0.14, 0.0)
	_cast_ring.scale = Vector3(1.0, 0.16, 1.0)
	_cast_ring_mat = GameConstants.make_simple_material(GameConstants.COLOR_ENEMY_BRIGHT, 1.8, 0.2, true)
	_cast_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cast_ring.material_override = _cast_ring_mat
	_cast_ring.visible = false
	add_child(_cast_ring)

	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 3.3, 0.0)
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(2.0, 0.24)
	bg.mesh = bg_quad
	var bg_mat := GameConstants.make_simple_material(Color(0.07, 0.08, 0.10, 0.88), 0.0, 1.0, true)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(1.88, 0.15)
	_hp_fill.mesh = fill_quad
	_hp_fill.position = Vector3(0.0, 0.0, 0.01)
	var fill_mat := GameConstants.make_simple_material(GameConstants.COLOR_ENEMY, 1.0, 0.4)
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill.material_override = fill_mat
	_hp_bar_root.add_child(_hp_fill)


func _build_ghost_visuals() -> void:
	_ghost_visual_root = Node3D.new()
	_ghost_visual_root.visible = false
	add_child(_ghost_visual_root)

	var ghost_mat := GameConstants.make_simple_material(GameConstants.COLOR_ENEMY_GHOST, 1.6, 0.2, true)
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var shroud := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.36
	cone.bottom_radius = 0.68
	cone.height = 1.75
	cone.radial_segments = 12
	shroud.mesh = cone
	shroud.position = Vector3(0.0, 0.95, 0.0)
	shroud.material_override = ghost_mat
	_ghost_visual_root.add_child(shroud)

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.36
	sphere.height = 0.72
	head.mesh = sphere
	head.position = Vector3(0.0, 2.05, 0.0)
	head.material_override = ghost_mat
	_ghost_visual_root.add_child(head)


func _update_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -0.94 * (1.0 - ratio)
