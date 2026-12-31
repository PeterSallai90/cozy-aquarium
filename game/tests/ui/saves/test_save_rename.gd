# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #242 in the real main scene: renaming a save from the list (G13 to G16), a rename that fails
## (G19, G20), a stored label that breaks the rules (G21) and language and closing (G23).
## The name rules themselves are tested with #69; here one wiring case.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Labels := preload("res://tests/helpers/save_label_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Names := preload("res://tests/helpers/name_api.gd")

const ONE := "one.json"
const TWO := "two.json"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_rename_lang")
	_dir = SaveFixtures.make_dir("save_rename")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func _open() -> bool:
	return await _m.open(self, _dir) and await _m.open_list()


## The list with "First" (labelled, newer) above "Lagoon" (unlabelled, older).
func _open_two() -> bool:
	Slots.write_slot(_dir, ONE, "Reef", Slots.NEWER)
	Labels.write(_dir, ONE, "First")
	Slots.write_slot(_dir, TWO, "Lagoon", Slots.OLDER)
	return await _open()


func _rename_button(row: SaveRow) -> Button:
	return row.find_child("RenameSaveButton", true, false) as Button


func _editor(row: SaveRow) -> NameEditor:
	for node: Node in row.find_children("*", "VBoxContainer", true, false):
		if node is NameEditor:
			return node as NameEditor
	return null


func _part(row: SaveRow, node_name: String) -> Control:
	var editor: NameEditor = _editor(row)
	return null if editor == null else editor.find_child(node_name, true, false) as Control


func _field(row: SaveRow) -> LineEdit:
	return _part(row, "NameField") as LineEdit


func _is_open(row: SaveRow) -> bool:
	var field: LineEdit = _field(row)
	return field != null and field.is_visible_in_tree()


## Presses Rename of the row named `name_text`; null (failed test) when no field opens.
func _start(name_text: String) -> SaveRow:
	var row: SaveRow = _m.list_row(name_text)
	if row == null:
		return null
	if not await _m.activate(_rename_button(row), "Rename of %s" % name_text):
		return null
	if _is_open(row):
		return row
	Names.fail("Rename of '%s' opened no NameField" % name_text)
	return null


func _press(row: SaveRow, node_name: String) -> void:
	await _m.press(_part(row, node_name) as Button, node_name)


func _type(text: String) -> void:
	Names.type(_m.menu.get_viewport(), text)
	await _m.frames()


func _tap(keycode: Key, modifiers: int = 0) -> void:
	_m.s.tap(keycode, modifiers)
	await _m.frames()


func _names(row: SaveRow) -> Array[String]:
	return [Menu.line_text(row, "NameLabel"), Menu.line_text(row, "AquariumLabel")]


func _open_fields() -> int:
	var result: int = 0
	for row: SaveRow in _m.list_rows():
		result += 1 if _is_open(row) else 0
	return result


# --- G13 ----------------------------------------------------------------------------------------


func test_g13_only_manual_saves_that_load_have_a_rename_button() -> void:
	Slots.write_slot(_dir, Rig.AUTOSAVE, "Auto", Slots.NEWER)
	Slots.write_slot(_dir, ONE, "Lagoon", Slots.OLDER)
	Slots.write_damaged(_dir, "bad.json")
	Slots.write_newer(_dir, "new.json")
	if not await _open():
		return
	assert_int(_m.list_rows().size()).is_equal(4)
	assert_int(Menu.buttons(_m.save_list(), "ui.rename.button").size()).is_equal(1)
	for row: SaveRow in _m.list_rows():
		var button: Button = _rename_button(row)
		var expected: bool = row.get_file_name() == ONE
		var visible: bool = button != null and button.is_visible_in_tree()
		assert_bool(visible).override_failure_message(row.get_file_name()).is_equal(expected)


func test_g13_an_unreadable_slot_has_no_rename_button() -> void:
	if not await _open():
		return
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.file_name = "held.json"
	info.kind = SaveResult.Kind.NOT_FOUND
	var slots: Array[SaveSlotInfo] = [info]
	_m.save_list().call("show_slots", slots)
	await _m.frames()
	assert_array(Menu.buttons(_m.save_list(), "ui.rename.button")).is_empty()


