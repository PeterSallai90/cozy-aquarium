extends GdUnitTestSuite
## The version label (#204 AC 2): small text "v" plus the number from res://version.cfg, hidden when
## the value is missing or malformed. Position and size are checked by hand in the playtest.

const LABEL_SCENE := "res://ui/version/version_label.tscn"
const FIXTURES := "res://tests/fixtures/version/"

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## Instances the label, points it at a fixture when a file name is given, and adds it to the tree.
func _make_label(fixture: String = "") -> Label:
	var exists: bool = ResourceLoader.exists(LABEL_SCENE)
	assert_bool(exists).override_failure_message("%s does not exist" % LABEL_SCENE).is_true()
	if not exists:
		return null
	var scene: PackedScene = load(LABEL_SCENE)
	var label: Label = scene.instantiate()
	if fixture != "":
		label.call("setup", FIXTURES + fixture)
	add_child(label)
	await get_tree().process_frame
	return auto_free(label)


func _file_value() -> String:
	var config: ConfigFile = ConfigFile.new()
	var error: Error = config.load("res://version.cfg")
	assert_int(error).override_failure_message("res://version.cfg does not load").is_equal(OK)
	return str(config.get_value("version", "number", ""))


func test_the_scene_root_is_a_version_label() -> void:
	var label: Label = await _make_label()
	if label == null:
		return
	assert_object(label.get_script()).is_not_null()
	assert_str(str((label.get_script() as Script).get_global_name())).is_equal("VersionLabel")


func test_text_is_v_plus_the_value_in_the_version_file() -> void:
	var label: Label = await _make_label()
	if label == null:
		return
	var expected: String = "v" + _file_value()
	assert_str(_file_value()).is_not_empty()
	assert_str(label.text).is_equal(expected)
	assert_bool(label.visible).is_true()


func test_text_equals_the_value_of_a_valid_fixture() -> void:
	var label: Label = await _make_label("valid.cfg")
	if label == null:
		return
	assert_str(label.text).is_equal("v1.2.3")
	assert_bool(label.visible).is_true()


func test_the_label_does_not_take_mouse_input() -> void:
	var label: Label = await _make_label()
	if label == null:
		return
	assert_int(label.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_the_text_is_kept_after_switching_to_hungarian_and_back() -> void:
	var label: Label = await _make_label()
	if label == null:
		return
	var expected: String = "v" + _file_value()
	TranslationServer.set_locale("hu")
	await get_tree().process_frame
	assert_str(label.text).is_equal(expected)
	assert_bool(label.visible).is_true()
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	assert_str(label.text).is_equal(expected)
	assert_bool(label.visible).is_true()


func test_a_hidden_label_stays_hidden_after_a_language_switch() -> void:
	var label: Label = await _make_label("no_key.cfg")
	if label == null:
		return
	TranslationServer.set_locale("hu")
	await get_tree().process_frame
	assert_bool(label.visible).is_false()
	assert_str(label.text).is_empty()


func test_the_version_string_is_v_percent_s_in_both_languages() -> void:
	for locale: String in ["en", "hu"]:
		TranslationServer.set_locale(locale)
		assert_str(TranslationServer.translate("ui.version.label")).is_equal("v%s")


func test_hidden_with_empty_text_when_the_file_is_missing() -> void:
	var label: Label = await _make_label("does_not_exist.cfg")
	if label == null:
		return
	assert_bool(label.visible).is_false()
	assert_str(label.text).is_empty()


func test_hidden_with_empty_text_when_the_key_is_missing() -> void:
	var label: Label = await _make_label("no_key.cfg")
	if label == null:
		return
	assert_bool(label.visible).is_false()
	assert_str(label.text).is_empty()


func test_hidden_with_empty_text_for_malformed_values() -> void:
	for fixture: String in ["two_parts.cfg", "leading_zero.cfg", "suffix.cfg", "wrong_type.cfg"]:
		var label: Label = await _make_label(fixture)
		if label == null:
			return
		assert_bool(label.visible).is_false()
		assert_str(label.text).is_empty()


func test_main_scene_has_the_label_under_the_hud() -> void:
	var main: PackedScene = load("res://scenes/main.tscn")
	var state: SceneState = main.get_state()
	var found: bool = false
	for index: int in state.get_node_count():
		if str(state.get_node_path(index)) == "./Hud/VersionLabel":
			var instance: PackedScene = state.get_node_instance(index)
			assert_object(instance).is_not_null()
			assert_str(instance.resource_path).is_equal(LABEL_SCENE)
			found = true
	assert_bool(found).is_true()
