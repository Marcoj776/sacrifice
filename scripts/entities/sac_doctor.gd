class_name SacDoctor
extends CharacterBody3D

enum State {
	OPERATING = 0,
	CARRYING = 1,
	WAITING_FOR_ALTAR = 2,
	RITUAL = 3,
	ASSISTANT = 4,
}

var team: int = GameConstants.Team.PLAYER
var state: int = State.OPERATING
var owner_wizard: Node3D = null
var target_altar: Altar = null
var game_manager: Node = null
var primary_doctor: SacDoctor = null

# Conversion payload
var bound_soul: SoulOrb = null
var soul_count: int = 1
var source_unit_id: StringName = &""
var source_max_hp: float = 550.0
var original_team: int = GameConstants.Team.ENEMY
var original_owner_wizard: Node3D = null
var conversion_origin: Vector3 = Vector3.ZERO

# Stats from UnitCatalog (&"sac_doctor")
var unit_data: UnitData = null
var max_hp: float = GameConstants.SAC_DOCTOR_HP
var hp: float = GameConstants.SAC_DOCTOR_HP
var move_speed: float = GameConstants.SAC_DOCTOR_SPEED
var is_dead: bool = false

# Timers (Wiki formulas)
var op_elapsed: float = 0.0
var op_duration: float = 10.0
var ritual_elapsed: float = 0.0
var ritual_duration: float = 14.0
var _lightning_timer: float = 0.5
var _beam_timer: float = 0.0
var _time_since_combat: float = 0.0

# Status effects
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
var _knockback: Vector3 = Vector3.ZERO

var _assistants: Array[SacDoctor] = []
var _ritual_ended: bool = false
var _bob_time: float = 0.0

# Visual nodes
var _visual_root: Node3D
var _syringe_pivot: Node3D
var _cage_root: Node3D
var _hp_bar_root: Node3D
var _hp_fill: MeshInstance3D
var _prog_bar_root: Node3D
var _prog_fill: MeshInstance3D
var _prog_fill_mat: StandardMaterial3D
var _status_label: Label3D


func _ready() -> void:
	unit_data = UnitCatalog.get_unit(&"sac_doctor")
	if unit_data != null:
		max_hp = unit_data.max_hp
		move_speed = unit_data.effective_move_speed()
	else:
		max_hp = GameConstants.SAC_DOCTOR_HP
		move_speed = GameConstants.SAC_DOCTOR_SPEED
	hp = max_hp

	op_duration = float(maxi(soul_count, 1) + 1) * GameConstants.CONVERT_OP_TIME_PER_SOUL_PLUS_ONE
	ritual_duration = clampf(source_max_hp / GameConstants.CONVERT_RITUAL_HP_DIVISOR, GameConstants.CONVERT_RITUAL_MIN_TIME, GameConstants.CONVERT_RITUAL_MAX_TIME)

	collision_layer = GameConstants.team_layer(team)
	collision_mask = GameConstants.LAYER_WORLD
	add_to_group("sac_doctors")
	_build_collision()
	_build_visuals()
	_update_hp_bar()
	_update_progress_ui()


func _physics_process(delta: float) -> void:
	if is_dead or _ritual_ended:
		return

	_time_since_combat += delta
	_knockback = _knockback.move_toward(Vector3.ZERO, 22.0 * delta)
	_tick_statuses(delta)
	if is_dead or _ritual_ended:
		return

	# Standing regen (16.67 HP/s per wiki when unpoisoned & out of combat)
	if poison_timer <= 0.0 and unit_data != null and unit_data.health_regen_per_sec > 0.0 and hp < max_hp and _time_since_combat >= 2.0:
		heal(unit_data.health_regen_per_sec * delta)

	_bob_time += delta
	var immobile: bool = stun_timer > 0.0 or entangle_timer > 0.0 or freeze_timer > 0.0

	match state:
		State.OPERATING:
			_process_operating(delta)
		State.CARRYING:
			_process_carrying(delta, immobile)
		State.WAITING_FOR_ALTAR:
			_process_waiting_for_altar(delta)
		State.RITUAL:
			_process_ritual(delta)
		State.ASSISTANT:
			_process_assistant(delta)

	if state == State.CARRYING:
		move_and_slide()
	elif _knockback.length_squared() > 0.01:
		velocity = _knockback
		velocity.y = 0.0
		move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	global_position.y = 0.0

	_update_billboards()
	_update_progress_ui()


