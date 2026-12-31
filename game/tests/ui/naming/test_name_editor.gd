# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #69 F1 to F5 with F3a to F3d, A1, A2, R2a, R5, U1 to U5 and U7 (owner: developer): the rename
## controls, the same checks for the fish card and for the aquarium name in Tank details, inside
## real TankControls. Names and drivers: tests/helpers/rename_rig.gd and name_api.gd.

const Ren := preload("res://tests/helpers/rename_rig.gd")
const Names := preload("res://tests/helpers/name_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")


## Presses Done while the history is busy running this command (U4).
class BusyCommand:
	extends Command
	var press: Callable

	func do() -> bool:
		press.call()
		return true

	func undo() -> bool:
		return true


var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _rig: Ren = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("name_editor")


func after_test() -> void:
	_rig = null
	Ui.end_language_isolation(_language_state, _saved_locale)


## A fresh panel for the subject, replacing an earlier one of the same test.
func _open(subject: String, stored: String = "") -> bool:
	if _rig != null:
		_rig.close()
	_rig = Ren.make(self, subject, stored)
	return await _rig.open()


func _field_closed_unchanged(stored: String, what: String) -> void:
	var message: String = "%s, %s" % [_rig.subject, what]
	assert_bool(_rig.is_field_open()).override_failure_message(message).is_false()
	assert_str(_rig.stored()).override_failure_message(message).is_equal(stored)
	assert_int(_rig.history.get_undo_count()).override_failure_message(message).is_equal(0)


func _focus_is(expected: Control, what: String) -> void:
	var focused: Control = _rig.focus()
	var message: String = (
		"%s, %s: the focus is on %s, expected %s"
		% [
			_rig.subject,
			what,
			String(focused.name) if focused != null else "nothing",
			String(expected.name) if expected != null else "nothing",
		]
	)
	assert_bool(focused == expected).override_failure_message(message).is_true()


# --- strings ------------------------------------------------------------------------------------


func test_a01_the_new_strings_are_translated() -> void:
	var expected: Dictionary = {
		"en": ["Rename", "Done", "Cancel", "Aquarium name"],
		"hu": ["Átnevezés", "Kész", "Mégse", "Akvárium neve"],
	}
	var keys: Array[String] = [
		"ui.rename.button",
		"ui.rename.confirm",
		"ui.rename.cancel",
		"tank.details.aquarium_name",
	]
	for code: String in expected:
		TranslationServer.set_locale(code)
		var found: Array = []
		for key: String in keys:
			found.append(str(TranslationServer.translate(key)))
		assert_array(found).is_equal(expected[code])


# --- F1: opening --------------------------------------------------------------------------------


func test_f01_rename_opens_a_focused_field_with_the_whole_name_selected() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Bubbles") or not await _rig.start():
			return
		_focus_is(_rig.field(), "after Rename")
		assert_str(_rig.field().text).is_equal("Bubbles")
		assert_str(_rig.field().get_selected_text()).is_equal("Bubbles")
		assert_bool(_rig.done().is_visible_in_tree()).is_true()
		assert_bool(_rig.cancel().is_visible_in_tree()).is_true()
		assert_str(Ui.shown(_rig.done())).is_equal("Done")
		assert_str(Ui.shown(_rig.cancel())).is_equal("Cancel")


func test_f01_without_a_name_the_field_is_empty_with_the_default_as_placeholder() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject):
			return
		assert_str(Ui.shown(_rig.rename_button())).is_equal("Rename")
		if not await _rig.start():
			return
		assert_str(_rig.field().text).is_equal("")
		assert_str(_rig.field().atr(_rig.field().placeholder_text)).is_equal(_rig.default_name())


func test_f01_a_stored_line_break_shows_as_a_space_in_the_field() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Two\r\nlines") or not await _rig.start():
			return
		assert_str(_rig.field().text).is_equal("Two lines")


# --- F2: confirming -----------------------------------------------------------------------------


func test_f02_enter_stores_the_cleaned_name_with_one_command_and_updates_the_panel() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("  Nemo  ")
		await _rig.enter()
		assert_bool(_rig.is_field_open()).is_false()
		assert_str(_rig.stored()).is_equal("Nemo")
		assert_int(_rig.history.get_undo_count()).is_equal(1)
		_focus_is(_rig.rename_button(), "after Enter")
		_rig.assert_shows("Nemo")


