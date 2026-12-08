extends RefCounted

# Intersect visible triangles in the pose displayed at the time of the click.
# All meshes share the imported rig's coordinate frame. Bind indices index the Skin,
# which in this asset maps to skeleton indices by bone name.
var surfaces: Array[Dictionary] = []
var skeleton: Skeleton3D
var skin: Skin
var bone_indices := PackedInt32Array()

func setup(rig: Skeleton3D, meshes: Array[Node]) -> void:
	skeleton = rig
	for node in meshes:
		var instance := node as MeshInstance3D
		if skin == null:
			skin = instance.skin
			for i in skin.get_bind_count():
				var bone_name := skin.get_bind_name(i)
				var idx := skeleton.find_bone(bone_name) if bone_name != &"" else skin.get_bind_bone(i)
				bone_indices.append(idx)
		for i in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(i)
			surfaces.append({
				"part": instance.name, "vertices": arrays[Mesh.ARRAY_VERTEX],
				"bones": arrays[Mesh.ARRAY_BONES], "weights": arrays[Mesh.ARRAY_WEIGHTS],
				"indices": arrays[Mesh.ARRAY_INDEX],
			})

func pick(camera: Camera3D, screen_pos: Vector2, sword: MeshInstance3D) -> StringName:
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var nearest := INF
	var hit_name: StringName = &""
	var sword_depth := _static_hit(sword.global_transform, sword.mesh.get_faces(), origin, direction)
	if sword_depth < nearest:
		nearest = sword_depth
		hit_name = &"Sword"

	var inverse := skeleton.global_transform.affine_inverse()
	var local_origin := inverse * origin
	var local_ray := inverse.basis * direction
	var poses: Array[Transform3D] = []
	for i in bone_indices.size():
		poses.append(skeleton.get_bone_global_pose(bone_indices[i]) * skin.get_bind_pose(i))
	for surface in surfaces:
		var vertices: PackedVector3Array = surface.vertices
		var weights: PackedFloat32Array = surface.weights
		var bones: PackedInt32Array = surface.bones
		var indices: PackedInt32Array = surface.indices
		var stride: int = weights.size() / vertices.size()
		var posed := PackedVector3Array()
		posed.resize(vertices.size())
		for i in vertices.size():
			var v := Vector3.ZERO
			for j in stride:
				var k := i * stride + j
				if weights[k] > 0.0:
					v += (poses[bones[k]] * vertices[i]) * weights[k]
			posed[i] = v
		for i in range(0, indices.size(), 3):
			var point = Geometry3D.ray_intersects_triangle(local_origin, local_ray, posed[indices[i]], posed[indices[i+1]], posed[indices[i+2]])
			if point != null:
				var depth := direction.dot(skeleton.global_transform * Vector3(point) - origin)
				if depth < nearest:
					nearest = depth
					hit_name = surface.part
	return hit_name



func _static_hit(world: Transform3D, faces: PackedVector3Array, origin: Vector3, direction: Vector3) -> float:
	var inverse := world.affine_inverse()
	var local_origin := inverse * origin
	var local_ray := inverse.basis * direction
	var nearest := INF
	for i in range(0, faces.size(), 3):
		var point = Geometry3D.ray_intersects_triangle(local_origin, local_ray, faces[i], faces[i + 1], faces[i + 2])
		if point != null:
			nearest = minf(nearest, direction.dot(world * Vector3(point) - origin))
	return nearest
