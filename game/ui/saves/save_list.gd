class_name SaveList
extends Control
## The list of the save slots (#214): one row per slot, a text when there is none, and Close. It
## only shows what it is given and reports what the player pressed. At most one row has its name
## field open (#242).

signal load_requested(file_name: String)
signal delete_requested(file_name: String)
signal close_requested
signal rename_requested(file_name: String, label: String)

const ROW_SCENE: PackedScene = preload("res://ui/saves/save_row.tscn")

@onready var _scroll: ScrollContainer = $Center/Box/Layout/Scroll
@onready var _rows: VBoxContainer = $Center/Box/Layout/Scroll/Rows
@onready var _empty: Label = $Center/Box/Layout/EmptyLabel
@onready var _close: Button = $Center/Box/Layout/Footer/CloseButton


func _ready() -> void:
	_close.pressed.connect(_on_close_pressed)
	EventBus.language_changed.connect(_on_language_changed)


## Replaces the rows by the given slots, in their order, and puts the focus on the first one.
func show_slots(slots: Array[SaveSlotInfo]) -> void:
	_discard_fields()
	for old: Node in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for info: SaveSlotInfo in slots:
		var row: SaveRow = ROW_SCENE.instantiate() as SaveRow
		row.setup(info)
		row.load_pressed.connect(_on_load_pressed)
		row.delete_pressed.connect(_on_delete_pressed)
		row.rename_requested.connect(
			func(file_name: String, label: String) -> void: rename_requested.emit(file_name, label)
		)
		_rows.add_child(row)
		row.get_editor().open_changed.connect(_on_field_changed.bind(row))
	_empty.visible = slots.is_empty()
	_scroll.visible = not slots.is_empty()
	_wire_focus()
	show()
	if slots.is_empty():
		_close.grab_focus()
	else:
		(_rows.get_child(0) as SaveRow).focus_load()


## Shows the new label in the row of that slot, without a rebuild of the list.
func set_label(file_name: String, label: String) -> void:
	for row: SaveRow in _get_rows():
		if row.get_file_name() == file_name:
			row.set_label(label)


## Closes an open name field without writing, with the focus on its Rename button. True when one
## was open.
func cancel_rename() -> bool:
	for row: SaveRow in _get_rows():
		if row.get_editor().is_open():
			row.get_editor().close(true)
			return true
	return false


## Closes every open field but that of `keep`; the focus stays where it is, unless it was inside.
func _discard_fields(keep: SaveRow = null) -> void:
	for row: SaveRow in _get_rows():
		if row != keep:
			row.get_editor().close()


func _get_rows() -> Array[SaveRow]:
	var result: Array[SaveRow] = []
	for node: Node in _rows.get_children():
		if not node.is_queued_for_deletion():
			result.append(node as SaveRow)
	return result


func _on_load_pressed(file_name: String) -> void:
	_discard_fields()
	load_requested.emit(file_name)


func _on_delete_pressed(file_name: String) -> void:
	_discard_fields()
	delete_requested.emit(file_name)


func _on_close_pressed() -> void:
	_discard_fields()
	close_requested.emit()


func _on_field_changed(row: SaveRow) -> void:
	var opened: bool = row.get_editor().is_open()
	if opened:
		_discard_fields(row)
	_wire_focus()
	if opened:
		_reveal(row)


## Scrolls the whole row into view. The row has its new height only a frame later.
func _reveal(row: SaveRow) -> void:
	await get_tree().process_frame
	if is_instance_valid(row) and row.is_visible_in_tree() and row.get_editor().is_open():
		_scroll.ensure_control_visible(row)


## Tab goes through the rows to Close and round, without leaving the list. Left and right move
## inside a row, up and down to the same button of the next row; an open field is above its Done and
## Cancel.
func _wire_focus() -> void:
	var lines: Array = []
	var order: Array[Control] = []
	for row: SaveRow in _get_rows():
		var line: Array[Control] = row.get_focus_controls()
		lines.append(line)
		order.append_array(line)
	order.append(_close)
	var count: int = order.size()
	for index: int in count:
		var control: Control = order[index]
		control.focus_next = control.get_path_to(order[(index + 1) % count])
		control.focus_previous = control.get_path_to(order[(index - 1 + count) % count])
	for row_index: int in lines.size():
		var line: Array[Control] = lines[row_index]
		for column: int in line.size():
			var control: Control = line[column]
			_set_neighbor(control, SIDE_LEFT, line[maxi(column - 1, 0)])
			_set_neighbor(control, SIDE_RIGHT, line[mini(column + 1, line.size() - 1)])
			var above: Control = control
			if row_index > 0:
				above = _same_column(lines[row_index - 1], line.size() - column)
			var below: Control = _close
			if row_index < lines.size() - 1:
				below = _same_column(lines[row_index + 1], line.size() - column)
			_set_neighbor(control, SIDE_TOP, above)
			_set_neighbor(control, SIDE_BOTTOM, below)
		if line[0] is NameField:
			# Field, Done, Cancel: the two buttons are below the field.
			_set_neighbor(line[0], SIDE_BOTTOM, line[1])
			_set_neighbor(line[1], SIDE_TOP, line[0])
			_set_neighbor(line[2], SIDE_TOP, line[0])
			_set_neighbor(line[1], SIDE_LEFT, line[1])
	var last: Control = _close if lines.is_empty() else _same_column(lines.back(), 2)
	_set_neighbor(_close, SIDE_TOP, last)
	for side: Side in [SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
		_set_neighbor(_close, side, _close)


## The control of another row for one `from_end` places before the end of its row: Delete and Load
## keep their column, everything before them goes to the start of the row.
static func _same_column(line: Array[Control], from_end: int) -> Control:
	return line[line.size() - from_end] if from_end <= 2 else line[0]


static func _set_neighbor(control: Control, side: Side, target: Control) -> void:
	control.set_focus_neighbor(side, control.get_path_to(target))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_rows()


func _on_language_changed(_language: String) -> void:
	_refresh_rows()


func _refresh_rows() -> void:
	for row: Node in _rows.get_children():
		(row as SaveRow).refresh_texts()
