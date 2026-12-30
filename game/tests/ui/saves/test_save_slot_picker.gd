# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #241 in the real main scene: when Save opens the slot picker (F2, F3), what the picker shows
## (F4), New save (F5), the current save (F6), rows that cannot be chosen (F10), a failed new
## save (F12), and closing and the keyboard (F13).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const OWN := "own.json"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_picker_lang")
	_dir = SaveFixtures.make_dir("save_picker")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func _open() -> bool:
	return await _m.open(self, _dir)


## Main with the slot "Mine" loaded, so it is the own slot, beside "Other"; then "Changed".
func _open_with_own() -> bool:
	Slots.write_slot(_dir, OWN, "Mine", Slots.STAMP)
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	if not await _open():
		return false
	await _m.open_list()
	await _m.press_load("Mine")
	await _m.rename("Changed")
	return _m.own_slot() == OWN


func _bytes(file_name: String) -> PackedByteArray:
	return SaveFixtures.read_bytes(_dir.path_join(file_name))


func _translated(key: String) -> String:
	return Menu.translated(key)


func _row_text(entry: Dictionary) -> String:
	return "\n".join(PackedStringArray(Menu.texts(entry["row"])))


func _date(stamp: String) -> String:
	return Localization.local_format().format_datetime(stamp)


func _assert_focus_on_entry(key: String) -> void:
	var entry: Button = _m.menu_entry(key)
	assert_object(entry).is_not_null()
	assert_object(_m.focus_owner()).is_same(entry)


func _assert_no_picker_and_no_question() -> void:
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.dialog_open()).is_false()


# --- F2: Save with an own slot ------------------------------------------------------------------


func test_f02_save_writes_the_own_slot_with_no_picker_and_no_question() -> void:
	if not await _open_with_own():
		return
	var files: Array[String] = _m.files()
	await _m.open_menu()
	await _m.choose("menu.game.save")
	_assert_no_picker_and_no_question()
	assert_str(_m.stored_name(OWN)).is_equal("Changed")
	assert_array(_m.files()).is_equal(files)
	assert_bool(_m.notice_shows("save.status.saved")).is_true()


func test_f02_with_a_newer_own_file_save_takes_a_new_slot_without_a_picker() -> void:
	if not await _open_with_own():
		return
	Slots.write_newer(_dir, OWN)
	var bytes: PackedByteArray = _bytes(OWN)
	var files: Array[String] = _m.files()
	await _m.open_menu()
	await _m.choose("menu.game.save")
	_assert_no_picker_and_no_question()
	assert_int(_m.new_files(files).size()).is_equal(1)
	assert_bool(_bytes(OWN) == bytes).is_true()
	assert_str(_m.stored_name(_m.own_slot())).is_equal("Changed")


func _assert_written_again_in_place(remove: bool) -> void:
	if not await _open_with_own():
		return
	if remove:
		DirAccess.remove_absolute(_dir.path_join(OWN))
	else:
		Slots.write_damaged(_dir, OWN)
	await _m.open_menu()
	await _m.choose("menu.game.save")
	_assert_no_picker_and_no_question()
	assert_str(_m.stored_name(OWN)).is_equal("Changed")
	assert_str(_m.own_slot()).is_equal(OWN)


func test_f02_a_removed_own_file_is_written_again_without_a_picker() -> void:
	await _assert_written_again_in_place(true)


func test_f02_a_damaged_own_file_is_written_again_without_a_picker() -> void:
	await _assert_written_again_in_place(false)


# --- F3: when the picker opens ------------------------------------------------------------------


## Save opens the picker and writes nothing.
func _assert_save_opens_the_picker() -> void:
	var files: Dictionary = Slots.snapshot(_dir)
	if not _m.menu_open():
		await _m.open_menu()
	await _m.choose("menu.game.save")
	assert_bool(_m.picker_open()).override_failure_message("no slot picker").is_true()
	assert_bool(_m.shows("save.status.saved")).is_false()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_f03_save_on_a_never_saved_aquarium_opens_the_picker_and_writes_nothing() -> void:
	Slots.write_slot(_dir, "other.json", "Other")
	if not await _open():
		return
	await _m.rename("Mine")
	await _assert_save_opens_the_picker()


