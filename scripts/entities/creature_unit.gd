class_name CreatureUnit
extends CharacterBody3D

signal died(unit: CreatureUnit)

@export var team: int = GameConstants.Team.PLAYER
@export var unit_id: StringName = &"druid"

var unit_data: UnitData = null
var max_hp: float = 800.0
var hp: float = 800.0
var max_mana: float = 0.0
var creature_mana: float = 0.0
var is_dead: bool = false
var current_order: int = GameConstants.ArmyOrder.FOLLOW
var guard_position: Vector3 = Vector3.ZERO
var formation_index: int = 0
var owner_wizard: Node3D = null
var game_manager: Node = null

# Dynamic combat modifiers & Sacrifice status effects
var devour_stacks: int = 0
var storm_charge_timer: float = 0.0
var stun_timer: float = 0.0
var petrify_timer: float = 0.0
var freeze_timer: float = 0.0
var pending_thaw_damage: float = 0.0
var entangle_timer: float = 0.0
var vortex_timer: float = 0.0
var vortex_duration: float = 1.0
var vortex_fall_damage: float = 0.0
var burn_timer: float = 0.0
var burn_dps: float = 0.0
var poison_timer: float = 0.0
var poison_dps: float = 0.0
var poison_stacks: int = 0
var oil_timer: float = 0.0
var shield_timer: float = 0.0
var shield_reduction: float = 0.0
var speed_buff_timer: float = 0.0
var speed_buff_mult: float = 1.0
var stealth_timer: float = 0.0
var divine_sight_timer: float = 0.0
var play_dead_timer: float = 0.0
var blind_rage_timer: float = 0.0
var stickbomb_timer: float = 0.0
var stickbomb_damage: float = 0.0
var time_since_combat: float = 0.0
var special_cd: float = 0.0
var pending_gib: bool = false

var _attack_timer: float = 0.0
var _walk_time: float = 0.0
var _immolation_tick_timer: float = 0.5
var _knockback: Vector3 = Vector3.ZERO
var _visual_root: Node3D
var _hp_bar_root: Node3D
var _hp_fill: MeshInstance3D
var _hp_fill_mat: StandardMaterial3D
var _name_label: Label3D
var _order_ring: MeshInstance3D
var _order_ring_mat: StandardMaterial3D
var _aura_ring: MeshInstance3D
var _aura_ring_mat: StandardMaterial3D = null
var _manahoar_dome_mat: StandardMaterial3D = null
var _channel_beam_timer: float = 0.0
var _manahoar_pulse_time: float = 0.0
var _wall_strafe_dir: float = 1.0
var _shield_shell: MeshInstance3D


func _ready() -> void:
	unit_data = UnitCatalog.get_unit(unit_id)
	if unit_data == null:
		unit_data = UnitCatalog.get_unit(&"druid")
		unit_id = &"druid"
	max_hp = unit_data.max_hp
	hp = max_hp
	max_mana = unit_data.max_mana
	creature_mana = max_mana
	_wall_strafe_dir = 1.0 if (formation_index % 2 == 0) else -1.0
	if is_manahoar():
		add_to_group("manahoars")
	if guard_position == Vector3.ZERO:
		guard_position = global_position
	collision_layer = GameConstants.team_layer(team)
	if is_manahoar():
		var enemy_layer: int = GameConstants.LAYER_ENEMY if team == GameConstants.Team.PLAYER else GameConstants.LAYER_PLAYER
		collision_mask = GameConstants.LAYER_WORLD | enemy_layer
	else:
		collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_PLAYER | GameConstants.LAYER_ENEMY
	add_to_group("creatures")
	_build_collision()
	_build_visuals()
	_update_hp_bar()
	_update_order_ring()


func is_manahoar() -> bool:
	return unit_id == &"manahoar"


func is_stealthed() -> bool:
	return stealth_timer > 0.0


func is_playing_dead() -> bool:
	return play_dead_timer > 0.0


func is_immobile() -> bool:
	return stun_timer > 0.0 or petrify_timer > 0.0 or freeze_timer > 0.0 or entangle_timer > 0.0 or vortex_timer > 0.0 or play_dead_timer > 0.0


