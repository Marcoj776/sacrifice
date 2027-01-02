class_name WizardController
extends CharacterBody3D

signal stats_changed(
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
)
signal order_changed(order: int)
signal feedback_message(text: String)
signal spellbook_changed()
signal casting_changed(active: bool, label: String, elapsed: float, duration: float, is_stationary: bool, color: Color)
signal camera_mode_changed(is_strategic: bool)
signal strategic_tap_mode_changed(mode: int)

enum CastKind {
	NONE = 0,
	SPELL = 1,
	SUMMON = 2,
}

var team: int = GameConstants.Team.PLAYER
var god_id: StringName = GameConstants.GOD_PERSEPHONE
var available_units: Array[UnitData] = []
var available_spells: Array[SpellData] = []
var selected_unit_id: StringName = &"druid"
var selected_spell_id: StringName = &"wrath"
var secondary_spell_id: StringName = &"heal"
var last_dead_unit_id: StringName = &""

var max_hp: float = GameConstants.WIZARD_MAX_HP
var hp: float = GameConstants.WIZARD_MAX_HP
var max_mana: float = GameConstants.WIZARD_MAX_MANA
var mana: float = GameConstants.WIZARD_MAX_MANA
var mana_regen: float = GameConstants.WIZARD_BASE_MANA_REGEN
var active_mana_source: String = "No Mana Source"
var souls: int = GameConstants.WIZARD_STARTING_SOULS
var current_order: int = GameConstants.ArmyOrder.FOLLOW
var is_dead: bool = false
var is_ghost: bool = false
var blue_soul_in_range: bool = false
var red_soul_in_range: bool = false

# Strategic top-down camera state
var is_strategic_view: bool = false
var strategic_follow_wizard: bool = true
var strategic_height: float = GameConstants.STRATEGIC_DEFAULT_HEIGHT
var strategic_focus: Vector3 = Vector3.ZERO
var strategic_tap_mode: int = GameConstants.StrategicTapMode.MOVE
var has_move_waypoint: bool = false
var strategic_move_target: Vector3 = Vector3.ZERO
var has_strategic_target: bool = false
var strategic_target_pos: Vector3 = Vector3.ZERO

# Active casting state
var cast_kind: int = CastKind.NONE
var cast_id: StringName = &""
var cast_display_name: String = ""
var cast_elapsed: float = 0.0
var cast_duration: float = 0.0
var cast_is_stationary: bool = false
var cast_target_pos: Vector3 = Vector3.ZERO
var cast_target_soul: SoulOrb = null
var cast_mana_reserved: float = 0.0
var cast_souls_reserved: int = 0
var cast_color: Color = GameConstants.COLOR_PLAYER_BRIGHT

# Active buffs & statuses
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

# External input hooks (driven by virtual joystick & touch camera area on mobile)
var touch_move_input: Vector2 = Vector2.ZERO
var touch_camera_yaw_delta: float = 0.0
var touch_camera_pitch_delta: float = 0.0

var _yaw: float = 0.0
var _pitch: float = -0.46
var _camera_pivot: Node3D
var _tp_camera_anchor: Node3D
var _camera: Camera3D
var _camera_blend: float = 0.0
var _visual_root: Node3D
var _ghost_visual_root: Node3D
var _robe_mat: StandardMaterial3D
var _hat_mat: StandardMaterial3D
var _staff_orb: MeshInstance3D
var _shield_shell: MeshInstance3D
var _cast_ring: MeshInstance3D
var _cast_ring_mat: StandardMaterial3D
var _reticle: MeshInstance3D
var _guard_marker: MeshInstance3D
var _waypoint_marker: MeshInstance3D
var _knockback: Vector3 = Vector3.ZERO

var _unit_cooldowns: Dictionary = {}
var _spell_cooldowns: Dictionary = {}
var _harvest_cd: float = 0.0
var _aura_tick_timer: float = 0.5
var _hud_emit_timer: float = 0.0
var _right_dragging: bool = false
var _walk_time: float = 0.0


func _ready() -> void:
	hp = max_hp
	mana = max_mana
	strategic_focus = Vector3(global_position.x, 0.0, global_position.z)
	collision_layer = GameConstants.LAYER_PLAYER
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_ENEMY
	_build_collision()
	_build_visuals()
	_build_ghost_visuals()
	_build_camera()
	_build_reticle()
	configure_god(god_id)
	_update_mana_from_sources()
	emit_stats()


func configure_god(new_god_id: StringName) -> void:
	god_id = new_god_id
	available_units = UnitCatalog.get_units_for_god(god_id, true)
	available_spells = SpellCatalog.get_spells_for_god(god_id, true)
	_unit_cooldowns.clear()
	_spell_cooldowns.clear()
	last_dead_unit_id = &""

	var starters: Array[StringName] = UnitCatalog.get_starter_guards_for_god(god_id)
	selected_unit_id = starters[0] if starters.size() > 0 else &"druid"
	var ba := SpellCatalog.get_basic_attack_spell(god_id)
	selected_spell_id = ba.spell_id if ba != null else &"wrath"
	secondary_spell_id = &"heal"

	if _robe_mat != null:
		_robe_mat.albedo_color = GameConstants.god_color(god_id)
		_robe_mat.emission = GameConstants.god_color(god_id)
	if _hat_mat != null:
		_hat_mat.albedo_color = GameConstants.god_color(god_id).darkened(0.28)
		_hat_mat.emission = GameConstants.god_color(god_id).darkened(0.28)
	spellbook_changed.emit()


func get_selected_unit_data() -> UnitData:
	return UnitCatalog.get_unit(selected_unit_id)


func get_selected_spell_data() -> SpellData:
	return SpellCatalog.get_spell(selected_spell_id)


func get_unit_cooldown_left(unit_id: StringName) -> float:
	return maxf(float(_unit_cooldowns.get(unit_id, 0.0)), 0.0)


func get_spell_cooldown_left(spell_id: StringName) -> float:
	return maxf(float(_spell_cooldowns.get(spell_id, 0.0)), 0.0)


func select_unit(unit_id: StringName) -> bool:
	if not UnitCatalog.is_unit_allowed_for_god(god_id, unit_id):
		return false
	selected_unit_id = unit_id
	spellbook_changed.emit()
	emit_stats()
	return true


func select_spell(spell_id: StringName) -> bool:
	if not SpellCatalog.is_spell_allowed_for_god(god_id, spell_id):
		return false
	selected_spell_id = spell_id
	spellbook_changed.emit()
	emit_stats()
	return true


