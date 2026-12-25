# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #215: the autosave in a later run of the game: the link to its slot (B4), the leftover and its
## question (B11), newer and damaged files (B10), a recovered aquarium (B13, B14) and an own slot
## file changed from outside (B16).

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const LINK := Rig.LINK

var _dir: String = ""


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave_recovery")


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A run of the game on the folder; null while the feature is missing.
func _run() -> Rig:
	var rig: Rig = Rig.new()
	return rig if rig.start(_dir) else null


## An earlier run that stopped unexpectedly: "Saved" in a manual slot, "Work" in the autosave.
## Returns the manual slot; "" while the feature is missing.
func _crash() -> String:
	var rig: Rig = _run()
	if rig == null:
		return ""
	rig.rename("Saved")
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	rig.rename("Work")
	assert_str(rig.tick()).is_equal("WRITTEN")
	return rig.own()


## A leftover without a link, and a slot "Other".
func _leftover_and_other() -> Rig:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Slots.write_slot(_dir, "other.json", "Other", Slots.OLDER)
	return _run()


# --- B4: Save after loading the autosave ------------------------------------------------------


## Loads the autosave in a new run; null while the feature is missing.
func _recover() -> Rig:
	var rig: Rig = _run()
	if rig == null:
		return null
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.model.get_aquarium_name()).is_equal("Work")
	return rig


func _assert_save_overwrites(rig: Rig, own: String) -> void:
	assert_str(rig.own()).is_equal(own)
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.own()).is_equal(own)
	assert_str(rig.stored_name(own)).is_equal("Work")
	assert_array(rig.files()).is_equal([own])


func _assert_save_makes_a_new_slot(rig: Rig, old: String) -> void:
	assert_str(rig.own()).is_equal("")
	var old_files: Array[String] = rig.files()
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.own()).is_not_equal(old)
	assert_str(rig.own()).is_not_equal(AUTOSAVE)
	assert_bool(old_files.has(rig.own())).is_false()
	assert_str(rig.stored_name(rig.own())).is_equal("Work")
	assert_bool(rig.exists(AUTOSAVE)).is_false()


func test_b04_save_overwrites_the_linked_slot_after_a_restart() -> void:
	var own: String = _crash()
	var rig: Rig = null if own == "" else _recover()
	if rig != null:
		_assert_save_overwrites(rig, own)


func test_b04_save_overwrites_the_linked_slot_when_its_file_became_damaged() -> void:
	var own: String = _crash()
	if own == "":
		return
	Slots.write_damaged(_dir, own)
	var rig: Rig = _recover()
	if rig != null:
		_assert_save_overwrites(rig, own)


func test_b04_a_deleted_linked_slot_gives_a_new_one() -> void:
	var own: String = _crash()
	if own == "":
		return
	DirAccess.remove_absolute(_dir.path_join(own))
	var rig: Rig = _recover()
	if rig != null:
		_assert_save_makes_a_new_slot(rig, own)


func test_b04_a_newer_linked_slot_is_not_touched_and_a_new_one_is_made() -> void:
	var own: String = _crash()
	if own == "":
		return
	Slots.write_newer(_dir, own)
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(own))
	var rig: Rig = _recover()
	if rig == null:
		return
	_assert_save_makes_a_new_slot(rig, own)
	assert_bool(rig.bytes(own) == bytes).is_true()


func _assert_link_does_not_count(slot: String, hash_text: String = "") -> void:
	var own: String = _crash()
	if own == "":
		return
	var named: String = own if slot == "<own>" else slot
	Rig.write_link(_dir, named, hash_text)
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(own))
	var rig: Rig = _recover()
	if rig == null:
		return
	_assert_save_makes_a_new_slot(rig, own)
	assert_bool(rig.bytes(own) == bytes).is_true()


func test_b04_a_link_of_another_autosave_is_not_followed() -> void:
	_assert_link_does_not_count("<own>", "0".repeat(64))


func test_b04_a_link_with_a_path_is_not_followed() -> void:
	_assert_link_does_not_count("../escape.json")


func test_b04_a_link_to_the_autosave_itself_is_not_followed() -> void:
	_assert_link_does_not_count(AUTOSAVE)


func test_b04_an_autosave_without_a_slot_gives_a_new_one() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Work")
	var rig: Rig = _recover()
	if rig != null:
		_assert_save_makes_a_new_slot(rig, "")


func test_b04_save_a_copy_after_recovery_leaves_the_linked_slot_alone() -> void:
	var own: String = _crash()
	var rig: Rig = null if own == "" else _recover()
	if rig == null:
		return
	var bytes: PackedByteArray = rig.bytes(own)
	assert_int(rig.save_copy().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.own()).is_not_equal(own)
	assert_bool(rig.bytes(own) == bytes).is_true()
	assert_bool(rig.exists(AUTOSAVE)).is_false()


