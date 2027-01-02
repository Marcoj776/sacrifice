class_name GameConstants
extends RefCounted

enum Team {
	NEUTRAL = 0,
	PLAYER = 1,
	ENEMY = 2,
}

enum ArmyOrder {
	FOLLOW = 0,
	ATTACK = 1,
	GUARD = 2,
}

enum MatchState {
	PLAYING = 0,
	VICTORY = 1,
	DEFEAT = 2,
	SELECT_GOD = 3,
}

enum StrategicTapMode {
	MOVE = 0,
	GUARD = 1,
	CAST = 2,
}

# Playable Sacrifice gods
const GOD_PERSEPHONE: StringName = &"Persephone"
const GOD_JAMES: StringName = &"James"
const GOD_STRATOS: StringName = &"Stratos"
const GOD_PYRO: StringName = &"Pyro"
const GOD_CHARNEL: StringName = &"Charnel"
const GOD_ALL: StringName = &"All"

const PLAYABLE_GODS: Array[StringName] = [
	GOD_PERSEPHONE,
	GOD_JAMES,
	GOD_STRATOS,
	GOD_PYRO,
	GOD_CHARNEL,
]

# Physics layers (bitmasks matching project.godot layer_names)
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_ENEMY: int = 4
const LAYER_PROJECTILE: int = 8
const LAYER_INTERACTABLE: int = 16

# Arena dimensions
const ARENA_HALF_EXTENT: float = 72.0
const ARENA_SIZE: float = 148.0
const ARENA_RANGE_SCALE: float = 0.22

# Camera & Strategic View settings
const THIRD_PERSON_CAMERA_FOV: float = 58.0
const STRATEGIC_CAMERA_FOV: float = 52.0
const STRATEGIC_CAMERA_PITCH_DEG: float = -78.0
const STRATEGIC_MIN_HEIGHT: float = 38.0
const STRATEGIC_DEFAULT_HEIGHT: float = 82.0
const STRATEGIC_MAX_HEIGHT: float = 152.0
const STRATEGIC_FULL_MAP_HEIGHT: float = 148.0
const STRATEGIC_TRANSITION_SPEED: float = 3.8
const STRATEGIC_TAP_DRAG_THRESHOLD_PX: float = 12.0
const DEFAULT_FOG_DENSITY: float = 0.0042
const STRATEGIC_FOG_DENSITY: float = 0.0006

# Exact Sacrifice Wiki Level 9 Wizard stats
const WIZARD_LEVEL: int = 9
const WIZARD_MAX_HP: float = 1950.0 # 1500 + 50 * 9
const WIZARD_MAX_MANA: float = 1900.0 # 1000 + 100 * 9
# In Sacrifice there is no open-field passive mana regen — stand near a valid mana source.
const WIZARD_BASE_MANA_REGEN: float = 0.0
const WIZARD_STARTING_SOULS: int = 5
const ENEMY_STARTING_SOULS: int = WIZARD_STARTING_SOULS
const ENEMY_STARTING_MANA: float = WIZARD_MAX_MANA
const ENEMY_STARTER_GUARDS: int = 0
const WIZARD_MOVE_SPEED: float = 10.0
const ENEMY_MOVE_SPEED: float = 9.0
const WIZARD_GHOST_MOVE_SPEED: float = 13.5
const WIZARD_SPELL_DAMAGE_MULT: float = 0.5 # 50% direct & splash spell resistance
const WIZARD_RESPAWN_TIME: float = 5.0
const ENEMY_RESPAWN_TIME: float = 10.0

# Mana sources & exact Sacrifice Wiki recharge rates
const ALTAR_MANA_RADIUS: float = 9.0
const ALTAR_MANA_REGEN: float = 25.0
const FOUNTAIN_MANA_RADIUS: float = 7.5
const EXPOSED_FOUNTAIN_MANA_REGEN: float = 40.0
const MANALITH_MANA_RADIUS: float = 8.5
const MANALITH_MANA_REGEN: float = 120.0
const MANALITH_MAX_HP: float = 2400.0
const MANALITH_HIT_RADIUS: float = 1.9

# Manahoar channeling formula: num_manahoars * sum(17.5 * proximity_factor(dist_to_manalith)) mana/s
const MANAHOAR_MANA_PER_MANALITH: float = 17.5
const MANAHOAR_AURA_RADIUS: float = 9.0
const MANAHOAR_MANALITH_FULL_RANGE: float = 45.0
const MANAHOAR_MANALITH_FAR_RANGE: float = 115.0
const MANAHOAR_MANALITH_MIN_FACTOR: float = 0.5
const MANAHOAR_FOLLOW_RADIUS: float = 2.4
const MANAHOAR_CATCHUP_DIST: float = 6.0
const MANAHOAR_CATCHUP_SPEED: float = 16.0
const CREATURE_BASE_MANA_REGEN: float = 6.0

