class_name Fireball
extends Node3D

var team: int = GameConstants.Team.PLAYER
var start_position: Vector3 = Vector3.ZERO
var target_position: Vector3 = Vector3.ZERO
var damage: float = 625.0
var damage_type: String = "splash_spell"
var radius: float = 5.5
var flight_time: float = 0.45
var arc_height: float = 4.5
var accent_color: Color = Color(1.0, 0.48, 0.14)
var knockback_strength: float = 7.5
var apply_burn: bool = false
var burn_dps: float = 85.0
var burn_duration: float = 4.0
var apply_poison: bool = false
var poison_dps: float = 50.0
var poison_duration: float = 6.0
var apply_stun_duration: float = 0.0
var apply_launch: bool = false
var is_lightning: bool = false
var game_manager: Node = null

var _elapsed: float = 0.0
var _exploded: bool = false
var _marker: MeshInstance3D


func _ready() -> void:
	global_position = start_position
	_build_visuals()


func _process(delta: float) -> void:
	if _exploded:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / maxf(flight_time, 0.05), 0.0, 1.0)
	var pos := start_position.lerp(target_position, t)
	pos.y += sin(t * PI) * arc_height
	global_position = pos

	if _marker != null:
		_marker.global_position = Vector3(target_position.x, 0.1, target_position.z)

	if t >= 1.0:
		_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	if _marker != null:
		_marker.queue_free()

	var impact := Vector3(target_position.x, 0.2, target_position.z)
	VfxBurst.spawn_sphere(get_parent(), impact + Vector3(0.0, 0.6, 0.0), accent_color, 0.6, radius * 0.9, 0.36)
	VfxBurst.spawn_ring(get_parent(), impact, accent_color.lightened(0.25), 0.8, radius + 0.6, 0.42)

	if game_manager != null and game_manager.has_method("get_enemies_of"):
		var enemies: Array = game_manager.call("get_enemies_of", team)
		for enemy_obj in enemies:
			var enemy := enemy_obj as Node3D
			if enemy == null or not is_instance_valid(enemy):
				continue
			if enemy is ManaFountain:
				if not (enemy as ManaFountain).is_constructed():
					continue
			elif enemy.get("is_dead") == true or enemy.get("is_destroyed") == true:
				continue
			var dx: float = enemy.global_position.x - target_position.x
			var dz: float = enemy.global_position.z - target_position.z
			var dist: float = sqrt(dx * dx + dz * dz)
			var extra_r: float = 0.7
			if enemy is Altar:
				extra_r = 1.8
			elif enemy is ManaFountain:
				extra_r = 1.2
			var effective_radius: float = radius + extra_r
			if dist <= effective_radius:
				if enemy.has_method("take_damage"):
					enemy.call("take_damage", damage, damage_type, is_lightning)
				if apply_burn and enemy.has_method("apply_burn"):
					enemy.call("apply_burn", burn_dps, burn_duration)
				if apply_poison and enemy.has_method("apply_poison"):
					enemy.call("apply_poison", poison_dps, poison_duration)
				if apply_stun_duration > 0.0 and enemy.has_method("apply_stun"):
					enemy.call("apply_stun", apply_stun_duration)
				if apply_launch and enemy.has_method("apply_vortex"):
					enemy.call("apply_vortex", 1.2, 220.0)
				if knockback_strength > 0.0 and enemy.has_method("apply_knockback") and dist > 0.05:
					var push := Vector3(dx / dist, 0.0, dz / dist) * knockback_strength
					enemy.call("apply_knockback", push)

	queue_free()


func _build_visuals() -> void:
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.55
	sphere.height = 1.1
	sphere.radial_segments = 12
	sphere.rings = 8
	core.mesh = sphere
	var core_mat := GameConstants.make_simple_material(accent_color, 2.8, 0.15)
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material_override = core_mat
	add_child(core)

	var parent_node := get_parent()
	if parent_node != null:
		_marker = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = maxf(radius - 0.25, 0.5)
		torus.outer_radius = maxf(radius, 0.75)
		torus.rings = 28
		torus.ring_segments = 6
		_marker.mesh = torus
		_marker.scale = Vector3(1.0, 0.18, 1.0)
		var m_mat := GameConstants.make_simple_material(Color(accent_color.r, accent_color.g, accent_color.b, 0.65), 1.5, 0.3, true)
		m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_marker.material_override = m_mat
		parent_node.add_child(_marker)
		_marker.global_position = Vector3(target_position.x, 0.1, target_position.z)
