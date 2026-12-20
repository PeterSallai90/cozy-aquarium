extends GdUnitTestSuite
## The game version reader (#204, ADR 0017): _read() against res://version.cfg and
## the fixtures in res://tests/fixtures/version. The same valid and invalid values are in
## tools/scripts/test_game_version.py, so the two readers cannot drift apart.

const EngineOutput := preload("res://tests/helpers/engine_output.gd")

const FIXTURES := "res://tests/fixtures/version/"
const PARSE_PREFIX := "ConfigFile parse error at "
const SCRIPT_PATH := "res://systems/game_version.gd"


## The script behind class GameVersion. Loaded by path so that a missing class fails each test
## on its own instead of stopping the whole suite at parse time.
func _gv() -> GDScript:
	var exists: bool = ResourceLoader.exists(SCRIPT_PATH)
	assert_bool(exists).override_failure_message("%s does not exist" % SCRIPT_PATH).is_true()
	return load(SCRIPT_PATH) if exists else null


func _constant(constant_name: String) -> String:
	var script: GDScript = _gv()
	return "" if script == null else str(script.get_script_constant_map().get(constant_name, ""))


func _read(path: String = "") -> String:
	var script: GDScript = _gv()
	if script == null:
		return "<no script>"
	if path == "":
		return str(script.call("read"))
	return str(script.call("read", path))


func _is_valid(text: String) -> bool:
	var script: GDScript = _gv()
	return script != null and bool(script.call("is_valid", text))


## Reads the number the way the file defines it, independent of GameVersion.
func _file_value() -> String:
	var config: ConfigFile = ConfigFile.new()
	var error: Error = config.load("res://version.cfg")
	assert_int(error).override_failure_message("res://version.cfg does not load").is_equal(OK)
	return str(config.get_value("version", "number", ""))


## Reads a fixture, asserts that nothing but ConfigFile's own parse errors was logged (and no
## warning), and returns what GameVersion.read gave.
func _read_logged(file_name: String, parse_error_allowed: bool = false) -> String:
	var result: Array[String] = [""]
	var seen: Dictionary = await EngineOutput.capture(
		func() -> void: result[0] = _read(FIXTURES + file_name)
	)
	assert_dict(seen.warnings).is_empty()
	for text: String in seen.errors:
		assert_bool(parse_error_allowed and text.begins_with(PARSE_PREFIX)).is_true()
	return result[0]


func test_game_version_is_a_registered_class() -> void:
	var found: bool = false
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry["class"] == &"GameVersion":
			assert_str(entry["path"]).is_equal(SCRIPT_PATH)
			found = true
	assert_bool(found).is_true()


func test_constants_name_the_file_the_section_and_the_key() -> void:
	assert_str(_constant("PATH")).is_equal("res://version.cfg")
	assert_str(_constant("SECTION")).is_equal("version")
	assert_str(_constant("KEY")).is_equal("number")


func test_read_equals_the_value_in_the_version_file() -> void:
	var expected: String = _file_value()
	assert_str(expected).is_not_empty()
	assert_str(_read()).is_equal(expected)
	assert_str(_read(_constant("PATH"))).is_equal(expected)


func test_the_version_file_holds_a_valid_number() -> void:
	assert_bool(_is_valid(_file_value())).is_true()


func test_read_returns_the_number_of_a_valid_fixture() -> void:
	assert_str(await _read_logged("valid.cfg")).is_equal("1.2.3")


func test_read_returns_empty_when_the_key_is_missing() -> void:
	assert_str(await _read_logged("no_key.cfg")).is_equal("")


func test_read_returns_empty_when_the_section_is_missing() -> void:
	assert_str(await _read_logged("no_section.cfg")).is_equal("")


func test_read_returns_empty_when_the_value_is_not_a_string() -> void:
	assert_str(await _read_logged("wrong_type.cfg")).is_equal("")


func test_read_returns_empty_when_the_value_is_unquoted() -> void:
	assert_str(await _read_logged("unquoted.cfg", true)).is_equal("")


func test_read_returns_empty_for_two_parts() -> void:
	assert_str(await _read_logged("two_parts.cfg")).is_equal("")


func test_read_returns_empty_for_a_leading_zero() -> void:
	assert_str(await _read_logged("leading_zero.cfg")).is_equal("")


func test_read_returns_empty_for_a_suffix() -> void:
	assert_str(await _read_logged("suffix.cfg")).is_equal("")


func test_read_returns_empty_for_a_missing_file_without_engine_output() -> void:
	assert_str(await _read_logged("does_not_exist.cfg")).is_equal("")


func test_is_valid_accepts_the_valid_forms() -> void:
	for text: String in ["0.0.0", "0.0.1", "1.2.3", "0.1.0", "10.20.30", "0.0.10"]:
		assert_bool(_is_valid(text)).is_true()


func test_is_valid_rejects_the_invalid_forms() -> void:
	var invalid: Array[String] = [
		"1.2.3-beta",
		"01.2.3",
		"1.02.3",
		"1.2.03",
		"1.2",
		"1",
		"",
		"a.b.c",
		"1.2.3.4",
		" 1.2.3",
		"1.2.3 ",
		"v1.2.3",
		"-1.2.3",
	]
	for text: String in invalid:
		assert_bool(_is_valid(text)).is_false()


func test_the_boot_line_in_main_names_the_version() -> void:
	# The smoke job greps the exported build's log for this line (AC 3).
	var source: String = FileAccess.get_file_as_string("res://scenes/main.gd")
	assert_str(source).contains("Cozy Aquarium version")
	assert_str(source).contains("GameVersion.read()")
