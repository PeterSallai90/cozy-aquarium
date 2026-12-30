extends GdUnitTestSuite
## #215, code review round 1: "Go on without it" from the list tells the player when the delete
## fails, and the autosave note covers no control of the slot list.
## #241: nor one of the slot picker.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1280, 720)]

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("autosave_notes_lang")
	_dir = SaveFixtures.make_dir("autosave_notes")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main with a leftover and a slot "Other", as part C will have it: no question at start.
func _open() -> bool:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	return await _m.open(self, _dir)


func _go_on(unsaved: bool) -> void:
	if not await _open():
		return
	if unsaved:
		await _m.rename("Changed")
	_m.fail_remove = true
	await _m.open_list()
	await _m.press_load("Other")
	await _m.answer("save.recover.discard")
	if unsaved:
		await _m.answer("save.load.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")
	assert_bool(_m.menu_open()).is_false()
	assert_bool(_m.notice_shows("save.error.delete_failed")).is_true()
	assert_array(_m.files()).contains([AUTOSAVE])


func test_go_on_from_the_list_with_a_failed_delete_says_so() -> void:
	await _go_on(false)


func test_go_on_and_load_with_a_failed_delete_says_so() -> void:
	await _go_on(true)


func _rect_of(node_name: String) -> Rect2:
	return _m.part(node_name).get_global_rect()


func _assert_clear_of_the_list(note_name: String) -> void:
	var box: Control = _m.save_list().get_node("Center/Box") as Control
	_assert_clear_of(note_name, _m.save_list(), box)


func _assert_clear_of(note_name: String, screen_root: Control, screen_box: Control) -> void:
	var note: Rect2 = _rect_of(note_name)
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	assert_bool(screen.encloses(note)).override_failure_message("off screen: %s" % note).is_true()
	for node: Node in screen_root.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.is_visible_in_tree():
			var covered: bool = note.intersects(button.get_global_rect())
			var on_button: String = "%s covers %s" % [note, button.get_global_rect()]
			assert_bool(covered).override_failure_message(on_button).is_false()
	var box: Rect2 = screen_box.get_global_rect()
	var message: String = "%s covers the box %s" % [note, box]
	assert_bool(note.intersects(box)).override_failure_message(message).is_false()


func test_the_autosave_note_covers_nothing_of_the_list() -> void:
	if not await _open():
		return
	await _m.open_list()
	for language: String in ["en", "hu"]:
		await Ui.set_language(self, language)
		for size: Vector2i in SIZES:
			get_tree().root.size = size
			for method: String in ["show_autosave_blocked", "show_autosave_failed"]:
				_m.menu.call(method)
				await _m.frames()
				_assert_clear_of_the_list("AutosaveNotice")


func test_beside_the_other_note_both_show_apart_and_clear_of_the_list() -> void:
	if not await _open():
		return
	await _m.open_list()
	for size: Vector2i in SIZES:
		get_tree().root.size = size
		_m.menu.call("show_autosave_blocked")
		_m.part("SaveNotice").call("show_delete_failed")
		await _m.frames()
		_assert_clear_of_the_list("AutosaveNotice")
		_assert_clear_of_the_list("SaveNotice")
		assert_bool(_rect_of("AutosaveNotice").intersects(_rect_of("SaveNotice"))).is_false()
		_m.part("SaveNotice").call("clear")
		await _m.frames()
		assert_float(_rect_of("AutosaveNotice").end.y).is_equal_approx(size.y - 20.0, 1.0)


## The panel of the picker: its first PanelContainer that is not a row.
func _picker_box() -> Control:
	for node: Node in _m.picker().find_children("*", "PanelContainer", true, false):
		if not node is SaveRow:
			return node as Control
	return _m.picker()


func test_f04_the_autosave_note_covers_nothing_of_the_picker() -> void:
	if not await _open():
		return
	if not await _m.open_picker():
		return
	for language: String in ["en", "hu"]:
		await Ui.set_language(self, language)
		for size: Vector2i in SIZES:
			get_tree().root.size = size
			for method: String in ["show_autosave_blocked", "show_autosave_failed"]:
				_m.menu.call(method)
				await _m.frames()
				_assert_clear_of("AutosaveNotice", _m.picker(), _picker_box())


func test_f12_beside_an_error_note_both_show_apart_and_clear_of_the_picker() -> void:
	if not await _open():
		return
	if not await _m.open_picker():
		return
	for size: Vector2i in SIZES:
		get_tree().root.size = size
		_m.menu.call("show_autosave_blocked")
		_m.part("SaveNotice").call("show_error", SaveResult.Kind.WRITE_FAILED)
		await _m.frames()
		_assert_clear_of("AutosaveNotice", _m.picker(), _picker_box())
		_assert_clear_of("SaveNotice", _m.picker(), _picker_box())
		assert_bool(_rect_of("AutosaveNotice").intersects(_rect_of("SaveNotice"))).is_false()
