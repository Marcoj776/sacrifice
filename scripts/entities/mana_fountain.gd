class_name ManaFountain
extends Node3D

signal owner_changed(new_team: int, previous_team: int)
signal health_changed(current_hp: float, max_hp: float)
signal manalith_destroyed(previous_team: int)

var owner_team: int = GameConstants.Team.NEUTRAL
var team: int = GameConstants.Team.NEUTRAL
# -1.0 = Enemy Manalith, 0.0 = Neutral Exposed Fountain, +1.0 = Player Manalith
var capture_progress: float = 0.0
var max_hp: float = GameConstants.MANALITH_MAX_HP
var hp: float = 0.0
var is_destroyed: bool = true

var game_manager: Node = null

var _prism: MeshInstance3D
var _prism_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _progress_ring: MeshInstance3D
var _spire_root: Node3D
var _spire_crystal_mat: StandardMaterial3D
var _hp_bar_root: Node3D
var _hp_fill: MeshInstance3D
var _pulse_time: float = 0.0


func _ready() -> void:
	_build_visuals()
	_refresh_visuals()


func _process(delta: float) -> void:
	_pulse_time += delta
	if _prism != null:
		_prism.rotation.y += delta * (2.1 if is_constructed() else 1.2)
		_prism.position.y = (2.8 if is_constructed() else 2.2) + sin(_pulse_time * 3.0) * 0.18
	if _hp_bar_root != null and _hp_bar_root.visible:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_hp_bar_root.look_at(cam.global_position, Vector3.UP)

	if _poison_timer > 0.0 and is_constructed():
		_poison_timer = maxf(_poison_timer - delta, 0.0)
		take_damage(_poison_dps * delta, "direct_spell", false)

	_update_capture(delta)


func is_constructed() -> bool:
	return owner_team != GameConstants.Team.NEUTRAL


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 2.2, 0.0)


func set_owner_team(new_team: int) -> void:
	var prev_owner: int = owner_team
	owner_team = new_team
	team = new_team
	if new_team == GameConstants.Team.PLAYER:
		capture_progress = 1.0
		hp = max_hp
		is_destroyed = false
	elif new_team == GameConstants.Team.ENEMY:
		capture_progress = -1.0
		hp = max_hp
		is_destroyed = false
	else:
		capture_progress = 0.0
		hp = 0.0
		is_destroyed = true

	_refresh_visuals()
	_update_hp_bar()
	if owner_team != prev_owner:
		if get_parent() != null:
			VfxBurst.spawn_ring(get_parent(), global_position, _get_owner_color(), 1.0, GameConstants.MANALITH_MANA_RADIUS, 0.5)
		owner_changed.emit(owner_team, prev_owner)


var _poison_timer: float = 0.0
var _poison_dps: float = 0.0


func apply_poison(dps: float, dur: float) -> void:
	if not is_constructed():
		return
	_poison_dps = maxf(_poison_dps, dps)
	_poison_timer = maxf(_poison_timer, dur)


func take_damage(amount: float, _damage_type: String = "melee", _is_lightning: bool = false) -> float:
	if not is_constructed() or is_destroyed or amount <= 0.0:
		return 0.0
	var actual: float = minf(hp, amount)
	hp = maxf(hp - amount, 0.0)
	_update_hp_bar()
	health_changed.emit(hp, max_hp)

	if _spire_crystal_mat != null:
		_spire_crystal_mat.emission_energy_multiplier = 3.2
		var tween := create_tween()
		tween.tween_property(_spire_crystal_mat, "emission_energy_multiplier", 1.5, 0.16)

	if hp <= 0.0:
		var prev_team: int = owner_team
		owner_team = GameConstants.Team.NEUTRAL
		team = GameConstants.Team.NEUTRAL
		capture_progress = 0.0
		is_destroyed = true
		_poison_timer = 0.0
		_refresh_visuals()
		_update_hp_bar()
		if get_parent() != null:
			VfxBurst.spawn_sphere(get_parent(), get_hit_center(), GameConstants.team_color(prev_team), 0.8, 5.2, 0.5)
			VfxBurst.spawn_ring(get_parent(), global_position, GameConstants.COLOR_MANA, 1.0, GameConstants.FOUNTAIN_MANA_RADIUS, 0.55)
		manalith_destroyed.emit(prev_team)
		owner_changed.emit(GameConstants.Team.NEUTRAL, prev_team)
	return actual


