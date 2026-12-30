# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #215 in the real main scene: the autosave in the slot list (B3), the recovery question of a
## load (B11), the load question (B13, B14, B16) and the two notes (B7, B10).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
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
	_language_state = Ui.begin_language_isolation("autosave_menu_lang")
	_dir = SaveFixtures.make_dir("autosave_menu")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main with a slot "Other"; false while the feature is missing.
func _open() -> bool:
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	return await _m.open(self, _dir) and _m.autosaver() != null


## The same with a leftover autosave "Recovered", as part C will have it: no question at start.
func _open_with_leftover() -> bool:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	return await _open()


func _mark() -> String:
	return Menu.translated("save.list.autosave")


func _bytes(file_name: String) -> PackedByteArray:
	return SaveFixtures.read_bytes(_dir.path_join(file_name))


func _name() -> String:
	return _m.s.model.get_aquarium_name()


func _focused() -> String:
	var button: Button = get_viewport().gui_get_focus_owner() as Button
	return "" if button == null else Menu.shown(button)


func _assert_load_question(body: String) -> void:
	assert_bool(_m.dialog_open()).is_true()
	var there: bool = _m.has_text(_m.dialog(), Menu.translated(body))
	assert_bool(there).override_failure_message("the question lacks %s" % body).is_true()
	assert_array(_m.dialog_buttons()).contains_exactly_in_any_order(
		[Menu.translated("save.load.cancel"), Menu.translated("save.load.confirm")]
	)


func _assert_recovery_question() -> void:
	assert_bool(_m.dialog_open()).is_true()
	for key: String in ["save.recover.title", "save.recover.body"]:
		var there: bool = _m.has_text(_m.dialog(), Menu.translated(key))
		assert_bool(there).override_failure_message("the question lacks %s" % key).is_true()
	(
		assert_array(_m.dialog_buttons())
		. contains_exactly_in_any_order(
			[
				Menu.translated("save.recover.open"),
				Menu.translated("save.recover.discard"),
				Menu.translated("save.recover.cancel"),
			]
		)
	)
	assert_str(_focused()).is_equal(Menu.translated("save.recover.cancel"))


# --- B3: the autosave in the list --------------------------------------------------------------


func test_b03_the_autosave_is_in_the_list_with_its_mark_and_no_other_row_has_it() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	await _m.autosave_now()
	await _m.open_list()
	assert_int(_m.rows().size()).is_equal(2)
	var auto: Dictionary = _m.row_with(_mark())
	if auto.is_empty():
		return
	assert_bool(_m.has_text(auto["row"], "Mine")).is_true()
	assert_bool(_m.has_text(_m.row_with("Other")["row"], _mark())).is_false()


func test_b03_the_mark_follows_the_language() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_list()
	await Ui.set_language(self, "hu")
	assert_bool(_m.has_text(_m.save_list(), "Automatikus mentés")).is_true()
	await Ui.set_language(self, "en")
	assert_bool(_m.has_text(_m.save_list(), "Autosave")).is_true()


func test_b03_the_autosave_can_be_loaded_like_a_slot() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_list()
	await _m.press_load(_mark())
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_name()).is_equal("Recovered")
	assert_bool(_m.menu_open()).is_false()


func test_b03_the_autosave_can_be_deleted_like_a_slot() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_list()
	await _m.press_delete(_mark())
	await _m.answer("save.delete.confirm")
	assert_array(_m.files()).is_equal(["other.json"])
	assert_int(_m.rows().size()).is_equal(1)
	await _m.press_load("Other")
	assert_bool(_m.dialog_open()).is_false()


func test_b03_a_list_opened_during_an_autosave_has_it() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	_m.autosaver().call("step", 300.0)
	await _m.open_list()
	assert_bool(_m.row_with(_mark()).is_empty()).is_false()


# --- B11: the recovery question of a load ------------------------------------------------------


func _ask_recovery() -> bool:
	if not await _open_with_leftover():
		return false
	await _m.open_list()
	await _m.press_load("Other")
	return true


func test_b11_loading_another_slot_asks_about_the_leftover_with_three_buttons() -> void:
	if not await _ask_recovery():
		return
	_assert_recovery_question()
	assert_str(_name()).is_equal("")


func _assert_cancel_changes_nothing(use_esc: bool) -> void:
	if not await _ask_recovery():
		return
	_assert_recovery_question()
	var files: Dictionary = Slots.snapshot(_dir)
	if use_esc:
		await _m.esc()
	else:
		await _m.answer("save.recover.cancel")
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.list_open()).is_true()
	assert_str(_name()).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
	await _m.press_load("Other")
	_assert_recovery_question()


