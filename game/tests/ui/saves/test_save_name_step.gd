# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #242 in the real main scene: the name step of a new save (G5 to G8), no name asked when saving
## again (G9, G11, G12), a failed new save or replace (G18) and language and closing (G23).
## IME composition needs a real input method and is in the owner's playtest.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Labels := preload("res://tests/helpers/save_label_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Names := preload("res://tests/helpers/name_api.gd")

const OWN := "own.json"
const OTHER := "other.json"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_name_step_lang")
	_dir = SaveFixtures.make_dir("save_name_step")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main with the aquarium "Mine" (unsaved) and the name step open.
func _open_step(aquarium: String = "Mine", key: String = "menu.game.save") -> bool:
	if not await _m.open(self, _dir):
		return false
	if not aquarium.is_empty():
		await _m.rename(aquarium)
	return await _m.open_picker(key) and await _m.open_name_step()


## Main with the labelled slot OWN loaded, then changed to "Changed".
func _open_with_own() -> bool:
	Slots.write_slot(_dir, OWN, "Mine")
	Labels.write(_dir, OWN, "My label")
	if not await _m.open(self, _dir):
		return false
	await _m.open_list()
	var row: SaveRow = _m.list_row("My label")
	if row == null:
		return false
	await _m.press(Menu.buttons(row, "save.list.load")[0], "Load")
	await _m.rename("Changed")
	return _m.own_slot() == OWN


func _placeholder() -> String:
	var field: LineEdit = _m.step_field()
	return field.atr(field.placeholder_text)


func _title() -> String:
	return Menu.line_text(_m.name_step(), "TitleLabel")


func _type(text: String) -> void:
	Names.type(_m.menu.get_viewport(), text)
	await _m.frames()


func _tap(keycode: Key) -> void:
	_m.s.tap(keycode)
	await _m.frames()


## The label of the one new slot; fails without exactly one.
func _new_label(was: Array[String]) -> String:
	var made: Array[String] = []
	for file_name: String in _m.new_files(was):
		if file_name.ends_with(".json"):
			made.append(file_name)
	assert_int(made.size()).is_equal(1)
	return Labels.stored(_dir, made[0]) if made.size() == 1 else "<no new slot>"


func _assert_saved_and_closed(key: String) -> void:
	assert_bool(_m.name_step_open()).is_false()
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_bool(_m.notice_shows("save.status.saved")).is_true()
	assert_object(_m.focus_owner()).is_same(_m.menu_entry(key))


# --- G5 -----------------------------------------------------------------------------------------


func test_g05_new_save_opens_an_empty_focused_field_and_writes_nothing() -> void:
	if not await _open_step():
		return
	assert_bool(_m.picker_open()).is_false()
	assert_str(_title()).is_equal("Name this save (optional)")
	var field: LineEdit = _m.step_field()
	assert_bool(field is NameField).is_true()
	assert_object(_m.focus_owner()).is_same(field)
	assert_str(field.text).is_equal("")
	assert_str(_placeholder()).is_equal("Mine")
	assert_object(_m.step_button("menu.game.save")).is_not_null()
	assert_object(_m.step_button("save.slot.cancel")).is_not_null()
	assert_array(_m.files()).is_empty()


func test_g05_an_unnamed_aquarium_has_the_default_label_as_placeholder() -> void:
	if not await _open_step(""):
		return
	assert_str(_placeholder()).is_equal("My aquarium")


func test_g05_typing_goes_into_the_field_at_once() -> void:
	if not await _open_step():
		return
	await _type("Typed")
	assert_str(_m.step_field().text).is_equal("Typed")


func test_g05_the_field_is_empty_again_the_next_time() -> void:
	if not await _open_step():
		return
	await _type("Typed")
	await _m.press(_m.step_button("save.slot.cancel"), "Cancel")
	if not await _m.open_name_step():
		return
	assert_str(_m.step_field().text).is_equal("")


func test_g05_the_name_rules_apply_to_a_paste() -> void:
	if not await _open_step():
		return
	if not Names.set_clipboard(_m.step_field(), Names.R2A_PASTE):
		return
	var was: Array[String] = _m.files()
	Names.paste(_m.menu.get_viewport())
	await _m.frames()
	await _tap(KEY_ENTER)
	assert_str(_new_label(was)).is_equal(Names.R2A_NAME)


# --- G6, G7 -------------------------------------------------------------------------------------


