extends GdUnitTestSuite
## #181 AC 28 (b) (owner: developer; the test is the tester's): the Mode 2 fields of a species
## have no Mode 1 effect (D14, D16). The goldfish is added through the fish panel (the placeholder
## of #36) to a tank that holds a neon tetra, a guppy and an otocinclus, once with the real
## goldfish data (catalog A) and once with its temp_min_c / temp_max_c (26 / 30), min_tank_litres
## (999), bioload (99.0) and incompatible_with (emptied) replaced (catalog B). Both runs, in the
## 25 L tank (tank_small_1) and in tank_medium_1, must give an identical:
## - model fish list (uid, species id, variant, nickname, count);
## - model signal names and arguments;
## - EventBus signal names (command arguments by their class);
## - panel state: the Species_<id> buttons (text, pressed, disabled), the card labels, the Add
##   button (disabled, text, tooltip), the count label, the tank rows, the empty-tank label, the
##   Close button, and a dump of every Control under the panel (path, class, visible in tree,
##   text, tooltip, disabled), so a future message or status node shows up as a difference.
## Run A must also add 4 fish with the goldfish present, keep undo available and log no
## push_error or push_warning. FishView is not used: a goldfish pinned in the 25 L tank is a
## geometric effect of fish_zones.gd, not a Mode 2 effect, and is not judged here.

