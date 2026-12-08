extends Node3D

const CourtyardBattle = preload("res://courtyard_battle.gd")
const ViewerPanel = preload("res://viewer_panel.gd")
const PosePicker = preload("res://pose_picker.gd")
const ACTIONS := ["Idle_A", "Walking_A", "PickUp", "Death_B", "Hit_A", "Interact", "Jump_Full_Short"]
const SWORD_REACH := &"SwordReach"
const RETURN_TO_IDLE := ["PickUp", "Hit_A", "Interact", SWORD_REACH, "Jump_Full_Short"]
const SWORD_CONTACT_TIME := 0.50
const WALK_SPEED := 2.1
const TURN_SPEED := 7.0
const WALK_LIMIT := 11.3
const PAVING_Y := -0.1035
const FLOOR_MASK := 1 << 7
const PATROL_ROUTE := [Vector2(4.5, -6.0), Vector2(-5.5, -6.0), Vector2(-5.5, 4.0), Vector2(4.5, 4.0)]
enum Travel { STILL, MANUAL, PATROL, FETCH }

@onready var actor: Node3D = $Knight_with_actions
var travel := Travel.STILL
var patrol_index := 0
var spawn_position: Vector3

@onready var anim := find_child("AnimationPlayer", true, false) as AnimationPlayer
@onready var rig := find_child("Rig_Medium", true, false) as Node3D
@onready var skeleton := find_child("Skeleton3D", true, false) as Skeleton3D
@onready var camera := $Camera3D
var battle := CourtyardBattle.new()
var battle_mode := false
var viewer_camera := Vector3.ZERO
var panel := ViewerPanel.new()
var picker := PosePicker.new()
var hand := BoneAttachment3D.new()
var sword := MeshInstance3D.new()
var sword_ground_transform: Transform3D
var grip_tween: Tween
var carrying := false
var turntable := false
var pressed := false
var dragging := false
var press_pos := Vector2.ZERO
var press_time := 0

func _ready() -> void:
	var meshes := rig.find_children("Knight*", "MeshInstance3D", true, false)
	picker.setup(skeleton, meshes)
	actor.position.y = PAVING_Y
	spawn_position = actor.position
	_add_floor_collision()
	camera._update_camera()
	for action in ACTIONS:
		var clip := anim.get_animation(action)
		clip.loop_mode = Animation.LOOP_LINEAR if action in ["Idle_A", "Walking_A"] else Animation.LOOP_NONE
	anim.get_animation_library(&"").add_animation(SWORD_REACH, preload("res://assets/sword_reach.res"))
	anim.animation_finished.connect(_on_animation_finished)
	skeleton.add_child(hand)
	hand.bone_name = &"hand.r"
	sword.name = "Sword"
	sword.mesh = preload("res://assets/sword.res")
	add_child(sword)
	# Local +Y runs along the blade. Rest its broad face on the paving.
	var ground_basis := Basis.looking_at(Vector3.DOWN, Vector3(0.92, 0, 0.39))
	sword.global_transform = Transform3D(ground_basis.scaled(Vector3.ONE * 1.2), spawn_position + Vector3(-0.68, 0.079, 0.76))
	sword_ground_transform = sword.transform
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(panel)
	add_child(battle)
	battle.setup(actor, rig, anim, skeleton)
	battle.hud_changed.connect(panel.show_battle_health)
	battle.feedback.connect(func(message: String): panel.status.text = message)
	battle.finished.connect(panel.show_result)
	panel.battle_requested.connect(_start_battle)
	panel.leave_requested.connect(_leave_battle)
	panel.action_requested.connect(play_action)
	panel.turn_changed.connect(_set_turntable)
	panel.reset_requested.connect(_reset_view)
	panel.freeze_changed.connect(_set_frozen)
	play_action(0)

func _start_battle() -> void:
	if not battle_mode:
		viewer_camera = Vector3(camera.yaw, camera.pitch, camera.distance)
	_reset_view()
	_collect_sword(true)
	camera.yaw = 0.0
	camera.pitch = 0.34
	camera.distance = 9.5
	camera._update_camera()
	battle_mode = true
	panel.battle_view(true)
	battle.start()

