# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #214: SaveSlots, the only code that knows folder and file names (A4, A10, A13, A18), and
## SaveStore.read. Every test works in an injected folder below user://test_saves/.

const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

var _dir: String = ""
var _removed: Array[String] = []
var _refused_suffix: String = ""


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_slots")
	_removed = []
	_refused_suffix = ""


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func _slots(remover: Callable = Callable(), uids: UidGenerator = null) -> RefCounted:
	var result: RefCounted = Slots.slots(_dir, null, remover, uids)
	assert_object(result).override_failure_message("SaveSlots is missing").is_not_null()
	return result


## Removes the file unless its path ends with _refused_suffix; records every call.
func _remove(path: String) -> Error:
	_removed.append(path.get_file())
	if _refused_suffix != "" and path.ends_with(_refused_suffix):
		return ERR_CANT_CREATE
	return DirAccess.remove_absolute(path)


func _path(file_name: String) -> String:
	return _dir.path_join(file_name)


# --- SaveStore.read ---------------------------------------------------------------------------


func test_a10_read_decodes_a_file_without_a_live_model_and_never_writes_it() -> void:
	var store: SaveStore = Slots.store()
	var has_read: bool = store.has_method("read")
	assert_bool(has_read).override_failure_message("SaveStore.read() is missing").is_true()
	if not has_read:
		return
	Slots.write_slot(_dir, "good.json", "Good")
	Slots.write_damaged(_dir, "bad.json")
	Slots.write_newer(_dir, "new.json")
	var files_before: Dictionary = Slots.snapshot(_dir)
	var good: SaveResult = store.call("read", _path("good.json"))
	assert_int(good.kind).is_equal(SaveResult.Kind.OK)
	assert_str(SaveFixtures.model_of(good).get_aquarium_name()).is_equal("Good")
	var bad: SaveResult = store.call("read", _path("bad.json"))
	assert_int(bad.kind).is_equal(SaveResult.Kind.DAMAGED)
	var newer: SaveResult = store.call("read", _path("new.json"))
	assert_int(newer.kind).is_equal(SaveResult.Kind.NEWER_VERSION)
	var gone: SaveResult = store.call("read", _path("gone.json"))
	assert_int(gone.kind).is_equal(SaveResult.Kind.NOT_FOUND)
	assert_dict(Slots.snapshot(_dir)).is_equal(files_before)


# --- A4: the list and its order ---------------------------------------------------------------


func test_a04_each_slot_carries_the_name_the_date_and_ok_from_its_file() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_slot(_dir, "slot_00000001.json", "Árvíztűrő 熱帯魚", Slots.NEWER)
	var info: Object = Slots.info_of(slots, "slot_00000001.json")
	assert_object(info).is_not_null()
	if info == null:
		return
	assert_str(info.get("aquarium_name")).is_equal("Árvíztűrő 熱帯魚")
	assert_str(info.get("modified")).is_equal(Slots.NEWER)
	assert_int(info.get("kind")).is_equal(SaveResult.Kind.OK)


func test_a04_newest_first_equal_dates_by_file_name() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_slot(_dir, "a_old.json", "old", Slots.OLDER)
	Slots.write_slot(_dir, "d_same.json", "same d", Slots.STAMP)
	Slots.write_slot(_dir, "b_same.json", "same b", Slots.STAMP)
	Slots.write_slot(_dir, "c_new.json", "new", Slots.NEWER)
	assert_array(Slots.file_names(slots)).is_equal(
		["c_new.json", "b_same.json", "d_same.json", "a_old.json"]
	)


func test_a04_files_without_a_readable_date_come_last_ordered_by_file_name() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_newer(_dir, "c_newer.json")
	Slots.write_slot(_dir, "z_dated.json", "dated", Slots.OLDER)
	Slots.write_undated(_dir, "b_undated.json")
	Slots.write_damaged(_dir, "a_damaged.json")
	assert_array(Slots.file_names(slots)).is_equal(
		["z_dated.json", "a_damaged.json", "b_undated.json", "c_newer.json"]
	)