func _base_hover_y() -> float:
	if unit_data != null and unit_data.is_air():
		return 3.1 if unit_data.unit_type == "Titan" else 2.2
	return 0.0


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	_attack_timer = maxf(_attack_timer - delta, 0.0)
	special_cd = maxf(special_cd - delta, 0.0)
	time_since_combat += delta
	_knockback = _knockback.move_toward(Vector3.ZERO, 24.0 * delta)

	_tick_statuses(delta)
	if is_dead:
		return

	# Creature mana regen (scales with nearby friendly Manahoars + Manaliths and mana structures)
	if max_mana > 0.0 and poison_timer <= 0.0:
		var m_rate: float = GameConstants.CREATURE_BASE_MANA_REGEN
		if game_manager != null and game_manager.has_method("get_mana_regen_info"):
			var info: Dictionary = game_manager.call("get_mana_regen_info", team, global_position)
			m_rate = maxf(GameConstants.CREATURE_BASE_MANA_REGEN, float(info.get("rate", 0.0)))
		creature_mana = minf(creature_mana + m_rate * delta, max_mana)

	# Phoenix Immolation Aura (passive AoE burn)
	if unit_data.has_passive("Immolation Aura"):
		_immolation_tick_timer -= delta
		if _immolation_tick_timer <= 0.0:
			_immolation_tick_timer = 0.5
			_tick_immolation_aura()

	# Auto-trigger tactical special abilities
	if special_cd <= 0.0 and not is_immobile() and unit_data.special_ability != "":
		_try_auto_special()

	var desired_move := Vector3.ZERO
	var move_speed: float = unit_data.effective_move_speed()
	if speed_buff_timer > 0.0:
		move_speed *= speed_buff_mult
	if storm_charge_timer > 0.0:
		move_speed *= 1.25

	var target: Node3D = null
	if not is_immobile():
		if is_manahoar():
			target = null
		elif unit_data.has_passive("Healing Beam"):
			target = _find_wounded_ally(unit_data.effective_attack_range)
			if target != null:
				var to_ally: Vector3 = target.global_position - global_position
				to_ally.y = 0.0
				var dist_a: float = to_ally.length()
				if dist_a > 0.05:
					rotation.y = lerp_angle(rotation.y, atan2(-to_ally.x, -to_ally.z), 10.0 * delta)
				if dist_a <= unit_data.effective_attack_range:
					if _attack_timer <= 0.0:
						_perform_healing_beam(target)
				else:
					desired_move = to_ally.normalized() * move_speed
		elif blind_rage_timer > 0.0:
			target = _find_nearest_creature_any_team()
			if target != null:
				var br_dist: float = _horiz_dist(global_position, target.global_position)
				var to_br: Vector3 = target.global_position - global_position
				to_br.y = 0.0
				if to_br.length_squared() > 0.05:
					rotation.y = lerp_angle(rotation.y, atan2(-to_br.x, -to_br.z), 10.0 * delta)
				if br_dist <= 3.0:
					if _attack_timer <= 0.0:
						_perform_melee_attack(target)
				else:
					desired_move = to_br.normalized() * move_speed
		else:
			target = _find_combat_target()
			if target != null and is_instance_valid(target):
				var target_pos: Vector3 = target.global_position
				var extra_dist: float = 2.0 if target is Altar else (1.4 if target is ManaFountain else 0.0)
				var stop_dist: float = unit_data.effective_attack_range + extra_dist
				var to_target: Vector3 = target_pos - global_position
				to_target.y = 0.0
				var dist: float = to_target.length()
				if dist > 0.05:
					rotation.y = lerp_angle(rotation.y, atan2(-to_target.x, -to_target.z), 10.0 * delta)
				if dist <= stop_dist:
					if _attack_timer <= 0.0:
						_perform_attack(target)
				else:
					desired_move = to_target.normalized() * move_speed

		if target == null:
			var rally_pos: Vector3 = _get_rally_position()
			var to_rally: Vector3 = rally_pos - global_position
			to_rally.y = 0.0
			var dist_r: float = to_rally.length()
			var stop_dist_r: float = 0.55 if is_manahoar() else 1.25
			if dist_r > stop_dist_r:
				var rally_speed: float = move_speed
				if is_manahoar() and dist_r >= GameConstants.MANAHOAR_CATCHUP_DIST:
					rally_speed = maxf(rally_speed, GameConstants.MANAHOAR_CATCHUP_SPEED)
				var move_dir: Vector3 = to_rally.normalized()
				if is_manahoar() and is_on_wall():
					var side := Vector3(-move_dir.z, 0.0, move_dir.x) * _wall_strafe_dir
					move_dir = (move_dir * 0.35 + side).normalized()
				desired_move = move_dir * rally_speed
				rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), 8.0 * delta)

	if is_manahoar():
		_update_manahoar_channeling_visuals(delta)

	var separation := Vector3.ZERO if is_immobile() else _compute_separation()
	velocity = desired_move + separation * 4.5 + _knockback
	velocity.y = 0.0
	move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.y = 0.0

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()

	# Sacrifice HP regeneration: blocked by poison; Troll regenerates constantly; others when standing out of combat
	if poison_timer <= 0.0 and unit_data.health_regen_per_sec > 0.0 and hp < max_hp:
		if unit_data.has_passive("Constant Regeneration"):
			heal(unit_data.health_regen_per_sec * delta)
		elif horiz_speed < 0.35 and time_since_combat >= 2.0:
			heal(unit_data.health_regen_per_sec * delta)

	# Visual hover / vortex / bob / stealth / shield shell updates
	if _visual_root != null:
		var base_y: float = _base_hover_y()
		if vortex_timer > 0.0:
			var t_v: float = clampf(vortex_timer / maxf(vortex_duration, 0.1), 0.0, 1.0)
			_visual_root.position.y = base_y + sin(t_v * PI) * 6.5
		elif play_dead_timer > 0.0:
			_visual_root.position.y = -0.35
			_visual_root.rotation.x = PI * 0.45
		else:
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, 10.0 * delta)
			if unit_data.is_air():
				_walk_time += delta * 3.8
				_visual_root.position.y = base_y + sin(_walk_time) * 0.22
			elif horiz_speed > 0.4:
				_walk_time += delta * horiz_speed * 1.4
				_visual_root.position.y = absf(sin(_walk_time)) * 0.16
			else:
				_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, 10.0 * delta)

		var alpha_target: float = 0.28 if is_stealthed() else 1.0
		_visual_root.visible = true
		if _name_label != null:
			_name_label.modulate.a = alpha_target

	if _shield_shell != null:
		_shield_shell.visible = shield_timer > 0.0 or storm_charge_timer > 0.0

	if _hp_bar_root != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			GameConstants.safe_look_at_camera(_hp_bar_root, cam)


func _tick_statuses(delta: float) -> void:
	if storm_charge_timer > 0.0:
		storm_charge_timer = maxf(storm_charge_timer - delta, 0.0)
	if stun_timer > 0.0:
		stun_timer = maxf(stun_timer - delta, 0.0)
	if petrify_timer > 0.0:
		petrify_timer = maxf(petrify_timer - delta, 0.0)
	if entangle_timer > 0.0:
		entangle_timer = maxf(entangle_timer - delta, 0.0)
	if oil_timer > 0.0:
		oil_timer = maxf(oil_timer - delta, 0.0)
	if shield_timer > 0.0:
		shield_timer = maxf(shield_timer - delta, 0.0)
		if shield_timer <= 0.0:
			shield_reduction = 0.0
	if speed_buff_timer > 0.0:
		speed_buff_timer = maxf(speed_buff_timer - delta, 0.0)
		if speed_buff_timer <= 0.0:
			speed_buff_mult = 1.0
	if stealth_timer > 0.0:
		stealth_timer = maxf(stealth_timer - delta, 0.0)
	if divine_sight_timer > 0.0:
		divine_sight_timer = maxf(divine_sight_timer - delta, 0.0)
	if blind_rage_timer > 0.0:
		blind_rage_timer = maxf(blind_rage_timer - delta, 0.0)

	if play_dead_timer > 0.0:
		play_dead_timer = maxf(play_dead_timer - delta, 0.0)
		heal(90.0 * delta)

	if freeze_timer > 0.0:
		freeze_timer = maxf(freeze_timer - delta, 0.0)
		if freeze_timer <= 0.0 and pending_thaw_damage > 0.0:
			var thaw: float = pending_thaw_damage
			pending_thaw_damage = 0.0
			take_damage(thaw, "direct_spell", false)
			if is_dead:
				return

	if vortex_timer > 0.0:
		vortex_timer = maxf(vortex_timer - delta, 0.0)
		if vortex_timer <= 0.0 and vortex_fall_damage > 0.0:
			var fall: float = vortex_fall_damage
			vortex_fall_damage = 0.0
			take_damage(fall, "splash_spell", false)
			if is_dead:
				return

	if burn_timer > 0.0:
		burn_timer = maxf(burn_timer - delta, 0.0)
		take_damage(burn_dps * delta, "splash_spell", false)
		if is_dead:
			return

	if poison_timer > 0.0:
		poison_timer = maxf(poison_timer - delta, 0.0)
		take_damage(poison_dps * delta, "direct_spell", false)
		if poison_timer <= 0.0:
			poison_stacks = 0
		if is_dead:
			return

	if stickbomb_timer > 0.0:
		stickbomb_timer = maxf(stickbomb_timer - delta, 0.0)
		if stickbomb_timer <= 0.0 and stickbomb_damage > 0.0:
			var bomb_dmg: float = stickbomb_damage
			stickbomb_damage = 0.0
			_explode_aoe(global_position, 5.5, bomb_dmg, "splash_spell", Color(0.95, 0.65, 0.25))


