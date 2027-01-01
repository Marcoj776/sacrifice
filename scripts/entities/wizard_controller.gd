class_name WizardController
extends CharacterBody3D

signal stats_changed(hp: float, max_hp: float, mana: float, max_mana: float, souls: int, army_count: int, soul_in_range: bool)
signal order_changed(order: int)
signal feedback_message(text: String)

var team: int = GameConstants.Team.PLAYER
var max_hp: float = GameConstants.WIZARD_MAX_HP
var hp: float = GameConstants.WIZARD_MAX_HP
var max_mana: float = GameConstants.WIZARD_MAX_MANA
var mana: float = GameConstants.WIZARD_MAX_MANA
var mana_regen: float = GameConstants.WIZARD_BASE_MANA_REGEN
var souls: int = GameConstants.WIZARD_STARTING_SOULS
var current_order: int = GameConstants.ArmyOrder.FOLLOW
var is_dead: bool = false

var game_manager: Node = null

# External input hooks (driven by virtual joystick & touch camera area on mobile)
var touch_move_input: Vector2 = Vector2.ZERO
var touch_camera_yaw_delta: float = 0.0
var touch_camera_pitch_delta: float = 0.0

var _yaw: float = 0.0
var _pitch: float = -0.46  # ~ -26 degrees for tactical third-person visibility
var _camera_pivot: Node3D
var _camera: Camera3D
var _visual_root: Node3D
var _staff_orb: MeshInstance3D
var _reticle: MeshInstance3D
var _guard_marker: MeshInstance3D
var _knockback: Vector3 = Vector3.ZERO

var _bolt_cd: float = 0.0
var _fireball_cd: float = 0.0
var _summon_cd: float = 0.0
var _harvest_cd: float = 0.0
var _respawn_timer: float = 0.0
var _hud_emit_timer: float = 0.0
var _right_dragging: bool = false
var _walk_time: float = 0.0


func _ready() -> void:
	hp = max_hp
	mana = max_mana
	collision_layer = GameConstants.LAYER_PLAYER
	collision_mask = GameConstants.LAYER_WORLD | GameConstants.LAYER_ENEMY
	_build_collision()
	_build_visuals()
	_build_camera()
	_build_reticle()
	emit_stats()


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_right_dragging = mb.pressed
	elif event is InputEventMouseMotion and _right_dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0065
		_pitch = clampf(_pitch - mm.relative.y * 0.0045, -0.82, -0.18)

	if event.is_action_pressed("cast_bolt"):
		cast_arcane_bolt()
	elif event.is_action_pressed("cast_fireball"):
		cast_fireball()
	elif event.is_action_pressed("summon_unit"):
		summon_creature()
	elif event.is_action_pressed("harvest_soul"):
		harvest_nearest_soul()
	elif event.is_action_pressed("order_follow"):
		set_army_order(GameConstants.ArmyOrder.FOLLOW)
	elif event.is_action_pressed("order_attack"):
		set_army_order(GameConstants.ArmyOrder.ATTACK)
	elif event.is_action_pressed("order_guard"):
		set_army_order(GameConstants.ArmyOrder.GUARD)


func _physics_process(delta: float) -> void:
	_update_camera_rotation(delta)

	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	_bolt_cd = maxf(_bolt_cd - delta, 0.0)
	_fireball_cd = maxf(_fireball_cd - delta, 0.0)
	_summon_cd = maxf(_summon_cd - delta, 0.0)
	_harvest_cd = maxf(_harvest_cd - delta, 0.0)
	_knockback = _knockback.move_toward(Vector3.ZERO, 22.0 * delta)

	mana = minf(mana + mana_regen * delta, max_mana)

	# Combine keyboard + mobile virtual joystick input
	var move_vec := Vector2.ZERO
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

	var cam_basis := Basis(Vector3.UP, _yaw)
	var forward: Vector3 = -cam_basis.z
	var right: Vector3 = cam_basis.x
	var world_dir: Vector3 = (right * move_vec.x - forward * move_vec.y)
	world_dir.y = 0.0

	if world_dir.length_squared() > 0.001:
		world_dir = world_dir.normalized()
		var target_yaw: float = atan2(-world_dir.x, -world_dir.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, 12.0 * delta)
		_walk_time += delta * 11.0
		_visual_root.position.y = absf(sin(_walk_time)) * 0.12
	else:
		# Softly align wizard facing toward camera forward when idle
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, _yaw, 4.0 * delta)
		_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, 10.0 * delta)

	velocity = world_dir * GameConstants.WIZARD_MOVE_SPEED + _knockback
	velocity.y = 0.0
	move_and_slide()

	global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	global_position.y = 0.0

	_update_reticle()

	_hud_emit_timer += delta
	if _hud_emit_timer >= 0.08:
		_hud_emit_timer = 0.0
		emit_stats()


