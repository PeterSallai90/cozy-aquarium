extends GdUnitTestSuite
## #214 "New strings" and A11: every key of the issue table is in en.po and hu.po with the text of
## the table (which includes the six B06 error kinds and save.error.delete_failed). The keys of
## the replaced leave and revert questions are gone (BA decision after the playtest; save.leave.*
## comes back with #223).

const STRINGS: Dictionary = {
	"menu.game.open_button": ["Menu", "Menü"],
	"menu.game.resume": ["Resume", "Vissza az akváriumhoz"],
	"menu.game.save": ["Save", "Mentés"],
	"menu.game.save_as": ["Save as…", "Mentés másként…"],
	"menu.game.load": ["Load", "Betöltés"],
	"save.default_name": ["My aquarium", "Akváriumom"],
	"save.list.title": ["Saved aquariums", "Mentett akváriumok"],
	"save.list.empty": ["No saved aquariums yet.", "Még nincs mentett akvárium."],
	"save.list.load": ["Load", "Betöltés"],
	"save.list.delete": ["Delete", "Törlés"],
	"save.list.close": ["Close", "Bezárás"],
	"save.delete.title": ["Delete this save?", "Törlöd ezt a mentést?"],
	"save.delete.body": ["This cannot be undone.", "Ez nem vonható vissza."],
	"save.delete.confirm": ["Delete", "Törlés"],
	"save.delete.cancel": ["Keep it", "Megtartom"],
	"save.status.saved": ["Saved", "Elmentve"],
	"save.load.title": ["Load this save?", "Betöltöd ezt a mentést?"],
	"save.load.body":
	["Your unsaved changes will be lost.", "A nem mentett változtatásaid elvesznek."],
	"save.load.body_no_slot":
	[
		"This aquarium has no save, so it will be lost. To keep it, press Cancel, then Save.",
		(
			"Ennek az akváriumnak nincs mentése, ezért elveszik. "
			+ "Ha meg akarod tartani, nyomd meg a Mégse, majd a Mentés gombot."
		)
	],
	"save.load.confirm": ["Load", "Betöltés"],
	"save.load.cancel": ["Cancel", "Mégse"],
	"save.error.delete_failed":
	["The game could not delete this save.", "Ezt a mentést nem sikerült törölni."],
	"save.error.not_found":
	["This save could not be opened.", "Ezt a mentést nem sikerült megnyitni."],
	"save.error.damaged": ["This save is damaged.", "Ez a mentés sérült."],
	"save.error.newer_version":
	[
		"This save is from a newer game. Please update the game.",
		"Ez a mentés egy újabb játékverzióból származik. Frissítsd a játékot."
	],
	"save.error.write_failed":
	[
		"The game could not save. Check your disk space.",
		"A mentés nem sikerült. Ellenőrizd a szabad helyet."
	],
	"save.error.path_refused": ["The game cannot save there.", "A játék nem tud oda menteni."],
	"save.error.internal":
	[
		"Something went wrong inside the game. Nothing was changed.",
		"Hiba történt a játékban. Semmi sem változott."
	],
}

const REMOVED: Array[String] = [
	"save.leave.title",
	"save.leave.body",
	"save.leave.save",
	"save.leave.discard",
	"save.leave.cancel",
	"save.revert.title",
	"save.revert.body",
	"save.revert.confirm",
	"save.revert.cancel",
	"menu.game.save_copy",
]
## #241 "New strings and assets".
const PICKER_STRINGS: Dictionary = {
	"save.slot.title": ["Where to save?", "Hova mentsem?"],
	"save.slot.new": ["New save", "Új mentés"],
	"save.slot.current": ["Current save", "Jelenlegi mentés"],
	"save.slot.choose": ["Save here", "Mentés ide"],
	"save.slot.cancel": ["Cancel", "Mégse"],
	"save.replace.title": ["Replace this save?", "Felülírod ezt a mentést?"],
	"save.replace.body":
	[
		'"{name}" ({date}) will be replaced. This cannot be undone.',
		"„{name}” ({date}) felülíródik. Ez nem vonható vissza."
	],
	"save.replace.body_damaged":
	[
		"This save is damaged. Saving here replaces it.",
		"Ez a mentés sérült. Ha ide mentesz, felülírod."
	],
	"save.replace.confirm": ["Replace", "Felülírás"],
	"save.replace.cancel": ["Cancel", "Mégse"],
}
## #242 "New strings and assets".
const NAME_STRINGS: Dictionary = {
	"save.name.title": ["Name this save (optional)", "Nevezd el a mentést (nem kötelező)"],
}
const AUTOSAVE_STRINGS: Dictionary = {
	"save.list.autosave": ["Autosave", "Automatikus mentés"],
	"save.status.autosave_failed":
	[
		"Autosave did not work. Try saving yourself.",
		"Az automatikus mentés nem sikerült. Próbálj menteni kézzel."
	],
	"save.status.autosave_blocked":
	[
		"Autosave is paused: its file is from a newer game. Delete it to turn autosave on again.",
		(
			"Az automatikus mentés szünetel: a fájlja egy újabb játékverzióból származik. "
			+ "Töröld, hogy újra működjön."
		)
	],
	"save.recover.title":
	["Unsaved work in the autosave", "Nem mentett munka az automatikus mentésben"],
	"save.recover.body":
	["If you go on without it, it will be lost.", "Ha nélküle lépsz tovább, elveszik."],
	"save.recover.open": ["Open the autosave", "Automatikus mentés megnyitása"],
	"save.recover.discard": ["Go on without it", "Tovább nélküle"],
	"save.recover.cancel": ["Cancel", "Mégse"],
}


