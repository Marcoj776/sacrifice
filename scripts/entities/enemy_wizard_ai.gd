class_name EnemyWizardAI
extends CharacterBody3D

var team: int = GameConstants.Team.ENEMY
var max_hp: float = GameConstants.WIZARD_MAX_HP * 1.1
var hp: float = GameConstants.WIZARD_MAX_HP * 1.1
var max_mana: float = GameConstants.WIZARD_MAX_MANA
var mana: float = GameConstants.WIZARD_MAX_MANA
var mana_regen: float = GameConstants.WIZARD_BASE_MANA_REGEN
var active_mana_source: String = "No Mana Source"
var souls: int = 2
var is_dead: bool = false
var is_ghost: bool = false

var game_manager: Node = null

var _bolt_cd: float = 1.0
var _summon_cd: float = 4.5
var _soul_gain_timer: float = 0.0
var _knockback: Vector3 = Vector3.ZERO
var _visual_root: Node3D
var _ghost_visual_root: Node3D
var _hp_bar_root: Node3D
var _hp_fill: MeshInstance3D
var _ghost_bob_time: float = 0.0


func _ready() -> void:
	hp = max_hp
	collision_layer = GameConstants.LAYER_ENEMY
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_PLAYER
	_build_collision()
	_build_visuals()
	_build_ghost_visuals()
	_update_hp_bar()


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
		if to_src.length() > 1.8:
			velocity = to_src.normalized() * GameConstants.WIZARD_GHOST_MOVE_SPEED
		else:
			velocity = Vector3.ZERO
		velocity.y = 0.0
		move_and_slide()
		global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
		global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
		global_position.y = 0.0
		return

	_bolt_cd = maxf(_bolt_cd - delta, 0.0)
	_summon_cd = maxf(_summon_cd - delta, 0.0)
	_knockback = _knockback.move_toward(Vector3.ZERO, 20.0 * delta)

	# Slow passive soul trickle so the enemy stays active even if player clears midfield orbs.
	_soul_gain_timer += delta
	if _soul_gain_timer >= 9.0:
		_soul_gain_timer = 0.0
		souls = mini(souls + 1, 3)

	if game_manager == null:
		return

	# Check nearby harvestable souls
	var soul_obj: Node = game_manager.call("get_nearest_soul", global_position, 9.5)
	if soul_obj != null and is_instance_valid(soul_obj) and soul_obj.has_method("claim"):
		if bool(soul_obj.call("claim", global_position)):
			souls += 1

	var owned_manaliths: int = int(game_manager.call("get_owned_manalith_count", team)) if game_manager.has_method("get_owned_manalith_count") else 0
	var manahoar_count: int = int(game_manager.call("get_manahoar_count", team)) if game_manager.has_method("get_manahoar_count") else 0
	var combat_count: int = int(game_manager.call("get_army_count", team)) - manahoar_count

	# Summon a Manahoar once the AI owns a Manalith
	if _summon_cd <= 0.0 and owned_manaliths >= 1 and manahoar_count < 1 and souls >= GameConstants.MANAHOAR_SOUL_COST and mana >= GameConstants.MANAHOAR_MANA_COST:
		souls -= GameConstants.MANAHOAR_SOUL_COST
		mana -= GameConstants.MANAHOAR_MANA_COST
		_summon_cd = 6.0
		var m_pos := global_position + Vector3(randf_range(-2.0, 2.0), 0.0, -2.5)
		game_manager.call("spawn_creature", team, m_pos, self, GameConstants.ArmyOrder.FOLLOW, GameConstants.UnitKind.MANAHOAR)
	elif _summon_cd <= 0.0 and combat_count < GameConstants.ENEMY_MAX_CREATURES and souls >= 1 and mana >= GameConstants.SUMMON_MANA_COST:
		souls -= 1
		mana -= GameConstants.SUMMON_MANA_COST
		_summon_cd = 9.0
		var spawn_pos := global_position + Vector3(randf_range(-2.8, 2.8), 0.0, 3.2)
		var order: int = GameConstants.ArmyOrder.ATTACK if combat_count >= 2 else GameConstants.ArmyOrder.GUARD
		game_manager.call("spawn_creature", team, spawn_pos, self, order, GameConstants.UnitKind.WARRIOR)

	# Movement: capture north exposed fountain, recharge if low mana, otherwise kite near north fountain
	var home_target := Vector3(0.0, 0.0, -10.0)
	if mana < 35.0 and game_manager.has_method("get_nearest_mana_source_pos"):
		home_target = game_manager.call("get_nearest_mana_source_pos", team, global_position)
	var nearest_enemy := _find_nearest_player_entity(20.0)
	var desired_pos := home_target
	if nearest_enemy != null and mana >= 20.0:
		var d: float = _horiz_dist(global_position, nearest_enemy.global_position)
		if d < 8.0:
			var away: Vector3 = (global_position - nearest_enemy.global_position).normalized()
			desired_pos = global_position + away * 5.0
		elif d <= 18.0 and _bolt_cd <= 0.0 and mana >= GameConstants.BOLT_MANA_COST:
			mana -= GameConstants.BOLT_MANA_COST
			_bolt_cd = 2.4
			var from_p := global_position + Vector3(0.0, 1.5, 0.0)
			var to_p := nearest_enemy.global_position + Vector3(0.0, 1.2, 0.0)
			game_manager.call("spawn_arcane_bolt", team, from_p, (to_p - from_p).normalized())

		var to_e: Vector3 = nearest_enemy.global_position - global_position
		to_e.y = 0.0
		if to_e.length_squared() > 0.05 and _visual_root != null:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-to_e.x, -to_e.z), 6.0 * delta)

	var to_dest: Vector3 = desired_pos - global_position
	to_dest.y = 0.0
	var move_vel := Vector3.ZERO
	if to_dest.length() > 1.2:
		move_vel = to_dest.normalized() * 5.4

	velocity = move_vel + _knockback
	velocity.y = 0.0
	move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, -4.0)
	global_position.y = 0.0

	if _hp_bar_root != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_hp_bar_root.look_at(cam.global_position, Vector3.UP)


