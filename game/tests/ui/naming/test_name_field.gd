# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #69 R2, R2a, R4, U7 (owner: developer): NameField, the LineEdit that keeps typing and pasting
## inside the name rules. Real key events; the clipboard is injected, the real one is never read
## or written. IME composition needs a real input method and is in the owner's playtest.

const Names := preload("res://tests/helpers/name_api.gd")

var _field: LineEdit = null
var _submitted: Array = []
var _cancelled: Array = []


func _open(text: String = "") -> bool:
	var script: GDScript = Names.script_of(Names.FIELD)
	if script == null:
		Names.fail("%s is missing" % Names.FIELD)
		return false
	_field = script.new() as LineEdit
	_field.size = Vector2(400, 40)
	add_child(_field)
	auto_free(_field)
	_submitted = []
	_cancelled = []
	_field.connect(&"submitted", func(_a: Variant = null) -> void: _submitted.append(true))
	_field.connect(&"cancelled", func(_a: Variant = null) -> void: _cancelled.append(true))
	_field.grab_focus()
	_field.edit()
	_field.text = text
	_field.caret_column = text.length()
	await _frame()
	return true


func _frame() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _type(text: String) -> void:
	Names.type(get_viewport(), text)
	await _frame()


func _paste(clipboard: String) -> void:
	if Names.set_clipboard(_field, clipboard):
		Names.paste(get_viewport())
		await _frame()


func _x(count: int) -> String:
	return "x".repeat(count)


# --- typing -----------------------------------------------------------------------------------


func test_r2_typing_stops_at_40_characters() -> void:
	if not await _open():
		return
	await _type(_x(41))
	assert_str(_field.text).is_equal(_x(40))
	await _type("y")
	assert_str(_field.text).is_equal(_x(40))


func test_r2_typing_over_a_selection_in_a_full_field_works() -> void:
	if not await _open(_x(40)):
		return
	_field.select_all()
	await _type("Nemo")
	assert_str(_field.text).is_equal("Nemo")


func test_r2_typing_in_the_middle_of_a_full_field_leaves_the_rest() -> void:
	if not await _open(_x(39) + "z"):
		return
	_field.caret_column = 5
	await _type("y")
	assert_str(_field.text).is_equal(_x(39) + "z")


func test_r2_a_flag_typed_code_point_by_code_point_at_39_stays_out_whole() -> void:
	if not await _open(_x(39)):
		return
	await _type(Names.flag())
	assert_str(_field.text).is_equal(_x(39))


func test_r2_a_joined_emoji_typed_in_one_frame_leaves_no_tail() -> void:
	if not await _open(_x(35)):
		return
	await _type(Names.family())
	assert_str(_field.text).is_equal(_x(35))
	await _type("a")
	assert_str(_field.text).is_equal(_x(35) + "a")


func test_r4_accents_and_cjk_are_typed_unchanged() -> void:
	if not await _open():
		return
	var text: String = "Őrült " + Names.chr_of(0x9B5A) + Names.chr_of(0x1F420)
	await _type(text)
	assert_str(_field.text).is_equal(text)


func test_r1_the_field_does_not_clean_while_typing_spaces() -> void:
	if not await _open():
		return
	await _type(" a b ")
	assert_str(_field.text).is_equal(" a b ")


# --- pasting ----------------------------------------------------------------------------------


func test_r2_a_two_line_paste_keeps_the_words_apart() -> void:
	if not await _open():
		return
	await _paste("Nemo\r\nDory\tX")
	assert_str(_field.text).is_equal("Nemo Dory X")


func test_r2a_the_pasted_two_line_text_fills_the_field_with_the_40_characters() -> void:
	if not await _open():
		return
	await _paste(Names.R2A_PASTE)
	assert_str(_field.text).is_equal(Names.R2A_NAME)


func test_r2_shift_insert_pastes_by_the_same_rules() -> void:
	if not await _open():
		return
	if not Names.set_clipboard(_field, "Nemo\nDory"):
		return
	Names.key(get_viewport(), KEY_INSERT, 0, false, true)
	await _frame()
	assert_str(_field.text).is_equal("Nemo Dory")


func test_r2_39_characters_plus_a_pasted_flag_stay_39() -> void:
	if not await _open(_x(39)):
		return
	await _paste(Names.flag())
	assert_str(_field.text).is_equal(_x(39))


