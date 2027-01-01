class_name CreatureProjectile
extends Node3D

var team: int = GameConstants.Team.PLAYER
var caster: Node = null
var unit_data: UnitData = null
var start_pos: Vector3 = Vector3.ZERO
var target_pos: Vector3 = Vector3.ZERO
var target_node: Node3D = null
var damage: float = 100.0
var damage_type: String = "direct_ranged"
var splash_radius: float = 0.0
var speed: float = 28.0
var arc_height: float = 0.0
var is_line_attack: bool = false
var is_hitscan: bool = false
var is_lightning: bool = false
var accent_color: Color = Color(0.9, 0.9, 0.4)
var game_manager: Node = null

var _elapsed: float = 0.0
var _flight_time: float = 0.25
var _hit_done: bool = false


func _ready() -> void:
	global_position = start_pos
	if target_node != null and is_instance_valid(target_node):
		target_pos = target_node.global_position + Vector3(0.0, 1.1, 0.0)
	if is_hitscan:
		VfxBurst.spawn_beam(get_parent(), start_pos, target_pos, accent_color, 0.12, 0.22)
		_impact()
		return
	var dist: float = start_pos.distance_to(target_pos)
	_flight_time = clampf(dist / maxf(speed, 1.0), 0.06, 1.2)
	_build_visuals()


func _process(delta: float) -> void:
	if _hit_done:
		return
	_elapsed += delta
	if target_node != null and is_instance_valid(target_node) and target_node.get("is_dead") != true and arc_height <= 0.1:
		target_pos = target_node.global_position + Vector3(0.0, 1.1, 0.0)
	var t: float = clampf(_elapsed / maxf(_flight_time, 0.05), 0.0, 1.0)
	var pos: Vector3 = start_pos.lerp(target_pos, t)
	if arc_height > 0.0:
		pos.y += sin(t * PI) * arc_height
	global_position = pos
	if t >= 1.0:
		_impact()


func _impact() -> void:
	if _hit_done:
		return
	_hit_done = true
	var parent_node: Node = get_parent()
	if parent_node != null:
		VfxBurst.spawn_sphere(parent_node, target_pos, accent_color, 0.22, maxf(splash_radius, 1.1), 0.22)
		if splash_radius > 0.5:
			VfxBurst.spawn_ring(parent_node, Vector3(target_pos.x, 0.12, target_pos.z), accent_color, 0.4, splash_radius, 0.32)

	if is_line_attack and game_manager != null and game_manager.has_method("get_enemies_of"):
		_apply_line_hits()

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
			var dx: float = enemy.global_position.x - target_pos.x
			var dz: float = enemy.global_position.z - target_pos.z
			var extra_r: float = 1.8 if enemy is Altar else (1.2 if enemy is ManaFountain else 0.7)
			if sqrt(dx * dx + dz * dz) <= splash_radius + extra_r:
				_apply_to_target(enemy, "splash_ranged")
	elif target_node != null and is_instance_valid(target_node):
		if not (target_node.get("is_dead") == true or target_node.get("is_destroyed") == true):
			_apply_to_target(target_node, damage_type)

	queue_free()


func _apply_line_hits() -> void:
	var a := Vector2(start_pos.x, start_pos.z)
	var b := Vector2(target_pos.x, target_pos.z)
	var ab: Vector2 = b - a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq < 0.1:
		return
	var enemies: Array = game_manager.call("get_enemies_of", team)
	for enemy_obj in enemies:
		var enemy := enemy_obj as Node3D
		if enemy == null or not is_instance_valid(enemy) or enemy == target_node:
			continue
		if enemy.get("is_dead") == true or enemy.get("is_destroyed") == true:
			continue
		var p := Vector2(enemy.global_position.x, enemy.global_position.z)
		var t: float = clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		if p.distance_to(closest) <= 1.8:
			_apply_to_target(enemy, "splash_ranged")


