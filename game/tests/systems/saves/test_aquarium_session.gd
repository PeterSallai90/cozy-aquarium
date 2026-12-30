# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214: AquariumSession (A2, A3, A7 signal order, A8, A9, A12, A15, A17, A19, A20), on a fresh
## model as main.gd makes it and an injected folder below user://test_saves/.

const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const ModelState := preload("res://tests/helpers/model_state.gd")
const SignalRecorder := preload("res://tests/helpers/signal_recorder.gd")
const RenameCommand := preload("res://tests/helpers/commands/rename_command.gd")
const ErrorContains := preload("res://tests/helpers/error_contains.gd")
const Sub := preload("res://tests/helpers/substrate_api.gd")

var _dir: String = ""
var _stamp: String = Slots.STAMP
var _refuse_remove: bool = false
var _model: AquariumModel = null
var _history: CommandHistory = null
var _slots: RefCounted = null
var _session: RefCounted = null
var _events: Array[String] = []


func before_test() -> void:
	_dir = SaveFixtures.make_dir("session")
	_stamp = Slots.STAMP
	_refuse_remove = false
	_events = []


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A session on a new aquarium; false (with a failed assert) while a class is missing.
func _start(folder: String = "") -> bool:
	_model = AquariumModel.new()
	SubstrateSetup.apply_default(_model, SubstrateCatalog.load_dir())
	_history = CommandHistory.new()
	var clock: Callable = func() -> String: return _stamp
	var store: SaveStore = SaveStore.new(clock, null, SubstrateCatalog.load_dir())
	var remover: Callable = func(path: String) -> Error:
		return ERR_CANT_CREATE if _refuse_remove else DirAccess.remove_absolute(path)
	_slots = Slots.slots(_dir if folder == "" else folder, store, remover)
	var exists: bool = _slots != null and ResourceLoader.exists(Slots.SESSION_SCRIPT)
	assert_bool(exists).override_failure_message("SaveSlots or AquariumSession missing").is_true()
	if not exists:
		return false
	var script: GDScript = load(Slots.SESSION_SCRIPT) as GDScript
	_session = script.new(_model, _history, _slots, store)
	return true


func _save() -> SaveResult:
	return _session.call("save")


func _save_new() -> SaveResult:
	var there: bool = _session.has_method("save_new")
	assert_bool(there).override_failure_message("save_new() is missing").is_true()
	if not there:
		return SaveResult.failure(SaveResult.Kind.INTERNAL, "no save_new")
	return _session.call("save_new")


func _load(file_name: String) -> SaveResult:
	return _session.call("load_slot", file_name)


func _unsaved() -> bool:
	return _session.call("is_unsaved")


func _own() -> String:
	return _session.call("get_own_slot")


func _asks(file_name: String) -> String:
	var script: GDScript = _session.get_script()
	var questions: Dictionary = script.get_script_constant_map().get("Question", {})
	var value: Variant = _session.call("question_for_load", file_name)
	return str(questions.find_key(value))


func _rename(new_name: String) -> void:
	_history.execute(RenameCommand.new(_model, new_name))


func _stored_name(file_name: String) -> String:
	return str(SaveFixtures.read_json(_dir.path_join(file_name)).get("name", "<no file>"))


func _block_write(file_name: String) -> void:
	SaveFixtures.write_text(_dir.path_join(file_name + ".tmp").path_join("keep.txt"), "x")


func _files() -> Array[String]:
	var result: Array[String] = []
	result.assign(Array(SaveFixtures.listing(_dir)))
	return result


# --- A2, A3: save and save as new -------------------------------------------------------------


func test_a02_the_first_save_writes_one_new_slot_and_keeps_the_undo_history() -> void:
	if not _start():
		return
	_rename("Mine")
	assert_str(_own()).is_equal("")
	assert_int(_save().kind).is_equal(SaveResult.Kind.OK)
	assert_array(_files()).is_equal([_own()])
	assert_str(_stored_name(_own())).is_equal("Mine")
	assert_bool(_unsaved()).is_false()
	assert_int(_history.get_undo_count()).is_equal(1)
	assert_bool(_history.undo()).is_true()
	assert_str(_model.get_aquarium_name()).is_equal("")


