# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #69 R1 to R3 and R2a (owner: developer): NameRules, the one pure function set for fish names
## and the aquarium name (also used by #38 and SaveTexts). U+0000 cannot be held by a Godot
## String and is not tested.

const Names := preload("res://tests/helpers/name_api.gd")


func _fit(before: String, inserted: String, after: String = "") -> String:
	return str(Names.rules(&"fit", [before, inserted, after]))


func _insert(inserted: String, before: String) -> String:
	return str(Names.rules(&"clean_insert", [inserted, before]))


func _x(count: int) -> String:
	return "x".repeat(count)


# --- R1 step 1 and 2 --------------------------------------------------------------------------


func test_r1_each_line_break_and_tab_becomes_one_space() -> void:
	for code: int in Names.BREAKS:
		(
			assert_str(Names.clean("a" + Names.chr_of(code) + "b"))
			. override_failure_message("U+%04X" % code)
			. is_equal("a b")
		)


func test_r1_cr_lf_together_is_one_space_and_two_breaks_are_two() -> void:
	assert_str(Names.clean("a\r\nb")).is_equal("a b")
	assert_str(Names.clean("a\n\nb")).is_equal("a  b")
	assert_str(Names.clean("a\n\rb")).is_equal("a  b")


func test_r1_the_other_control_characters_are_removed() -> void:
	for code: int in range(0x01, 0xA0):
		if (code > 0x1F and code < 0x7F) or Names.BREAKS.has(code):
			continue
		(
			assert_str(Names.clean("a" + Names.chr_of(code) + "b"))
			. override_failure_message("U+%04X" % code)
			. is_equal("ab")
		)


# --- R1 step 3 --------------------------------------------------------------------------------


func test_r1_every_space_is_trimmed_at_both_ends_and_kept_inside() -> void:
	for code: int in Names.SPACES:
		var space: String = Names.chr_of(code)
		(
			assert_str(Names.clean(space + space + "a" + space + "b" + space))
			. override_failure_message("U+%04X" % code)
			. is_equal("a" + space + "b")
		)


func test_r1_control_characters_go_before_the_trim() -> void:
	assert_str(Names.clean(" " + Names.chr_of(0x01) + " a \t")).is_equal("a")


func test_r1_trim_uses_the_listed_spaces() -> void:
	var text: String = Names.chr_of(0xA0) + Names.chr_of(0x3000) + "a" + Names.chr_of(0x2003)
	assert_str(str(Names.rules(&"trim", [text]))).is_equal("a")


# --- R1 step 4 and 5 --------------------------------------------------------------------------


func test_r1_39_and_40_characters_are_kept_and_41_is_cut_to_40() -> void:
	for count: int in [39, 40]:
		assert_str(Names.clean(_x(count))).is_equal(_x(count))
	assert_str(Names.clean(_x(41))).is_equal(_x(40))


func test_r1_the_limit_counts_code_points_not_bytes() -> void:
	var cjk: String = Names.chr_of(0x9B5A).repeat(41)
	assert_str(Names.clean(cjk)).is_equal(Names.chr_of(0x9B5A).repeat(40))
	var astral: String = Names.chr_of(0x1F420).repeat(41)
	assert_str(Names.clean(astral)).is_equal(Names.chr_of(0x1F420).repeat(40))


func test_r1_a_visible_character_that_does_not_fit_is_dropped_whole() -> void:
	for cluster: String in [Names.accented(), Names.flag(), Names.family(), Names.toned_thumb()]:
		var size: int = cluster.length()
		var exact: String = _x(40 - size) + cluster
		(
			assert_str(Names.clean(exact))
			. override_failure_message("%d code points that fit" % size)
			. is_equal(exact)
		)
		(
			assert_str(Names.clean(_x(41 - size) + cluster + "tail"))
			. override_failure_message("%d code points that do not fit" % size)
			. is_equal(_x(41 - size))
		)


func test_r1_spaces_at_the_end_are_removed_again_after_the_cut() -> void:
	assert_str(Names.clean(_x(39) + " y")).is_equal(_x(39))


func test_r1_leading_spaces_use_up_no_room() -> void:
	assert_str(Names.clean("     " + _x(40))).is_equal(_x(40))


func test_r2a_the_pasted_two_line_text_gives_the_40_character_name() -> void:
	assert_int(Names.R2A_NAME.length()).is_equal(40)
	assert_str(Names.clean(Names.R2A_PASTE)).is_equal(Names.R2A_NAME)


# --- R3, R4 -----------------------------------------------------------------------------------


func test_r3_empty_and_space_only_text_is_stored_empty() -> void:
	assert_str(Names.clean("")).is_equal("")
	assert_str(Names.clean("\r\n\t ")).is_equal("")
	for code: int in Names.SPACES:
		assert_str(Names.clean(Names.chr_of(code).repeat(3))).is_equal("")


