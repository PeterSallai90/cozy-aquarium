# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #242, the storage of save labels (G1, G2, G3, G14, G15, G18, G21, G22): SaveLabels and the label
## SaveSlots lists. Contract: section 3 of the technical plan, ADR 0018 rules 13 to 16.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Labels := preload("res://tests/helpers/save_label_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Names := preload("res://tests/helpers/name_api.gd")

const SLOT := "one.json"
const FILE := "one.label"

var _dir: String = ""
var _slots: RefCounted = null
var _refuse: bool = false
var _removed: Array[String] = []


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_labels")
	_refuse = false
	_removed = []
	_slots = Slots.slots(_dir, null, _remove)


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func _remove(path: String) -> Error:
	_removed.append(path.get_file())
	return ERR_CANT_CREATE if _refuse else DirAccess.remove_absolute(path)


func _path(file_name: String) -> String:
	return _dir.path_join(file_name)


## A good slot and the SaveLabels; null while the feature is missing.
func _start() -> RefCounted:
	Slots.write_slot(_dir, SLOT, "Tank")
	return Labels.labels(_slots)


func _read(labels: RefCounted, slot_file: String = SLOT) -> String:
	return labels.call("read", slot_file)


func _listed(slot_file: String = SLOT) -> String:
	return Labels.label_of(Slots.info_of(_slots, slot_file))


func _assert_loads(slot_file: String = SLOT) -> void:
	assert_int(_slots.call("kind_of", slot_file)).is_equal(SaveResult.Kind.OK)


func _save_hash() -> String:
	return FileAccess.get_sha256(_path(SLOT))


func test_g15_the_label_of_a_slot_is_in_a_file_beside_it() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	var script: GDScript = labels.get_script()
	assert_str(script.call("file_of", "slot_0badf00d.json")).is_equal("slot_0badf00d.label")


func test_g15_a_written_label_is_read_back_and_the_save_is_untouched() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	var bytes: PackedByteArray = SaveFixtures.read_bytes(_path(SLOT))
	var text: String = 'Őszi "nagy" kövek ' + Names.chr_of(0x9B5A) + Names.family()
	assert_int(labels.call("write", SLOT, text)).is_equal(OK)
	assert_str(_read(labels)).is_equal(text)
	assert_str(_listed()).is_equal(text)
	assert_str(SaveFixtures.read_text(_path(FILE))).is_equal(Labels.text_of(text))
	assert_bool(SaveFixtures.read_bytes(_path(SLOT)) == bytes).is_true()
	assert_array(Array(SaveFixtures.listing(_dir))).is_equal([SLOT, FILE].duplicate())


func test_g15_a_second_write_replaces_the_label_and_drops_the_mark() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Old", _save_hash())
	assert_int(labels.call("write", SLOT, "New")).is_equal(OK)
	assert_str(_read(labels)).is_equal("New")
	assert_bool(Labels.is_bound(_dir, SLOT)).is_false()


func test_g15_an_empty_label_removes_the_file_through_the_remover() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Old")
	assert_int(labels.call("write", SLOT, "")).is_equal(OK)
	assert_bool(FileAccess.file_exists(_path(FILE))).is_false()
	assert_array(_removed).contains([FILE])
	assert_int(labels.call("write", SLOT, "")).is_equal(OK)
	assert_str(_listed()).is_equal("")


func test_g02_without_a_label_file_there_is_no_label_and_listing_writes_nothing() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	var was: Dictionary = Slots.snapshot(_dir)
	assert_str(_read(labels)).is_equal("")
	assert_str(_listed()).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func test_g02_every_earlier_version_1_save_lists_without_a_label() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	SaveFixtures.write_bytes(
		_path("golden.json"), SaveFixtures.read_bytes(SaveFixtures.GOLDEN_PATH)
	)
	SaveFixtures.write_bytes(
		_path("minimal.json"), SaveFixtures.read_bytes(SaveFixtures.MINIMAL_PATH)
	)
	var was: Dictionary = Slots.snapshot(_dir)
	for file_name: String in ["golden.json", "minimal.json"]:
		_assert_loads(file_name)
		assert_str(_listed(file_name)).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


