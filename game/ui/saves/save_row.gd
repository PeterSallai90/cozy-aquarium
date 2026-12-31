class_name SaveRow
extends PanelContainer
## One slot of the save list or of the slot picker (#241): its mark, names, date or error text, and
## the buttons of that screen: Load and Delete, or "Save here". A save that loads shows its label,
## or else the aquarium name, and the aquarium name below (#242); in the list a manual one can be
## renamed. It decides nothing.

signal load_pressed(file_name: String)
signal delete_pressed(file_name: String)
signal choose_pressed(info: SaveSlotInfo)
signal rename_requested(file_name: String, label: String)

var _info: SaveSlotInfo = null
var _texts: SaveTexts = SaveTexts.new()
## A row of the slot picker.
var _choosing: bool = false
var _is_current: bool = false
## A manual save that loads, in the list.
var _renamable: bool = false

@onready var _picture: SavePicture = $Layout/SavePicture
@onready var _mark: Label = $Layout/Texts/MarkLabel
@onready var _name: Label = $Layout/Texts/NameLabel
@onready var _editor: NameEditor = $Layout/Texts/NameEditor
@onready var _field: NameField = $Layout/Texts/NameEditor/NameField
@onready var _aquarium: Label = $Layout/Texts/AquariumLabel
@onready var _detail: Label = $Layout/Texts/DetailLabel
@onready var _rename: Button = $Layout/RenameSaveButton
@onready var _load: Button = $Layout/LoadButton
@onready var _delete: Button = $Layout/DeleteButton
@onready var _choose: Button = $Layout/ChooseButton


## Before the row enters the tree.
func setup(info: SaveSlotInfo) -> void:
	_info = info


## Instead of setup(), for a row of the slot picker.
func setup_choice(info: SaveSlotInfo, is_current: bool) -> void:
	setup(info)
	_choosing = true
	_is_current = is_current


func _ready() -> void:
	_load.pressed.connect(func() -> void: load_pressed.emit(_info.file_name))
	_delete.pressed.connect(func() -> void: delete_pressed.emit(_info.file_name))
	_choose.pressed.connect(func() -> void: choose_pressed.emit(_info))
	_renamable = not _choosing and not _info.is_autosave and _info.kind == SaveResult.Kind.OK
	_picture.show_picture(_info.picture)
	_editor.set_name_label(_name)
	_editor.use_rename_button(_rename)
	_editor.rename_requested.connect(
		func(label: String) -> void: rename_requested.emit(_info.file_name, label)
	)
	_field.gui_input.connect(_on_field_input)
	_editor.visible = _renamable
	_rename.visible = _renamable
	_aquarium.visible = _info.kind == SaveResult.Kind.OK
	_mark.visible = _info.is_autosave or _is_current
	_load.visible = not _choosing
	_delete.visible = not _choosing
	_choose.visible = _choosing
	# Disabled but focusable, so that the keys reach the row and its error text can be read.
	_choose.disabled = not [SaveResult.Kind.OK, SaveResult.Kind.DAMAGED].has(_info.kind)
	refresh_texts()


## Up and down leave the open field, which would keep them for its caret. The signal comes before
## the field reads the key.
func _on_field_input(event: InputEvent) -> void:
	var up: bool = event.is_action_pressed(&"ui_up")
	if not (up or event.is_action_pressed(&"ui_down")) or _field.has_ime_text():
		return
	var target: Control = _field.find_valid_focus_neighbor(SIDE_TOP if up else SIDE_BOTTOM)
	if target != null and target != _field:
		_field.accept_event()
		target.grab_focus()


func focus_load() -> void:
	_load.grab_focus()


func get_file_name() -> String:
	return _info.file_name


## The "Save here" button of a picker row.
func get_choose_button() -> Button:
	return _choose


## The stored label after a rename; an open field closes with the focus on Rename.
func set_label(label: String) -> void:
	_info.label = label
	refresh_texts()


func get_editor() -> NameEditor:
	return _editor


## The controls of the row in the order of the keys, for a row of the list.
func get_focus_controls() -> Array[Control]:
	var result: Array[Control] = _editor.get_focus_controls()
	result.append_array([_load, _delete])
	return result


## Builds the label and the date again in the current language.
func refresh_texts() -> void:
	_mark.text = tr("save.slot.current") if _is_current else tr("save.list.autosave")
	_name.text = _texts.slot_name(_info)
	_aquarium.text = _texts.aquarium_label(_info.aquarium_name)
	# The full stored text of each line; where nothing is stored, the shown text.
	var stored_aquarium: String = _info.aquarium_name
	if _info.kind == SaveResult.Kind.OK and NameRules.is_blank(stored_aquarium):
		stored_aquarium = _aquarium.text
	_aquarium.tooltip_text = stored_aquarium
	var labelled: bool = not NameRules.is_blank(NameRules.single_line(_info.label))
	_name.tooltip_text = _info.label if labelled else stored_aquarium
	if _renamable:
		_editor.show_name(_info.file_name, _info.label, _aquarium.text)
	if _info.kind != SaveResult.Kind.OK:
		_detail.text = _texts.error_text(_info.kind)
	else:
		_detail.text = _texts.date_label(_info.modified)
