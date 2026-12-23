# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214: the three questions (delete, leave, revert) and the error texts, in the real main scene
## (A8, A9, A11, A12, A17, A18, A20).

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
	await _m.choose("menu.game.save")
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


# --- A8: leave --------------------------------------------------------------------------------


func test_a08_loading_another_slot_unsaved_asks_save_dont_save_or_cancel() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load("Other")
	assert_bool(_m.dialog_open()).is_true()
	assert_bool(_m.shows("save.leave.title")).is_true()
	assert_bool(_m.shows("save.leave.body")).is_true()
	for key: String in ["save.leave.save", "save.leave.discard", "save.leave.cancel"]:
		assert_int(Menu.buttons(_m.dialog(), key).size()).override_failure_message(key).is_equal(1)
	assert_str(_focused()).is_equal(Menu.translated("save.leave.cancel"))
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")


func _assert_nothing_changed_by_cancel(use_esc: bool) -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load("Other")
	var files: Dictionary = Slots.snapshot(_dir)
	if use_esc:
		await _m.esc()
	else:
		await _m.answer("save.leave.cancel")
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.list_open()).is_true()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_a08_cancel_changes_nothing() -> void:
	await _assert_nothing_changed_by_cancel(false)


func test_a08_esc_in_the_question_is_cancel() -> void:
	await _assert_nothing_changed_by_cancel(true)


func test_a08_save_saves_the_aquarium_and_then_loads_the_chosen_slot() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load("Other")
	await _m.answer("save.leave.save")
	var made: Array[String] = _m.new_files(["other.json"])
	assert_int(made.size()).is_equal(1)
	if made.size() == 1:
		assert_str(_m.stored_name(made[0])).is_equal("Changed")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")
	assert_bool(_m.menu_open()).is_false()


func test_a08_dont_save_loads_and_writes_nothing() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	var files: Dictionary = Slots.snapshot(_dir)
	await _m.open_list()
	await _m.press_load("Other")
	await _m.answer("save.leave.discard")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")
	assert_bool(_m.menu_open()).is_false()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_a08_a_failed_save_stops_the_load_and_shows_the_error() -> void:
	if not await _open():
		return
	var own: String = await _saved_then_changed()
	if own == "":
		return
	_m.block_write(own)
	await _m.press_load("Other")
	await _m.answer("save.leave.save")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_str(_m.stored_name(own)).is_equal("Mine")
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_m.menu_open()).is_true()


func test_a08_a_load_that_fails_after_dont_save_keeps_the_changes() -> void:
	if not await _open():
		return
	await _m.rename("Changed")
	await _m.open_list()
	Slots.write_damaged(_dir, "other.json")
	await _m.press_load("Other")
	await _m.answer("save.leave.discard")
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
	await _m.choose("menu.game.save")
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


# --- A17: revert ------------------------------------------------------------------------------


func test_a17_loading_the_own_slot_unsaved_asks_go_back_or_cancel_without_save() -> void:
	if not await _open():
		return
	if await _saved_then_changed() == "":
		return
	await _m.press_load("Mine")
	assert_bool(_m.dialog_open()).is_true()
	assert_bool(_m.shows("save.revert.title")).is_true()
	assert_bool(_m.shows("save.revert.body")).is_true()
	assert_int(Menu.buttons(_m.dialog(), "save.revert.confirm").size()).is_equal(1)
	assert_int(Menu.buttons(_m.dialog(), "save.revert.cancel").size()).is_equal(1)
	assert_int(Menu.buttons(_m.dialog(), "save.leave.save").size()).is_equal(0)
	assert_str(_focused()).is_equal(Menu.translated("save.revert.cancel"))
	await _m.answer("save.revert.cancel")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_bool(_m.list_open()).is_true()


func test_a17_go_back_brings_the_last_save_and_writes_nothing() -> void:
	if not await _open():
		return
	if await _saved_then_changed() == "":
		return
	var files: Dictionary = Slots.snapshot(_dir)
	await _m.press_load("Mine")
	await _m.answer("save.revert.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Mine")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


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
	await _m.choose("menu.game.save")
	await _m.choose("menu.game.load")
	await _m.press_delete("Mine")
	await _m.answer("save.delete.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Mine")
	await _m.press_load("Other")
	assert_bool(_m.dialog_open()).is_true()
	assert_bool(_m.shows("save.leave.title")).is_true()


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


func test_a11_write_failed_has_its_text() -> void:
	SaveFixtures.write_text(_dir.path_join("file"), "not a folder")
	if not await _m.open(self, _dir.path_join("file")):
		return
	await _m.open_menu()
	await _m.choose("menu.game.save")
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()


func test_a11_path_refused_has_its_text_and_writes_nothing() -> void:
	var folder: String = "res://tests/fixtures/no_save_folder"
	if not await _m.open(self, folder):
		return
	await _m.open_menu()
	await _m.choose("menu.game.save")
	assert_bool(_m.notice_shows("save.error.path_refused")).is_true()
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()


func test_a11_internal_has_its_text_and_writes_nothing() -> void:
	if not await _m.open(self, _dir):
		return
	_m.s.model.apply_insert_fish(Factory.fish("f0000001", &"neon_tetra"), 0)
	await _m.frames()
	# A variant the writer refuses.
	_m.s.model.get_fish_at(0).variant = 256
	await _m.open_menu()
	await _m.choose("menu.game.save")
	assert_bool(_m.notice_shows("save.error.internal")).is_true()
	assert_array(_m.files()).is_empty()