func add_camera_drag(delta: Vector2) -> void:
	touch_camera_yaw_delta += delta.x
	touch_camera_pitch_delta += delta.y


func get_forward_direction() -> Vector3:
	return (-Basis(Vector3.UP, _yaw).z).normalized()


func get_aim_target_position() -> Vector3:
	var forward := get_forward_direction()
	var default_pos: Vector3 = global_position + forward * 9.5
	default_pos.x = clampf(default_pos.x, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	default_pos.z = clampf(default_pos.z, -GameConstants.ARENA_HALF_EXTENT + 1.5, GameConstants.ARENA_HALF_EXTENT - 1.5)
	default_pos.y = 0.0

	# Soft aim-assist cone makes casting on a phone screen feel super responsive!
	if game_manager != null and game_manager.has_method("get_enemies_of"):
		var enemies: Array = game_manager.call("get_enemies_of", team)
		var best_enemy: Node3D = null
		var best_score: float = INF
		for e_obj in enemies:
			var e := e_obj as Node3D
			if e == null or not is_instance_valid(e) or e.get("is_dead") == true or e.get("is_destroyed") == true:
				continue
			var to_e: Vector3 = e.global_position - global_position
			to_e.y = 0.0
			var dist: float = to_e.length()
			if dist < 0.8 or dist > 22.0:
				continue
			var dot_val: float = forward.dot(to_e.normalized())
			if dot_val >= 0.68:
				var score: float = dist * (1.2 - dot_val)
				if score < best_score:
					best_score = score
					best_enemy = e
		if best_enemy != null:
			return Vector3(best_enemy.global_position.x, 0.0, best_enemy.global_position.z)

	return default_pos


func cast_arcane_bolt() -> bool:
	if is_dead or _bolt_cd > 0.0 or game_manager == null:
		return false
	if mana < GameConstants.BOLT_MANA_COST:
		feedback_message.emit("Not enough Mana!")
		return false

	mana -= GameConstants.BOLT_MANA_COST
	_bolt_cd = GameConstants.BOLT_COOLDOWN

	var spawn_pos: Vector3 = global_position + Vector3(0.0, 1.5, 0.0) + get_forward_direction() * 1.1
	var aim_pos: Vector3 = get_aim_target_position() + Vector3(0.0, 1.3, 0.0)
	var dir: Vector3 = (aim_pos - spawn_pos).normalized()
	game_manager.call("spawn_arcane_bolt", team, spawn_pos, dir)
	_pulse_staff()
	emit_stats()
	return true


func cast_fireball() -> bool:
	if is_dead or _fireball_cd > 0.0 or game_manager == null:
		return false
	if mana < GameConstants.FIREBALL_MANA_COST:
		feedback_message.emit("Need 25 Mana for Fireball!")
		return false

	mana -= GameConstants.FIREBALL_MANA_COST
	_fireball_cd = GameConstants.FIREBALL_COOLDOWN

	var start_pos: Vector3 = global_position + Vector3(0.0, 2.2, 0.0)
	var target_pos: Vector3 = get_aim_target_position()
	game_manager.call("spawn_fireball", team, start_pos, target_pos)
	_pulse_staff()
	feedback_message.emit("Fireball!")
	emit_stats()
	return true


func summon_creature() -> bool:
	if is_dead or _summon_cd > 0.0 or game_manager == null:
		return false
	if souls < GameConstants.SUMMON_SOUL_COST:
		feedback_message.emit("Need a Soul — tap HARVEST near gold orbs!")
		return false
	if mana < GameConstants.SUMMON_MANA_COST:
		feedback_message.emit("Need 30 Mana to Summon!")
		return false

	mana -= GameConstants.SUMMON_MANA_COST
	souls -= GameConstants.SUMMON_SOUL_COST
	_summon_cd = GameConstants.SUMMON_COOLDOWN

	var spawn_pos: Vector3 = global_position + get_forward_direction() * 3.8
	spawn_pos.x = clampf(spawn_pos.x, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
	spawn_pos.z = clampf(spawn_pos.z, -GameConstants.ARENA_HALF_EXTENT + 2.0, GameConstants.ARENA_HALF_EXTENT - 2.0)
	spawn_pos.y = 0.0

	game_manager.call("spawn_creature", team, spawn_pos, self, current_order)
	_pulse_staff()
	feedback_message.emit("Warrior Summoned!")
	emit_stats()
	return true


func harvest_nearest_soul() -> bool:
	if is_dead or _harvest_cd > 0.0 or game_manager == null:
		return false
	var soul_obj: Node = game_manager.call("get_nearest_soul", global_position, GameConstants.HARVEST_RANGE)
	if soul_obj == null or not is_instance_valid(soul_obj):
		feedback_message.emit("No Soul in range — move toward a gold orb!")
		return false
	if soul_obj.has_method("claim") and bool(soul_obj.call("claim", global_position)):
		souls += 1
		_harvest_cd = GameConstants.HARVEST_COOLDOWN
		_pulse_staff()
		feedback_message.emit("+1 Soul Harvested!")
		emit_stats()
		return true
	return false


func set_army_order(order: int) -> void:
	current_order = order
	var guard_pos := Vector3(global_position.x, 0.0, global_position.z)
	if game_manager != null and game_manager.has_method("issue_army_order"):
		game_manager.call("issue_army_order", team, order, guard_pos)
	if _guard_marker != null:
		_guard_marker.visible = (order == GameConstants.ArmyOrder.GUARD)
		if order == GameConstants.ArmyOrder.GUARD:
			_guard_marker.global_position = guard_pos + Vector3(0.0, 0.09, 0.0)
	feedback_message.emit("Army: " + GameConstants.order_name(order))
	order_changed.emit(order)
	emit_stats()


func take_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	emit_stats()
	if hp <= 0.0:
		_die()


func apply_knockback(impulse: Vector3) -> void:
	_knockback += Vector3(impulse.x, 0.0, impulse.z)


func emit_stats() -> void:
	var army_count: int = 0
	var soul_in_range: bool = false
	if game_manager != null:
		if game_manager.has_method("get_army_count"):
			army_count = int(game_manager.call("get_army_count", team))
		if game_manager.has_method("get_nearest_soul"):
			soul_in_range = game_manager.call("get_nearest_soul", global_position, GameConstants.HARVEST_RANGE) != null
	stats_changed.emit(hp, max_hp, mana, max_mana, souls, army_count, soul_in_range)


func reset_wizard(spawn_pos: Vector3) -> void:
	is_dead = false
	visible = true
	hp = max_hp
	mana = max_mana
	souls = GameConstants.WIZARD_STARTING_SOULS
	current_order = GameConstants.ArmyOrder.FOLLOW
	_yaw = 0.0
	_pitch = -0.46
	_knockback = Vector3.ZERO
	_bolt_cd = 0.0
	_fireball_cd = 0.0
	_summon_cd = 0.0
	_harvest_cd = 0.0
	global_position = spawn_pos
	if _guard_marker != null:
		_guard_marker.visible = false
	order_changed.emit(current_order)
	emit_stats()


func _die() -> void:
	is_dead = true
	visible = false
	_respawn_timer = GameConstants.WIZARD_RESPAWN_TIME
	VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), GameConstants.COLOR_PLAYER, 0.6, 3.8, 0.45)
	feedback_message.emit("Defeated! Respawning at Altar...")
	emit_stats()


