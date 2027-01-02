class_name GameManager
extends Node3D

signal match_state_changed(state: int)
signal god_changed(player_god: StringName, enemy_god: StringName)
signal objectives_changed(player_fountains: int, total_fountains: int, player_altar_hp: float, enemy_altar_hp: float, altar_max_hp: float)
signal status_message(text: String)

const ALTAR_SCENE := preload("res://scenes/entities/altar.tscn")
const FOUNTAIN_SCENE := preload("res://scenes/entities/mana_fountain.tscn")
const SOUL_SCENE := preload("res://scenes/entities/soul.tscn")
const CREATURE_SCENE := preload("res://scenes/entities/creature.tscn")
const SAC_DOCTOR_SCENE := preload("res://scenes/entities/sac_doctor.tscn")
const WIZARD_SCENE := preload("res://scenes/entities/wizard.tscn")
const ENEMY_WIZARD_SCENE := preload("res://scenes/entities/enemy_wizard.tscn")
const BOLT_SCENE := preload("res://scenes/spells/arcane_bolt.tscn")
const FIREBALL_SCENE := preload("res://scenes/spells/fireball.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const ARENA_GRID_SHADER := preload("res://shaders/arena_grid.gdshader")

var match_state: int = GameConstants.MatchState.SELECT_GOD
var player_god: StringName = &""
var enemy_god: StringName = &""
var player_wizard: WizardController = null
var enemy_wizard: EnemyWizardAI = null
var player_altar: Altar = null
var enemy_altar: Altar = null
var fountains: Array[ManaFountain] = []
var hud: HudController = null

var _world_root: Node3D
var _entities_root: Node3D
var _projectiles_root: Node3D
var _menu_camera: Camera3D
var _environment: Environment = null
var _spawn_counter: int = 0


func _ready() -> void:
	_world_root = Node3D.new()
	_world_root.name = "World"
	add_child(_world_root)

	_entities_root = Node3D.new()
	_entities_root.name = "Entities"
	add_child(_entities_root)

	_projectiles_root = Node3D.new()
	_projectiles_root.name = "Projectiles"
	add_child(_projectiles_root)

	_build_environment_and_arena()
	_setup_menu_camera()
	_setup_hud()
	open_god_selection()


func _setup_menu_camera() -> void:
	_menu_camera = Camera3D.new()
	_menu_camera.name = "MenuOverviewCamera"
	_menu_camera.position = Vector3(0.0, 44.0, 66.0)
	_menu_camera.rotation_degrees = Vector3(-34.0, 0.0, 0.0)
	_menu_camera.fov = 58.0
	_world_root.add_child(_menu_camera)


func set_strategic_view_environment(enabled: bool) -> void:
	if _environment == null:
		return
	_environment.fog_density = GameConstants.STRATEGIC_FOG_DENSITY if enabled else GameConstants.DEFAULT_FOG_DENSITY


func _build_environment_and_arena() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.16, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.88)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.16, 0.19, 0.26)
	env.fog_density = GameConstants.DEFAULT_FOG_DENSITY
	_environment = env

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_world_root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.light_energy = 1.35
	sun.shadow_enabled = false
	_world_root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-28.0, 148.0, 0.0)
	fill.light_color = Color(0.62, 0.74, 0.96)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	_world_root.add_child(fill)

	var floor_body := StaticBody3D.new()
	floor_body.name = "ArenaFloor"
	floor_body.collision_layer = GameConstants.LAYER_WORLD
	floor_body.collision_mask = 0
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(GameConstants.ARENA_SIZE, 1.0, GameConstants.ARENA_SIZE)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(GameConstants.ARENA_SIZE, GameConstants.ARENA_SIZE)
	floor_mesh.mesh = plane
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = ARENA_GRID_SHADER
	floor_mat.set_shader_parameter("arena_half_extent", GameConstants.ARENA_HALF_EXTENT)
	floor_mesh.material_override = floor_mat
	floor_body.add_child(floor_mesh)
	_world_root.add_child(floor_body)

	var wall_mat := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_DARK, 0.0, 0.92)
	var half: float = GameConstants.ARENA_HALF_EXTENT + 1.0
	var wall_defs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 1.5, -half), "size": Vector3(GameConstants.ARENA_SIZE, 3.0, 2.0)},
		{"pos": Vector3(0.0, 1.5, half), "size": Vector3(GameConstants.ARENA_SIZE, 3.0, 2.0)},
		{"pos": Vector3(-half, 1.5, 0.0), "size": Vector3(2.0, 3.0, GameConstants.ARENA_SIZE)},
		{"pos": Vector3(half, 1.5, 0.0), "size": Vector3(2.0, 3.0, GameConstants.ARENA_SIZE)},
	]
	for w in wall_defs:
		var wall_body := StaticBody3D.new()
		wall_body.collision_layer = GameConstants.LAYER_WORLD
		wall_body.collision_mask = 0
		wall_body.position = w["pos"]
		var w_col := CollisionShape3D.new()
		var w_shape := BoxShape3D.new()
		w_shape.size = w["size"]
		w_col.shape = w_shape
		wall_body.add_child(w_col)
		var w_mesh := MeshInstance3D.new()
		var w_box := BoxMesh.new()
		w_box.size = w["size"]
		w_mesh.mesh = w_box
		w_mesh.material_override = wall_mat
		wall_body.add_child(w_mesh)
		_world_root.add_child(wall_body)

	var pillar_mat := GameConstants.make_simple_material(GameConstants.COLOR_GREYBOX_MID, 0.0, 0.85)
	var pillar_positions: Array[Vector3] = [
		Vector3(-18.0, 2.2, 32.0),
		Vector3(18.0, 2.2, 32.0),
		Vector3(-18.0, 2.2, -32.0),
		Vector3(18.0, 2.2, -32.0),
		Vector3(-46.0, 2.2, 28.0),
		Vector3(46.0, 2.2, 28.0),
		Vector3(-46.0, 2.2, -28.0),
		Vector3(46.0, 2.2, -28.0),
	]
	for p_pos in pillar_positions:
		var p_body := StaticBody3D.new()
		p_body.collision_layer = GameConstants.LAYER_WORLD
		p_body.collision_mask = 0
		p_body.position = p_pos
		var p_col := CollisionShape3D.new()
		var p_shape := BoxShape3D.new()
		p_shape.size = Vector3(2.6, 4.4, 2.6)
		p_col.shape = p_shape
		p_body.add_child(p_col)
		var p_mesh := MeshInstance3D.new()
		var p_box := BoxMesh.new()
		p_box.size = Vector3(2.6, 4.4, 2.6)
		p_mesh.mesh = p_box
		p_mesh.material_override = pillar_mat
		p_body.add_child(p_mesh)
		_world_root.add_child(p_body)