func test_b04_the_link_lives_on_through_the_autosaves_of_a_recovered_aquarium() -> void:
	var own: String = _crash()
	var rig: Rig = null if own == "" else _recover()
	if rig == null:
		return
	rig.rename("Work")
	assert_str(rig.tick()).is_equal("WRITTEN")
	var later: Rig = _recover()
	if later != null:
		_assert_save_overwrites(later, own)


# --- B11: the leftover ------------------------------------------------------------------------


func test_b11_an_autosave_that_loads_from_an_earlier_run_is_a_leftover() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	assert_bool(rig.leftover()).is_true()
	assert_str(rig.asks("other.json")).is_equal("RECOVER")
	assert_str(rig.asks(AUTOSAVE)).is_not_equal("RECOVER")


func test_b11_a_lone_temporary_autosave_that_loads_is_a_leftover_too() -> void:
	var path: String = Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	DirAccess.rename_absolute(path, path + ".tmp")
	var rig: Rig = _run()
	if rig == null:
		return
	assert_bool(rig.leftover()).is_true()
	assert_array(rig.files()).is_equal([AUTOSAVE])


func test_b11_nothing_writes_over_or_deletes_the_leftover_before_an_answer() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	var bytes: PackedByteArray = rig.bytes(AUTOSAVE)
	rig.rename("Mine")
	# ADR 0019 rules 4 and 6: the tick runs, writes nothing and says so.
	assert_str(rig.tick()).is_equal("FAILED")
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.tick()).is_equal("NOTHING")
	rig.leave()
	rig.leave(true)
	assert_bool(rig.bytes(AUTOSAVE) == bytes).is_true()
	assert_bool(rig.leftover()).is_true()


func test_b11_go_on_without_it_deletes_it() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	assert_int(rig.discard_leftover()).is_equal(OK)
	assert_bool(rig.leftover()).is_false()
	assert_array(rig.files()).is_equal(["other.json"])
	assert_str(rig.asks("other.json")).is_equal("NONE")


func test_b11_opening_another_aquarium_deletes_it_after_the_aquarium_is_open() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	EventBus.aquarium_opened.connect(rig.probe)
	var result: SaveResult = rig.load_slot("other.json")
	EventBus.aquarium_opened.disconnect(rig.probe)
	assert_int(result.kind).is_equal(SaveResult.Kind.OK)
	assert_array(rig.probed).is_equal([[false, true]])
	assert_bool(rig.leftover()).is_false()
	assert_array(rig.files()).is_equal(["other.json"])


func test_b11_a_failed_load_keeps_the_leftover() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	Slots.write_damaged(_dir, "other.json")
	var bytes: PackedByteArray = rig.bytes(AUTOSAVE)
	assert_int(rig.load_slot("other.json").kind).is_equal(SaveResult.Kind.DAMAGED)
	assert_bool(rig.leftover()).is_true()
	assert_bool(rig.bytes(AUTOSAVE) == bytes).is_true()


func test_b11_opening_the_autosave_answers_and_keeps_the_file() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	assert_bool(rig.leftover()).is_false()
	assert_bool(rig.exists(AUTOSAVE)).is_true()


