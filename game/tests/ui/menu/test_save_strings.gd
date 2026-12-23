extends GdUnitTestSuite
## #214 "New strings" and A11: every key of the issue table is in en.po and hu.po with the text of
## the table (which includes the six B06 error kinds and save.error.delete_failed).

const STRINGS: Dictionary = {
	"menu.game.open_button": ["Menu", "Menü"],
	"menu.game.resume": ["Resume", "Vissza az akváriumhoz"],
	"menu.game.save": ["Save", "Mentés"],
	"menu.game.save_copy": ["Save a copy", "Másolat mentése"],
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
	"save.leave.title": ["Save your aquarium?", "Mented az akváriumot?"],
	"save.leave.body":
	[
		"If you don't save, your latest changes will be lost.",
		"Ha nem mented, a legutóbbi változtatások elvesznek."
	],
	"save.leave.save": ["Save", "Mentés"],
	"save.leave.discard": ["Don't save", "Nem mentem"],
	"save.leave.cancel": ["Cancel", "Mégse"],
	"save.status.saved": ["Saved", "Elmentve"],
	"save.revert.title": ["Go back to the last save?", "Visszatérsz az utolsó mentéshez?"],
	"save.revert.body":
	["Your changes since then will be lost.", "Az azóta tett változtatások elvesznek."],
	"save.revert.confirm": ["Go back", "Visszatérek"],
	"save.revert.cancel": ["Cancel", "Mégse"],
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
	assert_int(STRINGS.size()).is_equal(32)
	_assert_language("en.po", 0)


func test_a11_every_save_key_has_the_hungarian_text_of_the_issue() -> void:
	_assert_language("hu.po", 1)
