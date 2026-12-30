extends GdUnitTestSuite
## #165 regression (owner: tester, tidied in #164 part b): in the default 1152 x 648 window the
## whole fish panel, the Close button included, stays inside the viewport after a fish row is
## selected (the info card grows) with 10 fish of one species. Three combinations, each of which
## fails without the #165 fix:
## - English with an angelfish selected;
## - Hungarian with a bronze corydoras selected (the second-longest Hungarian description);
## - Hungarian with an angelfish selected (the longest Hungarian description).
## The panel rects are read after the layout has settled.
## #69: the same window with the name field open. Every control of the panel stays inside the
## window and the panel, in English and Hungarian, with a full tank; how the panel finds the room
## is not prescribed.

const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Api := preload("res://tests/helpers/fish_api.gd")
const WINDOW := Vector2i(1152, 648)
const TOLERANCE: float = 1.0
const SETTLE_FRAMES: int = 6

## #69: the open name field.
## A control one pixel below the window is outside it, so there is less slack than TOLERANCE.
const EDGE: float = 0.5
const OPEN_PARTS: Array[String] = [
	"NameField",
	"DoneButton",
	"CancelButton",
	"AddButton",
	"CloseButton",
	"InfoCard",
	"SpeciesScroll",
	"TankScroll",
]
## The controls that must not cover each other.
const APART: Array[String] = [
	"SpeciesScroll",
	"NameField",
	"DoneButton",
	"CancelButton",
	"AddButton",
	"TankScroll",
	"CloseButton",
]

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _model: AquariumModel = null
var _controls: Control = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("fish_panel_fit")
	TranslationServer.set_locale("en")
	_model = Fp.model_with_tank()


func after_test() -> void:
	Ui.end_language_isolation(_language_state, _saved_locale)


## Opens TankControls with the Fish panel in a 1152 x 648 SubViewport and adds 10 fish of `species`
## with the Add button, as the playtest did.
func _open(locale: String, species: StringName) -> bool:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = WINDOW
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(auto_free(viewport))
	var holder: Node = Node.new()
	viewport.add_child(holder)
	_controls = await Fp.open_controls(holder, _model, Api.shipped())
	auto_free(_controls)
	if _controls == null or Fp.button_of(_controls) == null:
		assert_bool(false).override_failure_message("no Fish button in TankControls").is_true()
		return false
	if locale != "en":
		await Ui.set_language(self, locale)
	await Fp.press_open(self, _controls)
	assert_bool(Fp.is_open(_controls)).override_failure_message("the panel did not open").is_true()
	if not Fp.is_open(_controls):
		return false
	await Fp.select_species(self, _controls, species)
	for _press: int in 10:
		await Fp.click(self, Fp.add_button(_controls))
	await Fp.frames(self, SETTLE_FRAMES)
	assert_int(_model.get_fish_count()).is_equal(10)
	return true


func _select_first_row() -> void:
	var uid: String = Fp.row_uids(_controls)[0]
	await Fp.click(self, Fp.name_button(_controls, uid))
	await Fp.frames(self, SETTLE_FRAMES)


func _check_fit(label: String) -> void:
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(WINDOW))
	assert_vector(_controls.get_viewport().get_visible_rect().size).is_equal(Vector2(WINDOW))
	var parts: Array[Control] = [
		Fp.panel_of(_controls), Fp.close_button(_controls), Fp.card(_controls)
	]
	for part: Control in parts:
		assert_bool(part.is_visible_in_tree()).is_true()
		var rect: Rect2 = part.get_global_rect()
		(
			assert_bool(screen.grow(TOLERANCE).encloses(rect))
			. override_failure_message(
				"%s %s %s lies outside the viewport %s" % [label, part.name, rect, screen]
			)
			. is_true()
		)
	var panel_rect: Rect2 = Fp.panel_of(_controls).get_global_rect()
	var close_rect: Rect2 = Fp.close_button(_controls).get_global_rect()
	(
		assert_bool(panel_rect.grow(TOLERANCE).encloses(close_rect))
		. override_failure_message(
			"%s Close %s lies outside the panel %s" % [label, close_rect, panel_rect]
		)
		. is_true()
	)


