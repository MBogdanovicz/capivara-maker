class_name DebugHud
extends CanvasLayer
## On-screen readout of the movement values, used to tune the physics.
## Every user-facing string goes through tr() so it is localized.

const LOG_LINES := 8
const STATE_KEYS := {
	Capybara.State.IDLE: &"STATE_IDLE",
	Capybara.State.WALK: &"STATE_WALK",
	Capybara.State.RUN: &"STATE_RUN",
	Capybara.State.SPRINT: &"STATE_SPRINT",
	Capybara.State.SKID: &"STATE_SKID",
	Capybara.State.JUMP: &"STATE_JUMP",
	Capybara.State.SPIN: &"STATE_SPIN",
}

@export var player_path: NodePath

var _player: Capybara
var _stats: Label
var _hint: Label
var _p_bar: ProgressBar
var _input_log: Label
var _log_lines: PackedStringArray = []
var _last_press_ms: Dictionary = {}
var _has_reference_level := false


func _ready() -> void:
	_player = get_node_or_null(player_path) as Capybara
	_has_reference_level = ReferenceLevel.exists()

	var panel := VBoxContainer.new()
	panel.position = Vector2(4, 2)
	add_child(panel)

	_stats = _make_label()
	panel.add_child(_stats)

	_p_bar = ProgressBar.new()
	_p_bar.custom_minimum_size = Vector2(80, 5)
	_p_bar.show_percentage = false
	panel.add_child(_p_bar)

	_input_log = _make_label()
	panel.add_child(_input_log)

	_hint = _make_label()
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 4
	_hint.offset_top = -14
	add_child(_hint)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		visible = not visible


func _input(event: InputEvent) -> void:
	# Raw button log to catch controllers that send one press twice.
	var button := _button_name(event)
	if button.is_empty() or event.is_echo():
		return
	var now := Time.get_ticks_msec()
	var line := "f%d %s %s" % [Engine.get_physics_frames(), button,
			tr(&"HUD_INPUT_DOWN") if event.is_pressed() else tr(&"HUD_INPUT_UP")]
	if event.is_pressed():
		if _last_press_ms.has(button):
			line += " +%dms" % (now - int(_last_press_ms[button]))
		_last_press_ms[button] = now
	line += " " + ",".join(_actions_for(event))
	print(line)
	_log_lines.append(line)
	if _log_lines.size() > LOG_LINES:
		_log_lines.remove_at(0)
	_input_log.text = tr(&"HUD_INPUT_LOG") + "\n" + "\n".join(_log_lines)


func _process(_delta: float) -> void:
	_hint.text = tr(&"HUD_CONTROLS_HINT")
	if _player == null:
		return
	var physics := _player.physics
	_p_bar.max_value = physics.p_meter_max
	_p_bar.value = _player.p_meter
	var lines: PackedStringArray = []
	var room := get_parent()
	if room != null and room.get("level_cleared") == true:
		lines.append(tr(&"HUD_LEVEL_CLEAR"))
	var time_left: Variant = room.get("time_left") if room != null else null
	if time_left is int and time_left > 0:
		lines.append(tr(&"HUD_TIME") % time_left)
	if PackPlay.playing():
		lines.append(tr(&"MAP_EXITS") % [PackPlay.exits_found(PackPlay.level_id), PackPlay.exits_total(PackPlay.level())])
	if _has_reference_level:
		_hint.text += "   " + tr(&"HUD_REFERENCE_HINT")
	lines.append_array([
		tr(&"HUD_STATE") % tr(_state_key(_player.state)),
		tr(&"HUD_POWER") % tr(_power_key(_player.power)),
		tr(&"HUD_COINS") % [_player.coins, _player.lives],
		tr(&"HUD_BIG_COINS") % _player.big_coins,
		tr(&"HUD_RESERVE") % tr(_item_key(_player.reserve.item)),
		tr(&"HUD_SPEED_X") % _player.x_speed,
		tr(&"HUD_SPEED_Y") % _player.y_speed,
		tr(&"HUD_P_METER") % [_player.p_meter, physics.p_meter_max],
		tr(&"HUD_LANGUAGE") % TranslationServer.get_locale(),
		tr(&"HUD_PLAY_OPTIONS") % [tr(ScreenTransition.STYLE_KEYS[ScreenTransition.style]), tr(GameSettings.DEATH_KEYS[GameSettings.death_mode])],
	])
	_stats.text = "\n".join(lines)


static func _state_key(state: Capybara.State) -> StringName:
	return STATE_KEYS.get(state, &"STATE_FALL")


static func _item_key(item: int) -> StringName:
	match item:
		PowerItem.Kind.GUAVA:
			return &"ITEM_GUAVA"
		PowerItem.Kind.PEPPER:
			return &"ITEM_PEPPER"
		PowerItem.Kind.KITE:
			return &"ITEM_KITE"
		_:
			return &"ITEM_NONE"


static func _power_key(power: Capybara.Power) -> StringName:
	match power:
		Capybara.Power.BIG:
			return &"POWER_BIG"
		Capybara.Power.PEPPER:
			return &"POWER_PEPPER"
		Capybara.Power.KITE:
			return &"POWER_KITE"
		_:
			return &"POWER_SMALL"


static func _button_name(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		return "J%d:B%d" % [event.device, event.button_index]
	if event is InputEventKey:
		return OS.get_keycode_string(event.physical_keycode)
	return ""


static func _actions_for(event: InputEvent) -> PackedStringArray:
	var names: PackedStringArray = []
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action, true):
			names.append(String(action))
	return names


static func _make_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override(&"font_size", 8)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 2)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Text is translated manually.
	return label
