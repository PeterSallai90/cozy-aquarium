extends GdUnitTestSuite
## #241: the focus can go to a row that was only just made (after the list was rebuilt), and the
## list scrolls to it although the row had no place yet.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_picker_scroll")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)


func test_a_far_row_is_in_view_when_focused_right_after_a_rebuild() -> void:
	for index: int in 30:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %d" % index)
	if not await _m.open(self, _dir) or not await _m.open_picker():
		return
	var picker: SaveSlotPicker = _m.picker() as SaveSlotPicker
	var used: AquariumSession = _m.session() as AquariumSession
	picker.show_slots(used.list_slots(), "")
	picker.focus_slot("slot_%08x.json" % 25)
	await _m.frames()
	var scroll: ScrollContainer = picker.find_children("*", "ScrollContainer", true, false)[0]
	var focused: Control = _m.focus_owner()
	assert_bool(picker.is_ancestor_of(focused)).is_true()
	assert_bool(scroll.get_global_rect().grow(1.0).encloses(focused.get_global_rect())).is_true()
