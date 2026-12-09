extends GdUnitTestSuite
## #36 long, multi-line and CJK names (owner: developer, BA decision Q5): the list row name, the
## card name line and the Remove tooltip show the name on one line (a line break becomes a space),
## clipped with an ellipsis; the tooltips hold the full one-line text; the stored nickname is never
## changed or trimmed. Texts set in code never look up a translation key (a nickname that equals a
## key stays as typed).

const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const LONG := "Sir Bubbles the Third of the Great Barrier Reef and all its friendly neighbours"
const MULTI := "first line\nsecond line\r\nthird fourth"
const CJK := "魚ちゃん黄金のアロワナ美しい金魚"
const KEY_LIKE := "fish.default_name.05"
const UIDS: PackedStringArray = ["f0000001", "f0000002", "f0000003", "f0000004"]
const NAMES: PackedStringArray = [LONG, MULTI, CJK, KEY_LIKE]

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _model: AquariumModel = null
var _panel: Control = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("fish_panel_long_names")
	TranslationServer.set_locale("en")
	_model = Fp.model_with_tank()
	for index: int in UIDS.size():
		_model.apply_insert_fish(Factory.fish(UIDS[index], &"neon_tetra", 0, NAMES[index]), index)


func after_test() -> void:
	Ui.end_language_isolation(_language_state, _saved_locale)


func _open() -> bool:
	_panel = await Fp.open_panel_alone(
		self, _model, CommandHistory.new(), null, UidGenerator.new(2), Fp.seeded_rng()
	)
	assert_object(_panel).override_failure_message("fish_panel.tscn is missing").is_not_null()
	if _panel == null:
		return false
	auto_free(_panel)
	return true


func _one_line(text: String) -> String:
	var result: String = text.replace("\r\n", " ")
	for separator: String in ["\n", "\r", " ", " "]:
		result = result.replace(separator, " ")
	return result


func test_36_every_row_name_is_one_line_and_clipped_with_an_ellipsis() -> void:
	if not await _open():
		return

	for index: int in UIDS.size():
		var button: Button = Fp.name_button(_panel, UIDS[index])
		assert_object(button).is_not_null()
		var text: String = Fp.shown(button)
		assert_bool(text.contains("\n") or text.contains("\r")).is_false()
		assert_bool(text.contains(" ") or text.contains(" ")).is_false()
		assert_bool(button.clip_text).is_true()
		assert_int(button.text_overrun_behavior).is_equal(TextServer.OVERRUN_TRIM_ELLIPSIS)
		assert_str(Fp.tooltip_of(button)).is_equal(_one_line(NAMES[index]))


func test_36_the_multi_line_name_shows_each_break_as_a_space() -> void:
	if not await _open():
		return
	var text: String = Fp.shown(Fp.name_button(_panel, UIDS[1]))
	assert_str(text).is_equal("first line second line third fourth")


func test_36_the_remove_tooltip_is_one_line_and_holds_the_full_name() -> void:
	if not await _open():
		return
	for index: int in UIDS.size():
		var tip: String = Fp.tooltip_of(Fp.remove_button(_panel, UIDS[index]))
		assert_str(tip).is_equal("Remove %s" % _one_line(NAMES[index]))
		assert_bool(tip.contains("\n")).is_false()


func test_36_the_card_name_line_is_one_line_clipped_with_a_full_text_tooltip() -> void:
	if not await _open():
		return
	for index: int in UIDS.size():
		await Fp.click(self, Fp.name_button(_panel, UIDS[index]))
		var label: Label = Fp.label(_panel, "FishNameLabel")
		assert_bool(Fp.shown(label).contains("\n")).is_false()
		assert_int(label.text_overrun_behavior).is_equal(TextServer.OVERRUN_TRIM_ELLIPSIS)
		assert_int(label.mouse_filter).is_not_equal(Control.MOUSE_FILTER_IGNORE)
		assert_str(Fp.tooltip_of(label)).is_equal(_one_line(NAMES[index]))


func test_36_the_stored_nicknames_are_never_changed() -> void:
	if not await _open():
		return
	for index: int in UIDS.size():
		await Fp.click(self, Fp.name_button(_panel, UIDS[index]))
		assert_str(_model.get_fish(UIDS[index]).nickname).is_equal(NAMES[index])