func _apply_to_target(target: Node3D, dtype: String) -> void:
	var dmg_to_deal: float = damage
	var dealt: float = 0.0
	if unit_data != null and unit_data.damage_is_dot:
		# DoT attacks apply periodic damage via Burn/Poison plus a small impact hit
		dmg_to_deal = damage * 0.2
	if dmg_to_deal > 0.0 and target.has_method("take_damage"):
		var res = target.call("take_damage", dmg_to_deal, dtype, is_lightning)
		if typeof(res) == TYPE_FLOAT or typeof(res) == TYPE_INT:
			dealt = float(res)
		else:
			dealt = dmg_to_deal
	if dealt > 0.0 and caster != null and is_instance_valid(caster) and caster.has_method("on_dealt_damage"):
		caster.call("on_dealt_damage", dealt)

	if unit_data == null:
		return
	if target is Altar or target is ManaFountain:
		# Poison affects structures in Sacrifice (reduces resistances)
		if unit_data.has_passive("Poison Attack") and target.has_method("apply_poison"):
			target.call("apply_poison", 60.0, 10.0)
		return

	_apply_passives(target)


func _apply_passives(target: Node3D) -> void:
	if unit_data.has_passive("Burning Attack") and target.has_method("apply_burn"):
		var dur: float = unit_data.damage_dot_duration_s if unit_data.damage_dot_duration_s > 0.0 else 5.0
		var dps: float = (damage / dur) if unit_data.damage_is_dot else 95.0
		target.call("apply_burn", dps, dur)

	if unit_data.has_passive("Poison Attack") and target.has_method("apply_poison"):
		var p_dur: float = unit_data.damage_dot_duration_s if unit_data.damage_dot_duration_s > 0.0 else 10.0
		var p_dps: float = (damage / p_dur) if unit_data.damage_is_dot else 54.0
		target.call("apply_poison", p_dps, p_dur)

	if unit_data.has_passive("Disease Attack") and target.has_method("apply_poison"):
		target.call("apply_poison", 40.0, 10.0)

	if unit_data.has_passive("Petrifying Attack") and target.has_method("apply_petrify"):
		target.call("apply_petrify", 4.5)

	if unit_data.has_passive("Freezing Attack") and target.has_method("apply_freeze"):
		target.call("apply_freeze", 3.5, 150.0)

	if unit_data.has_passive("Entangling Attack") and target.has_method("apply_entangle"):
		target.call("apply_entangle", 4.5)

	if unit_data.has_passive("Knockdown Attack") and target.has_method("apply_stun"):
		target.call("apply_stun", 1.35)

	if unit_data.has_passive("Area Stun") and target.has_method("apply_stun"):
		target.call("apply_stun", 1.6)

	if unit_data.has_passive("Vortex Attack") and target.has_method("apply_vortex"):
		target.call("apply_vortex", 1.4, 240.0)

	if unit_data.has_passive("Gale Attack") and target.has_method("apply_knockback"):
		var dir: Vector3 = target.global_position - start_pos
		dir.y = 0.0
		if dir.length_squared() > 0.01:
			target.call("apply_knockback", dir.normalized() * 14.0)

	if unit_data.has_passive("Vacuum Attack") and target.has_method("apply_knockback"):
		var pull: Vector3 = target_pos - target.global_position
		pull.y = 0.0
		if pull.length_squared() > 0.01:
			target.call("apply_knockback", pull.normalized() * 10.5)

	if unit_data.has_passive("Mana Drain") and target.has_method("drain_mana"):
		target.call("drain_mana", 120.0)

	if unit_data.has_passive("Mana Steal") and target.has_method("drain_mana"):
		var stolen: float = float(target.call("drain_mana", 100.0))
		if stolen > 0.0 and caster != null and is_instance_valid(caster) and caster.has_method("restore_mana"):
			caster.call("restore_mana", stolen)


func _build_visuals() -> void:
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.34 if splash_radius > 0.5 else 0.22
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 6
	orb.mesh = sphere
	var mat := GameConstants.make_simple_material(accent_color, 2.2, 0.15)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = mat
	add_child(orb)
