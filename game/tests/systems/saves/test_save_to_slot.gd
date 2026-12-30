# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #241 at the AquariumSession: save_to() over an existing slot (F6, F8, F10, F11, F12) and
## SaveSlots.unlink(), which removes the autosave link before a slot is replaced (F9).
## SaveResult.Kind.LOADS_AGAIN is compared by name, so that the suite parses without it.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const LINK := Rig.LINK
const TARGET := "target.json"

var _dir: String = ""
var _r: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_to_slot")
	_r = Rig.new()


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A new aquarium beside the slot TARGET; false while the feature is missing.
func _start() -> bool:
	Slots.write_slot(_dir, TARGET, "Target", Slots.OLDER)
	return _r.start(_dir)


## The same, saved as "Mine" to a slot of its own and then changed to "Changed".
func _start_with_own() -> bool:
	if not _start():
		return false
	_r.rename("Mine")
	_r.save()
	_r.rename("Changed")
	return true


func _kind(result: SaveResult) -> String:
	return str(SaveResult.Kind.find_key(result.kind))


## A good slot file of TARGET and a damaged one of exactly the same size.
func _good_and_damaged() -> Array[PackedByteArray]:
	var good: PackedByteArray = _r.bytes(TARGET)
	var damaged: PackedByteArray = good.duplicate()
	damaged[damaged.rfind("}".unicode_at(0))] = " ".unicode_at(0)
	return [good, damaged]


func _put(file_name: String, bytes: PackedByteArray) -> void:
	SaveFixtures.write_bytes(_r.path(file_name), bytes)


func _list_entry(file_name: String) -> SaveSlotInfo:
	var listed: Array = _r.session.call("list_slots")
	for info: SaveSlotInfo in listed:
		if info.file_name == file_name:
			return info
	return null


## The leftover of an earlier run, linked to `slot`.
func _start_with_leftover(slot: String) -> bool:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	Rig.write_link(_dir, slot)
	return _start()


# --- F8: a replace ------------------------------------------------------------------------------


func test_f08_the_slot_holds_the_aquarium_and_becomes_the_own_slot() -> void:
	if not _start_with_own():
		return
	var former: String = _r.own()
	var former_bytes: PackedByteArray = _r.bytes(former)
	var files: Array[String] = _r.files()
	var undo_count: int = _r.history.get_undo_count()
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_str(_r.stored_name(TARGET)).is_equal("Changed")
	assert_str(_r.own()).is_equal(TARGET)
	assert_bool(_r.unsaved()).is_false()
	assert_int(_r.history.get_undo_count()).is_equal(undo_count)
	assert_bool(_r.bytes(former) == former_bytes).is_true()
	assert_array(_r.files()).is_equal(files)


func test_f08_an_aquarium_without_an_own_slot_takes_the_replaced_one() -> void:
	if not _start():
		return
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_str(_r.own()).is_equal(TARGET)
	assert_array(_r.files()).is_equal([TARGET])
	_r.rename("Later")
	_r.save()
	assert_str(_r.stored_name(TARGET)).is_equal("Later")


func test_f08_the_list_has_the_new_content_after_a_replace() -> void:
	if not _start():
		return
	_r.rename("Newcomer")
	assert_str(_list_entry(TARGET).aquarium_name).is_equal("Target")
	_r.save_to(TARGET)
	assert_str(_list_entry(TARGET).aquarium_name).is_equal("Newcomer")


func test_f08_an_autosave_holding_the_open_aquarium_is_deleted() -> void:
	if not _start():
		return
	_r.rename("Mine")
	_r.tick()
	assert_bool(_r.exists(AUTOSAVE)).is_true()
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_array(_r.files()).is_equal([TARGET])


func test_f08_a_running_autosave_ends_before_the_replace() -> void:
	if not _start():
		return
	_r.rename("Mine")
	_r.start_autosave()
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_bool(_r.is_autosaving()).is_false()
	assert_array(_r.files()).is_equal([TARGET])


func test_f08_a_leftover_from_an_earlier_run_is_kept() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	if not _start():
		return
	var bytes: PackedByteArray = _r.bytes(AUTOSAVE)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_bool(_r.bytes(AUTOSAVE) == bytes).is_true()
	assert_bool(_r.leftover()).is_true()


func test_f08_the_autosave_is_never_replaced() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	if not _start():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(AUTOSAVE))).is_equal("INTERNAL")
	assert_str(_r.own()).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


# --- F6, F10, F11: what the file holds at the time of the write ---------------------------------