func _process_operating(delta: float) -> void:
	# Speed Up does not accelerate the operation per Sacrifice Wiki
	op_elapsed += delta
	velocity = _knockback
	if _syringe_pivot != null:
		_syringe_pivot.position.y = 1.05 + sin(_bob_time * 7.5) * 0.25
		_syringe_pivot.rotation.x = 0.45 + sin(_bob_time * 7.5) * 0.18
	if _cage_root != null:
		_cage_root.visible = false

	_beam_timer -= delta
	if _beam_timer <= 0.0 and get_parent() != null:
		_beam_timer = 0.55
		VfxBurst.spawn_beam(
			get_parent(),
			global_position + Vector3(0.0, 1.4, 0.0),
			conversion_origin + Vector3(0.0, 0.25, 0.0),
			GameConstants.COLOR_RED_SOUL,
			0.12,
			0.35
		)

	if op_elapsed >= op_duration:
		_finish_operating()


func _finish_operating() -> void:
	if bound_soul != null and is_instance_valid(bound_soul):
		bound_soul.consume_for_conversion()
		bound_soul = null
	state = State.CARRYING
	if _cage_root != null:
		_cage_root.visible = true
	if _syringe_pivot != null:
		_syringe_pivot.rotation.x = 0.0
	if get_parent() != null:
		VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.team_color(team), 0.5, 2.8, 0.4)
	if game_manager != null and game_manager.has_signal("status_message") and team == GameConstants.Team.PLAYER:
		game_manager.emit_signal("status_message", "Sac Doctor hauling %d Soul(s) to your Altar!" % soul_count)


func _process_carrying(delta: float, immobile: bool) -> void:
	if target_altar == null or not is_instance_valid(target_altar) or target_altar.is_destroyed:
		_free_captive_creature(global_position)
		_cleanup_self()
		return

	if _cage_root != null:
		_cage_root.visible = true
		_cage_root.position = Vector3(0.0, 2.85 + sin(_bob_time * 3.5) * 0.16, 0.0)
		_cage_root.rotation.y += delta * 1.4

	var to_altar: Vector3 = target_altar.global_position - global_position
	to_altar.y = 0.0
	var dist: float = to_altar.length()
	var spd: float = move_speed * (speed_buff_mult if speed_buff_timer > 0.0 else 1.0)

	if not immobile and dist > GameConstants.CONVERT_ALTAR_STOP_RADIUS:
		var dir: Vector3 = to_altar / maxf(dist, 0.001)
		velocity = dir * spd + _knockback
		if _visual_root != null:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-dir.x, -dir.z), 10.0 * delta)
			_visual_root.position.y = absf(sin(_bob_time * 9.0)) * 0.14
	else:
		velocity = _knockback
		if dist <= GameConstants.CONVERT_ALTAR_STOP_RADIUS + 0.35:
			if target_altar.active_ritual_doctor == null or not is_instance_valid(target_altar.active_ritual_doctor):
				_begin_ritual()
			else:
				state = State.WAITING_FOR_ALTAR


func _process_waiting_for_altar(delta: float) -> void:
	if target_altar == null or not is_instance_valid(target_altar) or target_altar.is_destroyed:
		_free_captive_creature(global_position)
		_cleanup_self()
		return

	velocity = _knockback
	if _cage_root != null:
		_cage_root.visible = true
		_cage_root.position = Vector3(0.0, 2.85 + sin(_bob_time * 3.5) * 0.16, 0.0)
		_cage_root.rotation.y += delta * 1.4

	if target_altar.active_ritual_doctor == null or not is_instance_valid(target_altar.active_ritual_doctor):
		_begin_ritual()


