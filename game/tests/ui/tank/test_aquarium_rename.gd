extends GdUnitTestSuite
## #69 A1 (owner: developer): where Tank details shows the aquarium name. The rename behaviour of
## A2 is in tests/ui/naming/test_name_editor.gd, for both panels.

const Ren := preload("res://tests/helpers/rename_rig.gd")
const Names := preload("res://tests/helpers/name_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")

var _saved_locale: String = ""
var _language_state: Dictionary = {}


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("aquarium_rename")


func after_test() -> void:
	Ui.end_language_isolation(_language_state, _saved_locale)


func test_a01_the_name_row_sits_above_the_tank_rows_apart_from_the_type_name() -> void:
	var rig: Ren = Ren.make(self, Ren.TANK_SUBJECT, "Blue lagoon")
	if not await rig.open():
		return
	var caption: Label = rig.label_showing("Aquarium name")
	var shown: Label = rig.label_showing("Blue lagoon")
	assert_object(caption).is_not_null()
	assert_object(shown).is_not_null()
	if caption == null or shown == null:
		return
	var rows: Control = rig.part("Rows")
	assert_bool(rows.is_ancestor_of(shown)).is_false()
	assert_bool(rows.is_ancestor_of(rig.rename_button())).is_false()
	assert_float(shown.global_position.y).is_less(rows.global_position.y)
	assert_int(Ui.details_rows(rig.controls).size()).is_equal(8)
	assert_str(Ui.row_value(rig.controls, "NameRow")).is_equal(
		str(TranslationServer.translate("tank.medium_1.name"))
	)
	assert_str(shown.atr(shown.tooltip_text)).is_equal("Blue lagoon")


func test_a01_an_empty_or_invisible_name_shows_the_default_label() -> void:
	for stored: String in ["", Names.chr_of(0x200B) + Names.chr_of(0x3000)]:
		var rig: Ren = Ren.make(self, Ren.TANK_SUBJECT, stored)
		if not await rig.open():
			return
		rig.assert_shows("My aquarium")
		rig.close()


func test_a01_the_shown_name_follows_the_model() -> void:
	var rig: Ren = Ren.make(self, Ren.TANK_SUBJECT)
	if not await rig.open():
		return
	rig.model.apply_set_name("Changed outside")
	await rig.frames()
	rig.assert_shows("Changed outside")