func test_165_panel_and_close_fit_the_viewport_with_an_angelfish_selected_in_english() -> void:
	if not await _open("en", &"angelfish"):
		return
	await _check_fit_after_select("en angelfish")


func test_165_panel_and_close_fit_the_viewport_with_a_bronze_corydoras_selected_in_hungarian(
) -> void:
	if not await _open("hu", &"bronze_corydoras"):
		return
	await _check_fit_after_select("hu bronze_corydoras")


func test_165_panel_and_close_fit_the_viewport_with_an_angelfish_selected_in_hungarian() -> void:
	if not await _open("hu", &"angelfish"):
		return
	await _check_fit_after_select("hu angelfish")


func _check_fit_after_select(label: String) -> void:
	_check_fit("%s before select" % label)
	await _select_first_row()
	_check_fit("%s after select" % label)


# --- #179 AC 25 and AC 32, #180 AC 22, #181 AC 23: 15 species, longest names, the caption ---


## Opens TankControls with the Fish panel in a 1152 x 648 SubViewport, no fish added.
func _open_panel(locale: String) -> bool:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = WINDOW
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(auto_free(viewport))
	var holder: Node = Node.new()
	viewport.add_child(holder)
	_controls = await Fp.open_controls(holder, _model, Api.shipped())
	auto_free(_controls)
	if _controls == null or Fp.button_of(_controls) == null:
		assert_bool(false).override_failure_message("no Fish button in TankControls").is_true()
		return false
	if locale != "en":
		await Ui.set_language(self, locale)
	await Fp.press_open(self, _controls)
	assert_bool(Fp.is_open(_controls)).override_failure_message("the panel did not open").is_true()
	return Fp.is_open(_controls)


func _inside(label: String, part: Control, outer: Rect2) -> void:
	assert_object(part).override_failure_message(label + " is missing").is_not_null()
	if part == null:
		return
	assert_bool(part.is_visible_in_tree()).override_failure_message(label + " is hidden").is_true()
	var rect: Rect2 = part.get_global_rect()
	(
		assert_bool(outer.grow(TOLERANCE).encloses(rect))
		. override_failure_message("%s %s lies outside %s" % [label, rect, outer])
		. is_true()
	)


## The window, the panel, the Close and Add buttons, the card and the length row of the open panel
## with `species` selected must lie inside the window; caption and value must not overlap.
func _check_species_fit(locale: String, species: StringName) -> void:
	var label: String = "%s %s" % [locale, species]
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(WINDOW))
	await Fp.select_species(self, _controls, species)
	await Fp.frames(self, SETTLE_FRAMES)
	_inside(label + " panel", Fp.panel_of(_controls), screen)
	_inside(label + " Close", Fp.close_button(_controls), screen)
	_inside(label + " Add", Fp.add_button(_controls), screen)
	var panel_rect: Rect2 = Fp.panel_of(_controls).get_global_rect()
	_inside(label + " Close in panel", Fp.close_button(_controls), panel_rect)
	_inside(label + " Add in panel", Fp.add_button(_controls), panel_rect)
	_inside(label + " card", Fp.card(_controls), panel_rect)
	var card_rect: Rect2 = Fp.card(_controls).get_global_rect()
	for part: String in [
		"CommonNameLabel", "LatinLabel", "DescriptionLabel", "LengthRow", "ZoneRow"
	]:
		var node: Control = Fp.control(_controls, part)
		if node != null and node.is_visible_in_tree():
			_inside("%s %s" % [label, part], node, card_rect)
	var caption: Rect2 = Fp.label(_controls, "LengthCaption").get_global_rect()
	var value: Rect2 = Fp.label(_controls, "LengthValue").get_global_rect()
	(
		assert_bool(caption.intersects(value))
		. override_failure_message(
			"%s: the length caption %s overlaps the value %s" % [label, caption, value]
		)
		. is_false()
	)


func test_181_ac23_fifteen_species_rows_are_listed_and_the_panel_fits_in_english() -> void:
	if not await _open_panel("en"):
		return
	await _species_round("en")


