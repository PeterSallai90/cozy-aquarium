# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #242 at the AquariumSession: a new save with a label (G6, G7), saving again (G9 to G12), rename
## (G15, G16, G17) and safety (G18 to G22).

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Labels := preload("res://tests/helpers/save_label_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const TARGET := "target.json"
const OWN := "own.json"
const SEED := 242


## Puts a folder in the way of the new slot's label while the name is being chosen. An entry made
## earlier would count the name as used (ADR 0018 rule 1).
class BlockingUids:
	extends UidGenerator
	var folder: String = ""

	func generate(model: AquariumModel) -> String:
		var uid: String = super(model)
		var blocker: String = folder.path_join("slot_%s.label.tmp" % uid)
		SaveFixtures.write_text(blocker.path_join("keep.txt"), "x")
		return uid


var _dir: String = ""
var _r: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_label_session")
	_r = Rig.new()


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A new aquarium beside the labelled slot TARGET; false while the feature is missing.
func _start() -> bool:
	Slots.write_slot(_dir, TARGET, "Target", Slots.OLDER)
	Labels.write(_dir, TARGET, "Target label")
	return _r.start(_dir) and Labels.supported(_r)


## The same, saved as "Mine" with the label "My label" and then changed to "Changed".
func _start_with_own() -> bool:
	if not _start():
		return false
	_r.rename("Mine")
	var result: SaveResult = Labels.save_new(_r, "My label")
	assert_bool(result.is_ok()).is_true()
	_r.rename("Changed")
	return result.is_ok()


## The names the seeded session gives to its new slots, in order.
func _predicted() -> String:
	var other: RefCounted = Slots.slots(_dir, null, Callable(), UidGenerator.new(SEED))
	return other.call("new_file_name")


## A session whose new slot names are known.
func _start_seeded(uids: UidGenerator = null) -> bool:
	if not _r.start(_dir) or not Labels.supported(_r):
		return false
	var store: SaveStore = Slots.store()
	var used: UidGenerator = uids if uids != null else UidGenerator.new(SEED)
	_r.slots = Slots.slots(_dir, store, Callable(), used)
	var script: GDScript = load(Slots.SESSION_SCRIPT) as GDScript
	_r.session = script.new(_r.model, _r.history, _r.slots, store)
	return true


func _listed(file_name: String) -> String:
	return Labels.listed(_r, file_name)


func _stored(file_name: String) -> String:
	return Labels.stored(_dir, file_name)


func _list_names() -> Array[String]:
	var result: Array[String] = []
	for info: SaveSlotInfo in _r.session.call("list_slots"):
		result.append(info.file_name)
	return result


func _info(file_name: String) -> SaveSlotInfo:
	for info: SaveSlotInfo in _r.session.call("list_slots"):
		if info.file_name == file_name:
			return info
	return null


func _rename(file_name: String, label: String) -> SaveResult:
	return Labels.rename_slot(_r, file_name, label)


func _hash_of_content() -> String:
	return SaveCodec.new().content_hash(_r.model)


# --- G6, G7: a new save -------------------------------------------------------------------------


func test_g06_a_new_save_has_the_label_and_keeps_name_and_undo_history() -> void:
	if not _start():
		return
	_r.rename("Mine")
	var undo_count: int = _r.history.get_undo_count()
	var result: SaveResult = Labels.save_new(_r, "Before the rocks")
	assert_bool(result.is_ok()).is_true()
	assert_str(_stored(_r.own())).is_equal("Before the rocks")
	assert_str(_listed(_r.own())).is_equal("Before the rocks")
	assert_str(_r.model.get_aquarium_name()).is_equal("Mine")
	assert_str(_r.stored_name(_r.own())).is_equal("Mine")
	assert_int(_r.history.get_undo_count()).is_equal(undo_count)
	assert_bool(_r.unsaved()).is_false()
	var content: Dictionary = SaveFixtures.read_json(_r.path(_r.own()))
	assert_int(int(content["format_version"])).is_equal(1)
	assert_bool(content.has("label")).is_false()


func test_g07_a_new_save_with_no_label_has_no_label_file() -> void:
	if not _start():
		return
	assert_bool(Labels.save_new(_r, "").is_ok()).is_true()
	assert_str(_stored(_r.own())).is_equal(Labels.NO_FILE)
	assert_str(_listed(_r.own())).is_equal("")


func test_g07_a_label_another_save_has_is_accepted() -> void:
	if not _start():
		return
	assert_bool(Labels.save_new(_r, "Target label").is_ok()).is_true()
	assert_str(_listed(_r.own())).is_equal("Target label")
	assert_str(_listed(TARGET)).is_equal("Target label")


# --- G9 to G12: saving again --------------------------------------------------------------------


func test_g09_save_keeps_the_label_of_the_own_slot() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_r.own()).is_equal(own)
	assert_str(_r.stored_name(own)).is_equal("Changed")
	assert_str(_listed(own)).is_equal("My label")


