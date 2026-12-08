extends PanelContainer

signal battle_requested
signal leave_requested
signal action_requested(index: int)
signal turn_changed(enabled: bool)
signal freeze_changed(enabled: bool)
signal reset_requested

var freeze := CheckButton.new()
var turn := Button.new()
var status := Label.new()
var battle_button := Button.new()
var leave_button := Button.new()
var lives := Label.new()
var enemies := Label.new()
var controls := VBoxContainer.new()
var battle_help := Label.new()

func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 15
	var card := StyleBoxFlat.new()
	card.bg_color = Color("#172332f5")
	card.set_corner_radius_all(12)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		card.set_content_margin(side, 16)
	add_theme_stylebox_override("panel", card)
	position = Vector2(20, 20)
	custom_minimum_size.x = 218

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var title := _label(column, "骑士庭院")
	title.add_theme_font_size_override("font_size", 23)
	battle_button.text = "开始庭院讨伐"
	battle_button.pressed.connect(func(): battle_requested.emit())
	column.add_child(battle_button)
	lives.add_theme_color_override("font_color", Color("#ffb0a4"))
	column.add_child(lives)
	column.add_child(enemies)
	battle_help.text = "空格出剑 · 红色蓄力时避开"
	battle_help.add_theme_font_size_override("font_size", 13)
	column.add_child(battle_help)
	leave_button.text = "返回角色展示"
	leave_button.pressed.connect(func(): leave_requested.emit())
	column.add_child(leave_button)
	column.add_child(controls)
	controls.add_theme_constant_override("separation", 8)
	_label(controls, "原始材质")
	freeze.text = "暂停动作"
	freeze.toggled.connect(func(enabled: bool): freeze_changed.emit(enabled))
	controls.add_child(freeze)
	controls.add_child(HSeparator.new())
	_label(controls, "角色动作")
	var grid := GridContainer.new()
	grid.columns = 2
	controls.add_child(grid)
	var actions := ["1  待机", "2  巡逻", "3  拾取", "4  倒地"]
	for i in actions.size():
		var button := _button(grid, actions[i])
		button.pressed.connect(func(): action_requested.emit(i))
	turn.text = "原地转身"
	turn.toggle_mode = true
	turn.toggled.connect(func(enabled: bool): turn_changed.emit(enabled))
	controls.add_child(turn)
	_button(controls, "复位角色与宝剑").pressed.connect(func(): reset_requested.emit())
	controls.add_child(HSeparator.new())
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 180
	status.add_theme_color_override("font_color", Color("#ffdaa3"))
	column.add_child(status)
	_label(column, "WASD 移动  ·  松键停步")
	_label(column, "拖动环绕  ·  滚轮缩放").add_theme_font_size_override("font_size", 13)

	battle_view(false)

func battle_view(enabled: bool) -> void:
	controls.visible = not enabled
	battle_help.visible = enabled
	lives.visible = enabled
	enemies.visible = enabled
	leave_button.visible = enabled
	battle_button.visible = not enabled
	battle_button.text = "开始庭院讨伐"

func show_battle_health(hp: int, count: int) -> void:
	lives.text = "骑士生命   " + "♥ ".repeat(hp) + "♡ ".repeat(3 - hp)
	enemies.text = "剩余角怪   %d" % count

func show_result(won: bool) -> void:
	status.text = "庭院已肃清" if won else "骑士倒下了"
	battle_button.text = "再战一场"
	battle_button.show()

func _label(parent: Control, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 33
	parent.add_child(button)
	return button