func _begin_ritual() -> void:
	state = State.RITUAL
	ritual_elapsed = 0.0
	_lightning_timer = 0.5
	target_altar.active_ritual_doctor = self

	var altar_pos: Vector3 = target_altar.global_position
	var primary_dir: Vector3 = (global_position - altar_pos)
	primary_dir.y = 0.0
	if primary_dir.length_squared() < 0.05:
		primary_dir = Vector3(0.0, 0.0, -1.0 if team == GameConstants.Team.PLAYER else 1.0)
	primary_dir = primary_dir.normalized()

	var base_angle: float = atan2(primary_dir.z, primary_dir.x)
	global_position = altar_pos + Vector3(cos(base_angle) * 3.6, 0.0, sin(base_angle) * 3.6)
	if _visual_root != null:
		_visual_root.rotation.y = atan2(primary_dir.x, primary_dir.z)

	# Move hovering cage above Altar during purification ritual
	if _cage_root != null:
		_cage_root.visible = true
		_cage_root.global_position = altar_pos + Vector3(0.0, 3.0, 0.0)

	# Summon 3 assistant Sac Doctors at 90-degree intervals around the Altar (4 total)
	_assistants.clear()
	if game_manager != null and game_manager.has_method("spawn_sac_doctor_assistant"):
		for i in range(1, 4):
			var ang: float = base_angle + float(i) * (PI * 0.5)
			var a_pos: Vector3 = altar_pos + Vector3(cos(ang) * 3.6, 0.0, sin(ang) * 3.6)
			var assistant: SacDoctor = game_manager.call("spawn_sac_doctor_assistant", team, owner_wizard, self, a_pos)
			if assistant != null:
				_assistants.append(assistant)

	if game_manager != null and game_manager.has_signal("status_message") and team == GameConstants.Team.PLAYER:
		game_manager.emit_signal("status_message", "Purification Ritual started (%.0fs) — defend all 4 Sac Doctors!" % ritual_duration)


func _process_ritual(delta: float) -> void:
	if target_altar == null or not is_instance_valid(target_altar) or target_altar.is_destroyed:
		disrupt_ritual()
		return

	# Speed Up does not accelerate the 4-doctor ritual per Sacrifice Wiki
	ritual_elapsed += delta
	velocity = Vector3.ZERO

	var altar_pos: Vector3 = target_altar.global_position
	if _cage_root != null:
		_cage_root.visible = true
		_cage_root.global_position = altar_pos + Vector3(0.0, 3.0 + sin(_bob_time * 4.0) * 0.18, 0.0)
		_cage_root.rotation.y += delta * 3.2

	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = GameConstants.CONVERT_RITUAL_LIGHTNING_INTERVAL
		_spawn_ritual_lightning(altar_pos)

	if ritual_elapsed >= ritual_duration:
		_complete_ritual()


func _process_assistant(delta: float) -> void:
	velocity = Vector3.ZERO
	if primary_doctor == null or not is_instance_valid(primary_doctor) or primary_doctor.is_dead:
		return
	if target_altar != null and is_instance_valid(target_altar):
		var to_altar: Vector3 = target_altar.global_position - global_position
		to_altar.y = 0.0
		if to_altar.length_squared() > 0.05 and _visual_root != null:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-to_altar.x, -to_altar.z), 8.0 * delta)
	if _syringe_pivot != null:
		_syringe_pivot.position.y = 1.05 + sin(_bob_time * 5.0) * 0.14


func _spawn_ritual_lightning(altar_pos: Vector3) -> void:
	if get_parent() == null:
		return
	var col: Color = GameConstants.COLOR_BLUE_SOUL if team == GameConstants.Team.PLAYER else GameConstants.COLOR_RED_SOUL
	VfxBurst.spawn_beam(
		get_parent(),
		altar_pos + Vector3(0.0, 14.0, 0.0),
		altar_pos + Vector3(0.0, 2.2, 0.0),
		col,
		0.32,
		0.45
	)
	VfxBurst.spawn_ring(get_parent(), altar_pos, col, 0.8, 4.8, 0.45)


func _complete_ritual() -> void:
	if _ritual_ended:
		return
	_ritual_ended = true

	var altar_pos: Vector3 = target_altar.global_position if (target_altar != null and is_instance_valid(target_altar)) else global_position
	_spawn_ritual_lightning(altar_pos)
	if get_parent() != null:
		VfxBurst.spawn_sphere(get_parent(), altar_pos + Vector3(0.0, 3.0, 0.0), GameConstants.COLOR_BLUE_SOUL, 0.7, 4.2, 0.5)

	if owner_wizard != null and is_instance_valid(owner_wizard) and owner_wizard.get("souls") != null:
		owner_wizard.set("souls", int(owner_wizard.get("souls")) + maxi(soul_count, 1))
		if owner_wizard.has_method("emit_stats"):
			owner_wizard.call("emit_stats")

	if target_altar != null and is_instance_valid(target_altar) and target_altar.active_ritual_doctor == self:
		target_altar.active_ritual_doctor = null

	if game_manager != null and game_manager.has_signal("status_message") and team == GameConstants.Team.PLAYER:
		game_manager.emit_signal("status_message", "Conversion complete! +%d Soul(s) purified!" % maxi(soul_count, 1))

	_free_assistants()
	_cleanup_self()


