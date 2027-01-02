class_name SpellData
extends Resource

@export var spell_id: StringName = &""
@export var display_name: String = ""
@export var god: StringName = GameConstants.GOD_ALL
@export var level: int = 1
@export var spell_type: String = "BA"
@export var mana_cost: float = 300.0
@export var damage: float = 0.0
@export var protection_pct: float = 0.0
@export var area_radius: float = 0.0
@export var duration_s: float = 0.0
@export var casting_time_s: float = 0.0
@export var casting_mode: String = "Mobile"
@export var wiki_cooldown_s: float = 10.0
@export var cooldown_s: float = 10.0
@export var max_targets: int = 1
@export var bonus_effect: String = ""
@export var accent_color: Color = GameConstants.COLOR_PLAYER_BRIGHT
@export var short_description: String = ""


func is_stationary() -> bool:
	return casting_mode == "Stationary"


func stats_line() -> String:
	var parts: Array[String] = [
		"L%d %s (%s)" % [level, display_name, spell_type],
		"%d MP" % int(round(mana_cost)),
		"CAST %.1fs%s" % [casting_time_s, " STN" if is_stationary() else ""],
		"CD %.0fs" % cooldown_s,
	]
	if damage > 0.0:
		parts.append("DMG %d" % int(round(damage)))
	if protection_pct > 0.0:
		parts.append("PROT %d%%" % int(round(protection_pct)))
	if duration_s > 0.0:
		parts.append("DUR %.0fs" % duration_s)
	return " • ".join(parts)
