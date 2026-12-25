# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #215 in the real main scene: the Autosaver of main (B1), the question at game start (B12) and
## closing the window (B6, B12).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const MainScene := preload("res://tests/helpers/main_scene.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("main_autosave_lang")
	_dir = SaveFixtures.make_dir("main_autosave")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main as the game starts it, with the question at start switched on.
func _start_game() -> bool:
	_m.recovery_at_start = true
	return await _m.open(self, _dir) and _m.autosaver() != null


## Ends the run of the game and begins another one on the same folder.
func _restart() -> bool:
	_m.close()
	_m.main.free()
	_m = Menu.new()
	return await _start_game()


func _leftover() -> bool:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	return await _start_game()


func _name() -> String:
	return _m.s.model.get_aquarium_name()


func _close_window() -> void:
	_m.main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _m.frames()


func _assert_start_question() -> void:
	assert_bool(_m.dialog_open()).is_true()
	for key: String in ["save.recover.title", "save.recover.body"]:
		var there: bool = _m.has_text(_m.dialog(), Menu.translated(key))
		assert_bool(there).override_failure_message("the question lacks %s" % key).is_true()
	assert_array(_m.dialog_buttons()).contains_exactly_in_any_order(
		[Menu.translated("save.recover.open"), Menu.translated("save.recover.discard")]
	)


func _button(key: String) -> Button:
	var found: Array[Button] = Menu.buttons(_m.dialog(), key)
	assert_int(found.size()).is_equal(1)
	return found[0] if found.size() == 1 else null


# --- the wiring of main -------------------------------------------------------------------------


func test_b12_the_game_asks_at_start_by_default() -> void:
	var main: Node = MainScene.instantiate(_dir)
	var value: Variant = main.get("recovery_at_start")
	main.free()
	assert_that(value).is_equal(true)


func test_b01_main_has_a_running_autosaver_and_its_session() -> void:
	if not await _start_game():
		return
	assert_bool(_m.autosaver().is_processing()).is_true()
	assert_object(_m.session()).is_not_null()


func test_b01_the_autosaver_of_main_writes_the_open_aquarium() -> void:
	if not await _start_game():
		return
	await _m.rename("Mine")
	await _m.autosave_now()
	assert_str(_m.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b01_an_untouched_game_writes_nothing() -> void:
	var folder: String = _dir.path_join("never_made")
	_m.recovery_at_start = true
	if not await _m.open(self, folder) or not await _m.autosave_now():
		return
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()


# --- B12: the question at start ------------------------------------------------------------------


func test_b12_a_leftover_is_asked_about_at_start_with_two_buttons() -> void:
	if not await _leftover():
		return
	_assert_start_question()
	assert_bool(_m.shows("menu.game.resume")).is_false()
	assert_bool(WorldInput.is_blocked(get_tree())).is_true()
	var focused: Button = get_viewport().gui_get_focus_owner() as Button
	assert_object(focused).is_not_null()
	if focused != null:
		assert_str(Menu.shown(focused)).is_equal(Menu.translated("save.recover.open"))


func test_b12_esc_does_nothing_at_start() -> void:
	if not await _leftover():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	await _m.esc()
	await _m.esc()
	_assert_start_question()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_b12_open_the_autosave_opens_it_and_keeps_the_file() -> void:
	if not await _leftover():
		return
	var button: Button = _button("save.recover.open")
	if button == null:
		return
	await _m.click_on(button)
	assert_str(_name()).is_equal("Recovered")
	assert_bool(_m.menu_open()).is_false()
	assert_bool(WorldInput.is_blocked(get_tree())).is_false()
	assert_array(_m.files()).contains([AUTOSAVE])
	var session: RefCounted = _m.session()
	assert_bool(session.call("is_unsaved")).is_true()


func test_b12_go_on_without_it_deletes_it_and_the_new_aquarium_stays() -> void:
	if not await _leftover():
		return
	var button: Button = _button("save.recover.discard")
	if button == null:
		return
	await _m.click_on(button)
	assert_array(_m.files()).is_empty()
	assert_str(_name()).is_equal("")
	assert_bool(_m.menu_open()).is_false()
	assert_bool(WorldInput.is_blocked(get_tree())).is_false()


func test_b12_after_go_on_the_autosave_works_and_the_menu_is_as_usual() -> void:
	if not await _leftover():
		return
	await _m.answer("save.recover.discard")
	await _m.rename("Mine")
	await _m.autosave_now()
	assert_str(_m.stored_name(AUTOSAVE)).is_equal("Mine")
	await _m.open_menu()
	assert_bool(_m.shows("menu.game.resume")).is_true()
	assert_bool(_m.dialog_open()).is_false()


func test_b12_closing_the_window_keeps_the_file_and_the_next_start_asks_again() -> void:
	if not await _leftover():
		return
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(AUTOSAVE))
	await _close_window()
	assert_bool(SaveFixtures.read_bytes(_dir.path_join(AUTOSAVE)) == bytes).is_true()
	if await _restart():
		_assert_start_question()


