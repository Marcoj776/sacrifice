class_name SoulOrb
extends Node3D

@export var dropped_team: int = GameConstants.Team.NEUTRAL

var is_harvestable: bool = true
var _orb_pivot: Node3D
var _halo: MeshInstance3D
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group("souls")
	_pulse_time = randf() * TAU
	_build_visuals()


func _process(delta: float) -> void:
	if not is_harvestable:
		return
	_pulse_time += delta
	if _orb_pivot != null:
		_orb_pivot.position.y = 1.05 + sin(_pulse_time * 3.2) * 0.22
	if _halo != null:
		_halo.rotation.y += delta * 2.0


func _build_visuals() -> void:
	_orb_pivot = Node3D.new()
	_orb_pivot.position = Vector3(0.0, 1.05, 0.0)
	add_child(_orb_pivot)

	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	sphere.radial_segments = 14
	sphere.rings = 10
	orb.mesh = sphere
	var orb_mat := GameConstants.make_simple_material(GameConstants.COLOR_SOUL, 2.1, 0.15)
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = orb_mat
	_orb_pivot.add_child(orb)

	_halo = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.56
	torus.outer_radius = 0.68
	torus.rings = 18
	torus.ring_segments = 6
	_halo.mesh = torus
	_halo.rotation_degrees = Vector3(22.0, 0.0, 16.0)
	var halo_mat := GameConstants.make_simple_material(Color(1.0, 0.94, 0.55, 0.78), 1.6, 0.2, true)
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo.material_override = halo_mat
	_orb_pivot.add_child(_halo)

	var ground_glow := MeshInstance3D.new()
	var g_ring := TorusMesh.new()
	g_ring.inner_radius = 0.48
	g_ring.outer_radius = 0.72
	g_ring.rings = 18
	g_ring.ring_segments = 6
	ground_glow.mesh = g_ring
	ground_glow.position = Vector3(0.0, 0.08, 0.0)
	ground_glow.scale = Vector3(1.0, 0.16, 1.0)
	var g_mat := GameConstants.make_simple_material(Color(1.0, 0.84, 0.32, 0.55), 1.2, 0.3, true)
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground_glow.material_override = g_mat
	add_child(ground_glow)


func claim(harvester_pos: Vector3 = Vector3.ZERO) -> bool:
	if not is_harvestable:
		return false
	is_harvestable = false
	remove_from_group("souls")
	VfxBurst.spawn_sphere(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), GameConstants.COLOR_SOUL, 0.4, 1.35, 0.26)
	if harvester_pos != Vector3.ZERO:
		VfxBurst.spawn_beam(get_parent(), harvester_pos + Vector3(0.0, 1.6, 0.0), global_position + Vector3(0.0, 1.0, 0.0), GameConstants.COLOR_SOUL, 0.14, 0.32)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.05, 0.18)
	tween.tween_callback(queue_free)
	return true
