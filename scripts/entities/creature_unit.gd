class_name CreatureUnit
extends CharacterBody3D

signal died(unit: CreatureUnit)

@export var team: int = GameConstants.Team.PLAYER
@export var unit_kind: int = GameConstants.UnitKind.WARRIOR
@export var max_hp: float = GameConstants.CREATURE_MAX_HP

var hp: float = GameConstants.CREATURE_MAX_HP
var is_dead: bool = false
var current_order: int = GameConstants.ArmyOrder.FOLLOW
var guard_position: Vector3 = Vector3.ZERO
var formation_index: int = 0
var owner_wizard: Node3D = null
var game_manager: Node = null

var _attack_timer: float = 0.0
var _walk_time: float = 0.0
var _knockback: Vector3 = Vector3.ZERO
var _visual_root: Node3D
var _hp_bar_root: Node3D
var _hp_fill: MeshInstance3D
var _order_ring: MeshInstance3D
var _order_ring_mat: StandardMaterial3D
var _aura_ring: MeshInstance3D


func _ready() -> void:
	if is_manahoar():
		max_hp = GameConstants.MANAHOAR_MAX_HP
		add_to_group("manahoars")
	hp = max_hp
	if guard_position == Vector3.ZERO:
		guard_position = global_position
	collision_layer = GameConstants.team_layer(team)
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_PLAYER | GameConstants.LAYER_ENEMY
	add_to_group("creatures")
	_build_collision()
	if is_manahoar():
		_build_manahoar_visuals()
	else:
		_build_visuals()
	_update_hp_bar()
	_update_order_ring()


func is_manahoar() -> bool:
	return unit_kind == GameConstants.UnitKind.MANAHOAR


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_knockback = _knockback.move_toward(Vector3.ZERO, 24.0 * delta)

	var move_speed: float = GameConstants.MANAHOAR_MOVE_SPEED if is_manahoar() else GameConstants.CREATURE_MOVE_SPEED
	var desired_move := Vector3.ZERO
	var target: Node3D = null if is_manahoar() else _find_combat_target()

	if target != null and is_instance_valid(target):
		var target_pos: Vector3 = target.global_position
		var extra_dist: float = 0.0
		if target is Altar:
			extra_dist = 2.0
		elif target is ManaFountain:
			extra_dist = 1.4
		var stop_dist: float = GameConstants.CREATURE_ATTACK_RANGE + extra_dist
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
	else:
		var rally_pos: Vector3 = _get_rally_position()
		var to_rally: Vector3 = rally_pos - global_position
		to_rally.y = 0.0
		var dist_r: float = to_rally.length()
		if dist_r > 1.25:
			desired_move = to_rally.normalized() * move_speed
			rotation.y = lerp_angle(rotation.y, atan2(-to_rally.x, -to_rally.z), 8.0 * delta)

	var separation := _compute_separation()
	velocity = desired_move + separation * 4.5 + _knockback
	velocity.y = 0.0
	move_and_slide()

	# Keep inside arena bounds
	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.y = 0.0

	# Simple bobbing / hover animation for readability
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if _visual_root != null:
		if is_manahoar():
			_walk_time += delta * 3.8
			_visual_root.position.y = 0.35 + sin(_walk_time) * 0.16
		elif horiz_speed > 0.4:
			_walk_time += delta * horiz_speed * 1.6
			_visual_root.position.y = absf(sin(_walk_time)) * 0.16
		else:
			_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, 10.0 * delta)

	if _hp_bar_root != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_hp_bar_root.look_at(cam.global_position, Vector3.UP)


func set_order(order: int, at_position: Vector3 = Vector3.ZERO) -> void:
	current_order = order
	if order == GameConstants.ArmyOrder.GUARD:
		guard_position = at_position if at_position != Vector3.ZERO else global_position
	_update_order_ring()


func take_damage(amount: float, damage_type: String = "melee") -> void:
	if is_dead or amount <= 0.0:
		return
	var final_damage: float = amount
	if is_manahoar():
		if damage_type == "spell":
			final_damage *= (1.0 - GameConstants.MANAHOAR_SPELL_RESIST)
		elif damage_type == "ranged":
			final_damage *= (1.0 - GameConstants.MANAHOAR_RANGED_RESIST)
	hp = maxf(hp - final_damage, 0.0)
	_update_hp_bar()
	if hp <= 0.0:
		_die()


func apply_knockback(impulse: Vector3) -> void:
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	remove_from_group("creatures")
	if is_manahoar():
		remove_from_group("manahoars")
	VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 0.9, 0.0), GameConstants.COLOR_MANAHOAR if is_manahoar() else GameConstants.team_color(team), 0.35, 1.8, 0.3)
	if game_manager != null and game_manager.has_method("spawn_soul"):
		game_manager.call("spawn_soul", Vector3(global_position.x, 0.0, global_position.z), team)
	died.emit(self)
	queue_free()