func _assert_broken_is_no_label(bytes: PackedByteArray, what: String) -> void:
	SaveFixtures.write_bytes(_path(FILE), bytes)
	var labels: RefCounted = Labels.labels(_slots)
	assert_str(_read(labels)).override_failure_message(what).is_equal("")
	assert_str(_listed()).override_failure_message(what).is_equal("")
	_assert_loads()
	(
		assert_bool(SaveFixtures.read_bytes(_path(FILE)) == bytes)
		. override_failure_message(what)
		. is_true()
	)


func test_g21_a_malformed_label_file_counts_as_no_label_and_stays() -> void:
	if _start() == null:
		return
	var cases: Array[String] = [
		"",
		"not json",
		'{"label": "cut',
		'["a"]',
		'"a"',
		"{}",
		'{"label": 7}',
		'{"label": null}',
		'{"label": "a", "only_for": 7}',
	]
	for text: String in cases:
		_assert_broken_is_no_label(text.to_utf8_buffer(), "'%s'" % text)


func test_g21_a_label_file_over_64_kib_counts_as_no_label() -> void:
	if _start() == null:
		return
	_assert_broken_is_no_label(Labels.text_of("x".repeat(65 * 1024)).to_utf8_buffer(), "65 KiB")


func test_g21_an_unreadable_label_counts_as_no_label_and_the_save_loads() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Hidden")
	Rig.lock(_dir, FILE)
	assert_str(_read(labels)).is_equal("")
	assert_str(_listed()).is_equal("")
	_assert_loads()
	Rig.unlock(_dir, FILE)
	assert_str(_listed()).is_equal("Hidden")


func test_g21_a_stored_label_that_breaks_r1_is_read_as_stored() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	for text: String in ["  two\r\nlines  ", "x".repeat(200), "   ", Names.chr_of(0x200B)]:
		Labels.write(_dir, SLOT, text)
		var bytes: PackedByteArray = SaveFixtures.read_bytes(_path(FILE))
		assert_str(_read(labels)).is_equal(text)
		assert_str(_listed()).is_equal(text)
		assert_bool(SaveFixtures.read_bytes(_path(FILE)) == bytes).is_true()


func test_g01_a_label_is_read_at_every_listing_also_for_a_cached_save() -> void:
	if _start() == null:
		return
	assert_str(_listed()).is_equal("")
	Labels.write(_dir, SLOT, "Later")
	assert_str(_listed()).is_equal("Later")
	Labels.write(_dir, SLOT, "Again")
	assert_str(_listed()).is_equal("Again")


func test_g03_the_autosave_never_has_a_label() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Slots.write_slot(_dir, Rig.AUTOSAVE, "Auto")
	Labels.write(_dir, Rig.AUTOSAVE, "Not shown")
	assert_str(_read(labels, Rig.AUTOSAVE)).is_equal("")
	assert_str(_listed(Rig.AUTOSAVE)).is_equal("")


func test_g03_a_damaged_or_newer_slot_lists_without_a_label_and_the_file_stays() -> void:
	if _start() == null:
		return
	Slots.write_damaged(_dir, "bad.json")
	Slots.write_newer(_dir, "new.json")
	Labels.write(_dir, "bad.json", "Bad")
	Labels.write(_dir, "new.json", "New")
	var was: Dictionary = Slots.snapshot(_dir)
	assert_str(_listed("bad.json")).is_equal("")
	assert_str(_listed("new.json")).is_equal("")
	assert_dict(Slots.snapshot(_dir)).is_equal(was)


# --- the mark of a replace (rule 14) ------------------------------------------------------------


func test_g18_bind_without_a_label_file_is_ok_and_makes_none() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	assert_int(labels.call("bind", SLOT)).is_equal(OK)
	assert_bool(FileAccess.file_exists(_path(FILE))).is_false()


