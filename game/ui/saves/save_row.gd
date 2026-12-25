class_name SaveRow
extends PanelContainer
## One slot of the save list: the autosave mark, name, date or error text, Load and Delete. It
## decides nothing.

signal load_pressed(file_name: String)
signal delete_pressed(file_name: String)

var _info: SaveSlotInfo = null
var _texts: SaveTexts = SaveTexts.new()

@onready var _autosave: Label = $Layout/Texts/AutosaveLabel
@onready var _name: Label = $Layout/Texts/NameLabel
@onready var _detail: Label = $Layout/Texts/DetailLabel
@onready var _load: Button = $Layout/LoadButton
@onready var _delete: Button = $Layout/DeleteButton


## Before the row enters the tree.
func setup(info: SaveSlotInfo) -> void:
	_info = info


func _ready() -> void:
	_load.pressed.connect(func() -> void: load_pressed.emit(_info.file_name))
	_delete.pressed.connect(func() -> void: delete_pressed.emit(_info.file_name))
	_name.tooltip_text = _info.aquarium_name
	_autosave.visible = _info.is_autosave
	refresh_texts()


func focus_load() -> void:
	_load.grab_focus()


## Builds the label and the date again in the current language.
func refresh_texts() -> void:
	_autosave.text = tr("save.list.autosave")
	_name.text = _texts.aquarium_label(_info.aquarium_name)
	if _info.kind != SaveResult.Kind.OK:
		_detail.text = _texts.error_text(_info.kind)
	elif _info.modified.is_empty():
		_detail.text = tr("datetime.unknown")
	else:
		_detail.text = Localization.local_format().format_datetime(_info.modified)
