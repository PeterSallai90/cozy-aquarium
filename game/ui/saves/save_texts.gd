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


## The name of a save: its label on one line, or the aquarium name when the label shows as nothing
## (#242 G1, G21). The stored texts are not changed.
func slot_name(info: SaveSlotInfo) -> String:
	var line: String = NameRules.single_line(info.label)
	return aquarium_label(info.aquarium_name) if NameRules.is_blank(line) else NameRules.trim(line)


## The date of a slot that loads, in the current language.
func date_label(modified: String) -> String:
	if modified.is_empty():
		return tr("datetime.unknown")
	return Localization.local_format().format_datetime(modified)


## The body of the replace question (#241 F7, F10). The model does not limit a loaded name, so a
## longer one is cut here: it would push the buttons off the screen.
func replace_body(info: SaveSlotInfo) -> String:
	if info.kind == SaveResult.Kind.DAMAGED:
		return tr("save.replace.body_damaged")
	var shown_name: String = slot_name(info)
	if shown_name.length() > NameRules.MAX_LENGTH:
		# Nothing is left when all of the first characters are invisible.
		var cut: String = NameRules.clean(shown_name)
		shown_name = tr("save.default_name") if cut.is_empty() else cut + "…"
	# The date goes in first: format() replaces in this order, and a name may look like "{date}".
	return tr("save.replace.body").format({"date": date_label(info.modified), "name": shown_name})