func test_g13_the_picker_has_no_rename_button() -> void:
	Slots.write_slot(_dir, ONE, "Lagoon")
	if not await _m.open(self, _dir) or not await _m.open_picker():
		return
	assert_array(Menu.buttons(_m.picker(), "ui.rename.button")).is_empty()


# --- G14 ----------------------------------------------------------------------------------------


func test_g14_rename_opens_a_focused_field_with_the_stored_label_selected() -> void:
	if not await _open_two():
		return
	var row: SaveRow = await _start("First")
	if row == null:
		return
	assert_object(_m.focus_owner()).is_same(_field(row))
	assert_str(_field(row).text).is_equal("First")
	assert_str(_field(row).get_selected_text()).is_equal("First")
	assert_str(Menu.line_text(row, "NameLabel")).is_equal("<hidden>")
	assert_str(Menu.shown(_part(row, "DoneButton"))).is_equal("Done")
	assert_str(Menu.shown(_part(row, "CancelButton"))).is_equal("Cancel")
	assert_int(_open_fields()).is_equal(1)


func test_g14_without_a_label_the_field_is_empty_with_the_aquarium_name() -> void:
	if not await _open_two():
		return
	var row: SaveRow = await _start("Lagoon")
	if row == null:
		return
	assert_str(_field(row).text).is_equal("")
	assert_str(_field(row).atr(_field(row).placeholder_text)).is_equal("Lagoon")


## Confirming an untouched field writes nothing.
func _assert_unchanged_writes_nothing(name_text: String, use_enter: bool) -> void:
	var was: Dictionary = Slots.snapshot(_dir)
	var row: SaveRow = await _start(name_text)
	if row == null:
		return
	if use_enter:
		await _tap(KEY_ENTER)
	else:
		await _press(row, "DoneButton")
	assert_bool(_is_open(row)).is_false()
	assert_dict(Slots.snapshot(_dir)).is_equal(was)
	assert_object(_m.focus_owner()).is_same(_rename_button(row))


func test_g14_an_unchanged_label_writes_nothing() -> void:
	if not await _open_two():
		return
	await _assert_unchanged_writes_nothing("First", true)
	await _assert_unchanged_writes_nothing("Lagoon", false)


func test_g14_g21_a_long_stored_label_opens_uncut_and_stays_when_unchanged() -> void:
	var stored: String = "two\nlines " + "and more ".repeat(10) + "end"
	Slots.write_slot(_dir, ONE, "Reef")
	Labels.write(_dir, ONE, stored)
	if not await _open():
		return
	var shown: String = stored.replace("\n", " ")
	var was: Dictionary = Slots.snapshot(_dir)
	var row: SaveRow = await _start(shown)
	if row == null:
		return
	assert_str(_field(row).text).is_equal(shown)
	await _press(row, "DoneButton")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g14_g21_a_blank_stored_label_opens_an_empty_field_and_stays() -> void:
	Slots.write_slot(_dir, ONE, "Reef")
	Labels.write(_dir, ONE, "  " + Names.chr_of(0x200B))
	if not await _open():
		return
	var was: Dictionary = Slots.snapshot(_dir)
	var row: SaveRow = await _start("Reef")
	if row == null:
		return
	assert_str(_field(row).text).is_equal("")
	await _press(row, "DoneButton")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func _assert_cancelled(way: String) -> void:
	var was: Dictionary = Slots.snapshot(_dir)
	var row: SaveRow = await _start("First")
	if row == null:
		return
	await _type("Never")
	if way == "Cancel":
		await _press(row, "CancelButton")
	else:
		if way == "done":
			_part(row, "DoneButton").grab_focus()
		elif way == "cancel":
			_part(row, "CancelButton").grab_focus()
		elif way == "nowhere":
			_m.focus_owner().release_focus()
		await _m.esc()
	var message: String = "cancelled by " + way
	assert_bool(_is_open(row)).override_failure_message(message).is_false()
	assert_bool(_m.list_open()).override_failure_message(message).is_true()
	assert_object(_m.focus_owner()).override_failure_message(message).is_same(_rename_button(row))
	assert_array(_names(row)).is_equal(["First", "Reef"])
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g14_cancel_and_the_first_esc_cancel_only_the_field() -> void:
	if not await _open_two():
		return
	for way: String in ["Cancel", "field", "done", "cancel", "nowhere"]:
		await _assert_cancelled(way)


