# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214: the two questions (delete, load) and the error texts, in the real main scene
## (A8, A9, A11, A17, A18, A20).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Factory := preload("res://tests/helpers/factory.gd")

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_dialogs_lang")
	_dir = SaveFixtures.make_dir("save_dialogs")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main with a slot "Other"; false while the feature is missing.
func _open() -> bool:
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	return await _m.open(self, _dir)


## Saves the aquarium as "Mine", changes it to "Changed" and opens the list. Returns the own
## slot's file name, "" when saving did not work.
func _saved_then_changed() -> String:
	await _m.rename("Mine")
	await _m.open_menu()
	if not await _m.first_save():
		return ""
	var made: Array[String] = _m.new_files(["other.json"])
	assert_int(made.size()).is_equal(1)
	if made.size() != 1:
		return ""
	await _m.choose("menu.game.resume")
	await _m.rename("Changed")
	await _m.open_list()
	return made[0]


func _focused() -> String:
	var button: Button = get_viewport().gui_get_focus_owner() as Button
	return "" if button == null else Menu.shown(button)


## The load question with the given body: title, that body and not the other, exactly Cancel and
## Load (so no Save), the focus on Cancel.
func _assert_load_question(body: String) -> void:
	assert_bool(_m.dialog_open()).is_true()
	var other: String = "save.load.body" if body != "save.load.body" else "save.load.body_no_slot"
	for key: String in ["save.load.title", body]:
		var there: bool = _m.has_text(_m.dialog(), Menu.translated(key))
		assert_bool(there).override_failure_message("the question lacks %s" % key).is_true()
	assert_bool(_m.has_text(_m.dialog(), Menu.translated(other))).is_false()
	assert_array(_m.dialog_buttons()).contains_exactly_in_any_order(
		[Menu.translated("save.load.cancel"), Menu.translated("save.load.confirm")]
	)
	assert_str(_focused()).is_equal(Menu.translated("save.load.cancel"))


# --- A8: another slot -------------------------------------------------------------------------


func test_a08_a_never_saved_aquarium_is_told_that_all_of_it_will_be_lost() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load("Other")
	_assert_load_question("save.load.body_no_slot")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")


func test_a08_an_aquarium_with_its_own_slot_is_told_that_the_changes_will_be_lost() -> void:
	if not await _open():
		return
	if await _saved_then_changed() == "":
		return
	await _m.press_load("Other")
	_assert_load_question("save.load.body")


func _assert_nothing_changed_by_cancel(slot: String, use_esc: bool) -> void:
	if not await _open():
		return
	if await _saved_then_changed() == "":
		return
	await _m.press_load(slot)
	_assert_load_question("save.load.body")
	var files: Dictionary = Slots.snapshot(_dir)
	if use_esc:
		await _m.esc()
	else:
		await _m.answer("save.load.cancel")
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.list_open()).is_true()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_int(_m.s.history.get_undo_count()).is_equal(2)
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_a08_cancel_changes_nothing() -> void:
	await _assert_nothing_changed_by_cancel("Other", false)


func test_a08_esc_in_the_question_is_cancel() -> void:
	await _assert_nothing_changed_by_cancel("Other", true)


func test_a08_load_loads_the_chosen_slot_and_writes_nothing() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	var files: Dictionary = Slots.snapshot(_dir)
	await _m.open_list()
	await _m.press_load("Other")
	await _m.answer("save.load.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")
	assert_bool(_m.menu_open()).is_false()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_a08_a_load_that_fails_keeps_the_changes() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	await _m.open_list()
	Slots.write_damaged(_dir, "other.json")
	await _m.press_load("Other")
	await _m.answer("save.load.confirm")
	assert_bool(_m.notice_shows("save.error.damaged")).is_true()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_bool(_m.menu_open()).is_true()
	Slots.write_slot(_dir, "third.json", "Third")
	await _m.esc()
	await _m.esc()
	await _m.open_list()
	await _m.press_load("Third")
	assert_bool(_m.dialog_open()).is_true()


func test_a20_a_saved_aquarium_loads_without_a_question() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.load")
	await _m.press_load("Other")
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")


func test_a20_at_game_start_nothing_is_asked() -> void:
	if not await _open():
		return
	await _m.open_list()
	await _m.press_load("Other")
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")


# --- A17: the own slot ------------------------------------------------------------------------


func test_a17_loading_the_own_slot_unsaved_shows_the_same_load_question() -> void:
	if not await _open():
		return
	if await _saved_then_changed() == "":
		return
	await _m.press_load("Mine")
	_assert_load_question("save.load.body")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")


