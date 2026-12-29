extends GdUnitTestSuite
## #69 A2, A3, U1 (owner: developer): RenameAquariumCommand(model, name). It stores what it is
## given, changes only the aquarium name and refuses an unchanged value with no signal.

const Names := preload("res://tests/helpers/name_api.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const ModelState := preload("res://tests/helpers/model_state.gd")
const Recorder := preload("res://tests/helpers/signal_recorder.gd")

var _model: AquariumModel = null
var _history: CommandHistory = null


func before_test() -> void:
	_model = AquariumModel.new("2026-11-01T12:00:00Z")
	_model.apply_insert_fish(Factory.fish("f0000001", &"neon_tetra", 1, "Old"), 0)
	_model.apply_set_name("Old")
	_history = CommandHistory.new()


func _rename(value: String) -> Command:
	return Names.command(Names.AQUARIUM_COMMAND, [_model, value])


func test_a02_do_changes_only_the_name_with_one_signal() -> void:
	var command: Command = _rename("Lagoon")
	if command == null:
		return
	var expected: Dictionary = ModelState.snapshot(_model)
	expected["aquarium_name"] = "Lagoon"
	var recorder: Recorder = Recorder.new()
	recorder.watch(_model)
	assert_bool(_history.execute(command)).is_true()
	assert_dict(ModelState.snapshot(_model)).is_equal(expected)
	assert_array(Array(recorder.names())).is_equal(["name_changed"])
	assert_array(recorder.args_of(0)).is_equal(["Lagoon"])
	assert_int(_history.get_undo_count()).is_equal(1)


func test_u01_undo_and_redo_restore_the_exact_values_also_empty_and_over_long() -> void:
	for previous: String in ["", "  two\r\nlines  ", "x".repeat(100)]:
		_model.apply_set_name(previous)
		var command: Command = _rename("Lagoon")
		if command == null:
			return
		assert_bool(_history.execute(command)).is_true()
		assert_bool(_history.undo()).is_true()
		assert_str(_model.get_aquarium_name()).is_equal(previous)
		assert_bool(_history.redo()).is_true()
		assert_str(_model.get_aquarium_name()).is_equal("Lagoon")
		_history.undo()


func test_a02_an_empty_value_clears_the_name() -> void:
	var command: Command = _rename("")
	if command == null:
		return
	assert_bool(_history.execute(command)).is_true()
	assert_str(_model.get_aquarium_name()).is_equal("")


func test_f04_an_unchanged_value_is_refused() -> void:
	var command: Command = _rename("Old")
	if command == null:
		return
	var recorder: Recorder = Recorder.new()
	recorder.watch(_model)
	assert_bool(_history.execute(command)).is_false()
	assert_array(Array(recorder.names())).is_empty()
	assert_int(_history.get_undo_count()).is_equal(0)