func _tick_immolation_aura() -> void:
	if game_manager == null or not game_manager.has_method("get_enemies_of"):
		return
	var enemies: Array = game_manager.call("get_enemies_of", team)
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar or e is ManaFountain:
			continue
		if e.get("is_dead") == true:
			continue
		if _horiz_dist(global_position, e.global_position) <= 6.0 and e.has_method("take_damage"):
			e.call("take_damage", 95.0, "splash_spell", false)
	VfxBurst.spawn_ring(get_parent(), global_position, Color(1.0, 0.48, 0.14), 1.0, 6.0, 0.35)


func set_order(order: int, at_position: Vector3 = Vector3.ZERO) -> void:
	current_order = order
	if order == GameConstants.ArmyOrder.GUARD:
		guard_position = at_position if at_position != Vector3.ZERO else global_position
	_update_order_ring()


func set_team(new_team: int, new_owner: Node3D) -> void:
	team = new_team
	owner_wizard = new_owner
	collision_layer = GameConstants.team_layer(team)
	if is_manahoar():
		var enemy_layer: int = GameConstants.LAYER_ENEMY if team == GameConstants.Team.PLAYER else GameConstants.LAYER_PLAYER
		collision_mask = GameConstants.LAYER_WORLD | enemy_layer
	else:
		collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_PLAYER | GameConstants.LAYER_ENEMY
	_update_order_ring()
	if _hp_fill_mat != null:
		_hp_fill_mat.albedo_color = GameConstants.team_color(team)
		_hp_fill_mat.emission = GameConstants.team_color(team)


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0 or poison_timer > 0.0:
		return
	hp = minf(hp + amount, max_hp)
	_update_hp_bar()


func restore_mana(amount: float) -> void:
	if is_dead or amount <= 0.0 or max_mana <= 0.0:
		return
	creature_mana = minf(creature_mana + amount, max_mana)


func drain_mana(amount: float) -> float:
	if is_dead or amount <= 0.0 or creature_mana <= 0.0:
		return 0.0
	var taken: float = minf(creature_mana, amount)
	creature_mana = maxf(creature_mana - amount, 0.0)
	return taken


func on_dealt_damage(actual_damage: float) -> void:
	if is_dead or actual_damage <= 0.0 or unit_data == null:
		return
	if unit_data.life_drain_pct > 0.0:
		var heal_amt: float = actual_damage * (unit_data.life_drain_pct / 100.0)
		hp = minf(hp + heal_amt, max_hp)
		_update_hp_bar()


func apply_knockback(impulse: Vector3) -> void:
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


func apply_stun(dur: float) -> void:
	stun_timer = maxf(stun_timer, dur)


func apply_petrify(dur: float) -> void:
	petrify_timer = maxf(petrify_timer, dur)


func apply_freeze(dur: float, thaw_dmg: float = 150.0) -> void:
	freeze_timer = maxf(freeze_timer, dur)
	pending_thaw_damage = maxf(pending_thaw_damage, thaw_dmg)


func apply_entangle(dur: float) -> void:
	if unit_data != null and unit_data.is_air():
		return
	entangle_timer = maxf(entangle_timer, dur)


func apply_vortex(dur: float, fall_dmg: float = 200.0) -> void:
	vortex_timer = maxf(vortex_timer, dur)
	vortex_duration = maxf(dur, 0.2)
	vortex_fall_damage = maxf(vortex_fall_damage, fall_dmg)


func apply_burn(dps: float, dur: float) -> void:
	burn_dps = maxf(burn_dps, dps)
	burn_timer = maxf(burn_timer, dur)


func apply_poison(dps: float, dur: float) -> void:
	poison_stacks = mini(poison_stacks + 1, 4)
	poison_dps = maxf(poison_dps, dps)
	poison_timer = maxf(poison_timer, dur)


func apply_oil(dur: float) -> void:
	oil_timer = maxf(oil_timer, dur)


func apply_shield(reduction: float, dur: float, _spell_id: StringName = &"") -> void:
	shield_reduction = clampf(reduction, 0.0, 1.0)
	shield_timer = maxf(shield_timer, dur)


func apply_speed_buff(mult: float, dur: float) -> void:
	speed_buff_mult = maxf(speed_buff_mult, mult)
	speed_buff_timer = maxf(speed_buff_timer, dur)


func apply_blind_rage(dur: float) -> void:
	blind_rage_timer = maxf(blind_rage_timer, dur)


func apply_stickbomb(dmg: float, delay_s: float) -> void:
	stickbomb_damage = maxf(stickbomb_damage, dmg)
	stickbomb_timer = delay_s


func take_damage(amount: float, damage_type: String = "melee", is_lightning: bool = false) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	if play_dead_timer > 0.0:
		return 0.0

	var mult: float = unit_data.get_damage_multiplier(damage_type) if unit_data != null else 1.0
	var final_damage: float = amount * mult

	# Increased Defense (Taurock): harder to kill as HP drops
	if unit_data != null and unit_data.has_passive("Increased Defense"):
		var missing_ratio: float = 1.0 - clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		final_damage *= lerpf(1.0, 0.45, missing_ratio)

	# Devour bonus (Netherfiend / Hellmouth): +8% resistance per soul devoured
	if devour_stacks > 0:
		final_damage *= maxf(1.0 - float(devour_stacks) * 0.08, 0.5)

	# Petrified targets take half damage
	if petrify_timer > 0.0:
		final_damage *= 0.5

	# Shield buff (Lifeshield, Rockform, Halo of Earth, etc.)
	if shield_timer > 0.0:
		final_damage *= (1.0 - shield_reduction)

	# Poison increases vulnerability
	if poison_stacks > 0:
		final_damage *= (1.0 + 0.12 * float(poison_stacks))

	# Viscous Oil increases spell/fire damage taken
	if oil_timer > 0.0 and damage_type in ["direct_spell", "splash_spell", "spell"]:
		final_damage *= 1.5

	var actual: float = minf(hp, maxf(final_damage, 0.0))
	hp = maxf(hp - final_damage, 0.0)
	time_since_combat = 0.0
	_update_hp_bar()

	if is_lightning and unit_data != null:
		if unit_data.has_passive("Lightning Strengthens"):
			storm_charge_timer = 12.0
		if unit_data.has_passive("Static Field"):
			_discharge_static_field()

	if hp <= 0.0:
		_die()
	return actual