func test_g14_the_next_esc_returns_to_the_menu() -> void:
	if not await _open_two() or await _start("First") == null:
		return
	await _m.esc()
	assert_bool(_m.list_open()).is_true()
	await _m.esc()
	assert_bool(_m.list_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_object(_m.focus_owner()).is_same(_m.menu_entry("menu.game.load"))


func test_g14_rename_on_another_row_discards_the_first_field() -> void:
	if not await _open_two():
		return
	var was: Dictionary = Slots.snapshot(_dir)
	var first: SaveRow = await _start("First")
	if first == null:
		return
	await _type("Never")
	var second: SaveRow = await _start("Lagoon")
	if second == null:
		return
	assert_bool(_is_open(first)).is_false()
	assert_int(_open_fields()).is_equal(1)
	assert_object(_m.focus_owner()).is_same(_field(second))
	assert_array(_names(first)).is_equal(["First", "Reef"])
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


## Load or Delete of `name_text` while the field of "First" is open.
func _assert_discarded_by(key: String, name_text: String, cancel_key: String) -> void:
	await _m.rename("Unsaved")
	var was: Dictionary = Slots.snapshot(_dir)
	var row: SaveRow = await _start("First")
	if row == null:
		return
	await _type("Never")
	var other: SaveRow = row if name_text == "First" else _m.list_row(name_text)
	await _m.press(Menu.buttons(other, key)[0], key)
	assert_bool(_m.dialog_open()).is_true()
	assert_bool(_is_open(row)).is_false()
	await _m.answer(cancel_key)
	assert_array(_names(row)).is_equal(["First", "Reef"])
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g14_load_discards_an_open_field() -> void:
	if not await _open_two():
		return
	await _assert_discarded_by("save.list.load", "Lagoon", "save.load.cancel")
	await _assert_discarded_by("save.list.load", "First", "save.load.cancel")


func test_g14_delete_discards_an_open_field() -> void:
	if not await _open_two():
		return
	await _assert_discarded_by("save.list.delete", "Lagoon", "save.delete.cancel")
	await _assert_discarded_by("save.list.delete", "First", "save.delete.cancel")


func test_g14_g23_close_discards_an_open_field() -> void:
	if not await _open_two() or await _start("First") == null:
		return
	var was: Dictionary = Slots.snapshot(_dir)
	await _type("Never")
	await _m.press(Menu.buttons(_m.save_list(), "save.list.close")[0], "Close")
	assert_bool(_m.list_open()).is_false()
	assert_dict(Slots.snapshot(_dir)).is_equal(was)
	await _m.open_list()
	assert_int(_open_fields()).is_equal(0)
	assert_object(_m.list_row("First")).is_not_null()


func test_g14_g23_closing_the_menu_discards_an_open_field() -> void:
	if not await _open_two() or await _start("First") == null:
		return
	var was: Dictionary = Slots.snapshot(_dir)
	await _type("Never")
	_m.menu.call("close")
	await _m.frames()
	assert_dict(Slots.snapshot(_dir)).is_equal(was)
	await _m.open_list()
	assert_int(_open_fields()).is_equal(0)


func test_g14_a_rebuild_of_the_list_discards_an_open_field() -> void:
	if not await _open_two() or await _start("First") == null:
		return
	var was: Dictionary = Slots.snapshot(_dir)
	await _type("Never")
	var used: AquariumSession = _m.session() as AquariumSession
	_m.save_list().call("show_slots", used.list_slots())
	await _m.frames()
	assert_int(_open_fields()).is_equal(0)
	assert_object(_m.list_row("First")).is_not_null()
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g14_the_field_and_its_buttons_of_the_last_row_are_in_view() -> void:
	for index: int in 12:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %02d" % index)
	if not await _open():
		return
	var row: SaveRow = await _start("Tank 11")
	if row == null:
		return
	await _m.frames()
	var scroll: ScrollContainer = (
		_m.save_list().find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	)
	var view: Rect2 = scroll.get_global_rect().grow(1.0)
	for node_name: String in ["NameField", "DoneButton", "CancelButton"]:
		var control: Control = _part(row, node_name)
		var message: String = node_name + " is out of view"
		(
			assert_bool(view.encloses(control.get_global_rect()))
			. override_failure_message(message)
			. is_true()
		)


# --- G14: the keys (#69 F3d) --------------------------------------------------------------------


## The buttons and the field of the list that can be seen.
func _list_controls() -> Array[Control]:
	var result: Array[Control] = []
	for node: Node in _m.save_list().find_children("*", "Control", true, false):
		var control: Control = node as Control
		if (control is Button or control is LineEdit) and control.is_visible_in_tree():
			result.append(control)
	return result


func _inside_list() -> bool:
	var owner_control: Control = _m.focus_owner()
	var inside: bool = owner_control != null and _m.save_list().is_ancestor_of(owner_control)
	var message: String = "the focus left the list, to %s" % owner_control
	assert_bool(inside).override_failure_message(message).is_true()
	return inside


func _assert_all_reached(seen: Array[Control], wanted: Array[Control], how: String) -> void:
	for control: Control in wanted:
		var message: String = "%s does not reach %s" % [how, control.name]
		assert_bool(seen.has(control)).override_failure_message(message).is_true()


func test_g14_tab_and_shift_tab_reach_every_control_and_stay_in_the_list() -> void:
	if not await _open_two() or await _start("First") == null:
		return
	var wanted: Array[Control] = _list_controls()
	for modifiers: int in [0, KEY_MASK_SHIFT]:
		var seen: Array[Control] = []
		for index: int in wanted.size() + 2:
			await _tap(KEY_TAB, modifiers)
			if not _inside_list():
				return
			seen.append(_m.focus_owner())
		_assert_all_reached(seen, wanted, "Tab" if modifiers == 0 else "Shift+Tab")


func test_g14_the_arrow_keys_reach_every_control_and_stay_in_the_list() -> void:
	if not await _open_two() or await _start("First") == null:
		return
	var wanted: Array[Control] = _list_controls()
	var reached: Array[Control] = [_m.focus_owner()]
	var at: int = 0
	while at < reached.size():
		for keycode: Key in [KEY_DOWN, KEY_UP, KEY_LEFT, KEY_RIGHT]:
			reached[at].grab_focus()
			await _tap(keycode)
			if not _inside_list():
				return
			if not reached.has(_m.focus_owner()):
				reached.append(_m.focus_owner())
		at += 1
	_assert_all_reached(reached, wanted, "the arrow keys")


# --- G15, G16 -----------------------------------------------------------------------------------


func _assert_renamed(use_enter: bool) -> void:
	if not await _open_two():
		return
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(TWO))
	var date: String = Localization.local_format().format_datetime(Slots.OLDER)
	var row: SaveRow = await _start("Lagoon")
	if row == null:
		return
	await _type("  Big rocks  ")
	if use_enter:
		await _tap(KEY_ENTER)
	else:
		await _press(row, "DoneButton")
	assert_bool(_is_open(row)).is_false()
	assert_str(Labels.stored(_dir, TWO)).is_equal("Big rocks")
	assert_array(_names(row)).is_equal(["Big rocks", "Lagoon"])
	assert_bool(_m.has_text(row, date)).is_true()
	assert_object(_m.focus_owner()).is_same(_rename_button(row))
	assert_array(_m.list_rows()).is_equal([_m.list_row("First"), row])
	assert_bool(SaveFixtures.read_bytes(_dir.path_join(TWO)) == bytes).is_true()


