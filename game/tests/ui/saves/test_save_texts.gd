extends GdUnitTestSuite
## #69 R3 (owner: developer): SaveTexts.aquarium_label uses the shared name rules, so a stored
## name of only invisible characters shows the default label (code review note of #214).

const Names := preload("res://tests/helpers/name_api.gd")

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _label(stored: String) -> String:
	return SaveTexts.new().aquarium_label(stored)


func test_r3_a_name_of_only_invisible_characters_shows_the_default_label() -> void:
	for code: int in [0x00A0, 0x200B, 0x2003, 0x3000, 0xFEFF]:
		(
			assert_str(_label(Names.chr_of(code).repeat(3)))
			. override_failure_message("U+%04X" % code)
			. is_equal("My aquarium")
		)


func test_r3_every_space_and_invisible_character_together_shows_the_default_label() -> void:
	var text: String = ""
	for code: int in Names.SPACES + Names.invisibles():
		text += Names.chr_of(code)
	assert_str(_label(text)).is_equal("My aquarium")


func test_r3_an_empty_name_shows_the_default_label() -> void:
	assert_str(_label("")).is_equal("My aquarium")


func test_u07_a_visible_name_shows_on_one_line_and_uncut() -> void:
	assert_str(_label("Blue lagoon")).is_equal("Blue lagoon")
	assert_str(_label("Blue\r\nlagoon")).is_equal("Blue lagoon")
	for code: int in Names.BREAKS:
		assert_str(_label("a" + Names.chr_of(code) + "b")).is_equal("a b")
	assert_str(_label("x".repeat(100))).is_equal("x".repeat(100))
	var joined: String = "a" + Names.chr_of(0x200D) + "b"
	assert_str(_label(joined)).is_equal(joined)
