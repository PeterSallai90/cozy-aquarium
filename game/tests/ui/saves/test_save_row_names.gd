# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #242 in the real main scene: the two names of a row in the list and the picker (G1 to G4), a
## blank or odd stored label (G21) and the name in the replace question (G10).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Labels := preload("res://tests/helpers/save_label_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Names := preload("res://tests/helpers/name_api.gd")

const AUTOSAVE := Rig.AUTOSAVE
const SLOT := "one.json"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_row_names_lang")
	_dir = SaveFixtures.make_dir("save_row_names")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main with the slot list or the picker open.
func _open(picker: bool) -> bool:
	if not await _m.open(self, _dir):
		return false
	if picker:
		return await _m.open_picker()
	return await _m.open_list()


## The rows that are on the screen now, in order.
func _rows(picker: bool) -> Array[Control]:
	var result: Array[Control] = []
	if picker:
		for entry: Dictionary in _m.picker_rows():
			result.append(entry["row"])
	else:
		result.append_array(_m.list_rows())
	return result


func _names(row: Control) -> Array[String]:
	return [Menu.line_text(row, "NameLabel"), Menu.line_text(row, "AquariumLabel")]


## The one slot with this aquarium name and label, shown in the list or the picker.
func _only_row(picker: bool, aquarium: String, label: Variant) -> Control:
	Slots.write_slot(_dir, SLOT, aquarium)
	if label != null:
		Labels.write(_dir, SLOT, label)
	if not await _open(picker):
		return null
	var rows: Array[Control] = _rows(picker)
	assert_int(rows.size()).is_equal(1)
	return rows[0] if rows.size() == 1 else null


## The second line is smaller and below the first.
func _assert_second_line(row: Control) -> void:
	var first: Label = Menu.line(row, "NameLabel")
	var second: Label = Menu.line(row, "AquariumLabel")
	if second == null:
		return
	assert_int(second.get_theme_font_size("font_size")).is_less(
		first.get_theme_font_size("font_size")
	)
	assert_float(second.get_global_rect().position.y).is_greater_equal(
		first.get_global_rect().end.y - 0.5
	)


func _assert_two_names(picker: bool, aquarium: String, label: Variant, expected: Array) -> void:
	var row: Control = await _only_row(picker, aquarium, label)
	if row == null:
		return
	assert_array(_names(row)).is_equal(expected)
	_assert_second_line(row)


# --- G1 -----------------------------------------------------------------------------------------


func test_g01_a_labelled_row_of_the_list_shows_label_then_aquarium_name() -> void:
	await _assert_two_names(false, "Lagoon", "Big rocks", ["Big rocks", "Lagoon"])


func test_g01_a_labelled_row_of_the_picker_shows_label_then_aquarium_name() -> void:
	await _assert_two_names(true, "Lagoon", "Big rocks", ["Big rocks", "Lagoon"])


func test_g01_equal_texts_are_both_shown() -> void:
	await _assert_two_names(false, "Lagoon", "Lagoon", ["Lagoon", "Lagoon"])


func test_g01_an_empty_aquarium_name_shows_the_default_label_below() -> void:
	await _assert_two_names(false, "", "Big rocks", ["Big rocks", "My aquarium"])


func test_g01_the_current_save_of_the_picker_shows_both_names_under_its_mark() -> void:
	Slots.write_slot(_dir, SLOT, "Lagoon")
	Labels.write(_dir, SLOT, "Big rocks")
	if not await _open(false):
		return
	var row: SaveRow = _m.list_row("Big rocks")
	if row == null:
		return
	await _m.press(Menu.buttons(row, "save.list.load")[0], "Load")
	if not await _m.open_picker():
		return
	var picked: Control = _rows(true)[0]
	assert_array(_names(picked)).is_equal(["Big rocks", "Lagoon"])
	assert_bool(_m.has_text(picked, Menu.translated("save.slot.current"))).is_true()


# --- G2, G3 -------------------------------------------------------------------------------------


func test_g02_an_unlabelled_row_shows_the_aquarium_name_twice() -> void:
	await _assert_two_names(false, "Lagoon", null, ["Lagoon", "Lagoon"])


func test_g02_an_unlabelled_picker_row_shows_the_aquarium_name_twice() -> void:
	await _assert_two_names(true, "Lagoon", null, ["Lagoon", "Lagoon"])


func test_g02_an_unnamed_aquarium_without_a_label_shows_the_default_label_twice() -> void:
	await _assert_two_names(false, "", null, ["My aquarium", "My aquarium"])


