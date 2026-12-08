extends Camera3D

@export var distance := 7.3
@export var min_distance := 3.0
@export var max_distance := 10.0
@export var orbit_speed := 0.005
@export var target_height := 1.95

var yaw := 0.0
var pitch := 0.13
@onready var target := get_parent().find_child("Rig_Medium", true, false) as Node3D

func _ready() -> void:
	_update_camera()

func orbit(movement: Vector2) -> void:
	yaw -= movement.x * orbit_speed
	pitch = clampf(pitch - movement.y * orbit_speed, -0.28, 0.9)
	_update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(distance - 0.3, min_distance)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(distance + 0.3, max_distance)
		else:
			return
		_update_camera()

func _update_camera() -> void:
	var focus := target.global_position + Vector3.UP * target_height
	# Keep the orbit above the courtyard paving at every zoom level.
	var floor_pitch := asin(clampf((0.20 - focus.y) / distance, -1.0, 1.0))
	pitch = maxf(pitch, floor_pitch)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	offset *= distance
	# Pull the orbit inside the walls and lift it near corners to retain the subject in frame.
	var horizontal := Vector2(offset.x, offset.z)
	var desired := Vector2(focus.x, focus.z) + horizontal
	var clipped := desired.clamp(Vector2(-12.0, -12.0), Vector2(12.0, 12.0))
	if not desired.is_equal_approx(clipped):
		horizontal = clipped - Vector2(focus.x, focus.z)
		var lift := sqrt(maxf(0.0, distance * distance - horizontal.length_squared()))
		offset.y = lerpf(offset.y, lift, smoothstep(0.0, 0.8, desired.distance_to(clipped)))
		offset.x = horizontal.x
		offset.z = horizontal.y
	global_position = focus + offset
	look_at(focus, Vector3.UP)