func _setup_hud() -> void:
	hud = HUD_SCENE.instantiate() as HudController
	add_child(hud)
	hud.connect_game_manager(self)


func open_god_selection() -> void:
	match_state = GameConstants.MatchState.SELECT_GOD
	for child in _entities_root.get_children():
		child.queue_free()
	for child in _projectiles_root.get_children():
		child.queue_free()
	fountains.clear()
	player_wizard = null
	enemy_wizard = null
	player_altar = null
	enemy_altar = null
	if _menu_camera != null:
		_menu_camera.current = true
	set_strategic_view_environment(false)
	match_state_changed.emit(match_state)


func select_god(chosen_god: StringName, custom_enemy_god: StringName = &"") -> void:
	if not GameConstants.PLAYABLE_GODS.has(chosen_god):
		return
	player_god = chosen_god
	if custom_enemy_god != &"" and GameConstants.PLAYABLE_GODS.has(custom_enemy_god) and custom_enemy_god != chosen_god:
		enemy_god = custom_enemy_god
	else:
		enemy_god = GameConstants.rival_god_for(chosen_god)
	god_changed.emit(player_god, enemy_god)
	_setup_match()


func _setup_match() -> void:
	if player_god == &"":
		open_god_selection()
		return
	match_state = GameConstants.MatchState.PLAYING
	_spawn_counter = 0
	set_strategic_view_environment(false)

	for child in _entities_root.get_children():
		child.queue_free()
	for child in _projectiles_root.get_children():
		child.queue_free()
	fountains.clear()

	# Spawn Altars
	player_altar = ALTAR_SCENE.instantiate() as Altar
	player_altar.team = GameConstants.Team.PLAYER
	player_altar.position = Vector3(0.0, 0.0, 60.0)
	_entities_root.add_child(player_altar)
	player_altar.health_changed.connect(_on_altar_health_changed)
	player_altar.destroyed.connect(_on_altar_destroyed)

	enemy_altar = ALTAR_SCENE.instantiate() as Altar
	enemy_altar.team = GameConstants.Team.ENEMY
	enemy_altar.position = Vector3(0.0, 0.0, -60.0)
	_entities_root.add_child(enemy_altar)
	enemy_altar.health_changed.connect(_on_altar_health_changed)
	enemy_altar.destroyed.connect(_on_altar_destroyed)

	# Spawn 3 neutral Exposed Mana Fountains symmetrically across midfield
	var fountain_positions: Array[Vector3] = [
		Vector3(-36.0, 0.0, 0.0),
		Vector3(36.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 0.0),
	]
	for f_pos in fountain_positions:
		var fountain := FOUNTAIN_SCENE.instantiate() as ManaFountain
		fountain.position = f_pos
		fountain.game_manager = self
		_entities_root.add_child(fountain)
		fountain.owner_changed.connect(_on_fountain_owner_changed)
		fountain.manalith_destroyed.connect(_on_manalith_destroyed)
		fountains.append(fountain)

	# Spawn 14 symmetrical neutral Soul Orbs across player side, midfield, and enemy side
	var soul_positions: Array[Vector3] = [
		Vector3(0.0, 0.0, 36.0),
		Vector3(-14.0, 0.0, 32.0),
		Vector3(14.0, 0.0, 32.0),
		Vector3(-28.0, 0.0, 18.0),
		Vector3(28.0, 0.0, 18.0),
		Vector3(-18.0, 0.0, 0.0),
		Vector3(18.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 12.0),
		Vector3(0.0, 0.0, -12.0),
		Vector3(-28.0, 0.0, -18.0),
		Vector3(28.0, 0.0, -18.0),
		Vector3(-14.0, 0.0, -32.0),
		Vector3(14.0, 0.0, -32.0),
		Vector3(0.0, 0.0, -36.0),
	]
	for s_pos in soul_positions:
		spawn_soul(s_pos, GameConstants.Team.NEUTRAL)

	# Spawn Player Wizard configured with player's chosen god
	player_wizard = WIZARD_SCENE.instantiate() as WizardController
	player_wizard.game_manager = self
	player_wizard.god_id = player_god
	player_wizard.position = Vector3(0.0, 0.0, 48.0)
	_entities_root.add_child(player_wizard)
	player_wizard.camera_mode_changed.connect(set_strategic_view_environment)

	# Spawn Enemy Wizard configured with opposing god
	enemy_wizard = ENEMY_WIZARD_SCENE.instantiate() as EnemyWizardAI
	enemy_wizard.game_manager = self
	enemy_wizard.god_id = enemy_god
	enemy_wizard.position = Vector3(0.0, 0.0, -48.0)
	_entities_root.add_child(enemy_wizard)

	# Spawn starter guard(s) only if configured (0 by default to match player start)
	if GameConstants.ENEMY_STARTER_GUARDS > 0:
		var enemy_starters: Array[StringName] = UnitCatalog.get_starter_guards_for_god(enemy_god)
		for i in range(GameConstants.ENEMY_STARTER_GUARDS):
			var guard_id: StringName = enemy_starters[i % enemy_starters.size()] if enemy_starters.size() > 0 else &"cog"
			var x_off: float = (float(i) - float(GameConstants.ENEMY_STARTER_GUARDS - 1) * 0.5) * 4.5
			spawn_creature(GameConstants.Team.ENEMY, Vector3(x_off, 0.0, -42.0), enemy_wizard, GameConstants.ArmyOrder.GUARD, guard_id)

	if _menu_camera != null:
		_menu_camera.current = false
	if hud != null:
		hud.connect_wizard(player_wizard)

	_recompute_mana_regen()
	_emit_objectives()
	match_state_changed.emit(match_state)
	status_message.emit("Pledged to %s! Shatter %s's Altar!" % [String(player_god), String(enemy_god)])


