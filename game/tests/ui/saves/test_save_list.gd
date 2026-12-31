# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214: the slot list in the real main scene (A4, A5, A6, A10, A16).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const LONG_NAME := "The very long aquarium name that goes on well past forty characters"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_list_lang")
	_dir = SaveFixtures.make_dir("save_list")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func _open() -> bool:
	if not await _m.open(self, _dir):
		return false
	await _m.open_list()
	return _m.list_open()


func _row_texts(index: int) -> String:
	var rows: Array[Dictionary] = _m.rows()
	if index >= rows.size():
		return "<no row %d>" % index
	return "\n".join(PackedStringArray(Menu.texts(rows[index]["row"])))


func _assert_date(text: String, stamp: String) -> void:
	var format: LocalFormat = Localization.local_format()
	assert_str(text).contains(format.format_date(stamp))
	assert_str(text).contains(format.format_time(stamp))


func test_a04_rows_show_name_and_local_date_newest_first_undated_last() -> void:
	Slots.write_slot(_dir, "a.json", "Older tank", Slots.OLDER)
	Slots.write_slot(_dir, "b.json", "Newer tank", Slots.NEWER)
	Slots.write_damaged(_dir, "c.json")
	if not await _open():
		return
	assert_bool(_m.shows("save.list.title")).is_true()
	assert_int(_m.rows().size()).is_equal(3)
	assert_str(_row_texts(0)).contains("Newer tank")
	_assert_date(_row_texts(0), Slots.NEWER)
	assert_str(_row_texts(1)).contains("Older tank")
	_assert_date(_row_texts(1), Slots.OLDER)
	assert_str(_row_texts(2)).contains(Menu.translated("save.error.damaged"))


## #242 G13: a manual save that loads has a Rename button too.
func test_a03_a_row_offers_load_delete_and_rename_where_it_loads() -> void:
	Slots.write_slot(_dir, "a.json", "Other tank", Slots.OLDER)
	Slots.write_damaged(_dir, "b.json")
	Slots.write_newer(_dir, "c.json")
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.load")
	var rows: Array[Dictionary] = _m.rows()
	assert_int(rows.size()).is_equal(4)
	var renamable: int = 0
	for entry: Dictionary in rows:
		var expected: Array = [entry["load"], entry["delete"]]
		var renames: Array[Button] = Menu.buttons(entry["row"], "ui.rename.button")
		if not renames.is_empty():
			renamable += 1
			expected.append(renames[0])
		assert_array(_buttons_in(entry["row"])).contains_exactly_in_any_order(expected)
	assert_int(renamable).is_equal(2)
	# Nothing else in the list can be pressed but Close.
	assert_int(_buttons_in(_m.save_list()).size()).is_equal(2 * rows.size() + renamable + 1)


func _buttons_in(root: Node) -> Array[Button]:
	var result: Array[Button] = []
	for control: Control in Menu.text_controls(root):
		if control is Button:
			result.append(control as Button)
	return result


func test_a04_an_empty_or_blank_name_shows_the_default_label() -> void:
	Slots.write_slot(_dir, "a.json", "", Slots.NEWER)
	Slots.write_slot(_dir, "b.json", "   ", Slots.OLDER)
	if not await _open():
		return
	assert_int(_m.rows().size()).is_equal(2)
	assert_str(_row_texts(0)).contains(Menu.translated("save.default_name"))
	assert_str(_row_texts(1)).contains(Menu.translated("save.default_name"))


func test_a04_a_file_without_a_date_shows_the_unknown_date_text() -> void:
	Slots.write_undated(_dir, "a.json")
	if not await _open():
		return
	assert_str(_row_texts(0)).contains(Menu.translated("datetime.unknown"))


func test_a04_the_file_name_is_never_shown() -> void:
	Slots.write_slot(_dir, "slot_0badf00d.json", "Named")
	Slots.write_damaged(_dir, "slot_deadbeef.json")
	if not await _open():
		return
	assert_int(_m.rows().size()).is_equal(2)
	var nodes: Array[Node] = _m.menu.find_children("*", "Control", true, false)
	for node: Node in nodes:
		var control: Control = node as Control
		var all: String = control.tooltip_text
		if control is Label or control is Button:
			all += Menu.shown(control)
		for hidden: String in ["0badf00d", "deadbeef", ".json"]:
			assert_str(all).not_contains(hidden)


func test_a04_the_list_scrolls() -> void:
	for index: int in 30:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %d" % index)
	if not await _open():
		return
	assert_int(_m.rows().size()).is_equal(30)
	var scrolls: Array[Node] = _m.save_list().find_children("*", "ScrollContainer", true, false)
	assert_int(scrolls.size()).is_equal(1)
	if scrolls.is_empty():
		return
	var scroll: ScrollContainer = scrolls[0] as ScrollContainer
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	assert_bool(bar.max_value > bar.page).is_true()
	var window: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	assert_bool(window.encloses(scroll.get_global_rect())).is_true()