func test_m1_shift_enter_confirms_like_enter_also_on_the_keypad() -> void:
	for subject: String in Ren.SUBJECTS:
		for keycode: Key in [KEY_ENTER, KEY_KP_ENTER]:
			if not await _open(subject, "Old") or not await _rig.start():
				return
			await _rig.type("Nemo")
			await _rig.key(keycode, false, true)
			var message: String = "%s, Shift+%s" % [subject, OS.get_keycode_string(keycode)]
			assert_bool(_rig.is_field_open()).override_failure_message(message).is_false()
			assert_str(_rig.stored()).override_failure_message(message).is_equal("Nemo")
			var steps: int = _rig.history.get_undo_count()
			assert_int(steps).override_failure_message(message).is_equal(1)
			_focus_is(_rig.rename_button(), message)


func test_f02_done_confirms_like_enter() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject) or not await _rig.start():
			return
		await _rig.type("Dory")
		await _rig.press(_rig.done())
		assert_bool(_rig.is_field_open()).is_false()
		assert_str(_rig.stored()).is_equal("Dory")
		assert_int(_rig.history.get_undo_count()).is_equal(1)
		_focus_is(_rig.rename_button(), "after Done")


func test_r2a_a_pasted_two_line_text_is_stored_as_the_40_character_name() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject) or not await _rig.start():
			return
		if not Names.set_clipboard(_rig.field(), Names.R2A_PASTE):
			return
		Names.paste(_rig.controls.get_viewport())
		await _rig.frames()
		await _rig.enter()
		assert_str(_rig.stored()).is_equal(Names.R2A_NAME)


func test_r2_typing_in_the_panel_stops_at_40() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject) or not await _rig.start():
			return
		await _rig.type("a".repeat(41))
		await _rig.enter()
		assert_str(_rig.stored()).is_equal("a".repeat(40))


func test_r4_r5_any_script_and_a_duplicate_name_are_stored_as_typed() -> void:
	for subject: String in Ren.SUBJECTS:
		var text: String = "Other" if subject == Ren.FISH_SUBJECT else "My aquarium"
		for sample: String in [text, "Őrült " + Names.chr_of(0x9B5A) + Names.chr_of(0x1F420)]:
			if not await _open(subject) or not await _rig.start():
				return
			await _rig.type(sample)
			await _rig.enter()
			assert_str(_rig.stored()).is_equal(sample)


# --- F3, F3a, F3b: cancelling -------------------------------------------------------------------


func test_f03_cancel_and_escape_change_nothing_and_focus_rename() -> void:
	for subject: String in Ren.SUBJECTS:
		for way: String in ["Cancel", "Esc"]:
			if not await _open(subject, "Old") or not await _rig.start():
				return
			await _rig.type("New")
			if way == "Cancel":
				await _rig.press(_rig.cancel())
			else:
				await _rig.esc()
			_field_closed_unchanged("Old", way)
			_focus_is(_rig.rename_button(), way)
			_rig.assert_shows("Old")


func test_f03_closing_the_panel_cancels_and_the_focus_goes_to_its_button() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("New")
		await _rig.press(_rig.close_button())
		assert_bool(_rig.is_panel_open()).is_false()
		var opener: String = "FishButton" if subject == Ren.FISH_SUBJECT else "TankDetailsButton"
		_focus_is(Ui.part(_rig.controls, opener) as Control, "panel closed")
		await _rig.show_subject()
		_field_closed_unchanged("Old", "reopened after Close")


func test_f03_opening_another_panel_cancels() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("New")
		await Ui.open_chooser(self, _rig.controls)
		await _rig.show_subject()
		_field_closed_unchanged("Old", "after another panel")


func test_f03_picking_another_fish_or_a_species_cancels_and_keeps_the_focus() -> void:
	for target: String in ["NameButton", "species"]:
		if not await _open(Ren.FISH_SUBJECT, "Old") or not await _rig.start():
			return
		await _rig.type("New")
		var button: Button = null
		if target == "species":
			button = _rig.panel().find_child("Species_neon_tetra", true, false) as Button
		else:
			button = (
				_rig.panel().find_child("Row_" + Ren.OTHER, true, false).get_node("NameButton")
				as Button
			)
		button.grab_focus()
		await _rig.press(button)
		_field_closed_unchanged("Old", target)
		_focus_is(button, "F3b: picking a " + target)
		assert_str(_rig.model.get_fish(Ren.OTHER).nickname).is_equal("Other")


