class_name SaveQuestionDialog
extends Control
## The one question dialog of the saves (#214), modelled on TankChangeDialog: before a delete,
## before leaving unsaved changes and before going back to the last save. The focus starts on the
## safe button and stays in the dialog. It decides nothing: it reports what was pressed.

## The button that keeps everything as it is.
signal cancelled
## Delete, Save or Go back.
signal confirmed
## Don't save.
signal discarded

enum Kind { DELETE, LEAVE, REVERT }

var _kind: Kind = Kind.DELETE
var _active: bool = false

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


func ask(kind: Kind) -> void:
	_kind = kind
	_active = true
	_discard.visible = kind == Kind.LEAVE
	_apply_texts()
	_wire_focus()
	show()
	_safe.grab_focus()


## Hides the dialog without answering.
func dismiss() -> void:
	_active = false
	hide()


func is_active() -> bool:
	return _active


func get_kind() -> Kind:
	return _kind


## Answers no. Does nothing when no question is open.
func cancel() -> void:
	_answer(cancelled)


func _answer(answer: Signal) -> void:
	if not _active:
		return
	dismiss()
	answer.emit()


## Tab and the arrows stay on the shown buttons.
func _wire_focus() -> void:
	var shown: Array[Button] = [_safe]
	if _discard.visible:
		shown.append(_discard)
	shown.append(_confirm)
	var count: int = shown.size()
	for index: int in count:
		var button: Button = shown[index]
		var self_path: NodePath = button.get_path_to(button)
		button.focus_next = button.get_path_to(shown[(index + 1) % count])
		button.focus_previous = button.get_path_to(shown[(index + count - 1) % count])
		button.focus_neighbor_left = button.get_path_to(shown[maxi(index - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(shown[mini(index + 1, count - 1)])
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
		Kind.LEAVE:
			_title.text = tr("save.leave.title")
			_body.text = tr("save.leave.body")
			_safe.text = tr("save.leave.cancel")
			_discard.text = tr("save.leave.discard")
			_confirm.text = tr("save.leave.save")
		Kind.REVERT:
			_title.text = tr("save.revert.title")
			_body.text = tr("save.revert.body")
			_safe.text = tr("save.revert.cancel")
			_confirm.text = tr("save.revert.confirm")