func restart_match() -> void:
	if player_god == &"":
		open_god_selection()
	else:
		_setup_match()


func spawn_soul(
	world_pos: Vector3,
	dropped_team: int = GameConstants.Team.NEUTRAL,
	soul_count: int = 1,
	source_unit_id: StringName = &"",
	source_max_hp: float = 550.0,
	orig_owner: Node3D = null
) -> SoulOrb:
	var soul := SOUL_SCENE.instantiate() as SoulOrb
	soul.dropped_team = dropped_team
	soul.soul_count = maxi(soul_count, 1)
	soul.source_unit_id = source_unit_id
	soul.source_max_hp = maxf(source_max_hp, 100.0)
	soul.original_owner_wizard = orig_owner
	soul.position = Vector3(world_pos.x, 0.0, world_pos.z)
	_entities_root.add_child(soul)
	return soul


func spawn_sac_doctor_for_conversion(team: int, owner_wiz: Node3D, red_soul: SoulOrb) -> SacDoctor:
	if red_soul == null or not is_instance_valid(red_soul) or not red_soul.is_red_for(team):
		return null
	var target_altar: Altar = get_altar(team)
	if target_altar == null or not is_instance_valid(target_altar) or target_altar.is_destroyed:
		return null
	if not red_soul.begin_conversion():
		return null
	var doc := SAC_DOCTOR_SCENE.instantiate() as SacDoctor
	doc.team = team
	doc.state = SacDoctor.State.OPERATING
	doc.owner_wizard = owner_wiz
	doc.target_altar = target_altar
	doc.game_manager = self
	doc.bound_soul = red_soul
	doc.soul_count = maxi(red_soul.soul_count, 1)
	doc.source_unit_id = red_soul.source_unit_id
	doc.source_max_hp = red_soul.source_max_hp
	doc.original_team = red_soul.dropped_team
	doc.original_owner_wizard = red_soul.original_owner_wizard
	doc.conversion_origin = Vector3(red_soul.global_position.x, 0.0, red_soul.global_position.z)
	doc.position = doc.conversion_origin
	_entities_root.add_child(doc)
	VfxBurst.spawn_ring(_projectiles_root, doc.conversion_origin, GameConstants.COLOR_RED_SOUL, 0.5, 2.8, 0.4)
	if team == GameConstants.Team.PLAYER:
		status_message.emit("Sac Doctor extracting %d Soul(s) (%.0fs)!" % [doc.soul_count, doc.op_duration])
	else:
		status_message.emit("Enemy Sac Doctor is converting your fallen unit!")
	return doc