func _build_visuals() -> void:
	var stone_dark := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_DARK, 0.0, 0.9)
	var stone_light := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_LIGHT, 0.0, 0.8)

	# Low exposed geyser plinth
	var plinth := MeshInstance3D.new()
	var plinth_cyl := CylinderMesh.new()
	plinth_cyl.top_radius = 1.0
	plinth_cyl.bottom_radius = 1.35
	plinth_cyl.height = 1.15
	plinth_cyl.radial_segments = 6
	plinth.mesh = plinth_cyl
	plinth.position = Vector3(0.0, 0.58, 0.0)
	plinth.material_override = stone_dark
	add_child(plinth)

	var cap := MeshInstance3D.new()
	var cap_box := CylinderMesh.new()
	cap_box.top_radius = 0.65
	cap_box.bottom_radius = 0.95
	cap_box.height = 0.4
	cap_box.radial_segments = 6
	cap.mesh = cap_box
	cap.position = Vector3(0.0, 1.3, 0.0)
	cap.material_override = stone_light
	add_child(cap)

	_prism = MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.62, 0.96, 0.62)
	_prism.mesh = pmesh
	_prism.position = Vector3(0.0, 2.2, 0.0)
	_prism.rotation_degrees = Vector3(30.0, 45.0, 20.0)
	_prism_mat = GameConstants.make_simple_material(GameConstants.COLOR_MANA, 1.4, 0.2)
	_prism.material_override = _prism_mat
	add_child(_prism)

	# Constructed Manalith obelisk spire (visible only when owned)
	_spire_root = Node3D.new()
	_spire_root.visible = false
	add_child(_spire_root)

	for i in range(3):
		var ang := float(i) * (TAU / 3.0)
		var shard := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.38, 3.2, 0.38)
		shard.mesh = sbox
		shard.position = Vector3(cos(ang) * 1.15, 1.85, sin(ang) * 1.15)
		shard.rotation_degrees = Vector3(0.0, -rad_to_deg(ang), 8.0)
		shard.material_override = stone_light
		_spire_root.add_child(shard)

	var crown := MeshInstance3D.new()
	var cmesh := CylinderMesh.new()
	cmesh.top_radius = 0.08
	cmesh.bottom_radius = 0.72
	cmesh.height = 1.65
	cmesh.radial_segments = 6
	crown.mesh = cmesh
	crown.position = Vector3(0.0, 4.35, 0.0)
	_spire_crystal_mat = GameConstants.make_simple_material(GameConstants.COLOR_PLAYER_BRIGHT, 1.5, 0.18)
	crown.material_override = _spire_crystal_mat
	_spire_root.add_child(crown)

	# Outer mana aura ring (scales between exposed & manalith radii)
	_ring = MeshInstance3D.new()
	var outer_torus := TorusMesh.new()
	outer_torus.inner_radius = GameConstants.FOUNTAIN_MANA_RADIUS - 0.3
	outer_torus.outer_radius = GameConstants.FOUNTAIN_MANA_RADIUS
	outer_torus.rings = 32
	outer_torus.ring_segments = 6
	_ring.mesh = outer_torus
	_ring.position = Vector3(0.0, 0.08, 0.0)
	_ring.scale = Vector3(1.0, 0.22, 1.0)
	_ring_mat = GameConstants.make_simple_material(Color(0.32, 0.92, 1.0, 0.65), 0.7, 0.4, true)
	_ring.material_override = _ring_mat
	add_child(_ring)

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

	# Overhead HP bar (visible when constructed and damaged)
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 5.75, 0.0)
	_hp_bar_root.visible = false
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(2.6, 0.28)
	bg.mesh = bg_quad
	var bg_mat := GameConstants.make_simple_material(Color(0.07, 0.08, 0.10, 0.88), 0.0, 1.0, true)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(2.44, 0.18)
	_hp_fill.mesh = fill_quad
	_hp_fill.position = Vector3(0.0, 0.0, 0.02)
	var fill_mat := GameConstants.make_simple_material(GameConstants.COLOR_PLAYER_BRIGHT, 1.0, 0.4)
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill.material_override = fill_mat
	_hp_bar_root.add_child(_hp_fill)


