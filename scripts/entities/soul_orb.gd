class_name SoulOrb
extends Node3D

@export var dropped_team: int = GameConstants.Team.NEUTRAL
@export var soul_count: int = 1
@export var source_unit_id: StringName = &""
@export var source_max_hp: float = 550.0

var original_owner_wizard: Node3D = null
var is_harvestable: bool = true
var is_being_converted: bool = false

var _orb_pivot: Node3D
var _halo: MeshInstance3D
var _corpse_mesh: MeshInstance3D
var _count_label: Label3D
var _pulse_time: float = 0.0


func _ready() -> void:
	if not is_being_converted:
		add_to_group("souls")
	_pulse_time = randf() * TAU
	_build_visuals()


func _process(delta: float) -> void:
	if not is_harvestable or is_being_converted:
		return
	_pulse_time += delta
	if _orb_pivot != null:
		_orb_pivot.position.y = 1.05 + sin(_pulse_time * 3.2) * 0.22
		if soul_count > 1:
			_orb_pivot.rotation.y += delta * 0.85
	if _halo != null:
		_halo.rotation.y += delta * 2.0


func is_blue_for(team: int) -> bool:
	return dropped_team == GameConstants.Team.NEUTRAL or dropped_team == team


func is_red_for(team: int) -> bool:
	return dropped_team != GameConstants.Team.NEUTRAL and dropped_team != team


func get_display_color() -> Color:
	return GameConstants.COLOR_RED_SOUL if is_red_for(GameConstants.Team.PLAYER) else GameConstants.COLOR_BLUE_SOUL


func get_halo_color() -> Color:
	return GameConstants.COLOR_RED_SOUL_HALO if is_red_for(GameConstants.Team.PLAYER) else GameConstants.COLOR_BLUE_SOUL_HALO


func _build_visuals() -> void:
	var main_col: Color = get_display_color()
	var halo_col: Color = get_halo_color()

	_orb_pivot = Node3D.new()
	_orb_pivot.position = Vector3(0.0, 1.05, 0.0)
	add_child(_orb_pivot)

	var orb_mat := GameConstants.make_simple_material(main_col, 2.2, 0.15)
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var count: int = maxi(soul_count, 1)
	if count == 1:
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.40
		sphere.height = 0.80
		sphere.radial_segments = 14
		sphere.rings = 10
		orb.mesh = sphere
		orb.material_override = orb_mat
		_orb_pivot.add_child(orb)
	else:
		var orb_r: float = 0.27 if count <= 3 else 0.24
		var ring_r: float = 0.42 if count == 2 else 0.52
		for i in range(count):
			var ang: float = float(i) * (TAU / float(count))
			var sub_orb := MeshInstance3D.new()
			var sub_sphere := SphereMesh.new()
			sub_sphere.radius = orb_r
			sub_sphere.height = orb_r * 2.0
			sub_sphere.radial_segments = 10
			sub_sphere.rings = 8
			sub_orb.mesh = sub_sphere
			sub_orb.position = Vector3(cos(ang) * ring_r, 0.0, sin(ang) * ring_r)
			sub_orb.material_override = orb_mat
			_orb_pivot.add_child(sub_orb)

	_halo = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.56 if count == 1 else 0.72
	torus.outer_radius = 0.68 if count == 1 else 0.84
	torus.rings = 18
	torus.ring_segments = 6
	_halo.mesh = torus
	_halo.rotation_degrees = Vector3(22.0, 0.0, 16.0)
	var halo_mat := GameConstants.make_simple_material(halo_col, 1.6, 0.2, true)
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo.material_override = halo_mat
	_orb_pivot.add_child(_halo)

	var ground_glow := MeshInstance3D.new()
	var g_ring := TorusMesh.new()
	g_ring.inner_radius = 0.48 if count == 1 else 0.68
	g_ring.outer_radius = 0.74 if count == 1 else 0.94
	g_ring.rings = 18
	g_ring.ring_segments = 6
	ground_glow.mesh = g_ring
	ground_glow.position = Vector3(0.0, 0.08, 0.0)
	ground_glow.scale = Vector3(1.0, 0.16, 1.0)
	var g_mat := GameConstants.make_simple_material(Color(main_col.r, main_col.g, main_col.b, 0.55), 1.2, 0.3, true)
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground_glow.material_override = g_mat
	add_child(ground_glow)

	# Show fallen corpse marker under Red Souls (or any non-neutral corpse-bound soul)
	if dropped_team != GameConstants.Team.NEUTRAL and source_unit_id != &"":
		_corpse_mesh = MeshInstance3D.new()
		var c_box := BoxMesh.new()
		c_box.size = Vector3(1.05, 0.24, 1.45)
		_corpse_mesh.mesh = c_box
		_corpse_mesh.position = Vector3(0.0, 0.12, 0.0)
		var c_col: Color = GameConstants.team_color(dropped_team).darkened(0.55)
		_corpse_mesh.material_override = GameConstants.make_simple_material(c_col, 0.0, 0.92)
		add_child(_corpse_mesh)

	if count > 1:
		_count_label = Label3D.new()
		_count_label.text = "x%d" % count
		_count_label.font_size = 38
		_count_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_count_label.modulate = main_col.lightened(0.35)
		_count_label.outline_modulate = Color(0.04, 0.05, 0.08, 0.95)
		_count_label.outline_size = 8
		_count_label.position = Vector3(0.0, 2.05, 0.0)
		add_child(_count_label)


func begin_conversion() -> bool:
	if not is_harvestable or is_being_converted:
		return false
	is_being_converted = true
	is_harvestable = false
	visible = false
	if is_in_group("souls"):
		remove_from_group("souls")
	return true


func restore_from_failed_conversion(at_pos: Vector3 = Vector3.INF) -> void:
	if at_pos != Vector3.INF:
		global_position = Vector3(at_pos.x, 0.0, at_pos.z)
	is_being_converted = false
	is_harvestable = true
	visible = true
	scale = Vector3.ONE
	if not is_in_group("souls"):
		add_to_group("souls")
	if get_parent() != null:
		VfxBurst.spawn_ring(get_parent(), global_position, get_display_color(), 0.4, 2.2, 0.38)


func consume_for_conversion() -> void:
	is_being_converted = false
	is_harvestable = false
	if is_in_group("souls"):
		remove_from_group("souls")
	queue_free()


func claim(harvester_pos: Vector3 = Vector3.ZERO, claiming_team: int = GameConstants.Team.NEUTRAL) -> bool:
	if not is_harvestable or is_being_converted:
		return false
	if claiming_team != GameConstants.Team.NEUTRAL and not is_blue_for(claiming_team):
		return false
	is_harvestable = false
	if is_in_group("souls"):
		remove_from_group("souls")
	var vfx_col: Color = get_display_color()
	if get_parent() != null:
		VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), vfx_col, 0.4, 1.45, 0.26)
		if harvester_pos != Vector3.ZERO:
			VfxBurst.spawn_beam(get_parent(), harvester_pos + Vector3(0.0, 1.6, 0.0), global_position + Vector3(0.0, 1.0, 0.0), vfx_col, 0.14, 0.32)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.05, 0.18)
	tween.tween_callback(queue_free)
	return true