func test_b11_cancel_changes_nothing_and_the_question_returns() -> void:
	await _assert_cancel_changes_nothing(false)


func test_b11_esc_is_cancel() -> void:
	await _assert_cancel_changes_nothing(true)


func test_b11_open_the_autosave_opens_it_and_keeps_the_file() -> void:
	if not await _ask_recovery():
		return
	await _m.answer("save.recover.open")
	assert_str(_name()).is_equal("Recovered")
	assert_bool(_m.dialog_open()).is_false()
	assert_array(_m.files()).contains([AUTOSAVE])


func test_b11_go_on_loads_the_chosen_slot_and_deletes_the_autosave() -> void:
	if not await _ask_recovery():
		return
	await _m.answer("save.recover.discard")
	assert_str(_name()).is_equal("Other")
	assert_array(_m.files()).is_equal(["other.json"])


func test_b11_go_on_with_a_load_that_fails_keeps_the_autosave() -> void:
	if not await _ask_recovery():
		return
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	Slots.write_damaged(_dir, "other.json")
	await _m.answer("save.recover.discard")
	assert_bool(_m.notice_shows("save.error.damaged")).is_true()
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()


func _ask_recovery_while_unsaved() -> bool:
	if not await _open_with_leftover():
		return false
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load("Other")
	_assert_recovery_question()
	await _m.answer("save.recover.discard")
	_assert_load_question("save.load.body_no_slot")
	return true


func test_b11_go_on_with_unsaved_work_asks_the_load_question_and_cancel_keeps_both() -> void:
	if not await _ask_recovery_while_unsaved():
		return
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	await _m.answer("save.load.cancel")
	assert_str(_name()).is_equal("Changed")
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()


func test_b11_go_on_and_load_deletes_the_autosave_after_the_load() -> void:
	if not await _ask_recovery_while_unsaved():
		return
	await _m.answer("save.load.confirm")
	assert_str(_name()).is_equal("Other")
	assert_array(_m.files()).is_equal(["other.json"])


func test_b11_no_tick_writes_over_the_autosave_while_the_question_is_open() -> void:
	if not await _open_with_leftover():
		return
	await _m.rename("Changed")
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	await _m.autosave_now()
	await _m.open_list()
	await _m.press_load("Other")
	await _m.autosave_now()
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()


func test_b11_the_pointer_presses_the_buttons_where_they_are() -> void:
	if not await _ask_recovery():
		return
	var found: Array[Button] = Menu.buttons(_m.dialog(), "save.recover.discard")
	assert_int(found.size()).is_equal(1)
	if found.size() != 1:
		return
	await _m.click_on(found[0])
	assert_str(_name()).is_equal("Other")


func test_b11_the_focus_stays_in_the_question() -> void:
	if not await _ask_recovery():
		return
	var seen: Dictionary = {}
	for index: int in 6:
		_m.s.tap(KEY_TAB)
		await _m.frames()
		seen[_focused()] = true
		var owner_control: Control = get_viewport().gui_get_focus_owner()
		assert_bool(owner_control != null and _m.dialog().is_ancestor_of(owner_control)).is_true()
	assert_int(seen.size()).is_equal(3)


# --- B13, B14: loading the autosave that holds the open aquarium ---------------------------------


## A new aquarium, autosaved as "Mine", with the list open.
func _autosaved_list() -> bool:
	if not await _open():
		return false
	await _m.rename("Mine")
	await _m.autosave_now()
	await _m.rename("Later")
	await _m.open_list()
	return true


func test_b13_loading_the_autosave_asks_with_the_load_body_also_without_an_own_slot() -> void:
	if not await _autosaved_list():
		return
	await _m.press_load(_mark())
	_assert_load_question("save.load.body")


func test_b13_load_brings_the_autosave_and_keeps_the_file() -> void:
	if not await _autosaved_list():
		return
	await _m.press_load(_mark())
	await _m.answer("save.load.confirm")
	assert_str(_name()).is_equal("Mine")
	assert_array(_m.files()).contains([AUTOSAVE])


func test_b13_cancel_changes_nothing() -> void:
	if not await _autosaved_list():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	await _m.press_load(_mark())
	await _m.answer("save.load.cancel")
	assert_str(_name()).is_equal("Later")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_b13_after_undo_the_autosave_loads_with_no_question() -> void:
	if not await _open():
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.resume")
	await _m.rename("Work")
	await _m.autosave_now()
	_m.s.history.undo()
	await _m.open_list()
	await _m.press_load(_mark())
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_name()).is_equal("Work")
	assert_array(_m.files()).contains([AUTOSAVE])