func spawn_sac_doctor_assistant(team: int, owner_wiz: Node3D, primary: SacDoctor, world_pos: Vector3) -> SacDoctor:
	var doc := SAC_DOCTOR_SCENE.instantiate() as SacDoctor
	doc.team = team
	doc.state = SacDoctor.State.ASSISTANT
	doc.owner_wizard = owner_wiz
	doc.target_altar = get_altar(team)
	doc.game_manager = self
	doc.primary_doctor = primary
	doc.position = Vector3(world_pos.x, 0.0, world_pos.z)
	_entities_root.add_child(doc)
	VfxBurst.spawn_ring(_projectiles_root, doc.position, GameConstants.team_color(team), 0.3, 1.8, 0.3)
	return doc


func spawn_freed_creature(
	team: int,
	world_pos: Vector3,
	owner_wiz: Node3D,
	unit_id: StringName,
	hp_ratio: float = 0.5
) -> CreatureUnit:
	var unit := spawn_creature(team, world_pos, owner_wiz, GameConstants.ArmyOrder.FOLLOW, unit_id)
	if unit != null:
		unit.hp = maxf(unit.max_hp * clampf(hp_ratio, 0.1, 1.0), 1.0)
		if unit.has_method("_update_hp_bar"):
			unit.call("_update_hp_bar")
	return unit


func spawn_creature(
	team: int,
	world_pos: Vector3,
	owner_wiz: Node3D,
	order: int = GameConstants.ArmyOrder.FOLLOW,
	unit_id: StringName = &"druid"
) -> CreatureUnit:
	var unit := CREATURE_SCENE.instantiate() as CreatureUnit
	unit.team = team
	unit.unit_id = unit_id
	unit.owner_wizard = owner_wiz
	unit.game_manager = self
	unit.current_order = order
	unit.guard_position = Vector3(world_pos.x, 0.0, world_pos.z)
	unit.formation_index = _spawn_counter
	_spawn_counter += 1
	unit.position = Vector3(world_pos.x, 0.0, world_pos.z)
	_entities_root.add_child(unit)
	var udata := UnitCatalog.get_unit(unit_id)
	var vfx_color: Color = GameConstants.COLOR_MANAHOAR if unit_id == &"manahoar" else GameConstants.god_color(udata.god if udata != null else GameConstants.GOD_ALL)
	VfxBurst.spawn_ring(_projectiles_root, world_pos, vfx_color, 0.5, 2.6, 0.4)
	return unit


