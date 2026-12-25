class_name SaveNotice
extends PanelContainer
## A short note at the bottom centre (#214): "Saved" and the autosave notes (#215) go away by
## themselves, an error stays until clear(). It ignores the mouse.

enum Note { NONE, SAVED, ERROR, DELETE_FAILED, AUTOSAVE_FAILED, AUTOSAVE_BLOCKED }

const SAVED_SECONDS: float = 2.5
const AUTOSAVE_SECONDS: float = 8.0

var _note: Note = Note.NONE
var _kind: SaveResult.Kind = SaveResult.Kind.OK
var _texts: SaveTexts = SaveTexts.new()

@onready var _label: Label = $Label
@onready var _timer: Timer = $Timer


func _ready() -> void:
	_timer.timeout.connect(clear)
	EventBus.language_changed.connect(_on_language_changed)


func show_saved() -> void:
	_show(Note.SAVED)
	_timer.start(SAVED_SECONDS)


func show_error(kind: SaveResult.Kind) -> void:
	_kind = kind
	_show(Note.ERROR)


func show_delete_failed() -> void:
	_show(Note.DELETE_FAILED)


func show_autosave_failed() -> void:
	_show(Note.AUTOSAVE_FAILED)
	_timer.start(AUTOSAVE_SECONDS)


func show_autosave_blocked() -> void:
	_show(Note.AUTOSAVE_BLOCKED)
	_timer.start(AUTOSAVE_SECONDS)


func clear() -> void:
	_timer.stop()
	_note = Note.NONE
	hide()


func _show(note: Note) -> void:
	_timer.stop()
	_note = note
	_apply_text()
	show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_text()


func _on_language_changed(_language: String) -> void:
	_apply_text()


func _apply_text() -> void:
	match _note:
		Note.SAVED:
			_label.text = tr("save.status.saved")
		Note.ERROR:
			_label.text = _texts.error_text(_kind)
		Note.DELETE_FAILED:
			_label.text = _texts.delete_failed_text()
		Note.AUTOSAVE_FAILED:
			_label.text = tr("save.status.autosave_failed")
		Note.AUTOSAVE_BLOCKED:
			_label.text = tr("save.status.autosave_blocked")