func test_f01_the_species_card_has_no_rename_button() -> void:
	if not await _open(Ren.FISH_SUBJECT):
		return
	await _rig.press(_rig.panel().find_child("Species_neon_tetra", true, false) as Button)
	assert_bool(_rig.rename_button().is_visible_in_tree()).is_false()
	assert_bool(_rig.is_field_open()).is_false()


func test_f03_a_click_in_the_room_and_lost_focus_neither_confirm_nor_cancel() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("New")
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.position = _rig.controls.get_viewport().get_visible_rect().size - Vector2.ONE
		event.global_position = event.position
		_rig.controls.get_viewport().push_input(event)
		_rig.field().release_focus()
		await _rig.frames()
		assert_bool(_rig.is_field_open()).is_true()
		assert_str(_rig.field().text).is_equal("New")
		assert_str(_rig.stored()).is_equal("Old")
		assert_int(_rig.history.get_undo_count()).is_equal(0)


func test_f03a_the_first_escape_cancels_only_the_field_wherever_the_focus_is() -> void:
	for subject: String in Ren.SUBJECTS:
		for where: String in ["field", "done", "cancel", "nowhere"]:
			if not await _open(subject, "Old") or not await _rig.start():
				return
			await _rig.type("New")
			if where == "done":
				_rig.done().grab_focus()
			elif where == "cancel":
				_rig.cancel().grab_focus()
			elif where == "nowhere":
				_rig.focus().release_focus()
			await _rig.esc()
			_field_closed_unchanged("Old", "Esc with focus on " + where)
			assert_bool(_rig.is_panel_open()).is_true()
			_focus_is(_rig.rename_button(), "Esc from " + where)
			await _rig.esc()
			assert_bool(_rig.is_panel_open()).is_false()


# --- F3c, U5: changes around an open field ------------------------------------------------------


func test_f03c_adding_and_removing_other_fish_keeps_the_field_and_its_text() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("Typed")
		var added: FishInstance = FishInstance.new()
		added.uid = "f0000009"
		added.species_id = &"neon_tetra"
		_rig.history.execute(AddFishCommand.new(_rig.model, added))
		await _rig.frames()
		_rig.history.execute(RemoveFishCommand.new(_rig.model, Ren.OTHER))
		await _rig.frames()
		assert_bool(_rig.is_field_open()).is_true()
		assert_str(_rig.field().text).is_equal("Typed")


func test_f03c_u05_a_language_change_keeps_the_text_and_translates_the_rest() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject) or not await _rig.start():
			return
		await _rig.type("Typed")
		await Ui.set_language(self, "hu")
		assert_bool(_rig.is_field_open()).is_true()
		assert_str(_rig.field().text).is_equal("Typed")
		assert_str(_rig.field().atr(_rig.field().placeholder_text)).is_equal(_rig.default_name())
		assert_str(Ui.shown(_rig.done())).is_equal("Kész")
		assert_str(Ui.shown(_rig.cancel())).is_equal("Mégse")
		await _rig.press(_rig.cancel())
		assert_str(Ui.shown(_rig.rename_button())).is_equal("Átnevezés")
		_rig.assert_shows(_rig.default_name())
		await Ui.set_language(self, "en")
		_rig.assert_shows(_rig.default_name())


func test_u05_a_typed_name_does_not_follow_the_language() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "My aquarium"):
			return
		await Ui.set_language(self, "hu")
		assert_str(_rig.stored()).is_equal("My aquarium")
		_rig.assert_shows("My aquarium")
		await Ui.set_language(self, "en")


# --- F3d: the keyboard --------------------------------------------------------------------------


## The controls the focus visits from `start` with Tab (or Shift+Tab) until it is back.
func _cycle(start: Control, shift: bool) -> Array[Control]:
	var visited: Array[Control] = []
	start.grab_focus()
	for step: int in 60:
		await _rig.key(KEY_TAB, false, shift)
		var focused: Control = _rig.focus()
		visited.append(focused)
		if focused == start:
			break
	return visited


func test_f03d_tab_and_shift_tab_reach_rename_and_stay_in_the_panel() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject):
			return
		for shift: bool in [false, true]:
			var visited: Array[Control] = await _cycle(_rig.close_button(), shift)
			assert_bool(visited.has(_rig.rename_button())).is_true()
			assert_object(visited.back()).is_same(_rig.close_button())
			for control: Control in visited:
				assert_bool(control != null and _rig.panel().is_ancestor_of(control)).is_true()


