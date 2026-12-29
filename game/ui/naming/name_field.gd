class_name NameField
extends LineEdit
## The text field of a name (#69 R2): typing and pasting stay inside NameRules.MAX_LENGTH without
## splitting a visible character. LineEdit.max_length is not used, because it cuts a text set by
## code and cuts a paste before it is cleaned; so every way into the field that skips these checks
## (context menu, middle-click paste, drag and drop, Unicode entry) is off. Enter emits submitted,
## Esc emits cancelled; while an input method composes, both and paste are left to the engine.

signal submitted
signal cancelled

## Returns the clipboard text; a test injects its own, so the real clipboard is never touched.
var clipboard_reader: Callable = func() -> String: return DisplayServer.clipboard_get()

## The process frame in which a typed character did not fit: the rest of that frame is dropped,
## so no tail of a joined emoji stays behind.
var _overflow_frame: int = -1


func _init() -> void:
	context_menu_enabled = false
	middle_mouse_paste_enabled = false
	drag_and_drop_selection_enabled = false


func _gui_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or has_ime_text():
		return
	if key.is_action_pressed(&"ui_cancel"):
		accept_event()
		cancelled.emit()
	elif key.is_action_pressed(&"ui_text_submit", false, true):
		accept_event()
		submitted.emit()
	elif key.is_action_pressed(&"ui_paste", true, true):
		accept_event()
		_paste()
	elif InputMap.has_action(&"ui_unicode_start") and key.is_action(&"ui_unicode_start", true):
		accept_event()
	elif _types_a_character(key):
		_type(String.chr(key.unicode))


## Ctrl and Alt together are AltGr, which types characters.
func _types_a_character(key: InputEventKey) -> bool:
	if not editable or not is_editing() or key.unicode < 32 or key.keycode == KEY_DELETE:
		return false
	return not key.meta_pressed and (not key.ctrl_pressed or key.alt_pressed)


## A character that fits is left to the engine.
func _type(character: String) -> void:
	if Engine.get_process_frames() == _overflow_frame:
		accept_event()
		return
	var start: int = get_selection_from_column() if has_selection() else caret_column
	var end: int = get_selection_to_column() if has_selection() else caret_column
	var before: String = text.left(start)
	if NameRules.fit(before, character, text.substr(end)) == before + character:
		return
	accept_event()
	_overflow_frame = Engine.get_process_frames()
	_insert(character)


func _paste() -> void:
	if not editable:
		return
	var start: int = get_selection_from_column() if has_selection() else caret_column
	var pasted: String = NameRules.clean_insert(str(clipboard_reader.call()), text.left(start))
	if not pasted.is_empty():
		_insert(pasted)


## Puts what fits of `inserted` in place of the selection, as one undo step.
func _insert(inserted: String) -> void:
	var start: int = get_selection_from_column() if has_selection() else caret_column
	var end: int = get_selection_to_column() if has_selection() else caret_column
	var before: String = text.left(start)
	var fitted: String = NameRules.fit(before, inserted, text.substr(end))
	if fitted == before and start == end:
		return
	deselect()
	if end > start:
		delete_text(start, end)
	if fitted.length() < before.length():
		delete_text(fitted.length(), before.length())
		caret_column = fitted.length()
	else:
		caret_column = before.length()
		insert_text_at_caret(fitted.substr(before.length()))
	_add_undo_step()


## A change made by code is not an undo step of its own. Inserting a character from the menu is
## one, and taking it out again by code adds none, so Ctrl+Z and Ctrl+Y treat the change as typed.
func _add_undo_step() -> void:
	menu_option(MENU_INSERT_ZWJ)
	delete_text(caret_column - 1, caret_column)
