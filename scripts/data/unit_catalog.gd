class_name UnitCatalog
extends RefCounted

static var _cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _initialized: bool = false


static func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_cache.clear()
	_icon_cache.clear()
	for uid_var in UnitCatalogData.UNITS.keys():
		var uid: StringName = StringName(uid_var)
		var raw: Dictionary = UnitCatalogData.UNITS[uid_var]
		var u := UnitData.new()
		u.unit_id = uid
		u.display_name = String(raw.get("display_name", String(uid)))
		u.god = StringName(raw.get("god", GameConstants.GOD_ALL))
		u.level = int(raw.get("level", 1))
		u.unit_type = String(raw.get("unit_type", ""))
		u.movement_class = String(raw.get("movement_class", "Ground"))
		u.attack_class = String(raw.get("attack_class", "Melee"))
		u.soul_cost = int(raw.get("soul_cost", 1))
		u.mana_cost = float(raw.get("mana_cost", 300.0))
		u.casting_time_s = float(raw.get("casting_time_s", 2.0))
		u.cooldown_time_s = float(raw.get("cooldown_time_s", 4.5))
		u.max_hp = float(raw.get("max_hp", 550.0))
		u.max_mana = float(raw.get("max_mana", 0.0))
		u.damage_min = float(raw.get("damage_min", 0.0))
		u.damage_max = float(raw.get("damage_max", 0.0))
		u.damage_average = float(raw.get("damage_average", 0.0))
		u.damage_raw = String(raw.get("damage_raw", ""))
		u.damage_hits = int(raw.get("damage_hits", 1))
		u.damage_is_dot = bool(raw.get("damage_is_dot", false))
		u.damage_dot_duration_s = float(raw.get("damage_dot_duration_s", 0.0))
		u.damage_bonus_effect = String(raw.get("damage_bonus_effect", ""))
		u.wiki_range_m = float(raw.get("wiki_range_m", 0.0))
		u.effective_attack_range = UnitData.compute_effective_range(u.attack_class, u.unit_type, u.wiki_range_m)
		u.accuracy = float(raw.get("accuracy", 0.0))
		u.attack_speed_s = float(raw.get("attack_speed_s", 1.6))
		u.movement_speed_mps = float(raw.get("movement_speed_mps", 0.0))
		u.flying_speed_mps = float(raw.get("flying_speed_mps", 0.0))
		u.health_regen_per_sec = float(raw.get("health_regen_per_sec", 16.67))
		u.life_drain_pct = float(raw.get("life_drain_pct", 0.0))
		u.resist_melee_mult = float(raw.get("resist_melee_mult", 1.0))
		u.resist_direct_ranged_mult = float(raw.get("resist_direct_ranged_mult", 1.0))
		u.resist_splash_ranged_mult = float(raw.get("resist_splash_ranged_mult", 1.0))
		u.resist_direct_spell_mult = float(raw.get("resist_direct_spell_mult", 1.0))
		u.resist_splash_spell_mult = float(raw.get("resist_splash_spell_mult", 1.0))
		u.special_ability = String(raw.get("special_ability", ""))
		u.special_mana_cost = float(raw.get("special_mana_cost", 0.0))
		u.special_duration_s = float(raw.get("special_duration_s", 0.0))
		u.special_casting_time_s = float(raw.get("special_casting_time_s", 1.0))
		var p_arr: Array = raw.get("passive_abilities", [])
		var packed := PackedStringArray()
		for p in p_arr:
			packed.append(String(p))
		u.passive_abilities = packed
		u.short_description = String(raw.get("short_description", ""))
		u.icon_path = String(raw.get("icon_path", "res://assets/icons/units/%s.png" % String(uid)))
		_cache[uid] = u


static func has_unit(unit_id: StringName) -> bool:
	_ensure_init()
	return _cache.has(unit_id)


static func get_unit(unit_id: StringName) -> UnitData:
	_ensure_init()
	if _cache.has(unit_id):
		return _cache[unit_id] as UnitData
	return null


static func get_unit_icon(unit_id: StringName) -> Texture2D:
	_ensure_init()
	if _icon_cache.has(unit_id):
		return _icon_cache[unit_id] as Texture2D
	var u := get_unit(unit_id)
	var path: String = u.icon_path if (u != null and u.icon_path != "") else "res://assets/icons/units/%s.png" % String(unit_id)
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_icon_cache[unit_id] = tex
	return tex


static func get_all_summonable_units() -> Array[UnitData]:
	_ensure_init()
	var result: Array[UnitData] = []
	for uid in UnitCatalogData.SUMMONABLE_IDS:
		var u := _cache.get(uid) as UnitData
		if u != null:
			result.append(u)
	return result


static func _unit_sort_key(u: UnitData) -> int:
	var role_rank: int = 0
	if u.is_manahoar():
		return 1000
	if u.level == 1:
		if u.attack_class == "Melee":
			role_rank = 1
		elif u.movement_class == "Air":
			role_rank = 3
		else:
			role_rank = 2
	return u.level * 10 + role_rank


static func get_units_for_god(god: StringName, include_manahoar: bool = true) -> Array[UnitData]:
	_ensure_init()
	var result: Array[UnitData] = []
	for uid in UnitCatalogData.SUMMONABLE_IDS:
		var u := _cache.get(uid) as UnitData
		if u == null:
			continue
		if u.god == god:
			result.append(u)
	result.sort_custom(func(a: UnitData, b: UnitData) -> bool:
		var ka: int = _unit_sort_key(a)
		var kb: int = _unit_sort_key(b)
		if ka != kb:
			return ka < kb
		return a.display_name < b.display_name
	)
	if include_manahoar:
		var mnh := get_unit(&"manahoar")
		if mnh != null:
			result.append(mnh)
	return result


static func get_starter_guards_for_god(god: StringName) -> Array[StringName]:
	match god:
		GameConstants.GOD_PERSEPHONE:
			return [&"druid", &"ranger"]
		GameConstants.GOD_JAMES:
			return [&"trogg", &"earthfling"]
		GameConstants.GOD_STRATOS:
			return [&"frostwolf", &"sylph"]
		GameConstants.GOD_PYRO:
			return [&"cog", &"flame_minion"]
		GameConstants.GOD_CHARNEL:
			return [&"scythe", &"fallen"]
		_:
			return [&"druid", &"ranger"]


static func is_unit_allowed_for_god(god: StringName, unit_id: StringName) -> bool:
	var u := get_unit(unit_id)
	if u == null:
		return false
	if not UnitCatalogData.SUMMONABLE_IDS.has(unit_id):
		return false
	return u.god == god or u.god == GameConstants.GOD_ALL
