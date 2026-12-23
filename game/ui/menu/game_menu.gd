class_name GameMenu
extends Control
## The in-game menu (#214): the Menu button and, over a dimmer that blocks the world (ADR 0008
## Amendment 3), the menu page, the slot list, a settings screen and the question dialog. One Esc
## is one step back. It asks the AquariumSession to save, load and delete; the fish swim on.

## Before the overlay shows: the panels of the HUD close now.
signal opening
## After the overlay took over: the HUD behind it must not take the focus.
signal opened
signal closed

var _session: AquariumSession = null
var _slots: SaveSlots = null
## The slot the open question is about.
var _asked_file: String = ""
var _return_focus: Control = null
var _asked_focus: Control = null

@onready var _menu_button: Button = $MenuButton
@onready var _overlay: Control = $Overlay
@onready var _page: Control = $Overlay/MenuPage
@onready var _resume: Button = $Overlay/MenuPage/Box/Layout/ResumeButton
@onready var _save: Button = $Overlay/MenuPage/Box/Layout/SaveButton
@onready var _save_copy: Button = $Overlay/MenuPage/Box/Layout/SaveCopyButton
@onready var _load: Button = $Overlay/MenuPage/Box/Layout/LoadButton
@onready var _settings_button: Button = $Overlay/MenuPage/Box/Layout/SettingsButton
@onready var _list: SaveList = $Overlay/SaveList
@onready var _settings: Control = $Overlay/SettingsScreen
@onready var _dialog: SaveQuestionDialog = $Overlay/SaveQuestionDialog
@onready var _notice: SaveNotice = $SaveNotice


## Before the node enters the tree.
func setup(session: AquariumSession, slots: SaveSlots) -> void:
	_session = session
	_slots = slots


func _ready() -> void:
	_menu_button.pressed.connect(open)
	_resume.pressed.connect(close)
	_save.pressed.connect(_on_save_pressed)
	_save_copy.pressed.connect(_on_save_copy_pressed)
	_load.pressed.connect(_on_load_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_settings.closed.connect(_on_settings_closed)
	_list.load_requested.connect(_on_load_requested)
	_list.delete_requested.connect(_on_delete_requested)
	_list.close_requested.connect(_close_list)
	_dialog.confirmed.connect(_on_confirmed)
	_dialog.discarded.connect(_on_discarded)
	_dialog.cancelled.connect(_on_cancelled)


func is_open() -> bool:
	return _overlay.visible


## Does nothing while another dialog or photo mode blocks the world.
func open() -> void:
	if is_open() or WorldInput.is_blocked(get_tree()):
		return
	opening.emit()
	_return_focus = get_viewport().gui_get_focus_owner()
	_notice.clear()
	_list.hide()
	_page.show()
	_overlay.show()
	_menu_button.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	opened.emit()
	_resume.grab_focus()


func close() -> void:
	if not is_open():
		return
	_dialog.dismiss()
	_overlay.hide()
	_list.hide()
	_settings.close()
	_notice.clear()
	_menu_button.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	closed.emit()
	_focus_or_release(_return_focus)
	_return_focus = null


## The settings screen reads Esc itself, before this parent.
func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _dialog.is_active():
		_dialog.cancel()
	elif _list.visible:
		_close_list()
	else:
		close()


func _focus_or_release(target: Control) -> void:
	if is_instance_valid(target) and target.is_visible_in_tree():
		target.grab_focus()
	else:
		get_viewport().gui_release_focus()


func _on_save_pressed() -> void:
	_notice.clear()
	_report_save(_session.save())


func _on_save_copy_pressed() -> void:
	_notice.clear()
	_report_save(_session.save_copy())


func _report_save(result: SaveResult) -> void:
	if result.is_ok():
		_notice.show_saved()
	else:
		_notice.show_error(result.kind)


func _on_load_pressed() -> void:
	_notice.clear()
	_page.hide()
	_list.show_slots(_slots.list())


func _close_list() -> void:
	_notice.clear()
	_list.hide()
	_page.show()
	_load.grab_focus()


func _on_settings_pressed() -> void:
	_notice.clear()
	_page.hide()
	_settings.open()


func _on_settings_closed() -> void:
	if not is_open():
		return
	_page.show()
	_settings_button.grab_focus()


func _on_load_requested(file_name: String) -> void:
	_notice.clear()
	match _session.question_for_load(file_name):
		AquariumSession.Question.LEAVE:
			_ask(SaveQuestionDialog.Kind.LEAVE, file_name)
		AquariumSession.Question.REVERT:
			_ask(SaveQuestionDialog.Kind.REVERT, file_name)
		_:
			_load_slot(file_name)


func _on_delete_requested(file_name: String) -> void:
	_notice.clear()
	_ask(SaveQuestionDialog.Kind.DELETE, file_name)


func _ask(kind: SaveQuestionDialog.Kind, file_name: String) -> void:
	_asked_file = file_name
	_asked_focus = get_viewport().gui_get_focus_owner()
	_dialog.ask(kind)


func _on_confirmed() -> void:
	match _dialog.get_kind():
		SaveQuestionDialog.Kind.DELETE:
			_delete_slot(_asked_file)
		SaveQuestionDialog.Kind.LEAVE:
			# A failed save stops the load: nothing is given up.
			var result: SaveResult = _session.save()
			if result.is_ok():
				_load_slot(_asked_file)
			else:
				_refresh_list()
				_notice.show_error(result.kind)
		SaveQuestionDialog.Kind.REVERT:
			_load_slot(_asked_file)


func _on_discarded() -> void:
	_load_slot(_asked_file)


func _on_cancelled() -> void:
	_focus_or_release(_asked_focus)


func _load_slot(file_name: String) -> void:
	var result: SaveResult = _session.load_slot(file_name)
	if result.is_ok():
		close()
		return
	_refresh_list()
	_notice.show_error(result.kind)


func _delete_slot(file_name: String) -> void:
	var error: Error = _session.delete_slot(file_name)
	_refresh_list()
	if error != OK:
		_notice.show_delete_failed()


func _refresh_list() -> void:
	_list.show_slots(_slots.list())
