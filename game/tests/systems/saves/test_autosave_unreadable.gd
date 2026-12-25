# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #215, code review round 1 (M1): an autosave that is unreadable, or that the session did not
## know of, is never written over or deleted by the game. One test per row of the table in ADR
## 0019 rule 3. "Unreadable" is simulated as the plan addition says: a folder takes the file's
## place and is swapped back.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const LINK := Rig.LINK

var _dir: String = ""


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave_unreadable")


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A run of the game on the folder; null while the feature is missing.
func _run() -> Rig:
	var rig: Rig = Rig.new()
	return rig if rig.start(_dir) else null


func _lock() -> void:
	Rig.lock(_dir, AUTOSAVE)


func _unlock() -> void:
	Rig.unlock(_dir, AUTOSAVE)


## An autosave "Recovered" of an earlier run, linked to the slot "one.json", beside "other.json".
func _write_earlier_run() -> void:
	Slots.write_slot(_dir, "one.json", "one", Slots.OLDER)
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Rig.write_link(_dir, "one.json")


func _leftover_run() -> Rig:
	_write_earlier_run()
	return _run()


## A run whose own autosave "Work" holds the open aquarium.
func _holding_run() -> Rig:
	var rig: Rig = _run()
	if rig == null:
		return null
	rig.rename("Saved")
	rig.save()
	rig.rename("Work")
	assert_str(rig.tick()).is_equal("WRITTEN")
	return rig


## The autosave and its link, to compare after unlocking.
func _pair() -> Array[PackedByteArray]:
	return [
		SaveFixtures.read_bytes(_dir.path_join(AUTOSAVE)),
		SaveFixtures.read_bytes(_dir.path_join(LINK)),
	]


func _assert_intact(earlier: Array[PackedByteArray]) -> void:
	var now: Array[PackedByteArray] = _pair()
	var autosave_intact: bool = now[0] == earlier[0]
	var link_intact: bool = now[1] == earlier[1]
	assert_bool(autosave_intact).override_failure_message("the autosave changed").is_true()
	assert_bool(link_intact).override_failure_message("the link changed").is_true()


func _assert_found_as_leftover(rig: Rig, earlier: Array[PackedByteArray]) -> void:
	assert_bool(rig.leftover()).is_true()
	assert_str(rig.asks("other.json")).is_equal("RECOVER")
	_assert_intact(earlier)


# --- session start ------------------------------------------------------------------------------


