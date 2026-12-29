extends GdUnitTestSuite
## #69 F2, F5, U1 (owner: developer): RenameFishCommand(model, uid, nickname). It stores what it
## is given (the UI cleans first), changes only the nickname and refuses an unknown uid or an
## unchanged value with no signal and no push_error (as RemoveFishCommand).

const Names := preload("res://tests/helpers/name_api.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const ModelState := preload("res://tests/helpers/model_state.gd")
const Recorder := preload("res://tests/helpers/signal_recorder.gd")

const FISH := "f0000001"
const OTHER := "f0000002"

var _model: AquariumModel = null
var _history: CommandHistory = null


func before_test() -> void:
	_model = AquariumModel.new("2026-11-01T12:00:00Z")
	_model.apply_insert_fish(Factory.fish(OTHER, &"angelfish", 1, "Other"), 0)
	_model.apply_insert_fish(Factory.fish(FISH, &"neon_tetra", 1, "Old"), 1)
	_history = CommandHistory.new()


func _rename(value: String, uid: String = FISH) -> Command:
	return Names.command(Names.FISH_COMMAND, [_model, uid, value])


func _nickname() -> String:
	return _model.get_fish(FISH).nickname


func _expected(value: String) -> Dictionary:
	var result: Dictionary = ModelState.snapshot(_model)
	result["fish"][1]["nickname"] = value
	return result


func test_f02_do_changes_only_the_nickname_with_one_signal() -> void:
	var command: Command = _rename("Nemo")
	if command == null:
		return
	var expected: Dictionary = _expected("Nemo")
	var recorder: Recorder = Recorder.new()
	recorder.watch(_model)
	assert_bool(_history.execute(command)).is_true()
	assert_dict(ModelState.snapshot(_model)).is_equal(expected)
	assert_array(Array(recorder.names())).is_equal(["fish_changed"])
	assert_array(recorder.args_of(0)).is_equal([FISH, 1])
	assert_int(_history.get_undo_count()).is_equal(1)


func test_u01_undo_and_redo_restore_the_exact_values_also_empty_and_over_long() -> void:
	for previous: String in ["", "  two\r\nlines  ", "x".repeat(100)]:
		var fish: FishInstance = _model.get_fish(FISH).copy()
		fish.nickname = previous
		_model.apply_replace_fish(fish)
		var command: Command = _rename("Nemo")
		if command == null:
			return
		assert_bool(_history.execute(command)).is_true()
		assert_bool(_history.undo()).is_true()
		assert_str(_nickname()).is_equal(previous)
		assert_bool(_history.redo()).is_true()
		assert_str(_nickname()).is_equal("Nemo")
		_history.undo()


func test_f05_an_empty_value_clears_the_nickname() -> void:
	var command: Command = _rename("")
	if command == null:
		return
	assert_bool(_history.execute(command)).is_true()
	assert_str(_nickname()).is_equal("")


func test_f02_the_command_stores_what_it_is_given_uncut() -> void:
	var command: Command = _rename(" " + "y".repeat(60))
	if command == null:
		return
	_history.execute(command)
	assert_str(_nickname()).is_equal(" " + "y".repeat(60))


func test_r5_the_name_of_another_fish_is_accepted() -> void:
	var command: Command = _rename("Other")
	if command == null:
		return
	assert_bool(_history.execute(command)).is_true()
	assert_str(_nickname()).is_equal("Other")


func test_f04_an_unchanged_value_and_an_unknown_uid_are_refused() -> void:
	for arguments: Array in [["Old", FISH], ["Nemo", "deadbeef"]]:
		var command: Command = _rename(arguments[0], arguments[1])
		if command == null:
			return
		var previous: Dictionary = ModelState.snapshot(_model)
		var recorder: Recorder = Recorder.new()
		recorder.watch(_model)
		assert_bool(_history.execute(command)).is_false()
		assert_array(Array(recorder.names())).is_empty()
		assert_dict(ModelState.snapshot(_model)).is_equal(previous)
		assert_int(_history.get_undo_count()).is_equal(0)