func test_a04_a_file_without_modified_has_no_date_rather_than_the_time_of_listing() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_undated(_dir, "undated.json")
	var info: Object = Slots.info_of(slots, "undated.json")
	assert_object(info).is_not_null()
	if info == null:
		return
	assert_str(info.get("modified")).is_equal("")
	assert_int(info.get("kind")).is_equal(SaveResult.Kind.OK)


func test_a04_the_number_of_slots_is_not_limited() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	for index: int in 40:
		Slots.write_slot(_dir, "slot_%08x.json" % index, "n%d" % index)
	assert_int(Slots.list(slots).size()).is_equal(40)


func test_a04_the_list_follows_changed_and_removed_files() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_slot(_dir, "one.json", "first")
	Slots.write_slot(_dir, "two.json", "second")
	assert_int(Slots.list(slots).size()).is_equal(2)
	Slots.write_slot(_dir, "one.json", "a much longer new name", Slots.NEWER)
	DirAccess.remove_absolute(_path("two.json"))
	assert_array(Slots.file_names(slots)).is_equal(["one.json"])
	var info: Object = Slots.info_of(slots, "one.json")
	if info != null:
		assert_str(info.get("aquarium_name")).is_equal("a much longer new name")


func test_a06_a_missing_and_an_empty_folder_list_nothing_and_nothing_is_created() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	assert_array(Slots.list(slots)).is_empty()
	var missing: String = _path("not_there")
	assert_array(Slots.list(Slots.slots(missing))).is_empty()
	assert_bool(DirAccess.dir_exists_absolute(missing)).is_false()


# --- A10: damaged and newer files ---------------------------------------------------------------


func test_a10_damaged_empty_oversized_and_newer_files_are_listed_and_left_as_they_are() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_damaged(_dir, "damaged.json")
	SaveFixtures.write_bytes(_path("empty.json"), PackedByteArray())
	SaveFixtures.write_bytes(
		_path("huge.json"), SaveFixtures.padded_bytes(SaveFixtures.MAX_FILE_BYTES + 1)
	)
	Slots.write_newer(_dir, "newer.json")
	var files_before: Dictionary = Slots.snapshot(_dir)
	var expected: Dictionary = {
		"damaged.json": SaveResult.Kind.DAMAGED,
		"empty.json": SaveResult.Kind.DAMAGED,
		"huge.json": SaveResult.Kind.DAMAGED,
		"newer.json": SaveResult.Kind.NEWER_VERSION,
	}
	assert_int(Slots.list(slots).size()).is_equal(4)
	for file_name: String in expected:
		var info: Object = Slots.info_of(slots, file_name)
		assert_object(info).override_failure_message(file_name).is_not_null()
		if info == null:
			continue
		assert_int(info.get("kind")).override_failure_message(file_name).is_equal(
			expected[file_name]
		)
		assert_str(info.get("aquarium_name")).is_equal("")
		assert_str(info.get("modified")).is_equal("")
		assert_int(slots.call("kind_of", file_name)).is_equal(expected[file_name])
	assert_dict(Slots.snapshot(_dir)).is_equal(files_before)


func test_a10_a_damaged_and_a_newer_file_can_be_deleted() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_damaged(_dir, "damaged.json")
	Slots.write_newer(_dir, "newer.json")
	assert_bool(Slots.succeeded(slots.call("delete", "damaged.json"))).is_true()
	assert_bool(Slots.succeeded(slots.call("delete", "newer.json"))).is_true()
	assert_array(SaveFixtures.listing(_dir)).is_empty()


func test_a19_kind_of_reads_the_file_as_it_is_now() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_slot(_dir, "one.json", "one")
	assert_int(slots.call("kind_of", "one.json")).is_equal(SaveResult.Kind.OK)
	Slots.list(slots)
	Slots.write_newer(_dir, "one.json")
	assert_int(slots.call("kind_of", "one.json")).is_equal(SaveResult.Kind.NEWER_VERSION)
	assert_int(slots.call("kind_of", "none.json")).is_equal(SaveResult.Kind.NOT_FOUND)


# --- A13: what the list shows, lone temporary files, new names --------------------------------