func test_181_ac23_fifteen_species_rows_are_listed_and_the_panel_fits_in_hungarian() -> void:
	if not await _open_panel("hu"):
		return
	await _species_round("hu")


func _species_round(locale: String) -> void:
	var listed: Array[String] = Fp.species_ids(_controls)
	listed.sort()
	var wanted: Array[String] = []
	for id: StringName in Api.IDS:
		wanted.append(String(id))
	wanted.sort()
	assert_array(listed).override_failure_message("the listed species rows").is_equal(wanted)
	assert_int(listed.size()).override_failure_message("the panel lists 15 species").is_equal(15)
	# AC 22: scrolling is not the requirement, fit is. The existing SpeciesScroll wraps the rows and
	# lies inside the panel and the window; the rows scroll inside it.
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(WINDOW))
	var scroll: Control = Fp.control(_controls, "SpeciesScroll")
	_inside("%s SpeciesScroll" % locale, scroll, screen)
	for id: StringName in Api.IDS:
		var row: Control = Fp.species_button(_controls, id)
		assert_object(row).override_failure_message("no row for %s" % id).is_not_null()
		if row != null and scroll != null:
			(
				assert_bool(scroll.is_ancestor_of(row))
				. override_failure_message("%s row %s is not inside SpeciesScroll" % [locale, id])
				. is_true()
			)
	for id: StringName in Api.IDS:
		await _check_species_fit(locale, id)
		await Fp.click(self, Fp.add_button(_controls))
	# Edge: one fish of each species gives 15 fish in the model, one per species, no error.
	assert_int(_model.get_fish_count()).is_equal(15)
	var by_species: Dictionary = {}
	for entry: FishInstance in _model.get_fish_list():
		by_species[entry.species_id] = true
	assert_int(by_species.size()).is_equal(15)
	await _select_first_row()
	await _check_species_fit(locale, Api.BETTA)
	await _check_species_fit(locale, Api.DISCUS)


## The species whose `kind` text ("name" or "description") is the longest in the current language.
func _longest(kind: String) -> StringName:
	var best: StringName = Api.IDS[0]
	var best_length: int = -1
	for id: StringName in Api.IDS:
		var length: int = tr("fish.%s.%s" % [id, kind]).length()
		if length > best_length:
			best_length = length
			best = id
	return best


func test_181_ac23_the_panel_fits_with_the_longest_hungarian_name_and_description_selected(
) -> void:
	if not await _open_panel("hu"):
		return
	var longest_name: StringName = _longest("name")
	var longest_description: StringName = _longest("description")
	await _check_species_fit("hu", longest_name)
	await _check_species_fit("hu", longest_description)


func test_181_ac23_edge_a_row_that_scrolls_can_still_be_added() -> void:
	if not await _open_panel("en"):
		return
	await _check_species_fit("en", Api.CHERRY)
	await Fp.click(self, Fp.add_button(_controls))
	assert_int(_model.get_fish_count()).is_equal(1)
	assert_str(String(_model.get_fish_list()[0].species_id)).is_equal("cherry_barb")


func test_181_ac23_edge_the_last_row_of_the_scrolling_list_can_be_selected_and_added() -> void:
	if not await _open_panel("hu"):
		return
	await _check_species_fit("hu", Api.GOLDFISH)
	await Fp.click(self, Fp.add_button(_controls))
	assert_int(_model.get_fish_count()).is_equal(1)
	assert_str(String(_model.get_fish_list()[0].species_id)).is_equal("goldfish")
	var scroll: Control = Fp.control(_controls, "SpeciesScroll")
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(WINDOW))
	_inside("hu SpeciesScroll", scroll, screen)


# --- #69 F1: the panel with the name field open ------------------------------------------------


func _open_name_field() -> bool:
	var rename: Button = Fp.control(_controls, "RenameButton") as Button
	assert_object(rename).override_failure_message("no RenameButton").is_not_null()
	if rename == null:
		return false
	await Fp.click(self, rename)
	await Fp.frames(self, SETTLE_FRAMES)
	var field: Control = Fp.control(_controls, "NameField")
	var shown: bool = field != null and field.is_visible_in_tree()
	assert_bool(shown).override_failure_message("Rename opened no NameField").is_true()
	return shown