func disrupt_ritual() -> void:
	if state == State.ASSISTANT:
		if primary_doctor != null and is_instance_valid(primary_doctor):
			primary_doctor.disrupt_ritual()
		return
	if _ritual_ended:
		return
	_ritual_ended = true

	var free_pos: Vector3 = target_altar.global_position + Vector3(0.0, 0.0, 4.2 if original_team == GameConstants.Team.PLAYER else -4.2) if (target_altar != null and is_instance_valid(target_altar)) else global_position
	if target_altar != null and is_instance_valid(target_altar) and target_altar.active_ritual_doctor == self:
		target_altar.active_ritual_doctor = null

	_free_captive_creature(free_pos)
	if game_manager != null and game_manager.has_signal("status_message"):
		game_manager.emit_signal("status_message", "Conversion disrupted! The captive creature broke free!")

	_free_assistants()
	_cleanup_self()


func _free_captive_creature(at_pos: Vector3) -> void:
	if source_unit_id != &"" and game_manager != null and game_manager.has_method("spawn_freed_creature"):
		game_manager.call("spawn_freed_creature", original_team, at_pos, original_owner_wizard, source_unit_id, GameConstants.CONVERT_FREED_HP_RATIO)
	if get_parent() != null:
		VfxBurst.spawn_sphere(get_parent(), at_pos + Vector3(0.0, 1.5, 0.0), GameConstants.team_color(original_team), 0.5, 3.4, 0.45)


func _free_assistants() -> void:
	for a in _assistants:
		if a != null and is_instance_valid(a):
			a._ritual_ended = true
			a.remove_from_group("sac_doctors")
			a.queue_free()
	_assistants.clear()


func _cleanup_self() -> void:
	is_dead = true
	if is_in_group("sac_doctors"):
		remove_from_group("sac_doctors")
	queue_free()


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	if is_in_group("sac_doctors"):
		remove_from_group("sac_doctors")

	if get_parent() != null:
		VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), GameConstants.team_color(team), 0.35, 2.0, 0.35)

	if state == State.ASSISTANT:
		if primary_doctor != null and is_instance_valid(primary_doctor) and not primary_doctor._ritual_ended:
			primary_doctor.disrupt_ritual()
		queue_free()
		return

	if _ritual_ended:
		queue_free()
		return

	match state:
		State.OPERATING:
			_ritual_ended = true
			if bound_soul != null and is_instance_valid(bound_soul):
				bound_soul.restore_from_failed_conversion(conversion_origin)
				bound_soul = null
			if game_manager != null and game_manager.has_signal("status_message"):
				game_manager.emit_signal("status_message", "Sac Doctor slain during operation — Red Soul reappeared!")
		State.CARRYING, State.WAITING_FOR_ALTAR:
			_ritual_ended = true
			_free_captive_creature(global_position)
			if game_manager != null and game_manager.has_signal("status_message"):
				game_manager.emit_signal("status_message", "Sac Doctor slain — captive creature broke free at 50% HP!")
		State.RITUAL:
			disrupt_ritual()
			return

	queue_free()


func take_damage(amount: float, _damage_type: String = "melee", _is_lightning: bool = false) -> float:
	if is_dead or _ritual_ended or amount <= 0.0:
		return 0.0
	var actual: float = minf(hp, amount)
	hp = maxf(hp - amount, 0.0)
	_time_since_combat = 0.0
	_update_hp_bar()
	if hp <= 0.0:
		_die()
	return actual


func heal(amount: float) -> void:
	if is_dead or _ritual_ended or amount <= 0.0 or poison_timer > 0.0:
		return
	hp = minf(hp + amount, max_hp)
	_update_hp_bar()


func apply_speed_buff(mult: float, dur: float) -> void:
	speed_buff_mult = maxf(speed_buff_mult, mult)
	speed_buff_timer = maxf(speed_buff_timer, dur)


func apply_stun(dur: float) -> void:
	stun_timer = maxf(stun_timer, dur)


func apply_entangle(dur: float) -> void:
	entangle_timer = maxf(entangle_timer, dur)


