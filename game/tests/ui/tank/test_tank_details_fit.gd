extends GdUnitTestSuite
## #69 A1 and A2 (owner: tester): in the default 1152 x 648 window every control of Tank details
## stays inside the window and the panel, with the name field closed and open, in English and
## Hungarian, with a full tank, for the default label and the longest names.

const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const WINDOW := Vector2i(1152, 648)
const EDGE: float = 0.5
const SETTLE_FRAMES: int = 6
## The default label, the widest name of 40 characters and a longer loaded one.
const NAMES: Array[String] = [
	"",
	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
	"A very long loaded name\nwith a second line, far over the forty character limit",
]

var _saved_locale: String = ""
var _language_state: Dictionary = {}


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("tank_details_fit")
	TranslationServer.set_locale("en")


func after_test() -> void:
	Ui.end_language_isolation(_language_state, _saved_locale)


## TankControls on `model` with Tank details open in a 1152 x 648 SubViewport.
func _open(locale: String, model: AquariumModel) -> Control:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = WINDOW
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(auto_free(viewport))
	var holder: Node = Node.new()
	viewport.add_child(holder)
	var controls: Control = await Fp.open_controls(holder, model)
	auto_free(controls)
	if locale != "en":
		await Ui.set_language(self, locale)
	await Ui.open_details(self, controls)
	await Fp.frames(self, SETTLE_FRAMES)
	return controls


func _check(label: String, details: Control, parts: Array[String]) -> void:
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(WINDOW)).grow(EDGE)
	var panel_rect: Rect2 = details.get_global_rect()
	(
		assert_bool(screen.encloses(panel_rect))
		. override_failure_message("%s: the panel %s leaves the window" % [label, panel_rect])
		. is_true()
	)
	var outside: Array[String] = []
	for part_name: String in parts:
		var part: Control = details.find_child(part_name, true, false) as Control
		if part == null or not part.is_visible_in_tree():
			outside.append("%s is missing or hidden" % part_name)
		elif not panel_rect.grow(EDGE).encloses(part.get_global_rect()):
			outside.append("%s %s" % [part_name, part.get_global_rect()])
	(
		assert_array(outside)
		. override_failure_message("%s: outside the panel %s: %s" % [label, panel_rect, outside])
		. is_empty()
	)


func _check_names(locale: String) -> void:
	var model: AquariumModel = Fp.model_with_tank()
	for index: int in 10:
		model.apply_insert_fish(Factory.fish("f000000%d" % index, &"angelfish"), index)
	var controls: Control = await _open(locale, model)
	var details: Control = Ui.details(controls)
	for stored: String in NAMES:
		var label: String = "%s name of %d" % [locale, stored.length()]
		model.apply_set_name(stored)
		await Fp.frames(self, SETTLE_FRAMES)
		_check(
			label + " closed", details, ["AquariumNameLabel", "RenameButton", "Rows", "CloseButton"]
		)
		var rename: Button = details.find_child("RenameButton", true, false) as Button
		await Fp.click(self, rename)
		await Fp.frames(self, SETTLE_FRAMES)
		_check(
			label + " open",
			details,
			["NameField", "DoneButton", "CancelButton", "Rows", "CloseButton"]
		)
		var cancel: Button = details.find_child("CancelButton", true, false) as Button
		await Fp.click(self, cancel)


func test_69_a1_a2_tank_details_fits_the_window_closed_and_open_in_english() -> void:
	await _check_names("en")


func test_69_a1_a2_tank_details_fits_the_window_closed_and_open_in_hungarian() -> void:
	await _check_names("hu")