func _leave_battle() -> void:
	battle.clear()
	battle_mode = false
	panel.battle_view(false)
	camera.yaw = viewer_camera.x
	camera.pitch = viewer_camera.y
	camera.distance = viewer_camera.z
	_reset_view()

func _add_floor_collision() -> void:
	var paving: MeshInstance3D = $CastleCourtyard/CourtyardPaving
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = FLOOR_MASK
	floor_body.collision_mask = 0
	paving.add_child(floor_body)
	var shape := CollisionShape3D.new()
	shape.shape = paving.mesh.create_trimesh_shape()
	floor_body.add_child(shape)

func _floor_height(at: Vector2) -> float:
	# Sample the boot footprint so narrow grout lines do not cause a vertical wobble.
	var height := -INF
	for offset: Vector2 in [Vector2.ZERO, Vector2(0.07, 0.05), Vector2(-0.06, -0.07)]:
		var start := Vector3(at.x + offset.x, 0.5, at.y + offset.y)
		var ray := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN, FLOOR_MASK)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			height = maxf(height, hit.position.y)
	return actor.position.y if height == -INF else height

func _set_turntable(enabled: bool) -> void:
	if enabled and travel != Travel.STILL:
		play_action(0)
	turntable = enabled

func _stop_turntable() -> void:
	turntable = false
	panel.turn.set_pressed_no_signal(false)

func _physics_process(delta: float) -> void:
	var input := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back")
	if battle_mode:
		if battle.running:
			var velocity := input.rotated(-camera.yaw)
			var here := Vector2(actor.position.x, actor.position.z)
			var dest := (here + velocity * WALK_SPEED * delta).clamp(Vector2(-WALK_LIMIT, -WALK_LIMIT), Vector2(WALK_LIMIT, WALK_LIMIT))
			var moving := not here.is_equal_approx(dest)
			if moving:
				actor.position = Vector3(dest.x, _floor_height(dest), dest.y)
				camera._update_camera()
			battle.tick(delta, moving, velocity)
		return
	if panel.freeze.button_pressed:
		return
	var can_steer := anim.current_animation in ["Idle_A", "Walking_A"]
	var pos := Vector2(actor.position.x, actor.position.z)
	var step_length := WALK_SPEED * delta
	var dest := pos
	if can_steer and input != Vector2.ZERO:
		if travel != Travel.MANUAL:
			_stop_turntable()
			travel = Travel.MANUAL
			panel.status.text = "行走中"
		dest += input.rotated(-camera.yaw) * step_length
	elif travel == Travel.PATROL:
		if pos.distance_to(PATROL_ROUTE[patrol_index]) < 0.06:
			patrol_index = (patrol_index + 1) % PATROL_ROUTE.size()
		dest = pos.move_toward(PATROL_ROUTE[patrol_index], step_length)
	elif travel == Travel.FETCH:
		var pickup_spot := Vector2(spawn_position.x, spawn_position.z)
		if pos.distance_to(pickup_spot) < 0.015:
			rig.rotation.y = rotate_toward(rig.rotation.y, 0.0, TURN_SPEED * delta)
			if absf(angle_difference(rig.rotation.y, 0.0)) < 0.02:
				travel = Travel.STILL
				_play_clip(2)
			return
		dest = pos.move_toward(pickup_spot, step_length)
	elif travel == Travel.MANUAL:
		play_action(0)
		return
	else:
		return

	dest = dest.clamp(Vector2(-WALK_LIMIT, -WALK_LIMIT), Vector2(WALK_LIMIT, WALK_LIMIT))
	var motion := dest - pos
	if motion.length_squared() < 0.0000001:
		if anim.current_animation == "Walking_A":
			_play_clip(0)
		return
	if anim.current_animation != "Walking_A":
		_play_clip(1)
	rig.rotation.y = rotate_toward(rig.rotation.y, atan2(motion.x, motion.y), TURN_SPEED * delta)
	actor.position = Vector3(dest.x, _floor_height(dest), dest.y)
	camera._update_camera()

func _process(delta: float) -> void:
	if turntable and not panel.freeze.button_pressed:
		rig.rotate_y(delta * 0.6)
	if not carrying and anim.current_animation == "PickUp" and anim.current_animation_position >= SWORD_CONTACT_TIME:
		_collect_sword()

