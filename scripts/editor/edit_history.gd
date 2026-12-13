class_name EditHistory
extends RefCounted
## Undo and redo for the editors. Each step is a list of changes (one brush
## stroke, one placed sprite...); the editor knows how to apply a change
## forward or back.

const LIMIT := 300

var _undo: Array[Array] = []
var _redo: Array[Array] = []


func push(changes: Array) -> void:
	if changes.is_empty():
		return
	_undo.append(changes)
	if _undo.size() > LIMIT:
		_undo.pop_front()
	_redo.clear()


## The step to undo (now redoable), or [] when there is none.
func take_undo() -> Array:
	if _undo.is_empty():
		return []
	var step: Array = _undo.pop_back()
	_redo.append(step)
	return step


## The step to redo (now undoable again), or [] when there is none.
func take_redo() -> Array:
	if _redo.is_empty():
		return []
	var step: Array = _redo.pop_back()
	_undo.append(step)
	return step


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func clear() -> void:
	_undo.clear()
	_redo.clear()