func _is_match_playing() -> bool:
	if game_manager == null:
		return true
	return int(game_manager.get("match_state")) != GameConstants.MatchState.SELECT_GOD


func _unhandled_input(event: InputEvent) -> void:
	if not _is_match_playing():
		return
	if event.is_action_pressed("toggle_strategic_view"):
		toggle_strategic_view()
		return
	if is_dead and not is_ghost:
		return
	if is_strategic_view:
		_right_dragging = false
		if event is InputEventKey:
			var ske := event as InputEventKey
			if ske.pressed and not ske.echo:
				if ske.keycode == KEY_ESCAPE:
					if is_casting():
						cancel_cast(false)
					else:
						set_strategic_view(false)
					return
				elif ske.keycode == KEY_SPACE or ske.keycode == KEY_H:
					center_strategic_on_wizard()
					return
	else:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_right_dragging = mb.pressed
		elif event is InputEventMouseMotion and _right_dragging:
			var mm := event as InputEventMouseMotion
			_yaw -= mm.relative.x * 0.0065
			_pitch = clampf(_pitch - mm.relative.y * 0.0045, -0.82, -0.18)

		if event is InputEventKey:
			var ke := event as InputEventKey
			if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE and is_casting():
				cancel_cast(false)
				return

	if event.is_action_pressed("order_follow"):
		set_army_order(GameConstants.ArmyOrder.FOLLOW)
		return
	elif event.is_action_pressed("order_attack"):
		set_army_order(GameConstants.ArmyOrder.ATTACK)
		return
	elif event.is_action_pressed("order_guard"):
		set_army_order(GameConstants.ArmyOrder.GUARD)
		return

	if event.is_action_pressed("cast_bolt"):
		if is_strategic_view and event is InputEventMouseButton:
			return
		cast_selected_spell()
	elif event.is_action_pressed("cast_fireball"):
		cast_secondary_spell()
	elif event.is_action_pressed("summon_unit"):
		summon_selected_unit()
	elif event.is_action_pressed("summon_manahoar"):
		summon_manahoar()
	elif event.is_action_pressed("harvest_soul"):
		harvest_nearest_soul()
	elif event.is_action_pressed("use_army_special"):
		trigger_army_specials()


func _physics_process(delta: float) -> void:
	if not _is_match_playing():
		return

	_update_camera_rotation(delta)

	if is_dead and not is_ghost:
		_update_camera_transform(delta)
		return

	_tick_cooldowns(delta)
	_tick_statuses(delta)
	_harvest_cd = maxf(_harvest_cd - delta, 0.0)
	_knockback = _knockback.move_toward(Vector3.ZERO, 22.0 * delta)

	if not is_dead or is_ghost:
		_update_mana_from_sources()
		mana = minf(mana + mana_regen * delta, max_mana)

	if is_ghost and mana >= max_mana - 0.01:
		_resurrect()

	if not is_ghost and not is_dead:
		_tick_casting(delta)
		_auto_pickup_blue_souls()

	var immobile: bool = (not is_ghost) and (stun_timer > 0.0 or entangle_timer > 0.0 or freeze_timer > 0.0 or (is_casting() and cast_is_stationary))
	var move_vec := Vector2.ZERO
	if not immobile:
		if Input.is_action_pressed("move_left"):
			move_vec.x -= 1.0
		if Input.is_action_pressed("move_right"):
			move_vec.x += 1.0
		if Input.is_action_pressed("move_forward"):
			move_vec.y -= 1.0
		if Input.is_action_pressed("move_back"):
			move_vec.y += 1.0
		if touch_move_input.length_squared() > 0.01:
			move_vec += touch_move_input
		if move_vec.length() > 1.0:
			move_vec = move_vec.normalized()

	var world_dir := Vector3.ZERO
	if move_vec.length_squared() > 0.001:
		has_move_waypoint = false
		var cam_basis: Basis = Basis.IDENTITY if is_strategic_view else Basis(Vector3.UP, _yaw)
		var forward: Vector3 = -cam_basis.z
		var right: Vector3 = cam_basis.x
		world_dir = (right * move_vec.x - forward * move_vec.y)
		world_dir.y = 0.0
	elif not immobile and has_move_waypoint:
		var to_wp: Vector3 = strategic_move_target - global_position
		to_wp.y = 0.0
		if to_wp.length() <= 0.85:
			has_move_waypoint = false
		else:
			world_dir = to_wp.normalized()

	var active_root: Node3D = _ghost_visual_root if is_ghost else _visual_root
	if world_dir.length_squared() > 0.001:
		world_dir = world_dir.normalized()
		var target_yaw: float = atan2(-world_dir.x, -world_dir.z)
		if active_root != null:
			active_root.rotation.y = lerp_angle(active_root.rotation.y, target_yaw, 12.0 * delta)
			_walk_time += delta * (4.5 if is_ghost else 11.0)
			active_root.position.y = (0.55 + sin(_walk_time) * 0.22) if is_ghost else absf(sin(_walk_time)) * 0.12
	else:
		if active_root != null:
			active_root.rotation.y = lerp_angle(active_root.rotation.y, _yaw, 4.0 * delta)
			if is_ghost:
				_walk_time += delta * 3.0
				active_root.position.y = 0.55 + sin(_walk_time) * 0.22
			else:
				active_root.position.y = lerpf(active_root.position.y, 0.0, 10.0 * delta)

	var move_speed: float = GameConstants.WIZARD_GHOST_MOVE_SPEED if is_ghost else GameConstants.WIZARD_MOVE_SPEED
	if not is_ghost and speed_buff_timer > 0.0:
		move_speed *= speed_buff_mult
	velocity = world_dir * move_speed + (Vector3.ZERO if is_ghost else _knockback)
	velocity.y = 0.0
	move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.y = 0.0

	if _waypoint_marker != null:
		_waypoint_marker.visible = has_move_waypoint and not (is_dead and not is_ghost)
		if _waypoint_marker.visible:
			_waypoint_marker.global_position = Vector3(strategic_move_target.x, 0.1, strategic_move_target.z)

	if _shield_shell != null:
		_shield_shell.visible = (not is_ghost) and shield_timer > 0.0

	if _cast_ring != null:
		_cast_ring.visible = (not is_ghost) and is_casting()
		if _cast_ring.visible:
			var p: float = get_cast_progress()
			var sc: float = lerpf(0.85, 1.55, p)
			_cast_ring.scale = Vector3(sc, 0.16, sc)
			if _cast_ring_mat != null:
				_cast_ring_mat.albedo_color = Color(cast_color.r, cast_color.g, cast_color.b, 0.78)
				_cast_ring_mat.emission = cast_color

	if not is_ghost:
		_update_reticle()

	_update_camera_transform(delta)

	_hud_emit_timer += delta
	if _hud_emit_timer >= 0.08:
		_hud_emit_timer = 0.0
		emit_stats()


