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
var cast_target_soul: SoulOrb = null
var cast_mana_reserved: float = 0.0
var cast_souls_reserved: int = 0
var cast_color: Color = GameConstants.COLOR_ENEMY_BRIGHT

var _spell_cd: float = 1.5
var _summon_cd: float = 8.0
var _convert_cd: float = 0.0
var _soul_gain_timer: float = 0.0
var _match_time: float = 0.0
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
	_match_time += delta
	_spell_cd = maxf(_spell_cd - delta, 0.0)
	_summon_cd = maxf(_summon_cd - delta, 0.0)
	_convert_cd = maxf(_convert_cd - delta, 0.0)
	_knockback = _knockback.move_toward(Vector3.ZERO, 20.0 * delta)

	_soul_gain_timer += delta
	if _soul_gain_timer >= GameConstants.ENEMY_PASSIVE_SOUL_INTERVAL:
		_soul_gain_timer = 0.0
		if souls < GameConstants.ENEMY_PASSIVE_SOUL_CAP:
			souls += 1

	if game_manager == null:
		return

	_tick_casting(delta)

	# Auto-harvest ONLY Blue Souls (neutral or friendly) for Team.ENEMY
	if game_manager.has_method("get_nearest_blue_soul"):
		var blue_obj: SoulOrb = game_manager.call("get_nearest_blue_soul", team, global_position, 10.5)
		if blue_obj != null and is_instance_valid(blue_obj):
			var count: int = maxi(blue_obj.soul_count, 1)
			if blue_obj.claim(global_position, team):
				souls += count

	var owned_manaliths: int = int(game_manager.call("get_owned_manalith_count", team))
	var manahoar_count: int = int(game_manager.call("get_manahoar_count", team))
	var combat_count: int = int(game_manager.call("get_army_count", team)) - manahoar_count

	if not is_casting() and stun_timer <= 0.0 and freeze_timer <= 0.0:
		# Convert nearby Red Soul (fallen player creature) if affordable
		if _convert_cd <= 0.0 and game_manager.has_method("get_nearest_red_soul"):
			var own_altar: Altar = game_manager.call("get_altar", team) if game_manager.has_method("get_altar") else null
			var conv_sp := SpellCatalog.get_spell(&"convert")
			if own_altar != null and is_instance_valid(own_altar) and not own_altar.is_destroyed and conv_sp != null and mana >= conv_sp.mana_cost:
				var red_obj: SoulOrb = game_manager.call("get_nearest_red_soul", team, global_position, GameConstants.HARVEST_RANGE)
				if red_obj != null and is_instance_valid(red_obj):
					_begin_spell_cast(conv_sp, red_obj.global_position, red_obj)

	if not is_casting() and stun_timer <= 0.0 and freeze_timer <= 0.0:
		# Summon a Manahoar once the AI owns a Manalith, else summon a god-aligned creature
		if _summon_cd <= 0.0 and owned_manaliths >= 1 and manahoar_count < 1 and souls >= 1 and mana >= 1.0:
			var mnh := UnitCatalog.get_unit(&"manahoar")
			if mnh != null:
				_begin_summon_cast(mnh)
		elif _summon_cd <= 0.0 and combat_count < GameConstants.ENEMY_MAX_CREATURES:
			var chosen := _choose_creature_to_summon()
			if chosen != null:
				_begin_summon_cast(chosen)

	if not is_casting() and stun_timer <= 0.0 and freeze_timer <= 0.0:
		# Shield self when wounded
		if _spell_cd <= 0.0 and hp < max_hp * 0.72 and shield_timer <= 0.0:
			var shield_sp := SpellCatalog.get_shield_spell(god_id)
			if shield_sp != null and mana >= shield_sp.mana_cost:
				_begin_spell_cast(shield_sp, global_position, null)

	var home_target := Vector3(0.0, 0.0, -48.0)
	if mana < 350.0 and game_manager.has_method("get_nearest_mana_source_pos"):
		home_target = game_manager.call("get_nearest_mana_source_pos", team, global_position)
	elif _match_time >= GameConstants.ENEMY_OPENING_HOLD_TIME and owned_manaliths == 0 and mana >= 450.0:
		var contest_pos: Vector3 = _find_nearest_unowned_fountain_pos()
		if contest_pos != Vector3.INF:
			home_target = contest_pos
	var nearest_enemy := _find_nearest_player_entity(24.0)
	var desired_pos := home_target
	if nearest_enemy != null and mana >= 200.0:
		var d: float = _horiz_dist(global_position, nearest_enemy.global_position)
		if d < 8.5:
			var away: Vector3 = (global_position - nearest_enemy.global_position).normalized()
			desired_pos = global_position + away * 5.0
		elif d <= 20.0 and _spell_cd <= 0.0 and not is_casting() and stun_timer <= 0.0 and freeze_timer <= 0.0:
			var atk_sp := SpellCatalog.get_basic_attack_spell(god_id)
			if atk_sp != null and mana >= atk_sp.mana_cost:
				_begin_spell_cast(atk_sp, nearest_enemy.global_position, null)

		var to_e: Vector3 = nearest_enemy.global_position - global_position
		to_e.y = 0.0
		if to_e.length_squared() > 0.05 and _visual_root != null:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-to_e.x, -to_e.z), 6.0 * delta)

	var immobile: bool = stun_timer > 0.0 or entangle_timer > 0.0 or freeze_timer > 0.0 or (is_casting() and cast_is_stationary)
	var to_dest: Vector3 = desired_pos - global_position
	to_dest.y = 0.0
	var move_vel := Vector3.ZERO
	if not immobile and to_dest.length() > 1.2:
		var spd: float = 6.2 * (speed_buff_mult if speed_buff_timer > 0.0 else 1.0)
		move_vel = to_dest.normalized() * spd

	velocity = move_vel + _knockback
	velocity.y = 0.0
	move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, 12.0)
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
	cast_target_soul = null
	cast_mana_reserved = 0.0
	cast_souls_reserved = 0