func test_g02_an_earlier_version_1_save_shows_two_names_and_is_not_written() -> void:
	SaveFixtures.write_bytes(
		_dir.path_join(SLOT), SaveFixtures.read_bytes(SaveFixtures.MINIMAL_PATH)
	)
	var was: Dictionary = Slots.snapshot(_dir)
	if not await _open(false):
		return
	var row: Control = _rows(false)[0]
	assert_str(_names(row)[0]).is_equal(_names(row)[1])
	assert_str(_names(row)[1]).is_not_equal("<missing>")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g03_the_autosave_row_shows_its_tag_above_the_aquarium_name_twice() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Labels.write(_dir, AUTOSAVE, "Never shown")
	if not await _open(false):
		return
	var row: Control = _rows(false)[0]
	assert_array(_names(row)).is_equal(["Recovered", "Recovered"])
	var tag: Label = Menu.line(row, "MarkLabel")
	assert_str(Menu.line_text(row, "MarkLabel")).is_equal(Menu.translated("save.list.autosave"))
	assert_float(tag.get_global_rect().end.y).is_less_equal(
		Menu.line(row, "NameLabel").get_global_rect().position.y + 0.5
	)
	assert_bool(_m.has_text(row, "Never shown")).is_false()


func _assert_error_row(picker: bool, file_name: String, key: String) -> void:
	if file_name == AUTOSAVE:
		Slots.write_newer(_dir, file_name)
	elif key == "save.error.newer_version":
		Slots.write_newer(_dir, file_name)
	else:
		Slots.write_damaged(_dir, file_name)
	Labels.write(_dir, file_name, "Never shown")
	if not await _open(picker):
		return
	var row: Control = _rows(picker)[0]
	assert_str(Menu.line_text(row, "NameLabel")).is_equal("My aquarium")
	assert_str(Menu.line_text(row, "AquariumLabel")).is_equal("<hidden>")
	assert_bool(_m.has_text(row, Menu.translated(key))).is_true()
	assert_bool(_m.has_text(row, "Never shown")).is_false()
	if file_name == AUTOSAVE:
		var tag: String = Menu.translated("save.list.autosave")
		assert_str(Menu.line_text(row, "MarkLabel")).is_equal(tag)


func test_g03_a_damaged_row_has_one_name_the_error_and_no_label() -> void:
	await _assert_error_row(false, SLOT, "save.error.damaged")


func test_g03_a_newer_row_has_one_name_the_error_and_no_label() -> void:
	await _assert_error_row(false, SLOT, "save.error.newer_version")


func test_g03_a_damaged_picker_row_has_one_name_the_error_and_no_label() -> void:
	await _assert_error_row(true, SLOT, "save.error.damaged")


func test_g03_a_newer_autosave_row_has_its_tag_one_name_and_the_error() -> void:
	await _assert_error_row(false, AUTOSAVE, "save.error.newer_version")


func test_g03_an_unreadable_row_has_one_name_and_the_error() -> void:
	if not await _open(false):
		return
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.file_name = "held.json"
	info.kind = SaveResult.Kind.NOT_FOUND
	var slots: Array[SaveSlotInfo] = [info]
	_m.save_list().call("show_slots", slots)
	await _m.frames()
	var row: Control = _rows(false)[0]
	assert_str(Menu.line_text(row, "NameLabel")).is_equal("My aquarium")
	assert_str(Menu.line_text(row, "AquariumLabel")).is_equal("<hidden>")
	assert_bool(_m.has_text(row, Menu.translated("save.error.not_found"))).is_true()


# --- G4 -----------------------------------------------------------------------------------------


func _assert_clipped_lines(picker: bool) -> void:
	var label: String = "A very long label " + "that goes on and on ".repeat(8) + "\nto the end"
	var aquarium: String = "A very long aquarium name " + "with many words ".repeat(8) + "indeed"
	var row: Control = await _only_row(picker, aquarium, label)
	if row == null:
		return
	var stored: Dictionary = {"NameLabel": label, "AquariumLabel": aquarium}
	for node_name: String in stored:
		var text: Label = Menu.line(row, node_name)
		assert_object(text).override_failure_message(node_name + " is missing").is_not_null()
		if text == null:
			continue
		assert_str(Menu.shown(text)).is_equal(str(stored[node_name]).replace("\n", " "))
		assert_bool(text.clip_text).is_true()
		assert_int(text.text_overrun_behavior).is_not_equal(TextServer.OVERRUN_NO_TRIMMING)
		assert_int(text.autowrap_mode).is_equal(TextServer.AUTOWRAP_OFF)
		assert_int(text.get_line_count()).is_equal(1)
		assert_str(text.tooltip_text).is_equal(stored[node_name])
		assert_int(text.mouse_filter).is_not_equal(Control.MOUSE_FILTER_IGNORE)
	var window: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	for control: Control in Menu.text_controls(row):
		if control is Button:
			assert_bool(window.encloses(control.get_global_rect())).is_true()