func apply_freeze(dur: float, thaw_dmg: float = 150.0) -> void:
	freeze_timer = maxf(freeze_timer, dur)
	pending_thaw_damage = maxf(pending_thaw_damage, thaw_dmg)


func apply_burn(dps: float, dur: float) -> void:
	burn_dps = maxf(burn_dps, dps)
	burn_timer = maxf(burn_timer, dur)


func apply_poison(dps: float, dur: float) -> void:
	poison_dps = maxf(poison_dps, dps)
	poison_timer = maxf(poison_timer, dur)


func apply_knockback(impulse: Vector3) -> void:
	if is_dead or _ritual_ended or state == State.RITUAL or state == State.ASSISTANT:
		return
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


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


func _build_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.45
		cap.height = 1.65
		col.shape = cap
		col.position = Vector3(0.0, 0.85, 0.0)
		add_child(col)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var team_col: Color = GameConstants.team_color(team)
	var coat_mat := GameConstants.make_simple_material(Color(0.86, 0.88, 0.90), 0.0, 0.78)
	var hood_mat := GameConstants.make_simple_material(team_col, 0.35, 0.55)
	var mask_mat := GameConstants.make_simple_material(Color(0.18, 0.22, 0.26), 0.1, 0.45)

	# Hunchbacked torso
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.40
	cap.height = 1.25
	body.mesh = cap
	body.position = Vector3(0.0, 0.72, 0.05)
	body.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	body.material_override = coat_mat
	_visual_root.add_child(body)

	# Team-colored hood/collar
	var hood := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.18
	cone.bottom_radius = 0.42
	cone.height = 0.55
	cone.radial_segments = 8
	hood.mesh = cone
	hood.position = Vector3(0.0, 1.42, -0.05)
	hood.material_override = hood_mat
	_visual_root.add_child(hood)

	# Glowing mask eyes
	var mask := MeshInstance3D.new()
	var m_box := BoxMesh.new()
	m_box.size = Vector3(0.32, 0.22, 0.24)
	mask.mesh = m_box
	mask.position = Vector3(0.0, 1.38, -0.26)
	mask.material_override = mask_mat
	_visual_root.add_child(mask)

	# Giant hypodermic syringe prop
	_syringe_pivot = Node3D.new()
	_syringe_pivot.position = Vector3(0.46, 1.05, -0.35)
	_visual_root.add_child(_syringe_pivot)

	var barrel := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.12
	b_cyl.bottom_radius = 0.12
	b_cyl.height = 0.85
	barrel.mesh = b_cyl
	barrel.rotation_degrees = Vector3(70.0, 0.0, 0.0)
	barrel.material_override = GameConstants.make_simple_material(Color(0.85, 0.96, 1.0, 0.72), 0.6, 0.2, true)
	_syringe_pivot.add_child(barrel)

	var needle := MeshInstance3D.new()
	var n_cyl := CylinderMesh.new()
	n_cyl.top_radius = 0.015
	n_cyl.bottom_radius = 0.04
	n_cyl.height = 0.55
	needle.mesh = n_cyl
	needle.position = Vector3(0.0, -0.24, -0.58)
	needle.rotation_degrees = Vector3(70.0, 0.0, 0.0)
	needle.material_override = GameConstants.make_simple_material(GameConstants.COLOR_RED_SOUL, 1.2, 0.2)
	_syringe_pivot.add_child(needle)

	# Hovering energy cage carrying captive enemy silhouette
	_cage_root = Node3D.new()
	_cage_root.position = Vector3(0.0, 2.85, 0.0)
	_cage_root.visible = false
	add_child(_cage_root)

	var cage_shell := MeshInstance3D.new()
	var c_sphere := SphereMesh.new()
	c_sphere.radius = 0.88
	c_sphere.height = 1.76
	c_sphere.radial_segments = 12
	c_sphere.rings = 8
	cage_shell.mesh = c_sphere
	var cage_mat := GameConstants.make_simple_material(Color(team_col.r, team_col.g, team_col.b, 0.30), 1.4, 0.2, true)
	cage_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cage_shell.material_override = cage_mat
	_cage_root.add_child(cage_shell)

	var captive := MeshInstance3D.new()
	var cap_box := BoxMesh.new()
	cap_box.size = Vector3(0.58, 0.86, 0.58)
	captive.mesh = cap_box
	captive.material_override = GameConstants.make_simple_material(GameConstants.COLOR_RED_SOUL, 1.2, 0.4)
	_cage_root.add_child(captive)

	# Overhead HP bar
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 2.35, 0.0)
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_q := QuadMesh.new()
	bg_q.size = Vector2(1.4, 0.16)
	bg.mesh = bg_q
	var bg_mat := GameConstants.make_simple_material(Color(0.06, 0.07, 0.09, 0.88), 0.0, 1.0, true)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill = MeshInstance3D.new()
	var fill_q := QuadMesh.new()
	fill_q.size = Vector2(1.32, 0.10)
	_hp_fill.mesh = fill_q
	_hp_fill.position = Vector3(0.0, 0.0, 0.01)
	var f_mat := GameConstants.make_simple_material(team_col, 1.0, 0.4)
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill.material_override = f_mat
	_hp_bar_root.add_child(_hp_fill)

	# Overhead progress bar (for OPERATING / RITUAL)
	_prog_bar_root = Node3D.new()
	_prog_bar_root.position = Vector3(0.0, 2.60, 0.0)
	_prog_bar_root.visible = false
	add_child(_prog_bar_root)

	var pbg := MeshInstance3D.new()
	var pbg_q := QuadMesh.new()
	pbg_q.size = Vector2(1.5, 0.14)
	pbg.mesh = pbg_q
	pbg.material_override = bg_mat
	_prog_bar_root.add_child(pbg)

	_prog_fill = MeshInstance3D.new()
	var pfill_q := QuadMesh.new()
	pfill_q.size = Vector2(1.42, 0.09)
	_prog_fill.mesh = pfill_q
	_prog_fill.position = Vector3(0.0, 0.0, 0.01)
	_prog_fill_mat = GameConstants.make_simple_material(GameConstants.COLOR_BLUE_SOUL, 1.3, 0.4)
	_prog_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_prog_fill.material_override = _prog_fill_mat
	_prog_bar_root.add_child(_prog_fill)

	_status_label = Label3D.new()
	_status_label.text = "SAC DR"
	_status_label.font_size = 24
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.modulate = Color(0.95, 0.97, 1.0)
	_status_label.outline_modulate = Color(0.05, 0.06, 0.08, 0.92)
	_status_label.outline_size = 6
	_status_label.position = Vector3(0.0, 2.95, 0.0)
	add_child(_status_label)