func _perform_attack(target: Node3D) -> void:
	_attack_timer = GameConstants.CREATURE_ATTACK_COOLDOWN
	if _visual_root != null:
		var tween := create_tween()
		tween.tween_property(_visual_root, "position:z", -0.45, 0.09)
		tween.tween_property(_visual_root, "position:z", 0.0, 0.14)

	if target.has_method("take_damage"):
		target.call("take_damage", GameConstants.CREATURE_ATTACK_DAMAGE, "melee")
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
	if target is Altar:
		hit_pos = (target as Altar).get_hit_center()
	elif target is ManaFountain:
		hit_pos = (target as ManaFountain).get_hit_center()
	VfxBurst.spawn_sphere(get_parent(), hit_pos, GameConstants.team_color(team), 0.2, 0.9, 0.18)


func _find_combat_target() -> Node3D:
	if game_manager == null or not game_manager.has_method("get_enemies_of"):
		return null
	var aggro_range: float = GameConstants.CREATURE_FOLLOW_AGGRO_RANGE
	var anchor_pos: Vector3 = global_position
	match current_order:
		GameConstants.ArmyOrder.ATTACK:
			aggro_range = GameConstants.CREATURE_ATTACK_AGGRO_RANGE
		GameConstants.ArmyOrder.GUARD:
			aggro_range = GameConstants.CREATURE_GUARD_AGGRO_RANGE
			anchor_pos = guard_position
		_:
			if owner_wizard != null and is_instance_valid(owner_wizard):
				anchor_pos = owner_wizard.global_position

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
		var d_anchor: float = _horiz_dist(anchor_pos, e.global_position)
		if d_anchor > aggro_range:
			continue
		var d_self: float = _horiz_dist(global_position, e.global_position)
		if d_self < best_dist:
			best_dist = d_self
			best_target = e

	if best_target != null:
		return best_target

	# In ATTACK order, if no unit/manalith is nearby, march on and destroy the enemy Altar!
	if current_order == GameConstants.ArmyOrder.ATTACK:
		var enemy_team: int = GameConstants.Team.ENEMY if team == GameConstants.Team.PLAYER else GameConstants.Team.PLAYER
		var altar: Node3D = game_manager.call("get_altar", enemy_team)
		if altar != null and is_instance_valid(altar) and altar.get("is_destroyed") != true:
			return altar

	return null


func _get_rally_position() -> Vector3:
	if is_manahoar():
		var m_angle: float = float(formation_index % 6) * (TAU / 6.0) + PI
		var m_offset := Vector3(cos(m_angle) * 2.8, 0.0, sin(m_angle) * 2.8)
		if current_order == GameConstants.ArmyOrder.GUARD:
			return guard_position + m_offset * 0.45
		if owner_wizard != null and is_instance_valid(owner_wizard):
			if owner_wizard.get("is_dead") == true:
				# Hold spot when wizard is a ghost so surviving Manahoars act as battlefield revivers
				return global_position
			return owner_wizard.global_position + m_offset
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
	var nodes := get_tree().get_nodes_in_group("creatures")
	for other_obj in nodes:
		if other_obj == self:
			continue
		var other := other_obj as Node3D
		if other == null or not is_instance_valid(other):
			continue
		var diff: Vector3 = global_position - other.global_position
		diff.y = 0.0
		var d: float = diff.length()
		if d > 0.01 and d < GameConstants.CREATURE_SEPARATION_RADIUS:
			push += diff.normalized() * ((GameConstants.CREATURE_SEPARATION_RADIUS - d) / GameConstants.CREATURE_SEPARATION_RADIUS)
	return push


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _build_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.48 if is_manahoar() else 0.55
		cap.height = 1.4 if is_manahoar() else 1.65
		col.shape = cap
		col.position = Vector3(0.0, 0.75 if is_manahoar() else 0.85, 0.0)
		add_child(col)