func test_m1_unreadable_at_the_start_raises_no_question() -> void:
	_write_earlier_run()
	_lock()
	var rig: Rig = _run()
	if rig == null:
		return
	assert_bool(rig.leftover()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")
	_unlock()


func _locked_at_start() -> Rig:
	_write_earlier_run()
	_lock()
	return _run()


func test_m1_readable_again_the_next_tick_finds_it_and_fails() -> void:
	var rig: Rig = _locked_at_start()
	if rig == null:
		return
	_unlock()
	var earlier: Array[PackedByteArray] = _pair()
	rig.rename("Mine")
	assert_str(rig.tick()).is_equal("FAILED")
	_assert_found_as_leftover(rig, earlier)


func test_m1_readable_again_the_load_question_finds_it_without_a_tick() -> void:
	var rig: Rig = _locked_at_start()
	if rig == null:
		return
	_unlock()
	assert_str(rig.asks("other.json")).is_equal("RECOVER")
	assert_bool(rig.leftover()).is_true()


func test_m1_still_unreadable_at_a_tick_nothing_is_written() -> void:
	var rig: Rig = _locked_at_start()
	if rig == null:
		return
	rig.rename("Mine")
	assert_str(rig.tick()).is_equal("FAILED")
	assert_str(rig.tick()).is_equal("FAILED")
	assert_bool(rig.leftover()).is_false()
	_unlock()
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("Recovered")
	assert_str(rig.slots.call("read_link")).is_equal("one.json")


# --- a tick with unsaved work, in each state ----------------------------------------------------


func test_m1_unreadable_at_a_tick_while_it_holds_the_open_aquarium() -> void:
	var rig: Rig = _holding_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	rig.rename("More")
	_lock()
	assert_str(rig.tick()).is_equal("FAILED")
	assert_bool(rig.leftover()).is_false()
	_unlock()
	_assert_intact(earlier)
	assert_str(rig.tick()).is_equal("WRITTEN")
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("More")


func test_m1_unreadable_at_a_tick_while_it_is_a_leftover() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	rig.rename("Mine")
	_lock()
	assert_str(rig.tick()).is_equal("FAILED")
	assert_bool(rig.leftover()).is_true()
	_unlock()
	assert_str(rig.tick()).is_equal("FAILED")
	_assert_found_as_leftover(rig, earlier)


func test_m1_unreadable_at_a_tick_after_a_delete_that_failed() -> void:
	var rig: Rig = _holding_run()
	if rig == null:
		return
	rig.refuse_remove = true
	rig.save()
	rig.refuse_remove = false
	var earlier: Array[PackedByteArray] = _pair()
	rig.rename("More")
	_lock()
	assert_str(rig.tick()).is_equal("FAILED")
	_unlock()
	_assert_intact(earlier)
	assert_str(rig.tick()).is_equal("WRITTEN")


# --- saved again: Save, a tick and leaving ------------------------------------------------------


## The autosave holds the open aquarium, which is saved again by Undo, and is then locked.
func _saved_again_and_locked() -> Rig:
	var rig: Rig = _holding_run()
	if rig == null:
		return null
	rig.history.undo()
	_lock()
	return rig


func test_m1_a_tick_on_a_saved_aquarium_deletes_it_later() -> void:
	var rig: Rig = _saved_again_and_locked()
	if rig == null:
		return
	rig.tick()
	_unlock()
	assert_bool(rig.exists(AUTOSAVE)).is_true()
	assert_bool(rig.exists(LINK)).is_true()
	rig.tick()
	assert_bool(rig.exists(AUTOSAVE)).is_false()
	assert_bool(rig.exists(LINK)).is_false()


func test_m1_leaving_a_saved_aquarium_deletes_it_later() -> void:
	var rig: Rig = _saved_again_and_locked()
	if rig == null:
		return
	rig.leave()
	_unlock()
	assert_bool(rig.exists(AUTOSAVE)).is_true()
	assert_bool(rig.exists(LINK)).is_true()
	rig.leave()
	assert_bool(rig.exists(AUTOSAVE)).is_false()
	assert_bool(rig.exists(LINK)).is_false()


func test_m1_giving_the_changes_up_on_leaving_keeps_an_unreadable_file_intact() -> void:
	var rig: Rig = _holding_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	_lock()
	rig.leave(true)
	_unlock()
	_assert_intact(earlier)
	rig.leave()
	assert_bool(rig.exists(AUTOSAVE)).is_false()


func test_m1_save_keeps_an_unreadable_autosave_intact_and_the_next_tick_deletes_it() -> void:
	var rig: Rig = _holding_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	_lock()
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	_unlock()
	_assert_intact(earlier)
	rig.tick()
	assert_bool(rig.exists(AUTOSAVE)).is_false()
	assert_bool(rig.exists(LINK)).is_false()


# --- Open, Go on, Delete and leaving ------------------------------------------------------------


func test_m1_open_the_autosave_fails_stays_a_leftover_and_works_later() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	_lock()
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.NOT_FOUND)
	assert_bool(rig.leftover()).is_true()
	_unlock()
	_assert_found_as_leftover(rig, earlier)
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.model.get_aquarium_name()).is_equal("Recovered")


