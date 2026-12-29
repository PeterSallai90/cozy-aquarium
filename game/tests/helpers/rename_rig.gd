# gdlint: disable=max-public-methods
extends RefCounted
## Drives the rename controls of one panel (#69) inside real TankControls: the fish info card
## (subject FISH) or the Tank details panel (subject TANK). Names of the controls: name_api.gd.
## Test helper only.

const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const Names := preload("res://tests/helpers/name_api.gd")

const FISH_SUBJECT := "fish"
const TANK_SUBJECT := "tank"
const SUBJECTS: Array[String] = [FISH_SUBJECT, TANK_SUBJECT]
const FISH := "f0000001"
const OTHER := "f0000002"

var suite: GdUnitTestSuite = null
var subject: String = FISH_SUBJECT
var model: AquariumModel = null
var history: CommandHistory = null
var controls: Control = null


## A rig on a new model with two fish; `start_name` is the subject's name before the panel opens.
static func make(
	test_suite: GdUnitTestSuite, of_subject: String, start_name: String = ""
) -> RefCounted:
	var rig: RefCounted = new()
	rig.suite = test_suite
	rig.subject = of_subject
	rig.model = Fp.model_with_tank()
	rig.model.apply_insert_fish(Factory.fish(FISH, &"neon_tetra"), 0)
	rig.model.apply_insert_fish(Factory.fish(OTHER, &"angelfish", 0, "Other"), 1)
	rig.history = CommandHistory.new()
	if not start_name.is_empty():
		rig.set_stored(start_name)
	return rig


## Opens the controls and the panel of the subject. False (failed assert) without a RenameButton.
func open() -> bool:
	controls = await Fp.open_controls(suite, model, null, history)
	suite.auto_free(controls)
	await show_subject()
	if rename_button() == null:
		Names.fail("%s: the panel has no RenameButton" % subject)
		return false
	return true


## Removes the controls, so that another rig can be built in the same test.
func close() -> void:
	if is_instance_valid(controls):
		controls.free()


func frames() -> void:
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame


func show_subject() -> void:
	if subject == FISH_SUBJECT:
		await Fp.press_open(suite, controls)
		await Fp.click(suite, Fp.name_button(controls, FISH))
	else:
		await Ui.open_details(suite, controls)


# --- the model ------------------------------------------------------------------------------


func stored() -> String:
	if subject == TANK_SUBJECT:
		return model.get_aquarium_name()
	var fish: FishInstance = model.get_fish(FISH)
	return Names.MISSING if fish == null else fish.nickname


## Writes the name behind the back of the panel (as a load or a test setup would).
func set_stored(value: String) -> void:
	if subject == TANK_SUBJECT:
		model.apply_set_name(value)
		return
	var fish: FishInstance = model.get_fish(FISH).copy()
	fish.nickname = value
	model.apply_replace_fish(fish)


## What shows while the stored name is empty, in the current language.
func default_name() -> String:
	if subject == TANK_SUBJECT:
		return str(TranslationServer.translate("save.default_name"))
	return str(TranslationServer.translate(FishDefaultName.key_for(FISH)))


# --- nodes ----------------------------------------------------------------------------------


func panel() -> Control:
	if subject == FISH_SUBJECT:
		return Fp.panel_of(controls)
	return Ui.details(controls)


func part(node_name: String) -> Control:
	return panel().find_child(node_name, true, false) as Control


func rename_button() -> Button:
	return part("RenameButton") as Button


func field() -> LineEdit:
	return part("NameField") as LineEdit


func done() -> Button:
	return part("DoneButton") as Button


func cancel() -> Button:
	return part("CancelButton") as Button


func close_button() -> Button:
	return part("CloseButton") as Button


func is_field_open() -> bool:
	return field() != null and field().is_visible_in_tree()


func is_panel_open() -> bool:
	return panel().is_visible_in_tree()


func focus() -> Control:
	return controls.get_viewport().gui_get_focus_owner()


# --- driving --------------------------------------------------------------------------------


## Presses Rename. False (failed assert) when no field opens.
func start() -> bool:
	rename_button().pressed.emit()
	await frames()
	if not is_field_open():
		Names.fail("%s: Rename opened no NameField" % subject)
		return false
	return true


func press(button: Button) -> void:
	button.pressed.emit()
	await frames()


func type(text: String) -> void:
	Names.type(controls.get_viewport(), text)
	await frames()


func key(keycode: Key, ctrl: bool = false, shift: bool = false) -> void:
	Names.key(controls.get_viewport(), keycode, 0, ctrl, shift)
	await frames()


func enter() -> void:
	await key(KEY_ENTER)


func esc() -> void:
	await key(KEY_ESCAPE)


## Puts `text` into the open field as an edit (line breaks and all) and presses Done.
func confirm_text(text: String) -> void:
	field().text = text
	await press(done())


# --- what the player reads ------------------------------------------------------------------


## The visible Label of the panel that shows exactly this text; null when none does.
func label_showing(text: String) -> Label:
	for node: Node in panel().find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label.is_visible_in_tree() and Fp.shown(label) == text:
			return label
	return null


## Every place of the panel that shows the name shows `text`.
func assert_shows(text: String) -> void:
	var places: Dictionary = {}
	if subject == FISH_SUBJECT:
		places["card"] = Fp.shown(Fp.label(controls, "FishNameLabel"))
		places["row"] = Fp.shown(Fp.name_button(controls, FISH))
		places["remove tooltip"] = Fp.tooltip_of(Fp.remove_button(controls, FISH))
		var tooltip: String = str(TranslationServer.translate("fish.browser.remove.tooltip"))
		suite.assert_dict(places).is_equal(
			{"card": text, "row": text, "remove tooltip": tooltip % text}
		)
		return
	var label: Label = label_showing(text)
	(
		suite
		. assert_object(label)
		. override_failure_message("Tank details shows no label with '%s'" % text)
		. is_not_null()
	)
