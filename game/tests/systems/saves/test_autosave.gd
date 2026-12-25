# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #215: what a tick of the autosave writes and deletes (B1, B2, B6, B7, B9) and what the player
## may do while it runs on its worker thread. The recovery cases are in
## test_autosave_recovery.gd, the timer in test_autosaver.gd.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const ModelState := preload("res://tests/helpers/model_state.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const PlacementApi := preload("res://tests/helpers/placement_api.gd")

const AUTOSAVE := Rig.AUTOSAVE
const LINK := Rig.LINK
const STONE := "a0000001"
const FISH := "f0000001"

var _dir: String = ""
var _r: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave")
	_r = Rig.new()


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A saved aquarium "Saved" that was changed to "Work" and autosaved. Returns the own slot.
func _saved_and_autosaved() -> String:
	_r.rename("Saved")
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.OK)
	_r.rename("Work")
	assert_str(_r.tick()).is_equal("WRITTEN")
	return _r.own()


func _other_slot() -> void:
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)


func _assert_no_autosave() -> void:
	for file_name: String in [AUTOSAVE, LINK, AUTOSAVE + ".tmp"]:
		var there: bool = _r.exists(file_name)
		assert_bool(there).override_failure_message("%s is still there" % file_name).is_false()


# --- B1, B2 ---------------------------------------------------------------------------------


func test_b01_a_tick_on_an_unsaved_aquarium_writes_the_autosave() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")
	assert_array(_r.files()).contains([AUTOSAVE])
	assert_bool(_r.exists(AUTOSAVE + ".tmp")).is_false()


func test_b01_a_tick_on_a_new_untouched_aquarium_writes_and_creates_nothing() -> void:
	var folder: String = _dir.path_join("never_made")
	if not _r.start(folder):
		return
	assert_str(_r.tick()).is_equal("NOTHING")
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()


func test_b01_a_tick_on_a_saved_aquarium_writes_nothing() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	_r.save()
	var files: Dictionary = Slots.snapshot(_dir)
	assert_str(_r.tick()).is_equal("NOTHING")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_b01_the_next_tick_replaces_the_autosave_with_the_newer_work() -> void:
	if not _r.start(_dir):
		return
	_r.rename("First")
	_r.tick()
	_r.rename("Second")
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Second")


func test_b02_a_tick_changes_no_manual_slot_no_unsaved_state_and_no_history() -> void:
	if not _r.start(_dir):
		return
	_other_slot()
	_r.rename("Saved")
	_r.save()
	var own: String = _r.own()
	_r.rename("Work")
	_r.rename("Undone")
	_r.history.undo()
	var own_bytes: PackedByteArray = _r.bytes(own)
	var other_bytes: PackedByteArray = _r.bytes("other.json")
	var state: Dictionary = ModelState.snapshot(_r.model)
	var undo_count: int = _r.history.get_undo_count()
	_r.stamp = Slots.NEWER
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_bool(_r.bytes(own) == own_bytes).is_true()
	assert_bool(_r.bytes("other.json") == other_bytes).is_true()
	assert_array(_r.files()).contains_exactly_in_any_order([own, "other.json", AUTOSAVE, LINK])
	assert_bool(_r.unsaved()).is_true()
	assert_str(_r.own()).is_equal(own)
	assert_dict(ModelState.snapshot(_r.model)).is_equal(state)
	assert_int(_r.history.get_undo_count()).is_equal(undo_count)
	assert_bool(_r.history.can_redo()).is_true()


func test_b04_the_link_names_the_own_slot_and_the_autosave_it_belongs_to() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	assert_dict(_r.link()).is_equal(
		{"slot": own, "sha256": FileAccess.get_sha256(_r.path(AUTOSAVE))}
	)
	assert_str(_r.slots.call("read_link")).is_equal(own)


func test_b04_an_autosave_of_an_aquarium_without_a_slot_has_no_link() -> void:
	if not _r.start(_dir):
		return
	Rig.write_link(_dir, "slot_00000001.json", "0".repeat(64))
	_r.rename("Never saved")
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_str(_r.slots.call("read_link")).is_equal("")


# --- B6: the autosave goes when its work is saved or given up ---------------------------------


func test_b06_save_deletes_the_autosave_and_its_link() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.OK)
	_assert_no_autosave()
	assert_array(_r.files()).is_equal([own])
	assert_str(_r.stored_name(own)).is_equal("Work")


func test_b06_save_a_copy_deletes_the_autosave() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	_r.tick()
	assert_int(_r.save_copy().kind).is_equal(SaveResult.Kind.OK)
	_assert_no_autosave()
	assert_array(_r.files()).is_equal([_r.own()])