func spawn_arcane_bolt(team: int, start_pos: Vector3, direction: Vector3) -> ArcaneBolt:
	var bolt := BOLT_SCENE.instantiate() as ArcaneBolt
	bolt.team = team
	bolt.direction = direction
	bolt.game_manager = self
	bolt.position = start_pos
	_projectiles_root.add_child(bolt)
	return bolt


func spawn_fireball(team: int, start_pos: Vector3, target_pos: Vector3) -> Fireball:
	var fb := FIREBALL_SCENE.instantiate() as Fireball
	fb.team = team
	fb.start_position = start_pos
	fb.target_position = target_pos
	fb.game_manager = self
	_projectiles_root.add_child(fb)
	return fb


func spawn_creature_projectile(
	team: int,
	caster: Node,
	unit_data: UnitData,
	start_pos: Vector3,
	target_pos: Vector3,
	target_node: Node3D,
	damage: float,
	damage_type: String,
	splash_radius: float,
	speed: float,
	arc_height: float,
	is_line_attack: bool,
	is_hitscan: bool,
	accent_color: Color
) -> CreatureProjectile:
	var proj := CreatureProjectile.new()
	proj.team = team
	proj.caster = caster
	proj.unit_data = unit_data
	proj.start_pos = start_pos
	proj.target_pos = target_pos
	proj.target_node = target_node
	proj.damage = damage
	proj.damage_type = damage_type
	proj.splash_radius = splash_radius
	proj.speed = speed
	proj.arc_height = arc_height
	proj.is_line_attack = is_line_attack
	proj.is_hitscan = is_hitscan
	proj.accent_color = accent_color
	proj.game_manager = self
	_projectiles_root.add_child(proj)
	return proj


func spawn_spell_zone(
	zone_kind: int,
	team: int,
	world_pos: Vector3,
	spell: SpellData,
	wall_dir: Vector3 = Vector3.RIGHT
) -> SpellZone:
	var zone := SpellZone.new()
	zone.zone_kind = zone_kind
	zone.team = team
	zone.position = Vector3(world_pos.x, 0.0, world_pos.z)
	zone.radius = maxf(spell.area_radius, 4.0)
	zone.duration = maxf(spell.duration_s, 10.0)
	zone.damage = spell.damage
	zone.bonus_effect = spell.bonus_effect
	zone.accent_color = spell.accent_color
	zone.wall_direction = wall_dir
	zone.game_manager = self
	_projectiles_root.add_child(zone)
	return zone


func convert_creature_team(unit_node: Node3D, new_team: int, new_owner: Node3D) -> void:
	var unit := unit_node as CreatureUnit
	if unit == null or not is_instance_valid(unit) or unit.is_dead:
		return
	unit.set_team(new_team, new_owner)
	unit.set_order(GameConstants.ArmyOrder.FOLLOW)
	status_message.emit("%s converted!" % unit.unit_data.display_name)


func claim_nearest_soul_for_spell(wizard: Node3D, from_pos: Vector3, max_range: float, team: int = GameConstants.Team.NEUTRAL) -> bool:
	var soul: SoulOrb = get_nearest_blue_soul(team, from_pos, max_range) if team != GameConstants.Team.NEUTRAL else get_nearest_soul(from_pos, max_range)
	if soul == null or not is_instance_valid(soul):
		return false
	var count: int = maxi(soul.soul_count, 1)
	if soul.claim(from_pos, team):
		if wizard != null and wizard.get("souls") != null:
			wizard.set("souls", int(wizard.get("souls")) + count)
		return true
	return false


func issue_army_order(team: int, order: int, guard_pos: Vector3) -> void:
	for node in get_tree().get_nodes_in_group("creatures"):
		var unit := node as CreatureUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
			if unit.is_manahoar():
				unit.set_order(GameConstants.ArmyOrder.FOLLOW, guard_pos)
			else:
				unit.set_order(order, guard_pos)


