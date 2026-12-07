class_name MessageBox
extends CanvasLayer
## A message shown by a message block (the reference game's info box). The
## game pauses while it is open; jump, spin or run closes it after a short
## moment, so a held button does not skip it.

const MIN_OPEN_FRAMES := 16

var _panel: PanelContainer
var _label: Label
var _hint: Label
var _open_frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.2
	_panel.anchor_right = 0.8
	_panel.anchor_top = 0.2
	_panel.anchor_bottom = 0.55
	add_child(_panel)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_label)
	_hint = Label.new()
	_hint.text = &"MESSAGE_CLOSE"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.modulate = Color(1, 1, 1, 0.6)
	box.add_child(_hint)
	visible = false


func is_open() -> bool:
	return visible


func open(text_id: StringName) -> void:
	_label.text = tr(text_id)
	_open_frames = 0
	visible = true
	get_tree().paused = true


func _physics_process(_delta: float) -> void:
	if not visible:
		return
	_open_frames += 1
	if _open_frames < MIN_OPEN_FRAMES:
		return
	if Input.is_action_just_pressed(&"jump") or Input.is_action_just_pressed(&"spin_jump") \
			or Input.is_action_just_pressed(&"run"):
		visible = false
		get_tree().paused = false
