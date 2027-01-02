class_name SpellExecutor
extends RefCounted


static func cast_spell(
	game_manager: Node,
	caster: Node3D,
	team: int,
	spell: SpellData,
	target_pos: Vector3
) -> bool:
	if game_manager == null or caster == null or spell == null:
		return false

	var origin: Vector3 = caster.global_position + Vector3(0.0, 1.5, 0.0)
	var flat_dir: Vector3 = target_pos - caster.global_position
	flat_dir.y = 0.0
	if flat_dir.length_squared() < 0.01:
		flat_dir = Vector3.FORWARD
	else:
		flat_dir = flat_dir.normalized()

	var vfx_parent: Node = game_manager.get("_projectiles_root") as Node
	if vfx_parent == null:
		vfx_parent = game_manager

	match spell.spell_id:
		# Universal spells
		&"heal":
			if caster.has_method("heal"):
				caster.call("heal", 450.0)
			var wounded := _find_most_wounded_ally(game_manager, team, caster.global_position, spell.area_radius, caster)
			if wounded != null and wounded.has_method("heal"):
				wounded.call("heal", 450.0)
				VfxBurst.spawn_beam(vfx_parent, origin, wounded.global_position + Vector3(0.0, 1.2, 0.0), spell.accent_color, 0.16, 0.35)
			VfxBurst.spawn_ring(vfx_parent, caster.global_position, spell.accent_color, 0.6, 3.6, 0.4)
			return true

		&"speed_up":
			if caster.has_method("apply_speed_buff"):
				caster.call("apply_speed_buff", 1.45, spell.duration_s)
			for ally_obj in game_manager.call("get_allies_of", team):
				var ally := ally_obj as Node3D
				if ally != null and is_instance_valid(ally) and ally.get("is_dead") != true:
					if _horiz_dist(caster.global_position, ally.global_position) <= spell.area_radius and ally.has_method("apply_speed_buff"):
						ally.call("apply_speed_buff", 1.45, spell.duration_s)
			VfxBurst.spawn_ring(vfx_parent, caster.global_position, spell.accent_color, 1.0, spell.area_radius, 0.45)
			return true

		# Level 1 Basic Attack spells
		&"wrath", &"rock", &"insect_swarm":
			var bolt_dir: Vector3 = ((target_pos + Vector3(0.0, 1.2, 0.0)) - (origin + flat_dir * 1.1)).normalized()
			var bolt: Node = game_manager.call("spawn_arcane_bolt", team, origin + flat_dir * 1.1, bolt_dir)
			if bolt != null:
				bolt.set("damage", spell.damage)
				bolt.set("damage_type", "splash_spell")
				bolt.set("accent_color", spell.accent_color)
				bolt.set("splash_radius", spell.area_radius)
				bolt.set("knockback_strength", 6.0 if spell.bonus_effect == "knockback" else 0.0)
				bolt.set("apply_poison", spell.bonus_effect == "poison_minor")
			return true

		&"lightning":
			var l_target := _find_nearest_enemy(game_manager, team, target_pos, 18.0, false)
			var end_p: Vector3 = target_pos + Vector3(0.0, 1.2, 0.0)
			if l_target != null:
				end_p = l_target.global_position + Vector3(0.0, 1.2, 0.0)
				if l_target.has_method("take_damage"):
					l_target.call("take_damage", spell.damage, "direct_spell", true)
			VfxBurst.spawn_beam(vfx_parent, origin + flat_dir * 0.8, end_p, spell.accent_color, 0.18, 0.28)
			VfxBurst.spawn_sphere(vfx_parent, end_p, spell.accent_color, 0.3, 2.1, 0.25)
			return true

		&"fireball":
			var fb: Node = game_manager.call("spawn_fireball", team, origin + flat_dir * 0.9, target_pos)
			if fb != null:
				fb.set("damage", spell.damage)
				fb.set("radius", spell.area_radius)
				fb.set("accent_color", spell.accent_color)
				fb.set("apply_burn", true)
				fb.set("burn_dps", 75.0)
				fb.set("burn_duration", 3.5)
			return true

		# Level 2 Shields
		&"ethereal_form", &"skin_of_stone", &"air_shield", &"fireform", &"protective_swarm":
			if caster.has_method("apply_shield"):
				caster.call("apply_shield", spell.protection_pct / 100.0, spell.duration_s, spell.spell_id)
			VfxBurst.spawn_ring(vfx_parent, caster.global_position, spell.accent_color, 0.7, 3.8, 0.5)
			return true

		# Level 3 Stun & Blue Soul spells
		&"grasping_vines":
			var gv := _find_nearest_enemy(game_manager, team, target_pos, 14.0, true)
			if gv != null:
				if gv.has_method("take_damage"):
					gv.call("take_damage", spell.damage, "direct_spell", false)
				if gv.has_method("apply_entangle"):
					gv.call("apply_entangle", spell.duration_s)
				VfxBurst.spawn_ring(vfx_parent, gv.global_position, spell.accent_color, 0.5, 3.5, 0.45)
			return true

		&"freeze":
			var fz := _find_nearest_enemy(game_manager, team, target_pos, 14.0, true)
			if fz != null and fz.has_method("apply_freeze"):
				fz.call("apply_freeze", spell.duration_s, spell.damage)
				VfxBurst.spawn_sphere(vfx_parent, fz.global_position + Vector3(0.0, 1.2, 0.0), spell.accent_color, 0.6, 2.5, 0.45)
			return true

		&"rings_of_fire":
			var rf := _find_nearest_enemy(game_manager, team, target_pos, 14.0, true)
			if rf != null:
				if rf.has_method("apply_stun"):
					rf.call("apply_stun", 3.5)
				if rf.has_method("apply_burn"):
					rf.call("apply_burn", spell.damage, spell.duration_s)
				VfxBurst.spawn_ring(vfx_parent, rf.global_position, spell.accent_color, 0.5, 4.0, 0.5)
			return true

		&"slime":
			var sl := _find_nearest_enemy(game_manager, team, target_pos, 14.0, true)
			if sl != null:
				if sl.has_method("apply_stun"):
					sl.call("apply_stun", 3.0)
				if sl.has_method("apply_poison"):
					sl.call("apply_poison", spell.damage / maxf(spell.duration_s, 1.0) * 3.0, spell.duration_s)
				VfxBurst.spawn_sphere(vfx_parent, sl.global_position + Vector3(0.0, 1.0, 0.0), spell.accent_color, 0.5, 2.8, 0.4)
			return true

		&"soul_mole":
			var sm := _find_nearest_enemy(game_manager, team, target_pos, 14.0, true)
			if sm != null:
				if sm.has_method("take_damage"):
					sm.call("take_damage", spell.damage, "direct_spell", false)
				if sm.has_method("apply_stun"):
					sm.call("apply_stun", 2.5)
			if game_manager.has_method("claim_nearest_soul_for_spell"):
				game_manager.call("claim_nearest_soul_for_spell", caster, target_pos, 16.0, team)
			VfxBurst.spawn_ring(vfx_parent, target_pos, spell.accent_color, 0.5, 4.2, 0.4)
			return true

		&"convert":
			var target_soul: SoulOrb = null
			if caster.get("cast_target_soul") is SoulOrb:
				var locked := caster.get("cast_target_soul") as SoulOrb
				if locked != null and is_instance_valid(locked) and locked.is_harvestable and locked.is_red_for(team):
					target_soul = locked
			if target_soul == null and game_manager.has_method("get_nearest_red_soul"):
				target_soul = game_manager.call("get_nearest_red_soul", team, caster.global_position, maxf(spell.area_radius, GameConstants.HARVEST_RANGE))
			if target_soul == null:
				return false
			if game_manager.has_method("spawn_sac_doctor_for_conversion"):
				var doc: Node = game_manager.call("spawn_sac_doctor_for_conversion", team, caster, target_soul)
				return doc != null
			return false

		# Level 4 Spells
		&"rainbow":
			var allies: Array = _sorted_wounded_allies(game_manager, team, target_pos, spell.area_radius, spell.max_targets)
			var prev_pos: Vector3 = origin
			for a in allies:
				if a.has_method("heal"):
					a.call("heal", spell.damage)
				VfxBurst.spawn_beam(vfx_parent, prev_pos, a.global_position + Vector3(0.0, 1.2, 0.0), spell.accent_color, 0.16, 0.4)
				prev_pos = a.global_position + Vector3(0.0, 1.2, 0.0)
			return true

		&"erupt":
			var fb_e: Node = game_manager.call("spawn_fireball", team, Vector3(target_pos.x, 0.2, target_pos.z), target_pos)
			if fb_e != null:
				fb_e.set("damage", spell.damage)
				fb_e.set("radius", spell.area_radius)
				fb_e.set("flight_time", 0.12)
				fb_e.set("arc_height", 0.2)
				fb_e.set("accent_color", spell.accent_color)
				fb_e.set("apply_launch", true)
				fb_e.set("knockback_strength", 9.0)
			return true

		&"chain_lightning":
			var hits: Array[Node3D] = _find_chain_enemies(game_manager, team, target_pos, spell.area_radius, spell.max_targets)
			var prev_l: Vector3 = origin
			for e in hits:
				if e.has_method("take_damage"):
					e.call("take_damage", spell.damage, "direct_spell", true)
				VfxBurst.spawn_beam(vfx_parent, prev_l, e.global_position + Vector3(0.0, 1.3, 0.0), spell.accent_color, 0.18, 0.35)
				prev_l = e.global_position + Vector3(0.0, 1.3, 0.0)
			return true

		&"dragonfire":
			var df_hits: Array[Node3D] = _find_chain_enemies(game_manager, team, target_pos, spell.area_radius, spell.max_targets)
			var prev_d: Vector3 = origin
			for e in df_hits:
				if e.has_method("take_damage"):
					e.call("take_damage", spell.damage, "splash_spell", false)
				if e.has_method("apply_burn"):
					e.call("apply_burn", 95.0, 4.0)
				VfxBurst.spawn_beam(vfx_parent, prev_d, e.global_position + Vector3(0.0, 1.3, 0.0), spell.accent_color, 0.24, 0.38)
				VfxBurst.spawn_sphere(vfx_parent, e.global_position + Vector3(0.0, 1.1, 0.0), spell.accent_color, 0.5, 3.0, 0.32)
				prev_d = e.global_position + Vector3(0.0, 1.3, 0.0)
			return true

		&"animate_dead":
			var dead_id: StringName = caster.get("last_dead_unit_id") if caster.get("last_dead_unit_id") != null else &""
			if dead_id == &"" or not UnitCatalog.has_unit(dead_id):
				dead_id = &"scythe"
			if game_manager.has_method("claim_nearest_soul_for_spell"):
				game_manager.call("claim_nearest_soul_for_spell", caster, caster.global_position, 14.0, team)
			game_manager.call("spawn_creature", team, caster.global_position + flat_dir * 3.0, caster, GameConstants.ArmyOrder.FOLLOW, dead_id)
			VfxBurst.spawn_ring(vfx_parent, caster.global_position + flat_dir * 3.0, spell.accent_color, 0.5, 3.4, 0.5)
			return true

		# Level 5 Spells
		&"halo_of_earth":
			var h_allies: Array = _sorted_wounded_allies(game_manager, team, caster.global_position, spell.area_radius, spell.max_targets)
			for a in h_allies:
				if a.has_method("apply_shield"):
					a.call("apply_shield", spell.protection_pct / 100.0, spell.duration_s, spell.spell_id)
				VfxBurst.spawn_ring(vfx_parent, a.global_position, spell.accent_color, 0.5, 2.5, 0.4)
			for e_obj in game_manager.call("get_enemies_of", team):
				var e := e_obj as Node3D
				if e != null and is_instance_valid(e) and e.get("is_dead") != true and _horiz_dist(target_pos, e.global_position) <= 8.5:
					if e.has_method("take_damage"):
						e.call("take_damage", spell.damage, "splash_spell", false)
			return true

		&"soul_wind":
			for e_obj in game_manager.call("get_enemies_of", team):
				var e := e_obj as Node3D
				if e != null and is_instance_valid(e) and e.get("is_dead") != true and _horiz_dist(target_pos, e.global_position) <= spell.area_radius:
					if e.has_method("take_damage"):
						e.call("take_damage", spell.damage, "splash_spell", true)
					if e.has_method("apply_stun"):
						e.call("apply_stun", 1.8)
			if game_manager.has_method("claim_nearest_soul_for_spell"):
				game_manager.call("claim_nearest_soul_for_spell", caster, target_pos, 18.0, team)
			VfxBurst.spawn_ring(vfx_parent, target_pos, spell.accent_color, 0.8, spell.area_radius, 0.5)
			return true

		&"explosion":
			for i in range(5):
				var ang: float = float(i) * (TAU / 5.0)
				var off := Vector3(cos(ang) * 3.8, 0.0, sin(ang) * 3.8)
				var ex_pos: Vector3 = target_pos + off
				var fb_x: Node = game_manager.call("spawn_fireball", team, ex_pos + Vector3(0.0, 5.0, 0.0), ex_pos)
				if fb_x != null:
					fb_x.set("damage", spell.damage)
					fb_x.set("radius", 4.8)
					fb_x.set("flight_time", 0.14 + float(i) * 0.07)
					fb_x.set("arc_height", 0.5)
					fb_x.set("accent_color", spell.accent_color)
					fb_x.set("apply_burn", true)
			return true

		&"rain_of_frogs", &"bombardment", &"rain_of_fire", &"plague", &"cloudkill":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.RAIN, team, target_pos, spell, flat_dir)
			return true

		# Level 6-7 Persistent Zones & Walls
		&"healing_aura":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.HEAL_AURA, team, target_pos, spell, flat_dir)
			return true

		&"frozen_ground":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.FREEZE, team, target_pos, spell, flat_dir)
			return true

		&"demonic_rift":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.RIFT, team, target_pos, spell, flat_dir)
			return true

		&"vinewall", &"wall_of_spikes", &"fence", &"firewall", &"wailing_wall":
			var wall_dir := Vector3(-flat_dir.z, 0.0, flat_dir.x)
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.WALL, team, target_pos, spell, wall_dir)
			return true

		# Level 8 Soul Steal / Control / Ultimate Spells
		&"charm":
			var ch_target := _find_nearest_enemy(game_manager, team, target_pos, spell.area_radius, true)
			if ch_target != null and ch_target.is_in_group("creatures"):
				game_manager.call("convert_creature_team", ch_target, team, caster)
				VfxBurst.spawn_ring(vfx_parent, ch_target.global_position, spell.accent_color, 0.6, 4.0, 0.55)
			return true

		&"bovine_intervention", &"intestinal_vaporization":
			var gib_t := _find_nearest_enemy(game_manager, team, target_pos, 16.0, true)
			if gib_t != null and gib_t.has_method("take_damage"):
				if gib_t.get("pending_gib") != null:
					gib_t.set("pending_gib", true)
				gib_t.call("take_damage", spell.damage, "direct_spell", false)
				if is_instance_valid(gib_t) and gib_t.get("is_dead") != true and gib_t.get("pending_gib") != null:
					gib_t.set("pending_gib", false)
				VfxBurst.spawn_sphere(vfx_parent, target_pos + Vector3(0.0, 1.5, 0.0), spell.accent_color, 0.7, 4.5, 0.5)
			return true

		&"blind_rage":
			for node in game_manager.get_tree().get_nodes_in_group("creatures"):
				var c := node as Node3D
				if c != null and is_instance_valid(c) and c.get("is_dead") != true:
					if _horiz_dist(target_pos, c.global_position) <= spell.area_radius and c.has_method("apply_blind_rage"):
						c.call("apply_blind_rage", spell.duration_s)
			VfxBurst.spawn_ring(vfx_parent, target_pos, spell.accent_color, 1.0, spell.area_radius, 0.55)
			return true

		&"bore":
			VfxBurst.spawn_sphere(vfx_parent, target_pos + Vector3(0.0, 0.8, 0.0), spell.accent_color, 1.2, spell.area_radius, 0.7)
			VfxBurst.spawn_ring(vfx_parent, target_pos, Color(0.25, 0.16, 0.08), 1.5, spell.area_radius + 1.5, 0.9)
			for e_obj in game_manager.call("get_enemies_of", team):
				var e := e_obj as Node3D
				if e != null and is_instance_valid(e) and e.get("is_dead") != true and e.get("is_destroyed") != true:
					if _horiz_dist(target_pos, e.global_position) <= spell.area_radius and e.has_method("take_damage"):
						e.call("take_damage", spell.damage, "splash_spell", false)
			return true

		&"meanstalks":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.MEANSTALKS, team, target_pos, spell, flat_dir)
			return true

		&"tornado":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.TORNADO, team, target_pos, spell, flat_dir)
			return true

		&"volcano":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.VOLCANO, team, target_pos, spell, flat_dir)
			return true

		&"death":
			game_manager.call("spawn_spell_zone", SpellZone.ZoneKind.DEATH, team, target_pos, spell, flat_dir)
			return true

	return false


