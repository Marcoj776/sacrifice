class_name UnitData
extends Resource

@export var unit_id: StringName = &""
@export var display_name: String = ""
@export var god: StringName = GameConstants.GOD_ALL
@export var level: int = 1
@export var unit_type: String = ""
@export var movement_class: String = "Ground"
@export var attack_class: String = "Melee"

@export var soul_cost: int = 1
@export var mana_cost: float = 300.0
@export var casting_time_s: float = 2.0
@export var cooldown_time_s: float = 4.5

@export var max_hp: float = 550.0
@export var max_mana: float = 0.0
@export var damage_min: float = 0.0
@export var damage_max: float = 0.0
@export var damage_average: float = 0.0
@export var damage_raw: String = ""
@export var damage_hits: int = 1
@export var damage_is_dot: bool = false
@export var damage_dot_duration_s: float = 0.0
@export var damage_bonus_effect: String = ""

@export var wiki_range_m: float = 0.0
@export var effective_attack_range: float = 2.4
@export var accuracy: float = 0.0
@export var attack_speed_s: float = 1.6
@export var movement_speed_mps: float = 10.0
@export var flying_speed_mps: float = 0.0
@export var health_regen_per_sec: float = 16.67
@export var life_drain_pct: float = 0.0

@export var resist_melee_mult: float = 1.0
@export var resist_direct_ranged_mult: float = 1.0
@export var resist_splash_ranged_mult: float = 1.0
@export var resist_direct_spell_mult: float = 1.0
@export var resist_splash_spell_mult: float = 1.0

@export var special_ability: String = ""
@export var special_mana_cost: float = 0.0
@export var special_duration_s: float = 0.0
@export var special_casting_time_s: float = 0.0
@export var passive_abilities: PackedStringArray = PackedStringArray()
@export var short_description: String = ""
@export var icon_path: String = ""


func is_air() -> bool:
	return movement_class == "Air"


func is_ranged() -> bool:
	return attack_class == "Ranged"


func is_pacifist() -> bool:
	return attack_class == "Pacifist"


func is_manahoar() -> bool:
	return unit_id == &"manahoar"


func has_passive(ability_name: String) -> bool:
	return passive_abilities.has(ability_name)


func effective_move_speed() -> float:
	if is_air() and flying_speed_mps > 0.0:
		return flying_speed_mps
	if movement_speed_mps > 0.0:
		return movement_speed_mps
	if flying_speed_mps > 0.0:
		return flying_speed_mps
	return 10.0


func roll_damage() -> float:
	if damage_max <= 0.0 and damage_min <= 0.0:
		return 0.0
	if damage_max <= damage_min:
		return damage_min
	if damage_average > damage_min and damage_average < damage_max:
		# Triangular blend centered near Wiki average damage
		var u: float = randf()
		var fc: float = (damage_average - damage_min) / (damage_max - damage_min)
		if u < fc:
			return damage_min + sqrt(u * (damage_max - damage_min) * (damage_average - damage_min))
		return damage_max - sqrt((1.0 - u) * (damage_max - damage_min) * (damage_max - damage_average))
	return randf_range(damage_min, damage_max)


func get_damage_multiplier(damage_type: String) -> float:
	match damage_type:
		"melee":
			return resist_melee_mult
		"direct_ranged", "ranged":
			return resist_direct_ranged_mult
		"splash_ranged":
			return resist_splash_ranged_mult
		"direct_spell":
			return resist_direct_spell_mult
		"splash_spell", "spell":
			return resist_splash_spell_mult
		_:
			return 1.0


func damage_summary() -> String:
	if damage_raw != "":
		return damage_raw
	if is_pacifist():
		if has_passive("Healing Beam"):
			return "Heal 320"
		return "None"
	if damage_max <= 0.0:
		if has_passive("Petrifying Attack"):
			return "Petrify"
		return "0"
	if is_equal_approx(damage_min, damage_max):
		return "%d" % int(round(damage_min))
	return "%d-%d" % [int(round(damage_min)), int(round(damage_max))]


func stats_line() -> String:
	var spd: float = effective_move_speed()
	var parts: Array[String] = [
		"L%d %s" % [level, display_name],
		"HP %d" % int(round(max_hp)),
		"DMG %s" % damage_summary(),
		"SPD %.1f" % spd,
		"CAST %.1fs" % casting_time_s,
	]
	if is_air():
		parts.append("AIR")
	if special_ability != "":
		parts.append("Sp: %s" % special_ability)
	elif passive_abilities.size() > 0:
		parts.append("Pa: %s" % passive_abilities[0])
	return " • ".join(parts)


static func compute_effective_range(attack_cls: String, u_type: String, range_m: float) -> float:
	if attack_cls == "Pacifist":
		return 14.0 if u_type == "Bug" else 0.0
	if attack_cls == "Melee":
		match u_type:
			"Titan":
				return 3.5
			"Tank":
				return 3.1
			"Brawler", "Bomber":
				return 2.7
			_:
				return 2.4
	if range_m > 0.0:
		return clampf(range_m * GameConstants.ARENA_RANGE_SCALE, 8.5, 32.0)
	match u_type:
		"Lvl 1 Flyer":
			return 10.5
		"Lvl 1 Ranger", "Bug":
			return 15.5
		"Glass Cannon", "Titan":
			return 22.0
		"Sniper", "Artillery":
			return 26.0
		_:
			return 16.0