func _update_mana_from_sources() -> void:
	if game_manager != null and game_manager.has_method("get_mana_regen_info"):
		var info: Dictionary = game_manager.call("get_mana_regen_info", team, global_position)
		mana_regen = float(info.get("rate", 0.0))
		active_mana_source = String(info.get("source", "No Mana Source"))
	else:
		mana_regen = 0.0
		active_mana_source = "No Mana Source"


func take_damage(amount: float, _damage_type: String = "melee") -> void:
	if is_dead or is_ghost or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	_update_hp_bar()
	if hp <= 0.0:
		_die()


func apply_knockback(impulse: Vector3) -> void:
	if is_dead or is_ghost:
		return
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


func _die() -> void:
	VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.3, 0.0), GameConstants.COLOR_ENEMY, 0.6, 3.8, 0.45)
	if game_manager != null and game_manager.has_method("spawn_soul"):
		game_manager.call("spawn_soul", global_position, team)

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

	# Enter Ghost Form and retreat to nearest valid mana source to resurrect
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
		if e is ManaFountain:
			if not (e as ManaFountain).is_constructed():
				continue
		elif e.get("is_dead") == true:
			continue
		var d: float = _horiz_dist(global_position, e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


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

	var robe_mat := GameConstants.make_simple_material(GameConstants.COLOR_ENEMY, 0.3, 0.65)
	var head_mat := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.72)
	var hat_mat := GameConstants.make_simple_material(Color(0.55, 0.12, 0.14), 0.2, 0.6)

	var robe := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.5
	cap.height = 1.85
	robe.mesh = cap
	robe.position = Vector3(0.0, 0.95, 0.0)
	robe.material_override = robe_mat
	_visual_root.add_child(robe)

	var head := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.5, 0.5, 0.5)
	head.mesh = hbox
	head.position = Vector3(0.0, 2.02, 0.0)
	head.material_override = head_mat
	_visual_root.add_child(head)

	var hat_cone := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 0.42
	cone.height = 0.9
	cone.radial_segments = 8
	hat_cone.mesh = cone
	hat_cone.position = Vector3(0.0, 2.65, 0.0)
	hat_cone.material_override = hat_mat
	_visual_root.add_child(hat_cone)

	# Staff
	var staff := MeshInstance3D.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.06
	pole.height = 2.2
	pole.radial_segments = 8
	staff.mesh = pole
	staff.position = Vector3(-0.65, 1.2, -0.25)
	staff.material_override = GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_DARK, 0.0, 0.85)
	_visual_root.add_child(staff)

	var sorb := MeshInstance3D.new()
	var s_mesh := SphereMesh.new()
	s_mesh.radius = 0.24
	s_mesh.height = 0.48
	sorb.mesh = s_mesh
	sorb.position = Vector3(-0.65, 2.38, -0.25)
	var orb_mat := GameConstants.make_simple_material(GameConstants.COLOR_ENEMY_BRIGHT, 2.4, 0.1)
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sorb.material_override = orb_mat
	_visual_root.add_child(sorb)

	# Overhead HP bar
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 3.45, 0.0)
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