func test_g09_choosing_the_own_slot_keeps_its_label() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	assert_bool(_r.save_to(own).is_ok()).is_true()
	assert_str(_stored(own)).is_equal("My label")
	assert_bool(Labels.is_bound(_dir, own)).is_false()


func test_g10_a_replaced_slot_has_no_label_any_more() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	assert_bool(_r.save_to(TARGET).is_ok()).is_true()
	assert_str(_stored(TARGET)).is_equal(Labels.NO_FILE)
	assert_str(_listed(TARGET)).is_equal("")
	assert_str(_listed(own)).is_equal("My label")


func test_g10_a_label_file_that_cannot_be_removed_after_a_replace_has_no_effect() -> void:
	if not _start():
		return
	_r.refuse_remove = true
	assert_bool(_r.save_to(TARGET).is_ok()).is_true()
	assert_str(_listed(TARGET)).is_equal("")
	_r.refuse_remove = false
	# Nor after a later Save of the now own slot.
	_r.rename("Later")
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_listed(TARGET)).is_equal("")


func test_g11_a_newer_own_file_gives_a_new_slot_without_label_and_keeps_the_old() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	Slots.write_newer(_dir, own)
	var save_bytes: PackedByteArray = _r.bytes(own)
	var label_bytes: PackedByteArray = _r.bytes(Labels.label_file(own))
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_r.own()).is_not_equal(own)
	assert_str(_stored(_r.own())).is_equal(Labels.NO_FILE)
	assert_bool(_r.bytes(own) == save_bytes).is_true()
	assert_bool(_r.bytes(Labels.label_file(own)) == label_bytes).is_true()


func test_g12_an_autosave_has_no_label_and_changes_none() -> void:
	if not _start_with_own():
		return
	var label_bytes: PackedByteArray = _r.bytes(Labels.label_file(_r.own()))
	assert_str(_r.tick()).is_not_equal("NOT_STARTED")
	assert_bool(_r.exists(AUTOSAVE)).is_true()
	assert_bool(_r.exists("autosave.label")).is_false()
	assert_str(_listed(AUTOSAVE)).is_equal("")
	assert_bool(_r.bytes(Labels.label_file(_r.own())) == label_bytes).is_true()
	assert_str(_listed(TARGET)).is_equal("Target label")


func test_g12_save_after_opening_the_autosave_keeps_the_label_of_the_linked_slot() -> void:
	Slots.write_slot(_dir, OWN, "Linked", Slots.OLDER)
	Labels.write(_dir, OWN, "Linked label")
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	Rig.write_link(_dir, OWN)
	if not _r.start(_dir) or not Labels.supported(_r):
		return
	assert_bool(_r.load_slot(AUTOSAVE).is_ok()).is_true()
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_r.stored_name(OWN)).is_equal("Recovered")
	assert_str(_listed(OWN)).is_equal("Linked label")


# --- G15, G16, G17: rename ----------------------------------------------------------------------


func test_g15_a_rename_changes_only_the_label_not_content_date_or_order() -> void:
	if not _start_with_own():
		return
	Slots.write_slot(_dir, "newer_one.json", "Newest", "2027-01-01T00:00:00Z")
	var order: Array[String] = _list_names()
	var modified: String = _info(TARGET).modified
	var bytes: PackedByteArray = _r.bytes(TARGET)
	assert_bool(_rename(TARGET, "Renamed").is_ok()).is_true()
	assert_str(_listed(TARGET)).is_equal("Renamed")
	assert_bool(_r.bytes(TARGET) == bytes).is_true()
	assert_str(_info(TARGET).modified).is_equal(modified)
	assert_array(_list_names()).is_equal(order)


