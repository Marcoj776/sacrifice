class_name StrategicOverlay
extends Control

var game_manager: Node = null
var wizard: WizardController = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _project(cam: Camera3D, world_pos: Vector3) -> Variant:
	if cam == null or cam.is_position_behind(world_pos):
		return null
	return cam.unproject_position(world_pos)


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or game_manager == null:
		return
	var font: Font = ThemeDB.fallback_font

	_draw_altars(cam, font)
	_draw_fountains(cam, font)
	_draw_souls(cam, font)
	_draw_guard_zone(cam, font)
	_draw_creatures(cam)
	_draw_sac_doctors(cam, font)
	_draw_wizards(cam, font)


func _draw_altars(cam: Camera3D, font: Font) -> void:
	var player_altar: Altar = game_manager.get("player_altar")
	if player_altar != null and is_instance_valid(player_altar):
		_draw_single_altar(cam, font, player_altar, GameConstants.COLOR_PLAYER_BRIGHT, "YOUR ALTAR")
	var enemy_altar: Altar = game_manager.get("enemy_altar")
	if enemy_altar != null and is_instance_valid(enemy_altar):
		_draw_single_altar(cam, font, enemy_altar, GameConstants.COLOR_ENEMY_BRIGHT, "ENEMY ALTAR")


func _draw_single_altar(cam: Camera3D, font: Font, altar: Altar, col: Color, label: String) -> void:
	var p = _project(cam, altar.global_position + Vector3(0.0, 2.0, 0.0))
	if p == null:
		return
	var pt: Vector2 = p
	var r: float = 12.0
	var pts := PackedVector2Array([
		pt + Vector2(0.0, -r),
		pt + Vector2(r, 0.0),
		pt + Vector2(0.0, r),
		pt + Vector2(-r, 0.0),
	])
	var fill := Color(0.25, 0.25, 0.28, 0.75) if altar.is_destroyed else Color(col.r, col.g, col.b, 0.35)
	draw_colored_polygon(pts, fill)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, col if not altar.is_destroyed else Color(0.45, 0.45, 0.48, 0.8), 2.2, true)
	if not altar.is_destroyed:
		_draw_mini_hp_bar(pt + Vector2(0.0, r + 5.0), 36.0, altar.hp / maxf(altar.max_hp, 1.0), col)
	if font != null:
		_draw_centered_label(font, pt + Vector2(0.0, -r - 6.0), label, 11, col.lightened(0.25))


func _draw_fountains(cam: Camera3D, font: Font) -> void:
	var fountains_val = game_manager.get("fountains")
	if not (fountains_val is Array):
		return
	for f_obj in fountains_val:
		var f := f_obj as ManaFountain
		if f == null or not is_instance_valid(f):
			continue
		var p = _project(cam, f.global_position + Vector3(0.0, 1.5, 0.0))
		if p == null:
			continue
		var pt: Vector2 = p
		var col: Color = GameConstants.COLOR_MANA
		var lbl: String = "FOUNTAIN"
		if f.is_constructed():
			col = GameConstants.COLOR_PLAYER_BRIGHT if f.owner_team == GameConstants.Team.PLAYER else GameConstants.COLOR_ENEMY_BRIGHT
			lbl = "MANALITH"
		draw_circle(pt, 9.5, Color(col.r, col.g, col.b, 0.20))
		draw_arc(pt, 9.5, 0.0, TAU, 24, col, 2.0, true)
		var d: float = 4.5
		var diamond := PackedVector2Array([
			pt + Vector2(0.0, -d),
			pt + Vector2(d, 0.0),
			pt + Vector2(0.0, d),
			pt + Vector2(-d, 0.0),
		])
		draw_colored_polygon(diamond, col)
		if not f.is_constructed() and absf(f.capture_progress) > 0.05:
			var prog_col: Color = GameConstants.COLOR_PLAYER_BRIGHT if f.capture_progress >= 0.0 else GameConstants.COLOR_ENEMY_BRIGHT
			var sweep: float = TAU * clampf(absf(f.capture_progress), 0.0, 1.0)
			draw_arc(pt, 13.0, -PI * 0.5, -PI * 0.5 + sweep, 24, prog_col, 2.6, true)
		if f.is_constructed() and f.hp < f.max_hp:
			_draw_mini_hp_bar(pt + Vector2(0.0, 14.0), 28.0, f.hp / maxf(f.max_hp, 1.0), col)
		if font != null:
			_draw_centered_label(font, pt + Vector2(0.0, -14.0), lbl, 10, col.lightened(0.2))


