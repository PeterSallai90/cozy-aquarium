class_name SaveList
extends Control
## The list of the save slots (#214): one row per slot, a text when there is none, and Close. It
## only shows what it is given and reports what the player pressed.

signal load_requested(file_name: String)
signal delete_requested(file_name: String)
signal close_requested

const ROW_SCENE: PackedScene = preload("res://ui/saves/save_row.tscn")

@onready var _scroll: ScrollContainer = $Center/Box/Layout/Scroll
@onready var _rows: VBoxContainer = $Center/Box/Layout/Scroll/Rows
@onready var _empty: Label = $Center/Box/Layout/EmptyLabel
@onready var _close: Button = $Center/Box/Layout/Footer/CloseButton


func _ready() -> void:
	_close.pressed.connect(func() -> void: close_requested.emit())
	EventBus.language_changed.connect(_on_language_changed)


## Replaces the rows by the given slots, in their order, and puts the focus on the first one.
func show_slots(slots: Array[SaveSlotInfo]) -> void:
	for old: Node in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for info: SaveSlotInfo in slots:
		var row: SaveRow = ROW_SCENE.instantiate() as SaveRow
		row.setup(info)
		row.load_pressed.connect(func(file_name: String) -> void: load_requested.emit(file_name))
		row.delete_pressed.connect(
			func(file_name: String) -> void: delete_requested.emit(file_name)
		)
		_rows.add_child(row)
	_empty.visible = slots.is_empty()
	_scroll.visible = not slots.is_empty()
	show()
	if slots.is_empty():
		_close.grab_focus()
	else:
		(_rows.get_child(0) as SaveRow).focus_load()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_rows()


func _on_language_changed(_language: String) -> void:
	_refresh_rows()


func _refresh_rows() -> void:
	for row: Node in _rows.get_children():
		(row as SaveRow).refresh_texts()