func test_g15_an_empty_rename_removes_the_label() -> void:
	if not _start():
		return
	assert_bool(_rename(TARGET, "").is_ok()).is_true()
	assert_str(_stored(TARGET)).is_equal(Labels.NO_FILE)
	assert_str(_listed(TARGET)).is_equal("")
	assert_bool(_r.exists(TARGET)).is_true()


## Rename of `file_name` leaves everything about the open aquarium as it was.
func _assert_rename_leaves_the_aquarium(file_name: String, unsaved: bool) -> void:
	assert_bool(_r.unsaved()).is_equal(unsaved)
	var own: String = _r.own()
	var aquarium: String = _r.model.get_aquarium_name()
	var content: String = _hash_of_content()
	var undo_count: int = _r.history.get_undo_count()
	var was: Dictionary = Slots.snapshot(_dir)
	assert_bool(_rename(file_name, "Fresh label").is_ok()).is_true()
	assert_str(_listed(file_name)).is_equal("Fresh label")
	assert_str(_r.own()).is_equal(own)
	assert_str(_r.model.get_aquarium_name()).is_equal(aquarium)
	assert_str(_hash_of_content()).is_equal(content)
	assert_int(_r.history.get_undo_count()).is_equal(undo_count)
	assert_bool(_r.unsaved()).is_equal(unsaved)
	var now: Dictionary = Slots.snapshot(_dir)
	was.erase(Labels.label_file(file_name))
	now.erase(Labels.label_file(file_name))
	assert_dict(now).is_equal(was)


func test_g16_renaming_the_own_slot_of_a_saved_aquarium_keeps_it_saved() -> void:
	if not _start_with_own():
		return
	_r.save()
	_assert_rename_leaves_the_aquarium(_r.own(), false)


func test_g16_renaming_the_own_slot_of_an_unsaved_aquarium_keeps_it_unsaved() -> void:
	if not _start_with_own():
		return
	_assert_rename_leaves_the_aquarium(_r.own(), true)


func test_g16_renaming_another_slot_leaves_the_saved_aquarium() -> void:
	if not _start_with_own():
		return
	_r.save()
	_assert_rename_leaves_the_aquarium(TARGET, false)


func test_g16_renaming_another_slot_leaves_the_unsaved_aquarium_and_the_autosave() -> void:
	if not _start_with_own():
		return
	_r.tick()
	assert_bool(_r.exists(AUTOSAVE)).is_true()
	_assert_rename_leaves_the_aquarium(TARGET, true)


func test_g16_renaming_keeps_a_leftover_autosave_of_an_earlier_run() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	if not _start():
		return
	_assert_rename_leaves_the_aquarium(TARGET, false)
	assert_bool(_r.leftover()).is_true()


func test_g16_undo_does_not_undo_a_label_change() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	assert_bool(_rename(own, "Stays").is_ok()).is_true()
	_r.history.undo()
	assert_str(_r.model.get_aquarium_name()).is_equal("Mine")
	assert_str(_listed(own)).is_equal("Stays")


func test_g16_a_running_autosave_ends_before_the_label_is_written() -> void:
	if not _start_with_own():
		return
	_r.outcomes.clear()
	assert_bool(_r.start_autosave()).is_true()
	assert_bool(_rename(_r.own(), "During").is_ok()).is_true()
	assert_bool(_r.is_autosaving()).is_false()
	assert_int(_r.outcomes.size()).is_equal(1)
	assert_str(_listed(_r.own())).is_equal("During")


func test_g17_an_aquarium_rename_changes_no_label_and_a_later_save_keeps_it() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	var was: Dictionary = Slots.snapshot(_dir)
	_r.rename("Renamed tank")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_r.stored_name(own)).is_equal("Renamed tank")
	assert_str(_listed(own)).is_equal("My label")
	assert_str(_listed(TARGET)).is_equal("Target label")


# --- G18: failed writes -------------------------------------------------------------------------