func _draw_souls(cam: Camera3D, font: Font) -> void:
	for node in get_tree().get_nodes_in_group("souls"):
		var soul := node as SoulOrb
		if soul == null or not is_instance_valid(soul) or not soul.is_harvestable or soul.is_being_converted:
			continue
		var p = _project(cam, soul.global_position + Vector3(0.0, 0.9, 0.0))
		if p == null:
			continue
		var pt: Vector2 = p
		var is_red: bool = soul.is_red_for(GameConstants.Team.PLAYER)
		var col: Color = GameConstants.COLOR_RED_SOUL if is_red else GameConstants.COLOR_BLUE_SOUL
		draw_circle(pt, 5.2, Color(col.r, col.g, col.b, 0.30))
		draw_circle(pt, 3.0, col.lightened(0.15))
		draw_arc(pt, 5.2, 0.0, TAU, 14, col, 1.3, true)
		if soul.soul_count > 1 and font != null:
			_draw_centered_label(font, pt + Vector2(0.0, -8.0), "x%d" % soul.soul_count, 10, col.lightened(0.3))


func _draw_guard_zone(cam: Camera3D, font: Font) -> void:
	if wizard == null or not is_instance_valid(wizard):
		return
	if wizard.current_order != GameConstants.ArmyOrder.GUARD:
		return
	var gm_node: MeshInstance3D = wizard._guard_marker
	if gm_node == null or not gm_node.visible:
		return
	var p = _project(cam, gm_node.global_position)
	if p == null:
		return
	var pt: Vector2 = p
	var col := Color(0.32, 0.92, 0.56, 0.92)
	draw_arc(pt, 16.0, 0.0, TAU, 28, col, 2.0, true)
	draw_line(pt + Vector2(-6.0, 0.0), pt + Vector2(6.0, 0.0), col, 1.5, true)
	draw_line(pt + Vector2(0.0, -6.0), pt + Vector2(0.0, 6.0), col, 1.5, true)
	if font != null:
		_draw_centered_label(font, pt + Vector2(0.0, -20.0), "GUARD", 10, col)


func _draw_creatures(cam: Camera3D) -> void:
	for node in get_tree().get_nodes_in_group("creatures"):
		var unit := node as CreatureUnit
		if unit == null or not is_instance_valid(unit) or unit.is_dead:
			continue
		if unit.team != GameConstants.Team.PLAYER and unit.is_stealthed():
			continue
		var p = _project(cam, unit.global_position + Vector3(0.0, 1.2, 0.0))
		if p == null:
			continue
		var pt: Vector2 = p
		var col: Color = GameConstants.COLOR_PLAYER_BRIGHT if unit.team == GameConstants.Team.PLAYER else GameConstants.COLOR_ENEMY_BRIGHT
		var is_titan: bool = unit.unit_data != null and unit.unit_data.unit_type == "Titan"
		var is_air: bool = unit.unit_data != null and unit.unit_data.is_air()
		var is_mnh: bool = unit.is_manahoar()
		var icon: Texture2D = UnitCatalog.get_unit_icon(unit.unit_id)

		if icon != null:
			var icon_sz: float = 28.0 if is_titan else 22.0
			var border_col: Color = (GameConstants.COLOR_MANAHOAR if unit.team == GameConstants.Team.PLAYER else Color(1.0, 0.58, 0.42)) if is_mnh else col
			_draw_unit_icon_badge(pt, icon, icon_sz, border_col, is_titan, is_air, is_mnh)
			if unit.hp < unit.max_hp:
				_draw_mini_hp_bar(pt + Vector2(0.0, icon_sz * 0.5 + 6.0), icon_sz + 2.0, unit.hp / maxf(unit.max_hp, 1.0), col)
		else:
			if is_mnh:
				var mcol: Color = GameConstants.COLOR_MANAHOAR if unit.team == GameConstants.Team.PLAYER else Color(1.0, 0.58, 0.42)
				draw_arc(pt, 6.8, 0.0, TAU, 16, mcol, 1.6, true)
				draw_arc(pt, 4.0, 0.0, TAU, 12, mcol.lightened(0.2), 1.4, true)
			elif is_titan:
				var r: float = 8.5
				var pts := PackedVector2Array([
					pt + Vector2(0.0, -r),
					pt + Vector2(r, 0.0),
					pt + Vector2(0.0, r),
					pt + Vector2(-r, 0.0),
				])
				draw_colored_polygon(pts, col)
				var outline := pts.duplicate()
				outline.append(pts[0])
				draw_polyline(outline, Color(1.0, 1.0, 1.0, 0.85), 1.6, true)
			elif is_air:
				var r_a: float = 6.5
				var tri := PackedVector2Array([
					pt + Vector2(0.0, -r_a),
					pt + Vector2(r_a * 0.9, r_a * 0.75),
					pt + Vector2(-r_a * 0.9, r_a * 0.75),
				])
				draw_colored_polygon(tri, col)
				var tri_out := tri.duplicate()
				tri_out.append(tri[0])
				draw_polyline(tri_out, Color(0.05, 0.08, 0.12, 0.9), 1.2, true)
			else:
				draw_circle(pt, 4.8, col)
				draw_arc(pt, 4.8, 0.0, TAU, 12, Color(0.05, 0.08, 0.12, 0.85), 1.2, true)

			if unit.hp < unit.max_hp:
				_draw_mini_hp_bar(pt + Vector2(0.0, 9.5), 20.0, unit.hp / maxf(unit.max_hp, 1.0), col)