func test_b06_loading_a_manual_slot_deletes_it_after_the_new_aquarium_is_in_place() -> void:
	if not _r.start(_dir):
		return
	_other_slot()
	_r.rename("Given up")
	_r.tick()
	EventBus.aquarium_opened.connect(_r.probe)
	var result: SaveResult = _r.load_slot("other.json")
	EventBus.aquarium_opened.disconnect(_r.probe)
	assert_int(result.kind).is_equal(SaveResult.Kind.OK)
	# Not started from inside the load (B5), and the file was still there.
	assert_array(_r.probed).is_equal([[false, true]])
	_assert_no_autosave()


func test_b06_undo_and_the_next_tick_deletes_the_autosave() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	_r.history.undo()
	assert_str(_r.tick()).is_equal("DELETED")
	_assert_no_autosave()
	assert_array(_r.files()).is_equal([own])


func test_b06_undo_and_then_loading_another_slot_leaves_no_stale_autosave() -> void:
	if not _r.start(_dir):
		return
	_other_slot()
	_saved_and_autosaved()
	_r.history.undo()
	assert_int(_r.load_slot("other.json").kind).is_equal(SaveResult.Kind.OK)
	_assert_no_autosave()


func test_b06_undo_and_then_leaving_leaves_no_stale_autosave() -> void:
	if not _r.start(_dir):
		return
	_saved_and_autosaved()
	_r.history.undo()
	_r.leave()
	_assert_no_autosave()


func test_b06_leaving_with_unsaved_work_keeps_the_autosave_and_writes_nothing() -> void:
	if not _r.start(_dir):
		return
	_saved_and_autosaved()
	_r.rename("Newer than the autosave")
	var files: Dictionary = Slots.snapshot(_dir)
	_r.leave()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_b06_giving_the_changes_up_on_leaving_deletes_the_autosave() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	var bytes: PackedByteArray = _r.bytes(own)
	_r.leave(true)
	_assert_no_autosave()
	assert_bool(_r.bytes(own) == bytes).is_true()


func test_b06_leaving_an_untouched_aquarium_creates_nothing() -> void:
	var folder: String = _dir.path_join("never_made")
	if not _r.start(folder):
		return
	_r.leave()
	_r.leave(true)
	assert_bool(DirAccess.dir_exists_absolute(folder)).is_false()


func test_b06_a_failed_save_deletes_nothing() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	var bytes: PackedByteArray = _r.bytes(AUTOSAVE)
	_r.block_write(own)
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_bool(_r.bytes(AUTOSAVE) == bytes).is_true()
	assert_bool(_r.exists(LINK)).is_true()


func test_b06_a_failed_load_deletes_nothing() -> void:
	if not _r.start(_dir):
		return
	Slots.write_damaged(_dir, "damaged.json")
	_saved_and_autosaved()
	var bytes: PackedByteArray = _r.bytes(AUTOSAVE)
	assert_int(_r.load_slot("damaged.json").kind).is_equal(SaveResult.Kind.DAMAGED)
	assert_int(_r.load_slot("gone.json").kind).is_equal(SaveResult.Kind.NOT_FOUND)
	assert_bool(_r.bytes(AUTOSAVE) == bytes).is_true()
	assert_bool(_r.exists(LINK)).is_true()


func test_b06_a_delete_that_fails_is_tried_again_at_the_next_tick() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	_r.refuse_remove = true
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.OK)
	assert_bool(_r.exists(AUTOSAVE)).is_true()
	_r.refuse_remove = false
	_r.tick()
	_assert_no_autosave()
	assert_array(_r.files()).is_equal([own])


func test_b06_a_delete_that_fails_is_tried_again_on_leaving() -> void:
	if not _r.start(_dir):
		return
	_saved_and_autosaved()
	_r.refuse_remove = true
	_r.save()
	_r.refuse_remove = false
	_r.leave()
	_assert_no_autosave()


# --- B7: a failed write -----------------------------------------------------------------------


func test_b07_a_failed_write_keeps_the_previous_autosave_and_the_next_tick_writes() -> void:
	if not _r.start(_dir):
		return
	var own: String = _saved_and_autosaved()
	var bytes: PackedByteArray = _r.bytes(AUTOSAVE)
	_r.rename("Not written")
	_r.block_write(AUTOSAVE)
	assert_str(_r.tick()).is_equal("FAILED")
	assert_bool(_r.bytes(AUTOSAVE) == bytes).is_true()
	assert_str(_r.slots.call("read_link")).is_equal(own)
	assert_int(_r.slots.call("kind_of", AUTOSAVE)).is_equal(SaveResult.Kind.OK)
	assert_bool(_r.unsaved()).is_true()
	_r.unblock_write(AUTOSAVE)
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Not written")


