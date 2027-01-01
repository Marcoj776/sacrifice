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
}

enum UnitKind {
	WARRIOR = 0,
	MANAHOAR = 1,
}

# Physics layers (bitmasks matching project.godot layer_names)
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_ENEMY: int = 4
const LAYER_PROJECTILE: int = 8
const LAYER_INTERACTABLE: int = 16

# Arena dimensions
const ARENA_HALF_EXTENT: float = 36.0
const ARENA_SIZE: float = 76.0

# Wizard stats
const WIZARD_MAX_HP: float = 120.0
const WIZARD_MAX_MANA: float = 100.0
# In Sacrifice there is no open-field passive mana regen — stand near a valid mana source.
const WIZARD_BASE_MANA_REGEN: float = 0.0
const FOUNTAIN_MANA_BONUS: float = 12.0
const WIZARD_STARTING_SOULS: int = 3
const WIZARD_MOVE_SPEED: float = 9.5
const WIZARD_GHOST_MOVE_SPEED: float = 11.5
const WIZARD_RESPAWN_TIME: float = 5.0
const ENEMY_RESPAWN_TIME: float = 10.0

# Mana sources & recharge rates (scaled from Sacrifice Wiki 25 : 40 : 120 : 17.5 * N * M to 100 max mana)
const ALTAR_MANA_RADIUS: float = 9.0
const ALTAR_MANA_REGEN: float = 2.5
const FOUNTAIN_MANA_RADIUS: float = 7.5
const EXPOSED_FOUNTAIN_MANA_REGEN: float = 4.0
const MANALITH_MANA_RADIUS: float = 8.5
const MANALITH_MANA_REGEN: float = 12.0
const MANALITH_MAX_HP: float = 180.0
const MANALITH_HIT_RADIUS: float = 1.9

# Manahoar support unit (pacifist mobile mana conduit linked to owned Manaliths)
const MANAHOAR_MANA_PER_MANALITH: float = 1.6
const MANAHOAR_AURA_RADIUS: float = 7.5
const MANAHOAR_MANA_COST: float = 1.0
const MANAHOAR_SOUL_COST: int = 1
const MANAHOAR_COOLDOWN: float = 0.8
const MANAHOAR_MAX_HP: float = 65.0
const MANAHOAR_MOVE_SPEED: float = 11.5
const MANAHOAR_SPELL_RESIST: float = 0.50
const MANAHOAR_RANGED_RESIST: float = 0.25

# Spells & rituals
const BOLT_MANA_COST: float = 10.0
const BOLT_COOLDOWN: float = 0.35
const BOLT_DAMAGE: float = 22.0
const BOLT_SPEED: float = 30.0
const BOLT_MAX_LIFETIME: float = 1.6

const FIREBALL_MANA_COST: float = 25.0
const FIREBALL_COOLDOWN: float = 2.2
const FIREBALL_DAMAGE: float = 42.0
const FIREBALL_RADIUS: float = 5.5
const FIREBALL_FLIGHT_TIME: float = 0.45

const SUMMON_MANA_COST: float = 30.0
const SUMMON_SOUL_COST: int = 1
const SUMMON_COOLDOWN: float = 0.8

const HARVEST_RANGE: float = 13.0
const HARVEST_COOLDOWN: float = 0.25

# Creature stats
const CREATURE_MAX_HP: float = 75.0
const CREATURE_MOVE_SPEED: float = 7.5
const CREATURE_ATTACK_DAMAGE: float = 14.0
const CREATURE_ATTACK_RANGE: float = 2.4
const CREATURE_ATTACK_COOLDOWN: float = 0.9
const CREATURE_FOLLOW_AGGRO_RANGE: float = 9.5
const CREATURE_ATTACK_AGGRO_RANGE: float = 22.0
const CREATURE_GUARD_AGGRO_RANGE: float = 11.0
const CREATURE_SEPARATION_RADIUS: float = 2.1
const ENEMY_MAX_CREATURES: int = 4

# Objectives
const ALTAR_MAX_HP: float = 450.0
const ALTAR_HIT_RADIUS: float = 2.8
const FOUNTAIN_CAPTURE_RADIUS: float = 6.5
const FOUNTAIN_CAPTURE_SPEED: float = 0.42

# Palette (simple matte greybox + high-contrast team accents)
const COLOR_PLAYER := Color(0.24, 0.62, 1.0)
const COLOR_PLAYER_BRIGHT := Color(0.45, 0.82, 1.0)
const COLOR_ENEMY := Color(0.95, 0.28, 0.30)
const COLOR_ENEMY_BRIGHT := Color(1.0, 0.48, 0.36)
const COLOR_NEUTRAL := Color(0.68, 0.72, 0.78)
const COLOR_SOUL := Color(1.0, 0.84, 0.32)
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
