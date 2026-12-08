extends Node3D

signal hud_changed(health: int, remaining: int)
signal feedback(text: String)
signal finished(won: bool)
const Monster = preload("res://courtyard_monster.gd")
const MAX_HEALTH := 3
const SWORD_RANGE := 2.35
const CONTACT_TIME := 0.26
const ATTACK_DURATION := 0.84
const SPAWNS := [Vector2(2.6, -2.8), Vector2(-3.8, -4.6), Vector2(6, 1.7), Vector2(-6.0, 4.2)]
const COLORS := [Color("#54a89d"), Color("#a684c5"), Color("#77a462"), Color("#728fcc")]

var monsters: Array[Monster] = []
var health := MAX_HEALTH
var running := false
var strike_time := -1.0
var invulnerable := 0.0
var facing := 0.0
var actor: Node3D
var rig: Node3D
var player: AnimationPlayer
var tree := AnimationTree.new()

func setup(character: Node3D, model: Node3D, animations: AnimationPlayer, skeleton: Skeleton3D) -> void:
	actor = character
	rig = model
	player = animations
	add_child(tree)
	tree.active = false
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = tree.get_path_to(player.get_node(player.root_node))
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var graph := AnimationNodeBlendTree.new()
	for pair in [["Idle", "Idle_A"], ["Walk", "Walking_A"], ["Sword", "SwordReach"], ["Hit", "Hit_A"]]:
		var clip := AnimationNodeAnimation.new()
		clip.animation = pair[1]
		graph.add_node(pair[0], clip)
	graph.add_node("Locomotion", AnimationNodeBlend2.new())
	graph.connect_node("Locomotion", 0, "Idle")
	graph.connect_node("Locomotion", 1, "Walk")
	graph.add_node("AttackSpeed", AnimationNodeTimeScale.new())
	graph.connect_node("AttackSpeed", 0, "Sword")
	var upper := AnimationNodeOneShot.new()
	upper.fadein_time = 0.075
	upper.fadeout_time = 0.12
	upper.filter_enabled = true
	var recoil := AnimationNodeOneShot.new()
	recoil.fadein_time = 0.035
	recoil.fadeout_time = 0.10
	recoil.filter_enabled = true
	var reach := player.get_animation("SwordReach")
	var spine := skeleton.find_bone("spine")
	var path := player.get_node(player.root_node).get_path_to(skeleton)
	var descendants := PackedInt32Array([spine])
	while not descendants.is_empty():
		var index := descendants[descendants.size()-1]
		descendants.resize(descendants.size()-1)
		descendants.append_array(skeleton.get_bone_children(index))
		var bone_path := NodePath(str(path) + ":" + str(skeleton.get_bone_name(index)))
		upper.set_filter_path(bone_path, true)
		recoil.set_filter_path(bone_path, true)
	graph.add_node("Strike", upper)
	graph.connect_node("Strike", 0, "Locomotion")
	graph.connect_node("Strike", 1, "AttackSpeed")
	graph.add_node("Recoil", recoil)
	graph.connect_node("Recoil", 0, "Strike")
	graph.connect_node("Recoil", 1, "Hit")
	graph.connect_node("output", 0, "Recoil")
	tree.tree_root = graph
	tree.set("parameters/AttackSpeed/scale", reach.length / ATTACK_DURATION)

func start() -> void:
	clear()
	health = MAX_HEALTH
	running = true
	for i in SPAWNS.size():
		var monster := Monster.new()
		add_child(monster)
		monster.position = Vector3(SPAWNS[i].x, actor.position.y, SPAWNS[i].y)
		monster.setup(COLORS[i], i * 1.7)
		monsters.append(monster)
	player.stop()
	tree.active = true
	tree.set("parameters/Strike/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set("parameters/Recoil/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set("parameters/Locomotion/blend_amount", 0.0)
	tree.advance(0.0)
	hud_changed.emit(health, monsters.size())
	feedback.emit("击退庭院中的角怪")

func clear() -> void:
	player.clear_queue()
	running = false
	tree.active = false
	strike_time = -1.0
	invulnerable = 0.0
	monsters.clear()
	for child in get_children():
		if child is Monster:
			remove_child(child)
			child.queue_free()

func _nearest_in_reach() -> Monster:
	var nearest: Monster = null
	var best := SWORD_RANGE * SWORD_RANGE
	for monster in monsters:
		var offset := monster.position - actor.position
		var distance := Vector2(offset.x, offset.z).length_squared()
		if distance <= best:
			best = distance
			nearest = monster
	return nearest

func attack() -> void:
	if not running or strike_time >= 0.0:
		return
	strike_time = 0.0
	facing = rig.rotation.y
	var target := _nearest_in_reach()
	if target != null:
		var offset := target.position - actor.position
		facing = atan2(offset.x, offset.z)
	tree.set("parameters/Strike/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	feedback.emit("出剑")

func _resolve_strike() -> void:
	var best: Monster = null
	var distance := SWORD_RANGE
	var forward := Vector2(sin(rig.rotation.y), cos(rig.rotation.y))
	for monster in monsters:
		var offset := Vector2(monster.position.x - actor.position.x, monster.position.z - actor.position.z)
		var length := offset.length()
		if length <= distance and (length < 0.05 or offset.normalized().dot(forward) >= 0.50):
			best = monster
			distance = length
	if best == null:
		feedback.emit("挥空 · 靠近怪物再出剑")
		return
	monsters.erase(best)
	best.defeat()
	hud_changed.emit(health, monsters.size())
	feedback.emit("命中 · 角怪已击退")
	if monsters.is_empty():
		_finish(true)

func tick(delta: float, moving: bool, movement: Vector2) -> void:
	if not running:
		return
	invulnerable = maxf(0.0, invulnerable - delta)
	if strike_time >= 0:
		var previous := strike_time
		strike_time += delta
		rig.rotation.y = rotate_toward(rig.rotation.y, facing, 18.0 * delta)
		if previous < CONTACT_TIME and strike_time >= CONTACT_TIME:
			_resolve_strike()
			if not running: return
		if strike_time >= ATTACK_DURATION: strike_time = -1.0
	elif moving:
		rig.rotation.y = rotate_toward(rig.rotation.y, atan2(movement.x, movement.y), 8.0 * delta)
	tree.set("parameters/Locomotion/blend_amount", 1.0 if moving else 0.0)
	for monster in monsters:
		var separation := Vector2.ZERO
		for other in monsters:
			if other == monster: continue
			var away := Vector2(monster.position.x-other.position.x, monster.position.z-other.position.z)
			var gap := away.length()
			if gap > 0.001 and gap < 1.6:
				separation += away.normalized() * (1.6 - gap) * 1.4
		if monster.step(delta, actor.position, separation, 11.3) and invulnerable <= 0.0:
			health -= 1
			invulnerable = 1.1
			hud_changed.emit(health, monsters.size())
			feedback.emit("受到攻击 · 损失 1 点生命")
			if health == 0:
				_finish(false)
				return
			tree.set("parameters/Recoil/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	tree.advance(delta)

func _finish(won: bool) -> void:
	running = false
	tree.active = false
	if won:
		player.play("Idle_A")
	else:
		player.play("Hit_A")
		player.queue("Death_B")
	finished.emit(won)

