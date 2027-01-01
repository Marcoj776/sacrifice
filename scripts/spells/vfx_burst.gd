class_name VfxBurst
extends Node3D


static func spawn_sphere(
	parent: Node,
	world_pos: Vector3,
	color: Color,
	start_radius: float = 0.3,
	end_radius: float = 1.6,
	duration: float = 0.28
) -> void:
	if parent == null:
		return
	var node := VfxBurst.new()
	parent.add_child(node)
	node.global_position = world_pos

	var mesh_instance := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = start_radius
	sphere.height = start_radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 8
	mesh_instance.mesh = sphere

	var mat := GameConstants.make_simple_material(Color(color.r, color.g, color.b, 0.85), 1.8, 0.2, true)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_instance.material_override = mat
	node.add_child(mesh_instance)

	var scale_target: float = maxf(end_radius / maxf(start_radius, 0.05), 0.1)
	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3.ONE * scale_target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(node.queue_free)


static func spawn_ring(
	parent: Node,
	world_pos: Vector3,
	color: Color,
	start_radius: float = 0.5,
	end_radius: float = 3.5,
	duration: float = 0.4
) -> void:
	if parent == null:
		return
	var node := VfxBurst.new()
	parent.add_child(node)
	node.global_position = Vector3(world_pos.x, 0.12, world_pos.z)

	var mesh_instance := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.78
	torus.outer_radius = 1.0
	torus.rings = 20
	torus.ring_segments = 8
	mesh_instance.mesh = torus
	mesh_instance.scale = Vector3(start_radius, 0.25, start_radius)

	var mat := GameConstants.make_simple_material(Color(color.r, color.g, color.b, 0.9), 2.0, 0.2, true)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_instance.material_override = mat
	node.add_child(mesh_instance)

	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3(end_radius, 0.18, end_radius), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(node.queue_free)


static func spawn_beam(
	parent: Node,
	from_pos: Vector3,
	to_pos: Vector3,
	color: Color,
	radius: float = 0.14,
	duration: float = 0.3
) -> void:
	if parent == null:
		return
	var dist: float = from_pos.distance_to(to_pos)
	if dist < 0.05:
		return

	var node := VfxBurst.new()
	parent.add_child(node)
	var mid: Vector3 = (from_pos + to_pos) * 0.5
	node.global_position = mid
	node.look_at(to_pos, Vector3.UP)

	var mesh_instance := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = dist
	cyl.radial_segments = 8
	mesh_instance.mesh = cyl
	mesh_instance.rotation_degrees = Vector3(90.0, 0.0, 0.0)

	var mat := GameConstants.make_simple_material(Color(color.r, color.g, color.b, 0.92), 2.4, 0.1, true)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_instance.material_override = mat
	node.add_child(mesh_instance)

	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3(0.15, 1.0, 0.15), duration)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(node.queue_free)