func test_g15_enter_stores_the_label_and_the_row_shows_it_at_once() -> void:
	await _assert_renamed(true)


func test_g15_done_stores_the_label_and_the_row_shows_it_at_once() -> void:
	await _assert_renamed(false)


func test_g15_confirming_an_empty_field_removes_the_label() -> void:
	if not await _open_two():
		return
	var row: SaveRow = await _start("First")
	if row == null:
		return
	_field(row).text = ""
	await _press(row, "DoneButton")
	assert_str(Labels.stored(_dir, ONE)).is_equal(Labels.NO_FILE)
	assert_array(_names(row)).is_equal(["Reef", "Reef"])


func test_g15_a_second_rename_starts_from_the_new_label() -> void:
	if not await _open_two():
		return
	var row: SaveRow = await _start("First")
	if row == null:
		return
	await _type("Second")
	await _tap(KEY_ENTER)
	row = await _start("Second")
	if row != null:
		assert_str(_field(row).text).is_equal("Second")


func test_g16_renaming_the_current_save_keeps_the_aquarium_and_undo_leaves_the_label() -> void:
	if not await _open_two():
		return
	var loaded: SaveRow = _m.list_row("First")
	if loaded == null:
		return
	await _m.press(Menu.buttons(loaded, "save.list.load")[0], "Load")
	await _m.open_list()
	var files: Array[String] = _m.files()
	var undo_count: int = _m.s.history.get_undo_count()
	var row: SaveRow = await _start("First")
	if row == null:
		return
	await _type("Renamed")
	await _tap(KEY_ENTER)
	assert_str(Labels.stored(_dir, ONE)).is_equal("Renamed")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Reef")
	assert_str(_m.own_slot()).is_equal(ONE)
	assert_bool(_m.unsaved()).is_false()
	assert_int(_m.s.history.get_undo_count()).is_equal(undo_count)
	assert_array(_m.files()).is_equal(files)