func _auto_pickup_blue_souls() -> void:
	if game_manager == null or not game_manager.has_method("get_nearest_blue_soul"):
		return
	var blue: SoulOrb = game_manager.call("get_nearest_blue_soul", team, global_position, GameConstants.SOUL_AUTO_PICKUP_RADIUS)
	if blue != null and is_instance_valid(blue):
		var count: int = maxi(blue.soul_count, 1)
		if blue.claim(global_position, team):
			souls += count
			_pulse_staff()
			feedback_message.emit("+%d Blue Soul(s)!" % count)
			emit_stats()


func _tick_cooldowns(delta: float) -> void:
	for k in _unit_cooldowns.keys():
		var left: float = maxf(float(_unit_cooldowns[k]) - delta, 0.0)
		_unit_cooldowns[k] = left
	for k in _spell_cooldowns.keys():
		var left: float = maxf(float(_spell_cooldowns[k]) - delta, 0.0)
		_spell_cooldowns[k] = left


func _tick_statuses(delta: float) -> void:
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

	if shield_timer > 0.0:
		shield_timer = maxf(shield_timer - delta, 0.0)
		if shield_spell_id in [&"fireform", &"protective_swarm"] and not is_ghost and not is_dead:
			_aura_tick_timer -= delta
			if _aura_tick_timer <= 0.0:
				_aura_tick_timer = 0.5
				_tick_wizard_shield_aura()
		if shield_timer <= 0.0:
			shield_reduction = 0.0
			shield_spell_id = &""


func _tick_wizard_shield_aura() -> void:
	if game_manager == null or not game_manager.has_method("get_enemies_of"):
		return
	var is_fire: bool = shield_spell_id == &"fireform"
	var aura_dps: float = 180.0 if is_fire else 120.0
	var aura_col: Color = GameConstants.god_accent_color(GameConstants.GOD_PYRO if is_fire else GameConstants.GOD_CHARNEL)
	for e_obj in game_manager.call("get_enemies_of", team):
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar or e is ManaFountain:
			continue
		if e.get("is_dead") == true:
			continue
		var dx: float = e.global_position.x - global_position.x
		var dz: float = e.global_position.z - global_position.z
		if sqrt(dx * dx + dz * dz) <= 5.5 and e.has_method("take_damage"):
			var dealt: float = float(e.call("take_damage", aura_dps * 0.5, "splash_spell", false))
			if not is_fire and dealt > 0.0:
				heal(dealt * 0.5)
	VfxBurst.spawn_ring(get_parent(), global_position, aura_col, 1.0, 5.5, 0.35)


func _update_mana_from_sources() -> void:
	if game_manager != null and game_manager.has_method("get_mana_regen_info"):
		var info: Dictionary = game_manager.call("get_mana_regen_info", team, global_position)
		mana_regen = float(info.get("rate", 0.0))
		active_mana_source = String(info.get("source", "No Mana Source"))
	else:
		mana_regen = GameConstants.WIZARD_BASE_MANA_REGEN
		active_mana_source = "No Mana Source"


func add_camera_drag(delta: Vector2) -> void:
	touch_camera_yaw_delta += delta.x
	touch_camera_pitch_delta += delta.y


func get_forward_direction() -> Vector3:
	return (-Basis(Vector3.UP, _yaw).z).normalized()