func test_a13_only_json_files_are_listed_and_the_others_stay() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_slot(_dir, "one.json", "one")
	Slots.write_slot(_dir, "my holiday.json", "hand made")
	SaveFixtures.write_text(_path("notes.txt"), "x")
	SaveFixtures.write_text(_path("notes.txt.tmp"), "x")
	SaveFixtures.write_text(_path("slot_00000001.png"), "x")
	DirAccess.make_dir_recursive_absolute(_path("folder.json"))
	var names: Array[String] = Slots.file_names(slots)
	names.sort()
	assert_array(names).is_equal(["my holiday.json", "one.json"])
	assert_bool(FileAccess.file_exists(_path("notes.txt.tmp"))).is_true()


func test_a13_a_lone_tmp_that_loads_becomes_its_slot() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	var path: String = Slots.write_slot(_dir, "slot_0000000a.json", "Rescued")
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	DirAccess.rename_absolute(path, path + ".tmp")
	assert_array(Slots.file_names(slots)).is_equal(["slot_0000000a.json"])
	assert_array(SaveFixtures.listing(_dir)).is_equal(["slot_0000000a.json"])
	assert_bool(SaveFixtures.read_bytes(path) == bytes).is_true()


func test_a13_a_damaged_or_newer_lone_tmp_is_ignored_and_left_on_disk() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_damaged(_dir, "slot_0000000b.json.tmp")
	Slots.write_newer(_dir, "slot_0000000c.json.tmp")
	var files_before: Dictionary = Slots.snapshot(_dir)
	assert_array(Slots.list(slots)).is_empty()
	assert_dict(Slots.snapshot(_dir)).is_equal(files_before)


func test_a13_a_tmp_beside_its_json_changes_neither() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	Slots.write_slot(_dir, "slot_0000000d.json", "kept")
	var other: String = Slots.write_slot(_dir, "other.json", "unfinished")
	DirAccess.rename_absolute(other, _path("slot_0000000d.json.tmp"))
	var files_before: Dictionary = Slots.snapshot(_dir)
	assert_array(Slots.file_names(slots)).is_equal(["slot_0000000d.json"])
	assert_dict(Slots.snapshot(_dir)).is_equal(files_before)


func test_a13_new_names_are_slot_and_eight_hex_digits_and_not_numbered() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	var pattern: RegEx = RegEx.create_from_string("^slot_[0-9a-f]{8}\\.json$")
	var seen: Dictionary = {}
	for index: int in 20:
		var file_name: String = slots.call("new_file_name")
		assert_object(pattern.search(file_name)).override_failure_message(file_name).is_not_null()
		seen[file_name] = true
	assert_int(seen.size()).is_equal(20)
	assert_array(SaveFixtures.listing(_dir)).is_empty()


func test_a13_path_of_is_the_file_in_the_folder() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	assert_str(slots.call("path_of", "slot_00000001.json")).is_equal(_path("slot_00000001.json"))


## The same seed proposes the same first name; once any file uses it, another one is taken.
func _assert_name_is_avoided(entry_of: Callable) -> void:
	var first: RefCounted = _slots(Callable(), UidGenerator.new(214))
	if first == null:
		return
	var taken: String = first.call("new_file_name")
	var twin: RefCounted = _slots(Callable(), UidGenerator.new(214))
	assert_str(twin.call("new_file_name")).is_equal(taken)
	var entry: String = entry_of.call(taken.get_basename())
	SaveFixtures.write_text(_path(entry), "x")
	var second: RefCounted = _slots(Callable(), UidGenerator.new(214))
	var other: String = second.call("new_file_name")
	assert_str(other.to_lower()).override_failure_message(entry).is_not_equal(taken)


func test_a13_a_new_name_is_never_one_of_a_json_file() -> void:
	_assert_name_is_avoided(func(base: String) -> String: return base + ".json")


func test_a13_a_new_name_is_never_one_of_a_lone_tmp() -> void:
	_assert_name_is_avoided(func(base: String) -> String: return base + ".json.tmp")


func test_a13_a_new_name_is_never_one_of_a_leftover_of_any_kind_or_case() -> void:
	_assert_name_is_avoided(func(base: String) -> String: return base.to_upper() + ".PNG")


# --- A18: delete ------------------------------------------------------------------------------