func test_b11_deleting_the_autosave_slot_ends_the_question() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	assert_int(rig.delete_slot(AUTOSAVE)).is_equal(OK)
	assert_bool(rig.leftover()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")


func test_b11_a_delete_that_fails_is_tried_again() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	rig.refuse_remove = true
	assert_int(rig.discard_leftover()).is_not_equal(OK)
	assert_bool(rig.leftover()).is_false()
	assert_bool(rig.exists(AUTOSAVE)).is_true()
	rig.refuse_remove = false
	rig.tick()
	assert_bool(rig.exists(AUTOSAVE)).is_false()


func test_b11_an_autosave_made_in_this_run_is_no_leftover() -> void:
	Slots.write_slot(_dir, "other.json", "Other")
	var rig: Rig = _run()
	if rig == null:
		return
	rig.rename("Mine")
	rig.tick()
	assert_bool(rig.leftover()).is_false()
	assert_str(rig.asks("other.json")).is_equal("LOAD")


# --- B10: newer and damaged autosaves -----------------------------------------------------------


func test_b10_a_newer_autosave_raises_no_question_and_stays_byte_for_byte() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	Slots.write_slot(_dir, "other.json", "Other")
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_dir.path_join(AUTOSAVE))
	var rig: Rig = _run()
	if rig == null:
		return
	assert_bool(rig.leftover()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")
	# A tick with nothing to write is not blocked (BA decision on the plan, B10).
	assert_str(rig.tick()).is_equal("NOTHING")
	rig.rename("Mine")
	assert_str(rig.asks("other.json")).is_equal("LOAD")
	assert_str(rig.tick()).is_equal("BLOCKED")
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_int(rig.load_slot("other.json").kind).is_equal(SaveResult.Kind.OK)
	rig.leave()
	rig.leave(true)
	assert_bool(rig.bytes(AUTOSAVE) == bytes).is_true()


func test_b10_after_the_player_deletes_the_newer_slot_the_autosave_works_again() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	var rig: Rig = _run()
	if rig == null:
		return
	rig.rename("Mine")
	assert_str(rig.tick()).is_equal("BLOCKED")
	assert_int(rig.delete_slot(AUTOSAVE)).is_equal(OK)
	assert_str(rig.tick()).is_equal("WRITTEN")
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b10_a_file_that_became_newer_is_not_deleted_by_a_save_a_load_or_a_tick() -> void:
	Slots.write_slot(_dir, "other.json", "Other")
	var rig: Rig = _run()
	if rig == null:
		return
	rig.rename("Mine")
	rig.tick()
	Slots.write_newer(_dir, AUTOSAVE)
	var bytes: PackedByteArray = rig.bytes(AUTOSAVE)
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	rig.rename("More")
	assert_str(rig.tick()).is_equal("BLOCKED")
	rig.history.undo()
	rig.tick()
	assert_int(rig.load_slot("other.json").kind).is_equal(SaveResult.Kind.OK)
	rig.leave(true)
	assert_bool(rig.bytes(AUTOSAVE) == bytes).is_true()


func test_b10_a_damaged_autosave_raises_no_question_and_is_replaced() -> void:
	Slots.write_damaged(_dir, AUTOSAVE)
	Slots.write_slot(_dir, "other.json", "Other")
	var rig: Rig = _run()
	if rig == null:
		return
	assert_bool(rig.leftover()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")
	rig.rename("Mine")
	assert_str(rig.tick()).is_equal("WRITTEN")
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("Mine")


# --- B13, B14: a recovered aquarium -------------------------------------------------------------


func test_b14_a_recovered_aquarium_is_unsaved_even_when_its_slot_holds_the_same() -> void:
	Slots.write_slot(_dir, "own.json", "Same")
	Slots.write_slot(_dir, AUTOSAVE, "Same")
	Slots.write_slot(_dir, "other.json", "Other")
	Rig.write_link(_dir, "own.json")
	var rig: Rig = _run()
	if rig == null:
		return
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.own()).is_equal("own.json")
	assert_bool(rig.unsaved()).is_true()
	assert_str(rig.asks("other.json")).is_equal("LOAD")
	assert_bool(rig.loses("other.json")).is_false()
	assert_bool(rig.loses()).is_false()
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_bool(rig.unsaved()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")


func test_b14_save_a_copy_ends_the_unsaved_state_of_a_recovered_aquarium() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Work")
	var rig: Rig = _run()
	if rig == null:
		return
	rig.load_slot(AUTOSAVE)
	assert_bool(rig.unsaved()).is_true()
	assert_bool(rig.loses()).is_true()
	assert_int(rig.save_copy().kind).is_equal(SaveResult.Kind.OK)
	assert_bool(rig.unsaved()).is_false()


func test_b14_a_tick_on_an_unchanged_recovered_aquarium_keeps_it() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Work")
	var rig: Rig = _run()
	if rig == null:
		return
	rig.load_slot(AUTOSAVE)
	rig.tick()
	rig.leave()
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("Work")


func test_b13_loading_the_autosave_that_holds_unsaved_work_asks_the_load_question() -> void:
	var rig: Rig = _run()
	if rig == null:
		return
	rig.rename("Never saved")
	rig.tick()
	assert_str(rig.asks(AUTOSAVE)).is_equal("LOAD")
	# The body is save.load.body also without an own slot.
	assert_bool(rig.loses(AUTOSAVE)).is_false()
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	assert_bool(rig.exists(AUTOSAVE)).is_true()
	assert_bool(rig.unsaved()).is_true()


func test_b13_after_undo_the_autosave_loads_with_no_question_and_is_kept() -> void:
	var rig: Rig = _run()
	if rig == null:
		return
	rig.rename("Saved")
	rig.save()
	rig.rename("Work")
	rig.tick()
	rig.history.undo()
	assert_str(rig.asks(AUTOSAVE)).is_equal("NONE")
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.model.get_aquarium_name()).is_equal("Work")
	assert_bool(rig.exists(AUTOSAVE)).is_true()


# --- B16: the own slot file changed from outside ------------------------------------------------


## An unchanged, saved aquarium "Mine" beside a slot "Other"; null while the feature is missing.
func _saved_beside_other() -> Rig:
	Slots.write_slot(_dir, "other.json", "Other")
	var rig: Rig = _run()
	if rig == null:
		return null
	rig.rename("Mine")
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_bool(rig.unsaved()).is_false()
	return rig


func _assert_counts_as_lost(rig: Rig) -> void:
	assert_bool(rig.unsaved()).is_true()
	assert_str(rig.asks("other.json")).is_equal("LOAD")
	assert_bool(rig.loses("other.json")).is_true()
	assert_bool(rig.loses()).is_true()
	# Loading the broken own row itself keeps the body save.load.body (#214 A17).
	assert_bool(rig.loses(rig.own())).is_false()
	assert_str(rig.tick()).is_equal("WRITTEN")
	assert_str(rig.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b16_an_own_file_that_is_gone_makes_the_aquarium_unsaved() -> void:
	var rig: Rig = _saved_beside_other()
	if rig == null:
		return
	var own: String = rig.own()
	DirAccess.remove_absolute(rig.path(own))
	_assert_counts_as_lost(rig)
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.stored_name(rig.own())).is_equal("Mine")


func test_b16_a_damaged_own_file_makes_the_aquarium_unsaved_and_save_overwrites_it() -> void:
	var rig: Rig = _saved_beside_other()
	if rig == null:
		return
	var own: String = rig.own()
	Slots.write_damaged(_dir, own)
	_assert_counts_as_lost(rig)
	assert_int(rig.load_slot(own).kind).is_equal(SaveResult.Kind.DAMAGED)
	assert_str(rig.model.get_aquarium_name()).is_equal("Mine")
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.own()).is_equal(own)
	assert_bool(rig.unsaved()).is_false()