func test_b14_a_recovered_aquarium_asks_before_another_slot_is_loaded() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_list()
	await _m.press_load(_mark())
	await _m.open_list()
	await _m.press_load("Other")
	_assert_load_question("save.load.body_no_slot")


func test_b06_save_in_the_menu_removes_the_autosave_from_the_list() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	await _m.autosave_now()
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.load")
	assert_int(_m.rows().size()).is_equal(2)
	assert_bool(_m.has_text(_m.save_list(), _mark())).is_false()


# --- B16 ----------------------------------------------------------------------------------------


## Saved as "Mine", unchanged; then the own file is broken from outside. Returns its name.
func _saved_then_broken(remove: bool) -> String:
	if not await _open():
		return ""
	await _m.rename("Mine")
	await _m.open_menu()
	if not await _m.first_save():
		return ""
	await _m.choose("menu.game.resume")
	var made: Array[String] = _m.new_files(["other.json"])
	assert_int(made.size()).is_equal(1)
	if made.size() != 1:
		return ""
	if remove:
		DirAccess.remove_absolute(_dir.path_join(made[0]))
	else:
		Slots.write_damaged(_dir, made[0])
	await _m.open_list()
	return made[0]


func test_b16_with_the_own_file_gone_loading_another_slot_asks_with_the_no_slot_body() -> void:
	if await _saved_then_broken(true) == "":
		return
	await _m.press_load("Other")
	_assert_load_question("save.load.body_no_slot")


func test_b16_loading_the_broken_own_row_asks_with_the_load_body_and_fails_safely() -> void:
	if await _saved_then_broken(false) == "":
		return
	await _m.press_load(Menu.translated("save.error.damaged"))
	_assert_load_question("save.load.body")
	await _m.answer("save.load.confirm")
	assert_bool(_m.notice_shows("save.error.damaged")).is_true()
	assert_str(_name()).is_equal("Mine")


# --- B7, B10: the notes ---------------------------------------------------------------------------


func _note_shown(key: String) -> bool:
	return _m.has_text(_m.menu, Menu.translated(key))


## The running 8 second timer of a note; null when there is none.
func _note_timer() -> Timer:
	for node: Node in _m.menu.find_children("*", "Timer", true, false):
		var timer: Timer = node as Timer
		if not timer.is_stopped() and is_equal_approx(timer.wait_time, 8.0):
			return timer
	return null


## The note is visible without the menu, takes no input, leaves the room usable and goes away.
func _assert_note(key: String) -> void:
	assert_bool(_note_shown(key)).override_failure_message("no note %s" % key).is_true()
	assert_bool(_m.menu_open()).is_false()
	assert_bool(WorldInput.is_blocked(get_tree())).is_false()
	for control: Control in Menu.text_controls(_m.menu):
		if Menu.shown(control) != Menu.translated(key):
			continue
		var node: Node = control
		while node != _m.menu:
			assert_int((node as Control).mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
			node = node.get_parent()
	var timer: Timer = _note_timer()
	assert_object(timer).override_failure_message("no 8 s timer for the note").is_not_null()
	if timer != null:
		timer.timeout.emit()
		await _m.frames()
		assert_bool(_note_shown(key)).is_false()


func test_b07_a_failed_autosave_shows_its_note_and_play_goes_on() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	SaveFixtures.write_text(_dir.path_join(AUTOSAVE + ".tmp").path_join("keep.txt"), "x")
	await _m.autosave_now()
	await _assert_note("save.status.autosave_failed")


func test_b10_a_newer_autosave_shows_its_note_once() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	if not await _open():
		return
	assert_bool(_note_shown("save.status.autosave_blocked")).is_false()
	await _m.rename("Mine")
	await _m.autosave_now()
	await _assert_note("save.status.autosave_blocked")
	await _m.autosave_now()
	assert_bool(_note_shown("save.status.autosave_blocked")).is_false()


func test_b10_loading_beside_a_newer_autosave_asks_no_recovery_question() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	if not await _open():
		return
	await _m.open_list()
	await _m.press_load("Other")
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_name()).is_equal("Other")


# --- code review round 1: Open the autosave from the list with unsaved work (M2, m1) -------------