func _assert_language(file: String, column: int) -> void:
	var translation: Translation = load("res://localization/%s" % file) as Translation
	assert_object(translation).is_not_null()
	var wrong: PackedStringArray = PackedStringArray()
	for key: String in STRINGS:
		var text: String = String(translation.get_message(key))
		if text != STRINGS[key][column]:
			wrong.append("%s: '%s'" % [key, text])
	assert_array(wrong).override_failure_message("%s: %s" % [file, wrong]).is_empty()


func test_a11_every_save_key_has_the_english_text_of_the_issue() -> void:
	assert_int(STRINGS.size()).is_equal(28)
	_assert_language("en.po", 0)


func test_a11_every_save_key_has_the_hungarian_text_of_the_issue() -> void:
	_assert_language("hu.po", 1)


func test_a08_the_replaced_questions_keys_are_in_no_localization_file() -> void:
	assert_int(REMOVED.size()).is_equal(10)
	var found: PackedStringArray = PackedStringArray()
	for file: String in ["en.po", "hu.po", "messages.pot"]:
		var text: String = FileAccess.get_file_as_string("res://localization/%s" % file)
		assert_str(text).is_not_empty()
		for key: String in REMOVED:
			if text.contains('"%s"' % key):
				found.append("%s: %s" % [file, key])
	assert_array(found).override_failure_message("still present: %s" % [found]).is_empty()


func _assert_autosave_strings(file: String, column: int) -> void:
	var translation: Translation = load("res://localization/%s" % file) as Translation
	var wrong: PackedStringArray = PackedStringArray()
	for key: String in AUTOSAVE_STRINGS:
		var text: String = String(translation.get_message(key))
		if text != AUTOSAVE_STRINGS[key][column]:
			wrong.append("%s: '%s'" % [key, text])
	assert_array(wrong).override_failure_message("%s: %s" % [file, wrong]).is_empty()


func test_215_every_autosave_key_has_the_english_text_of_the_issue() -> void:
	assert_int(AUTOSAVE_STRINGS.size()).is_equal(8)
	_assert_autosave_strings("en.po", 0)


func test_215_every_autosave_key_has_the_hungarian_text_of_the_issue() -> void:
	_assert_autosave_strings("hu.po", 1)


func _assert_picker_strings(file: String, column: int) -> void:
	var translation: Translation = load("res://localization/%s" % file) as Translation
	var wrong: PackedStringArray = PackedStringArray()
	for key: String in PICKER_STRINGS:
		var text: String = String(translation.get_message(key))
		if text != PICKER_STRINGS[key][column]:
			wrong.append("%s: '%s'" % [key, text])
	assert_array(wrong).override_failure_message("%s: %s" % [file, wrong]).is_empty()


func test_241_every_picker_key_has_the_english_text_of_the_issue() -> void:
	assert_int(PICKER_STRINGS.size()).is_equal(10)
	_assert_picker_strings("en.po", 0)


func test_241_every_picker_key_has_the_hungarian_text_of_the_issue() -> void:
	_assert_picker_strings("hu.po", 1)


func test_242_the_name_step_title_has_the_texts_of_the_issue() -> void:
	var files: Array[String] = ["en.po", "hu.po"]
	for column: int in 2:
		var translation: Translation = load("res://localization/%s" % files[column]) as Translation
		for key: String in NAME_STRINGS:
			assert_str(String(translation.get_message(key))).is_equal(NAME_STRINGS[key][column])
