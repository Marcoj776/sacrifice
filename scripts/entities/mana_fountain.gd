class_name ManaFountain
extends Node3D

signal owner_changed(new_team: int, previous_team: int)

var owner_team: int = GameConstants.Team.NEUTRAL
# -1.0 = Enemy owned, 0.0 = Neutral, +1.0 = Player owned
var capture_progress: float = 0.0

var game_manager: Node = null

var _prism: MeshInstance3D
var _prism_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _progress_ring: MeshInstance3D
var _pulse_time: float = 0.0


func _ready() -> void:
	_build_visuals()
	_refresh_colors()


func _process(delta: float) -> void:
	_pulse_time += delta
	if _prism != null:
		_prism.rotation.y += delta * 1.4
		_prism.position.y = 2.6 + sin(_pulse_time * 3.0) * 0.2

	_update_capture(delta)


func _build_visuals() -> void:
	var stone_dark := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_DARK, 0.0, 0.9)
	var stone_light := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.8)

	var plinth := MeshInstance3D.new()
	var plinth_cyl := CylinderMesh.new()
	plinth_cyl.top_radius = 1.0
	plinth_cyl.bottom_radius = 1.35
	plinth_cyl.height = 1.4
	plinth_cyl.radial_segments = 6
	plinth.mesh = plinth_cyl
	plinth.position = Vector3(0.0, 0.7, 0.0)
	plinth.material_override = stone_dark
	add_child(plinth)

	var cap := MeshInstance3D.new()
	var cap_box := CylinderMesh.new()
	cap_box.top_radius = 0.6
	cap_box.bottom_radius = 0.95
	cap_box.height = 0.45
	cap_box.radial_segments = 6
	cap.mesh = cap_box
	cap.position = Vector3(0.0, 1.55, 0.0)
	cap.material_override = stone_light
	add_child(cap)

	_prism = MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.68, 1.1, 0.68)
	_prism.mesh = pmesh
	_prism.position = Vector3(0.0, 2.6, 0.0)
	_prism.rotation_degrees = Vector3(30.0, 45.0, 20.0)
	_prism_mat = GameConstants.make_simple_material(GameConstants.COLOR_MANA, 1.4, 0.2)
	_prism.material_override = _prism_mat
	add_child(_prism)

	var outer_ring := MeshInstance3D.new()
	var outer_torus := TorusMesh.new()
	outer_torus.inner_radius = GameConstants.FOUNTAIN_CAPTURE_RADIUS - 0.35
	outer_torus.outer_radius = GameConstants.FOUNTAIN_CAPTURE_RADIUS
	outer_torus.rings = 32
	outer_torus.ring_segments = 6
	outer_ring.mesh = outer_torus
	outer_ring.position = Vector3(0.0, 0.08, 0.0)
	outer_ring.scale = Vector3(1.0, 0.22, 1.0)
	_ring_mat = GameConstants.make_simple_material(Color(0.68, 0.72, 0.78, 0.7), 0.7, 0.4, true)
	outer_ring.material_override = _ring_mat
	add_child(outer_ring)

	_progress_ring = MeshInstance3D.new()
	var p_torus := CylinderMesh.new()
	p_torus.top_radius = 1.9
	p_torus.bottom_radius = 1.9
	p_torus.height = 0.08
	p_torus.radial_segments = 24
	_progress_ring.mesh = p_torus
	_progress_ring.position = Vector3(0.0, 0.05, 0.0)
	var p_mat := GameConstants.make_simple_material(Color(0.32, 0.92, 1.0, 0.26), 0.8, 0.4, true)
	_progress_ring.material_override = p_mat
	add_child(_progress_ring)


func _update_capture(delta: float) -> void:
	if game_manager == null:
		return
	var player_wiz: Node3D = game_manager.get("player_wizard")
	var enemy_wiz: Node3D = game_manager.get("enemy_wizard")

	var player_in: bool = false
	var enemy_in: bool = false

	if player_wiz != null and is_instance_valid(player_wiz) and player_wiz.get("is_dead") != true:
		var dp: float = _horiz_dist(player_wiz.global_position, global_position)
		player_in = dp <= GameConstants.FOUNTAIN_CAPTURE_RADIUS
	if enemy_wiz != null and is_instance_valid(enemy_wiz) and enemy_wiz.get("is_dead") != true:
		var de: float = _horiz_dist(enemy_wiz.global_position, global_position)
		enemy_in = de <= GameConstants.FOUNTAIN_CAPTURE_RADIUS

	var dir: float = 0.0
	if player_in and not enemy_in:
		dir = 1.0
	elif enemy_in and not player_in:
		dir = -1.0

	if dir != 0.0:
		capture_progress = clampf(capture_progress + dir * GameConstants.FOUNTAIN_CAPTURE_SPEED * delta, -1.0, 1.0)
		var prev_owner: int = owner_team
		if capture_progress >= 1.0:
			owner_team = GameConstants.Team.PLAYER
		elif capture_progress <= -1.0:
			owner_team = GameConstants.Team.ENEMY
		elif absf(capture_progress) < 0.25:
			owner_team = GameConstants.Team.NEUTRAL

		if owner_team != prev_owner:
			_refresh_colors()
			VfxBurst.spawn_ring(get_parent(), global_position, _get_owner_color(), 1.0, GameConstants.FOUNTAIN_CAPTURE_RADIUS + 0.5, 0.5)
			owner_changed.emit(owner_team, prev_owner)

	if _progress_ring != null:
		var scale_f: float = lerpf(0.25, 1.0, absf(capture_progress))
		_progress_ring.scale = Vector3(scale_f, 1.0, scale_f)
		var pm := _progress_ring.material_override as StandardMaterial3D
		if pm != null:
			var col: Color = GameConstants.COLOR_PLAYER if capture_progress >= 0.0 else GameConstants.COLOR_ENEMY
			if absf(capture_progress) < 0.1:
				col = GameConstants.COLOR_MANA
			pm.albedo_color = Color(col.r, col.g, col.b, 0.28)
			pm.emission = col


func _get_owner_color() -> Color:
	match owner_team:
		GameConstants.Team.PLAYER:
			return GameConstants.COLOR_PLAYER_BRIGHT
		GameConstants.Team.ENEMY:
			return GameConstants.COLOR_ENEMY_BRIGHT
		_:
			return GameConstants.COLOR_MANA


func _refresh_colors() -> void:
	var c := _get_owner_color()
	if _prism_mat != null:
		_prism_mat.albedo_color = c
		_prism_mat.emission = c
	if _ring_mat != null:
		_ring_mat.albedo_color = Color(c.r, c.g, c.b, 0.78)
		_ring_mat.emission = c


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)