func test_36_a_nickname_that_looks_like_a_key_is_shown_as_typed() -> void:
	if not await _open():
		return
	assert_str(Fp.shown(Fp.name_button(_panel, UIDS[3]))).is_equal(KEY_LIKE)
	await Ui.set_language(self, "hu")
	assert_str(Fp.shown(Fp.name_button(_panel, UIDS[3]))).is_equal(KEY_LIKE)


func test_36_the_row_stays_inside_the_panel_for_a_very_long_name() -> void:
	_model.apply_insert_fish(Factory.fish("f0000009", &"neon_tetra", 0, "w".repeat(10000)), 4)
	if not await _open():
		return

	var row: Control = Fp.row(_panel, "f0000009")
	assert_object(row).is_not_null()
	assert_float(row.size.x).is_less_equal(Fp.panel_of(_panel).size.x)
	assert_str(_model.get_fish("f0000009").nickname).is_equal("w".repeat(10000))

	# --- #179 AC 25: the longest Latin and English names of the seven species ---


func _inside_scroll(label: String, part: Control) -> void:
	var view: Rect2 = (Fp.control(_panel, "SpeciesScroll") as Control).get_global_rect()
	(
		assert_bool(view.grow(1.0).encloses(part.get_global_rect()))
		. override_failure_message(
			"%s %s lies outside the visible species list %s" % [label, part.get_global_rect(), view]
		)
		. is_true()
	)


func _inside_panel(label: String, part: Control) -> void:
	var panel: Rect2 = Fp.panel_of(_panel).get_global_rect()
	assert_bool(part.is_visible_in_tree()).override_failure_message(label + " is hidden").is_true()
	(
		assert_bool(panel.grow(1.0).encloses(part.get_global_rect()))
		. override_failure_message(
			"%s %s lies outside the panel %s" % [label, part.get_global_rect(), panel]
		)
		. is_true()
	)

	## A label that does not fit wraps (autowrap on) or ends in an ellipsis; it never clips silently.


func _wraps_or_trims(label: Label) -> bool:
	return (
		label.autowrap_mode != TextServer.AUTOWRAP_OFF
		or label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
	)


func test_179_the_longest_latin_name_symphysodon_aequifasciatus_fits_on_the_card() -> void:
	if not await _open():
		return
	for locale: String in ["en", "hu"]:
		await Ui.set_language(self, locale)
		await Fp.select_species(self, _panel, &"discus")
		await Fp.frames(self, 4)
		var latin: Label = Fp.label(_panel, "LatinLabel")
		assert_str(Fp.shown(latin)).is_equal("Symphysodon aequifasciatus")
		(
			assert_bool(_wraps_or_trims(latin))
			. override_failure_message("LatinLabel neither wraps nor trims")
			. is_true()
		)
		_inside_panel("%s LatinLabel" % locale, latin)
		_inside_panel("%s Add" % locale, Fp.add_button(_panel))
		_inside_panel("%s Close" % locale, Fp.close_button(_panel))


func test_179_the_longest_english_name_siamese_fighting_fish_fits_row_card_and_label() -> void:
	_model.apply_insert_fish(Factory.fish("f0000021", &"betta", 0, ""), 4)
	if not await _open():
		return

	await Fp.select_species(self, _panel, &"betta")
	await Fp.frames(self, 4)
	var row_button: Button = Fp.species_button(_panel, &"betta")
	assert_str(Fp.shown(row_button)).is_equal("Siamese fighting fish")
	var row_trims: bool = (
		row_button.clip_text
		or row_button.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		or row_button.autowrap_mode != TextServer.AUTOWRAP_OFF
		or row_button.get_global_rect().size.x >= row_button.get_minimum_size().x
	)
	assert_bool(row_trims).override_failure_message("the species row clips silently").is_true()
	_inside_panel("species row", row_button)
	var common: Label = Fp.label(_panel, "CommonNameLabel")
	assert_str(Fp.shown(common)).is_equal("Siamese fighting fish")
	assert_bool(_wraps_or_trims(common)).override_failure_message("CommonNameLabel clips").is_true()
	_inside_panel("CommonNameLabel", common)
	_inside_panel("Add", Fp.add_button(_panel))
	# The species label of the fish row (the name label of the species) shows the common name.
	var species_label: Label = Fp.row_species_label(_panel, "f0000021")
	(
		assert_object(species_label)
		. override_failure_message("no species label in the row")
		. is_not_null()
	)
	if species_label != null:
		assert_str(Fp.shown(species_label)).is_equal("Siamese fighting fish")
		_inside_panel("row species label", species_label)