func test_a17_cancel_changes_nothing() -> void:
	await _assert_nothing_changed_by_cancel("Mine", false)


func test_a17_esc_is_cancel() -> void:
	await _assert_nothing_changed_by_cancel("Mine", true)


func test_a17_load_brings_the_last_save_and_writes_nothing() -> void:
	if not await _open():
		return
	if await _saved_then_changed() == "":
		return
	var files: Dictionary = Slots.snapshot(_dir)
	await _m.press_load("Mine")
	await _m.answer("save.load.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Mine")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_a17_a_load_of_the_own_slot_that_fails_keeps_the_changes() -> void:
	if not await _open():
		return
	var own: String = await _saved_then_changed()
	if own == "":
		return
	await _m.press_load("Mine")
	Slots.write_damaged(_dir, own)
	await _m.answer("save.load.confirm")
	assert_bool(_m.notice_shows("save.error.damaged")).is_true()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_int(_m.s.history.get_undo_count()).is_equal(2)
	assert_bool(_m.menu_open()).is_true()


# --- A9, A18: delete --------------------------------------------------------------------------


func test_a09_delete_asks_first_and_keep_it_keeps_the_slot() -> void:
	if not await _open():
		return
	await _m.open_list()
	await _m.press_delete("Other")
	assert_bool(_m.dialog_open()).is_true()
	assert_bool(_m.shows("save.delete.title")).is_true()
	assert_bool(_m.shows("save.delete.body")).is_true()
	assert_str(_focused()).is_equal(Menu.translated("save.delete.cancel"))
	assert_array(_m.files()).is_equal(["other.json"])
	await _m.answer("save.delete.cancel")
	assert_array(_m.files()).is_equal(["other.json"])
	assert_int(_m.rows().size()).is_equal(1)


func test_a09_confirming_removes_the_slot_and_its_row() -> void:
	if not await _open():
		return
	await _m.open_list()
	await _m.press_delete("Other")
	await _m.answer("save.delete.confirm")
	assert_array(_m.files()).is_empty()
	assert_int(_m.rows().size()).is_equal(0)
	assert_bool(_m.shows("save.list.empty")).is_true()


func test_a09_after_deleting_its_own_slot_the_aquarium_stays_open_and_unsaved() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.load")
	await _m.press_delete("Mine")
	await _m.answer("save.delete.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Mine")
	await _m.press_load("Other")
	_assert_load_question("save.load.body_no_slot")


func test_a18_a_failed_delete_says_so_and_the_slot_stays_loadable() -> void:
	if not await _open():
		return
	_m.fail_remove = true
	await _m.open_list()
	await _m.press_delete("Other")
	await _m.answer("save.delete.confirm")
	assert_bool(_m.notice_shows("save.error.delete_failed")).is_true()
	assert_array(_m.files()).is_equal(["other.json"])
	assert_int(_m.rows().size()).is_equal(1)
	await _m.press_load("Other")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")


# --- A11: the six error kinds (damaged and newer_version also in test_save_list) ----------------


func test_a11_not_found_has_its_text_when_the_file_is_gone() -> void:
	if not await _open():
		return
	await _m.open_list()
	DirAccess.remove_absolute(_dir.path_join("other.json"))
	await _m.press_load("Other")
	assert_bool(_m.notice_shows("save.error.not_found")).is_true()


## #242 G18: it is the name step that stays open.
func test_a11_write_failed_has_its_text() -> void:
	SaveFixtures.write_text(_dir.path_join("file"), "not a folder")
	if not await _m.open(self, _dir.path_join("file")):
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_m.name_step_open()).is_true()


## #242 G18: it is the name step that stays open.
func test_a11_path_refused_has_its_text_and_writes_nothing() -> void:
	var folder: String = "res://tests/fixtures/no_save_folder"
	if not await _m.open(self, folder):
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	assert_bool(_m.notice_shows("save.error.path_refused")).is_true()
	assert_bool(_m.name_step_open()).is_true()
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()


## #242 G18: it is the name step that stays open.
func test_a11_internal_has_its_text_and_writes_nothing() -> void:
	if not await _m.open(self, _dir):
		return
	_m.s.model.apply_insert_fish(Factory.fish("f0000001", &"neon_tetra"), 0)
	await _m.frames()
	# A variant the writer refuses.
	_m.s.model.get_fish_at(0).variant = 256
	await _m.open_menu()
	if not await _m.first_save():
		return
	assert_bool(_m.notice_shows("save.error.internal")).is_true()
	assert_bool(_m.name_step_open()).is_true()
	assert_array(_m.files()).is_empty()
