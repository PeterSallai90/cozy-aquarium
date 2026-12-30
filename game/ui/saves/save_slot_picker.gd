class_name SaveSlotPicker
extends Control
## Where to save (#241): "New save", one row for each manual slot, and Cancel. It only shows what
## it is given and reports what the player pressed.

signal new_requested
signal slot_requested(info: SaveSlotInfo)
signal cancel_requested

const ROW_SCENE: PackedScene = preload("res://ui/saves/save_row.tscn")

@onready var _new: Button = $Center/Box/Layout/NewButton
@onready var _scroll: ScrollContainer = $Center/Box/Layout/Scroll
@onready var _rows: VBoxContainer = $Center/Box/Layout/Scroll/Rows
@onready var _cancel: Button = $Center/Box/Layout/Footer/CancelButton


func _ready() -> void:
	_new.pressed.connect(func() -> void: new_requested.emit())
	_cancel.pressed.connect(func() -> void: cancel_requested.emit())
	EventBus.language_changed.connect(_on_language_changed)


## Replaces the rows by the manual slots among `slots`, in their order, marks `own_slot` as the
## current save and puts the focus on "New save".
func show_slots(slots: Array[SaveSlotInfo], own_slot: String) -> void:
	for old: Node in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for info: SaveSlotInfo in slots:
		if info.is_autosave:
			continue
		var row: SaveRow = ROW_SCENE.instantiate() as SaveRow
		row.setup_choice(info, info.file_name == own_slot)
		row.choose_pressed.connect(func(chosen: SaveSlotInfo) -> void: slot_requested.emit(chosen))
		_rows.add_child(row)
		row.get_choose_button().focus_entered.connect(_reveal.bind(row))
	_wire_focus()
	show()
	_scroll.scroll_vertical = 0
	focus_new()


func focus_new() -> void:
	_new.grab_focus()


## The focus on "Save here" of that slot; on "New save" when it has no row.
func focus_slot(file_name: String) -> void:
	for row: Node in _rows.get_children():
		if (row as SaveRow).get_file_name() == file_name:
			(row as SaveRow).get_choose_button().grab_focus()
			return
	focus_new()


## Scrolls the whole row into view, not only its button, so that all its text can be read. Rows
## that were just made have no place yet, so it is done again a frame later. A pointer press leaves
## the list where it is: a button that moved away before the release would lose the click.
func _reveal(row: SaveRow) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_scroll.ensure_control_visible(row)
	await get_tree().process_frame
	if is_instance_valid(row) and row.get_choose_button().has_focus():
		_scroll.ensure_control_visible(row)


## One column from "New save" through the rows to Cancel: each arrow moves one step, disabled rows
## included, and Tab goes round without leaving the picker.
func _wire_focus() -> void:
	var order: Array[Button] = [_new]
	for row: Node in _rows.get_children():
		order.append((row as SaveRow).get_choose_button())
	order.append(_cancel)
	var count: int = order.size()
	for index: int in count:
		var button: Button = order[index]
		var self_path: NodePath = button.get_path_to(button)
		button.focus_next = button.get_path_to(order[(index + 1) % count])
		button.focus_previous = button.get_path_to(order[(index - 1 + count) % count])
		button.focus_neighbor_top = button.get_path_to(order[maxi(index - 1, 0)])
		button.focus_neighbor_bottom = button.get_path_to(order[mini(index + 1, count - 1)])
		button.focus_neighbor_left = self_path
		button.focus_neighbor_right = self_path


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_rows()


func _on_language_changed(_language: String) -> void:
	_refresh_rows()


func _refresh_rows() -> void:
	for row: Node in _rows.get_children():
		(row as SaveRow).refresh_texts()
