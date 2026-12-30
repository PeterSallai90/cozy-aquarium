class_name SaveTexts
extends RefCounted
## The player texts of the saves that are built at run time (#214). An instance, because tr()
## belongs to an Object and the keys must be literal in tr() for generate_pot.py.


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


## The stored aquarium name on one line, or the default label for one that shows as nothing. The
## stored name is not changed.
func aquarium_label(stored_name: String) -> String:
	var line: String = NameRules.single_line(stored_name)
	return tr("save.default_name") if NameRules.is_blank(line) else NameRules.trim(line)
