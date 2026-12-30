extends GdUnitTestSuite
## #69 code review round 1, M1 (owner: developer): the same field node serves every opening, so
## undo and redo in it must never reach the text of an earlier one, and Ctrl+Z right after opening
## leaves the opened text. For the fish card and for the aquarium name in Tank details. The fish
## panel goes from one fish to the other; the one aquarium gets its second name from outside, as a
## load gives it.

const Ren := preload("res://tests/helpers/rename_rig.gd")
const Names := preload("res://tests/helpers/name_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Fp := preload("res://tests/helpers/fish_panel_rig.gd")

## The first opening ends with a confirmed edit, with Cancel, or with Esc.
const WAYS: Array[String] = ["confirm", "cancel", "escape"]
const PRESSES := 6

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _rig: Ren = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("name_field_history")


func after_test() -> void:
	_rig = null
	Ui.end_language_isolation(_language_state, _saved_locale)


## A fresh panel for the subject, replacing an earlier one of the same test.
func _open(subject: String, stored: String) -> bool:
	if _rig != null:
		_rig.close()
	_rig = Ren.make(self, subject, stored)
	return await _rig.open()


## Opens the field on the first name, types another text and leaves the field the given way.
func _earlier_opening(way: String) -> bool:
	if not await _rig.start():
		return false
	await _rig.type("Zed")
	if way == "confirm":
		await _rig.enter()
	elif way == "cancel":
		await _rig.press(_rig.cancel())
	else:
		await _rig.esc()
	assert_bool(_rig.is_field_open()).override_failure_message(way).is_false()
	return true


## Puts the second name on the panel: the other fish of the list, or a new aquarium name.
func _show_second(stored: String) -> void:
	if _rig.subject == Ren.TANK_SUBJECT:
		_rig.set_stored(stored)
		await _rig.frames()
		return
	var fish: FishInstance = _rig.model.get_fish(Ren.OTHER).copy()
	fish.nickname = stored
	_rig.model.apply_replace_fish(fish)
	await _rig.frames()
	await Fp.click(self, Fp.name_button(_rig.controls, Ren.OTHER))


func _second_stored() -> String:
	if _rig.subject == Ren.TANK_SUBJECT:
		return _rig.stored()
	return _rig.model.get_fish(Ren.OTHER).nickname


## The text of the field after each of several presses of one undo or redo key.
func _press_history(keycode: Key, shift: bool = false) -> Array[String]:
	var seen: Array[String] = []
	for press: int in PRESSES:
		await _rig.key(keycode, true, shift)
		seen.append(_rig.field().text)
	return seen


## Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z leave the just opened text as it is, after every single press.
func _assert_history_does_nothing(opened: String, what: String) -> void:
	var unchanged: Array[String] = []
	unchanged.resize(PRESSES)
	unchanged.fill(opened)
	for step: Array in [[KEY_Z, false], [KEY_Y, false], [KEY_Z, true]]:
		var seen: Array[String] = await _press_history(step[0], step[1])
		var keys: String = "Ctrl+Shift+" if step[1] else "Ctrl+"
		var message: String = (
			"%s, %s: after %s%s the field held %s, expected '%s' each time"
			% [_rig.subject, what, keys, OS.get_keycode_string(step[0]), seen, opened]
		)
		assert_array(seen).override_failure_message(message).is_equal(unchanged)


## Enter right after the undo and redo keys runs no command and stores nothing.
func _assert_enter_changes_nothing(stored: String, got: Callable, what: String) -> void:
	var steps: int = _rig.history.get_undo_count()
	var message: String = "%s, %s: Enter after undo and redo" % [_rig.subject, what]
	await _rig.enter()
	assert_bool(_rig.is_field_open()).override_failure_message(message).is_false()
	assert_str(str(got.call())).override_failure_message(message).is_equal(stored)
	assert_int(_rig.history.get_undo_count()).override_failure_message(message).is_equal(steps)


func test_m1_ctrl_z_right_after_the_first_opening_keeps_the_text() -> void:
	for subject: String in Ren.SUBJECTS:
		for stored: String in ["Bella", ""]:
			if not await _open(subject, stored) or not await _rig.start():
				return
			var what: String = "first opening of '%s'" % stored
			await _assert_history_does_nothing(stored, what)
			await _assert_enter_changes_nothing(stored, _rig.stored, what)


func test_m1_another_name_never_gets_text_from_an_earlier_opening() -> void:
	for subject: String in Ren.SUBJECTS:
		for way: String in WAYS:
			for second: String in ["Bella", ""]:
				if not await _open(subject, "Alfred") or not await _earlier_opening(way):
					return
				await _show_second(second)
				if not await _rig.start():
					return
				var what: String = "'%s' after %s of Alfred" % [second, way]
				assert_str(_rig.field().text).override_failure_message(what).is_equal(second)
				await _assert_history_does_nothing(second, what)
				await _assert_enter_changes_nothing(second, _second_stored, what)


func test_m1_reopening_the_same_name_never_reaches_the_earlier_opening() -> void:
	for subject: String in Ren.SUBJECTS:
		for way: String in WAYS:
			if not await _open(subject, "Alfred") or not await _earlier_opening(way):
				return
			var stored: String = "Zed" if way == "confirm" else "Alfred"
			if not await _rig.start():
				return
			var what: String = "reopened after %s" % way
			assert_str(_rig.field().text).override_failure_message(what).is_equal(stored)
			await _assert_history_does_nothing(stored, what)
			await _assert_enter_changes_nothing(stored, _rig.stored, what)


func test_m1_an_over_long_name_never_comes_back_in_another_field() -> void:
	var long: String = "q".repeat(60)
	for subject: String in Ren.SUBJECTS:
		for way: String in ["Enter", "Cancel"]:
			if not await _open(subject, long) or not await _rig.start():
				return
			assert_str(_rig.field().text).is_equal(long)
			if way == "Enter":
				await _rig.enter()
			else:
				await _rig.press(_rig.cancel())
			assert_str(_rig.stored()).is_equal(long)
			await _show_second("Bella")
			if not await _rig.start():
				return
			var what: String = "Bella after %s on 60 characters" % way
			await _assert_history_does_nothing("Bella", what)
			await _assert_enter_changes_nothing("Bella", _second_stored, what)


func test_m1_after_an_edit_ctrl_z_goes_back_to_the_opened_text_and_no_further() -> void:
	for subject: String in Ren.SUBJECTS:
		for edit: String in ["typed", "pasted"]:
			if not await _open(subject, "Alfred") or not await _earlier_opening("confirm"):
				return
			await _show_second("Bella")
			if not await _rig.start():
				return
			if edit == "typed":
				await _rig.type("Rex")
			elif Names.set_clipboard(_rig.field(), "Rex"):
				Names.paste(_rig.controls.get_viewport())
				await _rig.frames()
			var what: String = "%s, %s over Bella" % [subject, edit]
			assert_str(_rig.field().text).override_failure_message(what).is_equal("Rex")
			_assert_undo_stops_at("Bella", await _press_history(KEY_Z), what)
			var redone: Array[String] = await _press_history(KEY_Y)
			var message: String = "%s: Ctrl+Y gave %s" % [what, redone]
			assert_str(redone[-1]).override_failure_message(message).is_equal("Rex")
			for text: String in redone:
				assert_bool(text in ["Zed", "Alfred"]).override_failure_message(message).is_false()


## The presses end on the opened text, stay there once they reach it and never show an old name.
func _assert_undo_stops_at(opened: String, seen: Array[String], what: String) -> void:
	var message: String = (
		"%s: Ctrl+Z gave %s, expected to end and stay on '%s'" % [what, seen, opened]
	)
	assert_str(seen[-1]).override_failure_message(message).is_equal(opened)
	var reached: int = seen.find(opened)
	for index: int in seen.size():
		assert_bool(seen[index] in ["Zed", "Alfred"]).override_failure_message(message).is_false()
		if reached >= 0 and index > reached:
			assert_str(seen[index]).override_failure_message(message).is_equal(opened)
