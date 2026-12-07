class_name DebugHud
extends CanvasLayer
## On-screen readout of the movement values, used to tune the physics.
## Every user-facing string goes through tr() so it is localized.

@export var player_path: NodePath

var _player: Capybara
var _stats: Label
var _hint: Label
var _p_bar: ProgressBar


func _ready() -> void:
	_player = get_node_or_null(player_path) as Capybara

	var panel := VBoxContainer.new()
	panel.position = Vector2(4, 2)
	add_child(panel)

	_stats = _make_label()
	panel.add_child(_stats)

	_p_bar = ProgressBar.new()
	_p_bar.custom_minimum_size = Vector2(80, 5)
	_p_bar.show_percentage = false
	panel.add_child(_p_bar)

	_hint = _make_label()
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 4
	_hint.offset_top = -14
	add_child(_hint)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		visible = not visible


func _process(_delta: float) -> void:
	_hint.text = tr(&"HUD_CONTROLS_HINT")
	if _player == null:
		return
	var physics := _player.physics
	_p_bar.max_value = physics.p_meter_max
	_p_bar.value = _player.p_meter
	_stats.text = "\n".join([
		tr(&"HUD_STATE") % tr(_state_key(_player.state)),
		tr(&"HUD_POWER") % tr(_power_key(_player.power)),
		tr(&"HUD_COINS") % [_player.coins, _player.lives],
		tr(&"HUD_SPEED_X") % _player.x_speed,
		tr(&"HUD_SPEED_Y") % _player.y_speed,
		tr(&"HUD_P_METER") % [_player.p_meter, physics.p_meter_max],
		tr(&"HUD_LANGUAGE") % TranslationServer.get_locale(),
	])


static func _state_key(state: Capybara.State) -> StringName:
	match state:
		Capybara.State.IDLE:
			return &"STATE_IDLE"
		Capybara.State.WALK:
			return &"STATE_WALK"
		Capybara.State.RUN:
			return &"STATE_RUN"
		Capybara.State.SPRINT:
			return &"STATE_SPRINT"
		Capybara.State.SKID:
			return &"STATE_SKID"
		Capybara.State.JUMP:
			return &"STATE_JUMP"
		Capybara.State.SPIN:
			return &"STATE_SPIN"
		_:
			return &"STATE_FALL"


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


static func _make_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override(&"font_size", 8)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 2)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Text is translated manually.
	return label