# --- G19, G20 -----------------------------------------------------------------------------------


func test_g19_a_rename_that_cannot_be_written_shows_the_old_name_and_the_error() -> void:
	if not await _open_two():
		return
	var row: SaveRow = await _start("First")
	if row == null:
		return
	_m.block_write("one.label")
	await _type("Never")
	await _tap(KEY_ENTER)
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_is_open(row)).is_false()
	assert_array(_names(row)).is_equal(["First", "Reef"])
	assert_object(_m.focus_owner()).is_same(_rename_button(row))
	assert_str(Labels.stored(_dir, ONE)).is_equal("First")
	await _m.press(Menu.buttons(row, "save.list.load")[0], "Load")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Reef")


func _assert_refused(state: String, error_key: String) -> void:
	if not await _open_two():
		return
	var row: SaveRow = await _start("First")
	if row == null:
		return
	await _type("Never")
	match state:
		"damaged":
			Slots.write_damaged(_dir, ONE)
		"newer":
			Slots.write_newer(_dir, ONE)
		"gone":
			DirAccess.remove_absolute(_dir.path_join(ONE))
		"unreadable":
			Rig.lock(_dir, ONE)
	var label_bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join("one.label"))
	await _tap(KEY_ENTER)
	assert_bool(_m.notice_shows(error_key)).is_true()
	assert_bool(SaveFixtures.read_bytes(_dir.path_join("one.label")) == label_bytes).is_true()
	assert_int(_open_fields()).is_equal(0)
	# Rebuilt: the row shows what the file is now, and a gone one has no row.
	var listed: bool = state == "damaged" or state == "newer"
	assert_int(_m.list_rows().size()).is_equal(2 if listed else 1)
	assert_int(Menu.buttons(_m.save_list(), "ui.rename.button").size()).is_equal(1)
	if listed:
		assert_bool(_m.has_text(_m.save_list(), Menu.translated(error_key))).is_true()


func test_g20_a_save_that_became_damaged_is_not_renamed() -> void:
	await _assert_refused("damaged", "save.error.damaged")


func test_g20_a_save_that_became_newer_is_not_renamed() -> void:
	await _assert_refused("newer", "save.error.newer_version")


func test_g20_a_save_that_is_gone_is_not_renamed() -> void:
	await _assert_refused("gone", "save.error.not_found")


func test_g20_a_save_that_became_unreadable_is_not_renamed() -> void:
	await _assert_refused("unreadable", "save.error.not_found")


# --- G23 ----------------------------------------------------------------------------------------


func test_g23_a_language_change_keeps_the_typed_text_and_translates_the_rest() -> void:
	Slots.write_slot(_dir, ONE, "")
	if not await _open():
		return
	var row: SaveRow = await _start("My aquarium")
	if row == null:
		return
	await _type("Typed")
	await Ui.set_language(self, "hu")
	assert_bool(_is_open(row)).is_true()
	assert_str(_field(row).text).is_equal("Typed")
	assert_str(_field(row).atr(_field(row).placeholder_text)).is_equal("Akváriumom")
	assert_str(Menu.shown(_part(row, "DoneButton"))).is_equal("Kész")
	assert_str(Menu.shown(_part(row, "CancelButton"))).is_equal("Mégse")
	assert_str(Menu.line_text(row, "AquariumLabel")).is_equal("Akváriumom")
	assert_array(_m.files()).is_equal([ONE])
	await Ui.set_language(self, "en")
	assert_str(_field(row).text).is_equal("Typed")
	assert_str(_field(row).atr(_field(row).placeholder_text)).is_equal("My aquarium")
