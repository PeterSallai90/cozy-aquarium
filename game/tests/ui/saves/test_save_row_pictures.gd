# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #227 in the real main scene: the pictures and the placeholder in the slot list and in the slot
## picker (D1, D3). Owner of the file group: developer. The rendered picture itself needs a
## renderer and is checked by hand.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Pictures := preload("res://tests/helpers/save_picture_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")

const PLAIN := "plain.json"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _source: Pictures.Source = null
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_row_pictures_lang")
	_dir = SaveFixtures.make_dir("save_row_pictures")
	_source = Pictures.Source.new()
	_m = Menu.new()
	_m.picture_source = _source.take


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## The slot files of the folder.
func _slot_files() -> Array[String]:
	var result: Array[String] = []
	for file_name: String in _m.files():
		if file_name.ends_with(".json"):
			result.append(file_name)
	return result


## Saves a new slot by the menu: Save, New save, Save.
func _save_by_menu() -> String:
	await _m.open_menu()
	if not await _m.first_save():
		return ""
	var files: Array[String] = _slot_files()
	assert_int(files.size()).is_equal(1)
	if files.size() != 1:
		return ""
	if _m.menu_open():
		await _m.esc()
	return files[0]


func _expect_row_picture(row: Node, colour: Color, what: String) -> void:
	var picture: Control = Pictures.picture_node(row)
	if picture != null:
		Pictures.expect_image(Pictures.shown_image(picture), colour, what)


func _expect_row_placeholder(row: Node, what: String) -> void:
	var picture: Control = Pictures.picture_node(row)
	if picture == null:
		return
	assert_bool(picture.is_visible_in_tree()).is_true()
	(
		assert_object(Pictures.shown_image(picture))
		. override_failure_message("%s shows a picture, not the placeholder" % what)
		. is_null()
	)


# --- D1: list and picker --------------------------------------------------------------------


func test_d1_a_save_by_the_menu_shows_its_picture_in_the_slot_list() -> void:
	if not await _m.open(self, _dir):
		return
	var slot: String = await _save_by_menu()
	if slot.is_empty():
		return
	Pictures.expect_file(_dir, slot, _source.colour)
	await _m.open_list()
	var rows: Array[SaveRow] = _m.list_rows()
	assert_int(rows.size()).is_equal(1)
	if rows.size() == 1:
		_expect_row_picture(rows[0], _source.colour, "list row")


func test_d1_the_slot_picker_rows_show_the_pictures() -> void:
	if not await _m.open(self, _dir):
		return
	if (await _save_by_menu()).is_empty():
		return
	var colour: Color = _source.colour
	if not await _m.open_picker():
		return
	var rows: Array[Dictionary] = _m.picker_rows()
	assert_int(rows.size()).is_equal(1)
	if rows.size() == 1:
		_expect_row_picture(rows[0]["row"], colour, "picker row")


func test_d1_every_row_shows_the_picture_of_its_own_save() -> void:
	Slots.write_slot(_dir, "older.json", "Older", Slots.OLDER)
	Slots.write_slot(_dir, "newer.json", "Newer", Slots.NEWER)
	Pictures.write_picture(_dir, "older.json", Color(0.8, 0.2, 0.2))
	Pictures.write_picture(_dir, "newer.json", Color(0.2, 0.2, 0.8))
	if not await _m.open(self, _dir):
		return
	await _m.open_list()
	var rows: Array[SaveRow] = _m.list_rows()
	assert_int(rows.size()).is_equal(2)
	if rows.size() != 2:
		return
	_expect_row_picture(rows[0], Color(0.2, 0.2, 0.8), "the newer row")
	_expect_row_picture(rows[1], Color(0.8, 0.2, 0.2), "the older row")


