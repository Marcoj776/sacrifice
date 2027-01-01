class_name TouchJoystick
extends Control

signal vector_changed(value: Vector2)

@export var max_radius: float = 54.0

var output_vector: Vector2 = Vector2.ZERO

var _active_touch_index: int = -1
var _mouse_dragging: bool = false
var _knob_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(148.0, 148.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_touch_index == -1:
			_active_touch_index = st.index
			_update_knob(st.position)
			accept_event()
		elif not st.pressed and st.index == _active_touch_index:
			_reset_knob()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_touch_index:
			_update_knob(sd.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_update_knob(mb.position)
			else:
				_mouse_dragging = false
				_reset_knob()
			accept_event()
	elif event is InputEventMouseMotion and _mouse_dragging:
		var mm := event as InputEventMouseMotion
		_update_knob(mm.position)
		accept_event()


func _update_knob(local_pos: Vector2) -> void:
	var center: Vector2 = size * 0.5
	var delta: Vector2 = local_pos - center
	if delta.length() > max_radius:
		delta = delta.normalized() * max_radius
	_knob_offset = delta
	var normalized: Vector2 = delta / maxf(max_radius, 1.0)
	if normalized.length() < 0.08:
		normalized = Vector2.ZERO
	output_vector = normalized
	vector_changed.emit(output_vector)
	queue_redraw()


func _reset_knob() -> void:
	_active_touch_index = -1
	_knob_offset = Vector2.ZERO
	output_vector = Vector2.ZERO
	vector_changed.emit(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var outer_r: float = minf(size.x, size.y) * 0.44
	draw_circle(center, outer_r, Color(0.08, 0.11, 0.16, 0.48))
	draw_arc(center, outer_r, 0.0, TAU, 36, Color(0.56, 0.72, 0.92, 0.65), 3.0, true)
	draw_circle(center + _knob_offset, outer_r * 0.40, Color(0.38, 0.74, 1.0, 0.82))
	draw_arc(center + _knob_offset, outer_r * 0.40, 0.0, TAU, 24, Color(0.85, 0.95, 1.0, 0.9), 2.0, true)