func test_f03d_the_open_field_done_and_cancel_are_in_the_tab_order() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject) or not await _rig.start():
			return
		for shift: bool in [false, true]:
			var visited: Array[Control] = await _cycle(_rig.field(), shift)
			assert_bool(visited.has(_rig.done())).is_true()
			assert_bool(visited.has(_rig.cancel())).is_true()
			assert_bool(visited.has(_rig.close_button())).is_true()
			assert_object(visited.back()).is_same(_rig.field())
			for control: Control in visited:
				assert_bool(control != null and _rig.panel().is_ancestor_of(control)).is_true()
		assert_bool(_rig.is_field_open()).is_true()


# --- F4, F5 -------------------------------------------------------------------------------------


func test_f04_confirming_the_unchanged_field_runs_no_command() -> void:
	for subject: String in Ren.SUBJECTS:
		for stored: String in ["", "Old", "  Edge spaces  ", "Two\r\nlines", "y".repeat(100)]:
			if not await _open(subject, stored) or not await _rig.start():
				return
			await _rig.enter()
			_field_closed_unchanged(stored, "Enter on '%s'" % stored.left(20))
			_focus_is(_rig.rename_button(), "unchanged confirm")


func test_f04_a_cleaned_name_equal_to_the_stored_one_runs_no_command() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.confirm_text("  Old  ")
		_field_closed_unchanged("Old", "Old with spaces")


func test_f05_an_empty_field_clears_the_name_with_one_command() -> void:
	for subject: String in Ren.SUBJECTS:
		for text: String in ["", "   ", Names.chr_of(0x200B)]:
			if not await _open(subject, "Old") or not await _rig.start():
				return
			await _rig.confirm_text(text)
			assert_str(_rig.stored()).is_equal("")
			assert_int(_rig.history.get_undo_count()).is_equal(1)
			_rig.assert_shows(_rig.default_name())


# --- U1, U3, U4 ---------------------------------------------------------------------------------


func test_u01_undo_and_redo_update_every_place_in_the_panel() -> void:
	for subject: String in Ren.SUBJECTS:
		for previous: String in ["", "Old"]:
			if not await _open(subject, previous) or not await _rig.start():
				return
			await _rig.confirm_text("New")
			_rig.history.undo()
			await _rig.frames()
			assert_str(_rig.stored()).is_equal(previous)
			_rig.assert_shows(_rig.default_name() if previous.is_empty() else previous)
			_rig.history.redo()
			await _rig.frames()
			assert_str(_rig.stored()).is_equal("New")
			_rig.assert_shows("New")


func test_u03_undo_and_redo_close_the_open_field_and_focus_rename() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.confirm_text("New")
		for step: String in ["undo", "redo"]:
			if not await _rig.start():
				return
			await _rig.type("Half typed")
			var current: String = "Old" if step == "undo" else "New"
			_rig.history.call(step)
			await _rig.frames()
			assert_bool(_rig.is_field_open()).override_failure_message(step).is_false()
			assert_str(_rig.stored()).is_equal(current)
			assert_int(_rig.history.get_undo_count() + _rig.history.get_redo_count()).is_equal(1)
			_focus_is(_rig.rename_button(), step)
			_rig.assert_shows(current)


func test_u03_a_replaced_model_closes_the_field_even_with_the_same_name() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("New")
		var loaded: AquariumModel = Ren.make(self, subject, "Old").model
		_rig.model.reset_from(loaded)
		await _rig.frames()
		assert_bool(_rig.is_field_open()).override_failure_message(subject).is_false()
		assert_str(_rig.stored()).is_equal("Old")
		assert_int(_rig.history.get_undo_count()).is_equal(0)


func test_u03_removing_the_edited_fish_closes_the_field_and_moves_the_focus() -> void:
	if not await _open(Ren.FISH_SUBJECT, "Old") or not await _rig.start():
		return
	await _rig.type("New")
	_rig.history.execute(RemoveFishCommand.new(_rig.model, Ren.FISH))
	await _rig.frames()
	assert_bool(_rig.is_field_open()).is_false()
	assert_int(_rig.history.get_undo_count()).is_equal(1)
	var start: Control = null
	for node: Node in _rig.panel().find_children("Species_*", "Button", true, false):
		if (node as Button).button_pressed:
			start = node as Control
	_focus_is(start, "the edited fish removed")
	_rig.history.undo()
	await _rig.frames()
	assert_str(_rig.stored()).is_equal("Old")


