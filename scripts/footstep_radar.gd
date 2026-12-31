class_name FootstepRadar
extends Control

var bearing := 0.0
var strength := 0.0
var elevation := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(150, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func pulse(new_bearing: float, new_strength: float, height_difference: float) -> void:
	bearing = new_bearing
	strength = clampf(maxf(strength, new_strength), 0.0, 1.0)
	elevation = clampf(height_difference, -1.0, 1.0)
	queue_redraw()


func _process(delta: float) -> void:
	if strength <= 0.001:
		return
	strength = move_toward(strength, 0.0, delta * 1.35)
	queue_redraw()


func _draw() -> void:
	if strength <= 0.015:
		return
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.34
	var alpha := 0.16 + strength * 0.5
	draw_circle(center, radius + 16.0, Color(0.02, 0.05, 0.09, alpha * 0.58), true)
	draw_circle(center, radius, Color(0.65, 0.9, 1.0, alpha * 0.28), false, 2.0, true)
	draw_circle(center, 4.0, Color(0.9, 0.97, 1.0, alpha), true)
	var direction := Vector2(sin(bearing), -cos(bearing))
	var side := Vector2(-direction.y, direction.x)
	var tip := center + direction * radius
	var arrow := PackedVector2Array([
		tip,
		tip - direction * 22.0 + side * 12.0,
		tip - direction * 16.0,
		tip - direction * 22.0 - side * 12.0,
	])
	var arrow_color := Color(1.0, 0.76, 0.25, alpha)
	draw_colored_polygon(arrow, arrow_color)
	# Extra chevrons encode whether the audible opponent is above or below.
	if absf(elevation) > 0.22:
		var vertical_direction := -1.0 if elevation > 0.0 else 1.0
		var marker_center := center + Vector2(0.0, vertical_direction * 24.0)
		draw_line(marker_center + Vector2(-8.0, -vertical_direction * 4.0), marker_center, arrow_color, 3.0, true)
		draw_line(marker_center, marker_center + Vector2(8.0, -vertical_direction * 4.0), arrow_color, 3.0, true)