const Fp := preload("res://tests/helpers/fish_panel_rig.gd")
const Api := preload("res://tests/helpers/fish_api.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const Recorder := preload("res://tests/helpers/signal_recorder.gd")
const EngineOutput := preload("res://tests/helpers/engine_output.gd")

const SMALL := &"tank_small_1"
const MEDIUM := &"tank_medium_1"
const SEED := 5
const UID_SEED := 3

var _saved_locale: String = ""
var _language_state: Dictionary = {}


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("fish_mode2_neutral")
	TranslationServer.set_locale("en")


func after_test() -> void:
	Ui.end_language_isolation(_language_state, _saved_locale)


## The shipped definitions; with `changed` the goldfish is a duplicate with other Mode 2 values.
func _catalog(changed: bool) -> RefCounted:
	var list: Array = []
	for id: StringName in Api.IDS:
		var source: Resource = Api.species(id)
		if source == null:
			return null
		if changed and id == Api.GOLDFISH:
			var copy: Resource = source.duplicate() as Resource
			copy.set("temp_min_c", 26.0)
			copy.set("temp_max_c", 30.0)
			copy.set("min_tank_litres", 999)
			copy.set("bioload", 99.0)
			var nobody: Array[StringName] = []
			copy.set("incompatible_with", nobody)
			list.append(copy)
		else:
			list.append(source)
	return Fp.catalog_of(list)


func _plain(value: Variant) -> Variant:
	if value is Object:
		var script: Script = (value as Object).get_script() as Script
		if script != null:
			return String(script.get_global_name())
		return (value as Object).get_class()
	return value


func _plain_list(values: Array) -> Array:
	var result: Array = []
	for value: Variant in values:
		result.append(_plain(value))
	return result


func _signals_of(recorder: Recorder) -> Array:
	var result: Array = []
	for index: int in recorder.count():
		result.append([recorder.events[index][0], _plain_list(recorder.args_of(index))])
	return result


## Every Control under the panel: path, class, visible in tree, text, tooltip, disabled.
func _dump(panel: Control) -> Array:
	var result: Array = []
	var nodes: Array[Node] = panel.find_children("*", "Control", true, false)
	nodes.push_front(panel)
	# Engine-named nodes carry an instance counter (@TextureRect@19833); keep them, drop the number.
	var counter: RegEx = RegEx.create_from_string(r"@(\w+)@\d+")
	for node: Node in nodes:
		var control: Control = node as Control
		var entry: Dictionary = {
			"path": counter.sub(str(panel.get_path_to(control)), "@$1@", true),
			"class": control.get_class(),
			"visible": control.is_visible_in_tree(),
			"tooltip": control.tooltip_text,
		}
		if control is Label:
			entry["text"] = (control as Label).text
		if control is Button:
			entry["text"] = (control as Button).text
			entry["disabled"] = (control as Button).disabled
			entry["pressed"] = (control as Button).button_pressed
		result.append(entry)
	return result


func _named(panel: Control, names: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for node_name: String in names:
		var control: Control = Fp.control(panel, node_name)
		result[node_name] = {} if control == null else _plain_text(control)
	return result


func _plain_text(control: Control) -> Dictionary:
	var entry: Dictionary = {
		"visible": control.is_visible_in_tree(), "tooltip": control.tooltip_text
	}
	if control is Label:
		entry["text"] = (control as Label).text
	if control is Button:
		entry["text"] = (control as Button).text
		entry["disabled"] = (control as Button).disabled
	return entry


func _add_species(panel: Control, id: StringName) -> void:
	await Fp.select_species(self, panel, id)
	await Fp.click(self, Fp.add_button(panel))


## Runs the scenario once and returns everything that is compared (and the raw model).
func _run(changed: bool, tank_id: StringName) -> Dictionary:
	var catalog: RefCounted = _catalog(changed)
	if catalog == null:
		return {}
	var model: AquariumModel = Fp.model_with_tank()
	model.apply_set_tank_id(tank_id)
	var history: CommandHistory = CommandHistory.new()
	EventBus.bind_history(history)
	var panel: Control = await Fp.open_panel_alone(
		self, model, history, catalog, UidGenerator.new(UID_SEED), Fp.seeded_rng(SEED)
	)
	if panel == null:
		EventBus.unbind_history()
		return {}
	var seen: Dictionary = {}
	for id: StringName in [Api.NEON, Api.GUPPY, Api.OTO]:
		await _add_species(panel, id)
	var model_events: Recorder = Recorder.new()
	model_events.watch(model)
	var bus_events: Recorder = Recorder.new()
	bus_events.watch(EventBus)
	await Fp.select_species(self, panel, Api.GOLDFISH)
	var before_add: Dictionary = _named(panel, ["AddButton", "CloseButton"])
	var output: Dictionary = await EngineOutput.capture(
		func() -> void: await Fp.click(self, Fp.add_button(panel))
	)
	await Fp.frames(self, 4)
	var fish: Array = []
	for entry: FishInstance in model.get_fish_list():
		fish.append([entry.uid, str(entry.species_id), entry.variant, entry.nickname])
	seen = {
		"fish": fish,
		"count": model.get_fish_count(),
		"model_signals": _signals_of(model_events),
		"bus_signals": _signals_of(bus_events),
		"before_add": before_add,
		"species_buttons":
		_named(
			panel,
			[
				"Species_%s" % Api.GOLDFISH,
				"Species_%s" % Api.NEON,
				"Species_%s" % Api.GUPPY,
				"Species_%s" % Api.OTO,
			]
		),
		"card":
		_named(
			panel,
			[
				"CommonNameLabel",
				"LatinLabel",
				"DescriptionLabel",
				"LengthValue",
				"ZoneValue",
				"FishNameLabel",
			]
		),
		"controls": _named(panel, ["AddButton", "CountLabel", "EmptyTankLabel", "CloseButton"]),
		"rows": Fp.row_uids(panel),
		"dump": _dump(panel),
		"output": output,
		"can_undo": history.get_undo_count(),
		"species_listed": Fp.species_ids(panel),
	}
	EventBus.unbind_history()
	panel.queue_free()
	await Fp.frames(self, 2)
	return seen


func _compare(tank_id: StringName) -> void:
	var real: Dictionary = await _run(false, tank_id)
	var other: Dictionary = await _run(true, tank_id)
	(
		assert_bool(real.is_empty() or other.is_empty())
		. override_failure_message("the fish panel or the 15 species are missing")
		. is_false()
	)
	if real.is_empty() or other.is_empty():
		return
	for key: String in real:
		(
			assert_bool(real[key] == other[key])
			. override_failure_message(
				(
					"%s: %s differs with other Mode 2 values:\nA: %s\nB: %s"
					% [tank_id, key, real[key], other[key]]
				)
			)
			. is_true()
		)
	# Absolute checks on run A: four fish, the goldfish among them, undo available, no log output.
	assert_int(int(real["count"])).is_equal(4)
	var species_ids: Array[String] = []
	for entry: Array in real["fish"]:
		species_ids.append(str(entry[1]))
	assert_array(species_ids).contains(["goldfish"])
	assert_int(int(real["can_undo"])).is_equal(4)
	var output: Dictionary = real["output"]
	assert_dict(output["errors"]).is_empty()
	assert_dict(output["warnings"]).is_empty()


func test_181_ac28_the_goldfish_beside_neon_guppy_and_otocinclus_is_the_same_in_a_medium_tank(
) -> void:
	await _compare(MEDIUM)


func test_181_ac28_the_goldfish_beside_neon_guppy_and_otocinclus_is_the_same_in_the_25_l_tank(
) -> void:
	await _compare(SMALL)


func test_181_ac28_the_panel_shows_no_message_or_status_node_for_the_goldfish() -> void:
	var run: Dictionary = await _run(false, MEDIUM)
	assert_bool(run.is_empty()).override_failure_message("the fish panel is missing").is_false()
	if run.is_empty():
		return
	# The placeholder of #36 has no message or status node: every visible Label is one of the
	# parts the plan names, and no part is a refusal or a warning text.
	var allowed: PackedStringArray = [
		"TitleLabel",
		"SpeciesHeading",
		"InTankHeading",
		"CountLabel",
		"EmptyTankLabel",
		"FishNameLabel",
		"CommonNameLabel",
		"LatinLabel",
		"DescriptionLabel",
		"LengthCaption",
		"LengthValue",
		"ZoneCaption",
		"ZoneValue",
		"SpeciesLabel",
	]
	for entry: Dictionary in run["dump"]:
		if entry["class"] != "Label" or not entry["visible"]:
			continue
		var node_name: String = str(entry["path"]).get_file()
		(
			assert_bool(allowed.has(node_name))
			. override_failure_message(
				(
					"an unexpected label %s (%s): a message or status node?"
					% [entry["path"], entry.get("text", "")]
				)
			)
			. is_true()
		)
	for entry: Dictionary in run["dump"]:
		var text: String = str(entry.get("text", "")).to_lower()
		for word: String in ["incompatible", "warning", "too cold", "tropical", "not recommended"]:
			(
				assert_bool(text.contains(word))
				. override_failure_message("%s shows '%s'" % [entry["path"], word])
				. is_false()
			)