func test_f03_save_after_the_own_slot_was_deleted_opens_the_picker() -> void:
	if not await _open_with_own():
		return
	await _m.open_list()
	await _m.press_delete("Mine")
	await _m.answer("save.delete.confirm")
	await _m.esc()
	await _assert_save_opens_the_picker()


func _open_the_autosave() -> bool:
	if not await _open():
		return false
	await _m.open_list()
	await _m.press_load(_translated("save.list.autosave"))
	return _m.s.model.get_aquarium_name() == "Recovered"


func test_f03_save_after_opening_the_autosave_without_a_link_opens_the_picker() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	if not await _open_the_autosave():
		return
	await _assert_save_opens_the_picker()


func test_f03_save_after_an_autosave_linked_to_a_missing_slot_opens_the_picker() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Rig.write_link(_dir, "gone.json")
	if not await _open_the_autosave():
		return
	await _assert_save_opens_the_picker()


func test_f03_save_after_an_autosave_with_a_usable_link_writes_the_linked_slot() -> void:
	Slots.write_slot(_dir, "linked.json", "Linked")
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Rig.write_link(_dir, "linked.json")
	if not await _open_the_autosave():
		return
	await _m.open_menu()
	await _m.choose("menu.game.save")
	_assert_no_picker_and_no_question()
	assert_str(_m.stored_name("linked.json")).is_equal("Recovered")


func test_f03_save_as_opens_the_picker_with_an_own_slot_and_writes_nothing() -> void:
	if not await _open_with_own():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _m.open_picker():
		return
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


# --- F4: what the picker shows ------------------------------------------------------------------


func test_f04_new_save_comes_first_with_the_focus_then_the_slots_newest_first() -> void:
	Slots.write_slot(_dir, "a.json", "Older tank", Slots.OLDER)
	Slots.write_slot(_dir, "b.json", "Newer tank", Slots.NEWER)
	Slots.write_undated(_dir, "c.json")
	Slots.write_slot(_dir, AUTOSAVE, "Autosaved tank", Slots.NEWER)
	if not await _open():
		return
	if not await _m.open_picker("menu.game.save"):
		return
	assert_bool(_m.shows("save.slot.title")).is_true()
	var new_save: Button = _m.picker_button("save.slot.new")
	assert_object(new_save).is_not_null()
	assert_object(_m.focus_owner()).is_same(new_save)
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_int(rows.size()).is_equal(3)
	if rows.size() != 3 or new_save == null:
		return
	assert_str(_row_text(rows[0])).contains("Newer tank").contains(_date(Slots.NEWER))
	assert_str(_row_text(rows[1])).contains("Older tank").contains(_date(Slots.OLDER))
	assert_str(_row_text(rows[2])).contains(_translated("datetime.unknown"))
	var first_row: Control = rows[0]["row"]
	assert_float(new_save.get_global_rect().end.y).is_less_equal(first_row.global_position.y)
	assert_bool(_m.has_text(_m.picker(), "Autosaved tank")).is_false()
	assert_bool(_m.has_text(_m.picker(), _translated("save.list.autosave"))).is_false()


func test_f04_a_row_offers_only_save_here() -> void:
	Slots.write_slot(_dir, "a.json", "One", Slots.OLDER)
	Slots.write_damaged(_dir, "b.json")
	if not await _open():
		return
	if not await _m.open_picker():
		return
	for entry: Dictionary in _m.picker_rows():
		var found: Array[Control] = []
		for control: Control in Menu.text_controls(entry["row"]):
			if control is Button:
				found.append(control)
		assert_array(found).contains_exactly([entry["choose"]])


func test_f04_only_the_own_slot_is_marked_as_the_current_save() -> void:
	if not await _open_with_own():
		return
	if not await _m.open_picker():
		return
	var mark: String = _translated("save.slot.current")
	assert_str(_row_text(_m.picker_row("Mine"))).contains(mark)
	assert_str(_row_text(_m.picker_row("Other"))).not_contains(mark)


