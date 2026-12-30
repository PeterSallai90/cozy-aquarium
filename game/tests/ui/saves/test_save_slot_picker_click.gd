extends GdUnitTestSuite
## #241: the list scrolls a focused row into view, but not under a pointer press: a button that
## moved before the release would lose the click.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_picker_click")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)


func _mouse(position: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.position = get_tree().root.get_final_transform() * position
	event.global_position = event.position
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _m.frames()


## A real pointer moves a little while its button is down, and a button looks at that to decide
## whether it is still under the pointer.
func _move(position: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = get_tree().root.get_final_transform() * position
	event.global_position = event.position
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _m.frames()


func test_a_click_on_a_partly_visible_row_is_not_lost() -> void:
	for index: int in 12:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "Tank %d" % index)
	if not await _m.open(self, _dir) or not await _m.open_picker():
		return
	var scroll: ScrollContainer = _m.picker().find_children("*", "ScrollContainer", true, false)[0]
	var view: Rect2 = scroll.get_global_rect()
	# The top of the fourth row is cut off, its button is not: scrolling to the whole row would
	# move the button down, away from a pointer near its upper edge.
	var entry: Dictionary = _m.picker_rows()[3]
	var row: Control = entry["row"]
	var button: Button = entry["choose"]
	scroll.scroll_vertical = int(row.position.y) + 10
	await _m.frames()
	assert_bool(view.encloses(button.get_global_rect())).is_true()
	assert_bool(view.encloses(row.get_global_rect())).is_false()
	var at: Vector2 = button.get_global_rect().position + Vector2(20.0, 3.0)
	await _mouse(at, true)
	await _move(at + Vector2(1.0, 0.0))
	await _mouse(at, false)
	assert_bool(_m.dialog_open()).override_failure_message("the click was lost").is_true()