static func _find_nearest_enemy(game_manager: Node, team: int, pos: Vector3, max_range: float, creatures_only: bool) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_range
	for e_obj in game_manager.call("get_enemies_of", team):
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e):
			continue
		if creatures_only and not e.is_in_group("creatures"):
			continue
		if e is ManaFountain and not (e as ManaFountain).is_constructed():
			continue
		if e.get("is_dead") == true or e.get("is_destroyed") == true:
			continue
		var d: float = _horiz_dist(pos, e.global_position)
		if d <= best_d:
			best_d = d
			best = e
	return best


static func _find_chain_enemies(game_manager: Node, team: int, pos: Vector3, max_range: float, max_count: int) -> Array[Node3D]:
	var candidates: Array[Node3D] = []
	for e_obj in game_manager.call("get_enemies_of", team):
		var e := e_obj as Node3D
		if e == null or not is_instance_valid(e) or e is Altar:
			continue
		if e is ManaFountain and not (e as ManaFountain).is_constructed():
			continue
		if e.get("is_dead") == true or e.get("is_destroyed") == true:
			continue
		if _horiz_dist(pos, e.global_position) <= max_range:
			candidates.append(e)
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _horiz_dist(pos, a.global_position) < _horiz_dist(pos, b.global_position)
	)
	var out: Array[Node3D] = []
	for i in range(mini(candidates.size(), maxi(max_count, 1))):
		out.append(candidates[i])
	return out