func test_r3_each_invisible_character_alone_or_with_spaces_is_stored_empty() -> void:
	for code: int in Names.invisibles():
		var one: String = Names.chr_of(code)
		assert_str(Names.clean(one)).override_failure_message("U+%04X alone" % code).is_equal("")
		(
			assert_str(Names.clean(" " + one + " " + Names.chr_of(0xA0) + one))
			. override_failure_message("U+%04X with spaces" % code)
			. is_equal("")
		)


func test_r3_invisible_characters_are_kept_in_a_visible_name() -> void:
	for code: int in Names.invisibles():
		var text: String = "a" + Names.chr_of(code) + "b"
		assert_str(Names.clean(text)).override_failure_message("U+%04X" % code).is_equal(text)
	var family: String = Names.family()
	assert_str(Names.clean(family)).is_equal(family)


func test_r3_a_name_that_is_blank_only_after_the_cut_is_stored_empty() -> void:
	var text: String = Names.chr_of(0x200B).repeat(40) + "a"
	assert_str(Names.clean(text)).is_equal("")


func test_r3_is_blank() -> void:
	var blank: String = " " + Names.chr_of(0x3000) + Names.chr_of(0x200B) + Names.chr_of(0x3164)
	assert_that(Names.rules(&"is_blank", [""])).is_equal(true)
	assert_that(Names.rules(&"is_blank", [blank])).is_equal(true)
	assert_that(Names.rules(&"is_blank", [blank + "a"])).is_equal(false)


func test_r4_any_script_and_any_character_is_stored_unchanged() -> void:
	var samples: Array[String] = [
		"Árvíztűrő tükörfúrógép",
		Names.chr_of(0x9B5A) + Names.chr_of(0x3055) + Names.chr_of(0xAC00),
		Names.chr_of(0x0633) + Names.chr_of(0x05D3) + Names.chr_of(0x0E01),
		Names.chr_of(0xE000) + Names.chr_of(0x0378) + Names.chr_of(0x1F420),
		"<b>%s</b> [url] fish.default_name.1 \\n",
	]
	for sample: String in samples:
		assert_str(Names.clean(sample)).is_equal(sample)


# --- showing a stored name (U7, F1) -----------------------------------------------------------


func test_u07_single_line_replaces_breaks_and_cuts_and_trims_nothing() -> void:
	var text: String = "  " + _x(100) + "\r\nb\tc  "
	assert_str(str(Names.rules(&"single_line", [text]))).is_equal("  " + _x(100) + " b c  ")


# --- R2 while typing and pasting --------------------------------------------------------------


func test_r2_clean_insert_replaces_breaks_and_removes_control_characters() -> void:
	assert_str(_insert("Nemo\r\nDory\tX", "")).is_equal("Nemo Dory X")
	assert_str(_insert("a" + Names.chr_of(0x01) + "b", "q")).is_equal("ab")


func test_r2_clean_insert_drops_leading_spaces_only_at_the_start_of_the_name() -> void:
	assert_str(_insert("   Nemo", "")).is_equal("Nemo")
	assert_str(_insert("\n Nemo", "  ")).is_equal("Nemo")
	assert_str(_insert(" Dory", "Nemo")).is_equal(" Dory")


func test_r2_fit_takes_only_what_fits() -> void:
	assert_str(_fit(_x(38), "ab")).is_equal(_x(38) + "ab")
	assert_str(_fit(_x(39), "ab")).is_equal(_x(39) + "a")
	assert_str(_fit(_x(40), "a")).is_equal(_x(40))


func test_r2_fit_counts_the_text_after_the_caret_and_leaves_it() -> void:
	assert_str(_fit(_x(10), "yyyyy", "z".repeat(28))).is_equal(_x(10) + "yy")


func test_r2_39_characters_and_a_flag_stay_39() -> void:
	assert_str(_fit(_x(39), Names.flag())).is_equal(_x(39))
	assert_str(_fit(_x(38), Names.flag())).is_equal(_x(38) + Names.flag())


func test_r2_half_a_flag_is_taken_back_when_the_other_half_does_not_fit() -> void:
	var first: String = Names.flag().substr(0, 1)
	var second: String = Names.flag().substr(1, 1)
	assert_str(_fit(_x(39), first)).is_equal(_x(39) + first)
	assert_str(_fit(_x(39) + first, second)).is_equal(_x(39))


func test_r2_an_accent_that_does_not_fit_drops_its_letter_too() -> void:
	assert_str(_fit(_x(40), Names.chr_of(0x0301))).is_equal(_x(39))


func test_u07_an_over_long_text_can_not_grow_but_can_shrink() -> void:
	assert_str(_fit(_x(50), "a")).is_equal(_x(50))
	assert_str(_fit(_x(45), "ab")).is_equal(_x(45))
	assert_str(_fit(_x(20), "a", _x(30))).is_equal(_x(20))
	assert_str(_fit(_x(39), "ab")).is_equal(_x(39) + "a")
