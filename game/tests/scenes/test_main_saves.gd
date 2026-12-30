# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214 in the real main scene: the Esc order (A1), what a load leaves behind (A7), the item
## catalog (A14) and a game start that touches no save folder.
## #241: the Esc order with the slot picker and the blocked room (F13), and opening it (F14).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Rig := preload("res://tests/helpers/placement_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Browser := preload("res://tests/helpers/item_browser_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const AutosaveRig := preload("res://tests/helpers/autosave_rig.gd")

const STONE := "a0000001"
## RoomCorner.CAMERA_ELEVATION_DEG, the elevation of the default front view.
const HOME_ELEVATION_DEG := 5.0

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("main_saves_lang")
	_dir = SaveFixtures.make_dir("main_saves")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func _controls() -> Control:
	return _m.main.get_node("Hud/TankControls") as Control


func _add_stone() -> void:
	Rig.add_item(_m.s.model, STONE, Rig.STONE, 0.0, 0.0)
	await _m.frames()


func _select_stone() -> void:
	_m.s.click(_m.s.screen_of_item(STONE))
	await _m.frames()
	assert_str(_m.s.selected_uid()).is_equal(STONE)


func _assert_esc_opens_the_menu() -> void:
	await _m.esc()
	assert_bool(_m.menu_open()).override_failure_message("the last Esc opens the menu").is_true()


func test_214_the_game_start_creates_no_save_folder() -> void:
	var folder: String = _dir.path_join("never_made")
	if not await _m.open(self, folder):
		return
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()


# --- A1: Esc --------------------------------------------------------------------------------


func test_a01_esc_with_nothing_to_step_back_opens_the_menu_and_esc_closes_it() -> void:
	if not await _m.open(self, _dir):
		return
	await _assert_esc_opens_the_menu()
	await _m.esc()
	assert_bool(_m.menu_open()).is_false()


func test_a01_an_echo_of_esc_does_not_open_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	var event: InputEventKey = Ui.key_event(KEY_ESCAPE, true)
	event.echo = true
	_m.s.viewport.push_input(event)
	await _m.frames()
	assert_bool(_m.menu_open()).is_false()


func test_a01_esc_in_a_focused_text_field_does_not_open_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	var field: LineEdit = LineEdit.new()
	_m.main.get_node("Hud").add_child(field)
	field.grab_focus()
	await _m.esc()
	assert_bool(_m.menu_open()).is_false()


