class_name ChoicePrompt
extends CanvasLayer
## A small in-game menu: a title and a column of choices (save the game?,
## retry?, continue?). The game pauses while it shows. Arrows or the d-pad
## move between the choices; jump, spin jump or accept picks one; mouse and
## touch press them directly.

signal chosen(index: int)

var _buttons: Array[Button] = []
var _paused_here := false


## Shows the prompt over `parent`'s scene and calls `done` with the index
## picked.
static func ask(parent: Node, title: String, choices: Array[String], done: Callable) -> ChoicePrompt:
	var prompt := ChoicePrompt.new()
	prompt.chosen.connect(done)
	prompt._build(title, choices)
	parent.add_child(prompt)
	return prompt


func _build(title: String, choices: Array[String]) -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.theme = EditorPanel.make_theme()
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	for index in choices.size():
		var button := Button.new()
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.text = choices[index]
		button.pressed.connect(pick.bind(index))
		column.add_child(button)
		_buttons.append(button)


func _ready() -> void:
	if not get_tree().paused:
		get_tree().paused = true
		_paused_here = true
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"jump") or event.is_action_pressed(&"spin_jump"):
		for index in _buttons.size():
			if _buttons[index].has_focus():
				get_viewport().set_input_as_handled()
				pick(index)
				return


## Picks choice `index`: the prompt closes and the game goes on.
func pick(index: int) -> void:
	if is_queued_for_deletion():
		return
	if _paused_here:
		get_tree().paused = false
	queue_free()
	chosen.emit(index)