func test_a02_save_works_at_any_time_also_without_a_change() -> void:
	if not _start():
		return
	assert_int(_save().kind).is_equal(SaveResult.Kind.OK)
	assert_int(_files().size()).is_equal(1)


func test_a03_save_overwrites_the_own_slot() -> void:
	if not _start():
		return
	_save()
	var own: String = _own()
	_rename("Second")
	_stamp = Slots.NEWER
	assert_int(_save().kind).is_equal(SaveResult.Kind.OK)
	assert_array(_files()).is_equal([own])
	assert_str(_stored_name(own)).is_equal("Second")
	assert_str(_own()).is_equal(own)


func test_a03_save_as_new_makes_a_new_slot_and_later_saves_go_to_the_copy() -> void:
	if not _start():
		return
	_rename("Original")
	_save()
	var original: String = _own()
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(original))
	assert_int(_save_new().kind).is_equal(SaveResult.Kind.OK)
	var copy: String = _own()
	assert_str(copy).is_not_equal(original)
	assert_int(_files().size()).is_equal(2)
	_rename("Changed")
	_save()
	assert_str(_stored_name(copy)).is_equal("Changed")
	assert_bool(SaveFixtures.read_bytes(_dir.path_join(original)) == bytes).is_true()


func test_a03_save_as_new_without_an_own_slot_makes_the_first_slot() -> void:
	if not _start():
		return
	assert_int(_save_new().kind).is_equal(SaveResult.Kind.OK)
	assert_array(_files()).is_equal([_own()])


# --- A7: load -------------------------------------------------------------------------------


func test_a07_a_load_replaces_the_aquarium_and_then_says_it_is_open() -> void:
	if not _start():
		return
	(
		assert_bool(EventBus.has_signal("aquarium_opened"))
		. override_failure_message("EventBus.aquarium_opened is missing")
		. is_true()
	)
	if not EventBus.has_signal("aquarium_opened"):
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_rename("Mine")
	var on_reset: Callable = func() -> void: _events.append("model_reset")
	var changed: Callable = func(can_undo: bool, can_redo: bool) -> void:
		_events.append("history_changed %s %s" % [can_undo, can_redo])
	var opened: Callable = func() -> void: _events.append("aquarium_opened")
	_model.model_reset.connect(on_reset)
	_history.history_changed.connect(changed)
	EventBus.connect("aquarium_opened", opened)
	var result: SaveResult = _load("other.json")
	EventBus.disconnect("aquarium_opened", opened)
	assert_int(result.kind).is_equal(SaveResult.Kind.OK)
	assert_array(_events).is_equal(
		["model_reset", "history_changed false false", "aquarium_opened"]
	)
	assert_str(_model.get_aquarium_name()).is_equal("Other")
	assert_str(_own()).is_equal("other.json")
	assert_bool(_unsaved()).is_false()
	assert_bool(_history.can_undo()).is_false()