func _update_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -0.66 * (1.0 - ratio)


func _update_progress_ui() -> void:
	if _prog_bar_root == null or _prog_fill == null or _status_label == null:
		return
	match state:
		State.OPERATING:
			_prog_bar_root.visible = true
			var r_op: float = clampf(op_elapsed / maxf(op_duration, 0.1), 0.0, 1.0)
			_prog_fill.scale.x = maxf(r_op, 0.001)
			_prog_fill.position.x = -0.71 * (1.0 - r_op)
			_prog_fill_mat.albedo_color = GameConstants.COLOR_RED_SOUL
			_prog_fill_mat.emission = GameConstants.COLOR_RED_SOUL
			_status_label.text = "EXTRACT %.0fs" % maxf(op_duration - op_elapsed, 0.0)
		State.CARRYING:
			_prog_bar_root.visible = false
			_status_label.text = "HAULING x%d" % maxi(soul_count, 1)
		State.WAITING_FOR_ALTAR:
			_prog_bar_root.visible = false
			_status_label.text = "QUEUED x%d" % maxi(soul_count, 1)
		State.RITUAL:
			_prog_bar_root.visible = true
			var r_rit: float = clampf(ritual_elapsed / maxf(ritual_duration, 0.1), 0.0, 1.0)
			_prog_fill.scale.x = maxf(r_rit, 0.001)
			_prog_fill.position.x = -0.71 * (1.0 - r_rit)
			_prog_fill_mat.albedo_color = GameConstants.COLOR_BLUE_SOUL
			_prog_fill_mat.emission = GameConstants.COLOR_BLUE_SOUL
			_status_label.text = "RITUAL %.0fs" % maxf(ritual_duration - ritual_elapsed, 0.0)
		State.ASSISTANT:
			_prog_bar_root.visible = false
			_status_label.text = "RITUAL"


func _update_billboards() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _hp_bar_root != null:
		_hp_bar_root.look_at(cam.global_position, Vector3.UP)
	if _prog_bar_root != null and _prog_bar_root.visible:
		_prog_bar_root.look_at(cam.global_position, Vector3.UP)
