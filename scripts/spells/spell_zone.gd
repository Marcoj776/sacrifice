class_name SpellZone
extends Node3D

enum ZoneKind {
	HEAL_AURA = 0,
	RAIN = 1,
	WALL = 2,
	FREEZE = 3,
	RIFT = 4,
	MEANSTALKS = 5,
	TORNADO = 6,
	VOLCANO = 7,
	DEATH = 8,
}

var zone_kind: int = ZoneKind.RAIN
var team: int = GameConstants.Team.PLAYER
var radius: float = 9.0
var duration: float = 15.0
var damage: float = 200.0
var tick_interval: float = 1.0
var wall_direction: Vector3 = Vector3.RIGHT
var bonus_effect: String = ""
var accent_color: Color = Color(0.4, 0.85, 1.0)
var game_manager: Node = null

var _age: float = 0.0
var _tick_timer: float = 0.0
var _death_kills_remaining: int = 8
var _death_strike_cd: float = 0.0
var _visual_root: Node3D
var _ring_mesh: MeshInstance3D


func _ready() -> void:
	global_position.y = 0.0
	_build_visuals()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= duration or (zone_kind == ZoneKind.DEATH and _death_kills_remaining <= 0):
		queue_free()
		return

	if _visual_root != null:
		if zone_kind == ZoneKind.TORNADO:
			_visual_root.rotation.y += delta * 9.0
		elif zone_kind == ZoneKind.RIFT or zone_kind == ZoneKind.DEATH:
			_visual_root.rotation.y += delta * 2.8

	if zone_kind == ZoneKind.DEATH:
		_process_death(delta)
		return

	if zone_kind == ZoneKind.TORNADO:
		_process_tornado_move(delta)

	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = tick_interval
		_apply_tick()