func _discharge_static_field() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var hits: int = 0
	for node in get_tree().get_nodes_in_group("creatures"):
		var other := node as CreatureUnit
		if other == null or other == self or other.is_dead:
			continue
		if _horiz_dist(global_position, other.global_position) <= 8.0:
			other.take_damage(110.0, "direct_spell", false)
			VfxBurst.spawn_beam(parent_node, global_position + Vector3(0.0, 1.5, 0.0), other.global_position + Vector3(0.0, 1.2, 0.0), Color(0.7, 0.93, 1.0), 0.12, 0.25)
			hits += 1
			if hits >= 3:
				break


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	remove_from_group("creatures")
	if is_manahoar():
		remove_from_group("manahoars")

	if owner_wizard != null and is_instance_valid(owner_wizard):
		owner_wizard.set("last_dead_unit_id", unit_id)

	var parent_node: Node = get_parent()
	if parent_node != null:
		VfxBurst.spawn_sphere(parent_node, global_position + Vector3(0.0, 0.9, 0.0), GameConstants.god_color(unit_data.god), 0.4, 2.2, 0.34)

	# Death passive abilities
	if unit_data.has_passive("Steaming Death"):
		_explode_aoe(global_position, 6.5, 320.0, "splash_spell", Color(0.95, 0.78, 0.42))
	if unit_data.has_passive("Healing Death"):
		var heal_amt: float = 900.0 if unit_data.unit_type == "Titan" else 450.0
		_heal_allies_aoe(global_position, 9.0, heal_amt)

	# Drop exact number of souls matching unit's soul_cost (gibbed -> neutral Blue Souls; normal -> single corpse-linked team soul)
	if game_manager != null and game_manager.has_method("spawn_soul"):
		var count: int = unit_data.soul_cost
		if count > 0:
			if pending_gib:
				for i in range(count):
					var ang: float = float(i) * (TAU / maxf(float(count), 1.0))
					var off := Vector3.ZERO if count == 1 else Vector3(cos(ang) * 1.1, 0.0, sin(ang) * 1.1)
					game_manager.call("spawn_soul", Vector3(global_position.x + off.x, 0.0, global_position.z + off.z), GameConstants.Team.NEUTRAL, 1, &"", 550.0, null)
			else:
				game_manager.call("spawn_soul", Vector3(global_position.x, 0.0, global_position.z), team, count, unit_id, unit_data.max_hp, owner_wizard)

	died.emit(self)
	queue_free()


func _perform_attack(target: Node3D) -> void:
	stealth_timer = 0.0
	time_since_combat = 0.0
	_attack_timer = maxf(unit_data.attack_speed_s, 0.35)
	if unit_data.is_ranged():
		_perform_ranged_attack(target)
	else:
		_perform_melee_attack(target)


func _current_damage_roll() -> float:
	var dmg: float = unit_data.roll_damage()
	if unit_data.has_passive("Increased Attack"):
		var missing_ratio: float = 1.0 - clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		dmg *= (1.0 + missing_ratio * 0.9)
	if devour_stacks > 0:
		dmg *= (1.0 + 0.16 * float(devour_stacks))
	if storm_charge_timer > 0.0:
		dmg *= 1.4
	return dmg


func _perform_melee_attack(target: Node3D) -> void:
	if _visual_root != null:
		var tween := create_tween()
		tween.tween_property(_visual_root, "position:z", -0.45, 0.09)
		tween.tween_property(_visual_root, "position:z", 0.0, 0.14)

	var dmg: float = _current_damage_roll()
	var splash: float = 4.2 if unit_data.has_passive("Area Attack") else 0.0
	if splash > 0.0 and game_manager != null and game_manager.has_method("get_enemies_of"):
		for e_obj in game_manager.call("get_enemies_of", team):
			var e := e_obj as Node3D
			if e != null and is_instance_valid(e) and e.get("is_dead") != true:
				if _horiz_dist(target.global_position, e.global_position) <= splash:
					var d_dealt: float = _deal_melee_to(e, dmg)
					on_dealt_damage(d_dealt)
		VfxBurst.spawn_ring(get_parent(), target.global_position, GameConstants.god_accent_color(unit_data.god), 0.5, splash, 0.28)
	else:
		var dealt: float = _deal_melee_to(target, dmg)
		on_dealt_damage(dealt)


func _deal_melee_to(target: Node3D, dmg: float) -> float:
	var dealt: float = 0.0
	if target.has_method("take_damage"):
		var res = target.call("take_damage", dmg, "melee", storm_charge_timer > 0.0)
		if typeof(res) == TYPE_FLOAT or typeof(res) == TYPE_INT:
			dealt = float(res)
		else:
			dealt = dmg
	if not (target is Altar) and not (target is ManaFountain):
		if unit_data.has_passive("Freezing Attack") and target.has_method("apply_freeze"):
			target.call("apply_freeze", 3.5, 150.0)
		if unit_data.has_passive("Entangling Attack") and target.has_method("apply_entangle"):
			target.call("apply_entangle", 4.5)
		if unit_data.has_passive("Knockdown Attack") and target.has_method("apply_stun"):
			target.call("apply_stun", 1.35)
		if unit_data.has_passive("Poison Attack") and target.has_method("apply_poison"):
			target.call("apply_poison", 54.0, 10.0)
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
	if target is Altar:
		hit_pos = (target as Altar).get_hit_center()
	elif target is ManaFountain:
		hit_pos = (target as ManaFountain).get_hit_center()
	VfxBurst.spawn_sphere(get_parent(), hit_pos, GameConstants.god_accent_color(unit_data.god), 0.25, 1.1, 0.2)
	return dealt


func _perform_ranged_attack(target: Node3D) -> void:
	if game_manager == null or not game_manager.has_method("spawn_creature_projectile"):
		return
	var start_p: Vector3 = global_position + Vector3(0.0, _base_hover_y() + 1.25, 0.0)
	var hits: int = maxi(unit_data.damage_hits, 1)
	if unit_data.has_passive("Triple Shot"):
		hits = 3
	# Cap per-volley projectiles for mobile FPS while preserving exact total damage on Warmonger (120 x 20 = 2400)
	var volley_count: int = mini(hits, 4)
	var dmg_scale: float = float(hits) / float(volley_count)
	var is_area: bool = unit_data.has_passive("Area Attack") or unit_data.has_passive("Area Stun") or unit_data.has_passive("Vacuum Attack") or unit_data.has_passive("Vortex Attack")
	var splash: float = 4.6 if is_area else 0.0
	var is_artillery: bool = unit_data.unit_type in ["Artillery", "Titan"]
	var is_hitscan: bool = unit_data.has_passive("Instant Hit")
	var is_line: bool = unit_data.has_passive("Line Attack")
	var accent: Color = GameConstants.god_accent_color(unit_data.god)

	for i in range(volley_count):
		var per_proj_dmg: float = _current_damage_roll() * dmg_scale
		var t_pos: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
		if volley_count > 1:
			var spread: float = (float(i) - float(volley_count - 1) * 0.5) * 1.1
			t_pos += Vector3(spread, 0.0, randf_range(-0.4, 0.4))
		game_manager.call(
			"spawn_creature_projectile",
			team,
			self,
			unit_data,
			start_p,
			t_pos,
			target,
			per_proj_dmg,
			"splash_ranged" if splash > 0.0 else "direct_ranged",
			splash,
			22.0 if is_artillery else 30.0,
			4.2 if is_artillery else 0.0,
			is_line,
			is_hitscan,
			accent
		)