func _draw_sac_doctors(cam: Camera3D, font: Font) -> void:
	var doc_icon: Texture2D = UnitCatalog.get_unit_icon(&"sac_doctor")
	for node in get_tree().get_nodes_in_group("sac_doctors"):
		var doc := node as SacDoctor
		if doc == null or not is_instance_valid(doc) or doc.is_dead:
			continue
		var p = _project(cam, doc.global_position + Vector3(0.0, 1.2, 0.0))
		if p == null:
			continue
		var pt: Vector2 = p
		var col: Color = GameConstants.COLOR_PLAYER_BRIGHT if doc.team == GameConstants.Team.PLAYER else GameConstants.COLOR_ENEMY_BRIGHT
		var lbl_y: float = -9.0
		if doc_icon != null:
			_draw_unit_icon_badge(pt, doc_icon, 20.0, col, false, false, false)
			lbl_y = -14.0
		else:
			var r: float = 5.5
			var pts := PackedVector2Array([
				pt + Vector2(0.0, -r),
				pt + Vector2(r, 0.0),
				pt + Vector2(0.0, r),
				pt + Vector2(-r, 0.0),
			])
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.35))
			draw_line(pt + Vector2(-4.0, 0.0), pt + Vector2(4.0, 0.0), col.lightened(0.25), 1.8, true)
			draw_line(pt + Vector2(0.0, -4.0), pt + Vector2(0.0, 4.0), col.lightened(0.25), 1.8, true)
		if font != null:
			var st: String = "OP"
			if doc.state == SacDoctor.State.CARRYING:
				st = "CARRY"
			elif doc.state == SacDoctor.State.RITUAL or doc.state == SacDoctor.State.ASSISTANT:
				st = "RITUAL"
			elif doc.state == SacDoctor.State.WAITING_FOR_ALTAR:
				st = "WAIT"
			_draw_centered_label(font, pt + Vector2(0.0, lbl_y), st, 9, col.lightened(0.3))