static func _find_most_wounded_ally(game_manager: Node, team: int, pos: Vector3, max_range: float, exclude: Node3D) -> Node3D:
	var best: Node3D = null
	var lowest_ratio: float = 1.0
	for a_obj in game_manager.call("get_allies_of", team):
		var a := a_obj as Node3D
		if a == null or not is_instance_valid(a) or a == exclude or a.get("is_dead") == true or a.get("is_ghost") == true:
			continue
		if _horiz_dist(pos, a.global_position) > max_range:
			continue
		var hp_val: float = float(a.get("hp"))
		var max_val: float = maxf(float(a.get("max_hp")), 1.0)
		var r: float = hp_val / max_val
		if r < lowest_ratio:
			lowest_ratio = r
			best = a
	return best


static func _sorted_wounded_allies(game_manager: Node, team: int, pos: Vector3, max_range: float, max_count: int) -> Array[Node3D]:
	var candidates: Array[Node3D] = []
	for a_obj in game_manager.call("get_allies_of", team):
		var a := a_obj as Node3D
		if a == null or not is_instance_valid(a) or a.get("is_dead") == true or a.get("is_ghost") == true:
			continue
		if _horiz_dist(pos, a.global_position) <= max_range:
			candidates.append(a)
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var ra: float = float(a.get("hp")) / maxf(float(a.get("max_hp")), 1.0)
		var rb: float = float(b.get("hp")) / maxf(float(b.get("max_hp")), 1.0)
		return ra < rb
	)
	var out: Array[Node3D] = []
	for i in range(mini(candidates.size(), maxi(max_count, 1))):
		out.append(candidates[i])
	return out


static func _horiz_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)