func _perform_healing_beam(ally: Node3D) -> void:
	_attack_timer = maxf(unit_data.attack_speed_s, 1.5)
	if ally.has_method("heal"):
		ally.call("heal", 320.0)
	VfxBurst.spawn_beam(
		get_parent(),
		global_position + Vector3(0.0, 1.0, 0.0),
		ally.global_position + Vector3(0.0, 1.1, 0.0),
		Color(0.45, 1.0, 0.55),
		0.15,
		0.38
	)


func trigger_special() -> bool:
	if is_dead or is_immobile() or special_cd > 0.0:
		return false
	if unit_data == null or unit_data.special_ability == "":
		return false
	if unit_data.special_mana_cost > 0.0 and creature_mana < unit_data.special_mana_cost:
		return false
	var used: bool = _execute_special(unit_data.special_ability)
	if used:
		creature_mana = maxf(creature_mana - unit_data.special_mana_cost, 0.0)
		special_cd = 10.0
	return used


func _try_auto_special() -> void:
	var sp: String = unit_data.special_ability
	if unit_data.special_mana_cost > 0.0 and creature_mana < unit_data.special_mana_cost:
		return
	var hp_ratio: float = hp / maxf(max_hp, 1.0)
	match sp:
		"Lifeshield", "Rockform":
			if hp_ratio < 0.72:
				trigger_special()
		"Play Dead":
			if hp_ratio < 0.45:
				trigger_special()
		"Run Away":
			if hp_ratio < 0.5 or _find_combat_target() != null:
				trigger_special()
		"Stealth":
			if hp_ratio < 0.65:
				trigger_special()
		"Devour":
			if game_manager != null and game_manager.has_method("get_nearest_blue_soul") and game_manager.call("get_nearest_blue_soul", team, global_position, 10.0) != null:
				trigger_special()
		"Call Lightning", "Protector", "Halo of Earth", "Quake", "Stickbomb", "Viscous Oil", "Blightmites", "Web Pull", "Cage Pull", "Firewalk", "Rend Soul", "Divine Sight":
			if _find_combat_target() != null:
				trigger_special()
		"Breath of Life":
			if game_manager != null and game_manager.has_method("get_resurrectable_souls"):
				var corpses: Array = game_manager.call("get_resurrectable_souls", team, global_position, GameConstants.BREATH_OF_LIFE_RADIUS)
				if not corpses.is_empty():
					trigger_special()


func _execute_special(sp_name: String) -> bool:
	var parent_node: Node = get_parent()
	var accent: Color = GameConstants.god_accent_color(unit_data.god)
	var target: Node3D = _find_combat_target()
	match sp_name:
		"Lifeshield":
			apply_shield(0.45, 20.0)
			VfxBurst.spawn_ring(parent_node, global_position, accent, 0.5, 2.2, 0.35)
			return true
		"Rockform":
			apply_shield(0.65, 8.0)
			heal(120.0)
			VfxBurst.spawn_ring(parent_node, global_position, accent, 0.5, 2.2, 0.35)
			return true
		"Run Away":
			apply_speed_buff(1.6, 10.0)
			return true
		"Stealth":
			stealth_timer = 8.0
			return true
		"Play Dead":
			play_dead_timer = 6.0
			return true
		"Divine Sight":
			divine_sight_timer = 30.0
			VfxBurst.spawn_ring(parent_node, global_position, accent, 1.0, 14.0, 0.45)
			return true
		"Call Lightning":
			take_damage(max_hp * 0.08, "direct_spell", true)
			storm_charge_timer = 12.0
			_discharge_static_field()
			return true
		"Protector":
			_shield_allies_aoe(global_position, 10.0, 0.40, 30.0)
			return true
		"Halo of Earth":
			_shield_allies_aoe(global_position, 10.0, 0.45, 35.0)
			return true
		"Quake":
			_explode_aoe(global_position, 7.5, 340.0, "splash_spell", accent)
			return true
		"Firewalk":
			_explode_aoe(global_position, 7.0, 420.0, "splash_spell", accent)
			return true
		"Devour":
			if devour_stacks >= 5 or game_manager == null:
				return false
			if bool(game_manager.call("claim_nearest_soul_for_spell", null, global_position, 12.0, team)):
				devour_stacks += 1
				var bonus_hp: float = unit_data.max_hp * 0.22
				max_hp += bonus_hp
				hp = minf(hp + bonus_hp * 1.5, max_hp)
				_update_hp_bar()
				VfxBurst.spawn_ring(parent_node, global_position, accent, 0.6, 3.0, 0.4)
				return true
			return false
		"Web Pull", "Cage Pull":
			if target == null or target is Altar or target is ManaFountain:
				return false
			var pull: Vector3 = global_position - target.global_position
			pull.y = 0.0
			if pull.length_squared() > 0.1 and target.has_method("apply_knockback"):
				target.call("apply_knockback", pull.normalized() * 14.0)
			if target.has_method("apply_entangle"):
				target.call("apply_entangle", 3.0)
			VfxBurst.spawn_beam(parent_node, global_position + Vector3(0.0, 1.8, 0.0), target.global_position + Vector3(0.0, 1.2, 0.0), accent, 0.12, 0.35)
			return true
		"Stickbomb":
			if target == null or target is Altar or target is ManaFountain:
				return false
			if target.has_method("apply_stickbomb"):
				target.call("apply_stickbomb", 420.0, 3.5)
				VfxBurst.spawn_sphere(parent_node, target.global_position + Vector3(0.0, 1.4, 0.0), accent, 0.3, 1.4, 0.3)
				return true
			return false
		"Viscous Oil":
			if target == null:
				return false
			for e_obj in game_manager.call("get_enemies_of", team):
				var e := e_obj as Node3D
				if e != null and is_instance_valid(e) and e.get("is_dead") != true and _horiz_dist(target.global_position, e.global_position) <= 6.5:
					if e.has_method("apply_oil"):
						e.call("apply_oil", 15.0)
			VfxBurst.spawn_ring(parent_node, target.global_position, Color(0.28, 0.20, 0.14), 0.6, 6.5, 0.45)
			return true
		"Blightmites":
			if target == null:
				return false
			_explode_aoe(target.global_position, 5.5, 220.0, "splash_spell", accent)
			if target.has_method("apply_poison"):
				target.call("apply_poison", 45.0, 8.0)
			return true
		"Rend Soul":
			if target == null or target is Altar or target is ManaFountain:
				return false
			var souls_count: int = 1
			if target.is_in_group("creatures"):
				var td: UnitData = target.get("unit_data") as UnitData
				if td != null:
					souls_count = maxi(td.soul_cost, 1)
			if target.has_method("take_damage"):
				target.call("take_damage", 380.0 * float(souls_count), "direct_spell", false)
			VfxBurst.spawn_sphere(parent_node, target.global_position + Vector3(0.0, 1.4, 0.0), accent, 0.4, 2.8, 0.38)
			return true
		"Breath of Life":
			if game_manager == null or not game_manager.has_method("get_resurrectable_souls"):
				return false
			var candidates: Array = game_manager.call("get_resurrectable_souls", team, global_position, GameConstants.BREATH_OF_LIFE_RADIUS)
			if candidates.is_empty():
				return false
			var remaining_souls: int = GameConstants.BREATH_OF_LIFE_MAX_SOULS
			var revived_count: int = 0
			var breath_origin: Vector3 = global_position + Vector3(0.0, _base_hover_y() + 1.0, 0.0)
			for soul_obj in candidates:
				if remaining_souls <= 0:
					break
				var soul := soul_obj as SoulOrb
				if soul == null or not is_instance_valid(soul):
					continue
				var cost: int = maxi(soul.soul_count, 1)
				if cost > remaining_souls:
					continue
				var soul_pos := Vector3(soul.global_position.x, 0.0, soul.global_position.z)
				var revive_id: StringName = soul.source_unit_id
				var revive_owner: Node3D = soul.original_owner_wizard if (soul.original_owner_wizard != null and is_instance_valid(soul.original_owner_wizard)) else owner_wizard
				if not soul.claim(Vector3.ZERO, team):
					continue
				remaining_souls -= cost
				revived_count += 1
				game_manager.call("spawn_creature", team, soul_pos, revive_owner, current_order, revive_id)
				if parent_node != null:
					VfxBurst.spawn_beam(parent_node, breath_origin, soul_pos + Vector3(0.0, 1.0, 0.0), accent, 0.16, 0.42)
					VfxBurst.spawn_sphere(parent_node, soul_pos + Vector3(0.0, 1.0, 0.0), accent, 0.4, 2.2, 0.40)
			if revived_count > 0:
				if parent_node != null:
					VfxBurst.spawn_ring(parent_node, global_position, accent, 0.8, GameConstants.BREATH_OF_LIFE_RADIUS, 0.55)
				return true
			return false
	return false