func test_f04_without_an_own_slot_nothing_is_marked() -> void:
	Slots.write_slot(_dir, "a.json", "One")
	if not await _open():
		return
	if not await _m.open_picker():
		return
	assert_bool(_m.has_text(_m.picker(), _translated("save.slot.current"))).is_false()


func test_f04_the_picker_has_no_file_names() -> void:
	Slots.write_slot(_dir, "slot_0badf00d.json", "Named")
	Slots.write_damaged(_dir, "slot_deadbeef.json")
	if not await _open():
		return
	if not await _m.open_picker():
		return
	for node: Node in _m.picker().find_children("*", "Control", true, false):
		var control: Control = node as Control
		var all: String = control.tooltip_text
		if control is Label or control is Button:
			all += Menu.shown(control)
		for hidden: String in ["0badf00d", "deadbeef", ".json"]:
			assert_str(all).not_contains(hidden)


func test_f04_the_list_scrolls_and_the_keys_bring_the_last_row_into_view() -> void:
	for index: int in 30:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %d" % index)
	if not await _open():
		return
	if not await _m.open_picker():
		return
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_int(rows.size()).is_equal(30)
	var scrolls: Array[Node] = _m.picker().find_children("*", "ScrollContainer", true, false)
	assert_int(scrolls.size()).is_equal(1)
	if scrolls.size() != 1 or rows.size() != 30:
		return
	var scroll: ScrollContainer = scrolls[0] as ScrollContainer
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	assert_bool(bar.max_value > bar.page).is_true()
	var window: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	assert_bool(window.encloses(scroll.get_global_rect())).is_true()
	assert_bool(window.encloses(_m.picker_button("save.slot.cancel").get_global_rect())).is_true()
	for index: int in 30:
		_m.s.tap(KEY_DOWN)
		await _m.frames()
	var last: Button = rows[29]["choose"]
	assert_object(_m.focus_owner()).is_same(last)
	assert_bool(scroll.get_global_rect().grow(1.0).encloses(last.get_global_rect())).is_true()


func test_f04_the_texts_follow_a_language_change() -> void:
	if not await _open_with_own():
		return
	Slots.write_newer(_dir, "newer.json")
	if not await _m.open_picker():
		return
	await Ui.set_language(self, "hu")
	for text: String in ["Hova mentsem?", "Új mentés", "Jelenlegi mentés", "Mentés ide", "Mégse"]:
		assert_bool(_m.has_text(_m.picker(), text)).override_failure_message(text).is_true()
	assert_bool(_m.has_text(_m.picker(), _date(Slots.OLDER))).is_true()
	assert_bool(_m.has_text(_m.picker(), "újabb játékverzióból")).is_true()
	await Ui.set_language(self, "en")
	for text: String in ["Where to save?", "New save", "Current save", "Save here", "Cancel"]:
		assert_bool(_m.has_text(_m.picker(), text)).override_failure_message(text).is_true()
	assert_bool(_m.has_text(_m.picker(), _date(Slots.OLDER))).is_true()


# --- F5: New save -------------------------------------------------------------------------------


func _assert_new_save_from(key: String) -> void:
	if key == "menu.game.save_as":
		if not await _open_with_own():
			return
	else:
		Slots.write_slot(_dir, "other.json", "Other")
		if not await _open():
			return
		await _m.rename("Changed")
	var files: Dictionary = Slots.snapshot(_dir)
	var names: Array[String] = _m.files()
	var undo_count: int = _m.s.history.get_undo_count()
	if not await _m.open_picker(key) or not await _m.choose_new():
		return
	var made: Array[String] = _m.new_files(names)
	assert_int(made.size()).is_equal(1)
	if made.size() != 1:
		return
	assert_str(_m.stored_name(made[0])).is_equal("Changed")
	for file_name: String in files:
		assert_bool(_bytes(file_name) == files[file_name]).is_true()
	assert_str(_m.own_slot()).is_equal(made[0])
	assert_bool(_m.unsaved()).is_false()
	assert_int(_m.s.history.get_undo_count()).is_equal(undo_count)
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_bool(_m.notice_shows("save.status.saved")).is_true()
	_assert_focus_on_entry(key)
	await _m.choose("menu.game.save")
	_assert_no_picker_and_no_question()
	assert_int(_m.files().size()).is_equal(names.size() + 1)