func test_m1_go_on_without_it_reports_the_failed_delete_and_tries_again() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	_lock()
	assert_int(rig.discard_leftover()).is_not_equal(OK)
	assert_bool(rig.leftover()).is_false()
	_unlock()
	_assert_intact(earlier)
	rig.tick()
	assert_bool(rig.exists(AUTOSAVE)).is_false()
	assert_bool(rig.exists(LINK)).is_false()


func test_m1_loading_another_slot_keeps_an_unreadable_autosave_intact() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	_lock()
	assert_int(rig.load_slot("other.json").kind).is_equal(SaveResult.Kind.OK)
	_unlock()
	_assert_intact(earlier)
	rig.leave()
	assert_bool(rig.exists(AUTOSAVE)).is_false()


func test_m1_the_players_delete_that_fails_changes_nothing() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	_lock()
	rig.refuse_remove = true
	assert_int(rig.delete_slot(AUTOSAVE)).is_not_equal(OK)
	assert_bool(rig.leftover()).is_true()
	_unlock()
	_assert_intact(earlier)


func _assert_leaving_keeps_the_leftover(locked: bool) -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	if locked:
		_lock()
	rig.leave()
	rig.leave(true)
	if locked:
		_unlock()
	_assert_found_as_leftover(rig, earlier)


func test_m1_leaving_with_a_leftover_keeps_it() -> void:
	_assert_leaving_keeps_the_leftover(false)


func test_m1_leaving_with_an_unreadable_leftover_keeps_it() -> void:
	_assert_leaving_keeps_the_leftover(true)


func test_m1_leaving_without_knowing_the_file_keeps_it() -> void:
	var rig: Rig = _locked_at_start()
	if rig == null:
		return
	rig.rename("Mine")
	rig.leave()
	rig.leave(true)
	_unlock()
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("Recovered")
	assert_str(rig.slots.call("read_link")).is_equal("one.json")


func test_m1_a_saved_aquarium_with_a_leftover_leaves_it_alone() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	var earlier: Array[PackedByteArray] = _pair()
	assert_str(rig.tick()).is_equal("NOTHING")
	_lock()
	assert_str(rig.tick()).is_equal("NOTHING")
	_unlock()
	_assert_found_as_leftover(rig, earlier)


func test_b06_go_on_during_a_tick_waits_for_it() -> void:
	var rig: Rig = _leftover_run()
	if rig == null:
		return
	rig.rename("Mine")
	assert_bool(rig.start_autosave()).is_true()
	assert_int(rig.discard_leftover()).is_equal(OK)
	assert_bool(rig.is_autosaving()).is_false()
	assert_bool(rig.exists(AUTOSAVE)).is_false()


# --- a file the session did not know of ---------------------------------------------------------


## An autosave that appears after the start, as a lone temporary file or as the file itself.
func _assert_late_file_is_a_leftover(as_temporary: bool, with_tick: bool) -> void:
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	var rig: Rig = _run()
	if rig == null:
		return
	var path: String = Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	if as_temporary:
		DirAccess.rename_absolute(path, path + ".tmp")
	if with_tick:
		rig.rename("Mine")
		assert_str(rig.tick()).is_equal("FAILED")
	assert_str(rig.asks("other.json")).is_equal("RECOVER")
	assert_bool(rig.leftover()).is_true()
	var intact: bool = rig.bytes(AUTOSAVE) == bytes
	assert_bool(intact).override_failure_message("the late autosave was lost").is_true()


func test_m1_a_lone_temporary_file_that_appears_is_not_lost_at_the_next_tick() -> void:
	_assert_late_file_is_a_leftover(true, true)


func test_m1_a_lone_temporary_file_that_appears_is_found_by_the_load_question() -> void:
	_assert_late_file_is_a_leftover(true, false)


func test_m1_an_autosave_that_appears_is_not_written_over() -> void:
	_assert_late_file_is_a_leftover(false, true)


func test_m1_an_autosave_that_appears_is_found_by_the_load_question() -> void:
	_assert_late_file_is_a_leftover(false, false)