func _explode_aoe(center: Vector3, radius: float, dmg: float, dtype: String, color: Color) -> void:
	if game_manager == null or not game_manager.has_method("get_enemies_of"):
		return
	for e_obj in game_manager.call("get_enemies_of", team):
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e.get("is_dead") == true:
			continue
		if e is ManaFountain and not (e as ManaFountain).is_constructed():
			continue
		if _horiz_dist(center, e.global_position) <= radius and e.has_method("take_damage"):
			e.call("take_damage", dmg, dtype, false)
	VfxBurst.spawn_ring(get_parent(), center, color, 0.6, radius, 0.42)


func _heal_allies_aoe(center: Vector3, radius: float, amt: float) -> void:
	if game_manager == null or not game_manager.has_method("get_allies_of"):
		return
	for a_obj in game_manager.call("get_allies_of", team):
		var a := a_obj as Node3D
		if a != null and is_instance_valid(a) and a.get("is_dead") != true and a.get("is_ghost") != true:
			if _horiz_dist(center, a.global_position) <= radius and a.has_method("heal"):
				a.call("heal", amt)
	VfxBurst.spawn_ring(get_parent(), center, Color(0.45, 1.0, 0.55), 0.6, radius, 0.45)


func _shield_allies_aoe(center: Vector3, radius: float, prot: float, dur: float) -> void:
	if game_manager == null or not game_manager.has_method("get_allies_of"):
		return
	for a_obj in game_manager.call("get_allies_of", team):
		var a := a_obj as Node3D
		if a != null and is_instance_valid(a) and a.get("is_dead") != true and a.get("is_ghost") != true:
			if _horiz_dist(center, a.global_position) <= radius and a.has_method("apply_shield"):
				a.call("apply_shield", prot, dur)
	VfxBurst.spawn_ring(get_parent(), center, GameConstants.god_accent_color(unit_data.god), 0.8, radius, 0.45)


func _find_wounded_ally(max_range: float) -> Node3D:
	if game_manager == null or not game_manager.has_method("get_allies_of"):
		return null
	var best: Node3D = null
	var lowest_ratio: float = 0.99
	for a_obj in game_manager.call("get_allies_of", team):
		var a := a_obj as Node3D
		if a == null or not is_instance_valid(a) or a == self or a.get("is_dead") == true or a.get("is_ghost") == true:
			continue
		if _horiz_dist(global_position, a.global_position) > max_range:
			continue
		var r: float = float(a.get("hp")) / maxf(float(a.get("max_hp")), 1.0)
		if r < lowest_ratio:
			lowest_ratio = r
			best = a
	return best


func _find_nearest_creature_any_team() -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("creatures"):
		var c := node as CreatureUnit
		if c == null or c == self or c.is_dead:
			continue
		var d: float = _horiz_dist(global_position, c.global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


func _team_has_divine_sight() -> bool:
	for node in get_tree().get_nodes_in_group("creatures"):
		var c := node as CreatureUnit
		if c != null and not c.is_dead and c.team == team and c.divine_sight_timer > 0.0:
			return true
	return false


func _find_combat_target() -> Node3D:
	if game_manager == null or not game_manager.has_method("get_enemies_of"):
		return null
	var aggro_range: float = GameConstants.CREATURE_FOLLOW_AGGRO_RANGE
	var anchor_pos: Vector3 = global_position
	match current_order:
		GameConstants.ArmyOrder.ATTACK:
			aggro_range = maxf(GameConstants.CREATURE_ATTACK_AGGRO_RANGE, unit_data.effective_attack_range)
		GameConstants.ArmyOrder.GUARD:
			aggro_range = maxf(GameConstants.CREATURE_GUARD_AGGRO_RANGE, unit_data.effective_attack_range)
			anchor_pos = guard_position
		_:
			if owner_wizard != null and is_instance_valid(owner_wizard):
				anchor_pos = owner_wizard.global_position

	var has_sight: bool = _team_has_divine_sight()
	var enemies: Array = game_manager.call("get_enemies_of", team)
	var best_target: Node3D = null
	var best_dist: float = INF
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e):
			continue
		if e is ManaFountain:
			if not (e as ManaFountain).is_constructed():
				continue
		elif e.get("is_dead") == true:
			continue
		if e is Altar:
			continue
		if e.is_in_group("creatures"):
			if e.has_method("is_playing_dead") and bool(e.call("is_playing_dead")):
				continue
			if not has_sight and e.has_method("is_stealthed") and bool(e.call("is_stealthed")):
				continue
		var d_anchor: float = _horiz_dist(anchor_pos, e.global_position)
		if d_anchor > aggro_range:
			continue
		var d_self: float = _horiz_dist(global_position, e.global_position)
		if d_self < best_dist:
			best_dist = d_self
			best_target = e

	if best_target != null:
		return best_target

	if current_order == GameConstants.ArmyOrder.ATTACK:
		var enemy_team: int = GameConstants.Team.ENEMY if team == GameConstants.Team.PLAYER else GameConstants.Team.PLAYER
		var altar: Node3D = game_manager.call("get_altar", enemy_team)
		if altar != null and is_instance_valid(altar) and altar.get("is_destroyed") != true:
			return altar

	return null