func get_army_count(team: int) -> int:
	var count: int = 0
	for node in get_tree().get_nodes_in_group("creatures"):
		var unit := node as CreatureUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
			count += 1
	return count


func get_manahoar_count(team: int) -> int:
	var count: int = 0
	for node in get_tree().get_nodes_in_group("manahoars"):
		var unit := node as CreatureUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
			count += 1
	return count


func get_owned_manalith_count(team: int) -> int:
	var count: int = 0
	for f in fountains:
		if f != null and is_instance_valid(f) and f.is_constructed() and f.owner_team == team:
			count += 1
	return count


func get_mana_regen_info(team: int, world_pos: Vector3) -> Dictionary:
	var owned_manalith_nodes: Array[ManaFountain] = []
	var best_struct_rate: float = 0.0
	var struct_label: String = ""
	var on_own_manalith: bool = false

	var own_altar: Altar = get_altar(team)
	if own_altar != null and is_instance_valid(own_altar) and not own_altar.is_destroyed:
		if _horiz_dist(world_pos, own_altar.global_position) <= GameConstants.ALTAR_MANA_RADIUS:
			best_struct_rate = GameConstants.ALTAR_MANA_REGEN
			struct_label = "Altar"

	for f in fountains:
		if f == null or not is_instance_valid(f):
			continue
		var d: float = _horiz_dist(world_pos, f.global_position)
		if not f.is_constructed():
			if d <= GameConstants.FOUNTAIN_MANA_RADIUS and GameConstants.EXPOSED_FOUNTAIN_MANA_REGEN > best_struct_rate:
				best_struct_rate = GameConstants.EXPOSED_FOUNTAIN_MANA_REGEN
				struct_label = "Exposed Fountain"
		elif f.owner_team == team:
			owned_manalith_nodes.append(f)
			if d <= GameConstants.MANALITH_MANA_RADIUS and GameConstants.MANALITH_MANA_REGEN > best_struct_rate:
				best_struct_rate = GameConstants.MANALITH_MANA_REGEN
				struct_label = "Manalith"
				on_own_manalith = true

	var owned_manaliths: int = owned_manalith_nodes.size()
	var nearby_manahoars: int = 0
	var manahoar_rate: float = 0.0
	var prox_sum: float = 0.0
	var prox_samples: int = 0
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("manahoars"):
			var unit := node as CreatureUnit
			if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
				if _horiz_dist(world_pos, unit.global_position) <= GameConstants.MANAHOAR_AURA_RADIUS:
					nearby_manahoars += 1
					for ml in owned_manalith_nodes:
						var prox: float = GameConstants.manalith_proximity_factor(_horiz_dist(unit.global_position, ml.global_position))
						manahoar_rate += GameConstants.MANAHOAR_MANA_PER_MANALITH * prox
						prox_sum += prox
						prox_samples += 1

	var avg_proximity: float = (prox_sum / float(prox_samples)) if prox_samples > 0 else 0.0
	var mnh_label: String = "Manahoar x%d" % nearby_manahoars
	if manahoar_rate > 0.0 and avg_proximity < 0.995:
		mnh_label = "Manahoar x%d (%d%%)" % [nearby_manahoars, int(round(avg_proximity * 100.0))]

	var total_rate: float = 0.0
	var source_label: String = "No Mana Source"

	if on_own_manalith:
		if manahoar_rate > best_struct_rate:
			total_rate = manahoar_rate
			source_label = mnh_label
		else:
			total_rate = best_struct_rate
			source_label = struct_label
	else:
		total_rate = best_struct_rate + manahoar_rate
		if struct_label != "" and manahoar_rate > 0.0:
			source_label = "%s + %s" % [struct_label, mnh_label]
		elif struct_label != "" and nearby_manahoars > 0 and owned_manaliths == 0:
			source_label = "%s (Manahoar needs Manalith)" % struct_label
		elif struct_label != "":
			source_label = struct_label
		elif manahoar_rate > 0.0:
			source_label = mnh_label
		elif nearby_manahoars > 0 and owned_manaliths == 0:
			source_label = "Manahoar (No Manalith)"

	return {
		"rate": total_rate,
		"source": source_label,
		"manalith_count": owned_manaliths,
		"nearby_manahoars": nearby_manahoars,
		"manahoar_rate": manahoar_rate,
		"manalith_proximity": avg_proximity,
	}