func test_b07_a_failed_first_write_leaves_no_autosave() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	_r.block_write(AUTOSAVE)
	assert_str(_r.tick()).is_equal("FAILED")
	assert_bool(_r.exists(AUTOSAVE)).is_false()


# --- B9: every command is in the autosave ------------------------------------------------------


## A saved aquarium with a tank, one stone and one fish.
func _furnished() -> bool:
	if not _r.start(_dir):
		return false
	_r.model.apply_set_tank_id(&"tank_medium_1")
	_r.model.apply_insert_item(
		Factory.item(STONE, &"river_stone", Vector3(-0.2, 0.0, -0.08), 5.0, 1.0), 0
	)
	_r.model.apply_insert_fish(Factory.fish(FISH), 0)
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.OK)
	return true


## Runs the command, ticks, and loads the autosave in a new run of the game.
func _assert_autosaved(command: Object) -> void:
	assert_bool(_r.history.execute(command as Command)).is_true()
	assert_str(_r.tick()).is_equal("WRITTEN")
	var expected: Dictionary = ModelState.snapshot_8bit(_r.model)
	var next_run: Rig = Rig.new()
	if not next_run.start(_dir):
		return
	assert_int(next_run.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	var loaded: Dictionary = ModelState.snapshot_8bit(next_run.model)
	expected.erase("modified")
	loaded.erase("modified")
	assert_dict(loaded).is_equal(expected)


func test_b09_an_added_fish_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(AddFishCommand.new(_r.model, Factory.fish("f0000002", &"guppy", 1, "Bo")))


func test_b09_a_removed_fish_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(RemoveFishCommand.new(_r.model, FISH))


func test_b09_a_changed_tank_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(ChangeTankCommand.new(_r.model, TankCatalog.load_dir(), &"tank_large_1"))


func test_b09_a_changed_substrate_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(
		SetSubstrateCommand.new(
			_r.model, SubstrateCatalog.load_dir(), &"sand_black", Color8(0x3A, 0x36, 0x33)
		)
	)


func test_b09_a_placed_item_is_in_the_autosave() -> void:
	if not _furnished():
		return
	var item: PlacedItem = Factory.item(
		"a0000002", &"river_stone", Vector3(0.12, 0.0, -0.05), 37.0, 1.0
	)
	_assert_autosaved(PlacementApi.place_command(_r.model, item, PlacementApi.rules()))


func test_b09_a_moved_item_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(
		PlacementApi.transform_command(
			_r.model, STONE, Vector3(0.1, 0.0, 0.02), 45.0, PlacementApi.rules()
		)
	)


func test_b09_a_recoloured_item_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(RecolourItemCommand.new(_r.model, STONE, true, Color8(0x2A, 0x7F, 0x9E)))


func test_b09_a_deleted_item_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_assert_autosaved(DeleteItemCommand.new(_r.model, STONE))


func test_b09_a_rename_is_in_the_autosave() -> void:
	if not _furnished():
		return
	_r.rename("New name")
	var next_run: Rig = Rig.new()
	assert_str(_r.tick()).is_equal("WRITTEN")
	if next_run.start(_dir):
		next_run.load_slot(AUTOSAVE)
		assert_str(next_run.model.get_aquarium_name()).is_equal("New name")


# --- B5 and the worker thread ------------------------------------------------------------------


func test_b05_no_tick_starts_while_the_history_is_busy() -> void:
	if not _r.start(_dir):
		return
	_r.history.executed.connect(_r.probe.unbind(1))
	_r.rename("Mine")
	assert_array(_r.probed).is_equal([[false, false]])
	assert_str(_r.tick()).is_equal("WRITTEN")


func test_b05_no_tick_starts_while_a_load_is_in_progress() -> void:
	if not _r.start(_dir):
		return
	_other_slot()
	_r.rename("Mine")
	_r.model.model_reset.connect(_r.probe)
	_r.load_slot("other.json")
	assert_array(_r.probed).is_equal([[false, false]])


func test_b05_one_tick_at_a_time() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	assert_bool(_r.is_autosaving()).is_false()
	_r.session.call("poll_autosave")
	assert_bool(_r.start_autosave()).is_true()
	assert_bool(_r.is_autosaving()).is_true()
	assert_bool(_r.start_autosave()).is_false()
	_r.finish()
	assert_bool(_r.is_autosaving()).is_false()
	assert_array(_r.outcomes).is_equal(["WRITTEN"])


func test_b02_a_change_during_the_write_is_not_in_it_and_the_next_tick_saves_it() -> void:
	if not _r.start(_dir):
		return
	_r.rename("At the start")
	assert_bool(_r.start_autosave()).is_true()
	_r.rename("During the write")
	_r.finish()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("At the start")
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("During the write")


func test_b06_save_during_the_write_waits_and_then_deletes_the_autosave() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	_r.start_autosave()
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.OK)
	assert_bool(_r.is_autosaving()).is_false()
	_assert_no_autosave()
	assert_array(_r.files()).is_equal([_r.own()])


