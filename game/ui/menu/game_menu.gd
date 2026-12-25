class_name GameMenu
extends Control
## The in-game menu (#214): the Menu button and, over a dimmer that blocks the world (ADR 0008
## Amendment 3), the menu page, the slot list, a settings screen and the question dialog. One Esc
## is one step back. It asks the AquariumSession to save, load and delete; the fish swim on.
## It also shows the recovery question of an autosave (#215) and the two autosave notes.

## Before the overlay shows: the panels of the HUD close now.
signal opening
## After the overlay took over: the HUD behind it must not take the focus.
signal opened
signal closed

const NOTICE_TOP_MARGIN: float = 8.0
const NOTICE_BOTTOM_MARGIN: float = 20.0

var _session: AquariumSession = null
## The slot the open question is about.
var _asked_file: String = ""
var _return_focus: Control = null
var _asked_focus: Control = null
## The recovery question of the game start is open: it has no way back.
var _at_start: bool = false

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
## Apart from the note above, so that opening the menu or saving does not take it away.
@onready var _autosave_notice: SaveNotice = $AutosaveNotice


## Before the node enters the tree.
func setup(session: AquariumSession) -> void:
	_session = session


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
	_notice.visibility_changed.connect(_place_autosave_notice)
	_dialog.cancelled.connect(_on_cancelled)


func is_open() -> bool:
	return _overlay.visible


## Does nothing while another dialog or photo mode blocks the world.
func open() -> void:
	if is_open() or WorldInput.is_blocked(get_tree()):
		return
	_show_overlay()
	_page.show()
	_resume.grab_focus()


## The question about a leftover autosave at game start (#215 B12): the overlay without the menu
## page, answered only by one of its two buttons.
func ask_recovery_at_start() -> void:
	if is_open():
		return
	_show_overlay()
	_page.hide()
	_at_start = true
	_dialog.ask(SaveQuestionDialog.Kind.RECOVER, false, false)


func show_autosave_failed() -> void:
	_autosave_notice.show_autosave_failed()


func show_autosave_blocked() -> void:
	_autosave_notice.show_autosave_blocked()


func close() -> void:
	if not is_open():
		return
	_at_start = false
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
	# At game start only a button answers (#215 B12): the dialog ignores cancel() then.
	if _dialog.is_active():
		_dialog.cancel()
	elif _list.visible:
		_close_list()
	else:
		close()


func _show_overlay() -> void:
	opening.emit()
	_return_focus = get_viewport().gui_get_focus_owner()
	_notice.clear()
	_list.hide()
	_overlay.show()
	_menu_button.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	opened.emit()


## The autosave note shares the place of the other note, below the slot list. While both show,
## it moves to the top edge: anywhere between them it would cover the list.
func _place_autosave_notice() -> void:
	var at_top: bool = _notice.visible
	var edge: float = 0.0 if at_top else 1.0
	var offset: float = NOTICE_TOP_MARGIN if at_top else -NOTICE_BOTTOM_MARGIN
	_autosave_notice.grow_vertical = (
		Control.GROW_DIRECTION_END if at_top else Control.GROW_DIRECTION_BEGIN
	)
	_autosave_notice.anchor_top = edge
	_autosave_notice.anchor_bottom = edge
	_autosave_notice.offset_top = offset
	_autosave_notice.offset_bottom = offset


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
	_list.show_slots(_session.list_slots())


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
		AquariumSession.Question.RECOVER:
			_ask(SaveQuestionDialog.Kind.RECOVER, file_name)
		AquariumSession.Question.LOAD:
			_ask(SaveQuestionDialog.Kind.LOAD, file_name)
		AquariumSession.Question.NONE:
			_load_slot(file_name)


func _on_delete_requested(file_name: String) -> void:
	_notice.clear()
	_ask(SaveQuestionDialog.Kind.DELETE, file_name)


func _ask(kind: SaveQuestionDialog.Kind, file_name: String) -> void:
	_asked_file = file_name
	_asked_focus = get_viewport().gui_get_focus_owner()
	_show_question(kind)


func _show_question(kind: SaveQuestionDialog.Kind) -> void:
	var has_own_slot: bool = (
		kind == SaveQuestionDialog.Kind.LOAD and not _session.loses_aquarium(_asked_file)
	)
	_dialog.ask(kind, has_own_slot)


func _on_confirmed() -> void:
	match _dialog.get_kind():
		SaveQuestionDialog.Kind.DELETE:
			_delete_slot(_asked_file)
		SaveQuestionDialog.Kind.LOAD:
			_load_slot(_asked_file)
		SaveQuestionDialog.Kind.RECOVER:
			_open_autosave()


## Go on without it. From the list the autosave is deleted only by the load that follows, which may
## still be cancelled at the load question or fail.
func _on_discarded() -> void:
	if _at_start:
		var error: Error = _session.discard_leftover()
		close()
		if error != OK:
			_notice.show_delete_failed()
	elif _session.is_unsaved():
		_show_question(SaveQuestionDialog.Kind.LOAD)
	else:
		_load_slot(_asked_file)


## From the list, an unsaved aquarium asks the load question first. At game start a file that
## cannot be read now stays a leftover, so the question stays open for another try.
func _open_autosave() -> void:
	if not _at_start:
		_asked_file = SaveSlots.AUTOSAVE_FILE
		if _session.question_for_load(_asked_file) == AquariumSession.Question.LOAD:
			_show_question(SaveQuestionDialog.Kind.LOAD)
		else:
			_load_slot(_asked_file)
		return
	var result: SaveResult = _session.load_slot(SaveSlots.AUTOSAVE_FILE)
	if not result.is_ok() and _session.has_leftover():
		_dialog.ask(SaveQuestionDialog.Kind.RECOVER, false, false)
	else:
		close()
	if not result.is_ok():
		_notice.show_error(result.kind)


func _on_cancelled() -> void:
	_focus_or_release(_asked_focus)


func _load_slot(file_name: String) -> void:
	var goes_on_without_it: bool = _session.has_leftover() and file_name != SaveSlots.AUTOSAVE_FILE
	var result: SaveResult = _session.load_slot(file_name)
	if result.is_ok():
		close()
		if goes_on_without_it and _session.has_failed_delete():
			_notice.show_delete_failed()
		return
	_refresh_list()
	_notice.show_error(result.kind)


func _delete_slot(file_name: String) -> void:
	var error: Error = _session.delete_slot(file_name)
	_refresh_list()
	if error != OK:
		_notice.show_delete_failed()


func _refresh_list() -> void:
	_list.show_slots(_session.list_slots())
