extends GdUnitTestSuite
## #241: the focus can go to a row that was only just made (after the list was rebuilt), and the
## list scrolls to it although the row had no place yet.
## F4, F6, F10 (code review round 1): the whole text of the focused row is in view, not only its
## "Save here" button, so that the mark, the name and the date or error text can be read.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")

const OWN := "own.json"
## Enough rows that the list has to scroll.
const ROWS := 7

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_picker_scroll_lang")
	_dir = SaveFixtures.make_dir("save_picker_scroll")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func test_a_far_row_is_in_view_when_focused_right_after_a_rebuild() -> void:
	for index: int in 30:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %d" % index)
	if not await _m.open(self, _dir) or not await _m.open_picker():
		return
	var picker: SaveSlotPicker = _m.picker() as SaveSlotPicker
	var used: AquariumSession = _m.session() as AquariumSession
	picker.show_slots(used.list_slots(), "")
	picker.focus_slot("slot_%08x.json" % 25)
	await _m.frames()
	var scroll: ScrollContainer = picker.find_children("*", "ScrollContainer", true, false)[0]
	var focused: Control = _m.focus_owner()
	assert_bool(picker.is_ancestor_of(focused)).is_true()
	assert_bool(scroll.get_global_rect().grow(1.0).encloses(focused.get_global_rect())).is_true()


# --- F4, F6, F10: all of the focused row's text is in view --------------------------------------


## Main with the picker open on ROWS saves; the current one is the first or the last row. A save
## of a newer game has no date, so it is the first row only among saves without one, by file name.
func _open_picker_with_current(first: bool, newer: bool) -> bool:
	Slots.write_slot(_dir, OWN, "Mine", Slots.NEWER if first else Slots.OLDER)
	if not await _m.open(self, _dir):
		return false
	await _m.open_list()
	await _m.press_load("Mine")
	for index: int in ROWS - 1:
		var file_name: String = "slot_%08x.json" % index
		if newer and first:
			Slots.write_undated(_dir, file_name)
		else:
			Slots.write_slot(_dir, file_name, "Tank %d" % index, Slots.STAMP)
	if newer:
		Slots.write_newer(_dir, OWN)
	if not await _m.open_picker():
		return false
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_int(rows.size()).is_equal(ROWS)
	if rows.size() != ROWS:
		return false
	var current: Dictionary = rows[0 if first else ROWS - 1]
	var mark: String = Menu.translated("save.slot.current")
	assert_bool(_m.has_text(current["row"], mark)).is_true()
	# Without a list that scrolls, these tests would prove nothing.
	var bar: VScrollBar = _scroll().get_v_scroll_bar()
	assert_bool(bar.max_value > bar.page).is_true()
	return true


func _scroll() -> ScrollContainer:
	return _m.picker().find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer


func _tap(keycode: Key, count: int) -> void:
	for index: int in count:
		_m.s.tap(keycode)
		await _m.frames()


## The row has the focus, and each of its `count` lines of text lies inside the visible list.
func _assert_text_in_view(index: int, count: int) -> void:
	await _m.frames()
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_object(_m.focus_owner()).is_same(rows[index]["choose"])
	var view: Rect2 = _scroll().get_global_rect()
	var labels: int = 0
	for control: Control in Menu.text_controls(rows[index]["row"]):
		if not control is Label:
			continue
		labels += 1
		var rect: Rect2 = control.get_global_rect()
		var message: String = (
			"'%s': %.0f of %.0f px in view"
			% [Menu.shown(control), view.intersection(rect).size.y, rect.size.y]
		)
		assert_bool(view.grow(0.5).encloses(rect)).override_failure_message(message).is_true()
	assert_int(labels).is_equal(count)


func _assert_down_to_the_last_row(newer: bool) -> void:
	if not await _open_picker_with_current(false, newer):
		return
	await _tap(KEY_DOWN, ROWS)
	await _assert_text_in_view(ROWS - 1, _lines(newer))


## The mark, the name and the date or error; #242 adds the aquarium name to a row that loads.
func _lines(newer: bool) -> int:
	return 3 if newer else 4


func test_f04_down_to_the_current_save_as_last_row_shows_its_mark_name_and_date() -> void:
	await _assert_down_to_the_last_row(false)


func test_f10_down_to_a_newer_current_save_as_last_row_shows_its_error_text() -> void:
	await _assert_down_to_the_last_row(true)


## Down to Cancel first, so that the list is scrolled to its end.
func _assert_up_to_the_first_row(newer: bool) -> void:
	if not await _open_picker_with_current(true, newer):
		return
	await _tap(KEY_DOWN, ROWS + 1)
	await _tap(KEY_UP, ROWS)
	await _assert_text_in_view(0, _lines(newer))


func test_f04_up_to_the_current_save_as_first_row_shows_its_mark_name_and_date() -> void:
	await _assert_up_to_the_first_row(false)


func test_f10_up_to_a_newer_current_save_as_first_row_shows_its_mark_and_error_text() -> void:
	await _assert_up_to_the_first_row(true)


## The picker sets the focus itself, right after the rows were made again.
func _assert_focus_after_a_rebuild(first: bool, newer: bool) -> void:
	if not await _open_picker_with_current(first, newer):
		return
	var picker: SaveSlotPicker = _m.picker() as SaveSlotPicker
	var used: AquariumSession = _m.session() as AquariumSession
	picker.show_slots(used.list_slots(), OWN)
	picker.focus_slot(OWN)
	await _m.frames()
	await _assert_text_in_view(0 if first else ROWS - 1, _lines(newer))


func test_f04_focus_after_a_rebuild_shows_the_text_of_the_first_row() -> void:
	await _assert_focus_after_a_rebuild(true, false)


func test_f04_focus_after_a_rebuild_shows_the_text_of_the_last_row() -> void:
	await _assert_focus_after_a_rebuild(false, false)


func test_f10_focus_after_a_rebuild_shows_the_error_text_of_the_last_row() -> void:
	await _assert_focus_after_a_rebuild(false, true)


## The rows stay, the list is at its end, and the focus is set to the first row.
func test_f04_focus_set_on_a_row_scrolled_out_of_view_shows_all_its_text() -> void:
	if not await _open_picker_with_current(true, false):
		return
	await _tap(KEY_DOWN, ROWS + 1)
	(_m.picker() as SaveSlotPicker).focus_slot(OWN)
	await _assert_text_in_view(0, 4)


## F11: a damaged save that loads again; the list is rebuilt and the focus goes to its row.
func test_f11_the_row_focused_after_a_damaged_save_loads_again_shows_all_its_text() -> void:
	for index: int in ROWS - 1:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %d" % index, Slots.STAMP)
	Slots.write_damaged(_dir, "zz.json")
	if not await _m.open(self, _dir):
		return
	await _m.rename("Changed")
	if not await _m.open_picker():
		return
	await _tap(KEY_DOWN, ROWS)
	await _tap(KEY_ENTER, 1)
	assert_bool(_m.dialog_open()).is_true()
	# Older than the others, so that it stays the last row.
	Slots.write_slot(_dir, "zz.json", "Restored", Slots.OLDER)
	await _m.answer("save.replace.confirm")
	assert_int(_m.picker_rows().size()).is_equal(ROWS)
	await _assert_text_in_view(ROWS - 1, 3)