func _assert_no_question() -> void:
	if not await _start_game():
		return
	assert_bool(_m.menu_open()).is_false()
	assert_bool(WorldInput.is_blocked(get_tree())).is_false()


func test_b12_without_an_autosave_nothing_is_asked() -> void:
	await _assert_no_question()


func test_b10_a_newer_autosave_is_not_asked_about_at_start() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	await _assert_no_question()


func test_b10_a_damaged_autosave_is_not_asked_about_at_start() -> void:
	Slots.write_damaged(_dir, AUTOSAVE)
	await _assert_no_question()


# --- closing the window ----------------------------------------------------------------------


func test_b06_closing_the_window_with_unsaved_work_keeps_the_autosave() -> void:
	if not await _start_game():
		return
	await _m.rename("Mine")
	await _m.autosave_now()
	var files: Dictionary = Slots.snapshot(_dir)
	await _close_window()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
	if await _restart():
		_assert_start_question()


func test_b06_closing_the_window_after_undo_deletes_the_stale_autosave() -> void:
	if not await _start_game():
		return
	await _m.rename("Mine")
	await _m.autosave_now()
	_m.s.history.undo()
	await _close_window()
	assert_array(_m.files()).is_empty()


# --- code review round 1: the start question when something fails (M1) --------------------------


func _press_start(key: String) -> bool:
	var button: Button = _button(key)
	if button == null:
		return false
	await _m.click_on(button)
	return true


func _bytes() -> PackedByteArray:
	return SaveFixtures.read_bytes(_dir.path_join(AUTOSAVE))


func test_m1_open_while_unreadable_keeps_the_start_question_so_it_can_be_tried_again() -> void:
	if not await _leftover():
		return
	var bytes: PackedByteArray = _bytes()
	Rig.lock(_dir, AUTOSAVE)
	if not await _press_start("save.recover.open"):
		return
	assert_bool(_m.shows("save.error.not_found")).is_true()
	_assert_start_question()
	assert_bool(WorldInput.is_blocked(get_tree())).is_true()
	await _m.esc()
	_assert_start_question()
	Rig.unlock(_dir, AUTOSAVE)
	assert_bool(_bytes() == bytes).is_true()
	if not _m.dialog_open() or not await _press_start("save.recover.open"):
		return
	assert_str(_name()).is_equal("Recovered")
	assert_bool(_m.menu_open()).is_false()


func test_m1_the_next_tick_does_not_write_over_a_leftover_that_failed_to_open() -> void:
	if not await _leftover():
		return
	var bytes: PackedByteArray = _bytes()
	Rig.lock(_dir, AUTOSAVE)
	if not await _press_start("save.recover.open"):
		return
	Rig.unlock(_dir, AUTOSAVE)
	await _m.rename("Mine")
	await _m.autosave_now()
	assert_bool(_bytes() == bytes).is_true()
	var session: RefCounted = _m.session()
	assert_bool(session.call("has_leftover")).is_true()


func test_m1_go_on_while_unreadable_says_so_and_keeps_the_file_intact() -> void:
	Slots.write_slot(_dir, "one.json", "one")
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Rig.write_link(_dir, "one.json")
	if not await _start_game():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	Rig.lock(_dir, AUTOSAVE)
	if not await _press_start("save.recover.discard"):
		return
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.notice_shows("save.error.delete_failed")).is_true()
	Rig.unlock(_dir, AUTOSAVE)
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
	await _m.autosave_now()
	assert_array(_m.files()).is_equal(["one.json"])


func test_b11_open_of_a_damaged_file_at_start_says_so() -> void:
	if not await _leftover():
		return
	Slots.write_damaged(_dir, AUTOSAVE)
	if not await _press_start("save.recover.open"):
		return
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.notice_shows("save.error.damaged")).is_true()


func test_b11_a_delete_that_fails_at_start_says_so() -> void:
	if not await _leftover():
		return
	_m.fail_remove = true
	if not await _press_start("save.recover.discard"):
		return
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.notice_shows("save.error.delete_failed")).is_true()
	assert_array(_m.files()).contains([AUTOSAVE])