func _respawn() -> void:
	if game_manager != null and game_manager.has_method("get_altar"):
		var altar: Node3D = game_manager.call("get_altar", team)
		if altar != null and is_instance_valid(altar) and altar.get("is_destroyed") != true:
			global_position = altar.global_position + Vector3(0.0, 0.0, -5.0)
	hp = max_hp
	mana = max_mana * 0.6
	is_dead = false
	visible = true
	VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_PLAYER_BRIGHT, 0.6, 3.5, 0.45)
	feedback_message.emit("Respawned!")
	emit_stats()


func _update_camera_rotation(delta: float) -> void:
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

	var robe_mat := GameConstants.make_simple_material(GameConstants.COLOR_PLAYER, 0.28, 0.65)
	var trim_mat := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.72)
	var hat_mat := GameConstants.make_simple_material(Color(0.16, 0.38, 0.72), 0.18, 0.6)

	var robe := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.48
	cap.height = 1.75
	robe.mesh = cap
	robe.position = Vector3(0.0, 0.9, 0.0)
	robe.material_override = robe_mat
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
	hat_brim.material_override = hat_mat
	_visual_root.add_child(hat_brim)

	var hat_cone := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.34
	cone.height = 0.75
	cone.radial_segments = 10
	hat_cone.mesh = cone
	hat_cone.position = Vector3(0.0, 2.6, 0.0)
	hat_cone.material_override = hat_mat
	_visual_root.add_child(hat_cone)

	# Wizard staff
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


func _build_camera() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.position = Vector3(0.0, 2.2, 0.0)
	_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	add_child(_camera_pivot)

	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 58.0
	_camera.position = Vector3(0.0, 1.2, 10.5)
	_camera_pivot.add_child(_camera)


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
