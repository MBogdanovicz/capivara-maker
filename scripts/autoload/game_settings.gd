extends Node
## Global settings: input bindings and language.
##
## Registered as the `GameSettings` autoload. Input actions are created in code
## (instead of the project.godot input map) so default bindings live in one
## readable place and can later be rebound and saved from a settings menu.

signal locale_changed(locale: String)

## Locales the game ships with. The first entry is the fallback.
const SUPPORTED_LOCALES: Array[String] = ["en", "pt_BR"]
const SETTINGS_PATH := "user://settings.cfg"

## action name -> list of default events (keys use physical keycodes so the
## layout matches on AZERTY/ABNT/etc. keyboards).
var _default_bindings := {
	&"move_left": [_key(KEY_LEFT), _key(KEY_A), _joy_button(JOY_BUTTON_DPAD_LEFT), _joy_axis(JOY_AXIS_LEFT_X, -1.0)],
	&"move_right": [_key(KEY_RIGHT), _key(KEY_D), _joy_button(JOY_BUTTON_DPAD_RIGHT), _joy_axis(JOY_AXIS_LEFT_X, 1.0)],
	&"move_up": [_key(KEY_UP), _key(KEY_W), _joy_button(JOY_BUTTON_DPAD_UP), _joy_axis(JOY_AXIS_LEFT_Y, -1.0)],
	&"move_down": [_key(KEY_DOWN), _key(KEY_S), _joy_button(JOY_BUTTON_DPAD_DOWN), _joy_axis(JOY_AXIS_LEFT_Y, 1.0)],
	&"jump": [_key(KEY_Z), _key(KEY_SPACE), _key(KEY_K), _joy_button(JOY_BUTTON_A)],
	&"spin_jump": [_key(KEY_C), _key(KEY_I), _joy_button(JOY_BUTTON_B)],
	&"run": [_key(KEY_X), _key(KEY_J), _joy_button(JOY_BUTTON_X)],
	&"run_alt": [_key(KEY_SHIFT), _key(KEY_U), _joy_button(JOY_BUTTON_Y), _joy_button(JOY_BUTTON_RIGHT_SHOULDER)],
	&"reserve_item": [_key(KEY_Q), _key(KEY_O), _joy_button(JOY_BUTTON_BACK)],
	&"reset_player": [_key(KEY_R), _joy_button(JOY_BUTTON_START)],
	&"toggle_language": [_key(KEY_L), _joy_button(JOY_BUTTON_LEFT_SHOULDER)],
	&"toggle_debug": [_key(KEY_F3)],
	&"toggle_editor": [_key(KEY_F2)],
}

var _config := ConfigFile.new()


func _ready() -> void:
	register_input_actions()
	_config.load(SETTINGS_PATH)  # Missing file is fine: defaults are used.
	var saved: String = _config.get_value("general", "locale", "")
	set_locale(saved if saved != "" else detect_system_locale(), false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_language"):
		cycle_locale()
		get_viewport().set_input_as_handled()


## Creates every action that does not exist yet. Safe to call more than once.
func register_input_actions() -> void:
	for action: StringName in _default_bindings:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for event: InputEvent in _default_bindings[action]:
			InputMap.action_add_event(action, event)


## Picks the best supported locale for the operating system language.
func detect_system_locale() -> String:
	var language := OS.get_locale_language()
	if language == "pt":
		return "pt_BR"
	return SUPPORTED_LOCALES[0]


func set_locale(locale: String, save := true) -> void:
	if not (locale in SUPPORTED_LOCALES):
		locale = SUPPORTED_LOCALES[0]
	TranslationServer.set_locale(locale)
	if save:
		_config.set_value("general", "locale", locale)
		_config.save(SETTINGS_PATH)
	locale_changed.emit(locale)


func cycle_locale() -> void:
	var current := SUPPORTED_LOCALES.find(TranslationServer.get_locale())
	set_locale(SUPPORTED_LOCALES[(current + 1) % SUPPORTED_LOCALES.size()])


static func _key(physical_keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = physical_keycode
	return event


static func _joy_button(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


static func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event
