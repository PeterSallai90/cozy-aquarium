extends GdUnitTestSuite
## #181 AC 8: the card of the platy, honey gourami, otocinclus and goldfish. The adult length is
## shown by the existing rule (whole values without decimals, else one decimal, rounded half up on
## the stored value): 4.35 cm reads 4.4 cm (4,4 cm) and 4.75 cm reads 4.8 cm (4,8 cm). The
## otocinclus Latin name is Table.OTO_LATIN (a placeholder until the owner decides).
## #179 AC 8 and AC 32, #180 AC 8 (owner: developer): the card of every species of the one table
## (eleven after #180, so a new species too) shows the common name, the Latin name verbatim, the
## description, the adult length and the zone, and no Mode 2 value; the caption of the length
## row, key fish.card.length, reads "Adult standard length" (en) and "Kifejlett standard
## hossz" (hu) while the value stays adult_length_cm (standard length, tail excluded).
## #36 info card (owner: developer): for each shipped species the card shows the common name, the
## Latin name verbatim (never translated, in no .po or .pot), the description, the adult length
## (3 cm, 5.5 cm, 12 cm in English; 5,5 cm in Hungarian) and the zone text. The decimal separator
## follows the game language only (no region test: the BA decision keeps LocalFormat as it is). A
## fixture species of 3.5 cm gives 3.5 cm in English and 3,5 cm in Hungarian; an empty
## scientific_name hides the Latin line; zone UNSET hides the zone row; a non-positive length shows
## the unknown number text; a language switch updates the open card; a fish row adds the fish name.

