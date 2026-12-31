class_name SaveNameStep
extends Control
## The name of a new save (#242 G5 to G8): a field, empty, with the aquarium name as placeholder,
## and Save and Cancel. It only reports the cleaned text; naming is optional.

signal confirmed(label: String)
signal cancelled

var _aquarium_name: String = ""
var _texts: SaveTexts = SaveTexts.new()

@onready var _field: NameField = $Center/Box/Layout/NameField
@onready var _save: Button = $Center/Box/Layout/Buttons/SaveButton
@onready var _cancel: Button = $Center/Box/Layout/Buttons/CancelButton


func _ready() -> void:
	_save.pressed.connect(_confirm)
	_cancel.pressed.connect(func() -> void: cancelled.emit())
	_field.submitted.connect(_confirm)
	_field.cancelled.connect(func() -> void: cancelled.emit())
	EventBus.language_changed.connect(_on_language_changed)
	_wire_focus()


## Shows the step with an empty field that has the focus.
func open(aquarium_name: String) -> void:
	_aquarium_name = aquarium_name
	_field.open_with("")
	_refresh_texts()
	show()
	focus_field()


func focus_field() -> void:
	_field.grab_focus()
	_field.edit()


func _confirm() -> void:
	confirmed.emit(NameRules.clean(_field.text))


## Tab goes round the three controls; the arrows do not leave the step.
func _wire_focus() -> void:
	var order: Array[Control] = [_field, _save, _cancel]
	var count: int = order.size()
	for index: int in count:
		var control: Control = order[index]
		control.focus_next = control.get_path_to(order[(index + 1) % count])
		control.focus_previous = control.get_path_to(order[(index - 1 + count) % count])
	_set_neighbors(_field, _field, _field, _field, _save)
	_set_neighbors(_save, _save, _cancel, _field, _save)
	_set_neighbors(_cancel, _save, _cancel, _field, _cancel)


static func _set_neighbors(
	control: Control, left: Control, right: Control, above: Control, below: Control
) -> void:
	control.focus_neighbor_left = control.get_path_to(left)
	control.focus_neighbor_right = control.get_path_to(right)
	control.focus_neighbor_top = control.get_path_to(above)
	control.focus_neighbor_bottom = control.get_path_to(below)


## The title and the buttons translate themselves; the placeholder is built here.
func _refresh_texts() -> void:
	_field.placeholder_text = _texts.aquarium_label(_aquarium_name)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()


func _on_language_changed(_language: String) -> void:
	_refresh_texts()