func test_a18_delete_removes_the_tmp_first_then_the_json_and_nothing_else() -> void:
	var slots: RefCounted = _slots(_remove)
	if slots == null:
		return
	Slots.write_slot(_dir, "slot_00000001.json", "gone")
	Slots.write_slot(_dir, "slot_00000002.json", "stays")
	SaveFixtures.write_text(_path("slot_00000001.json.tmp"), "leftover")
	# #242 G22: the label files of the slot go too, before the .json.
	SaveFixtures.write_text(_path("slot_00000001.label.tmp"), "leftover")
	SaveFixtures.write_text(_path("slot_00000001.label"), '{"label": "gone"}\n')
	assert_bool(Slots.succeeded(slots.call("delete", "slot_00000001.json"))).is_true()
	assert_array(SaveFixtures.listing(_dir)).is_equal(["slot_00000002.json"])
	(
		assert_array(_removed)
		. is_equal(
			[
				"slot_00000001.json.tmp",
				"slot_00000001.label.tmp",
				"slot_00000001.label",
				"slot_00000001.json",
			]
		)
	)


func test_a18_a_deleted_slot_does_not_come_back() -> void:
	var slots: RefCounted = _slots()
	if slots == null:
		return
	var path: String = Slots.write_slot(_dir, "slot_00000001.json", "gone")
	SaveFixtures.write_bytes(path + ".tmp", SaveFixtures.read_bytes(path))
	slots.call("delete", "slot_00000001.json")
	assert_array(Slots.list(slots)).is_empty()
	assert_array(Slots.list(Slots.slots(_dir))).is_empty()


func _assert_failed_delete_keeps_the_slot(refused_suffix: String) -> void:
	var slots: RefCounted = _slots(_remove)
	if slots == null:
		return
	var path: String = Slots.write_slot(_dir, "slot_00000001.json", "keep me")
	SaveFixtures.write_text(path + ".tmp", "leftover")
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	_refused_suffix = refused_suffix
	assert_bool(Slots.succeeded(slots.call("delete", "slot_00000001.json"))).is_false()
	assert_array(Slots.file_names(slots)).is_equal(["slot_00000001.json"])
	assert_bool(SaveFixtures.read_bytes(path) == bytes).is_true()
	assert_int(slots.call("kind_of", "slot_00000001.json")).is_equal(SaveResult.Kind.OK)


func test_a18_a_tmp_that_cannot_be_removed_stops_the_delete_and_the_slot_stays() -> void:
	_assert_failed_delete_keeps_the_slot(".json.tmp")
	assert_array(_removed).not_contains(["slot_00000001.json"])


func test_a18_a_json_that_cannot_be_removed_leaves_the_slot_loadable() -> void:
	_assert_failed_delete_keeps_the_slot(".json")


# --- #215: the autosave among the slots -------------------------------------------------------


## SaveSlots on the folder; null while the autosave part of it is missing.
func _autosave_slots(remover: Callable = Callable()) -> RefCounted:
	var result: RefCounted = _slots(remover)
	if result == null:
		return null
	for method: String in ["fingerprint", "write_link", "read_link"]:
		var there: bool = result.has_method(method)
		assert_bool(there).override_failure_message("SaveSlots.%s() is missing" % method).is_true()
		if not there:
			return null
	return result


func _constant(constant_name: String) -> Variant:
	var script: GDScript = load(Slots.SLOTS_SCRIPT) as GDScript
	return script.get_script_constant_map().get(constant_name)


## An autosave with its link to a slot "one.json".
func _write_autosave_and_link() -> void:
	Slots.write_slot(_dir, "one.json", "one", Slots.OLDER)
	Slots.write_slot(_dir, "autosave.json", "auto", Slots.NEWER)


func test_b03_the_two_file_names_are_fixed() -> void:
	assert_that(_constant("AUTOSAVE_FILE")).is_equal("autosave.json")
	assert_that(_constant("LINK_FILE")).is_equal("autosave.link")


func test_b03_the_autosave_is_listed_like_a_slot_and_marked() -> void:
	var slots: RefCounted = _autosave_slots()
	if slots == null:
		return
	_write_autosave_and_link()
	slots.call("write_link", "one.json")
	assert_array(Slots.file_names(slots)).is_equal(["autosave.json", "one.json"])
	var auto: Object = Slots.info_of(slots, "autosave.json")
	assert_bool(auto.get("is_autosave")).is_true()
	assert_str(auto.get("aquarium_name")).is_equal("auto")
	assert_bool(Slots.info_of(slots, "one.json").get("is_autosave")).is_false()