func _build_manahoar_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var body_mat := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.1, 0.65)
	var team_mat := GameConstants.make_simple_material(GameConstants.team_color(team), 0.55, 0.35)
	var crystal_mat := GameConstants.make_simple_material(GameConstants.COLOR_MANAHOAR, 2.0, 0.12)
	crystal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Rotund hovering body
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.46
	sphere.height = 0.86
	sphere.radial_segments = 12
	sphere.rings = 8
	body.mesh = sphere
	body.position = Vector3(0.0, 0.65, 0.0)
	body.material_override = body_mat
	_visual_root.add_child(body)

	# Team trim collar
	var collar := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.36
	torus.outer_radius = 0.48
	torus.rings = 16
	torus.ring_segments = 6
	collar.mesh = torus
	collar.position = Vector3(0.0, 0.88, 0.0)
	collar.scale = Vector3(1.0, 0.4, 1.0)
	collar.material_override = team_mat
	_visual_root.add_child(collar)

	# Flapping side ear fins
	for sx in [-0.52, 0.52]:
		var fin := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(0.32, 0.16, 0.24)
		fin.mesh = fbox
		fin.position = Vector3(sx, 0.78, 0.0)
		fin.material_override = team_mat
		_visual_root.add_child(fin)

	# Cranial mana crystal dome
	var dome := MeshInstance3D.new()
	var dsphere := SphereMesh.new()
	dsphere.radius = 0.28
	dsphere.height = 0.52
	dome.mesh = dsphere
	dome.position = Vector3(0.0, 1.24, 0.0)
	dome.material_override = crystal_mat
	_visual_root.add_child(dome)

	# Order ring
	_order_ring = MeshInstance3D.new()
	var o_torus := TorusMesh.new()
	o_torus.inner_radius = 0.62
	o_torus.outer_radius = 0.74
	o_torus.rings = 18
	o_torus.ring_segments = 6
	_order_ring.mesh = o_torus
	_order_ring.position = Vector3(0.0, 0.06, 0.0)
	_order_ring.scale = Vector3(1.0, 0.16, 1.0)
	_order_ring_mat = GameConstants.make_simple_material(Color(0.28, 0.96, 0.88, 0.72), 1.0, 0.35, true)
	_order_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_order_ring.material_override = _order_ring_mat
	add_child(_order_ring)

	# Subtle mana transfer aura ring
	_aura_ring = MeshInstance3D.new()
	var a_torus := TorusMesh.new()
	a_torus.inner_radius = GameConstants.MANAHOAR_AURA_RADIUS - 0.14
	a_torus.outer_radius = GameConstants.MANAHOAR_AURA_RADIUS
	a_torus.rings = 28
	a_torus.ring_segments = 4
	_aura_ring.mesh = a_torus
	_aura_ring.position = Vector3(0.0, 0.05, 0.0)
	_aura_ring.scale = Vector3(1.0, 0.12, 1.0)
	var a_mat := GameConstants.make_simple_material(Color(0.28, 0.96, 0.88, 0.22), 0.7, 0.3, true)
	a_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aura_ring.material_override = a_mat
	add_child(_aura_ring)

	# World-space HP bar
	_build_hp_bar(2.05, GameConstants.COLOR_MANAHOAR)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var grey_light := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.78)
	var grey_mid := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_MID, 0.0, 0.85)
	var team_mat := GameConstants.make_simple_material(GameConstants.team_color(team), 0.65, 0.35)

	# Greybox torso
	var body := MeshInstance3D.new()
	var body_box := BoxMesh.new()
	body_box.size = Vector3(0.95, 1.05, 0.7)
	body.mesh = body_box
	body.position = Vector3(0.0, 0.78, 0.0)
	body.material_override = grey_mid
	_visual_root.add_child(body)

	# Greybox head
	var head := MeshInstance3D.new()
	var head_box := BoxMesh.new()
	head_box.size = Vector3(0.55, 0.52, 0.55)
	head.mesh = head_box
	head.position = Vector3(0.0, 1.56, 0.0)
	head.material_override = grey_light
	_visual_root.add_child(head)

	# Team-colored visor strip so facing direction is obvious
	var visor := MeshInstance3D.new()
	var visor_box := BoxMesh.new()
	visor_box.size = Vector3(0.46, 0.14, 0.08)
	visor.mesh = visor_box
	visor.position = Vector3(0.0, 1.58, -0.28)
	visor.material_override = team_mat
	_visual_root.add_child(visor)

	# Shoulders
	for sx in [-0.62, 0.62]:
		var pauldron := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.32, 0.34, 0.52)
		pauldron.mesh = pbox
		pauldron.position = Vector3(sx, 1.12, 0.0)
		pauldron.material_override = team_mat
		_visual_root.add_child(pauldron)

	# Shield block on left side
	var shield := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.16, 0.72, 0.58)
	shield.mesh = sbox
	shield.position = Vector3(-0.62, 0.72, -0.28)
	shield.material_override = team_mat
	_visual_root.add_child(shield)

	# Ground order ring
	_order_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.78
	torus.outer_radius = 0.92
	torus.rings = 18
	torus.ring_segments = 6
	_order_ring.mesh = torus
	_order_ring.position = Vector3(0.0, 0.06, 0.0)
	_order_ring.scale = Vector3(1.0, 0.16, 1.0)
	_order_ring_mat = GameConstants.make_simple_material(Color(0.24, 0.62, 1.0, 0.65), 0.9, 0.4, true)
	_order_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_order_ring.material_override = _order_ring_mat
	add_child(_order_ring)

	_build_hp_bar(2.25, GameConstants.team_color(team))


func _build_hp_bar(y_pos: float, fill_color: Color) -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, y_pos, 0.0)
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(1.25, 0.18)
	bg.mesh = bg_quad
	var bg_mat := GameConstants.make_simple_material(Color(0.07, 0.08, 0.10, 0.85), 0.0, 1.0, true)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(1.16, 0.11)
	_hp_fill.mesh = fill_quad
	_hp_fill.position = Vector3(0.0, 0.0, 0.01)
	var fill_mat := GameConstants.make_simple_material(fill_color, 1.0, 0.4)
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill.material_override = fill_mat
	_hp_bar_root.add_child(_hp_fill)


func _update_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -0.58 * (1.0 - ratio)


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
