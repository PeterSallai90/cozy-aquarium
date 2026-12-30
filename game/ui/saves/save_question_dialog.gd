class_name SaveQuestionDialog
extends Control
## The one question dialog of the saves (#214), modelled on TankChangeDialog: before a delete,
## before a load that gives up unsaved changes, about an autosave left from an earlier run (#215)
## and before another save is replaced (#241). The focus starts on the safe button (without a
## Cancel: on Open) and stays in the dialog. It decides nothing: it reports what was pressed.

## The button that keeps everything as it is.
signal cancelled
## Delete, Load, Open the autosave or Replace.
signal confirmed
## Go on without it (the recovery question).
signal discarded

enum Kind { DELETE, LOAD, RECOVER, REPLACE }

var _kind: Kind = Kind.DELETE
## Whether the open aquarium has a save of its own; the load question words the loss by it.
var _has_own_slot: bool = false
var _active: bool = false
## The save the replace question is about.
var _info: SaveSlotInfo = null
var _texts: SaveTexts = SaveTexts.new()
## Without it there is no safe button, and cancel() does nothing.
var _can_cancel: bool = true

@onready var _title: Label = $Center/Box/Layout/TitleLabel
@onready var _body: Label = $Center/Box/Layout/BodyLabel
@onready var _safe: Button = $Center/Box/Layout/Buttons/SafeButton
@onready var _discard: Button = $Center/Box/Layout/Buttons/DiscardButton
@onready var _confirm: Button = $Center/Box/Layout/Buttons/ConfirmButton


func _ready() -> void:
	_safe.pressed.connect(cancel)
	_discard.pressed.connect(_answer.bind(discarded))
	_confirm.pressed.connect(_answer.bind(confirmed))
	EventBus.language_changed.connect(_on_language_changed)


## `can_cancel` is false only for the recovery question at game start.
func ask(kind: Kind, has_own_slot: bool = false, can_cancel: bool = true) -> void:
	_kind = kind
	_has_own_slot = has_own_slot
	_can_cancel = can_cancel
	_active = true
	_safe.visible = can_cancel
	_discard.visible = kind == Kind.RECOVER
	_wire_focus()
	_apply_texts()
	show()
	(_safe if can_cancel else _confirm).grab_focus()


## The replace question about one save (#241 F7).
func ask_replace(info: SaveSlotInfo) -> void:
	_info = info
	ask(Kind.REPLACE)


## Hides the dialog without answering.
func dismiss() -> void:
	_active = false
	hide()


func is_active() -> bool:
	return _active


func get_kind() -> Kind:
	return _kind


## Answers no. Does nothing when no question is open or it cannot be cancelled.
func cancel() -> void:
	if _can_cancel:
		_answer(cancelled)


func _answer(answer: Signal) -> void:
	if not _active:
		return
	dismiss()
	answer.emit()


## Tab and the arrows stay on the buttons of the open question.
func _wire_focus() -> void:
	var shown: Array[Button] = []
	for button: Button in [_safe, _discard, _confirm] as Array[Button]:
		if button.visible:
			shown.append(button)
	var count: int = shown.size()
	for index: int in count:
		var button: Button = shown[index]
		var next: NodePath = button.get_path_to(shown[(index + 1) % count])
		var previous: NodePath = button.get_path_to(shown[(index - 1 + count) % count])
		var self_path: NodePath = button.get_path_to(button)
		button.focus_next = next
		button.focus_previous = previous
		button.focus_neighbor_right = next if index < count - 1 else self_path
		button.focus_neighbor_left = previous if index > 0 else self_path
		button.focus_neighbor_top = self_path
		button.focus_neighbor_bottom = self_path


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_texts()


func _on_language_changed(_language: String) -> void:
	_apply_texts()


func _apply_texts() -> void:
	match _kind:
		Kind.DELETE:
			_title.text = tr("save.delete.title")
			_body.text = tr("save.delete.body")
			_safe.text = tr("save.delete.cancel")
			_confirm.text = tr("save.delete.confirm")
		Kind.LOAD:
			_title.text = tr("save.load.title")
			_body.text = (tr("save.load.body") if _has_own_slot else tr("save.load.body_no_slot"))
			_safe.text = tr("save.load.cancel")
			_confirm.text = tr("save.load.confirm")
		Kind.RECOVER:
			_title.text = tr("save.recover.title")
			_body.text = tr("save.recover.body")
			_safe.text = tr("save.recover.cancel")
			_discard.text = tr("save.recover.discard")
			_confirm.text = tr("save.recover.open")
		Kind.REPLACE:
			_title.text = tr("save.replace.title")
			_body.text = _texts.replace_body(_info)
			_safe.text = tr("save.replace.cancel")
			_confirm.text = tr("save.replace.confirm")
