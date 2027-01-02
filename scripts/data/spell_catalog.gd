class_name SpellCatalog
extends RefCounted

static var _cache: Dictionary = {}
static var _initialized: bool = false


static func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_cache.clear()
	for sid_var in SpellCatalogData.SPELLS.keys():
		var sid: StringName = StringName(sid_var)
		var raw: Dictionary = SpellCatalogData.SPELLS[sid_var]
		var sp := SpellData.new()
		sp.spell_id = sid
		sp.display_name = String(raw.get("display_name", String(sid)))
		sp.god = StringName(raw.get("god", GameConstants.GOD_ALL))
		sp.level = int(raw.get("level", 1))
		sp.spell_type = String(raw.get("spell_type", "BA"))
		sp.mana_cost = float(raw.get("mana_cost", 300.0))
		sp.damage = float(raw.get("damage", 0.0))
		sp.protection_pct = float(raw.get("protection_pct", 0.0))
		sp.area_radius = float(raw.get("area_radius", 0.0))
		sp.duration_s = float(raw.get("duration_s", 0.0))
		sp.casting_time_s = float(raw.get("casting_time_s", 0.0))
		sp.casting_mode = String(raw.get("casting_mode", "Mobile"))
		sp.wiki_cooldown_s = float(raw.get("wiki_cooldown_s", 10.0))
		sp.cooldown_s = float(raw.get("cooldown_s", 10.0))
		sp.max_targets = int(raw.get("max_targets", 1))
		sp.bonus_effect = String(raw.get("bonus_effect", ""))
		sp.accent_color = GameConstants.god_accent_color(sp.god)
		sp.short_description = String(raw.get("short_description", ""))
		_cache[sid] = sp


static func has_spell(spell_id: StringName) -> bool:
	_ensure_init()
	return _cache.has(spell_id)


static func get_spell(spell_id: StringName) -> SpellData:
	_ensure_init()
	if _cache.has(spell_id):
		return _cache[spell_id] as SpellData
	return null


static func get_all_spells() -> Array[SpellData]:
	_ensure_init()
	var result: Array[SpellData] = []
	for sid in SpellCatalogData.SPELL_IDS:
		var sp := _cache.get(sid) as SpellData
		if sp != null:
			result.append(sp)
	return result


static func _spell_sort_key(sp: SpellData) -> int:
	if sp.god == GameConstants.GOD_ALL:
		if sp.spell_id == &"heal":
			return 200
		if sp.spell_id == &"speed_up":
			return 201
		if sp.spell_id == &"convert":
			return 202
		return 205
	var type_rank: int = 1 if sp.spell_type == "Ultimate" else 0
	return sp.level * 10 + type_rank


static func get_spells_for_god(god: StringName, include_universal: bool = true) -> Array[SpellData]:
	_ensure_init()
	var result: Array[SpellData] = []
	for sid in SpellCatalogData.SPELL_IDS:
		var sp := _cache.get(sid) as SpellData
		if sp == null:
			continue
		if sp.god == god or (include_universal and sp.god == GameConstants.GOD_ALL):
			result.append(sp)
	result.sort_custom(func(a: SpellData, b: SpellData) -> bool:
		var ka: int = _spell_sort_key(a)
		var kb: int = _spell_sort_key(b)
		if ka != kb:
			return ka < kb
		return a.display_name < b.display_name
	)
	return result


static func get_basic_attack_spell(god: StringName) -> SpellData:
	for sp in get_spells_for_god(god, false):
		if sp.spell_type == "BA":
			return sp
	return get_spell(&"wrath")


static func get_shield_spell(god: StringName) -> SpellData:
	for sp in get_spells_for_god(god, false):
		if sp.spell_type == "Shield":
			return sp
	return get_spell(&"ethereal_form")


static func is_spell_allowed_for_god(god: StringName, spell_id: StringName) -> bool:
	var sp := get_spell(spell_id)
	if sp == null:
		return false
	return sp.god == god or sp.god == GameConstants.GOD_ALL