func get_nearest_mana_source_pos(team: int, from_pos: Vector3) -> Vector3:
	var best_pos: Vector3 = from_pos
	var best_dist: float = INF
	var owned_manaliths: int = get_owned_manalith_count(team)

	var own_altar: Altar = get_altar(team)
	if own_altar != null and is_instance_valid(own_altar) and not own_altar.is_destroyed:
		var d: float = _horiz_dist(from_pos, own_altar.global_position)
		if d < best_dist:
			best_dist = d
			best_pos = own_altar.global_position

	for f in fountains:
		if f == null or not is_instance_valid(f):
			continue
		if (not f.is_constructed()) or f.owner_team == team:
			var d: float = _horiz_dist(from_pos, f.global_position)
			if d < best_dist:
				best_dist = d
				best_pos = f.global_position

	if owned_manaliths > 0:
		for node in get_tree().get_nodes_in_group("manahoars"):
			var unit := node as CreatureUnit
			if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
				var d: float = _horiz_dist(from_pos, unit.global_position)
				if d < best_dist:
					best_dist = d
					best_pos = unit.global_position

	return best_pos


func get_altar(team: int) -> Altar:
	if team == GameConstants.Team.PLAYER:
		return player_altar
	if team == GameConstants.Team.ENEMY:
		return enemy_altar
	return null