## Leftover, an unsaved aquarium, Load "Other", then "Open the autosave".
func _open_from_question_while_unsaved(with_own_slot: bool) -> bool:
	if not await _open_with_leftover():
		return false
	if with_own_slot:
		await _m.open_menu()
		if not await _m.first_save():
			return false
		await _m.choose("menu.game.resume")
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load("Other")
	_assert_recovery_question()
	await _m.answer("save.recover.open")
	return true


func test_m2_open_the_autosave_asks_the_load_question_without_an_own_slot() -> void:
	if not await _open_from_question_while_unsaved(false):
		return
	_assert_load_question("save.load.body_no_slot")
	assert_str(_name()).is_equal("Changed")


func test_m2_open_the_autosave_asks_the_load_question_with_an_own_slot() -> void:
	if not await _open_from_question_while_unsaved(true):
		return
	_assert_load_question("save.load.body")
	assert_str(_name()).is_equal("Changed")


func _assert_refusing_the_load_changes_nothing(use_esc: bool) -> void:
	if not await _open_from_question_while_unsaved(false):
		return
	_assert_load_question("save.load.body_no_slot")
	if not _m.dialog_open():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	if use_esc:
		await _m.esc()
	else:
		await _m.answer("save.load.cancel")
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.list_open()).is_true()
	assert_str(_name()).is_equal("Changed")
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
	await _m.press_load("Other")
	_assert_recovery_question()


func test_m2_cancel_of_that_load_question_changes_nothing() -> void:
	await _assert_refusing_the_load_changes_nothing(false)


func test_m2_esc_of_that_load_question_changes_nothing() -> void:
	await _assert_refusing_the_load_changes_nothing(true)


func test_m2_load_at_that_question_opens_the_autosave_and_keeps_the_file() -> void:
	if not await _open_from_question_while_unsaved(false):
		return
	_assert_load_question("save.load.body_no_slot")
	if not _m.dialog_open():
		return
	await _m.answer("save.load.confirm")
	assert_str(_name()).is_equal("Recovered")
	assert_array(_m.files()).contains([AUTOSAVE])


func test_m2_a_saved_aquarium_gets_no_extra_question() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.load")
	await _m.press_load("Other")
	await _m.answer("save.recover.open")
	assert_bool(_m.dialog_open()).is_false()
	assert_str(_name()).is_equal("Recovered")


func test_m1_the_autosave_row_says_the_aquarium_is_lost_when_it_has_no_slot() -> void:
	if not await _open_with_leftover():
		return
	await _m.rename("Never saved")
	await _m.open_list()
	await _m.press_load(_mark())
	_assert_load_question("save.load.body_no_slot")


func test_m1_the_autosave_row_says_changes_are_lost_when_it_has_a_slot() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.resume")
	await _m.rename("Changed")
	await _m.open_list()
	await _m.press_load(_mark())
	_assert_load_question("save.load.body")


# --- code review round 1: an unreadable autosave (M1) -------------------------------------------


func _leftover_is_there() -> bool:
	var session: RefCounted = _m.session()
	return session.call("has_leftover")


func test_m1_open_from_the_question_while_unreadable_keeps_the_leftover() -> void:
	if not await _ask_recovery():
		return
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	Rig.lock(_dir, AUTOSAVE)
	await _m.answer("save.recover.open")
	assert_bool(_m.notice_shows("save.error.not_found")).is_true()
	assert_bool(_leftover_is_there()).is_true()
	Rig.unlock(_dir, AUTOSAVE)
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()
	await _m.press_load("Other")
	_assert_recovery_question()
	if _m.dialog_open():
		await _m.answer("save.recover.open")
		assert_str(_name()).is_equal("Recovered")


func test_m1_the_autosave_row_while_unreadable_keeps_the_leftover() -> void:
	if not await _open_with_leftover():
		return
	await _m.open_list()
	Rig.lock(_dir, AUTOSAVE)
	await _m.press_load(_mark())
	assert_bool(_m.notice_shows("save.error.not_found")).is_true()
	assert_bool(_leftover_is_there()).is_true()
	Rig.unlock(_dir, AUTOSAVE)
	await _m.press_load("Other")
	_assert_recovery_question()


func test_m1_go_on_from_the_list_while_unreadable_keeps_the_file_intact() -> void:
	if not await _ask_recovery():
		return
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	Rig.lock(_dir, AUTOSAVE)
	await _m.answer("save.recover.discard")
	assert_str(_name()).is_equal("Other")
	Rig.unlock(_dir, AUTOSAVE)
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()