const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const Api := preload("res://tests/helpers/fish_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const POT := "res://localization/messages.pot"
const LATIN: Dictionary[StringName, String] = {
	&"neon_tetra": "Paracheirodon innesi",
	&"angelfish": "Pterophyllum scalare",
	&"bronze_corydoras": "Corydoras aeneus",
	&"guppy": "Poecilia reticulata",
	&"betta": "Betta splendens",
	&"discus": "Symphysodon aequifasciatus",
	&"kuhli_loach": "Pangio semicincta",
	&"zebra_danio": "Danio rerio",
	&"harlequin_rasbora": "Trigonostigma heteromorpha",
	&"rummy_nose_tetra": "Hemigrammus rhodostomus",
	&"cherry_barb": "Puntius titteya",
	&"platy": "Xiphophorus maculatus",
	&"honey_gourami": "Trichogaster chuna",
	&"otocinclus": Table.OTO_LATIN,
	&"goldfish": "Carassius auratus",
}
const LENGTH_EN: Dictionary[StringName, String] = {
	&"neon_tetra": "3 cm",
	&"angelfish": "12 cm",
	&"bronze_corydoras": "5.5 cm",
	&"guppy": "3.5 cm",
	&"betta": "5 cm",
	&"discus": "14 cm",
	&"kuhli_loach": "9 cm",
	&"zebra_danio": "4 cm",
	&"harlequin_rasbora": "4.5 cm",
	&"rummy_nose_tetra": "4.2 cm",
	&"cherry_barb": "3.8 cm",
	&"platy": "4.4 cm",
	&"honey_gourami": "4.8 cm",
	&"otocinclus": "3.2 cm",
	&"goldfish": "13 cm",
}
const LENGTH_HU: Dictionary[StringName, String] = {
	&"neon_tetra": "3 cm",
	&"angelfish": "12 cm",
	&"bronze_corydoras": "5,5 cm",
	&"guppy": "3,5 cm",
	&"betta": "5 cm",
	&"discus": "14 cm",
	&"kuhli_loach": "9 cm",
	&"zebra_danio": "4 cm",
	&"harlequin_rasbora": "4,5 cm",
	&"rummy_nose_tetra": "4,2 cm",
	&"cherry_barb": "3,8 cm",
	&"platy": "4,4 cm",
	&"honey_gourami": "4,8 cm",
	&"otocinclus": "3,2 cm",
	&"goldfish": "13 cm",
}
const ZONE_KEY: Dictionary[StringName, String] = {
	&"neon_tetra": "fish.zone.middle",
	&"angelfish": "fish.zone.middle",
	&"bronze_corydoras": "fish.zone.bottom",
	&"guppy": "fish.zone.top",
	&"betta": "fish.zone.middle",
	&"discus": "fish.zone.middle",
	&"kuhli_loach": "fish.zone.bottom",
	&"zebra_danio": "fish.zone.top",
	&"harlequin_rasbora": "fish.zone.middle",
	&"rummy_nose_tetra": "fish.zone.middle",
	&"cherry_barb": "fish.zone.middle",
	&"platy": "fish.zone.middle",
	&"honey_gourami": "fish.zone.top",
	&"otocinclus": "fish.zone.bottom",
	&"goldfish": "fish.zone.middle",
}

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _model: AquariumModel = null
var _panel: Control = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("fish_info_card")
	TranslationServer.set_locale("en")
	_model = Fp.model_with_tank()


func after_test() -> void:
	Ui.end_language_isolation(_language_state, _saved_locale)


func _open(species: RefCounted = null) -> bool:
	_panel = await Fp.open_panel_alone(
		self, _model, CommandHistory.new(), species, UidGenerator.new(2), Fp.seeded_rng()
	)
	assert_object(_panel).override_failure_message("fish_panel.tscn is missing").is_not_null()
	if _panel == null:
		return false
	auto_free(_panel)
	return Fp.card(_panel) != null


func _checked_catalog(fixtures: Array) -> RefCounted:
	var catalog: RefCounted = Fp.catalog_of(fixtures)
	if catalog != null:
		assert_int((catalog.call("get_ids") as Array).size()).is_equal(fixtures.size())
	return catalog


func _text(node_name: String) -> String:
	return Fp.shown(Fp.label(_panel, node_name))


func _length() -> String:
	return Fp.shown(Fp.label(_panel, "LengthValue"))


func _zone() -> String:
	return Fp.shown(Fp.label(_panel, "ZoneValue"))


func test_179_the_value_tables_have_exactly_the_rows_of_the_species_table() -> void:
	for keys: Array in [LATIN.keys(), LENGTH_EN.keys(), LENGTH_HU.keys(), ZONE_KEY.keys()]:
		assert_str(Table.guard_failures(keys)).is_empty()


func test_36_each_shipped_species_card_shows_every_field_in_english() -> void:
	if not await _open():
		return
	for id: StringName in Api.IDS:
		await Fp.select_species(self, _panel, id)
		assert_str(_text("CommonNameLabel")).is_equal(tr("fish.%s.name" % id))
		assert_str(_text("LatinLabel")).is_equal(LATIN[id])
		assert_str(_text("DescriptionLabel")).is_equal(tr("fish.%s.description" % id))
		assert_str(Fp.shown(Fp.label(_panel, "LengthCaption"))).is_equal("Adult standard length")
		assert_str(_length()).is_equal(LENGTH_EN[id])
		assert_str(Fp.shown(Fp.label(_panel, "ZoneCaption"))).is_equal("Swims in")
		assert_str(_zone()).is_equal(tr(ZONE_KEY[id]))
		assert_bool(Fp.visible_in_tree(Fp.card(_panel))).is_true()


func test_36_the_card_reads_hungarian_after_a_switch_and_the_length_uses_a_comma() -> void:
	if not await _open():
		return
	await Fp.select_species(self, _panel, Api.CORY)
	await Ui.set_language(self, "hu")
	assert_str(_text("CommonNameLabel")).is_equal("Bronz páncélosharcsa")
	assert_str(_length()).is_equal("5,5 cm")
	assert_str(Fp.shown(Fp.label(_panel, "LengthCaption"))).is_equal("Kifejlett standard hossz")
	assert_str(Fp.shown(Fp.label(_panel, "ZoneCaption"))).is_equal("Itt úszik")
	assert_str(_zone()).is_equal("A fenék közelében")
	assert_str(_text("LatinLabel")).is_equal("Corydoras aeneus")
	for id: StringName in Api.IDS:
		await Fp.select_species(self, _panel, id)
		assert_str(_length()).is_equal(LENGTH_HU[id])


func test_36_the_card_updates_without_reopening_when_the_language_changes() -> void:
	if not await _open():
		return
	await Fp.select_species(self, _panel, Api.ANGEL)
	assert_str(_text("CommonNameLabel")).is_equal("Angelfish")
	await Ui.set_language(self, "hu")
	assert_str(_text("CommonNameLabel")).is_equal("Vitorláshal")
	assert_str(_zone()).is_equal("Középső vízréteg")
	await Ui.set_language(self, "en")
	assert_str(_text("CommonNameLabel")).is_equal("Angelfish")
	assert_str(_zone()).is_equal("Middle water")


func test_36_a_3_5_cm_species_reads_3_5_in_english_and_3_comma_5_in_hungarian() -> void:
	var fixture: FishSpecies = Fp.species_fixture(&"tiny_test", 3.5, FishSpecies.Zone.TOP)
	var catalog: RefCounted = _checked_catalog([fixture])
	if catalog == null or not await _open(catalog):
		return
	assert_str(_length()).is_equal("3.5 cm")
	await Ui.set_language(self, "hu")
	assert_str(_length()).is_equal("3,5 cm")


func test_36_a_length_with_a_long_tail_rounds_to_one_decimal_and_whole_values_have_none() -> void:
	var fixtures: Array = [
		Fp.species_fixture(&"aa_a", 3.04, FishSpecies.Zone.TOP),
		Fp.species_fixture(&"aa_b", 3.96, FishSpecies.Zone.TOP),
		Fp.species_fixture(&"aa_c", 12.0, FishSpecies.Zone.TOP),
	]
	var catalog: RefCounted = _checked_catalog(fixtures)
	if catalog == null or not await _open(catalog):
		return
	await Fp.select_species(self, _panel, &"aa_a")
	assert_str(_length()).is_equal("3 cm")
	await Fp.select_species(self, _panel, &"aa_b")
	assert_str(_length()).is_equal("4 cm")
	await Fp.select_species(self, _panel, &"aa_c")
	assert_str(_length()).is_equal("12 cm")


func test_36_a_length_that_is_not_positive_shows_the_unknown_number_text() -> void:
	var scene: PackedScene = load("res://ui/fish/fish_info_card.tscn") as PackedScene
	assert_object(scene).override_failure_message("fish_info_card.tscn is missing").is_not_null()
	if scene == null:
		return
	var info: Control = scene.instantiate() as Control
	add_child(info)
	auto_free(info)
	await Fp.frames(self)
	var value: Label = info.find_child("LengthValue", true, false) as Label
	assert_object(value).is_not_null()
	if value == null:
		return
	for length: float in [0.0, -2.0, INF, NAN]:
		var fixture: FishSpecies = Fp.species_fixture(&"aa_len", length, FishSpecies.Zone.TOP)
		info.call("show_species", fixture)
		await Fp.frames(self)
		assert_str(value.text).is_equal(tr("number.unknown"))


func test_36_an_empty_scientific_name_hides_the_latin_line() -> void:
	var fixture: FishSpecies = Fp.species_fixture(&"no_latin", 4.0, FishSpecies.Zone.TOP, "")
	var catalog: RefCounted = _checked_catalog([fixture])
	if catalog == null or not await _open(catalog):
		return
	assert_bool(Fp.visible_in_tree(Fp.label(_panel, "LatinLabel"))).is_false()
	assert_bool(Fp.visible_in_tree(Fp.label(_panel, "CommonNameLabel"))).is_true()


func test_36_an_unset_zone_hides_the_zone_row_and_the_other_zones_show_it() -> void:
	var fixtures: Array = [
		Fp.species_fixture(&"aa_unset", 4.0, FishSpecies.Zone.UNSET),
		Fp.species_fixture(&"aa_top", 4.0, FishSpecies.Zone.TOP),
		Fp.species_fixture(&"aa_mid", 4.0, FishSpecies.Zone.MIDDLE),
		Fp.species_fixture(&"aa_bottom", 4.0, FishSpecies.Zone.BOTTOM),
	]
	var catalog: RefCounted = _checked_catalog(fixtures)
	if catalog == null or not await _open(catalog):
		return
	var row: Control = Fp.control(_panel, "ZoneRow")
	assert_object(row).is_not_null()
	await Fp.select_species(self, _panel, &"aa_unset")
	assert_bool(Fp.visible_in_tree(row)).is_false()
	await Fp.select_species(self, _panel, &"aa_top")
	assert_bool(Fp.visible_in_tree(row)).is_true()
	assert_str(_zone()).is_equal("Upper water")
	await Fp.select_species(self, _panel, &"aa_mid")
	assert_str(_zone()).is_equal("Middle water")
	await Fp.select_species(self, _panel, &"aa_bottom")
	assert_str(_zone()).is_equal("Near the bottom")


func test_36_a_fish_row_adds_the_fish_name_above_the_species_data() -> void:
	_model.apply_insert_fish(Factory.fish("f1000001", &"angelfish", 0, "Nemo"), 0)
	_model.apply_insert_fish(Factory.fish("f1000002", &"neon_tetra", 0, ""), 1)
	if not await _open():
		return
	var name_label: Label = Fp.label(_panel, "FishNameLabel")
	assert_object(name_label).is_not_null()
	await Fp.click(self, Fp.name_button(_panel, "f1000001"))
	assert_bool(Fp.visible_in_tree(name_label)).is_true()
	assert_str(Fp.shown(name_label)).is_equal("Nemo")
	(
		assert_bool(
			(
				name_label.get_global_rect().position.y
				< Fp.label(_panel, "CommonNameLabel").get_global_rect().position.y
			)
		)
		. is_true()
	)
	await Fp.click(self, Fp.name_button(_panel, "f1000002"))
	assert_str(Fp.shown(name_label)).is_equal(tr("fish.default_name.%02d" % _derived("f1000002")))


func _derived(uid: String) -> int:
	var unit: float = Api.expected_unit(uid, "fish.name.default")
	return mini(floori(unit * 30.0), 29) + 1


func test_36_the_latin_names_are_in_no_translation_file() -> void:
	for path: String in [POT, "res://localization/en.po", "res://localization/hu.po"]:
		var text: String = FileAccess.get_file_as_string(path)
		for latin: String in LATIN.values():
			(
				assert_bool(text.contains(latin))
				. override_failure_message("%s holds %s" % [path, latin])
				. is_false()
			)


func test_36_the_card_shows_no_mode_2_text() -> void:
	if not await _open():
		return
	for id: StringName in Api.IDS:
		await Fp.select_species(self, _panel, id)
		for node: Node in Fp.card(_panel).find_children("*", "Label", true, false):
			var text: String = Fp.shown(node as Label).to_lower()
			for word: String in ["temperature", "°c", "litre", "hőmérséklet"]:
				(
					assert_bool(text.contains(word))
					. override_failure_message("%s shows %s" % [node.name, word])
					. is_false()
				)


func test_180_ac08_the_card_of_each_new_species_shows_name_latin_description_length_and_zone(
) -> void:
	if not await _open():
		return
	for id: StringName in Table.BATCH2:
		await Fp.select_species(self, _panel, id)
		(
			assert_str(_text("CommonNameLabel"))
			. override_failure_message("%s: the common name is not the owner name" % id)
			. is_equal(str(Table.row(id)["name_en"]))
		)
		assert_str(_text("LatinLabel")).is_equal(LATIN[id])
		assert_str(_text("DescriptionLabel")).is_not_empty()
		assert_str(_text("DescriptionLabel")).is_not_equal("fish.%s.description" % id)
		assert_str(_length()).is_equal(LENGTH_EN[id])
		assert_str(_zone()).is_equal(tr(ZONE_KEY[id]))
	await Ui.set_language(self, "hu")
	for id: StringName in Table.BATCH2:
		await Fp.select_species(self, _panel, id)
		assert_str(_text("CommonNameLabel")).is_equal(str(Table.row(id)["name_hu"]))
		assert_str(_text("LatinLabel")).is_equal(LATIN[id])
		assert_str(_length()).is_equal(LENGTH_HU[id])


func test_181_ac08_the_card_of_each_new_species_shows_name_latin_description_length_and_zone(
) -> void:
	if not await _open():
		return
	for id: StringName in Table.BATCH3:
		await Fp.select_species(self, _panel, id)
		(
			assert_str(_text("CommonNameLabel"))
			. override_failure_message("%s: the common name is not the owner name" % id)
			. is_equal(str(Table.row(id)["name_en"]))
		)
		assert_str(_text("LatinLabel")).is_equal(LATIN[id])
		assert_str(_text("DescriptionLabel")).is_not_empty()
		assert_str(_text("DescriptionLabel")).is_not_equal("fish.%s.description" % id)
		assert_str(_length()).is_equal(LENGTH_EN[id])
		assert_str(_zone()).is_equal(tr(ZONE_KEY[id]))
	await Ui.set_language(self, "hu")
	for id: StringName in Table.BATCH3:
		await Fp.select_species(self, _panel, id)
		assert_str(_text("CommonNameLabel")).is_equal(str(Table.row(id)["name_hu"]))
		assert_str(_text("LatinLabel")).is_equal(LATIN[id])
		assert_str(_length()).is_equal(LENGTH_HU[id])


func test_181_ac08_the_card_of_the_goldfish_shows_no_mode_2_value() -> void:
	if not await _open():
		return
	await Fp.select_species(self, _panel, Table.GOLDFISH)
	for node: Node in Fp.card(_panel).find_children("*", "Label", true, false):
		var text: String = Fp.shown(node as Label).to_lower()
		for word: String in ["16", "22", "150", "4.5", "coldwater", "litre", "°c"]:
			(
				assert_bool(text.contains(word))
				. override_failure_message("%s shows %s" % [node.name, word])
				. is_false()
			)