func test_d1_the_autosave_row_shows_its_picture() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.rename("Work")
	if not await _m.autosave_now():
		return
	await _m.open_list()
	var rows: Array[SaveRow] = _m.list_rows()
	assert_int(rows.size()).is_equal(1)
	if rows.size() == 1:
		_expect_row_picture(rows[0], _source.colour, "autosave row")


# --- D3: the placeholder --------------------------------------------------------------------


func test_d3_a_save_without_a_picture_shows_the_placeholder_in_list_and_picker() -> void:
	Slots.write_slot(_dir, PLAIN, "Plain")
	if not await _m.open(self, _dir):
		return
	await _m.open_list()
	var rows: Array[SaveRow] = _m.list_rows()
	assert_int(rows.size()).is_equal(1)
	if rows.size() == 1:
		_expect_row_placeholder(rows[0], "list row")
	await _m.esc()
	await _m.esc()
	if not await _m.open_picker():
		return
	var choices: Array[Dictionary] = _m.picker_rows()
	assert_int(choices.size()).is_equal(1)
	if choices.size() == 1:
		_expect_row_placeholder(choices[0]["row"], "picker row")


func test_d3_damaged_saves_and_pictures_show_the_placeholder_and_the_good_save_loads() -> void:
	Slots.write_slot(_dir, PLAIN, "Plain")
	SaveFixtures.write_text(_dir.path_join("plain.png"), "no picture")
	Slots.write_damaged(_dir, "damaged.json")
	if not await _m.open(self, _dir):
		return
	await _m.open_list()
	assert_int(_m.list_rows().size()).is_equal(2)
	for row: SaveRow in _m.list_rows():
		_expect_row_placeholder(row, row.get_file_name())
	if not await _m.press_load("Plain"):
		return
	if _m.dialog_open():
		await _m.answer("save.load.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Plain")


# --- the SavePicture itself -----------------------------------------------------------------


func test_d1_the_picture_is_128x72_and_takes_no_focus_and_no_mouse_wheel() -> void:
	Slots.write_slot(_dir, PLAIN, "Plain")
	Pictures.write_picture(_dir, PLAIN, Color(0.2, 0.6, 0.2))
	if not await _m.open(self, _dir):
		return
	await _m.open_list()
	var rows: Array[SaveRow] = _m.list_rows()
	if rows.size() != 1:
		assert_int(rows.size()).is_equal(1)
		return
	var picture: Control = Pictures.picture_node(rows[0])
	if picture == null:
		return
	assert_vector(picture.size).is_equal(Vector2(128.0, 72.0))
	var controls: Array[Node] = picture.find_children("*", "Control", true, false)
	controls.append(picture)
	for node: Node in controls:
		var control: Control = node as Control
		assert_int(control.focus_mode).is_equal(Control.FOCUS_NONE)
		assert_int(control.mouse_filter).is_not_equal(Control.MOUSE_FILTER_STOP)


func test_d3_show_picture_shows_the_image_and_null_shows_the_placeholder() -> void:
	var exists: bool = ResourceLoader.exists(Pictures.PICTURE_SCENE)
	assert_bool(exists).override_failure_message("save_picture.tscn is missing").is_true()
	if not exists:
		return
	var picture: Control = (load(Pictures.PICTURE_SCENE) as PackedScene).instantiate() as Control
	add_child(picture)
	auto_free(picture)
	var colour: Color = Color(0.8, 0.6, 0.2)
	picture.call("show_picture", Pictures.colour_image(colour, Pictures.SIZE))
	Pictures.expect_image(Pictures.shown_image(picture), colour, "show_picture")
	picture.call("show_picture", null)
	assert_object(Pictures.shown_image(picture)).is_null()


func test_d3_the_placeholder_has_a_style_in_the_menu_theme() -> void:
	var theme: Theme = load("res://ui/theme/menu_theme.tres") as Theme
	assert_bool(theme.has_stylebox("panel", "SavePicturePanel")).is_true()
	assert_str(str(theme.get_type_variation_base("SavePicturePanel"))).is_equal("PanelContainer")