func test_f06_the_own_slot_is_written_when_it_loads_even_if_said_damaged() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	assert_str(_kind(_r.save_to(own, true))).is_equal("OK")
	assert_str(_r.stored_name(own)).is_equal("Changed")


func test_f06_a_damaged_own_slot_is_written() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	Slots.write_damaged(_dir, own)
	assert_str(_kind(_r.save_to(own))).is_equal("OK")
	assert_str(_r.stored_name(own)).is_equal("Changed")


func test_f06_a_removed_own_slot_is_written_again_in_place() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	DirAccess.remove_absolute(_r.path(own))
	assert_str(_kind(_r.save_to(own))).is_equal("OK")
	assert_str(_r.own()).is_equal(own)
	assert_str(_r.stored_name(own)).is_equal("Changed")


func test_f10_a_damaged_other_slot_is_written() -> void:
	if not _start():
		return
	Slots.write_damaged(_dir, TARGET)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET, true))).is_equal("OK")
	assert_str(_r.stored_name(TARGET)).is_equal("Mine")


func test_f11_a_slot_that_became_damaged_is_written() -> void:
	if not _start():
		return
	Slots.write_damaged(_dir, TARGET)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET, false))).is_equal("OK")
	assert_str(_r.stored_name(TARGET)).is_equal("Mine")