func _begin_spell_cast(sp: SpellData, target_pos: Vector3, locked_soul: SoulOrb) -> void:
	mana -= sp.mana_cost
	cast_kind = CastKind.SPELL
	cast_id = sp.spell_id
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
	var csoul: SoulOrb = cast_target_soul
	var m_res: float = cast_mana_reserved
	var s_res: int = cast_souls_reserved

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
			if cid == &"convert":
				_convert_cd = maxf(sp.cooldown_s, 6.0)
			elif sp.spell_type == "Shield":
				_spell_cd = 4.5
			else:
				_spell_cd = 3.2
		else:
			mana = minf(mana + m_res, max_mana)
			souls += s_res
	elif kind == CastKind.SUMMON:
		var u := UnitCatalog.get_unit(cid)
		cast_target_soul = null
		if u != null and game_manager != null:
			if u.is_manahoar():
				_summon_cd = 6.0
				var m_pos := global_position + Vector3(randf_range(-2.0, 2.0), 0.0, -2.5)
				game_manager.call("spawn_creature", team, m_pos, self, GameConstants.ArmyOrder.FOLLOW, &"manahoar")
			else:
				var manahoar_count: int = int(game_manager.call("get_manahoar_count", team))
				var combat_count: int = int(game_manager.call("get_army_count", team)) - manahoar_count
				_summon_cd = 8.5
				var spawn_pos := global_position + Vector3(randf_range(-2.8, 2.8), 0.0, 3.2)
				var order: int = GameConstants.ArmyOrder.ATTACK if (combat_count >= 3 and _match_time >= GameConstants.ENEMY_OPENING_HOLD_TIME) else GameConstants.ArmyOrder.GUARD
				game_manager.call("spawn_creature", team, spawn_pos, self, order, cid)
		else:
			mana = minf(mana + m_res, max_mana)
			souls += s_res


func _choose_creature_to_summon() -> UnitData:
	var roster: Array[UnitData] = UnitCatalog.get_units_for_god(god_id, false)
	var affordable: Array[UnitData] = []
	for u in roster:
		if u.is_pacifist():
			continue
		if souls >= u.soul_cost and mana >= u.mana_cost:
			affordable.append(u)
	if affordable.is_empty():
		return null
	# Prefer higher-tier units as resources allow
	if affordable.size() >= 2 and randf() < 0.65:
		return affordable[affordable.size() - 1]
	return affordable[randi() % affordable.size()]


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
	VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_ENEMY_BRIGHT, 0.5, 4.0, 0.5)


func _resurrect() -> void:
	hp = max_hp
	mana = max_mana
	is_dead = false
	is_ghost = false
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


func _find_nearest_player_entity(max_range: float) -> Node3D:
	var enemies: Array = game_manager.call("get_enemies_of", team)
	var best: Node3D = null
	var best_d: float = max_range
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar:
			continue
		if e is ManaFountain and not (e as ManaFountain).is_constructed():
			continue
		elif e.get("is_dead") == true:
			continue
		var d: float = _horiz_dist(global_position, e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _find_nearest_unowned_fountain_pos() -> Vector3:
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
		if f.owner_team == team:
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