func test_b06_load_during_the_write_waits_and_then_deletes_the_autosave() -> void:
	if not _r.start(_dir):
		return
	_other_slot()
	_r.rename("Given up")
	_r.start_autosave()
	assert_int(_r.load_slot("other.json").kind).is_equal(SaveResult.Kind.OK)
	assert_array(_r.files()).is_equal(["other.json"])


func test_b03_the_list_during_the_write_waits_and_has_the_autosave() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	_r.start_autosave()
	var listed: Array = _r.session.call("list_slots")
	assert_bool(_r.is_autosaving()).is_false()
	assert_int(listed.size()).is_equal(1)
	assert_bool(_r.exists(AUTOSAVE + ".tmp")).is_false()


func test_b06_leaving_during_the_write_waits_and_keeps_the_unsaved_work() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	_r.start_autosave()
	_r.leave()
	assert_bool(_r.is_autosaving()).is_false()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")


## Every method that uses the codec or the folder ends the running tick first (ADR 0019 rule 5).
func _assert_waited() -> void:
	assert_bool(_r.is_autosaving()).is_false()
	assert_array(_r.outcomes).is_equal(["WRITTEN"])
	_r.outcomes.clear()
	_r.finish()


## An aquarium with its own slot, changed, with a tick running.
func _running_over_an_own_slot() -> bool:
	if not _r.start(_dir):
		return false
	_other_slot()
	_r.rename("Saved")
	_r.save()
	_r.rename("Work")
	_r.outcomes.clear()
	return _r.start_autosave()


func test_b06_save_over_the_own_slot_waits_for_the_tick() -> void:
	if not _running_over_an_own_slot():
		return
	var own: String = _r.own()
	assert_int(_r.save().kind).is_equal(SaveResult.Kind.OK)
	_assert_waited()
	_assert_no_autosave()
	assert_str(_r.stored_name(own)).is_equal("Work")


func test_b05_delete_waits_for_the_tick() -> void:
	if not _running_over_an_own_slot():
		return
	assert_int(_r.delete_slot("other.json")).is_equal(OK)
	_assert_waited()


func test_b05_the_unsaved_question_waits_for_the_tick() -> void:
	if not _running_over_an_own_slot():
		return
	assert_bool(_r.unsaved()).is_true()
	_assert_waited()


func test_b05_the_load_question_waits_for_the_tick() -> void:
	if not _running_over_an_own_slot():
		return
	assert_str(_r.asks("other.json")).is_equal("LOAD")
	_assert_waited()


func test_b05_the_body_question_waits_for_the_tick() -> void:
	if not _running_over_an_own_slot():
		return
	assert_bool(_r.loses("other.json")).is_false()
	_assert_waited()


# --- the autosave is written before the link (ADR 0019 rule 2) ----------------------------------


func test_b04_the_link_is_touched_only_after_the_autosave_is_written() -> void:
	if not _r.start(_dir):
		return
	# A link left behind, which an autosave of an aquarium without a slot removes.
	Rig.write_link(_dir, "slot_00000001.json", "0".repeat(64))
	_r.rename("New work")
	assert_str(_r.tick()).is_equal("WRITTEN")
	assert_array(_r.held_at_link_removal).is_equal(["New work"])


## The delete after a save failed, so the old autosave is still there and the aquarium now has a
## slot. A write that fails must not link that old autosave to the slot.
func test_b04_a_failed_write_does_not_link_the_old_autosave_to_the_new_slot() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Old")
	_r.tick()
	_r.refuse_remove = true
	assert_int(_r.save_copy().kind).is_equal(SaveResult.Kind.OK)
	_r.refuse_remove = false
	_r.rename("New")
	_r.block_write(AUTOSAVE)
	assert_str(_r.tick()).is_equal("FAILED")
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Old")
	assert_bool(_r.exists(LINK)).is_false()
