# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214: the in-game menu in the real main scene (A1 entries and blocking, A2, A3, A12).
## #241: "Save as…" replaced "Save a copy" (F1), and the first Save goes through the picker.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Rig := preload("res://tests/helpers/placement_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const ENTRIES: Array[String] = [
	"menu.game.resume",
	"menu.game.save",
	"menu.game.save_as",
	"menu.game.load",
	"settings.open_button",
]

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("game_menu_lang")
	_dir = SaveFixtures.make_dir("game_menu")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func test_a01_the_menu_button_opens_the_menu_with_its_five_entries() -> void:
	if not await _m.open(self, _dir):
		return
	assert_bool(_m.menu_open()).is_false()
	assert_str(Menu.shown(_m.menu_button())).is_equal(Menu.translated("menu.game.open_button"))
	assert_int(_m.menu.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	await _m.open_menu()
	assert_bool(_m.menu_open()).is_true()
	assert_bool(WorldInput.is_blocked(get_tree())).is_true()
	for key: String in ENTRIES:
		assert_object(_m.menu_entry(key)).override_failure_message(key).is_not_null()


func test_f01_the_menu_offers_save_and_save_as_and_no_save_a_copy() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	var save_as: Button = _m.menu_entry("menu.game.save_as")
	assert_object(_m.menu_entry("menu.game.save")).is_not_null()
	assert_object(save_as).override_failure_message("no Save as… entry").is_not_null()
	if save_as != null:
		assert_str(Menu.shown(save_as)).is_equal("Save as…")
	for text: String in Menu.texts(_m.overlay()):
		assert_str(text).is_not_equal("Save a copy")
		assert_str(text).is_not_equal("menu.game.save_copy")


func test_a01_resume_closes_the_menu_and_frees_the_room() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	await _m.choose("menu.game.resume")
	assert_bool(_m.menu_open()).is_false()
	assert_bool(WorldInput.is_blocked(get_tree())).is_false()


func test_a01_closing_the_list_returns_to_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_list()
	assert_bool(_m.list_open()).is_true()
	var close: Array[Button] = Menu.buttons(_m.save_list(), "save.list.close")
	await _m.press(close[0] if not close.is_empty() else null, "list Close")
	assert_bool(_m.list_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_object(_m.menu_entry("menu.game.resume")).is_not_null()


func test_a01_closing_the_settings_returns_to_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	await _m.choose("settings.open_button")
	assert_bool(_m.is_shown("SettingsScreen")).is_true()
	await _m.press(_m.settings_screen().find_child("Close", true, false), "settings Close")
	assert_bool(_m.is_shown("SettingsScreen")).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_object(_m.menu_entry("menu.game.resume")).is_not_null()


func test_a01_opening_the_menu_by_its_button_closes_the_open_panel() -> void:
	if not await _m.open(self, _dir):
		return
	var controls: Node = _m.main.get_node("Hud/TankControls")
	var details_button: Button = controls.find_child("TankDetailsButton", true, false) as Button
	details_button.pressed.emit()
	await _m.frames()
	assert_bool((controls.find_child("TankDetails", true, false) as Control).visible).is_true()
	await _m.open_menu()
	assert_bool((controls.find_child("TankDetails", true, false) as Control).visible).is_false()


func test_a01_while_the_menu_is_open_the_room_takes_no_input() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	var column: Rect2 = _m.menu_entry("menu.game.resume").get_global_rect()
	await _m.choose("menu.game.resume")
	# Beside the menu page, so that the click meets the dimmer and no button.
	var x: float = _free_x_beside(column)
	Rig.add_item(_m.s.model, "a0000001", Rig.STONE, x, 0.0)
	await _m.frames()
	var at: Vector2 = _m.s.screen_of_item("a0000001")
	await _m.open_menu()
	var azimuth: float = _m.s.camera.call("get_target_azimuth_deg")
	var distance: float = _m.s.camera.call("get_target_distance_m")
	var items: int = _m.s.model.get_item_count()
	_m.s.click(at)
	await _m.frames()
	assert_str(_m.s.selected_uid()).is_equal("")
	assert_object(_m.menu_entry("menu.game.resume")).is_not_null()
	await _m.choose("menu.game.resume")
	_m.s.click(at)
	await _m.frames()
	assert_str(_m.s.selected_uid()).is_equal("a0000001")
	await _m.open_menu()
	# Without a focus owner the keys are not used up by the GUI.
	get_viewport().gui_release_focus()
	_m.s.tap(KEY_LEFT)
	_m.s.tap(KEY_DELETE)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = at
	wheel.global_position = at
	_m.s.viewport.push_input(wheel)
	await _m.frames()
	assert_int(_m.s.model.get_item_count()).is_equal(items)
	assert_float(_m.s.camera.call("get_target_azimuth_deg")).is_equal_approx(azimuth, 0.001)
	assert_float(_m.s.camera.call("get_target_distance_m")).is_equal_approx(distance, 0.001)


## A tank x whose ground point is left or right of the menu page and under no HUD control.
func _free_x_beside(column: Rect2) -> float:
	for x: float in [-0.2, 0.2, -0.22, 0.22, -0.18, 0.18, -0.25, 0.25]:
		var at: Vector2 = _m.s.screen_of(x, 0.0)
		var beside: bool = at.x < column.position.x - 40.0 or at.x > column.end.x + 40.0
		if beside and not WorldInput.is_over_stop_control(get_viewport(), at):
			return x
	assert_bool(false).override_failure_message("no free spot beside the menu").is_true()
	return 0.0


func test_a01_the_undo_shortcut_does_nothing_behind_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.rename("Changed")
	await _m.open_menu()
	_m.s.tap(KEY_Z, KEY_MASK_CTRL)
	await _m.frames()
	assert_str(_m.s.model.get_aquarium_name()).is_equal("Changed")


func test_a01_the_fish_keep_swimming_behind_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	_m.s.model.apply_insert_fish(Factory.fish("f0000001", &"neon_tetra"), 0)
	await _m.frames()
	await _m.open_menu()
	var fish: Node3D = _m.main.get_node("RoomCorner/Fish").call("get_fish_node", "f0000001")
	var start: Vector3 = fish.global_position
	for frame: int in 60:
		await get_tree().process_frame
	assert_bool(get_tree().paused).is_false()
	assert_bool(fish.global_position.is_equal_approx(start)).is_false()


func test_a01_tab_stays_inside_the_menu() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	for index: int in 12:
		_m.s.tap(KEY_TAB)
		await get_tree().process_frame
		var focused: Control = get_viewport().gui_get_focus_owner()
		var inside: bool = focused != null and _m.overlay().is_ancestor_of(focused)
		assert_bool(inside).override_failure_message("focus on %s" % focused).is_true()
		if not inside:
			return


func test_a02_the_first_save_writes_a_new_slot_and_shows_a_saved_note() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.rename("Mine")
	await _m.open_menu()
	assert_bool(_m.shows("save.status.saved")).is_false()
	if not await _m.first_save():
		return
	assert_int(_m.files().size()).is_equal(1)
	assert_str(_m.stored_name(_m.files()[0])).is_equal("Mine")
	assert_bool(_m.notice_shows("save.status.saved")).is_true()
	assert_bool(_m.menu_open()).is_true()
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_int(_m.part("SaveNotice").mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_a03_save_overwrites_and_save_as_adds_a_slot_that_later_saves_use() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.rename("One")
	await _m.open_menu()
	if not await _m.first_save():
		return
	var first: Array[String] = _m.files()
	await _m.choose("menu.game.save")
	assert_array(_m.files()).is_equal(first)
	if not await _m.open_picker() or not await _m.choose_new():
		return
	var copies: Array[String] = _m.new_files(first)
	assert_int(copies.size()).is_equal(1)
	if copies.size() != 1:
		return
	await _m.choose("menu.game.resume")
	await _m.rename("Two")
	await _m.open_menu()
	await _m.choose("menu.game.save")
	assert_int(_m.files().size()).is_equal(2)
	assert_str(_m.stored_name(copies[0])).is_equal("Two")
	assert_str(_m.stored_name(first[0])).is_equal("One")


func test_a12_a_failed_save_tells_the_player_until_the_menu_closes() -> void:
	if not await _m.open(self, _dir):
		return
	await _m.open_menu()
	if not await _m.first_save():
		return
	if _m.files().size() != 1:
		assert_int(_m.files().size()).is_equal(1)
		return
	_m.block_write(_m.files()[0])
	await _m.choose("menu.game.save")
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_m.shows("save.status.saved")).is_false()
	for frame: int in 30:
		await get_tree().process_frame
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	await _m.choose("menu.game.resume")
	await _m.open_menu()
	assert_bool(_m.shows("save.error.write_failed")).is_false()