func _assert_confirmed(key: String, use_enter: bool) -> void:
	if not await _open_step("Mine", key):
		return
	var was: Array[String] = _m.files()
	var undo_count: int = _m.s.history.get_undo_count()
	await _type("Big rocks")
	if use_enter:
		await _tap(KEY_ENTER)
	else:
		await _m.activate(_m.step_button("menu.game.save"), "Save")
	assert_str(_new_label(was)).is_equal("Big rocks")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Mine")
	assert_str(_m.stored_name(_m.own_slot())).is_equal("Mine")
	assert_int(_m.s.history.get_undo_count()).is_equal(undo_count)
	assert_bool(_m.unsaved()).is_false()
	_assert_saved_and_closed(key)


func test_g06_enter_writes_the_new_slot_with_the_label() -> void:
	await _assert_confirmed("menu.game.save", true)


func test_g06_the_save_button_writes_the_new_slot_with_the_label() -> void:
	await _assert_confirmed("menu.game.save_as", false)


func _assert_stored_after_save(text: String, expected: String) -> void:
	if not await _open_step():
		return
	var was: Array[String] = _m.files()
	_m.step_field().text = text
	await _m.activate(_m.step_button("menu.game.save"), "Save")
	assert_str(_new_label(was)).is_equal(expected)
	_assert_saved_and_closed("menu.game.save")


func test_g06_the_label_is_the_cleaned_text() -> void:
	await _assert_stored_after_save("  Two\nlines  ", "Two lines")


func test_g07_an_empty_field_saves_without_a_label() -> void:
	await _assert_stored_after_save("", Labels.NO_FILE)


func test_g07_only_spaces_and_invisible_characters_save_without_a_label() -> void:
	await _assert_stored_after_save("  " + Names.chr_of(0x200B) + "  ", Labels.NO_FILE)


func test_g07_a_label_another_save_has_is_accepted() -> void:
	Slots.write_slot(_dir, OTHER, "Other")
	Labels.write(_dir, OTHER, "Same")
	await _assert_stored_after_save("Same", "Same")


# --- G8 -----------------------------------------------------------------------------------------


func _assert_given_up(way: String) -> void:
	Slots.write_slot(_dir, OTHER, "Other")
	if not await _open_step():
		return
	var was: Dictionary = Slots.snapshot(_dir)
	await _type("Never")
	if way == "Cancel":
		await _m.activate(_m.step_button("save.slot.cancel"), "Cancel")
	else:
		if way == "Esc on Cancel":
			_m.step_button("save.slot.cancel").grab_focus()
		await _m.esc()
	assert_bool(_m.name_step_open()).is_false()
	assert_bool(_m.picker_open()).is_true()
	assert_object(_m.focus_owner()).is_same(_m.picker_button("save.slot.new"))
	assert_dict(Slots.snapshot(_dir)).is_equal(was)
	assert_str(_m.own_slot()).is_equal("")
	assert_bool(_m.unsaved()).is_true()


func test_g08_cancel_writes_nothing_and_returns_to_new_save() -> void:
	await _assert_given_up("Cancel")


func test_g08_esc_in_the_field_writes_nothing_and_returns_to_new_save() -> void:
	await _assert_given_up("Esc")


func test_g08_esc_outside_the_field_writes_nothing_and_returns_to_new_save() -> void:
	await _assert_given_up("Esc on Cancel")


func test_g08_the_next_esc_closes_the_picker() -> void:
	if not await _open_step():
		return
	await _m.esc()
	await _m.esc()
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.menu_open()).is_true()


# --- G9, G11, G12: no name is asked -------------------------------------------------------------


func _assert_no_step_and_label_kept() -> void:
	assert_bool(_m.name_step_open()).is_false()
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_m.stored_name(OWN)).is_equal("Changed")
	assert_str(Labels.stored(_dir, OWN)).is_equal("My label")


func test_g09_save_asks_no_name_and_keeps_the_label() -> void:
	if not await _open_with_own():
		return
	await _m.open_menu()
	await _m.choose("menu.game.save")
	_assert_no_step_and_label_kept()


func test_g09_choosing_the_current_save_asks_no_name_and_keeps_the_label() -> void:
	if not await _open_with_own():
		return
	if not await _m.open_picker() or not await _m.choose_slot("My label"):
		return
	_assert_no_step_and_label_kept()