func test_f05_new_save_from_save_writes_a_new_own_slot_and_closes_the_picker() -> void:
	await _assert_new_save_from("menu.game.save")


func test_f05_new_save_from_save_as_writes_a_new_own_slot_and_closes_the_picker() -> void:
	await _assert_new_save_from("menu.game.save_as")


func test_f05_new_save_deletes_the_autosave_that_holds_the_open_aquarium() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	await _m.autosave_now()
	assert_array(_m.files()).contains([AUTOSAVE])
	if not await _m.open_picker("menu.game.save") or not await _m.choose_new():
		return
	assert_array(_m.files()).not_contains([AUTOSAVE])
	assert_int(_m.files().size()).is_equal(1)


func test_f05_new_save_keeps_a_leftover_from_an_earlier_run() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	if not await _open():
		return
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	await _m.rename("Mine")
	if not await _m.open_picker("menu.game.save") or not await _m.choose_new():
		return
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()


# --- F6: the current save -----------------------------------------------------------------------


func _assert_current_save_written(state: String) -> void:
	if not await _open_with_own():
		return
	if state == "damaged":
		Slots.write_damaged(_dir, OWN)
	var names: Array[String] = _m.files()
	if not await _m.open_picker():
		return
	var mark: String = _translated("save.slot.current")
	if state == "removed":
		DirAccess.remove_absolute(_dir.path_join(OWN))
	if not await _m.choose_slot(mark):
		return
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_false()
	assert_str(_m.stored_name(OWN)).is_equal("Changed")
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_array(_m.files()).is_equal(names)
	assert_bool(_m.notice_shows("save.status.saved")).is_true()
	_assert_focus_on_entry("menu.game.save_as")


func test_f06_the_current_save_is_written_with_no_question() -> void:
	await _assert_current_save_written("good")


func test_f06_a_damaged_current_save_is_written_with_no_question() -> void:
	await _assert_current_save_written("damaged")


func test_f06_a_current_save_removed_while_the_picker_is_open_is_written_again() -> void:
	await _assert_current_save_written("removed")


func test_f06_a_newer_current_save_is_marked_and_cannot_be_chosen() -> void:
	if not await _open_with_own():
		return
	Slots.write_newer(_dir, OWN)
	var bytes: PackedByteArray = _bytes(OWN)
	if not await _m.open_picker():
		return
	var entry: Dictionary = _m.picker_row(_translated("save.slot.current"))
	if entry.is_empty():
		return
	assert_str(_row_text(entry)).contains(_translated("save.error.newer_version"))
	await _assert_cannot_be_chosen(entry["choose"])
	assert_bool(_bytes(OWN) == bytes).is_true()


## Disabled, still focusable, and neither Enter nor a click does anything.
func _assert_cannot_be_chosen(button: Button) -> void:
	var names: Array[String] = _m.files()
	assert_bool(button.disabled).is_true()
	button.grab_focus()
	await _m.frames()
	assert_object(_m.focus_owner()).is_same(button)
	_m.s.tap(KEY_ENTER)
	await _m.frames()
	await _m.click_on(button)
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_true()
	assert_array(_m.files()).is_equal(names)


## A row that cannot be read at this moment: a folder is not listed, so the info is made by hand.
func _assert_unreadable_row(own_slot: String) -> void:
	if not await _open():
		return
	if not await _m.open_picker():
		return
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.file_name = "held.json"
	info.kind = SaveResult.Kind.NOT_FOUND
	var slots: Array[SaveSlotInfo] = [info]
	_m.picker().call("show_slots", slots, own_slot)
	await _m.frames()
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_int(rows.size()).is_equal(1)
	if rows.size() != 1:
		return
	assert_str(_row_text(rows[0])).contains(_translated("save.error.not_found"))
	var marked: bool = _row_text(rows[0]).contains(_translated("save.slot.current"))
	assert_bool(marked).is_equal(own_slot == info.file_name)
	await _assert_cannot_be_chosen(rows[0]["choose"])