func test_g04_long_texts_are_one_clipped_line_with_the_full_text_in_the_list() -> void:
	await _assert_clipped_lines(false)


func test_g04_long_texts_are_one_clipped_line_with_the_full_text_in_the_picker() -> void:
	await _assert_clipped_lines(true)


func test_g04_a_label_that_looks_like_a_key_shows_as_typed_in_every_language() -> void:
	var row: Control = await _only_row(false, "menu.game.load", "menu.game.save")
	if row == null:
		return
	for language: String in ["hu", "en"]:
		await Ui.set_language(self, language)
		assert_array(_names(row)).is_equal(["menu.game.save", "menu.game.load"])


func test_g04_the_default_label_of_the_second_line_follows_the_language() -> void:
	var row: Control = await _only_row(false, "", "Big rocks")
	if row == null:
		return
	await Ui.set_language(self, "hu")
	assert_array(_names(row)).is_equal(["Big rocks", "Akváriumom"])


# --- G21 ----------------------------------------------------------------------------------------


func test_g21_a_label_of_only_spaces_or_invisible_characters_shows_as_none() -> void:
	var blank: String = "  " + Names.chr_of(0x200B) + Names.chr_of(0x3000) + Names.chr_of(0xFEFF)
	Slots.write_slot(_dir, SLOT, "Lagoon")
	Labels.write(_dir, SLOT, blank)
	var was: Dictionary = Slots.snapshot(_dir)
	if not await _open(false):
		return
	assert_array(_names(_rows(false)[0])).is_equal(["Lagoon", "Lagoon"])
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g21_a_broken_label_file_shows_as_none() -> void:
	Slots.write_slot(_dir, SLOT, "Lagoon")
	SaveFixtures.write_text(_dir.path_join("one.label"), "not json")
	if not await _open(false):
		return
	assert_array(_names(_rows(false)[0])).is_equal(["Lagoon", "Lagoon"])


# --- G10: the replace question ------------------------------------------------------------------


func _assert_question_names(aquarium: String, label: Variant, expected: String) -> void:
	var row: Control = await _only_row(true, aquarium, label)
	if row == null:
		return
	await _m.activate(_m.picker_rows()[0]["choose"], "Save here")
	assert_bool(_m.dialog_open()).is_true()
	var date: String = Localization.local_format().format_datetime(Slots.STAMP)
	var body: String = Menu.translated("save.replace.body").format({"date": date}).format(
		{"name": expected}
	)
	assert_str("\n".join(PackedStringArray(Menu.texts(_m.dialog())))).contains(body)


func test_g10_the_replace_question_names_a_labelled_save_by_its_label() -> void:
	await _assert_question_names("Lagoon", "Big rocks", "Big rocks")


func test_g10_the_replace_question_names_an_unlabelled_save_by_its_aquarium() -> void:
	await _assert_question_names("Lagoon", null, "Lagoon")


func test_g10_a_blank_label_is_asked_about_by_the_aquarium_name() -> void:
	await _assert_question_names("Lagoon", "   ", "Lagoon")


func test_g10_a_very_long_label_is_cut_in_the_question() -> void:
	await _assert_question_names("Lagoon", "A".repeat(500), "A".repeat(NameRules.MAX_LENGTH) + "…")


func test_g10_after_the_replace_the_row_shows_the_new_aquarium_name_twice() -> void:
	var row: Control = await _only_row(true, "Lagoon", "Big rocks")
	if row == null:
		return
	await _m.rename("Mine")
	await _m.activate(_m.picker_rows()[0]["choose"], "Save here")
	await _m.answer("save.replace.confirm")
	assert_str(Labels.stored(_dir, SLOT)).is_equal(Labels.NO_FILE)
	await _m.choose("menu.game.load")
	assert_array(_names(_rows(false)[0])).is_equal(["Mine", "Mine"])