func test_g11_a_newer_own_file_gets_a_new_slot_with_no_name_asked() -> void:
	if not await _open_with_own():
		return
	Slots.write_newer(_dir, OWN)
	var was: Dictionary = Slots.snapshot(_dir)
	var names: Array[String] = _m.files()
	await _m.open_menu()
	await _m.choose("menu.game.save")
	assert_bool(_m.name_step_open()).is_false()
	assert_str(_new_label(names)).is_equal(Labels.NO_FILE)
	for file_name: String in was:
		assert_bool(SaveFixtures.read_bytes(_dir.path_join(file_name)) == was[file_name]).is_true()


func test_g12_an_autosave_changes_no_label() -> void:
	if not await _open_with_own():
		return
	await _m.autosave_now()
	assert_array(_m.files()).contains([Rig.AUTOSAVE])
	assert_array(_m.files()).not_contains(["autosave.label"])
	assert_str(Labels.stored(_dir, OWN)).is_equal("My label")


# --- G18 ----------------------------------------------------------------------------------------


func _assert_step_stays(error_key: String, was: Dictionary) -> void:
	assert_bool(_m.notice_shows(error_key)).is_true()
	assert_bool(_m.shows("save.status.saved")).is_false()
	assert_bool(_m.name_step_open()).is_true()
	assert_str(_m.step_field().text).is_equal("Keep this")
	assert_object(_m.focus_owner()).is_same(_m.step_field())
	assert_str(_m.own_slot()).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g18_a_failed_new_save_keeps_the_step_open_with_the_typed_text() -> void:
	Slots.write_slot(_dir, OTHER, "Other")
	Labels.write(_dir, OTHER, "Theirs")
	if not await _open_step():
		return
	var was: Dictionary = Slots.snapshot(_dir)
	_m.stamp = "not a stamp"
	await _type("Keep this")
	await _m.activate(_m.step_button("menu.game.save"), "Save")
	_assert_step_stays("save.error.internal", was)


func test_g18_a_new_save_that_cannot_be_written_keeps_the_step_open() -> void:
	SaveFixtures.write_text(_dir.path_join("file"), "not a folder")
	if not await _m.open(self, _dir.path_join("file")):
		return
	await _m.rename("Mine")
	if not await _m.open_picker("menu.game.save") or not await _m.open_name_step():
		return
	await _type("Keep this")
	await _tap(KEY_ENTER)
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_m.name_step_open()).is_true()
	assert_str(_m.step_field().text).is_equal("Keep this")
	assert_object(_m.focus_owner()).is_same(_m.step_field())
	assert_str(_m.own_slot()).is_equal("")


func test_g18_a_failed_replace_shows_the_error_and_the_row_keeps_its_label() -> void:
	Slots.write_slot(_dir, OTHER, "Other")
	Labels.write(_dir, OTHER, "Theirs")
	if not await _m.open(self, _dir):
		return
	await _m.rename("Mine")
	if not await _m.open_picker() or not await _m.choose_slot("Theirs"):
		return
	_m.block_write(OTHER)
	await _m.answer("save.replace.confirm")
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	var entry: Dictionary = _m.picker_row("Theirs")
	if not entry.is_empty():
		assert_str(Menu.line_text(entry["row"], "NameLabel")).is_equal("Theirs")
	assert_str(_m.stored_name(OTHER)).is_equal("Other")


# --- G23 ----------------------------------------------------------------------------------------


func test_g23_a_language_change_keeps_the_text_and_translates_the_rest() -> void:
	if not await _open_step(""):
		return
	await _type("Typed")
	await Ui.set_language(self, "hu")
	assert_bool(_m.name_step_open()).is_true()
	assert_str(_m.step_field().text).is_equal("Typed")
	assert_str(_title()).is_equal("Nevezd el a mentést (nem kötelező)")
	assert_str(_placeholder()).is_equal("Akváriumom")
	assert_array(Menu.texts(_m.name_step())).contains(["Mentés", "Mégse"])
	await Ui.set_language(self, "en")
	assert_str(_m.step_field().text).is_equal("Typed")
	assert_str(_title()).is_equal("Name this save (optional)")
	assert_str(_placeholder()).is_equal("My aquarium")


func test_g23_closing_the_menu_discards_the_name_step() -> void:
	if not await _open_step():
		return
	await _type("Never")
	_m.menu.call("close")
	await _m.frames()
	assert_bool(_m.name_step_open()).is_false()
	assert_array(_m.files()).is_empty()
	await _m.open_menu()
	assert_bool(_m.name_step_open()).is_false()
	assert_object(_m.menu_entry("menu.game.resume")).is_not_null()
