extends GdUnitTestSuite
## #69 F2, F3d, R3, R5 (owner: developer): the fish side of a rename: the Tab order of the card,
## the label above the fish, the swimming fish and a hand-edited invisible nickname. The shared
## field behaviour is in tests/ui/naming/test_name_editor.gd.

const Ren := preload("res://tests/helpers/rename_rig.gd")
const Names := preload("res://tests/helpers/name_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const FishRig := preload("res://tests/helpers/fish_view_rig.gd")
const Labels := preload("res://tests/helpers/fish_label_rig.gd")
const Edit := preload("res://tests/helpers/fish_edit_api.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _labels: Labels.LabelRig = null
var _dir: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("fish_rename")
	_dir = SaveFixtures.make_dir("fish_rename_labels")


func after_test() -> void:
	if _labels != null:
		Labels.close(_labels)
		_labels = null
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func test_f03d_rename_comes_between_the_species_and_add_in_the_tab_order() -> void:
	var rig: Ren = Ren.make(self, Ren.FISH_SUBJECT)
	if not await rig.open():
		return
	var species: Array[Button] = Fp.species_buttons(rig.controls)
	species.back().grab_focus()
	await rig.key(KEY_TAB)
	assert_object(rig.focus()).is_same(rig.rename_button())
	await rig.key(KEY_TAB)
	assert_object(rig.focus()).is_same(Fp.add_button(rig.controls))
	await rig.key(KEY_TAB, false, true)
	assert_object(rig.focus()).is_same(rig.rename_button())


func test_f03d_the_open_field_comes_between_the_species_and_add() -> void:
	var rig: Ren = Ren.make(self, Ren.FISH_SUBJECT)
	if not await rig.open() or not await rig.start():
		return
	var species: Array[Button] = Fp.species_buttons(rig.controls)
	species.back().grab_focus()
	await rig.key(KEY_TAB)
	assert_object(rig.focus()).is_same(rig.field())
	var buttons: Array[Control] = []
	for step: int in 2:
		await rig.key(KEY_TAB)
		buttons.append(rig.focus())
	assert_array(buttons).contains_exactly_in_any_order([rig.done(), rig.cancel()])
	await rig.key(KEY_TAB)
	assert_object(rig.focus()).is_same(Fp.add_button(rig.controls))


func test_f02_the_label_above_the_fish_follows_and_the_fish_keeps_swimming() -> void:
	var source: AquariumModel = FishRig.model(
		FishRig.MEDIUM, FishRig.SAND, [Factory.fish(Ren.FISH, &"neon_tetra")]
	)
	_labels = Labels.open(self, source, Labels.settings_path(_dir), true)
	FishRig.advance(_labels.rig, 2.0)
	var node: Node3D = FishRig.node_of(_labels.rig, Ren.FISH)
	var pose: Transform3D = node.global_transform
	var command: Command = Names.command(Names.FISH_COMMAND, [source, Ren.FISH, "Nemo"])
	if command == null:
		return
	var history: CommandHistory = CommandHistory.new()
	for step: String in ["execute", "undo", "redo"]:
		if step == "execute":
			history.execute(command)
		else:
			history.call(step)
		assert_object(FishRig.node_of(_labels.rig, Ren.FISH)).is_same(node)
		assert_that(node.global_transform).is_equal(pose)
		var expected: String = "Nemo"
		if step == "undo":
			expected = str(TranslationServer.translate(FishDefaultName.key_for(Ren.FISH)))
		var label: Label3D = Labels.label_of(_labels, Ren.FISH)
		assert_str(label.atr(label.text)).override_failure_message(step).is_equal(expected)


func test_r3_a_nickname_of_only_invisible_characters_shows_the_default_name() -> void:
	var expected: String = str(TranslationServer.translate(FishDefaultName.key_for(Ren.FISH)))
	for text: String in [" ", Names.chr_of(0x200B), Names.chr_of(0x3000) + Names.chr_of(0xFEFF)]:
		var fish: FishInstance = Factory.fish(Ren.FISH, &"neon_tetra", 0, text)
		assert_str(Edit.shown_name(fish, self)).is_equal(expected)
		assert_str(fish.nickname).is_equal(text)


func test_u07_one_line_replaces_every_line_break_of_r1() -> void:
	for code: int in Names.BREAKS:
		(
			assert_str(FishNameText.one_line("a" + Names.chr_of(code) + "b"))
			. override_failure_message("U+%04X" % code)
			. is_equal("a b")
		)
	assert_str(FishNameText.one_line("a\r\nb")).is_equal("a b")


func test_r5_two_fish_may_have_the_same_name() -> void:
	var rig: Ren = Ren.make(self, Ren.FISH_SUBJECT)
	if not await rig.open() or not await rig.start():
		return
	await rig.type("Other")
	await rig.enter()
	assert_str(rig.stored()).is_equal("Other")
	assert_str(Fp.shown(Fp.name_button(rig.controls, Ren.FISH))).is_equal("Other")
	assert_str(Fp.shown(Fp.name_button(rig.controls, Ren.OTHER))).is_equal("Other")
	var kept: FishInstance = rig.model.get_fish(Ren.FISH)
	assert_str(String(kept.species_id)).is_equal("neon_tetra")
	assert_int(kept.variant).is_equal(0)