static func manalith_proximity_factor(distance: float) -> float:
	if distance <= MANAHOAR_MANALITH_FULL_RANGE:
		return 1.0
	var span: float = maxf(MANAHOAR_MANALITH_FAR_RANGE - MANAHOAR_MANALITH_FULL_RANGE, 1.0)
	var t: float = clampf((distance - MANAHOAR_MANALITH_FULL_RANGE) / span, 0.0, 1.0)
	return lerpf(1.0, MANAHOAR_MANALITH_MIN_FACTOR, t)

# Shared ritual & projectile motion constants
const HARVEST_RANGE: float = 13.0
const HARVEST_COOLDOWN: float = 0.25
const SOUL_AUTO_PICKUP_RADIUS: float = 3.0
const BOLT_SPEED: float = 32.0
const BOLT_MAX_LIFETIME: float = 1.8

# Sac Doctor & Conversion ritual constants (exact Sacrifice Wiki formulas)
const SAC_DOCTOR_HP: float = 400.0
const SAC_DOCTOR_SPEED: float = 10.0
const CONVERT_OP_TIME_PER_SOUL_PLUS_ONE: float = 5.0
const CONVERT_RITUAL_HP_DIVISOR: float = 37.5
const CONVERT_RITUAL_MIN_TIME: float = 11.0
const CONVERT_RITUAL_MAX_TIME: float = 180.0
const CONVERT_RITUAL_LIGHTNING_INTERVAL: float = 14.0
const CONVERT_FREED_HP_RATIO: float = 0.5
const CONVERT_ALTAR_STOP_RADIUS: float = 3.8

# Creature AI engagement ranges
const CREATURE_FOLLOW_AGGRO_RANGE: float = 12.0
const CREATURE_ATTACK_AGGRO_RANGE: float = 28.0
const CREATURE_GUARD_AGGRO_RANGE: float = 14.0
const CREATURE_SEPARATION_RADIUS: float = 2.2
const ENEMY_MAX_CREATURES: int = 6

# Dragon Breath of Life resurrection constants
const BREATH_OF_LIFE_RADIUS: float = 12.0
const BREATH_OF_LIFE_MAX_SOULS: int = 6

# Objectives
const ALTAR_MAX_HP: float = 5500.0
const ALTAR_HIT_RADIUS: float = 2.8
const FOUNTAIN_CAPTURE_RADIUS: float = 6.5
const FOUNTAIN_CAPTURE_SPEED: float = 0.42

# Palette (simple matte greybox + high-contrast team & god accents)
const COLOR_PLAYER := Color(0.24, 0.62, 1.0)
const COLOR_PLAYER_BRIGHT := Color(0.45, 0.82, 1.0)
const COLOR_ENEMY := Color(0.95, 0.28, 0.30)
const COLOR_ENEMY_BRIGHT := Color(1.0, 0.48, 0.36)
const COLOR_NEUTRAL := Color(0.68, 0.72, 0.78)
const COLOR_SOUL := Color(0.24, 0.78, 1.0)
const COLOR_BLUE_SOUL := Color(0.24, 0.78, 1.0)
const COLOR_BLUE_SOUL_HALO := Color(0.58, 0.92, 1.0, 0.80)
const COLOR_RED_SOUL := Color(1.0, 0.22, 0.24)
const COLOR_RED_SOUL_HALO := Color(1.0, 0.45, 0.36, 0.82)
const COLOR_MANA := Color(0.32, 0.92, 1.0)
const COLOR_MANAHOAR := Color(0.28, 0.96, 0.88)
const COLOR_GHOST := Color(0.55, 0.92, 1.0, 0.52)
const COLOR_ENEMY_GHOST := Color(1.0, 0.45, 0.52, 0.52)
const COLOR_FIRE := Color(1.0, 0.48, 0.14)
const COLOR_GREYBOX_LIGHT := Color(0.76, 0.78, 0.82)
const COLOR_GREYBOX_MID := Color(0.54, 0.57, 0.62)
const COLOR_GREYBOX_DARK := Color(0.30, 0.32, 0.36)


static func team_color(team: int) -> Color:
	match team:
		Team.PLAYER:
			return COLOR_PLAYER
		Team.ENEMY:
			return COLOR_ENEMY
		_:
			return COLOR_NEUTRAL


static func team_layer(team: int) -> int:
	match team:
		Team.PLAYER:
			return LAYER_PLAYER
		Team.ENEMY:
			return LAYER_ENEMY
		_:
			return LAYER_INTERACTABLE