func _get_rally_position() -> Vector3:
	if is_manahoar():
		var m_angle: float = float(formation_index % 6) * (TAU / 6.0) + PI
		var m_offset := Vector3(cos(m_angle) * GameConstants.MANAHOAR_FOLLOW_RADIUS, 0.0, sin(m_angle) * GameConstants.MANAHOAR_FOLLOW_RADIUS)
		if current_order == GameConstants.ArmyOrder.GUARD:
			return guard_position + m_offset * 0.45
		if owner_wizard != null and is_instance_valid(owner_wizard):
			if owner_wizard.get("is_dead") == true:
				return global_position
			var fwd := Vector3(0.0, 0.0, -1.0) if team == GameConstants.Team.PLAYER else Vector3(0.0, 0.0, 1.0)
			if owner_wizard.has_method("get_forward_direction"):
				var wf: Vector3 = owner_wizard.call("get_forward_direction")
				wf.y = 0.0
				if wf.length_squared() > 0.001:
					fwd = wf.normalized()
			var right := Vector3(-fwd.z, 0.0, fwd.x)
			var slot: int = formation_index % 6
			var spread_deg: float = -55.0 + float(slot) * 22.0
			var spread_rad: float = deg_to_rad(spread_deg)
			var behind_dir: Vector3 = (-fwd * cos(spread_rad) + right * sin(spread_rad)).normalized()
			return owner_wizard.global_position + behind_dir * GameConstants.MANAHOAR_FOLLOW_RADIUS
		return guard_position

	var angle: float = float(formation_index % 8) * (TAU / 8.0)
	var ring_radius: float = 3.2 + float(formation_index / 8) * 1.8
	var offset := Vector3(cos(angle) * ring_radius, 0.0, sin(angle) * ring_radius)
	if current_order == GameConstants.ArmyOrder.GUARD:
		return guard_position + offset * 0.7
	if owner_wizard != null and is_instance_valid(owner_wizard) and owner_wizard.get("is_dead") != true:
		return owner_wizard.global_position + offset
	return guard_position


func _compute_separation() -> Vector3:
	var push := Vector3.ZERO
	var am_manahoar: bool = is_manahoar()
	var sep_radius: float = 1.6 if am_manahoar else GameConstants.CREATURE_SEPARATION_RADIUS
	for other_obj in get_tree().get_nodes_in_group("creatures"):
		if other_obj == self:
			continue
		var other := other_obj as CreatureUnit
		if other == null or not is_instance_valid(other):
			continue
		if am_manahoar and not other.is_manahoar():
			continue
		var diff: Vector3 = global_position - other.global_position
		diff.y = 0.0
		var d: float = diff.length()
		if d > 0.01 and d < sep_radius:
			push += diff.normalized() * ((sep_radius - d) / sep_radius)
	return push


func _update_manahoar_channeling_visuals(delta: float) -> void:
	_manahoar_pulse_time += delta
	_channel_beam_timer = maxf(_channel_beam_timer - delta, 0.0)
	var owned_manaliths: int = 0
	if game_manager != null and game_manager.has_method("get_owned_manalith_count"):
		owned_manaliths = int(game_manager.call("get_owned_manalith_count", team))
	var linked: bool = owned_manaliths > 0
	if _manahoar_dome_mat != null:
		if linked:
			_manahoar_dome_mat.albedo_color = GameConstants.COLOR_MANAHOAR
			_manahoar_dome_mat.emission = GameConstants.COLOR_MANAHOAR
			_manahoar_dome_mat.emission_energy_multiplier = 2.0 + sin(_manahoar_pulse_time * 4.5) * 0.45
		else:
			var muted := GameConstants.COLOR_MANAHOAR.darkened(0.55)
			_manahoar_dome_mat.albedo_color = muted
			_manahoar_dome_mat.emission = muted
			_manahoar_dome_mat.emission_energy_multiplier = 0.25
	if _aura_ring_mat != null:
		_aura_ring_mat.albedo_color = Color(0.28, 0.96, 0.88, 0.30 if linked else 0.08)
		_aura_ring_mat.emission_energy_multiplier = 0.85 if linked else 0.15
	if linked and _channel_beam_timer <= 0.0 and owner_wizard != null and is_instance_valid(owner_wizard):
		var wiz_dead: bool = owner_wizard.get("is_dead") == true
		var wiz_ghost: bool = owner_wizard.get("is_ghost") == true
		if (not wiz_dead or wiz_ghost) and _horiz_dist(global_position, owner_wizard.global_position) <= GameConstants.MANAHOAR_AURA_RADIUS:
			var wiz_mana: float = float(owner_wizard.get("mana")) if owner_wizard.get("mana") != null else 0.0
			var wiz_max_mana: float = float(owner_wizard.get("max_mana")) if owner_wizard.get("max_mana") != null else 0.0
			if wiz_mana < wiz_max_mana - 1.0:
				var vfx_parent: Node = game_manager.get("_projectiles_root") as Node if game_manager != null else null
				if vfx_parent == null:
					vfx_parent = get_parent()
				if vfx_parent != null:
					VfxBurst.spawn_beam(
						vfx_parent,
						global_position + Vector3(0.0, 1.24, 0.0),
						owner_wizard.global_position + Vector3(0.0, 1.3, 0.0),
						GameConstants.COLOR_MANAHOAR,
						0.09,
						0.28
					)
				_channel_beam_timer = 0.45


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _build_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		var scale_f: float = _silhouette_scale()
		cap.radius = 0.48 * scale_f
		cap.height = 1.55 * scale_f
		col.shape = cap
		col.position = Vector3(0.0, 0.8 * scale_f, 0.0)
		add_child(col)