func test_g18_a_bound_label_counts_only_while_the_save_has_those_bytes() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Keep")
	var old_bytes: PackedByteArray = SaveFixtures.read_bytes(_path(SLOT))
	assert_int(labels.call("bind", SLOT)).is_equal(OK)
	assert_str(SaveFixtures.read_text(_path(FILE))).is_equal(Labels.text_of("Keep", _save_hash()))
	assert_str(_listed()).is_equal("Keep")
	Slots.write_slot(_dir, SLOT, "Other content")
	var file_bytes: PackedByteArray = SaveFixtures.read_bytes(_path(FILE))
	assert_str(_read(labels)).is_equal("")
	assert_str(_listed()).is_equal("")
	assert_bool(SaveFixtures.read_bytes(_path(FILE)) == file_bytes).is_true()
	# A stop during a replace: the hash decides, whichever bytes are there.
	SaveFixtures.write_bytes(_path(SLOT), old_bytes)
	assert_str(_listed()).is_equal("Keep")


func test_g18_bind_leaves_a_malformed_label_file_and_is_ok() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	SaveFixtures.write_text(_path(FILE), "not json")
	assert_int(labels.call("bind", SLOT)).is_equal(OK)
	assert_str(SaveFixtures.read_text(_path(FILE))).is_equal("not json")


func test_g18_bind_fails_when_the_label_file_cannot_be_written_or_read() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Keep")
	SaveFixtures.write_text(_path(FILE + ".tmp").path_join("keep.txt"), "x")
	assert_int(labels.call("bind", SLOT)).is_not_equal(OK)
	assert_str(_read(labels)).is_equal("Keep")
	SaveFixtures.remove_dir(_path(FILE + ".tmp"))
	Rig.lock(_dir, FILE)
	assert_int(labels.call("bind", SLOT)).is_not_equal(OK)
	Rig.unlock(_dir, FILE)


func test_g18_settle_takes_a_fitting_mark_out_and_removes_a_stale_label() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Keep", _save_hash())
	labels.call("settle", SLOT)
	assert_str(SaveFixtures.read_text(_path(FILE))).is_equal(Labels.text_of("Keep"))
	Labels.write(_dir, SLOT, "Stale", "0".repeat(64))
	labels.call("settle", SLOT)
	assert_bool(FileAccess.file_exists(_path(FILE))).is_false()


func test_g18_bind_fails_on_a_locked_save_and_leaves_the_label_file() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Keep")
	var file_bytes: PackedByteArray = SaveFixtures.read_bytes(_path(FILE))
	Rig.lock(_dir, SLOT)
	var error: Error = labels.call("bind", SLOT)
	Rig.unlock(_dir, SLOT)
	assert_int(error).is_not_equal(OK)
	assert_bool(SaveFixtures.read_bytes(_path(FILE)) == file_bytes).is_true()


func test_g18_settle_keeps_a_bound_label_while_the_save_is_locked() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Keep", _save_hash())
	Rig.lock(_dir, SLOT)
	labels.call("settle", SLOT)
	Rig.unlock(_dir, SLOT)
	assert_str(_read(labels)).is_equal("Keep")


func test_g18_settle_removes_a_bound_label_when_nothing_is_at_the_save_path() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	Labels.write(_dir, SLOT, "Stale", _save_hash())
	DirAccess.remove_absolute(_path(SLOT))
	labels.call("settle", SLOT)
	assert_bool(FileAccess.file_exists(_path(FILE))).is_false()


func test_g22_remove_is_ok_without_a_file_and_reports_a_refused_removal() -> void:
	var labels: RefCounted = _start()
	if labels == null:
		return
	assert_int(labels.call("remove", SLOT)).is_equal(OK)
	Labels.write(_dir, SLOT, "Gone")
	_refuse = true
	assert_int(labels.call("remove", SLOT)).is_not_equal(OK)
	_refuse = false
	assert_int(labels.call("remove", SLOT)).is_equal(OK)
	assert_bool(FileAccess.file_exists(_path(FILE))).is_false()
	assert_array(_removed).contains([FILE])