func test_b16_a_newer_own_file_makes_the_aquarium_unsaved_and_save_takes_a_new_slot() -> void:
	var rig: Rig = _saved_beside_other()
	if rig == null:
		return
	var own: String = rig.own()
	Slots.write_newer(_dir, own)
	var bytes: PackedByteArray = rig.bytes(own)
	_assert_counts_as_lost(rig)
	assert_int(rig.save().kind).is_equal(SaveResult.Kind.OK)
	assert_str(rig.own()).is_not_equal(own)
	assert_bool(rig.bytes(own) == bytes).is_true()


func test_b16_an_own_file_replaced_by_one_that_loads_is_not_detected() -> void:
	var rig: Rig = _saved_beside_other()
	if rig == null:
		return
	Slots.write_slot(_dir, rig.own(), "Changed outside", Slots.NEWER)
	assert_bool(rig.unsaved()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")
	assert_str(rig.tick()).is_equal("NOTHING")


# --- the body for the autosave row (code review round 1, m1) ------------------------------------


func test_m1_with_a_leftover_and_no_own_slot_loading_the_autosave_loses_the_aquarium() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	rig.rename("Never saved")
	assert_str(rig.asks(AUTOSAVE)).is_equal("LOAD")
	assert_bool(rig.loses(AUTOSAVE)).is_true()


func test_m1_with_a_leftover_and_an_own_slot_loading_the_autosave_loses_only_changes() -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	rig.save()
	rig.rename("Changed")
	assert_bool(rig.leftover()).is_true()
	assert_bool(rig.loses(AUTOSAVE)).is_false()
	DirAccess.remove_absolute(rig.path(rig.own()))
	assert_bool(rig.loses(AUTOSAVE)).is_true()


func _assert_failed_open_ends_the_leftover(kind: SaveResult.Kind) -> void:
	var rig: Rig = _leftover_and_other()
	if rig == null:
		return
	match kind:
		SaveResult.Kind.DAMAGED:
			Slots.write_damaged(_dir, AUTOSAVE)
		SaveResult.Kind.NEWER_VERSION:
			Slots.write_newer(_dir, AUTOSAVE)
		SaveResult.Kind.NOT_FOUND:
			DirAccess.remove_absolute(rig.path(AUTOSAVE))
	assert_int(rig.load_slot(AUTOSAVE).kind).is_equal(kind)
	assert_bool(rig.leftover()).is_false()
	assert_str(rig.asks("other.json")).is_equal("NONE")


func test_b11_opening_a_leftover_that_became_damaged_ends_the_question() -> void:
	_assert_failed_open_ends_the_leftover(SaveResult.Kind.DAMAGED)


func test_b11_opening_a_leftover_that_became_newer_ends_the_question() -> void:
	_assert_failed_open_ends_the_leftover(SaveResult.Kind.NEWER_VERSION)


func test_b11_opening_a_leftover_that_is_gone_ends_the_question() -> void:
	_assert_failed_open_ends_the_leftover(SaveResult.Kind.NOT_FOUND)