## A refused save_to() leaves the file, the own slot and the unsaved state.
func _assert_refused(file_name: String, expected: String, shown_damaged: bool = false) -> void:
	var own: String = _r.own()
	var files: Dictionary = Slots.snapshot(_dir)
	assert_str(_kind(_r.save_to(file_name, shown_damaged))).is_equal(expected)
	assert_str(_r.own()).is_equal(own)
	assert_bool(_r.unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_f10_a_newer_slot_stays_byte_for_byte() -> void:
	if not _start_with_own():
		return
	Slots.write_newer(_dir, TARGET)
	_assert_refused(TARGET, "NEWER_VERSION")
	_assert_refused(TARGET, "NEWER_VERSION", true)


func test_f10_a_newer_own_slot_is_refused_and_no_new_slot_is_made() -> void:
	if not _start_with_own():
		return
	Slots.write_newer(_dir, _r.own())
	_assert_refused(_r.own(), "NEWER_VERSION")


func test_f11_an_unreadable_slot_is_not_written() -> void:
	if not _start_with_own():
		return
	var bytes: PackedByteArray = _r.bytes(TARGET)
	Rig.lock(_dir, TARGET)
	_assert_refused(TARGET, "NOT_FOUND")
	_assert_refused(TARGET, "NOT_FOUND", true)
	Rig.unlock(_dir, TARGET)
	assert_bool(_r.bytes(TARGET) == bytes).is_true()


func test_f11_an_unreadable_own_slot_is_not_written() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	var bytes: PackedByteArray = _r.bytes(own)
	Rig.lock(_dir, own)
	assert_str(_kind(_r.save_to(own))).is_equal("NOT_FOUND")
	assert_str(_r.own()).is_equal(own)
	Rig.unlock(_dir, own)
	assert_bool(_r.bytes(own) == bytes).is_true()


func test_f11_a_deleted_slot_is_not_made_again() -> void:
	if not _start_with_own():
		return
	DirAccess.remove_absolute(_r.path(TARGET))
	_assert_refused(TARGET, "NOT_FOUND")
	assert_bool(_r.exists(TARGET)).is_false()


func test_f11_a_damaged_save_that_loads_again_is_not_written() -> void:
	if not _start_with_leftover(TARGET):
		return
	_r.rename("Mine")
	var link: PackedByteArray = _r.bytes(LINK)
	_assert_refused(TARGET, "LOADS_AGAIN", true)
	assert_bool(_r.bytes(LINK) == link).is_true()
	assert_str(_r.stored_name(TARGET)).is_equal("Target")
	assert_str(_kind(_r.save_to(TARGET, false))).is_equal("OK")
	assert_str(_r.stored_name(TARGET)).is_equal("Mine")


## The list cache goes by size and whole-second time: without forgetting the file, a restored
## save of the same size would still show as damaged.
func test_f11_after_that_refusal_the_list_reads_the_file_again() -> void:
	if not _start():
		return
	_r.rename("Mine")
	var versions: Array[PackedByteArray] = _good_and_damaged()
	var listed_time: int = -1
	# Both writes have to fall into one second; try again when they did not.
	for attempt: int in 5:
		while fmod(Time.get_unix_time_from_system(), 1.0) > 0.2:
			OS.delay_msec(20)
		_put(TARGET, versions[1])
		_r.slots.call("forget", TARGET)
		assert_int(_list_entry(TARGET).kind).is_equal(SaveResult.Kind.DAMAGED)
		listed_time = FileAccess.get_modified_time(_r.path(TARGET))
		_put(TARGET, versions[0])
		if FileAccess.get_modified_time(_r.path(TARGET)) == listed_time:
			break
	assert_int(FileAccess.get_modified_time(_r.path(TARGET))).is_equal(listed_time)
	assert_str(_kind(_r.save_to(TARGET, true))).is_equal("LOADS_AGAIN")
	var info: SaveSlotInfo = _list_entry(TARGET)
	assert_int(info.kind).is_equal(SaveResult.Kind.OK)
	assert_str(info.aquarium_name).is_equal("Target")


# --- F12: a failed write ------------------------------------------------------------------------


func test_f12_a_failed_replace_changes_no_slot_own_slot_or_unsaved_state() -> void:
	if not _start_with_own():
		return
	_r.tick()
	var own: String = _r.own()
	var files: Dictionary = Slots.snapshot(_dir)
	_r.block_write(TARGET)
	assert_str(_kind(_r.save_to(TARGET))).is_equal("WRITE_FAILED")
	assert_str(_r.own()).is_equal(own)
	assert_bool(_r.unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
	assert_bool(_r.exists(AUTOSAVE)).is_true()


func test_f12_a_failed_new_save_changes_no_slot_or_own_slot() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	var files: Dictionary = Slots.snapshot(_dir)
	_r.stamp = "not a stamp"
	assert_str(_kind(_r.save_new())).is_equal("INTERNAL")
	assert_str(_r.own()).is_equal(own)
	assert_bool(_r.unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


# --- F9: the autosave link ----------------------------------------------------------------------


func test_f09_opening_the_leftover_after_a_replace_has_no_own_slot() -> void:
	if not _start_with_leftover(TARGET):
		return
	var bytes: PackedByteArray = _r.bytes(AUTOSAVE)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_bool(_r.exists(LINK)).is_false()
	assert_bool(_r.bytes(AUTOSAVE) == bytes).is_true()
	assert_str(_kind(_r.load_slot(AUTOSAVE))).is_equal("OK")
	assert_str(_r.own()).is_equal("")
	assert_str(_r.stored_name(TARGET)).is_equal("Mine")


func test_f09_a_link_to_another_slot_stays() -> void:
	Slots.write_slot(_dir, "linked.json", "Linked")
	if not _start_with_leftover("linked.json"):
		return
	var link: PackedByteArray = _r.bytes(LINK)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	assert_bool(_r.bytes(LINK) == link).is_true()


func test_f09_the_link_goes_while_the_autosave_is_unreadable() -> void:
	if not _start_with_leftover(TARGET):
		return
	Rig.lock(_dir, AUTOSAVE)
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")
	Rig.unlock(_dir, AUTOSAVE)
	assert_bool(_r.exists(LINK)).is_false()
	_r.load_slot(AUTOSAVE)
	assert_str(_r.own()).is_equal("")


func test_f09_a_link_that_cannot_be_removed_stops_the_replace() -> void:
	if not _start_with_leftover(TARGET):
		return
	_r.rename("Mine")
	_r.refuse_remove = true
	_assert_refused(TARGET, "WRITE_FAILED")


func test_f09_a_link_file_that_does_not_parse_does_not_stop_the_replace() -> void:
	if not _start():
		return
	SaveFixtures.write_text(_r.path(LINK), "[autosave\nslot=")
	_r.rename("Mine")
	assert_str(_kind(_r.save_to(TARGET))).is_equal("OK")


## SaveSlots.unlink(slot_file) -> Error; -1 (and a failed assert) while it is missing.
func _unlink(file_name: String) -> int:
	if not _r.slots.has_method("unlink"):
		assert_bool(false).override_failure_message("SaveSlots.unlink() is missing").is_true()
		return -1
	return _r.slots.call("unlink", file_name)


func test_f09_unlink_removes_only_the_link_that_names_the_slot() -> void:
	if not _r.start(_dir):
		return
	assert_int(_unlink(TARGET)).is_equal(OK)
	# The hash is not checked: an autosave that reads again later would count the link.
	Rig.write_link(_dir, TARGET, "of other bytes")
	assert_int(_unlink("another.json")).is_equal(OK)
	assert_bool(_r.exists(LINK)).is_true()
	assert_int(_unlink(TARGET)).is_equal(OK)
	assert_bool(_r.exists(LINK)).is_false()