func _draw_unit_icon_badge(
	pt: Vector2,
	icon: Texture2D,
	icon_size: float,
	border_col: Color,
	is_titan: bool,
	is_air: bool,
	is_manahoar: bool
) -> void:
	var half: float = icon_size * 0.5
	var back_size: float = icon_size + 4.0
	var back_rect := Rect2(pt - Vector2(back_size * 0.5, back_size * 0.5), Vector2(back_size, back_size))
	draw_rect(back_rect, Color(0.03, 0.05, 0.09, 0.90), true)

	if is_manahoar:
		draw_arc(pt, half + 4.5, 0.0, TAU, 20, Color(border_col.r, border_col.g, border_col.b, 0.85), 1.8, true)

	var icon_rect := Rect2(pt - Vector2(half, half), Vector2(icon_size, icon_size))
	draw_texture_rect(icon, icon_rect, false)
	draw_rect(icon_rect, border_col, false, 2.4 if is_titan else 2.0)

	if is_titan:
		var outer_s: float = icon_size + 5.0
		var outer_rect := Rect2(pt - Vector2(outer_s * 0.5, outer_s * 0.5), Vector2(outer_s, outer_s))
		draw_rect(outer_rect, Color(1.0, 0.92, 0.62, 0.90), false, 1.4)

	if is_air:
		var tip_y: float = pt.y - half - 6.0
		var caret := PackedVector2Array([
			Vector2(pt.x, tip_y),
			Vector2(pt.x + 4.5, tip_y + 4.2),
			Vector2(pt.x - 4.5, tip_y + 4.2),
		])
		draw_colored_polygon(caret, border_col.lightened(0.25))


func _draw_wizards(cam: Camera3D, font: Font) -> void:
	var ewiz: EnemyWizardAI = game_manager.get("enemy_wizard")
	if ewiz != null and is_instance_valid(ewiz) and (not ewiz.is_dead or ewiz.is_ghost):
		var pe = _project(cam, ewiz.global_position + Vector3(0.0, 1.8, 0.0))
		if pe != null:
			var pte: Vector2 = pe
			var ecol: Color = GameConstants.COLOR_ENEMY_GHOST if ewiz.is_ghost else GameConstants.COLOR_ENEMY_BRIGHT
			draw_circle(pte, 7.5, Color(ecol.r, ecol.g, ecol.b, 0.32))
			draw_arc(pte, 7.5, 0.0, TAU, 20, ecol, 2.4, true)
			draw_circle(pte, 3.8, ecol)
			if font != null:
				_draw_centered_label(font, pte + Vector2(0.0, -12.0), "E.GHOST" if ewiz.is_ghost else "ENEMY", 10, ecol.lightened(0.25))

	if wizard != null and is_instance_valid(wizard) and (not wizard.is_dead or wizard.is_ghost):
		var pw = _project(cam, wizard.global_position + Vector3(0.0, 1.8, 0.0))
		if pw != null:
			var ptw: Vector2 = pw
			var wcol: Color = GameConstants.COLOR_MANA if wizard.is_ghost else GameConstants.god_accent_color(wizard.god_id)
			if wizard.has_move_waypoint:
				var pwp = _project(cam, wizard.strategic_move_target + Vector3(0.0, 0.2, 0.0))
				if pwp != null:
					var ptwp: Vector2 = pwp
					draw_line(ptw, ptwp, Color(0.32, 0.94, 1.0, 0.85), 2.0, true)
					draw_arc(ptwp, 8.0, 0.0, TAU, 20, Color(0.32, 0.94, 1.0, 0.92), 2.0, true)
			draw_circle(ptw, 8.5, Color(wcol.r, wcol.g, wcol.b, 0.28))
			draw_arc(ptw, 8.5, 0.0, TAU, 24, Color.WHITE, 2.4, true)
			draw_circle(ptw, 4.4, wcol)
			if font != null:
				_draw_centered_label(font, ptw + Vector2(0.0, -13.0), "GHOST" if wizard.is_ghost else "YOU", 11, Color.WHITE)


func _draw_mini_hp_bar(center: Vector2, width: float, ratio: float, col: Color) -> void:
	var h: float = 3.5
	var clamped: float = clampf(ratio, 0.0, 1.0)
	var bg_rect := Rect2(center - Vector2(width * 0.5, h * 0.5), Vector2(width, h))
	draw_rect(bg_rect, Color(0.04, 0.05, 0.08, 0.88), true)
	if clamped > 0.0:
		var fg_rect := Rect2(bg_rect.position, Vector2(width * clamped, h))
		draw_rect(fg_rect, col, true)


func _draw_centered_label(font: Font, pos: Vector2, text: String, font_size: int, col: Color) -> void:
	var str_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var draw_pos := Vector2(pos.x - str_size.x * 0.5, pos.y)
	draw_string_outline(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0.03, 0.04, 0.07, 0.92))
	draw_string(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
