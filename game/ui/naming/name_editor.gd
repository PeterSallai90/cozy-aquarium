class_name NameEditor
extends VBoxContainer
## The rename control of a panel (#69): a Rename button; while open a NameField with Done and
## Cancel in place of the panel's name label. It only reports the cleaned new name; the panel runs
## the command, and the model's signal comes back through show_name, which closes the field. So a
## busy or refused command leaves the field open. It knows nothing about fish or aquariums.

signal rename_requested(new_name: String)
## The field opened or closed: the panel wires its Tab order again.
signal open_changed

var _name_label: Label = null
var _subject: String = ""
var _stored: String = ""
var _opened_text: String = ""
var _open: bool = false
var _confirming: bool = false

@onready var _rename: Button = $RenameButton
@onready var _field: NameField = $NameField
@onready var _buttons: Control = $Buttons
@onready var _done: Button = $Buttons/DoneButton
@onready var _cancel: Button = $Buttons/CancelButton


func _ready() -> void:
	_rename.pressed.connect(_on_rename_pressed)
	_done.pressed.connect(_confirm)
	_cancel.pressed.connect(_on_cancelled)
	_field.submitted.connect(_confirm)
	_field.cancelled.connect(_on_cancelled)


## The label that shows the name; it is hidden while the field is open.
func set_name_label(label: Label) -> void:
	_name_label = label


## Optional: the given button replaces the inner Rename button, so that the field opens in place of
## the name while the button sits elsewhere.
func use_rename_button(button: Button) -> void:
	_rename.pressed.disconnect(_on_rename_pressed)
	_rename.hide()
	_rename = button
	_rename.pressed.connect(_on_rename_pressed)


## Call on every refresh of the panel. An open field stays, with its typed text, unless another
## subject is shown or the stored name changed from outside.
func show_name(subject: String, stored: String, placeholder: String) -> void:
	if _open and (subject != _subject or stored != _stored):
		close(_confirming)
	_subject = subject
	_stored = stored
	_field.placeholder_text = placeholder


func is_open() -> bool:
	return _open


## The controls of the editor that are in the Tab order now.
func get_focus_controls() -> Array[Control]:
	var result: Array[Control] = []
	if not visible:
		return result
	if _open:
		result.append_array([_field, _done, _cancel])
	else:
		result.append(_rename)
	return result


func has_focus_inside() -> bool:
	if not is_inside_tree():
		return false
	var owner_control: Control = get_viewport().gui_get_focus_owner()
	return owner_control != null and is_ancestor_of(owner_control)


## Closes without a command. The focus goes to Rename when it was in the editor or when the player
## confirmed or cancelled, never while the panel is being hidden.
func close(focus_rename: bool = false) -> void:
	if not _open:
		return
	var had_focus: bool = has_focus_inside()
	_set_open(false)
	if (had_focus or focus_rename) and is_visible_in_tree():
		_rename.grab_focus()
	open_changed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		close()


## Esc while the focus is not in the field (there the field reads it itself). A dialog and a
## running drag take Esc first.
func _unhandled_input(event: InputEvent) -> void:
	if not _open or not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	if WorldInput.is_blocked(get_tree()) or WorldInput.is_gesture_running(get_tree()):
		return
	get_viewport().set_input_as_handled()
	_on_cancelled()


func _set_open(open: bool) -> void:
	_open = open
	_rename.visible = not open
	_field.visible = open
	_buttons.visible = open
	size_flags_horizontal = Control.SIZE_EXPAND_FILL if open else Control.SIZE_SHRINK_END
	if _name_label != null:
		_name_label.visible = not open


func _on_rename_pressed() -> void:
	if _open:
		return
	_set_open(true)
	_opened_text = "" if _is_blank_name(_stored) else NameRules.single_line(_stored)
	_field.open_with(_opened_text)
	_field.grab_focus()
	_field.edit()
	_field.select_all()
	open_changed.emit()


func _is_blank_name(stored: String) -> bool:
	return NameRules.is_blank(NameRules.single_line(stored))


## An untouched field or a cleaned name equal to the stored one changes nothing.
func _confirm() -> void:
	if not _open:
		return
	var cleaned: String = NameRules.clean(_field.text)
	if _field.text == _opened_text or cleaned == _stored:
		close(true)
		return
	_confirming = true
	rename_requested.emit(cleaned)
	_confirming = false


func _on_cancelled() -> void:
	close(true)