func _check_open_fit(label: String) -> void:
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(WINDOW)).grow(EDGE)
	var panel: Control = Fp.panel_of(_controls)
	var panel_rect: Rect2 = panel.get_global_rect()
	(
		assert_bool(screen.encloses(panel_rect))
		. override_failure_message("%s: the panel %s leaves the window" % [label, panel_rect])
		. is_true()
	)
	var outside: Array[String] = []
	for part_name: String in OPEN_PARTS:
		var part: Control = Fp.control(_controls, part_name)
		if part == null or not part.is_visible_in_tree():
			outside.append("%s is missing or hidden" % part_name)
			continue
		var rect: Rect2 = part.get_global_rect()
		if not screen.encloses(rect) or not panel_rect.grow(EDGE).encloses(rect):
			outside.append("%s y %.0f..%.0f" % [part_name, rect.position.y, rect.end.y])
	(
		assert_array(outside)
		. override_failure_message(
			"%s: outside the window (height %d) or the panel: %s" % [label, WINDOW.y, outside]
		)
		. is_empty()
	)
	_check_apart(label)
	_check_lists(label)


func _check_apart(label: String) -> void:
	var covering: Array[String] = []
	for first: int in APART.size():
		for second: int in range(first + 1, APART.size()):
			var one: Control = Fp.control(_controls, APART[first])
			var other: Control = Fp.control(_controls, APART[second])
			if one == null or other == null:
				continue
			if one.get_global_rect().grow(-EDGE).intersects(other.get_global_rect().grow(-EDGE)):
				covering.append("%s/%s" % [APART[first], APART[second]])
	(
		assert_array(covering)
		. override_failure_message("%s: controls cover each other: %s" % [label, covering])
		. is_empty()
	)


## Room made for the field must not take a whole list away: each still shows one row.
func _check_lists(label: String) -> void:
	var rows: Dictionary = {
		"SpeciesScroll": Fp.species_button(_controls, Api.IDS[0]),
		"TankScroll": Fp.name_button(_controls, Fp.row_uids(_controls)[0]),
	}
	for scroll_name: String in rows:
		var scroll: Control = Fp.control(_controls, scroll_name)
		var row: Control = rows[scroll_name]
		(
			assert_float(scroll.size.y)
			. override_failure_message(
				"%s: %s is %.0f high, less than a row" % [label, scroll_name, scroll.size.y]
			)
			. is_greater_equal(row.size.y - EDGE)
		)


## Ten fish, the first one on the card, then Rename.
func _check_field_opened_on_a_full_tank(locale: String, species: StringName) -> void:
	if not await _open(locale, species):
		return
	await _select_first_row()
	if not await _open_name_field():
		return
	_check_open_fit("%s %s" % [locale, species])


func test_69_f1_the_open_field_and_every_control_stay_in_the_window_in_english() -> void:
	await _check_field_opened_on_a_full_tank("en", &"angelfish")


func test_69_f1_the_open_field_and_every_control_stay_in_the_window_in_hungarian() -> void:
	await _check_field_opened_on_a_full_tank("hu", &"angelfish")


func test_69_f1_the_open_field_fits_with_a_bronze_corydoras_in_hungarian() -> void:
	await _check_field_opened_on_a_full_tank("hu", &"bronze_corydoras")


## F3c: the field stays open while fish are added, so the panel must still fit then.
func test_69_f3c_fish_added_while_the_field_is_open_leave_every_control_in_the_window() -> void:
	if not await _open_panel("hu"):
		return
	await Fp.select_species(self, _controls, &"angelfish")
	await Fp.click(self, Fp.add_button(_controls))
	await _select_first_row()
	if not await _open_name_field():
		return
	for _press: int in 9:
		await Fp.click(self, Fp.add_button(_controls))
	await Fp.frames(self, SETTLE_FRAMES)
	assert_int(_model.get_fish_count()).is_equal(10)
	_check_open_fit("hu fish added while open")
