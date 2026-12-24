class_name SaveQuestionDialog
extends Control
## The one question dialog of the saves (#214), modelled on TankChangeDialog: before a delete and
## before a load that gives up unsaved changes. The focus starts on the safe button and stays in
## the dialog. It decides nothing: it reports what was pressed.

## The button that keeps everything as it is.
signal cancelled
## Delete or Load.
signal confirmed

enum Kind { DELETE, LOAD }

var _kind: Kind = Kind.DELETE
## Whether the open aquarium has a save of its own; the load question words the loss by it.
var _has_own_slot: bool = false
var _active: bool = false

@onready var _title: Label = $Center/Box/Layout/TitleLabel
@onready var _body: Label = $Center/Box/Layout/BodyLabel
@onready var _safe: Button = $Center/Box/Layout/Buttons/SafeButton
@onready var _confirm: Button = $Center/Box/Layout/Buttons/ConfirmButton


func _ready() -> void:
	_safe.pressed.connect(cancel)
	_confirm.pressed.connect(_answer.bind(confirmed))
	_wire_focus()
	EventBus.language_changed.connect(_on_language_changed)


func ask(kind: Kind, has_own_slot: bool = false) -> void:
	_kind = kind
	_has_own_slot = has_own_slot
	_active = true
	_apply_texts()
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


## Tab and the arrows stay on the two buttons.
func _wire_focus() -> void:
	var to_confirm: NodePath = _safe.get_path_to(_confirm)
	var to_safe: NodePath = _confirm.get_path_to(_safe)
	_safe.focus_next = to_confirm
	_safe.focus_previous = to_confirm
	_safe.focus_neighbor_right = to_confirm
	_confirm.focus_next = to_safe
	_confirm.focus_previous = to_safe
	_confirm.focus_neighbor_left = to_safe
	for button: Button in [_safe, _confirm] as Array[Button]:
		var self_path: NodePath = button.get_path_to(button)
		button.focus_neighbor_top = self_path
		button.focus_neighbor_bottom = self_path
	_safe.focus_neighbor_left = _safe.get_path_to(_safe)
	_confirm.focus_neighbor_right = _confirm.get_path_to(_confirm)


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