func test_f06_an_unreadable_current_save_is_marked_and_cannot_be_chosen() -> void:
	await _assert_unreadable_row("held.json")


func test_f10_an_unreadable_slot_is_listed_and_cannot_be_chosen() -> void:
	await _assert_unreadable_row("")


func _assert_refused_current_save(lock: bool, error_key: String) -> void:
	if not await _open_with_own():
		return
	if not await _m.open_picker():
		return
	if lock:
		Rig.lock(_dir, OWN)
	else:
		Slots.write_newer(_dir, OWN)
	var bytes: PackedByteArray = _bytes(OWN + ".held" if lock else OWN)
	var names: Array[String] = _m.files()
	if not await _m.choose_slot(_translated("save.slot.current")):
		return
	assert_bool(_m.notice_shows(error_key)).is_true()
	assert_bool(_m.picker_open()).is_true()
	assert_bool(_bytes(OWN + ".held" if lock else OWN) == bytes).is_true()
	assert_array(_m.files()).is_equal(names)
	assert_str(_m.own_slot()).is_equal(OWN)


func test_f06_a_current_save_that_became_newer_is_not_written() -> void:
	await _assert_refused_current_save(false, "save.error.newer_version")


func test_f06_a_current_save_that_became_unreadable_is_not_written() -> void:
	await _assert_refused_current_save(true, "save.error.not_found")


# --- F10: rows that cannot be chosen ------------------------------------------------------------


func test_f10_a_damaged_slot_can_be_chosen_and_a_newer_one_cannot() -> void:
	Slots.write_damaged(_dir, "damaged.json")
	Slots.write_newer(_dir, "newer.json")
	var bytes: PackedByteArray = _bytes("newer.json")
	if not await _open():
		return
	if not await _m.open_picker():
		return
	var damaged: Dictionary = _m.picker_row(_translated("save.error.damaged"))
	var newer: Dictionary = _m.picker_row(_translated("save.error.newer_version"))
	if damaged.is_empty() or newer.is_empty():
		return
	assert_bool((damaged["choose"] as Button).disabled).is_false()
	await _assert_cannot_be_chosen(newer["choose"])
	assert_bool(_bytes("newer.json") == bytes).is_true()


# --- F12: a failed new save ---------------------------------------------------------------------


## #242 G18: it is the name step that stays open.
func test_f12_a_failed_new_save_shows_the_error_and_the_name_step_stays() -> void:
	if not await _open_with_own():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _m.open_picker():
		return
	_m.stamp = "not a stamp"
	if not await _m.choose_new():
		return
	assert_bool(_m.notice_shows("save.error.internal")).is_true()
	assert_bool(_m.shows("save.status.saved")).is_false()
	assert_bool(_m.name_step_open()).is_true()
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_bool(_m.unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_f12_a_new_save_that_cannot_be_written_keeps_the_name_step_open() -> void:
	SaveFixtures.write_text(_dir.path_join("file"), "not a folder")
	if not await _m.open(self, _dir.path_join("file")):
		return
	await _m.rename("Mine")
	if not await _m.open_picker("menu.game.save") or not await _m.choose_new():
		return
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_m.name_step_open()).is_true()
	assert_str(_m.own_slot()).is_equal("")
	assert_bool(_m.unsaved()).is_true()


# --- F13: closing and the keyboard --------------------------------------------------------------