func _collect_sword(immediate := false) -> void:
	carrying = true
	# Blend from its resting pose into the palm. The model origin is at the grip.
	sword.reparent(hand, true)
	var blade_axis := Vector3(-0.15, -0.80, 0.55)
	var face_axis := Vector3(-0.965, 0.0, -0.263)
	var orientation := Basis.looking_at(-face_axis, blade_axis).scaled(Vector3.ONE * 0.82)
	var grip := Transform3D(orientation, Vector3(-0.093, 0.033, -0.004))
	if immediate:
		sword.transform = grip
		return
	grip_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	grip_tween.tween_property(sword, "transform", grip, 0.23)
	panel.status.text = "已拾取宝剑 · 复位可重演"

func _set_frozen(enabled: bool) -> void:
	anim.speed_scale = 0.0 if enabled else 1.0
	if grip_tween != null and grip_tween.is_valid():
		if enabled:
			grip_tween.pause()
		else:
			grip_tween.play()

func play_action(index: int) -> void:
	if index == 2 and carrying:
		panel.status.text = "宝剑已在手中 · 复位可重演"
		return
	travel = Travel.STILL
	if index == 1:
		_stop_turntable()
		patrol_index = 0
		travel = Travel.PATROL
	elif index == 2:
		_stop_turntable()
		if actor.position.distance_to(spawn_position) > 0.015 or absf(angle_difference(rig.rotation.y, 0.0)) > 0.02:
			travel = Travel.FETCH
			_play_clip(1)
			return
	_play_clip(index)

func _play_clip(index: int) -> void:
	var action: StringName = SWORD_REACH if index == 5 and carrying else ACTIONS[index]
	panel.freeze.set_pressed_no_signal(false)
	_set_frozen(false)
	var blend := 0.08 if action == SWORD_REACH or anim.assigned_animation == SWORD_REACH else -1.0
	anim.play(action, blend)
	match index:
		0: panel.status.text = "点击手臂或宝剑出剑" if carrying else "点击地上的宝剑拾取"
		1:
			match travel:
				Travel.PATROL: panel.status.text = "自动巡逻 · WASD 接管"
				Travel.FETCH: panel.status.text = "正在走向宝剑"
				_: panel.status.text = "行走中"
		2: panel.status.text = "拾取宝剑"
		3: panel.status.text = "倒地 · 按 R 回到待机"
		4: panel.status.text = "受击"
		5: panel.status.text = "向前出剑" if carrying else "手臂交互"
		6: panel.status.text = "短跳"

func _on_animation_finished(action: StringName) -> void:
	if action == "PickUp" and not carrying:
		_collect_sword()
	if not battle_mode and action in RETURN_TO_IDLE:
		play_action(0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not battle_mode:
		match event.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4: play_action(event.keycode - KEY_1)
			KEY_R: play_action(0)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pressed = true
		dragging = false
		press_pos = event.position
		press_time = Time.get_ticks_msec()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SPACE and battle_mode:
		if event.pressed and not event.echo:
			battle.attack()
		get_viewport().set_input_as_handled()
		return
	if not pressed:
		return
	if event is InputEventMouseMotion:
		if dragging:
			camera.orbit(event.relative)
		elif event.position.distance_to(press_pos) >= 8.0:
			dragging = true
			camera.orbit(event.position - press_pos)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pressed = false
		if not dragging and event.position.distance_to(press_pos) < 8.0 and Time.get_ticks_msec() - press_time < 400:
			if get_viewport().gui_get_hovered_control() == null:
				_handle_character_click(event.position)
	else:
		return
	get_viewport().set_input_as_handled()

func _handle_character_click(screen_pos: Vector2) -> void:
	if battle_mode:
		return
	var part := String(picker.pick(camera, screen_pos, sword))
	if part == "Sword":
		play_action(5 if carrying else 2)
	elif part.contains("Leg"):
		play_action(6)
	elif part.contains("Arm"):
		play_action(5)
	elif not part.is_empty():
		play_action(4)

func _reset_view() -> void:
	_stop_turntable()
	actor.position = spawn_position
	camera._update_camera()
	rig.rotation.y = 0
	if carrying:
		if grip_tween != null:
			grip_tween.kill()
		sword.reparent(self, false)
	sword.transform = sword_ground_transform
	carrying = false
	play_action(0)



func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		pressed = false
		dragging = false