func test_r2_38_characters_plus_a_pasted_flag_give_40() -> void:
	if not await _open(_x(38)):
		return
	await _paste(Names.flag())
	assert_str(_field.text).is_equal(_x(38) + Names.flag())


func test_r2_a_paste_replaces_the_selection() -> void:
	if not await _open("Nemo Dory"):
		return
	_field.select(5, 9)
	await _paste("Bubbles")
	assert_str(_field.text).is_equal("Nemo Bubbles")


func test_r2_a_paste_over_a_full_selection_gets_the_whole_room() -> void:
	if not await _open(_x(40)):
		return
	_field.select_all()
	await _paste("abc")
	assert_str(_field.text).is_equal("abc")


func test_r2_a_paste_in_the_middle_inserts_only_what_fits() -> void:
	if not await _open(_x(38)):
		return
	_field.caret_column = 3
	await _paste("abcd")
	assert_str(_field.text).is_equal("xxxab" + _x(35))


func test_r2_ctrl_z_takes_back_a_paste_and_ctrl_y_brings_it_again() -> void:
	for start: String in ["", "Nemo "]:
		if not await _open(start):
			return
		await _paste("Dory")
		Names.key(get_viewport(), KEY_Z, 0, true)
		await _frame()
		assert_str(_field.text).is_equal(start)
		Names.key(get_viewport(), KEY_Y, 0, true)
		await _frame()
		assert_str(_field.text).is_equal(start + "Dory")


# --- over-long loaded names -------------------------------------------------------------------


func test_u07_text_set_by_code_is_not_cut() -> void:
	var long: String = "y".repeat(100)
	if not await _open(long):
		return
	assert_str(_field.text).is_equal(long)


func test_u07_an_over_long_text_can_be_shortened_but_not_lengthened() -> void:
	if not await _open(_x(50)):
		return
	await _type("a")
	await _paste("abc")
	assert_str(_field.text).is_equal(_x(50))
	Names.key(get_viewport(), KEY_BACKSPACE)
	await _frame()
	await _type("a")
	assert_str(_field.text).is_equal(_x(49))


func test_u07_below_40_again_the_normal_limit_applies() -> void:
	if not await _open(_x(41)):
		return
	for step: int in 2:
		Names.key(get_viewport(), KEY_BACKSPACE)
	await _frame()
	await _type("abc")
	assert_str(_field.text).is_equal(_x(39) + "a")


# --- ways past the limit and keys -------------------------------------------------------------


func test_r2_the_ways_in_that_skip_the_limit_are_off() -> void:
	if not await _open():
		return
	assert_bool(_field.context_menu_enabled).is_false()
	assert_bool(_field.middle_mouse_paste_enabled).is_false()
	assert_bool(_field.drag_and_drop_selection_enabled).is_false()


func test_f02_enter_submits_and_escape_cancels() -> void:
	if not await _open("Nemo"):
		return
	Names.key(get_viewport(), KEY_ENTER)
	await _frame()
	assert_int(_submitted.size()).is_equal(1)
	assert_int(_cancelled.size()).is_equal(0)
	_field.grab_focus()
	_field.edit()
	Names.key(get_viewport(), KEY_ESCAPE)
	await _frame()
	assert_int(_cancelled.size()).is_equal(1)
	assert_str(_field.text).is_equal("Nemo")


func test_m1_shift_enter_submits_like_enter_also_on_the_keypad() -> void:
	for keycode: Key in [KEY_ENTER, KEY_KP_ENTER]:
		if not await _open("Nemo"):
			return
		Names.key(get_viewport(), keycode, 0, false, true)
		await _frame()
		var message: String = "Shift+%s" % OS.get_keycode_string(keycode)
		assert_int(_submitted.size()).override_failure_message(message).is_equal(1)
		assert_int(_cancelled.size()).override_failure_message(message).is_equal(0)
		assert_str(_field.text).override_failure_message(message).is_equal("Nemo")


func test_f03_losing_the_focus_neither_submits_nor_cancels() -> void:
	if not await _open("Nemo"):
		return
	_field.release_focus()
	await _frame()
	assert_int(_submitted.size() + _cancelled.size()).is_equal(0)
