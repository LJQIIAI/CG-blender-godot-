extends Node3D

const REACH := 1.38
const WINDUP := 0.55
const MOVE_SPEED := 1.5

var hp := 1
var windup := -1.0
var cooldown := 0.0
var phase := 0.0
var body := Node3D.new()
var hide_material := StandardMaterial3D.new()
var tint: Color

func setup(color: Color, initial_phase: float) -> void:
	tint = color
	phase = initial_phase
	add_child(body)
	hide_material.albedo_color = tint
	hide_material.roughness = 0.5
	hide_material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	var cream := _material(Color("#ffdd97"))
	var dark := _material(Color("#282036"))
	_ellipsoid(Vector3(0, 0.68, 0), Vector3(1.65, 1.30, 1.42), hide_material)
	for side in [-1.0, 1.0]:
		_ellipsoid(Vector3(side * 0.45, 0.16, 0.30), Vector3(0.52, 0.31, 0.62), hide_material)
		_ellipsoid(Vector3(side * 0.31, 0.80, 0.61), Vector3(0.26, 0.32, 0.15), cream)
		_ellipsoid(Vector3(side * 0.31, 0.80, 0.70), Vector3(0.105, 0.18, 0.07), dark)
		var horn := CylinderMesh.new()
		horn.top_radius = 0.0
		horn.bottom_radius = 0.14
		horn.height = 0.43
		horn.radial_segments = 5
		var spike := _part(horn, Vector3(side * 0.49, 1.30, -0.03), cream)
		spike.rotation.z = -side * 0.40
	_ellipsoid(Vector3(0, 0.54, 0.69), Vector3(0.19, 0.085, 0.04), dark)

func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat

func _part(mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = mat
	body.add_child(part)
	return part

func _ellipsoid(at: Vector3, dimensions: Vector3, mat: Material) -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 10
	sphere.rings = 5
	_part(sphere, at, mat).scale = dimensions

# The warning is visible for a full windup. Test range again at contact.
func step(delta: float, knight: Vector3, spacing: Vector2, arena_limit: float) -> bool:
	var toward := Vector2(knight.x - position.x, knight.z - position.z)
	var distance := toward.length()
	phase += delta * 7.5
	if distance > 0.01:
		rotation.y = rotate_toward(rotation.y, atan2(toward.x, toward.y), delta * 8.0)
	cooldown = maxf(0.0, cooldown - delta)
	if windup >= 0.0:
		windup -= delta
		body.scale = Vector3(1.13, 0.79, 1.13)
		if windup <= 0.0:
			windup = -1.0
			cooldown = 1.35
			body.scale = Vector3.ONE
			hide_material.albedo_color = tint
			return distance <= REACH
		return false
	if distance <= REACH and cooldown <= 0.0:
		windup = WINDUP
		hide_material.albedo_color = Color("#ff805c")
		return false
	var velocity := spacing
	if distance > REACH * 0.83:
		velocity += toward.normalized() * MOVE_SPEED
	var dest := Vector2(position.x, position.z) + velocity.limit_length(MOVE_SPEED) * delta
	dest = dest.clamp(Vector2(-arena_limit, -arena_limit), Vector2(arena_limit, arena_limit))
	position.x = dest.x
	position.z = dest.y
	body.position.y = absf(sin(phase)) * 0.16 * minf(velocity.length(), 1.0)
	return false

func defeat() -> void:
	hp = 0
	hide_material.albedo_color = Color("#fff4c4")
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(body, "scale", Vector3(1.18, 0.05, 1.18), 0.18)
	tween.tween_callback(queue_free)

