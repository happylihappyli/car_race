class_name DraggablePanel
extends Panel

var _is_dragging: bool = false
var _drag_start_pos: Vector2 = Vector2()

func _gui_input(event):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_is_dragging = true
				_drag_start_pos = get_global_mouse_position() - global_position
				# 提到最前
				move_to_front()
			else:
				_is_dragging = false

	if event is InputEventMouseMotion and _is_dragging:
		global_position = get_global_mouse_position() - _drag_start_pos