func get_aim_target_position() -> Vector3:
	if is_strategic_view and has_strategic_target:
		if game_manager != null and game_manager.has_method("get_enemies_of"):
			var s_enemies: Array = game_manager.call("get_enemies_of", team)
			var best_e: Node3D = null
			var best_d: float = 5.0
			for e_obj in s_enemies:
				var e := e_obj as Node3D
				if e == null or not is_instance_valid(e):
					continue
				if e is ManaFountain and not (e as ManaFountain).is_constructed():
					continue
				elif e.get("is_dead") == true or e.get("is_destroyed") == true:
					continue
				var dist_from_wiz: float = Vector2(e.global_position.x - global_position.x, e.global_position.z - global_position.z).length()
				if dist_from_wiz > 28.0:
					continue
				var dist_from_tap: float = Vector2(e.global_position.x - strategic_target_pos.x, e.global_position.z - strategic_target_pos.z).length()
				if dist_from_tap <= best_d:
					best_d = dist_from_tap
					best_e = e
			if best_e != null:
				return Vector3(best_e.global_position.x, 0.0, best_e.global_position.z)

		var offset: Vector3 = Vector3(strategic_target_pos.x - global_position.x, 0.0, strategic_target_pos.z - global_position.z)
		if offset.length() > 26.0:
			offset = offset.normalized() * 26.0
		var clamped_target: Vector3 = global_position + offset
		clamped_target.x = clampf(clamped_target.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
		clamped_target.z = clampf(clamped_target.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
		clamped_target.y = 0.0
		return clamped_target

	var forward := get_forward_direction()
	var default_pos: Vector3 = global_position + forward * 10.0
	default_pos.x = clampf(default_pos.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	default_pos.z = clampf(default_pos.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	default_pos.y = 0.0

	if game_manager != null and game_manager.has_method("get_enemies_of"):
		var enemies: Array = game_manager.call("get_enemies_of", team)
		var best_enemy: Node3D = null
		var best_score: float = INF
		for e_obj in enemies:
			var e := e_obj as Node3D
			if e == null or not is_instance_valid(e):
				continue
			if e is ManaFountain and not (e as ManaFountain).is_constructed():
				continue
			elif e.get("is_dead") == true or e.get("is_destroyed") == true:
				continue
			var to_e: Vector3 = e.global_position - global_position
			to_e.y = 0.0
			var dist: float = to_e.length()
			if dist < 0.8 or dist > 26.0:
				continue
			var dot_val: float = forward.dot(to_e.normalized())
			if dot_val >= 0.65:
				var score: float = dist * (1.2 - dot_val)
				if score < best_score:
					best_score = score
					best_enemy = e
		if best_enemy != null:
			return Vector3(best_enemy.global_position.x, 0.0, best_enemy.global_position.z)

	return default_pos


func cast_selected_spell() -> bool:
	return cast_spell_by_id(selected_spell_id)


func cast_secondary_spell() -> bool:
	return cast_spell_by_id(secondary_spell_id)


func is_casting() -> bool:
	return cast_kind != CastKind.NONE


func get_cast_progress() -> float:
	if cast_kind == CastKind.NONE or cast_duration <= 0.0:
		return 0.0
	return clampf(cast_elapsed / cast_duration, 0.0, 1.0)


func cancel_cast(interrupted: bool = false) -> void:
	if cast_kind == CastKind.NONE:
		return
	var prev_name: String = cast_display_name
	mana = minf(mana + cast_mana_reserved, max_mana)
	souls += cast_souls_reserved
	cast_kind = CastKind.NONE
	cast_id = &""
	cast_display_name = ""
	cast_elapsed = 0.0
	cast_duration = 0.0
	cast_is_stationary = false
	cast_target_soul = null
	cast_mana_reserved = 0.0
	cast_souls_reserved = 0
	casting_changed.emit(false, "", 0.0, 0.0, false, cast_color)
	if interrupted:
		feedback_message.emit("%s interrupted!" % prev_name)
	else:
		feedback_message.emit("%s canceled." % prev_name)
	emit_stats()


func _tick_casting(delta: float) -> void:
	if cast_kind == CastKind.NONE:
		return
	cast_elapsed += delta
	casting_changed.emit(true, cast_display_name, minf(cast_elapsed, cast_duration), cast_duration, cast_is_stationary, cast_color)
	if cast_elapsed >= cast_duration:
		_complete_cast()


func _complete_cast() -> void:
	var kind: int = cast_kind
	var cid: StringName = cast_id
	var cname: String = cast_display_name
	var cpos: Vector3 = cast_target_pos
	var csoul: SoulOrb = cast_target_soul
	var m_res: float = cast_mana_reserved
	var s_res: int = cast_souls_reserved

	# Reset cast state before invoking SpellExecutor (so SpellExecutor can read cast_target_soul only via temp restore or arg)
	cast_kind = CastKind.NONE
	cast_id = &""
	cast_display_name = ""
	cast_elapsed = 0.0
	cast_duration = 0.0
	cast_is_stationary = false
	cast_mana_reserved = 0.0
	cast_souls_reserved = 0

	if kind == CastKind.SPELL:
		var sp := SpellCatalog.get_spell(cid)
		cast_target_soul = csoul
		var ok: bool = sp != null and SpellExecutor.cast_spell(game_manager, self, team, sp, cpos)
		cast_target_soul = null
		if ok:
			_spell_cooldowns[cid] = sp.cooldown_s
			_pulse_staff()
			feedback_message.emit("%s!" % sp.display_name)
		else:
			mana = minf(mana + m_res, max_mana)
			souls += s_res
			feedback_message.emit("%s fizzled — Mana refunded." % cname)
	elif kind == CastKind.SUMMON:
		var u := UnitCatalog.get_unit(cid)
		cast_target_soul = null
		if u != null and game_manager != null:
			_unit_cooldowns[cid] = u.cooldown_time_s
			var dir_mult: float = -2.5 if u.is_manahoar() else 3.8
			var spawn_pos: Vector3 = global_position + get_forward_direction() * dir_mult
			spawn_pos.x = clampf(spawn_pos.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
			spawn_pos.z = clampf(spawn_pos.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
			spawn_pos.y = 0.0
			var order: int = GameConstants.ArmyOrder.FOLLOW if u.is_manahoar() else current_order
			game_manager.call("spawn_creature", team, spawn_pos, self, order, cid)
			_pulse_staff()
			if u.is_manahoar():
				var owned_m: int = int(game_manager.call("get_owned_manalith_count", team))
				feedback_message.emit(
					"Manahoar Summoned! (Linked to %d Manalith%s)" % [owned_m, "" if owned_m == 1 else "s"]
					if owned_m > 0
					else "Manahoar Summoned! Capture a Fountain to build a Manalith & channel Mana"
				)
			else:
				feedback_message.emit("%s Summoned!" % u.display_name)
		else:
			mana = minf(mana + m_res, max_mana)
			souls += s_res

	casting_changed.emit(false, "", 0.0, 0.0, false, cast_color)
	emit_stats()


func cast_spell_by_id(spell_id: StringName) -> bool:
	if is_dead or is_ghost:
		if is_ghost:
			feedback_message.emit("Ghost Form — recharge Mana to Resurrect!")
		return false
	if stun_timer > 0.0 or freeze_timer > 0.0:
		feedback_message.emit("Cannot cast while stunned or frozen!")
		return false
	if is_casting():
		feedback_message.emit("Already casting %s!" % cast_display_name)
		return false
	if game_manager == null:
		return false
	if not SpellCatalog.is_spell_allowed_for_god(god_id, spell_id):
		feedback_message.emit("Spell belongs to another god!")
		return false
	var sp := SpellCatalog.get_spell(spell_id)
	if sp == null:
		return false
	if get_spell_cooldown_left(spell_id) > 0.0:
		feedback_message.emit("%s recharging (%.1fs)" % [sp.display_name, get_spell_cooldown_left(spell_id)])
		return false
	if mana < sp.mana_cost:
		feedback_message.emit("Need %d Mana for %s!" % [int(round(sp.mana_cost)), sp.display_name])
		return false

	var locked_soul: SoulOrb = null
	if spell_id == &"convert":
		var own_altar: Altar = game_manager.call("get_altar", team) if game_manager.has_method("get_altar") else null
		if own_altar == null or not is_instance_valid(own_altar) or own_altar.is_destroyed:
			feedback_message.emit("Need an intact Altar to Convert souls!")
			return false
		if game_manager.has_method("get_nearest_red_soul"):
			locked_soul = game_manager.call("get_nearest_red_soul", team, global_position, maxf(sp.area_radius, GameConstants.HARVEST_RANGE))
		if locked_soul == null or not is_instance_valid(locked_soul):
			feedback_message.emit("No Red Soul in range to Convert!")
			return false

	var target_pos: Vector3 = locked_soul.global_position if locked_soul != null else get_aim_target_position()
	mana -= sp.mana_cost
	cast_kind = CastKind.SPELL
	cast_id = spell_id
	cast_display_name = sp.display_name
	cast_elapsed = 0.0
	cast_duration = maxf(sp.casting_time_s, 0.0)
	cast_is_stationary = sp.is_stationary()
	cast_target_pos = target_pos
	cast_target_soul = locked_soul
	cast_mana_reserved = sp.mana_cost
	cast_souls_reserved = 0
	cast_color = sp.accent_color

	if cast_duration <= 0.0:
		_complete_cast()
	else:
		casting_changed.emit(true, cast_display_name, 0.0, cast_duration, cast_is_stationary, cast_color)
		feedback_message.emit("Casting %s (%.1fs%s)..." % [sp.display_name, cast_duration, " - Stationary" if cast_is_stationary else ""])
		emit_stats()
	return true


func summon_selected_unit() -> bool:
	return summon_unit_by_id(selected_unit_id)


func summon_manahoar() -> bool:
	return summon_unit_by_id(&"manahoar")


func summon_unit_by_id(unit_id: StringName) -> bool:
	if is_dead or is_ghost:
		if is_ghost:
			feedback_message.emit("Ghost Form — recharge Mana to Resurrect!")
		return false
	if stun_timer > 0.0 or freeze_timer > 0.0:
		feedback_message.emit("Cannot summon while stunned or frozen!")
		return false
	if is_casting():
		feedback_message.emit("Already casting %s!" % cast_display_name)
		return false
	if game_manager == null:
		return false
	if not UnitCatalog.is_unit_allowed_for_god(god_id, unit_id):
		feedback_message.emit("Creature belongs to another god!")
		return false
	var u := UnitCatalog.get_unit(unit_id)
	if u == null:
		return false
	if get_unit_cooldown_left(unit_id) > 0.0:
		feedback_message.emit("%s recharging (%.1fs)" % [u.display_name, get_unit_cooldown_left(unit_id)])
		return false
	if souls < u.soul_cost:
		feedback_message.emit("Need %d Soul(s) for %s!" % [u.soul_cost, u.display_name])
		return false
	if mana < u.mana_cost:
		feedback_message.emit("Need %d Mana for %s!" % [int(round(u.mana_cost)), u.display_name])
		return false

	mana -= u.mana_cost
	souls -= u.soul_cost
	cast_kind = CastKind.SUMMON
	cast_id = unit_id
	cast_display_name = "Summon %s" % u.display_name
	cast_elapsed = 0.0
	cast_duration = maxf(u.casting_time_s, 0.0)
	cast_is_stationary = false
	cast_target_pos = global_position
	cast_target_soul = null
	cast_mana_reserved = u.mana_cost
	cast_souls_reserved = u.soul_cost
	cast_color = GameConstants.COLOR_MANAHOAR if u.is_manahoar() else GameConstants.god_color(u.god)

	if cast_duration <= 0.0:
		_complete_cast()
	else:
		casting_changed.emit(true, cast_display_name, 0.0, cast_duration, false, cast_color)
		feedback_message.emit("Summoning %s (%.1fs)..." % [u.display_name, cast_duration])
		emit_stats()
	return true


func trigger_army_specials() -> int:
	var count: int = 0
	for node in get_tree().get_nodes_in_group("creatures"):
		var unit := node as CreatureUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
			if unit.trigger_special():
				count += 1
	if count > 0:
		feedback_message.emit("Triggered %d creature special(s)!" % count)
	else:
		feedback_message.emit("No creature specials ready.")
	return count


func harvest_nearest_soul() -> bool:
	if is_dead or is_ghost:
		if is_ghost:
			feedback_message.emit("Ghost Form — recharge Mana to Resurrect!")
		return false
	if _harvest_cd > 0.0 or game_manager == null:
		return false

	# Prioritize Blue Souls (neutral or friendly) for instant harvest
	if game_manager.has_method("get_nearest_blue_soul"):
		var blue_obj: SoulOrb = game_manager.call("get_nearest_blue_soul", team, global_position, GameConstants.HARVEST_RANGE)
		if blue_obj != null and is_instance_valid(blue_obj):
			var count: int = maxi(blue_obj.soul_count, 1)
			if blue_obj.claim(global_position, team):
				souls += count
				_harvest_cd = GameConstants.HARVEST_COOLDOWN
				_pulse_staff()
				feedback_message.emit("+%d Blue Soul(s) Harvested!" % count)
				emit_stats()
				return true

	# Otherwise, if a Red Soul is in range, cast Convert to summon a Sac Doctor
	if game_manager.has_method("get_nearest_red_soul"):
		var red_obj: SoulOrb = game_manager.call("get_nearest_red_soul", team, global_position, GameConstants.HARVEST_RANGE)
		if red_obj != null and is_instance_valid(red_obj):
			return cast_spell_by_id(&"convert")

	feedback_message.emit("No Soul in range — approach a Blue or Red soul!")
	return false


func set_army_order(order: int, at_pos: Vector3 = Vector3.INF) -> void:
	current_order = order
	var guard_pos: Vector3
	if at_pos != Vector3.INF:
		guard_pos = Vector3(
			clampf(at_pos.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5),
			0.0,
			clampf(at_pos.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
		)
	elif is_strategic_view and has_strategic_target and order == GameConstants.ArmyOrder.GUARD:
		guard_pos = Vector3(
			clampf(strategic_target_pos.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5),
			0.0,
			clampf(strategic_target_pos.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
		)
	else:
		guard_pos = Vector3(global_position.x, 0.0, global_position.z)
	if game_manager != null and game_manager.has_method("issue_army_order"):
		game_manager.call("issue_army_order", team, order, guard_pos)
	if _guard_marker != null:
		_guard_marker.visible = (order == GameConstants.ArmyOrder.GUARD)
		if order == GameConstants.ArmyOrder.GUARD:
			_guard_marker.global_position = guard_pos + Vector3(0.0, 0.09, 0.0)
	feedback_message.emit("Army: " + GameConstants.order_name(order))
	order_changed.emit(order)
	emit_stats()


func heal(amount: float) -> void:
	if is_dead or is_ghost or amount <= 0.0:
		return
	hp = minf(hp + amount, max_hp)
	emit_stats()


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
	emit_stats()
	if hp <= 0.0:
		_die()
	return actual


func apply_knockback(impulse: Vector3) -> void:
	if is_ghost or is_dead:
		return
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


func emit_stats() -> void:
	_update_mana_from_sources()
	var army_count: int = 0
	var manahoar_count: int = 0
	blue_soul_in_range = false
	red_soul_in_range = false
	if game_manager != null:
		if game_manager.has_method("get_army_count"):
			army_count = int(game_manager.call("get_army_count", team))
		if game_manager.has_method("get_manahoar_count"):
			manahoar_count = int(game_manager.call("get_manahoar_count", team))
		if game_manager.has_method("get_nearest_blue_soul"):
			blue_soul_in_range = game_manager.call("get_nearest_blue_soul", team, global_position, GameConstants.HARVEST_RANGE) != null
		if game_manager.has_method("get_nearest_red_soul"):
			red_soul_in_range = game_manager.call("get_nearest_red_soul", team, global_position, GameConstants.HARVEST_RANGE) != null
	stats_changed.emit(
		hp,
		max_hp,
		mana,
		max_mana,
		mana_regen,
		active_mana_source,
		souls,
		army_count,
		manahoar_count,
		blue_soul_in_range or red_soul_in_range,
		is_ghost
	)


func reset_wizard(spawn_pos: Vector3) -> void:
	if is_casting():
		cancel_cast(false)
	is_dead = false
	is_ghost = false
	hp = max_hp
	mana = max_mana
	souls = GameConstants.WIZARD_STARTING_SOULS
	current_order = GameConstants.ArmyOrder.FOLLOW
	shield_timer = 0.0
	shield_reduction = 0.0
	speed_buff_timer = 0.0
	stun_timer = 0.0
	entangle_timer = 0.0
	freeze_timer = 0.0
	burn_timer = 0.0
	poison_timer = 0.0
	_unit_cooldowns.clear()
	_spell_cooldowns.clear()
	visible = true
	collision_layer = GameConstants.LAYER_PLAYER
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_ENEMY
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.position.y = 0.0
	if _ghost_visual_root != null:
		_ghost_visual_root.visible = false
	if _reticle != null:
		_reticle.visible = true
	_yaw = 0.0
	_pitch = -0.46
	is_strategic_view = false
	strategic_follow_wizard = true
	strategic_height = GameConstants.STRATEGIC_DEFAULT_HEIGHT
	strategic_focus = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	has_move_waypoint = false
	has_strategic_target = false
	_knockback = Vector3.ZERO
	_harvest_cd = 0.0
	global_position = spawn_pos
	if _guard_marker != null:
		_guard_marker.visible = false
	if _waypoint_marker != null:
		_waypoint_marker.visible = false
	_snap_camera_to_active_mode()
	camera_mode_changed.emit(false)
	order_changed.emit(current_order)
	spellbook_changed.emit()
	emit_stats()


func _die() -> void:
	if is_casting():
		cancel_cast(true)
	var altar_intact: bool = false
	if game_manager != null and game_manager.has_method("get_altar"):
		var altar: Node3D = game_manager.call("get_altar", team)
		altar_intact = (altar != null and is_instance_valid(altar) and altar.get("is_destroyed") != true)

	VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), GameConstants.god_color(god_id), 0.6, 3.8, 0.45)

	if not altar_intact:
		is_dead = true
		is_ghost = false
		visible = false
		collision_layer = 0
		if _reticle != null:
			_reticle.visible = false
		feedback_message.emit("Defeated! Your Altar has fallen.")
		emit_stats()
		return

	is_dead = true
	is_ghost = true
	hp = 0.0
	mana = 0.0
	_knockback = Vector3.ZERO
	visible = true
	collision_layer = 0
	collision_mask = GameConstants.LAYER_WORLD
	if _visual_root != null:
		_visual_root.visible = false
	if _ghost_visual_root != null:
		_ghost_visual_root.visible = true
	if _reticle != null:
		_reticle.visible = false
	VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_MANA, 0.5, 4.2, 0.55)
	feedback_message.emit("Ghost Form! Run to Altar, Fountain, Manalith, or Manahoar to revive!")
	emit_stats()


func _resurrect() -> void:
	is_ghost = false
	is_dead = false
	hp = max_hp
	mana = max_mana
	visible = true
	collision_layer = GameConstants.LAYER_PLAYER
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_ENEMY
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.position.y = 0.0
	if _ghost_visual_root != null:
		_ghost_visual_root.visible = false
	if _reticle != null:
		_reticle.visible = true
	VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_PLAYER_BRIGHT, 0.6, 4.2, 0.5)
	feedback_message.emit("Resurrected!")
	emit_stats()


func set_strategic_view(enabled: bool, instant: bool = false) -> void:
	is_strategic_view = enabled
	if enabled:
		strategic_focus = Vector3(global_position.x, 0.0, global_position.z)
		strategic_follow_wizard = true
		has_strategic_target = false
		strategic_height = clampf(strategic_height, GameConstants.STRATEGIC_MIN_HEIGHT, GameConstants.STRATEGIC_MAX_HEIGHT)
		feedback_message.emit("Strategic View ON — Drag to Pan, Scroll/Pinch to Zoom, Tap to %s" % GameConstants.strategic_tap_mode_name(strategic_tap_mode))
	else:
		has_move_waypoint = false
		has_strategic_target = false
		if _waypoint_marker != null:
			_waypoint_marker.visible = false
		feedback_message.emit("Third-Person View")
	if instant:
		_snap_camera_to_active_mode()
	camera_mode_changed.emit(is_strategic_view)


func toggle_strategic_view() -> void:
	set_strategic_view(not is_strategic_view)


func set_strategic_tap_mode(mode: int) -> void:
	strategic_tap_mode = clampi(mode, GameConstants.StrategicTapMode.MOVE, GameConstants.StrategicTapMode.CAST)
	strategic_tap_mode_changed.emit(strategic_tap_mode)
	feedback_message.emit("Strategic Tap: %s" % GameConstants.strategic_tap_mode_name(strategic_tap_mode))


func cycle_strategic_tap_mode() -> void:
	set_strategic_tap_mode((strategic_tap_mode + 1) % 3)


func pan_strategic_world(delta_xz: Vector2) -> void:
	strategic_follow_wizard = false
	strategic_focus.x = clampf(strategic_focus.x + delta_xz.x, -GameConstants.ARENA_HALF_EXTENT, GameConstants.ARENA_HALF_EXTENT)
	strategic_focus.z = clampf(strategic_focus.z + delta_xz.y, -GameConstants.ARENA_HALF_EXTENT, GameConstants.ARENA_HALF_EXTENT)
	strategic_focus.y = 0.0


func pan_strategic_by_screen_delta(screen_delta: Vector2, viewport_height: float) -> void:
	var wpp: float = 2.0 * strategic_height * tan(deg_to_rad(GameConstants.STRATEGIC_CAMERA_FOV * 0.5)) / maxf(viewport_height, 1.0)
	pan_strategic_world(Vector2(-screen_delta.x * wpp, -screen_delta.y * wpp))


func zoom_strategic_camera(delta_height: float) -> void:
	strategic_height = clampf(strategic_height + delta_height, GameConstants.STRATEGIC_MIN_HEIGHT, GameConstants.STRATEGIC_MAX_HEIGHT)


func center_strategic_on_wizard() -> void:
	strategic_follow_wizard = true
	strategic_focus = Vector3(global_position.x, 0.0, global_position.z)
	strategic_height = GameConstants.STRATEGIC_DEFAULT_HEIGHT
	feedback_message.emit("Centered on Wizard")


func frame_full_arena_strategic() -> void:
	strategic_follow_wizard = false
	strategic_focus = Vector3.ZERO
	strategic_height = GameConstants.STRATEGIC_FULL_MAP_HEIGHT
	feedback_message.emit("Full Battlefield Overview")


func screen_to_arena_point(screen_pos: Vector2) -> Vector3:
	if _camera == null or not is_inside_tree():
		return Vector3.INF
	var origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var dir: Vector3 = _camera.project_ray_normal(screen_pos)
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)
	if hit == null:
		return Vector3.INF
	var p: Vector3 = hit
	p.x = clampf(p.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	p.z = clampf(p.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	p.y = 0.0
	return p


func set_strategic_cursor_from_screen(screen_pos: Vector2) -> void:
	if not is_strategic_view:
		return
	var hit: Vector3 = screen_to_arena_point(screen_pos)
	if hit != Vector3.INF:
		strategic_target_pos = hit
		has_strategic_target = true


func handle_strategic_tap(screen_pos: Vector2) -> bool:
	var hit: Vector3 = screen_to_arena_point(screen_pos)
	if hit == Vector3.INF:
		return false
	return handle_strategic_world_tap(hit)


func handle_strategic_world_tap(world_pos: Vector3) -> bool:
	var clamped := Vector3(
		clampf(world_pos.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5),
		0.0,
		clampf(world_pos.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	)
	strategic_target_pos = clamped
	has_strategic_target = true

	var ring_col: Color = GameConstants.COLOR_MANA
	if strategic_tap_mode == GameConstants.StrategicTapMode.GUARD:
		ring_col = Color(0.32, 0.92, 0.56)
	elif strategic_tap_mode == GameConstants.StrategicTapMode.CAST:
		ring_col = GameConstants.god_color(god_id)
	if get_parent() != null:
		VfxBurst.spawn_ring(get_parent(), clamped, ring_col, 0.45, 2.2, 0.32)

	match strategic_tap_mode:
		GameConstants.StrategicTapMode.MOVE:
			strategic_move_target = clamped
			has_move_waypoint = true
			return true
		GameConstants.StrategicTapMode.GUARD:
			set_army_order(GameConstants.ArmyOrder.GUARD, clamped)
			return true
		GameConstants.StrategicTapMode.CAST:
			var to_target := Vector3(clamped.x - global_position.x, 0.0, clamped.z - global_position.z)
			if to_target.length() > 0.2:
				_yaw = atan2(-to_target.x, -to_target.z)
			return cast_selected_spell()
	return false


func _compute_strategic_camera_transform() -> Transform3D:
	var pitch_rad: float = deg_to_rad(GameConstants.STRATEGIC_CAMERA_PITCH_DEG)
	var z_off: float = strategic_height / tan(absf(pitch_rad))
	var pos := Vector3(strategic_focus.x, strategic_height, strategic_focus.z + z_off)
	return Transform3D(Basis.from_euler(Vector3(pitch_rad, 0.0, 0.0)), pos)


func _snap_camera_to_active_mode() -> void:
	_camera_blend = 1.0 if is_strategic_view else 0.0
	if _camera == null or not is_inside_tree():
		return
	if is_strategic_view:
		_camera.global_transform = _compute_strategic_camera_transform()
		_camera.fov = GameConstants.STRATEGIC_CAMERA_FOV
	elif _tp_camera_anchor != null:
		_camera.global_transform = _tp_camera_anchor.global_transform
		_camera.fov = GameConstants.THIRD_PERSON_CAMERA_FOV


func _update_camera_transform(delta: float) -> void:
	if _camera == null or _tp_camera_anchor == null or not is_inside_tree():
		return
	_camera_blend = move_toward(_camera_blend, 1.0 if is_strategic_view else 0.0, delta * GameConstants.STRATEGIC_TRANSITION_SPEED)
	if strategic_follow_wizard:
		var wiz_xz := Vector3(global_position.x, 0.0, global_position.z)
		strategic_focus = strategic_focus.lerp(wiz_xz, clampf(10.0 * delta, 0.0, 1.0))
	strategic_focus.x = clampf(strategic_focus.x, -GameConstants.ARENA_HALF_EXTENT, GameConstants.ARENA_HALF_EXTENT)
	strategic_focus.z = clampf(strategic_focus.z, -GameConstants.ARENA_HALF_EXTENT, GameConstants.ARENA_HALF_EXTENT)
	strategic_focus.y = 0.0

	var t: float = smoothstep(0.0, 1.0, _camera_blend)
	var tp_xf: Transform3D = _tp_camera_anchor.global_transform
	var st_xf: Transform3D = _compute_strategic_camera_transform()
	var blended_pos: Vector3 = tp_xf.origin.lerp(st_xf.origin, t)
	var blended_quat: Quaternion = tp_xf.basis.get_rotation_quaternion().slerp(st_xf.basis.get_rotation_quaternion(), t)
	_camera.global_transform = Transform3D(Basis(blended_quat), blended_pos)
	_camera.fov = lerpf(GameConstants.THIRD_PERSON_CAMERA_FOV, GameConstants.STRATEGIC_CAMERA_FOV, t)


func _update_camera_rotation(delta: float) -> void:
	if is_strategic_view:
		if Input.is_action_pressed("camera_left"):
			zoom_strategic_camera(55.0 * delta)
		if Input.is_action_pressed("camera_right"):
			zoom_strategic_camera(-55.0 * delta)
		touch_camera_yaw_delta = 0.0
		touch_camera_pitch_delta = 0.0
		if _camera_pivot != null:
			_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
		return

	if Input.is_action_pressed("camera_left"):
		_yaw += 2.2 * delta
	if Input.is_action_pressed("camera_right"):
		_yaw -= 2.2 * delta

	if absf(touch_camera_yaw_delta) > 0.001 or absf(touch_camera_pitch_delta) > 0.001:
		_yaw -= touch_camera_yaw_delta * 0.0075
		_pitch = clampf(_pitch - touch_camera_pitch_delta * 0.0045, -0.82, -0.18)
		touch_camera_yaw_delta = 0.0
		touch_camera_pitch_delta = 0.0

	if _camera_pivot != null:
		_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func _pulse_staff() -> void:
	if _staff_orb == null:
		return
	var tween := create_tween()
	tween.tween_property(_staff_orb, "scale", Vector3.ONE * 1.9, 0.08)
	tween.tween_property(_staff_orb, "scale", Vector3.ONE, 0.16)


func _update_reticle() -> void:
	if _reticle == null:
		return
	var aim_pos := get_aim_target_position()
	_reticle.global_position = Vector3(aim_pos.x, 0.09, aim_pos.z)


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

	_robe_mat = GameConstants.make_simple_material(GameConstants.god_color(god_id), 0.28, 0.65)
	var trim_mat := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.72)
	_hat_mat = GameConstants.make_simple_material(GameConstants.god_color(god_id).darkened(0.28), 0.18, 0.6)

	var robe := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.48
	cap.height = 1.75
	robe.mesh = cap
	robe.position = Vector3(0.0, 0.9, 0.0)
	robe.material_override = _robe_mat
	_visual_root.add_child(robe)

	var head := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.48, 0.48, 0.48)
	head.mesh = hbox
	head.position = Vector3(0.0, 1.95, 0.0)
	head.material_override = trim_mat
	_visual_root.add_child(head)

	var hat_brim := MeshInstance3D.new()
	var brim := CylinderMesh.new()
	brim.top_radius = 0.56
	brim.bottom_radius = 0.62
	brim.height = 0.1
	brim.radial_segments = 12
	hat_brim.mesh = brim
	hat_brim.position = Vector3(0.0, 2.2, 0.0)
	hat_brim.material_override = _hat_mat
	_visual_root.add_child(hat_brim)

	var hat_cone := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.34
	cone.height = 0.75
	cone.radial_segments = 10
	hat_cone.mesh = cone
	hat_cone.position = Vector3(0.0, 2.6, 0.0)
	hat_cone.material_override = _hat_mat
	_visual_root.add_child(hat_cone)

	var staff := MeshInstance3D.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.06
	pole.height = 2.1
	pole.radial_segments = 8
	staff.mesh = pole
	staff.position = Vector3(0.65, 1.15, -0.3)
	staff.material_override = GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_DARK, 0.0, 0.85)
	_visual_root.add_child(staff)

	_staff_orb = MeshInstance3D.new()
	var sorb := SphereMesh.new()
	sorb.radius = 0.22
	sorb.height = 0.44
	_staff_orb.mesh = sorb
	_staff_orb.position = Vector3(0.65, 2.3, -0.3)
	var orb_mat := GameConstants.make_simple_material(GameConstants.COLOR_MANA, 2.4, 0.1)
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_staff_orb.material_override = orb_mat
	_visual_root.add_child(_staff_orb)

	_shield_shell = MeshInstance3D.new()
	var sh_sp := SphereMesh.new()
	sh_sp.radius = 1.25
	sh_sp.height = 2.5
	_shield_shell.mesh = sh_sp
	_shield_shell.position = Vector3(0.0, 1.2, 0.0)
	_shield_shell.material_override = GameConstants.make_simple_material(Color(0.55, 0.92, 1.0, 0.28), 1.4, 0.2, true)
	_shield_shell.visible = false
	_visual_root.add_child(_shield_shell)

	_cast_ring = MeshInstance3D.new()
	var c_torus := TorusMesh.new()
	c_torus.inner_radius = 1.05
	c_torus.outer_radius = 1.28
	c_torus.rings = 28
	c_torus.ring_segments = 6
	_cast_ring.mesh = c_torus
	_cast_ring.position = Vector3(0.0, 0.14, 0.0)
	_cast_ring.scale = Vector3(1.0, 0.16, 1.0)
	_cast_ring_mat = GameConstants.make_simple_material(GameConstants.COLOR_PLAYER_BRIGHT, 1.8, 0.2, true)
	_cast_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cast_ring.material_override = _cast_ring_mat
	_cast_ring.visible = false
	add_child(_cast_ring)


func _build_ghost_visuals() -> void:
	_ghost_visual_root = Node3D.new()
	_ghost_visual_root.visible = false
	add_child(_ghost_visual_root)

	var ghost_mat := GameConstants.make_simple_material(GameConstants.COLOR_GHOST, 1.8, 0.2, true)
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

	var halo := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 0.98
	torus.rings = 24
	torus.ring_segments = 6
	halo.mesh = torus
	halo.position = Vector3(0.0, 0.18, 0.0)
	halo.scale = Vector3(1.0, 0.2, 1.0)
	halo.material_override = ghost_mat
	_ghost_visual_root.add_child(halo)


func _build_camera() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.position = Vector3(0.0, 2.2, 0.0)
	_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	add_child(_camera_pivot)

	_tp_camera_anchor = Node3D.new()
	_tp_camera_anchor.name = "ThirdPersonCameraAnchor"
	_tp_camera_anchor.position = Vector3(0.0, 1.2, 10.5)
	_camera_pivot.add_child(_tp_camera_anchor)

	_camera = Camera3D.new()
	_camera.top_level = true
	_camera.current = true
	_camera.fov = GameConstants.THIRD_PERSON_CAMERA_FOV
	add_child(_camera)
	_snap_camera_to_active_mode()


func _build_reticle() -> void:
	_reticle = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.9
	torus.rings = 24
	torus.ring_segments = 6
	_reticle.mesh = torus
	_reticle.scale = Vector3(1.0, 0.16, 1.0)
	var r_mat := GameConstants.make_simple_material(Color(0.45, 0.85, 1.0, 0.75), 1.6, 0.2, true)
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_reticle.material_override = r_mat
	_reticle.top_level = true
	add_child(_reticle)

	_guard_marker = MeshInstance3D.new()
	var g_torus := TorusMesh.new()
	g_torus.inner_radius = 2.0
	g_torus.outer_radius = 2.25
	g_torus.rings = 28
	g_torus.ring_segments = 6
	_guard_marker.mesh = g_torus
	_guard_marker.scale = Vector3(1.0, 0.14, 1.0)
	var gm_mat := GameConstants.make_simple_material(Color(0.32, 0.92, 0.56, 0.7), 1.4, 0.2, true)
	gm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guard_marker.material_override = gm_mat
	_guard_marker.visible = false
	_guard_marker.top_level = true
	add_child(_guard_marker)

	_waypoint_marker = MeshInstance3D.new()
	var wp_torus := TorusMesh.new()
	wp_torus.inner_radius = 0.95
	wp_torus.outer_radius = 1.18
	wp_torus.rings = 24
	wp_torus.ring_segments = 6
	_waypoint_marker.mesh = wp_torus
	_waypoint_marker.scale = Vector3(1.0, 0.14, 1.0)
	var wp_mat := GameConstants.make_simple_material(Color(0.32, 0.94, 1.0, 0.85), 1.8, 0.2, true)
	wp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_waypoint_marker.material_override = wp_mat
	_waypoint_marker.visible = false
	_waypoint_marker.top_level = true
	add_child(_waypoint_marker)
