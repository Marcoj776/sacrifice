class_name Altar
extends StaticBody3D

signal health_changed(current_hp: float, max_hp: float)
signal destroyed(team: int)

@export var team: int = GameConstants.Team.PLAYER
@export var max_hp: float = GameConstants.ALTAR_MAX_HP

var hp: float = GameConstants.ALTAR_MAX_HP
var is_destroyed: bool = false
var active_ritual_doctor: Node3D = null

var _crystal_pivot: Node3D
var _crystal_mat: StandardMaterial3D
var _hp_fill: MeshInstance3D
var _hp_fill_mat: StandardMaterial3D
var _hp_bar_root: Node3D
var _pulse_time: float = 0.0


func _ready() -> void:
	hp = max_hp
	collision_layer = GameConstants.team_layer(team) | GameConstants.LAYER_WORLD
	collision_mask = 0
	_build_collision()
	_build_visuals()
	_update_hp_bar()


func _process(delta: float) -> void:
	_pulse_time += delta
	if _crystal_pivot != null and not is_destroyed:
		_crystal_pivot.rotation.y += delta * 1.15
		_crystal_pivot.position.y = 4.2 + sin(_pulse_time * 2.4) * 0.25
	if _hp_bar_root != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_hp_bar_root.look_at(cam.global_position, Vector3.UP)


func _build_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cyl := CylinderShape3D.new()
		cyl.radius = 2.4
		cyl.height = 5.0
		col.shape = cyl
		col.position = Vector3(0.0, 2.5, 0.0)
		add_child(col)


func _build_visuals() -> void:
	var accent := GameConstants.team_color(team)
	var stone_dark := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_DARK, 0.0, 0.9)
	var stone_mid := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_MID, 0.0, 0.85)
	var accent_mat := GameConstants.make_simple_material(accent, 0.55, 0.4)

	# Tiered greybox stone dais
	var base_mesh := MeshInstance3D.new()
	var base_box := CylinderMesh.new()
	base_box.top_radius = 2.9
	base_box.bottom_radius = 3.3
	base_box.height = 0.6
	base_box.radial_segments = 8
	base_mesh.mesh = base_box
	base_mesh.position = Vector3(0.0, 0.3, 0.0)
	base_mesh.material_override = stone_dark
	add_child(base_mesh)

	var mid_mesh := MeshInstance3D.new()
	var mid_cyl := CylinderMesh.new()
	mid_cyl.top_radius = 2.0
	mid_cyl.bottom_radius = 2.3
	mid_cyl.height = 0.8
	mid_cyl.radial_segments = 8
	mid_mesh.mesh = mid_cyl
	mid_mesh.position = Vector3(0.0, 1.0, 0.0)
	mid_mesh.material_override = stone_mid
	add_child(mid_mesh)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.55
	torus.outer_radius = 2.95
	torus.rings = 24
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.64, 0.0)
	ring.material_override = accent_mat
	add_child(ring)

	# Subtle mana recharge zone ring around the Altar
	var mana_ring := MeshInstance3D.new()
	var mana_torus := TorusMesh.new()
	mana_torus.inner_radius = GameConstants.ALTAR_MANA_RADIUS - 0.22
	mana_torus.outer_radius = GameConstants.ALTAR_MANA_RADIUS
	mana_torus.rings = 36
	mana_torus.ring_segments = 6
	mana_ring.mesh = mana_torus
	mana_ring.position = Vector3(0.0, 0.07, 0.0)
	mana_ring.scale = Vector3(1.0, 0.16, 1.0)
	var mana_ring_mat := GameConstants.make_simple_material(Color(accent.r, accent.g, accent.b, 0.34), 0.5, 0.4, true)
	mana_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mana_ring.material_override = mana_ring_mat
	add_child(mana_ring)

	# Corner greybox monolith pillars
	for i in range(4):
		var angle := PI * 0.25 + float(i) * PI * 0.5
		var pillar := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.65, 2.8, 0.65)
		pillar.mesh = pbox
		pillar.position = Vector3(cos(angle) * 2.1, 1.9, sin(angle) * 2.1)
		pillar.material_override = stone_mid
		add_child(pillar)

	# Floating crystal core
	_crystal_pivot = Node3D.new()
	_crystal_pivot.position = Vector3(0.0, 4.2, 0.0)
	add_child(_crystal_pivot)

	var crystal := MeshInstance3D.new()
	var prism := BoxMesh.new()
	prism.size = Vector3(1.15, 1.8, 1.15)
	crystal.mesh = prism
	crystal.rotation_degrees = Vector3(25.0, 45.0, 25.0)
	_crystal_mat = GameConstants.make_simple_material(accent, 1.6, 0.2)
	crystal.material_override = _crystal_mat
	_crystal_pivot.add_child(crystal)

	# Simple world-space 3D HP bar
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 6.2, 0.0)
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(4.2, 0.42)
	bg.mesh = bg_quad
	var bg_mat := GameConstants.make_simple_material(Color(0.08, 0.09, 0.12, 0.9), 0.0, 1.0, true)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(4.0, 0.28)
	_hp_fill.mesh = fill_quad
	_hp_fill.position = Vector3(0.0, 0.0, 0.02)
	_hp_fill_mat = GameConstants.make_simple_material(accent, 1.0, 0.5)
	_hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill.material_override = _hp_fill_mat
	_hp_bar_root.add_child(_hp_fill)


func take_damage(amount: float, _damage_type: String = "melee", _is_lightning: bool = false) -> float:
	if is_destroyed or amount <= 0.0:
		return 0.0
	var actual: float = minf(hp, amount)
	hp = maxf(hp - amount, 0.0)
	_update_hp_bar()
	health_changed.emit(hp, max_hp)

	# Brief flash
	if _crystal_mat != null:
		_crystal_mat.emission_energy_multiplier = 3.6
		var tween := create_tween()
		tween.tween_property(_crystal_mat, "emission_energy_multiplier", 1.6, 0.16)

	if hp <= 0.0:
		is_destroyed = true
		VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 3.0, 0.0), GameConstants.team_color(team), 1.0, 8.5, 0.65)
		VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.team_color(team), 1.5, 11.0, 0.7)
		if _crystal_pivot != null:
			_crystal_pivot.visible = false
		destroyed.emit(team)
	return actual


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 2.2, 0.0)


func _update_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -2.0 * (1.0 - ratio)
	_hp_fill.visible = ratio > 0.0
