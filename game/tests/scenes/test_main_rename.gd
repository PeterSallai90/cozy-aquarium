extends GdUnitTestSuite
## #69 in the real main scene (owner: developer): A3 with real save files, U2 (the keys belong to
## the field), U6 (round trip), the Esc order field, panel, menu (F3a), a drag taking Esc first and
## the menu closing the field (F3). Every save goes to a test folder.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Rig := preload("res://tests/helpers/placement_rig.gd")
const Ren := preload("res://tests/helpers/rename_rig.gd")
const Names := preload("res://tests/helpers/name_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const ModelState := preload("res://tests/helpers/model_state.gd")
const RenameCommand := preload("res://tests/helpers/commands/rename_command.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const STONE := "a0000001"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("main_rename_lang")
	_dir = SaveFixtures.make_dir("main_rename")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## A rename rig on the controls of main, with one fish in the tank and the panel open.
func _rename_on(subject: String) -> Ren:
	if not await _m.open(self, _dir):
		return null
	if _m.s.model.get_fish(Ren.FISH) == null:
		_m.s.model.apply_insert_fish(Factory.fish(Ren.FISH, &"neon_tetra"), 0)
	var rig: Ren = Ren.new()
	rig.suite = self
	rig.subject = subject
	rig.model = _m.s.model
	rig.history = _m.s.history
	rig.controls = _m.main.get_node("Hud/TankControls") as Control
	await rig.show_subject()
	if rig.rename_button() == null:
		Names.fail("%s: the panel has no RenameButton" % subject)
		return null
	return rig


func _confirm(rig: Ren, text: String) -> bool:
	if not await rig.start():
		return false
	await rig.confirm_text(text)
	return true


func test_a03_a_rename_is_one_history_step_and_touches_no_file() -> void:
	var rig: Ren = await _rename_on(Ren.TANK_SUBJECT)
	if rig == null:
		return
	var session: AquariumSession = _m.main.call("get_session")
	assert_bool(session.save().is_ok()).is_true()
	var own: String = session.get_own_slot()
	var files: Dictionary = Slots.snapshot(_dir)
	assert_bool(session.is_unsaved()).is_false()
	var steps: int = rig.history.get_undo_count()
	if not await _confirm(rig, "Blue lagoon"):
		return
	assert_int(rig.history.get_undo_count()).is_equal(steps + 1)
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
	assert_bool(session.is_unsaved()).is_true()
	rig.history.undo()
	assert_bool(session.is_unsaved()).is_false()
	rig.history.redo()
	assert_bool(session.save().is_ok()).is_true()
	assert_str(session.get_own_slot()).is_equal(own)
	assert_array(Slots.snapshot(_dir).keys()).is_equal(files.keys())
	var text: String = SaveFixtures.read_bytes(_dir.path_join(own)).get_string_from_utf8()
	assert_str(text).contains("Blue lagoon")


func test_u06_named_fish_and_aquarium_come_back_from_a_save() -> void:
	var rig: Ren = await _rename_on(Ren.TANK_SUBJECT)
	if rig == null or not await _confirm(rig, "Kék öböl"):
		return
	await Ui.open_details(self, rig.controls)
	rig.subject = Ren.FISH_SUBJECT
	await rig.show_subject()
	if not await _confirm(rig, "Nemo " + Names.chr_of(0x9B5A)):
		return
	var session: AquariumSession = _m.main.call("get_session")
	assert_bool(session.save().is_ok()).is_true()
	var saved: Dictionary = ModelState.snapshot_8bit(rig.model)
	rig.model.apply_set_name("scrambled")
	rig.set_stored("scrambled")
	assert_bool(session.load_slot(session.get_own_slot()).is_ok()).is_true()
	await _m.frames()
	assert_str(rig.model.get_aquarium_name()).is_equal("Kék öböl")
	assert_str(rig.stored()).is_equal("Nemo " + Names.chr_of(0x9B5A))
	assert_array(ModelState.snapshot_8bit(rig.model)["fish"]).is_equal(saved["fish"])


func test_f03a_escape_goes_field_then_panel_then_menu() -> void:
	var rig: Ren = await _rename_on(Ren.TANK_SUBJECT)
	if rig == null or not await rig.start():
		return
	await _m.esc()
	assert_bool(rig.is_field_open()).is_false()
	assert_bool(rig.is_panel_open()).is_true()
	assert_bool(_m.menu_open()).is_false()
	await _m.esc()
	assert_bool(rig.is_panel_open()).is_false()
	assert_bool(_m.menu_open()).is_false()
	await _m.esc()
	assert_bool(_m.menu_open()).is_true()


func test_f03a_a_running_drag_takes_escape_before_the_field() -> void:
	var rig: Ren = await _rename_on(Ren.FISH_SUBJECT)
	if rig == null:
		return
	Rig.add_item(rig.model, STONE, Rig.STONE, 0.0, 0.0)
	await _m.frames()
	if not await rig.start():
		return
	rig.done().grab_focus()
	var at: Vector2 = _m.s.screen_of_item(STONE)
	_m.s.press(at)
	_m.s.move(at + Vector2(40, 0))
	await _m.frames()
	assert_bool(_m.s.dragging()).override_failure_message("no drag started").is_true()
	await _m.esc()
	assert_bool(_m.s.dragging()).is_false()
	assert_bool(rig.is_field_open()).is_true()
	_m.s.release(at + Vector2(40, 0))
	await _m.frames()
	await _m.esc()
	assert_bool(rig.is_field_open()).is_false()
	assert_bool(rig.is_panel_open()).is_true()


func test_f03_opening_the_menu_drops_the_typed_text() -> void:
	var rig: Ren = await _rename_on(Ren.TANK_SUBJECT)
	if rig == null or not await rig.start():
		return
	await rig.type("Half typed")
	await _m.open_menu()
	await _m.esc()
	assert_bool(_m.menu_open()).is_false()
	assert_bool(rig.is_field_open()).is_false()
	assert_str(rig.stored()).is_equal("")
	await rig.show_subject()
	assert_bool(rig.is_field_open()).is_false()


func test_u02_keys_in_the_field_act_only_on_the_text() -> void:
	var rig: Ren = await _rename_on(Ren.TANK_SUBJECT)
	if rig == null:
		return
	Rig.add_item(rig.model, STONE, Rig.STONE, 0.0, 0.0)
	await _m.frames()
	_m.s.click(_m.s.screen_of_item(STONE))
	await _m.frames()
	rig.history.execute(RenameCommand.new(rig.model, "Old"))
	await _m.frames()
	if not await rig.start():
		return
	var camera: Transform3D = _m.s.camera.global_transform
	var model: Dictionary = ModelState.snapshot(rig.model)
	var steps: int = rig.history.get_undo_count()
	rig.field().deselect()
	rig.field().caret_column = 3
	await rig.type("qerf")
	assert_str(rig.field().text).is_equal("Oldqerf")
	for keycode: Key in [KEY_LEFT, KEY_DELETE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		await rig.key(keycode)
	assert_str(rig.field().text).is_equal("Oldqer")
	# Ctrl+Z goes back to the opened text and no further, Ctrl+Y forward to the typed one.
	var undone: Array[String] = []
	for press: int in 10:
		await rig.key(KEY_Z, true)
		undone.append(rig.field().text)
	var message: String = "Ctrl+Z gave %s" % [undone]
	assert_str(undone[0]).override_failure_message(message).is_not_equal("Oldqer")
	assert_str(undone[-1]).override_failure_message(message).is_equal("Old")
	var reached: int = undone.find("Old")
	if reached >= 0:
		for text: String in undone.slice(reached):
			assert_str(text).override_failure_message(message).is_equal("Old")
	for press: int in 10:
		await rig.key(KEY_Y, true)
	assert_str(rig.field().text).is_equal("Oldqer")
	for frame: int in 10:
		await get_tree().process_frame
	assert_bool(rig.is_field_open()).is_true()
	assert_that(_m.s.camera.global_transform).is_equal(camera)
	assert_dict(ModelState.snapshot(rig.model)).is_equal(model)
	assert_int(rig.history.get_undo_count()).is_equal(steps)