func test_a10_a_failed_load_changes_nothing_and_sends_no_signal() -> void:
	if not _start():
		return
	_save()
	var own: String = _own()
	_rename("Kept")
	Slots.write_damaged(_dir, "damaged.json")
	Slots.write_newer(_dir, "newer.json")
	var expected: Dictionary = {
		"damaged.json": SaveResult.Kind.DAMAGED,
		"newer.json": SaveResult.Kind.NEWER_VERSION,
		"gone.json": SaveResult.Kind.NOT_FOUND,
	}
	var before_state: Dictionary = ModelState.snapshot(_model)
	var files: Dictionary = Slots.snapshot(_dir)
	var recorder: SignalRecorder = SignalRecorder.new()
	recorder.watch(_model)
	var opened: Callable = func() -> void: _events.append("aquarium_opened")
	if EventBus.has_signal("aquarium_opened"):
		EventBus.connect("aquarium_opened", opened)
	for file_name: String in expected:
		assert_int(_load(file_name).kind).is_equal(expected[file_name])
	if EventBus.has_signal("aquarium_opened"):
		EventBus.disconnect("aquarium_opened", opened)
	assert_dict(ModelState.snapshot(_model)).is_equal(before_state)
	assert_array(recorder.events).is_empty()
	assert_array(_events).is_empty()
	assert_int(_history.get_undo_count()).is_equal(1)
	assert_str(_own()).is_equal(own)
	assert_bool(_unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


# --- A8, A17: what a load asks ----------------------------------------------------------------


func test_a20_a_new_start_has_nothing_to_lose_and_asks_nothing() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	assert_bool(_unsaved()).is_false()
	assert_str(_asks("other.json")).is_equal("NONE")


func test_a08_an_unsaved_aquarium_without_a_slot_is_asked_before_a_load() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_rename("Mine")
	assert_str(_asks("other.json")).is_equal("LOAD")


func test_a08_a17_another_slot_and_the_own_slot_get_the_same_load_question() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_save()
	assert_str(_asks("other.json")).is_equal("NONE")
	assert_str(_asks(_own())).is_equal("NONE")
	_rename("Changed")
	assert_str(_asks("other.json")).is_equal("LOAD")
	assert_str(_asks(_own())).is_equal("LOAD")


func test_a17_loading_the_own_slot_brings_back_the_last_save() -> void:
	if not _start():
		return
	_rename("Saved name")
	_save()
	_rename("Later name")
	assert_int(_load(_own()).kind).is_equal(SaveResult.Kind.OK)
	assert_str(_model.get_aquarium_name()).is_equal("Saved name")
	assert_bool(_unsaved()).is_false()


# --- A9, A18: delete --------------------------------------------------------------------------


func test_a09_deleting_the_own_slot_keeps_the_aquarium_open_and_unsaved() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_rename("Mine")
	_save()
	var own: String = _own()
	assert_bool(Slots.succeeded(_session.call("delete_slot", own))).is_true()
	assert_array(_files()).is_equal(["other.json"])
	assert_str(_model.get_aquarium_name()).is_equal("Mine")
	assert_str(_own()).is_equal("")
	assert_bool(_unsaved()).is_true()
	assert_str(_asks("other.json")).is_equal("LOAD")
	_save()
	assert_str(_own()).is_not_equal(own)


func test_a09_deleting_another_slot_keeps_the_link_and_the_saved_state() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_save()
	var own: String = _own()
	_session.call("delete_slot", "other.json")
	assert_str(_own()).is_equal(own)
	assert_bool(_unsaved()).is_false()


func test_a18_a_failed_delete_of_the_own_slot_keeps_the_link() -> void:
	if not _start():
		return
	_save()
	var own: String = _own()
	_refuse_remove = true
	assert_bool(Slots.succeeded(_session.call("delete_slot", own))).is_false()
	assert_str(_own()).is_equal(own)
	assert_bool(_unsaved()).is_false()
	assert_array(_files()).is_equal([own])


# --- A12: failures ----------------------------------------------------------------------------


func test_a12_a_failed_first_save_links_no_slot_and_stays_unsaved() -> void:
	var blocker: String = _dir.path_join("not_a_folder")
	SaveFixtures.write_text(blocker, "a file where the save folder should be")
	if not _start(blocker):
		return
	_rename("Mine")
	assert_int(_save().kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_str(_own()).is_equal("")
	assert_bool(_unsaved()).is_true()
	assert_int(_save_new().kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_str(_own()).is_equal("")
	assert_array(_files()).is_equal(["not_a_folder"])


func test_a12_a_failed_save_keeps_the_old_content_the_link_and_unsaved() -> void:
	if not _start():
		return
	_rename("Old")
	_save()
	var own: String = _own()
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(own))
	_rename("New")
	_block_write(own)
	assert_int(_save().kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_str(_own()).is_equal(own)
	assert_bool(_unsaved()).is_true()
	assert_bool(SaveFixtures.read_bytes(_dir.path_join(own)) == bytes).is_true()


func test_a12_a_failed_save_as_new_keeps_the_old_slot_as_own_slot() -> void:
	if not _start():
		return
	_save()
	var own: String = _own()
	_rename("New")
	_stamp = "not a stamp"
	assert_int(_save_new().kind).is_equal(SaveResult.Kind.INTERNAL)
	assert_str(_own()).is_equal(own)
	assert_bool(_unsaved()).is_true()
	assert_array(_files()).is_equal([own])
	_stamp = Slots.NEWER
	_save()
	assert_array(_files()).is_equal([own])
	assert_str(_stored_name(own)).is_equal("New")


# --- A15: rename ------------------------------------------------------------------------------


func test_a15_a_rename_makes_it_unsaved_and_touches_no_file() -> void:
	if not _start():
		return
	_rename("First")
	_save()
	var files: Dictionary = Slots.snapshot(_dir)
	_rename("Renamed")
	assert_bool(_unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_a15_the_list_has_the_new_name_after_a_save_and_undo_keeps_the_saved_one() -> void:
	if not _start():
		return
	_rename("First")
	_save()
	Slots.list(_slots)
	_rename("Renamed to something longer")
	_stamp = Slots.NEWER
	_save()
	var info: Object = Slots.info_of(_slots, _own())
	assert_str(info.get("aquarium_name")).is_equal("Renamed to something longer")
	var files: Dictionary = Slots.snapshot(_dir)
	_history.undo()
	assert_str(_model.get_aquarium_name()).is_equal("First")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


# --- A19: a newer file is never written over ----------------------------------------------------


func test_a19_save_leaves_a_newer_own_file_alone_and_takes_a_new_slot() -> void:
	if not _start():
		return
	_save()
	var own: String = _own()
	Slots.write_newer(_dir, own)
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(own))
	_rename("Mine")
	assert_int(_save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(_own()).is_not_equal(own)
	assert_str(_stored_name(_own())).is_equal("Mine")
	assert_bool(SaveFixtures.read_bytes(_dir.path_join(own)) == bytes).is_true()
	assert_int(_files().size()).is_equal(2)


# --- damaged own slot (technical plan section 7) ------------------------------------------------
# BA decision on #214 (2026-12-23): Save overwrites a damaged own slot, as A3 says; only a file
# from a newer game version gets a new slot (A19).


func test_a03_save_overwrites_the_own_slot_when_its_file_became_damaged() -> void:
	if not _start():
		return
	_save()
	var own: String = _own()
	Slots.write_damaged(_dir, own)
	_rename("Mine")
	assert_int(_save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(_own()).is_equal(own)
	assert_array(_files()).is_equal([own])
	assert_str(_stored_name(own)).is_equal("Mine")


# --- A20: unsaved is judged by content ----------------------------------------------------------


func test_a20_save_change_undo_is_saved_again() -> void:
	if not _start():
		return
	_save()
	_rename("Change")
	assert_bool(_unsaved()).is_true()
	_history.undo()
	assert_bool(_unsaved()).is_false()


func test_a20_save_change_undo_and_a_different_change_is_unsaved() -> void:
	if not _start():
		return
	_save()
	_rename("Change")
	_history.undo()
	_rename("Different")
	assert_int(_history.get_undo_count()).is_equal(1)
	assert_bool(_unsaved()).is_true()


func test_a20_the_save_time_alone_does_not_make_it_unsaved() -> void:
	if not _start():
		return
	_save()
	_stamp = Slots.NEWER
	assert_bool(_unsaved()).is_false()


func test_a20_a_loaded_aquarium_with_a_replaced_substrate_is_saved() -> void:
	if not _start():
		return
	var data: Dictionary = SaveFixtures.base_dict()
	data["tank_id"] = "tank_medium_1"
	data["substrate"]["id"] = "no_such_substrate"
	data["items"] = []
	data["fish"] = []
	SaveFixtures.write_bytes(_dir.path_join("old.json"), SaveFixtures.to_bytes(data))
	var results: Array[SaveResult] = []
	# ADR 0010: the fallback says so once.
	(
		assert_error(func() -> void: results.append(_load("old.json")))
		. is_push_warning(ErrorContains.new(Sub.WARN_UNKNOWN_ID))
	)
	assert_int(results.size()).is_equal(1)
	if results.size() != 1:
		return
	assert_int(results[0].kind).is_equal(SaveResult.Kind.OK)
	assert_that(_model.get_substrate_id()).is_equal(Sub.SAND)
	assert_bool(_unsaved()).is_false()