func _process_death(delta: float) -> void:
	_death_strike_cd = maxf(_death_strike_cd - delta, 0.0)
	var target: Node3D = _find_closest_living_creature_any_team()
	if target == null:
		return
	var to_t: Vector3 = target.global_position - global_position
	to_t.y = 0.0
	var dist: float = to_t.length()
	if dist > 1.8:
		global_position += to_t.normalized() * 20.0 * delta
		global_position.x = clampf(global_position.x, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
		global_position.z = clampf(global_position.z, -GameConstants.ARENA_HALF_EXTENT + 1.0, GameConstants.ARENA_HALF_EXTENT - 1.0)
	elif _death_strike_cd <= 0.0:
		_death_strike_cd = 1.6
		_death_kills_remaining -= 1
		if target.has_method("take_damage"):
			target.call("take_damage", damage, "direct_spell", false)
		VfxBurst.spawn_sphere(get_parent(), target.global_position + Vector3(0.0, 1.4, 0.0), accent_color, 0.5, 3.2, 0.45)


func _process_tornado_move(delta: float) -> void:
	if game_manager == null or not game_manager.has_method("get_enemies_of"):
		return
	var enemies: Array = game_manager.call("get_enemies_of", team)
	var best: Node3D = null
	var best_d: float = INF
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar or e is ManaFountain:
			continue
		if e.get("is_dead") == true:
			continue
		var d: float = _horiz_dist(global_position, e.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best != null and best_d > 1.5:
		var dir: Vector3 = best.global_position - global_position
		dir.y = 0.0
		global_position += dir.normalized() * 4.5 * delta


func _apply_tick() -> void:
	if game_manager == null:
		return
	var parent_node: Node = get_parent()

	if zone_kind == ZoneKind.HEAL_AURA:
		var allies: Array = game_manager.call("get_allies_of", team)
		for a_obj in allies:
			var a := a_obj as Node3D
			if a == null or not is_instance_valid(a) or a.get("is_dead") == true or a.get("is_ghost") == true:
				continue
			if _horiz_dist(global_position, a.global_position) <= radius and a.has_method("heal"):
				a.call("heal", damage * tick_interval)
		if parent_node != null:
			VfxBurst.spawn_ring(parent_node, global_position, accent_color, 1.0, radius, 0.55)
		return

	if zone_kind == ZoneKind.WALL:
		_apply_wall_tick()
		return

	var enemies: Array = game_manager.call("get_enemies_of", team)
	var hit_any: bool = false
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e):
			continue
		if e is ManaFountain and not (e as ManaFountain).is_constructed():
			continue
		if e.get("is_dead") == true or e.get("is_destroyed") == true:
			continue
		var d: float = _horiz_dist(global_position, e.global_position)
		if d > radius:
			continue
		hit_any = true
		match zone_kind:
			ZoneKind.RAIN:
				if e.has_method("take_damage"):
					var is_lt: bool = bonus_effect == "lightning_rain"
					e.call("take_damage", damage, "splash_spell", is_lt)
				if bonus_effect in ["poison_minor", "poison_rain"] and e.has_method("apply_poison"):
					e.call("apply_poison", 45.0, 6.0)
				if bonus_effect == "burn_minor" and e.has_method("apply_burn"):
					e.call("apply_burn", 90.0, 4.0)
				if bonus_effect == "stun_minor" and e.has_method("apply_stun"):
					e.call("apply_stun", 0.7)
			ZoneKind.FREEZE:
				if e.has_method("take_damage"):
					e.call("take_damage", damage * tick_interval / maxf(duration, 1.0), "splash_spell", false)
				if e.has_method("apply_freeze"):
					e.call("apply_freeze", 2.0, 140.0)
			ZoneKind.RIFT:
				if e.has_method("take_damage"):
					e.call("take_damage", damage, "splash_spell", false)
				if e.has_method("apply_knockback") and d > 0.3:
					var pull := (global_position - e.global_position)
					pull.y = 0.0
					e.call("apply_knockback", pull.normalized() * 6.0)
			ZoneKind.MEANSTALKS:
				if e.has_method("apply_vortex"):
					e.call("apply_vortex", 1.5, damage)
			ZoneKind.TORNADO:
				if e.has_method("apply_vortex"):
					e.call("apply_vortex", 1.8, damage)
			ZoneKind.VOLCANO:
				if e.has_method("take_damage"):
					e.call("take_damage", damage, "splash_spell", false)
				if e.has_method("apply_burn"):
					e.call("apply_burn", 110.0, 5.0)
				if e.has_method("apply_knockback") and d > 0.1:
					var push := (e.global_position - global_position)
					push.y = 0.0
					e.call("apply_knockback", push.normalized() * 9.0)

	if parent_node != null:
		if zone_kind == ZoneKind.VOLCANO or zone_kind == ZoneKind.RAIN:
			var rand_off := Vector3(randf_range(-radius * 0.6, radius * 0.6), 0.3, randf_range(-radius * 0.6, radius * 0.6))
			VfxBurst.spawn_sphere(parent_node, global_position + rand_off, accent_color, 0.5, 2.6, 0.35)
		elif hit_any or zone_kind == ZoneKind.RIFT:
			VfxBurst.spawn_ring(parent_node, global_position, accent_color, 0.8, radius, 0.48)


func _apply_wall_tick() -> void:
	var half_len: float = radius
	var axis: Vector3 = wall_direction.normalized()
	var normal: Vector3 = Vector3(-axis.z, 0.0, axis.x)
	var enemies: Array = game_manager.call("get_enemies_of", team)
	for e_obj in enemies:
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar or e is ManaFountain:
			continue
		if e.get("is_dead") == true:
			continue
		var rel: Vector3 = e.global_position - global_position
		rel.y = 0.0
		var along: float = absf(rel.dot(axis))
		var across: float = rel.dot(normal)
		if along <= half_len and absf(across) <= 2.4:
			if damage > 0.0 and e.has_method("take_damage"):
				var is_lt: bool = bonus_effect == "wall_lightning"
				e.call("take_damage", damage * tick_interval, "splash_spell", is_lt)
			if bonus_effect == "wall_entangle" and e.has_method("apply_entangle"):
				e.call("apply_entangle", 2.0)
			elif bonus_effect == "wall_fire" and e.has_method("apply_burn"):
				e.call("apply_burn", 95.0, 4.0)
			elif bonus_effect == "wall_fear" and e.has_method("apply_poison"):
				e.call("apply_poison", 50.0, 5.0)
			if e.has_method("apply_knockback"):
				var push_dir: float = 1.0 if across >= 0.0 else -1.0
				e.call("apply_knockback", normal * push_dir * 8.5)


func _find_closest_living_creature_any_team() -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("creatures"):
		var c := node as Node3D
		if c == null or not is_instance_valid(c) or c.get("is_dead") == true:
			continue
		var d: float = _horiz_dist(global_position, c.global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	if zone_kind == ZoneKind.WALL:
		var wall := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(radius * 2.0, 3.0, 0.9)
		wall.mesh = box
		wall.position = Vector3(0.0, 1.5, 0.0)
		wall.rotation.y = atan2(-wall_direction.z, wall_direction.x)
		var w_mat := GameConstants.make_simple_material(Color(accent_color.r, accent_color.g, accent_color.b, 0.55), 1.4, 0.3, true)
		wall.material_override = w_mat
		_visual_root.add_child(wall)
		return

	if zone_kind == ZoneKind.DEATH:
		var body := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.2
		cone.bottom_radius = 1.05
		cone.height = 3.6
		body.mesh = cone
		body.position = Vector3(0.0, 2.1, 0.0)
		var d_mat := GameConstants.make_simple_material(Color(0.18, 0.05, 0.14, 0.9), 1.8, 0.3, true)
		body.material_override = d_mat
		_visual_root.add_child(body)
		var halo := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.55
		sp.height = 1.1
		halo.mesh = sp
		halo.position = Vector3(0.0, 4.1, 0.0)
		halo.material_override = GameConstants.make_simple_material(accent_color, 2.6, 0.1)
		_visual_root.add_child(halo)
		return

	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius - 0.35, 0.5)
	torus.outer_radius = maxf(radius, 0.85)
	torus.rings = 32
	torus.ring_segments = 6
	_ring_mesh.mesh = torus
	_ring_mesh.position = Vector3(0.0, 0.12, 0.0)
	_ring_mesh.scale = Vector3(1.0, 0.18, 1.0)
	var r_mat := GameConstants.make_simple_material(Color(accent_color.r, accent_color.g, accent_color.b, 0.65), 1.5, 0.3, true)
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mesh.material_override = r_mat
	_visual_root.add_child(_ring_mesh)

	if zone_kind == ZoneKind.VOLCANO:
		var cone_v := MeshInstance3D.new()
		var vmesh := CylinderMesh.new()
		vmesh.top_radius = 1.6
		vmesh.bottom_radius = 5.0
		vmesh.height = 4.2
		cone_v.mesh = vmesh
		cone_v.position = Vector3(0.0, 2.1, 0.0)
		cone_v.material_override = GameConstants.make_simple_material(Color(0.32, 0.16, 0.10), 0.4, 0.88)
		_visual_root.add_child(cone_v)
	elif zone_kind == ZoneKind.TORNADO:
		var funnel := MeshInstance3D.new()
		var fmesh := CylinderMesh.new()
		fmesh.top_radius = 3.2
		fmesh.bottom_radius = 0.6
		fmesh.height = 8.5
		funnel.mesh = fmesh
		funnel.position = Vector3(0.0, 4.25, 0.0)
		funnel.material_override = GameConstants.make_simple_material(Color(accent_color.r, accent_color.g, accent_color.b, 0.45), 1.6, 0.3, true)
		_visual_root.add_child(funnel)
	elif zone_kind == ZoneKind.RIFT:
		var pillar := MeshInstance3D.new()
		var pmesh := CylinderMesh.new()
		pmesh.top_radius = 1.4
		pmesh.bottom_radius = 0.5
		pmesh.height = 5.0
		pillar.mesh = pmesh
		pillar.position = Vector3(0.0, 2.5, 0.0)
		pillar.material_override = GameConstants.make_simple_material(Color(accent_color.r, accent_color.g, accent_color.b, 0.55), 2.2, 0.2, true)
		_visual_root.add_child(pillar)