func _update_capture(delta: float) -> void:
	if game_manager == null:
		return
	var player_wiz: Node3D = game_manager.get("player_wizard")
	var enemy_wiz: Node3D = game_manager.get("enemy_wizard")

	var player_in: bool = false
	var enemy_in: bool = false

	# Only living, non-ghost wizards can construct or reclaim a Manalith
	if player_wiz != null and is_instance_valid(player_wiz) and player_wiz.get("is_dead") != true and player_wiz.get("is_ghost") != true:
		var dp: float = _horiz_dist(player_wiz.global_position, global_position)
		player_in = dp <= GameConstants.FOUNTAIN_CAPTURE_RADIUS
	if enemy_wiz != null and is_instance_valid(enemy_wiz) and enemy_wiz.get("is_dead") != true and enemy_wiz.get("is_ghost") != true:
		var de: float = _horiz_dist(enemy_wiz.global_position, global_position)
		enemy_in = de <= GameConstants.FOUNTAIN_CAPTURE_RADIUS

	var dir: float = 0.0
	if player_in and not enemy_in:
		dir = 1.0
	elif enemy_in and not player_in:
		dir = -1.0

	if dir != 0.0:
		capture_progress = clampf(capture_progress + dir * GameConstants.FOUNTAIN_CAPTURE_SPEED * delta, -1.0, 1.0)
		if capture_progress >= 1.0 and owner_team != GameConstants.Team.PLAYER:
			set_owner_team(GameConstants.Team.PLAYER)
		elif capture_progress <= -1.0 and owner_team != GameConstants.Team.ENEMY:
			set_owner_team(GameConstants.Team.ENEMY)
		elif absf(capture_progress) < 0.25 and owner_team != GameConstants.Team.NEUTRAL:
			set_owner_team(GameConstants.Team.NEUTRAL)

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


func _refresh_visuals() -> void:
	var c := _get_owner_color()
	if _prism_mat != null:
		_prism_mat.albedo_color = c
		_prism_mat.emission = c
	if _spire_crystal_mat != null:
		_spire_crystal_mat.albedo_color = c
		_spire_crystal_mat.emission = c
	if _ring_mat != null:
		_ring_mat.albedo_color = Color(c.r, c.g, c.b, 0.78 if is_constructed() else 0.55)
		_ring_mat.emission = c
	if _ring != null:
		var target_r: float = GameConstants.MANALITH_MANA_RADIUS if is_constructed() else GameConstants.FOUNTAIN_MANA_RADIUS
		var ratio: float = target_r / GameConstants.FOUNTAIN_MANA_RADIUS
		_ring.scale = Vector3(ratio, 0.22, ratio)
	if _spire_root != null:
		_spire_root.visible = is_constructed()
	if _hp_fill != null:
		var fm := _hp_fill.material_override as StandardMaterial3D
		if fm != null:
			fm.albedo_color = c
			fm.emission = c


func _update_hp_bar() -> void:
	if _hp_bar_root == null or _hp_fill == null:
		return
	var show_bar: bool = is_constructed() and hp < max_hp
	_hp_bar_root.visible = show_bar
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -1.22 * (1.0 - ratio)


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)