func _silhouette_scale() -> float:
	match unit_data.unit_type:
		"Titan":
			return 1.7
		"Tank":
			return 1.45
		"Artillery", "Brawler":
			return 1.2
		"Bug":
			return 0.9
		"Other":
			return 0.95
		_:
			return 1.0


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var god_mat := GameConstants.make_simple_material(GameConstants.god_color(unit_data.god), 0.25, 0.72)
	var accent_mat := GameConstants.make_simple_material(GameConstants.god_accent_color(unit_data.god), 0.85, 0.28)
	var team_mat := GameConstants.make_simple_material(GameConstants.team_color(team), 0.7, 0.35)
	var s: float = _silhouette_scale()

	if is_manahoar():
		var sphere := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.46
		sm.height = 0.86
		sphere.mesh = sm
		sphere.position = Vector3(0.0, 0.65, 0.0)
		sphere.material_override = GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.1, 0.65)
		_visual_root.add_child(sphere)

		var dome := MeshInstance3D.new()
		var dm := SphereMesh.new()
		dm.radius = 0.28
		dm.height = 0.52
		dome.mesh = dm
		dome.position = Vector3(0.0, 1.24, 0.0)
		_manahoar_dome_mat = GameConstants.make_simple_material(GameConstants.COLOR_MANAHOAR, 2.0, 0.12)
		dome.material_override = _manahoar_dome_mat
		_visual_root.add_child(dome)

		_aura_ring = MeshInstance3D.new()
		var a_torus := TorusMesh.new()
		a_torus.inner_radius = GameConstants.MANAHOAR_AURA_RADIUS - 0.14
		a_torus.outer_radius = GameConstants.MANAHOAR_AURA_RADIUS
		a_torus.rings = 28
		a_torus.ring_segments = 4
		_aura_ring.mesh = a_torus
		_aura_ring.position = Vector3(0.0, 0.05, 0.0)
		_aura_ring.scale = Vector3(1.0, 0.12, 1.0)
		_aura_ring_mat = GameConstants.make_simple_material(Color(0.28, 0.96, 0.88, 0.22), 0.7, 0.3, true)
		_aura_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_aura_ring.material_override = _aura_ring_mat
		add_child(_aura_ring)
	else:
		# Distinct body silhouettes by Sacrifice role/type
		var body := MeshInstance3D.new()
		if unit_data.unit_type == "Bug":
			var bsp := SphereMesh.new()
			bsp.radius = 0.55 * s
			bsp.height = 0.75 * s
			body.mesh = bsp
			body.position = Vector3(0.0, 0.45 * s, 0.0)
		elif unit_data.unit_type in ["Sniper", "Lvl 1 Ranger", "Glass Cannon"]:
			var bcyl := CylinderMesh.new()
			bcyl.top_radius = 0.28 * s
			bcyl.bottom_radius = 0.44 * s
			bcyl.height = 1.45 * s
			body.mesh = bcyl
			body.position = Vector3(0.0, 0.75 * s, 0.0)
		else:
			var bbox := BoxMesh.new()
			bbox.size = Vector3(0.88 * s, 1.05 * s, 0.68 * s)
			body.mesh = bbox
			body.position = Vector3(0.0, 0.78 * s, 0.0)
		body.material_override = god_mat
		_visual_root.add_child(body)

		var head := MeshInstance3D.new()
		var hsp := SphereMesh.new()
		hsp.radius = 0.28 * s
		hsp.height = 0.56 * s
		head.mesh = hsp
		head.position = Vector3(0.0, 1.56 * s, 0.0)
		head.material_override = accent_mat
		_visual_root.add_child(head)

		# Wings for airborne units
		if unit_data.is_air():
			for sx in [-0.85 * s, 0.85 * s]:
				var wing := MeshInstance3D.new()
				var wbox := BoxMesh.new()
				wbox.size = Vector3(0.95 * s, 0.1 * s, 0.55 * s)
				wing.mesh = wbox
				wing.position = Vector3(sx, 1.15 * s, 0.1 * s)
				wing.material_override = team_mat
				_visual_root.add_child(wing)

		# Facing visor strip
		var visor := MeshInstance3D.new()
		var vbox := BoxMesh.new()
		vbox.size = Vector3(0.38 * s, 0.14 * s, 0.08 * s)
		visor.mesh = vbox
		visor.position = Vector3(0.0, 1.58 * s, -0.27 * s)
		visor.material_override = team_mat
		_visual_root.add_child(visor)

	# Shield sphere overlay
	_shield_shell = MeshInstance3D.new()
	var sh_sp := SphereMesh.new()
	sh_sp.radius = 0.95 * s
	sh_sp.height = 1.9 * s
	_shield_shell.mesh = sh_sp
	_shield_shell.position = Vector3(0.0, 0.95 * s, 0.0)
	_shield_shell.material_override = GameConstants.make_simple_material(Color(0.65, 0.95, 1.0, 0.28), 1.4, 0.2, true)
	_shield_shell.visible = false
	_visual_root.add_child(_shield_shell)

	# Ground order ring
	_order_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.68 * s
	torus.outer_radius = 0.82 * s
	torus.rings = 18
	torus.ring_segments = 6
	_order_ring.mesh = torus
	_order_ring.position = Vector3(0.0, 0.06, 0.0)
	_order_ring.scale = Vector3(1.0, 0.16, 1.0)
	_order_ring_mat = GameConstants.make_simple_material(Color(0.24, 0.62, 1.0, 0.65), 0.9, 0.4, true)
	_order_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_order_ring.material_override = _order_ring_mat
	add_child(_order_ring)

	var bar_y: float = _base_hover_y() + 2.15 * s
	_build_hp_bar(bar_y, GameConstants.COLOR_MANAHOAR if is_manahoar() else GameConstants.team_color(team))

	_name_label = Label3D.new()
	_name_label.text = "L%d %s" % [unit_data.level, unit_data.display_name]
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 28
	_name_label.pixel_size = 0.011
	_name_label.position = Vector3(0.0, bar_y + 0.36, 0.0)
	_name_label.modulate = GameConstants.god_accent_color(unit_data.god)
	_name_label.outline_size = 6
	add_child(_name_label)


func _build_hp_bar(y_pos: float, fill_color: Color) -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, y_pos, 0.0)
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(1.3, 0.18)
	bg.mesh = bg_quad
	var bg_mat := GameConstants.make_simple_material(Color(0.07, 0.08, 0.10, 0.85), 0.0, 1.0, true)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(1.2, 0.11)
	_hp_fill.mesh = fill_quad
	_hp_fill.position = Vector3(0.0, 0.0, 0.01)
	_hp_fill_mat = GameConstants.make_simple_material(fill_color, 1.0, 0.4)
	_hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill.material_override = _hp_fill_mat
	_hp_bar_root.add_child(_hp_fill)


func _update_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -0.6 * (1.0 - ratio)


func _update_order_ring() -> void:
	if _order_ring_mat == null:
		return
	var col: Color = GameConstants.COLOR_MANAHOAR if is_manahoar() else GameConstants.team_color(team)
	if team == GameConstants.Team.PLAYER and not is_manahoar():
		match current_order:
			GameConstants.ArmyOrder.ATTACK:
				col = Color(1.0, 0.56, 0.2)
			GameConstants.ArmyOrder.GUARD:
				col = Color(0.32, 0.92, 0.56)
			_:
				col = GameConstants.COLOR_PLAYER_BRIGHT
	_order_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.72)
	_order_ring_mat.emission = col
