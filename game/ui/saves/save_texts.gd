class_name SaveTexts
extends RefCounted
## The player texts of the saves that are built at run time (#214). An instance, because tr()
## belongs to an Object and the keys must be literal in tr() for generate_pot.py.

const _LINE_BREAKS: PackedInt32Array = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x85, 0x2028, 0x2029]


## The text of a failed save or load.
func error_text(kind: SaveResult.Kind) -> String:
	var text: String = ""
	match kind:
		SaveResult.Kind.NOT_FOUND:
			text = tr("save.error.not_found")
		SaveResult.Kind.DAMAGED:
			text = tr("save.error.damaged")
		SaveResult.Kind.NEWER_VERSION:
			text = tr("save.error.newer_version")
		SaveResult.Kind.PATH_REFUSED:
			text = tr("save.error.path_refused")
		SaveResult.Kind.WRITE_FAILED:
			text = tr("save.error.write_failed")
		SaveResult.Kind.INTERNAL:
			text = tr("save.error.internal")
	return text


func delete_failed_text() -> String:
	return tr("save.error.delete_failed")


## The stored aquarium name on one line, or the default label for an empty one. The stored name
## is not changed.
func aquarium_label(stored_name: String) -> String:
	var line: String = stored_name.replace("\r\n", " ")
	for code: int in _LINE_BREAKS:
		line = line.replace(String.chr(code), " ")
	line = line.strip_edges()
	return line if not line.is_empty() else tr("save.default_name")
