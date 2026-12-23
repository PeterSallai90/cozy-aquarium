class_name AquariumSession
extends RefCounted
## Which save slot the open aquarium belongs to and whether it is unsaved (ADR 0018). Saving,
## loading and deleting do not edit the aquarium, so none of them is a Command; a load replaces
## the model through SaveStore.load_into.

## What a load has to ask first: nothing, to save or give up the changes, or to go back to the
## last save of the same slot.
enum Question { NONE, LEAVE, REVERT }

## The content is compared with this stamp in place of the save time.
const _COMPARE_STAMP: String = "2000-01-01T00:00:00Z"

var _model: AquariumModel = null
var _history: CommandHistory = null
var _slots: SaveSlots = null
var _store: SaveStore = null
var _codec: SaveCodec = SaveCodec.new()
var _own_slot: String = ""
## Hash of the content at the last start, save or load; empty when there is none to go by.
var _baseline: String = ""


func _init(
	model: AquariumModel, history: CommandHistory, slots: SaveSlots, store: SaveStore
) -> void:
	_model = model
	_history = history
	_slots = slots
	_store = store
	_baseline = _content_hash()


## The file name of the slot the aquarium came from or was saved to; empty without one.
func get_own_slot() -> String:
	return _own_slot


## Judged by content, so a change that was undone again is not unsaved. Costs one encode: ask at
## a decision, not every frame.
func is_unsaved() -> bool:
	return _baseline.is_empty() or _content_hash() != _baseline


func question_for_load(file_name: String) -> Question:
	if not is_unsaved():
		return Question.NONE
	return Question.REVERT if file_name == _own_slot else Question.LEAVE


## Writes over the own slot. Without one, or when it now holds a file of a newer game version,
## a new slot is made.
func save() -> SaveResult:
	if _own_slot.is_empty() or _slots.kind_of(_own_slot) == SaveResult.Kind.NEWER_VERSION:
		return save_copy()
	return _save_to(_own_slot)


## Writes a new slot, which becomes the own slot.
func save_copy() -> SaveResult:
	return _save_to(_slots.new_file_name())


## Replaces the aquarium by the slot; on any failure nothing changes. After a success the order
## is model_reset, history_changed(false, false), EventBus.aquarium_opened.
func load_slot(file_name: String) -> SaveResult:
	var result: SaveResult = _store.load_into(_slots.path_of(file_name), _model, _history)
	if result.is_ok():
		_own_slot = file_name
		_baseline = _content_hash()
		EventBus.aquarium_opened.emit()
	return result


## Deleting the own slot leaves the aquarium open, without a slot and unsaved.
func delete_slot(file_name: String) -> Error:
	var error: Error = _slots.delete(file_name)
	if error == OK and file_name == _own_slot:
		_own_slot = ""
		_baseline = ""
	return error


func _save_to(file_name: String) -> SaveResult:
	var result: SaveResult = _store.save(_model, _slots.path_of(file_name))
	if result.is_ok():
		_slots.forget(file_name)
		_own_slot = file_name
		_baseline = _content_hash()
	return result


func _content_hash() -> String:
	var encoded: SaveResult = _codec.encode(_model, _COMPARE_STAMP)
	return encoded.text.sha256_text() if encoded.is_ok() else ""