func test_a01_each_esc_in_the_menu_goes_one_step_back() -> void:
	if not await _m.open(self, _dir):
		return
	Slots.write_slot(_dir, "other.json", "Other")
	await _m.open_list()
	await _m.press_delete("Other")
	assert_bool(_m.dialog_open()).is_true()
	await _m.esc()
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.list_open()).is_true()
	await _m.esc()
	assert_bool(_m.list_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	await _m.choose("settings.open_button")
	await _m.esc()
	assert_bool(_m.is_shown("SettingsScreen")).is_false()
	assert_bool(_m.menu_open()).is_true()
	await _m.esc()
	assert_bool(_m.menu_open()).is_false()


func test_a01_esc_closes_the_tank_dialog_and_the_panel_before_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _add_stone()
	await Ui.open_chooser(self, _controls())
	Ui.card(_controls(), &"tank_large_1").pressed.emit()
	await _m.frames()
	assert_bool(Ui.dialog_open(_controls())).is_true()
	await _m.esc()
	assert_bool(Ui.dialog_open(_controls())).is_false()
	assert_bool(_m.menu_open()).is_false()
	await _m.esc()
	assert_bool(Ui.is_open(_controls())).is_false()
	assert_bool(_m.menu_open()).is_false()
	await _assert_esc_opens_the_menu()


func test_a01_esc_in_the_item_search_field_closes_the_panel_before_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await Browser.press_open(self, _controls())
	var search: LineEdit = _controls().find_child("SearchField", true, false) as LineEdit
	search.grab_focus()
	await _m.esc()
	assert_bool(Browser.is_open(_controls())).is_false()
	assert_bool(_m.menu_open()).is_false()


func test_a01_esc_clears_a_picked_item_before_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await Browser.press_open(self, _controls())
	Browser.click_card(_controls(), Rig.STONE)
	await _m.frames()
	_controls().call("close_panels")
	await _m.frames()
	get_viewport().gui_release_focus()
	assert_str(_m.s.picked_id()).is_equal(String(Rig.STONE))
	await _m.esc()
	assert_str(_m.s.picked_id()).is_equal("")
	assert_bool(_m.menu_open()).is_false()
	await _assert_esc_opens_the_menu()


func test_a01_esc_clears_the_selection_before_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _add_stone()
	await _select_stone()
	await _m.esc()
	assert_str(_m.s.selected_uid()).is_equal("")
	assert_bool(_m.menu_open()).is_false()
	await _assert_esc_opens_the_menu()


func test_a01_esc_ends_a_rotate_hold_before_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _add_stone()
	await _select_stone()
	_m.s.key(KEY_PERIOD, true)
	assert_bool(_m.s.holding()).is_true()
	await _m.esc()
	_m.s.key(KEY_PERIOD, false)
	assert_bool(_m.s.holding()).is_false()
	assert_bool(_m.menu_open()).is_false()


func test_a01_esc_ends_an_item_drag_before_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _add_stone()
	await _select_stone()
	var at: Vector2 = _m.s.screen_of_item(STONE)
	_m.s.press(at)
	_m.s.move(at + Vector2(60.0, 0.0))
	assert_bool(_m.s.dragging()).is_true()
	await _m.esc()
	assert_bool(_m.s.dragging()).is_false()
	assert_bool(_m.menu_open()).is_false()
	_m.s.release(at + Vector2(60.0, 0.0))


## ADR 0008 Amendment 3 rule 19: a camera drag has no Esc step of its own.
func test_a01_esc_during_a_camera_drag_opens_the_menu_and_ends_the_drag() -> void:
	if not await _m.open(self, _dir):
		return
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.button_mask = MOUSE_BUTTON_MASK_RIGHT
	press.pressed = true
	press.position = _m.s.screen_of(0.0, 0.0)
	press.global_position = press.position
	_m.s.viewport.push_input(press)
	assert_bool(_m.s.camera.call("is_dragging")).is_true()
	await _assert_esc_opens_the_menu()
	_m.s.camera.call("step", 0.0)
	assert_bool(_m.s.camera.call("is_dragging")).is_false()


# --- A7: after a load -------------------------------------------------------------------------


func test_a07_a_load_shows_the_front_view_with_no_selection_or_panel() -> void:
	Slots.write_slot(_dir, "other.json", "Other")
	if not await _m.open(self, _dir):
		return
	await _add_stone()
	await _select_stone()
	await Browser.press_open(self, _controls())
	_m.s.camera.call("set_orbit", 60.0, 40.0, true)
	_m.s.camera.call("set_target_distance_m", 0.5, true)
	await _m.open_list()
	await _m.press_load("Other")
	# The added stone is not a command, but the content differs from the start, so it asks.
	await _m.answer("save.load.confirm")
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Other")
	assert_bool(_m.menu_open()).is_false()
	assert_str(_m.s.selected_uid()).is_equal("")
	assert_str(_m.s.picked_id()).is_equal("")
	assert_bool(Browser.is_open(_controls())).is_false()
	var camera: Node = _m.s.camera
	assert_float(camera.call("get_azimuth_deg")).is_equal_approx(0.0, 0.01)
	assert_float(camera.call("get_target_elevation_deg")).is_equal_approx(HOME_ELEVATION_DEG, 0.01)
	assert_float(camera.call("get_target_distance_m")).is_equal_approx(
		camera.call("get_default_distance_m"), 0.001
	)
	assert_bool(_m.s.history.can_undo()).is_false()
	assert_bool(_m.s.history.can_redo()).is_false()


# --- A14: the item catalog --------------------------------------------------------------------


func test_a14_the_list_loads_no_catalog_and_a_load_with_items_loads_it_once() -> void:
	var model: AquariumModel = Slots.model("Stones")
	Rig.add_item(model, STONE, Rig.STONE, 0.0, 0.0)
	assert_int(Slots.store().save(model, _dir.path_join("stones.json")).kind).is_equal(
		SaveResult.Kind.OK
	)
	if not await _m.open(self, _dir):
		return
	var source: ItemCatalogSource = _m.main.call("get_item_source") as ItemCatalogSource
	await _m.open_list()
	assert_int(_m.rows().size()).is_equal(1)
	assert_int(source.get_load_count()).is_equal(0)
	await _m.press_load("Stones")
	assert_int(_m.s.model.get_item_count()).is_equal(1)
	assert_int(source.get_load_count()).is_equal(1)
	await _m.open_list()
	await _m.press_load("Stones")
	assert_int(source.get_load_count()).is_equal(1)


# --- #241 F13: the picker -----------------------------------------------------------------------


func test_f13_one_esc_is_one_step_back_from_the_replace_question() -> void:
	Slots.write_slot(_dir, "other.json", "Other")
	if not await _m.open(self, _dir):
		return
	if not await _m.open_picker() or not await _m.choose_slot("Other"):
		return
	assert_bool(_m.dialog_open()).is_true()
	await _m.esc()
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_true()
	await _m.esc()
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_object(_m.menu_entry("menu.game.resume")).is_not_null()
	await _m.esc()
	assert_bool(_m.menu_open()).is_false()
	await _m.open_menu()
	assert_bool(_m.picker_open()).is_false()


func test_f13_while_the_picker_is_open_the_room_takes_no_input() -> void:
	if not await _m.open(self, _dir):
		return
	await _add_stone()
	await _m.rename("Changed")
	var at: Vector2 = _m.s.screen_of_item(STONE)
	if not await _m.open_picker("menu.game.save"):
		return
	assert_bool(WorldInput.is_blocked(get_tree())).is_true()
	assert_object(_m.menu_entry("menu.game.resume")).is_null()
	var azimuth: float = _m.s.camera.call("get_target_azimuth_deg")
	var distance: float = _m.s.camera.call("get_target_distance_m")
	# A click that would hit a button of the picker proves nothing about the room.
	var on_button: bool = false
	for node: Node in _m.picker().find_children("*", "Button", true, false):
		var button: Button = node as Button
		on_button = on_button or button.get_global_rect().has_point(at)
	if not on_button:
		_m.s.click(at)
		await _m.frames()
	assert_str(_m.s.selected_uid()).is_equal("")
	assert_bool(_m.picker_open()).is_true()
	get_viewport().gui_release_focus()
	_m.s.tap(KEY_LEFT)
	_m.s.tap(KEY_DELETE)
	_m.s.tap(KEY_Z, KEY_MASK_CTRL)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(40.0, 300.0)
	wheel.global_position = wheel.position
	_m.s.viewport.push_input(wheel)
	await _m.frames()
	assert_int(_m.s.model.get_item_count()).is_equal(1)
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")
	assert_float(_m.s.camera.call("get_target_azimuth_deg")).is_equal_approx(azimuth, 0.001)
	assert_float(_m.s.camera.call("get_target_distance_m")).is_equal_approx(distance, 0.001)


# --- #241 F14: opening the picker ---------------------------------------------------------------


func test_f14_opening_the_picker_writes_no_file_and_loads_no_catalog() -> void:
	var model: AquariumModel = Slots.model("Stones")
	Rig.add_item(model, STONE, Rig.STONE, 0.0, 0.0)
	assert_int(Slots.store().save(model, _dir.path_join("stones.json")).kind).is_equal(
		SaveResult.Kind.OK
	)
	Slots.write_slot(_dir, "autosave.json", "Recovered")
	AutosaveRig.write_link(_dir, "stones.json")
	Slots.write_damaged(_dir, "damaged.json")
	Slots.write_newer(_dir, "newer.json")
	var names: PackedStringArray = SaveFixtures.listing(_dir)
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _m.open(self, _dir):
		return
	var source: ItemCatalogSource = _m.main.call("get_item_source") as ItemCatalogSource
	for key: String in ["menu.game.save", "menu.game.save_as"]:
		if not await _m.open_picker(key):
			return
		assert_int(_m.picker_rows().size()).is_equal(3)
		await _m.picker_cancel()
	assert_int(source.get_load_count()).is_equal(0)
	assert_array(Array(SaveFixtures.listing(_dir))).is_equal(Array(names))
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_f14_opening_the_picker_creates_no_save_folder() -> void:
	var folder: String = _dir.path_join("never_made")
	if not await _m.open(self, folder):
		return
	if not await _m.open_picker("menu.game.save"):
		return
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()