static func order_name(order: int) -> String:
	match order:
		ArmyOrder.FOLLOW:
			return "FOLLOW"
		ArmyOrder.ATTACK:
			return "ATTACK"
		ArmyOrder.GUARD:
			return "GUARD"
		_:
			return "FOLLOW"


static func strategic_tap_mode_name(mode: int) -> String:
	match mode:
		StrategicTapMode.MOVE:
			return "MOVE"
		StrategicTapMode.GUARD:
			return "GUARD"
		StrategicTapMode.CAST:
			return "CAST"
		_:
			return "MOVE"


static func safe_look_at_camera(node: Node3D, cam: Camera3D) -> void:
	if node == null or cam == null:
		return
	var diff: Vector3 = cam.global_position - node.global_position
	if diff.length_squared() < 0.0001:
		return
	var up_vec: Vector3 = Vector3.FORWARD if absf(diff.normalized().dot(Vector3.UP)) > 0.98 else Vector3.UP
	node.look_at(cam.global_position, up_vec)


static func god_color(god: StringName) -> Color:
	match god:
		GOD_PERSEPHONE:
			return Color(0.22, 0.80, 0.44)
		GOD_JAMES:
			return Color(0.76, 0.54, 0.26)
		GOD_STRATOS:
			return Color(0.30, 0.74, 1.0)
		GOD_PYRO:
			return Color(1.0, 0.40, 0.14)
		GOD_CHARNEL:
			return Color(0.78, 0.18, 0.42)
		_:
			return COLOR_MANAHOAR


static func god_accent_color(god: StringName) -> Color:
	match god:
		GOD_PERSEPHONE:
			return Color(0.56, 0.96, 0.58)
		GOD_JAMES:
			return Color(0.94, 0.76, 0.42)
		GOD_STRATOS:
			return Color(0.70, 0.93, 1.0)
		GOD_PYRO:
			return Color(1.0, 0.74, 0.24)
		GOD_CHARNEL:
			return Color(0.96, 0.36, 0.56)
		_:
			return COLOR_MANA


static func god_title(god: StringName) -> String:
	match god:
		GOD_PERSEPHONE:
			return "Goddess of Life"
		GOD_JAMES:
			return "God of Earth"
		GOD_STRATOS:
			return "God of Air"
		GOD_PYRO:
			return "God of Fire"
		GOD_CHARNEL:
			return "God of Strife"
		_:
			return "Universal"


static func god_wizard_class(god: StringName) -> String:
	match god:
		GOD_PERSEPHONE:
			return "Mystic"
		GOD_JAMES:
			return "Geomancer"
		GOD_STRATOS:
			return "Elementalist"
		GOD_PYRO:
			return "Sorcerer"
		GOD_CHARNEL:
			return "Necromancer"
		_:
			return "Wizard"


static func god_summary(god: StringName) -> String:
	match god:
		GOD_PERSEPHONE:
			return "Durable nature army with rapid regeneration, healing beams, shields, and conversion."
		GOD_JAMES:
			return "Heavy stone forces with huge HP, tremor stuns, shields, and triple-shot artillery."
		GOD_STRATOS:
			return "Swift airborne and lightning forces excelling at crowd control, freezing, and storm bursts."
		GOD_PYRO:
			return "Fragile, blazing war machines and flame casters dealing devastating AoE and burn damage."
		GOD_CHARNEL:
			return "Undead and demonic legions that steal life and mana, spread poison, and devour souls."
		_:
			return "Available to all wizards."


static func god_modifiers_line(god: StringName) -> String:
	match god:
		GOD_PERSEPHONE:
			return "100% HP • 100% Spd • 29.2 HP/s Regen • 0% Drain"
		GOD_JAMES:
			return "120% HP • 75% Spd • 16.7 HP/s Regen • 0% Drain"
		GOD_STRATOS:
			return "80% HP • 125% Spd • 16.7 HP/s Regen • 0% Drain"
		GOD_PYRO:
			return "80% HP • 100% Spd • 16.7 HP/s Regen • 0% Drain"
		GOD_CHARNEL:
			return "90% HP • 100% Spd • 0 HP/s Regen • 50% Drain"
		_:
			return "Universal"


static func rival_god_for(god: StringName) -> StringName:
	match god:
		GOD_PERSEPHONE:
			return GOD_PYRO
		GOD_JAMES:
			return GOD_CHARNEL
		GOD_STRATOS:
			return GOD_PYRO
		GOD_PYRO:
			return GOD_PERSEPHONE
		GOD_CHARNEL:
			return GOD_PERSEPHONE
		_:
			return GOD_PYRO


static func make_simple_material(
	color: Color,
	emission_energy: float = 0.0,
	roughness: float = 0.82,
	transparent: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.08
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	if transparent or color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat
