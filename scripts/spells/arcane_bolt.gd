class_name ArcaneBolt
extends Area3D

var team: int = GameConstants.Team.PLAYER
var direction: Vector3 = Vector3.FORWARD
var speed: float = GameConstants.BOLT_SPEED
var damage: float = 550.0
var damage_type: String = "direct_spell"
var lifetime: float = GameConstants.BOLT_MAX_LIFETIME
var accent_color: Color = Color(0.45, 0.82, 1.0)
var apply_burn: bool = false
var apply_poison: bool = false
var apply_entangle: bool = false
var is_lightning: bool = false
var knockback_strength: float = 0.0
var splash_radius: float = 0.0
var game_manager: Node = null

var _age: float = 0.0
var _hit_done: bool = false


func _ready() -> void:
	collision_layer = GameConstants.LAYER_PROJECTILE
	collision_mask = GameConstants.LAYER_WORLD | (GameConstants.LAYER_ENEMY if team == GameConstants.Team.PLAYER else GameConstants.LAYER_PLAYER)
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	_build_collision()
	_build_visuals()
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _hit_done:
		return
	_age += delta
	if _age >= lifetime:
		_detonate(global_position)
		return

	global_position += direction * speed * delta

	if game_manager != null and game_manager.has_method("get_enemies_of"):
		var enemies: Array = game_manager.call("get_enemies_of", team)
		for enemy_obj in enemies:
			var enemy := enemy_obj as Node3D
			if enemy == null or not is_instance_valid(enemy):
				continue
			var hit_pos: Vector3 = enemy.global_position + Vector3(0.0, 1.2, 0.0)
			var hit_radius: float = 1.55
			if enemy is ManaFountain:
				if not (enemy as ManaFountain).is_constructed():
					continue
				hit_pos = (enemy as ManaFountain).get_hit_center()
				hit_radius = GameConstants.MANALITH_HIT_RADIUS
			elif enemy.get("is_dead") == true or enemy.get("is_destroyed") == true:
				continue
			if enemy is Altar:
				hit_pos = (enemy as Altar).get_hit_center()
				hit_radius = GameConstants.ALTAR_HIT_RADIUS
			if global_position.distance_to(hit_pos) <= hit_radius:
				_apply_hit(enemy)
				return

	if absf(global_position.x) > GameConstants.ARENA_HALF_EXTENT + 2.0 or absf(global_position.z) > GameConstants.ARENA_HALF_EXTENT + 2.0:
		_detonate(global_position)


func _on_body_entered(body: Node3D) -> void:
	if _hit_done:
		return
	if body == null or not is_instance_valid(body):
		return
	if body.get("is_dead") == true or body.get("is_ghost") == true:
		return
	if body.get("team") != null:
		var body_team: int = int(body.get("team"))
		if body_team != team and body_team != GameConstants.Team.NEUTRAL:
			_apply_hit(body)
			return
	if body is StaticBody3D and not (body is Altar):
		_detonate(global_position)


func _apply_hit(target: Node3D) -> void:
	if _hit_done:
		return
	if splash_radius > 0.1 and game_manager != null and game_manager.has_method("get_enemies_of"):
		var enemies: Array = game_manager.call("get_enemies_of", team)
		for enemy_obj in enemies:
			var enemy := enemy_obj as Node3D
			if enemy == null or not is_instance_valid(enemy):
				continue
			if enemy is ManaFountain and not (enemy as ManaFountain).is_constructed():
				continue
			if enemy.get("is_dead") == true or enemy.get("is_destroyed") == true:
				continue
			var dx: float = enemy.global_position.x - target.global_position.x
			var dz: float = enemy.global_position.z - target.global_position.z
			var dist: float = sqrt(dx * dx + dz * dz)
			var extra_r: float = 1.8 if enemy is Altar else (1.2 if enemy is ManaFountain else 0.7)
			if dist <= splash_radius + extra_r:
				_damage_single(enemy, "splash_spell")
		VfxBurst.spawn_ring(get_parent(), target.global_position, accent_color, 0.5, splash_radius, 0.34)
	else:
		_damage_single(target, damage_type)
	_detonate(global_position)


func _damage_single(target: Node3D, dtype: String) -> void:
	if target.has_method("take_damage"):
		target.call("take_damage", damage, dtype, is_lightning)
	if apply_burn and target.has_method("apply_burn"):
		target.call("apply_burn", 85.0, 4.0)
	if apply_poison and target.has_method("apply_poison"):
		target.call("apply_poison", 45.0, 6.0)
	if apply_entangle and target.has_method("apply_entangle"):
		target.call("apply_entangle", 4.0)
	if knockback_strength > 0.0 and target.has_method("apply_knockback"):
		var push := Vector3(direction.x, 0.0, direction.z)
		if push.length_squared() > 0.01:
			target.call("apply_knockback", push.normalized() * knockback_strength)


func _detonate(pos: Vector3) -> void:
	if _hit_done:
		return
	_hit_done = true
	VfxBurst.spawn_sphere(get_parent(), pos, accent_color, 0.3, 1.4, 0.24)
	queue_free()


func _build_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var shape := SphereShape3D.new()
		shape.radius = 0.44
		col.shape = shape
		add_child(col)


func _build_visuals() -> void:
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.36
	sphere.height = 0.72
	sphere.radial_segments = 10
	sphere.rings = 8
	orb.mesh = sphere
	var mat := GameConstants.make_simple_material(accent_color, 2.5, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = mat
	add_child(orb)

	var tail := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.28
	cone.height = 1.2
	cone.radial_segments = 8
	tail.mesh = cone
	tail.position = -direction * 0.65
	if direction.abs() != Vector3.UP:
		tail.look_at_from_position(tail.position, tail.position + direction, Vector3.UP)
		tail.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tail_mat := GameConstants.make_simple_material(Color(accent_color.r, accent_color.g, accent_color.b, 0.55), 1.8, 0.2, true)
	tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tail.material_override = tail_mat
	add_child(tail)