func test_179_ac32_the_longest_hungarian_caption_wraps_or_trims_without_overlap() -> void:
	if not await _open():
		return
	await Ui.set_language(self, "hu")
	for id: StringName in [&"guppy", &"discus", &"angelfish"]:
		await Fp.select_species(self, _panel, id)
		await Fp.frames(self, 4)
		var caption: Label = Fp.label(_panel, "LengthCaption")
		var value: Label = Fp.label(_panel, "LengthValue")
		assert_str(Fp.shown(caption)).is_equal("Kifejlett standard hossz")
		(
			assert_bool(
				(
					_wraps_or_trims(caption)
					or caption.get_global_rect().size.x >= caption.get_minimum_size().x
				)
			)
			. is_true()
		)
		_inside_panel("LengthCaption", caption)
		_inside_panel("LengthValue", value)
		(
			assert_bool(caption.get_global_rect().intersects(value.get_global_rect()))
			. override_failure_message("%s: the caption overlaps the value" % id)
			. is_false()
		)
		_inside_panel("Add", Fp.add_button(_panel))
		_inside_panel("Close", Fp.close_button(_panel))


func test_180_ac22_the_names_and_latin_names_of_the_four_new_species_fit_the_card() -> void:
	if not await _open():
		return
	var latin: Dictionary[StringName, String] = {
		&"zebra_danio": "Danio rerio",
		&"harlequin_rasbora": "Trigonostigma heteromorpha",
		&"rummy_nose_tetra": "Hemigrammus rhodostomus",
		&"cherry_barb": "Puntius titteya",
	}
	for locale: String in ["en", "hu"]:
		await Ui.set_language(self, locale)
		for id: StringName in latin:
			await Fp.select_species(self, _panel, id)
			await Fp.frames(self, 4)
			var row_button: Button = Fp.species_button(_panel, id)
			assert_object(row_button).override_failure_message("no row for %s" % id).is_not_null()
			if row_button == null:
				continue
			row_button.grab_focus()
			await Fp.frames(self, 4)
			var latin_label: Label = Fp.label(_panel, "LatinLabel")
			assert_str(Fp.shown(latin_label)).is_equal(latin[id])
			var common: Label = Fp.label(_panel, "CommonNameLabel")
			assert_str(Fp.shown(common)).is_equal(tr("fish.%s.name" % id))
			(
				assert_bool(_wraps_or_trims(latin_label) and _wraps_or_trims(common))
				. override_failure_message(
					"%s %s: a card label neither wraps nor trims" % [locale, id]
				)
				. is_true()
			)
			_inside_panel("%s %s LatinLabel" % [locale, id], latin_label)
			_inside_panel("%s %s CommonNameLabel" % [locale, id], common)
			_inside_panel("%s %s species row" % [locale, id], row_button)
			_inside_scroll("%s %s species row" % [locale, id], row_button)
			_inside_panel("%s %s Add" % [locale, id], Fp.add_button(_panel))
			_inside_panel("%s %s Close" % [locale, id], Fp.close_button(_panel))


func test_181_ac23_the_names_and_latin_names_of_the_four_batch_3_species_fit_the_card() -> void:
	if not await _open():
		return
	var latin: Dictionary[StringName, String] = {
		&"platy": "Xiphophorus maculatus",
		&"honey_gourami": "Trichogaster chuna",
		&"otocinclus": Table.OTO_LATIN,
		&"goldfish": "Carassius auratus",
	}
	for locale: String in ["en", "hu"]:
		await Ui.set_language(self, locale)
		for id: StringName in latin:
			await Fp.select_species(self, _panel, id)
			await Fp.frames(self, 4)
			var row_button: Button = Fp.species_button(_panel, id)
			assert_object(row_button).override_failure_message("no row for %s" % id).is_not_null()
			if row_button == null:
				continue
			row_button.grab_focus()
			await Fp.frames(self, 4)
			var latin_label: Label = Fp.label(_panel, "LatinLabel")
			assert_str(Fp.shown(latin_label)).is_equal(latin[id])
			var common: Label = Fp.label(_panel, "CommonNameLabel")
			assert_str(Fp.shown(common)).is_equal(tr("fish.%s.name" % id))
			(
				assert_bool(_wraps_or_trims(latin_label) and _wraps_or_trims(common))
				. override_failure_message(
					"%s %s: a card label neither wraps nor trims" % [locale, id]
				)
				. is_true()
			)
			_inside_panel("%s %s species row" % [locale, id], row_button)
			_inside_scroll("%s %s species row" % [locale, id], row_button)
