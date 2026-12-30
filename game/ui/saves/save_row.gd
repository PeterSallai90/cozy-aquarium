class_name SaveRow
extends PanelContainer
## One slot of the save list or of the slot picker (#241): its mark, name, date or error text, and
## the buttons of that screen: Load and Delete, or "Save here". It decides nothing.

signal load_pressed(file_name: String)
signal delete_pressed(file_name: String)
signal choose_pressed(info: SaveSlotInfo)

var _info: SaveSlotInfo = null
var _texts: SaveTexts = SaveTexts.new()
## A row of the slot picker.
var _choosing: bool = false
var _is_current: bool = false

@onready var _mark: Label = $Layout/Texts/MarkLabel
@onready var _name: Label = $Layout/Texts/NameLabel
@onready var _detail: Label = $Layout/Texts/DetailLabel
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
	_name.tooltip_text = _info.aquarium_name
	_mark.visible = _info.is_autosave or _is_current
	_load.visible = not _choosing
	_delete.visible = not _choosing
	_choose.visible = _choosing
	# Disabled but focusable, so that the keys reach the row and its error text can be read.
	_choose.disabled = not [SaveResult.Kind.OK, SaveResult.Kind.DAMAGED].has(_info.kind)
	refresh_texts()


func focus_load() -> void:
	_load.grab_focus()


func get_file_name() -> String:
	return _info.file_name


## The "Save here" button of a picker row.
func get_choose_button() -> Button:
	return _choose


## Builds the label and the date again in the current language.
func refresh_texts() -> void:
	_mark.text = tr("save.slot.current") if _is_current else tr("save.list.autosave")
	_name.text = _texts.aquarium_label(_info.aquarium_name)
	if _info.kind != SaveResult.Kind.OK:
		_detail.text = _texts.error_text(_info.kind)
	else:
		_detail.text = _texts.date_label(_info.modified)