func _assert_no_new_save(result: SaveResult, kind: SaveResult.Kind, was: Dictionary) -> void:
	assert_str(str(SaveResult.Kind.find_key(result.kind))).is_equal(
		str(SaveResult.Kind.find_key(kind))
	)
	assert_str(_r.own()).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g18_a_new_save_whose_label_cannot_be_written_makes_no_save() -> void:
	Slots.write_slot(_dir, TARGET, "Target", Slots.OLDER)
	var uids: BlockingUids = BlockingUids.new(SEED)
	uids.folder = _dir
	if not _start_seeded(uids):
		return
	var made: String = _predicted()
	var result: SaveResult = Labels.save_new(_r, "Label")
	assert_int(result.kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_str(_r.own()).is_equal("")
	assert_bool(_r.exists(made)).is_false()
	assert_str(_stored(made)).is_equal(Labels.NO_FILE)


func test_g18_a_failed_new_save_leaves_no_label_behind() -> void:
	if not _start():
		return
	_r.stamp = "not a stamp"
	var was: Dictionary = Slots.snapshot(_dir)
	var result: SaveResult = Labels.save_new(_r, "Label")
	_assert_no_new_save(result, SaveResult.Kind.INTERNAL, was)


## A replace that fails: the old content keeps its label, and the label file is not left marked.
func _assert_replace_keeps_the_label(blocked: String) -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	var bytes: PackedByteArray = _r.bytes(TARGET)
	_r.block_write(blocked)
	var result: SaveResult = _r.save_to(TARGET)
	assert_int(result.kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_bool(_r.bytes(TARGET) == bytes).is_true()
	assert_str(_listed(TARGET)).is_equal("Target label")
	assert_bool(Labels.is_bound(_dir, TARGET)).is_false()
	assert_str(_r.own()).is_equal(own)


func test_g18_a_failed_replace_keeps_content_and_label() -> void:
	_assert_replace_keeps_the_label(TARGET)


func test_g18_a_slot_whose_label_cannot_be_marked_is_not_written() -> void:
	_assert_replace_keeps_the_label("target.label")


func test_g18_a_slot_whose_label_cannot_be_read_is_not_written() -> void:
	if not _start_with_own():
		return
	var bytes: PackedByteArray = _r.bytes(TARGET)
	Rig.lock(_dir, "target.label")
	var result: SaveResult = _r.save_to(TARGET)
	Rig.unlock(_dir, "target.label")
	assert_int(result.kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_bool(_r.bytes(TARGET) == bytes).is_true()
	assert_str(_listed(TARGET)).is_equal("Target label")


func test_g18_a_refused_replace_leaves_the_label_file_as_it_is() -> void:
	if not _start():
		return
	Slots.write_newer(_dir, TARGET)
	var label_bytes: PackedByteArray = _r.bytes("target.label")
	assert_int(_r.save_to(TARGET).kind).is_equal(SaveResult.Kind.NEWER_VERSION)
	assert_bool(_r.bytes("target.label") == label_bytes).is_true()


func test_g18_an_interrupted_replace_never_gives_the_label_to_new_content() -> void:
	if not _start():
		return
	var old_hash: String = FileAccess.get_sha256(_r.path(TARGET))
	Labels.write(_dir, TARGET, "Target label", old_hash)
	assert_str(_listed(TARGET)).is_equal("Target label")
	Slots.write_slot(_dir, TARGET, "New content", Slots.NEWER)
	assert_str(_listed(TARGET)).is_equal("")


func test_g18_save_of_the_own_slot_takes_out_a_fitting_mark() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	Labels.write(_dir, own, "My label", FileAccess.get_sha256(_r.path(own)))
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_listed(own)).is_equal("My label")
	assert_bool(Labels.is_bound(_dir, own)).is_false()


func test_g18_save_of_the_own_slot_drops_a_mark_of_other_content() -> void:
	if not _start_with_own():
		return
	var own: String = _r.own()
	Labels.write(_dir, own, "Of other content", "0".repeat(64))
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(_listed(own)).is_equal("")


# --- G19, G20: rename fails ---------------------------------------------------------------------


func test_g19_a_rename_that_cannot_be_written_keeps_content_and_label() -> void:
	if not _start():
		return
	_r.block_write("target.label")
	var was: Dictionary = Slots.snapshot(_dir)
	assert_int(_rename(TARGET, "New").kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_dict(Slots.snapshot(_dir)).is_equal(was)
	assert_str(_listed(TARGET)).is_equal("Target label")
	assert_bool(_r.load_slot(TARGET).is_ok()).is_true()


func test_g19_a_label_that_cannot_be_removed_stays() -> void:
	if not _start():
		return
	_r.refuse_remove = true
	assert_int(_rename(TARGET, "").kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_str(_listed(TARGET)).is_equal("Target label")


func _assert_rename_refused(kind: SaveResult.Kind, was: Dictionary) -> void:
	var result: SaveResult = _rename(TARGET, "New")
	assert_str(str(SaveResult.Kind.find_key(result.kind))).is_equal(
		str(SaveResult.Kind.find_key(kind))
	)
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g20_a_save_that_became_damaged_is_not_renamed() -> void:
	if not _start():
		return
	_list_names()
	Slots.write_damaged(_dir, TARGET)
	_assert_rename_refused(SaveResult.Kind.DAMAGED, Slots.snapshot(_dir))
	assert_int(_info(TARGET).kind).is_equal(SaveResult.Kind.DAMAGED)


func test_g20_a_save_that_became_newer_is_not_renamed() -> void:
	if not _start():
		return
	_list_names()
	Slots.write_newer(_dir, TARGET)
	_assert_rename_refused(SaveResult.Kind.NEWER_VERSION, Slots.snapshot(_dir))


func test_g20_a_save_that_is_gone_is_not_renamed() -> void:
	if not _start():
		return
	_list_names()
	DirAccess.remove_absolute(_r.path(TARGET))
	_assert_rename_refused(SaveResult.Kind.NOT_FOUND, Slots.snapshot(_dir))


func test_g20_a_save_that_cannot_be_read_is_not_renamed() -> void:
	if not _start():
		return
	var label_bytes: PackedByteArray = _r.bytes("target.label")
	Rig.lock(_dir, TARGET)
	var result: SaveResult = _rename(TARGET, "New")
	Rig.unlock(_dir, TARGET)
	assert_int(result.kind).is_equal(SaveResult.Kind.NOT_FOUND)
	assert_bool(_r.bytes("target.label") == label_bytes).is_true()


func test_g13_the_autosave_cannot_be_renamed() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	if not _start():
		return
	var was: Dictionary = Slots.snapshot(_dir)
	assert_int(_rename(AUTOSAVE, "New").kind).is_equal(SaveResult.Kind.INTERNAL)
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


# --- G21, G22 -----------------------------------------------------------------------------------


func test_g21_a_save_with_a_broken_label_file_is_listed_and_loads() -> void:
	if not _start():
		return
	SaveFixtures.write_text(_r.path("target.label"), "not json")
	assert_str(_listed(TARGET)).is_equal("")
	assert_bool(_r.load_slot(TARGET).is_ok()).is_true()
	assert_bool(_r.save().is_ok()).is_true()
	assert_str(SaveFixtures.read_text(_r.path("target.label"))).is_equal("not json")


func test_g22_delete_takes_the_label_with_the_slot() -> void:
	if not _start():
		return
	assert_int(_r.delete_slot(TARGET)).is_equal(OK)
	assert_array(_r.files()).is_empty()


func test_g22_no_later_save_inherits_the_label_of_a_deleted_slot() -> void:
	if not _start_seeded():
		return
	var made: String = _predicted()
	assert_bool(Labels.save_new(_r, "Old label").is_ok()).is_true()
	assert_str(_r.own()).is_equal(made)
	assert_int(_r.delete_slot(made)).is_equal(OK)
	# The same random source again, so the same name comes back.
	assert_bool(_start_seeded()).is_true()
	assert_bool(_r.save_new().is_ok()).is_true()
	assert_str(_r.own()).is_equal(made)
	assert_str(_listed(made)).is_equal("")


func test_g22_a_label_that_cannot_be_removed_stops_the_delete() -> void:
	if not _start():
		return
	_r.refuse_remove = true
	assert_int(_r.delete_slot(TARGET)).is_not_equal(OK)
	assert_bool(_r.exists(TARGET)).is_true()
	assert_str(_listed(TARGET)).is_equal("Target label")