func test_a05_a_language_change_rebuilds_labels_dates_and_buttons() -> void:
	Slots.write_slot(_dir, "a.json", "", Slots.NEWER)
	Slots.write_newer(_dir, "b.json")
	if not await _open():
		return
	await Ui.set_language(self, "en")
	_assert_date(_row_texts(0), Slots.NEWER)
	await Ui.set_language(self, "hu")
	assert_str(_row_texts(0)).contains("Akváriumom")
	assert_str(_row_texts(0)).contains("Betöltés")
	assert_str(_row_texts(0)).contains("Törlés")
	_assert_date(_row_texts(0), Slots.NEWER)
	assert_str(_row_texts(1)).contains(Menu.translated("save.error.newer_version"))
	assert_str(_row_texts(1)).contains("újabb játékverzióból")
	assert_bool(_m.has_text(_m.save_list(), "Mentett akváriumok")).is_true()
	assert_bool(_m.has_text(_m.save_list(), "Bezárás")).is_true()


func test_a06_without_a_save_folder_the_list_says_it_is_empty() -> void:
	_dir = _dir.path_join("never_made")
	if not await _open():
		return
	assert_bool(_m.shows("save.list.empty")).is_true()
	assert_int(_m.rows().size()).is_equal(0)


func test_a06_the_empty_text_is_gone_once_a_save_exists() -> void:
	if not await _open():
		return
	assert_bool(_m.shows("save.list.empty")).is_true()
	await _m.esc()
	if not await _m.first_save():
		return
	await _m.choose("menu.game.load")
	assert_bool(_m.shows("save.list.empty")).is_false()
	assert_int(_m.rows().size()).is_equal(1)


func test_a10_damaged_and_newer_files_have_the_default_label_and_their_error_for_a_date() -> void:
	Slots.write_damaged(_dir, "a.json")
	SaveFixtures.write_bytes(_dir.path_join("b.json"), PackedByteArray())
	Slots.write_newer(_dir, "c.json")
	var files_before: Dictionary = Slots.snapshot(_dir)
	if not await _open():
		return
	assert_int(_m.rows().size()).is_equal(3)
	for index: int in 3:
		var text: String = _row_texts(index)
		assert_str(text).contains(Menu.translated("save.default_name"))
		var key: String = "save.error.newer_version" if index == 2 else "save.error.damaged"
		assert_str(text).contains(Menu.translated(key))
		assert_str(text).not_contains(Menu.translated("datetime.unknown"))
		assert_str(text).not_contains("From the future")
	assert_dict(Slots.snapshot(_dir)).is_equal(files_before)


func test_a10_loading_a_newer_file_shows_the_error_and_changes_nothing() -> void:
	var path: String = Slots.write_newer(_dir, "a.json")
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	if not await _open():
		return
	await _m.press_load(Menu.translated("save.error.newer_version"))
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.notice_shows("save.error.newer_version")).is_true()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("")
	assert_bool(SaveFixtures.read_bytes(path) == bytes).is_true()


func test_a10_a_damaged_file_can_be_deleted_from_the_list() -> void:
	Slots.write_damaged(_dir, "a.json")
	if not await _open():
		return
	await _m.press_delete(Menu.translated("save.error.damaged"))
	await _m.answer("save.delete.confirm")
	assert_array(_m.files()).is_empty()
	assert_int(_m.rows().size()).is_equal(0)


func _name_controls(text: String) -> Array[Control]:
	var result: Array[Control] = []
	for control: Control in Menu.text_controls(_m.save_list()):
		if Menu.shown(control).contains(text):
			result.append(control)
	return result


func _tooltips() -> String:
	var result: PackedStringArray = PackedStringArray()
	for node: Node in _m.save_list().find_children("*", "Control", true, false):
		result.append((node as Control).tooltip_text)
	return "\n".join(result)


func test_a16_a_long_name_is_on_one_clipped_line_with_the_full_text_in_the_tooltip() -> void:
	var path: String = Slots.write_slot(_dir, "a.json", LONG_NAME)
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	if not await _open():
		return
	# #242 G2: the row's name and the second line.
	var found: Array[Control] = _name_controls("The very long")
	assert_int(found.size()).is_equal(2)
	for control: Control in found:
		var label: Label = control as Label
		assert_object(label).is_not_null()
		if label == null:
			continue
		var clipped: bool = (
			label.clip_text or label.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
		)
		assert_bool(clipped).is_true()
		assert_int(label.autowrap_mode).is_equal(TextServer.AUTOWRAP_OFF)
	assert_str(_tooltips()).contains(LONG_NAME)
	var window: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	assert_bool(window.encloses(_m.rows()[0]["delete"].get_global_rect())).is_true()
	assert_bool(SaveFixtures.read_bytes(path) == bytes).is_true()


func test_a16_line_breaks_show_on_one_line_and_loading_keeps_the_stored_name() -> void:
	var stored: String = "First line\nsecond line\r\nthird"
	var path: String = Slots.write_slot(_dir, "a.json", stored)
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	if not await _open():
		return
	var found: Array[Control] = _name_controls("First line")
	assert_int(found.size()).is_equal(2)
	for control: Control in found:
		var text: String = Menu.shown(control)
		assert_str(text).contains("second line")
		assert_str(text).not_contains("\n")
		assert_str(text).not_contains("\r")
	assert_str(_tooltips()).contains("third")
	await _m.press_load("First line")
	assert_str(_m.s.model.get_aquarium_name()).is_equal(stored)
	assert_bool(SaveFixtures.read_bytes(path) == bytes).is_true()


func test_a16_a_name_that_looks_like_a_key_shows_as_typed() -> void:
	Slots.write_slot(_dir, "a.json", "menu.game.save")
	if not await _open():
		return
	assert_int(_name_controls("menu.game.save").size()).is_equal(2)