func get_allies_of(team: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("creatures"):
		var unit := node as CreatureUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == team:
			result.append(unit)
	for node in get_tree().get_nodes_in_group("sac_doctors"):
		var doc := node as SacDoctor
		if doc != null and is_instance_valid(doc) and not doc.is_dead and doc.team == team:
			result.append(doc)
	if team == GameConstants.Team.PLAYER and player_wizard != null and is_instance_valid(player_wizard) and not player_wizard.is_dead:
		result.append(player_wizard)
	elif team == GameConstants.Team.ENEMY and enemy_wizard != null and is_instance_valid(enemy_wizard) and not enemy_wizard.is_dead:
		result.append(enemy_wizard)
	return result


func get_enemies_of(team: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var enemy_team: int = GameConstants.Team.ENEMY if team == GameConstants.Team.PLAYER else GameConstants.Team.PLAYER
	for node in get_tree().get_nodes_in_group("creatures"):
		var unit := node as CreatureUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.team == enemy_team:
			result.append(unit)
	for node in get_tree().get_nodes_in_group("sac_doctors"):
		var doc := node as SacDoctor
		if doc != null and is_instance_valid(doc) and not doc.is_dead and doc.team == enemy_team:
			result.append(doc)
	if enemy_team == GameConstants.Team.ENEMY and enemy_wizard != null and is_instance_valid(enemy_wizard) and not enemy_wizard.is_dead:
		result.append(enemy_wizard)
	elif enemy_team == GameConstants.Team.PLAYER and player_wizard != null and is_instance_valid(player_wizard) and not player_wizard.is_dead:
		result.append(player_wizard)

	for f in fountains:
		if f != null and is_instance_valid(f) and f.is_constructed() and f.owner_team == enemy_team:
			result.append(f)

	var enemy_altar_ref: Altar = get_altar(enemy_team)
	if enemy_altar_ref != null and is_instance_valid(enemy_altar_ref) and not enemy_altar_ref.is_destroyed:
		result.append(enemy_altar_ref)
	return result


func get_nearest_soul(from_pos: Vector3, max_range: float, team_filter: int = -1) -> SoulOrb:
	var best: SoulOrb = null
	var best_d: float = max_range
	for node in get_tree().get_nodes_in_group("souls"):
		var soul := node as SoulOrb
		if soul == null or not is_instance_valid(soul) or not soul.is_harvestable or soul.is_being_converted:
			continue
		if team_filter != -1 and not soul.is_blue_for(team_filter):
			continue
		var dx: float = soul.global_position.x - from_pos.x
		var dz: float = soul.global_position.z - from_pos.z
		var d: float = sqrt(dx * dx + dz * dz)
		if d <= best_d:
			best_d = d
			best = soul
	return best


func get_nearest_blue_soul(team: int, from_pos: Vector3, max_range: float) -> SoulOrb:
	return get_nearest_soul(from_pos, max_range, team)


func get_nearest_red_soul(team: int, from_pos: Vector3, max_range: float) -> SoulOrb:
	var best: SoulOrb = null
	var best_d: float = max_range
	for node in get_tree().get_nodes_in_group("souls"):
		var soul := node as SoulOrb
		if soul == null or not is_instance_valid(soul) or not soul.is_harvestable or soul.is_being_converted:
			continue
		if not soul.is_red_for(team):
			continue
		var dx: float = soul.global_position.x - from_pos.x
		var dz: float = soul.global_position.z - from_pos.z
		var d: float = sqrt(dx * dx + dz * dz)
		if d <= best_d:
			best_d = d
			best = soul
	return best


func get_resurrectable_souls(team: int, from_pos: Vector3, max_range: float) -> Array[SoulOrb]:
	var candidates: Array[SoulOrb] = []
	for node in get_tree().get_nodes_in_group("souls"):
		var soul := node as SoulOrb
		if soul == null or not is_instance_valid(soul) or not soul.is_harvestable or soul.is_being_converted:
			continue
		if soul.dropped_team != team:
			continue
		if soul.source_unit_id == &"" or not UnitCatalog.has_unit(soul.source_unit_id):
			continue
		if _horiz_dist(from_pos, soul.global_position) <= max_range:
			candidates.append(soul)
	candidates.sort_custom(func(a: SoulOrb, b: SoulOrb) -> bool:
		var va: int = maxi(a.soul_count, 1)
		var vb: int = maxi(b.soul_count, 1)
		if va != vb:
			return va > vb
		return _horiz_dist(from_pos, a.global_position) < _horiz_dist(from_pos, b.global_position)
	)
	return candidates


func get_total_field_souls() -> int:
	var total: int = 0
	for node in get_tree().get_nodes_in_group("souls"):
		var soul := node as SoulOrb
		if soul != null and is_instance_valid(soul) and soul.is_harvestable and not soul.is_being_converted:
			total += maxi(soul.soul_count, 1)
	return total


func _recompute_mana_regen() -> void:
	if player_wizard != null and is_instance_valid(player_wizard):
		var p_info: Dictionary = get_mana_regen_info(GameConstants.Team.PLAYER, player_wizard.global_position)
		player_wizard.mana_regen = float(p_info["rate"])
		player_wizard.active_mana_source = String(p_info["source"])
	if enemy_wizard != null and is_instance_valid(enemy_wizard):
		var e_info: Dictionary = get_mana_regen_info(GameConstants.Team.ENEMY, enemy_wizard.global_position)
		enemy_wizard.mana_regen = float(e_info["rate"])
		enemy_wizard.active_mana_source = String(e_info["source"])


func _emit_objectives() -> void:
	var p_fountains: int = get_owned_manalith_count(GameConstants.Team.PLAYER)
	var p_hp: float = player_altar.hp if player_altar != null else 0.0
	var e_hp: float = enemy_altar.hp if enemy_altar != null else 0.0
	objectives_changed.emit(p_fountains, fountains.size(), p_hp, e_hp, GameConstants.ALTAR_MAX_HP)


func _on_fountain_owner_changed(new_team: int, _prev_team: int) -> void:
	_recompute_mana_regen()
	_emit_objectives()
	if new_team == GameConstants.Team.PLAYER:
		status_message.emit("Constructed Manalith! (+120 Mana/s & Manahoars linked)")
	elif new_team == GameConstants.Team.ENEMY:
		status_message.emit("Enemy constructed a Manalith!")


func _on_manalith_destroyed(_prev_team: int) -> void:
	_recompute_mana_regen()
	_emit_objectives()
	status_message.emit("Manalith destroyed — reverted to Exposed Fountain!")


func _on_altar_health_changed(_hp: float, _max_hp: float) -> void:
	_emit_objectives()


func _on_altar_destroyed(destroyed_team: int) -> void:
	if match_state != GameConstants.MatchState.PLAYING:
		return
	if destroyed_team == GameConstants.Team.ENEMY:
		match_state = GameConstants.MatchState.VICTORY
		status_message.emit("VICTORY! Enemy Altar Destroyed!")
	elif destroyed_team == GameConstants.Team.PLAYER:
		match_state = GameConstants.MatchState.DEFEAT
		status_message.emit("DEFEAT! Your Altar Fell!")
	_emit_objectives()
	match_state_changed.emit(match_state)


func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)
