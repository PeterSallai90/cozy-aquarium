class_name VersionLabel
extends Label
## Small version text, "v" plus the number from res://version.cfg. Hidden and empty when the
## number is missing or malformed.

var _path: String = GameVersion.PATH


func _init() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


## Points the label at another file. Call it before the label enters the tree.
func setup(path: String) -> void:
	_path = path
	_refresh()


func _ready() -> void:
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_refresh()


func _refresh() -> void:
	var number: String = GameVersion.read(_path)
	visible = number != ""
	text = tr("ui.version.label") % number if number != "" else ""