func test_u04_confirming_while_the_history_is_busy_keeps_the_field_open() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "Old") or not await _rig.start():
			return
		await _rig.type("New")
		var busy: BusyCommand = BusyCommand.new()
		var done: Button = _rig.done()
		busy.press = func() -> void: done.pressed.emit()
		_rig.history.execute(busy)
		await _rig.frames()
		assert_bool(_rig.is_field_open()).is_true()
		assert_str(_rig.field().text).is_equal("New")
		assert_str(_rig.stored()).is_equal("Old")
		assert_int(_rig.history.get_undo_count()).is_equal(1)


# --- U7 -----------------------------------------------------------------------------------------


func test_u07_a_loaded_name_is_shown_as_today_and_opening_it_cuts_nothing() -> void:
	for subject: String in Ren.SUBJECTS:
		for stored: String in ["y".repeat(100), "Two\r\nlines"]:
			var line: String = stored.replace("\r\n", " ")
			if not await _open(subject, stored):
				return
			_rig.assert_shows(line)
			var label: Label = _rig.label_showing(line)
			if label == null:
				return
			assert_str(label.atr(label.tooltip_text)).is_equal(line)
			assert_bool(label.clip_text or label.text_overrun_behavior != 0).is_true()
			assert_bool(label.autowrap_mode == TextServer.AUTOWRAP_OFF).is_true()
			if not await _rig.start():
				return
			assert_str(_rig.field().text).is_equal(line)
			assert_str(_rig.stored()).is_equal(stored)


func test_u07_an_over_long_name_opened_and_confirmed_unedited_stays_stored() -> void:
	for subject: String in Ren.SUBJECTS:
		for way: String in ["Enter", "Done"]:
			var long: String = "  " + "y".repeat(100) + "\r\nsecond line  "
			if not await _open(subject, long) or not await _rig.start():
				return
			if way == "Enter":
				await _rig.enter()
			else:
				await _rig.press(_rig.done())
			_field_closed_unchanged(long, "over-long, " + way)


func test_u07_an_edited_over_long_name_is_stored_cut_to_40() -> void:
	for subject: String in Ren.SUBJECTS:
		if not await _open(subject, "y".repeat(100)) or not await _rig.start():
			return
		_rig.field().deselect()
		_rig.field().caret_column = 100
		await _rig.key(KEY_BACKSPACE)
		assert_str(_rig.field().text).is_equal("y".repeat(99))
		await _rig.type("z")
		assert_str(_rig.field().text).is_equal("y".repeat(99))
		await _rig.enter()
		assert_str(_rig.stored()).is_equal("y".repeat(40))
		assert_int(_rig.history.get_undo_count()).is_equal(1)


# --- #242 G14: a Rename button of the owner's own ----------------------------------------------


func test_242_g14_a_given_button_opens_the_field_and_takes_the_focus_back() -> void:
	var editor: NameEditor = (
		(load("res://ui/naming/name_editor.tscn") as PackedScene).instantiate() as NameEditor
	)
	if not editor.has_method("use_rename_button"):
		Names.fail("NameEditor.use_rename_button() is missing")
		editor.free()
		return
	var box: VBoxContainer = VBoxContainer.new()
	var label: Label = Label.new()
	var button: Button = Button.new()
	box.add_child(label)
	box.add_child(editor)
	box.add_child(button)
	add_child(box)
	auto_free(box)
	editor.set_name_label(label)
	editor.call("use_rename_button", button)
	editor.show_name("subject", "Old", "Placeholder")
	await get_tree().process_frame
	var inner: Button = editor.find_child("RenameButton", true, false) as Button
	assert_bool(inner == null or not inner.is_visible_in_tree()).is_true()
	assert_array(editor.get_focus_controls()).contains([button])
	button.grab_focus()
	button.pressed.emit()
	await get_tree().process_frame
	assert_bool(editor.is_open()).is_true()
	assert_bool(label.visible).is_false()
	assert_str((editor.find_child("NameField", true, false) as LineEdit).text).is_equal("Old")
	(editor.find_child("CancelButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(editor.is_open()).is_false()
	assert_bool(label.visible).is_true()
	assert_bool(button.is_visible_in_tree()).is_true()
	assert_object(get_viewport().gui_get_focus_owner()).is_same(button)