func test_b03_delete_removes_the_tmp_then_the_link_then_the_autosave() -> void:
	var slots: RefCounted = _autosave_slots(_remove)
	if slots == null:
		return
	_write_autosave_and_link()
	slots.call("write_link", "one.json")
	SaveFixtures.write_text(_path("autosave.json.tmp"), "leftover")
	assert_bool(Slots.succeeded(slots.call("delete", "autosave.json"))).is_true()
	assert_array(SaveFixtures.listing(_dir)).is_equal(["one.json"])
	assert_int(_removed.find("autosave.json")).is_equal(_removed.size() - 1)
	assert_int(_removed.find("autosave.link")).is_equal(_removed.size() - 2)
	assert_array(_removed).contains(["autosave.json.tmp"])


func test_b03_deleting_a_manual_slot_keeps_the_autosave_and_its_link() -> void:
	var slots: RefCounted = _autosave_slots()
	if slots == null:
		return
	_write_autosave_and_link()
	slots.call("write_link", "one.json")
	slots.call("delete", "one.json")
	assert_array(SaveFixtures.listing(_dir)).is_equal(["autosave.json", "autosave.link"])


func test_b04_the_link_is_read_back_and_counts_only_for_that_autosave() -> void:
	var slots: RefCounted = _autosave_slots()
	if slots == null:
		return
	_write_autosave_and_link()
	assert_str(slots.call("read_link")).is_equal("")
	assert_int(slots.call("write_link", "one.json")).is_equal(OK)
	assert_str(slots.call("read_link")).is_equal("one.json")
	assert_str(_slots().call("read_link")).is_equal("one.json")
	Slots.write_slot(_dir, "autosave.json", "another autosave", Slots.STAMP)
	assert_str(slots.call("read_link")).is_equal("")


func test_b04_a_link_that_is_no_plain_save_file_name_is_no_link() -> void:
	var slots: RefCounted = _autosave_slots()
	if slots == null:
		return
	_write_autosave_and_link()
	var hash_text: String = FileAccess.get_sha256(_path("autosave.json"))
	for bad: String in ["", "../one.json", "sub/one.json", "one.txt", "C:\\one.json"]:
		var config: ConfigFile = ConfigFile.new()
		config.set_value("autosave", "slot", bad)
		config.set_value("autosave", "sha256", hash_text)
		config.save(_path("autosave.link"))
		assert_str(slots.call("read_link")).override_failure_message(bad).is_equal("")


func test_b16_the_fingerprint_is_the_hash_of_the_files_bytes() -> void:
	var slots: RefCounted = _autosave_slots()
	if slots == null:
		return
	_write_autosave_and_link()
	assert_str(slots.call("fingerprint", "one.json")).is_equal(
		FileAccess.get_sha256(_path("one.json"))
	)
	assert_str(slots.call("fingerprint", "none.json")).is_equal("")


func test_m1_unreadable_is_something_at_the_path_that_cannot_be_read() -> void:
	var slots: RefCounted = _autosave_slots()
	if slots == null:
		return
	var there: bool = slots.has_method("is_unreadable")
	assert_bool(there).override_failure_message("SaveSlots.is_unreadable() is missing").is_true()
	if not there:
		return
	assert_bool(slots.call("is_unreadable", "autosave.json")).is_false()
	_write_autosave_and_link()
	assert_bool(slots.call("is_unreadable", "autosave.json")).is_false()
	DirAccess.remove_absolute(_path("autosave.json"))
	DirAccess.make_dir_absolute(_path("autosave.json"))
	assert_bool(slots.call("is_unreadable", "autosave.json")).is_true()
	Slots.write_damaged(_dir, "damaged.json")
	Slots.write_newer(_dir, "newer.json")
	assert_bool(slots.call("is_unreadable", "damaged.json")).is_false()
	assert_bool(slots.call("is_unreadable", "newer.json")).is_false()