func _assert_closing_the_picker(key: String, use_esc: bool) -> void:
	Slots.write_slot(_dir, "other.json", "Other")
	if not await _open():
		return
	await _m.rename("Mine")
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _m.open_picker(key):
		return
	assert_object(_m.menu_entry("menu.game.resume")).is_null()
	if use_esc:
		await _m.esc()
	else:
		await _m.picker_cancel()
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	_assert_focus_on_entry(key)
	assert_str(_m.own_slot()).is_equal("")
	assert_bool(_m.unsaved()).is_true()
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_f13_cancel_returns_to_the_menu_on_save() -> void:
	await _assert_closing_the_picker("menu.game.save", false)


func test_f13_cancel_returns_to_the_menu_on_save_as() -> void:
	await _assert_closing_the_picker("menu.game.save_as", false)


func test_f13_esc_returns_to_the_menu_on_save() -> void:
	await _assert_closing_the_picker("menu.game.save", true)


func test_f13_esc_returns_to_the_menu_on_save_as() -> void:
	await _assert_closing_the_picker("menu.game.save_as", true)


## The picker with three rows, one of them disabled. Returns every button of it, in order.
func _buttons_of_a_mixed_picker() -> Array[Control]:
	Slots.write_slot(_dir, "a.json", "One", Slots.NEWER)
	Slots.write_slot(_dir, "b.json", "Two", Slots.OLDER)
	Slots.write_newer(_dir, "c.json")
	var result: Array[Control] = []
	if not await _open() or not await _m.open_picker():
		return result
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_int(rows.size()).is_equal(3)
	result.append(_m.picker_button("save.slot.new"))
	for entry: Dictionary in rows:
		result.append(entry["choose"])
	result.append(_m.picker_button("save.slot.cancel"))
	return result


## The focus owners of `count` taps; each has to be inside the picker.
func _walk(keycode: Key, modifiers: int, count: int) -> Array[Control]:
	var seen: Array[Control] = []
	for index: int in count:
		_m.s.tap(keycode, modifiers)
		await _m.frames()
		var owner_control: Control = _m.focus_owner()
		var inside: bool = owner_control != null and _m.picker().is_ancestor_of(owner_control)
		assert_bool(inside).override_failure_message("focus on %s" % owner_control).is_true()
		seen.append(owner_control)
	return seen


func _assert_reached(seen: Array[Control], wanted: Array[Control], how: String) -> void:
	for control: Control in wanted:
		var message: String = "%s does not reach %s" % [how, control]
		assert_bool(seen.has(control)).override_failure_message(message).is_true()


func test_f13_tab_and_shift_tab_reach_every_button_and_stay_in_the_picker() -> void:
	var wanted: Array[Control] = await _buttons_of_a_mixed_picker()
	if wanted.is_empty():
		return
	_assert_reached(await _walk(KEY_TAB, 0, 8), wanted, "Tab")
	_assert_reached(await _walk(KEY_TAB, KEY_MASK_SHIFT, 8), wanted, "Shift+Tab")


func test_f13_down_and_up_go_through_all_rows_the_disabled_one_included() -> void:
	var wanted: Array[Control] = await _buttons_of_a_mixed_picker()
	if wanted.is_empty():
		return
	var down: Array[Control] = [wanted[0]]
	down.append_array(await _walk(KEY_DOWN, 0, 8))
	_assert_reached(down, wanted, "Down")
	var cancel: Control = wanted.back()
	cancel.grab_focus()
	var up: Array[Control] = [cancel]
	up.append_array(await _walk(KEY_UP, 0, 8))
	_assert_reached(up, wanted, "Up")


## #242 G5, G6: Enter on New save opens the name step, Enter in its field saves.
func test_f13_enter_on_new_save_and_enter_in_the_name_step_saves() -> void:
	if not await _open():
		return
	await _m.rename("Mine")
	if not await _m.open_picker("menu.game.save"):
		return
	_m.s.tap(KEY_ENTER)
	await _m.frames()
	assert_bool(_m.name_step_open()).is_true()
	assert_int(_m.files().size()).is_equal(0)
	_m.s.tap(KEY_ENTER)
	await _m.frames()
	assert_int(_m.files().size()).is_equal(1)
	assert_bool(_m.name_step_open()).is_false()
	assert_bool(_m.picker_open()).is_false()
