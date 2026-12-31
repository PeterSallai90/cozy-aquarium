# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #227, manual saves through AquariumSession (criteria D1, D2, D4, D5 and the interplay with
## labels). Owner of the file group: developer. Contract: tests/helpers/save_picture_rig.gd.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Pictures := preload("res://tests/helpers/save_picture_rig.gd")
const Labels := preload("res://tests/helpers/save_label_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const EngineOutput := preload("res://tests/helpers/engine_output.gd")

const OTHER := "other.json"

var _dir: String = ""
var _saves: String = ""
var _source: Pictures.Source = null
var _rig: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_pictures")
	_saves = _dir.path_join("saves")
	_source = Pictures.Source.new()
	_rig = Rig.new()
	_rig.picture_source = _source.take


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## The first save of a new aquarium; its file name, or "" when the run cannot start.
func _saved(aquarium_name: String = "Tank") -> String:
	if not _rig.start(_saves):
		return ""
	_rig.rename(aquarium_name)
	assert_bool(_rig.save_new().is_ok()).is_true()
	return _rig.own()


# --- D1: every save gets a picture ----------------------------------------------------------


func test_d1_a_save_writes_a_320x180_picture_next_to_the_save() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_file(_saves, slot, _source.colour)


func test_d1_the_list_gives_the_picture_of_the_save() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_listed(_rig, slot, _source.colour)


func test_d1_saving_again_to_the_own_slot_replaces_the_picture() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_listed(_rig, slot, _source.colour)
	_rig.rename("Changed")
	assert_bool(_rig.save().is_ok()).is_true()
	assert_int(_source.calls).is_equal(2)
	Pictures.expect_file(_saves, slot, _source.colour)
	Pictures.expect_listed(_rig, slot, _source.colour)


func test_d1_a_save_of_the_same_content_takes_the_picture_of_the_new_view() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_listed(_rig, slot, _source.colour)
	assert_bool(_rig.save().is_ok()).is_true()
	Pictures.expect_listed(_rig, slot, _source.colour)


func test_d1_each_save_keeps_its_own_picture() -> void:
	var first: String = _saved()
	if first.is_empty():
		return
	var first_colour: Color = _source.colour
	assert_bool(_rig.save_new().is_ok()).is_true()
	var second: String = _rig.own()
	Pictures.expect_listed(_rig, second, _source.colour)
	Pictures.expect_listed(_rig, first, first_colour)


func test_d1_replacing_another_save_gives_it_the_picture_of_the_open_aquarium() -> void:
	Slots.write_slot(_saves, OTHER, "Other")
	Pictures.write_picture(_saves, OTHER, Color.WHITE)
	Labels.write(_saves, OTHER, "Old label")
	if _saved().is_empty():
		return
	assert_bool(_rig.save_to(OTHER).is_ok()).is_true()
	Pictures.expect_file(_saves, OTHER, _source.colour)
	Pictures.expect_listed(_rig, OTHER, _source.colour)


func test_d1_the_source_is_asked_once_for_each_written_save_on_the_main_thread() -> void:
	if _saved().is_empty():
		return
	assert_int(_source.calls).is_equal(1)
	assert_array(_source.threads).is_equal([OS.get_main_thread_id()])


# --- D2: a file of its own, below the save folder -------------------------------------------


func test_d2_the_picture_is_a_file_of_its_own_and_the_save_has_no_new_key() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	assert_array(_rig.files()).is_equal([slot, Pictures.png_name(slot)].duplicate())
	var keys: Array = SaveFixtures.read_json(_rig.path(slot)).keys()
	(
		assert_array(keys)
		. contains_exactly(
			[
				"format_version",
				"name",
				"tank_id",
				"substrate",
				"items",
				"fish",
				"created",
				"modified",
			]
		)
	)


func test_d2_nothing_is_written_outside_the_save_folder() -> void:
	var entries: PackedStringArray = _user_entries()
	var slot: String = _saved()
	if slot.is_empty():
		return
	_rig.rename("Changed")
	assert_bool(_rig.save().is_ok()).is_true()
	Pictures.expect_file(_saves, slot, _source.colour)
	assert_array(Array(SaveFixtures.listing(_dir))).is_equal(["saves/"])
	assert_array(Array(_user_entries())).is_equal(Array(entries))


## The entries of user:// without the engine's own logs.
func _user_entries() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for entry: String in SaveFixtures.listing("user://"):
		if entry != "logs/":
			result.append(entry)
	return result


func test_d2_no_picture_is_taken_when_the_save_file_cannot_be_written() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	var old_colour: Color = _source.colour
	_rig.rename("Changed")
	_rig.block_write(slot)
	assert_int(_rig.save().kind).is_equal(SaveResult.Kind.WRITE_FAILED)
	assert_int(_source.calls).is_equal(1)
	Pictures.expect_listed(_rig, slot, old_colour)


func test_d2_no_picture_is_taken_when_a_replace_is_refused() -> void:
	Slots.write_newer(_saves, OTHER)
	if _saved().is_empty():
		return
	assert_bool(_rig.save_to(OTHER).is_ok()).is_false()
	assert_int(_source.calls).is_equal(1)
	assert_bool(_rig.exists(Pictures.png_name(OTHER))).is_false()


func test_d2_loading_listing_renaming_and_deleting_take_no_picture() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	assert_bool(_rig.load_slot(slot).is_ok()).is_true()
	Pictures.expect_listed(_rig, slot, _source.colour)
	assert_bool(Labels.rename_slot(_rig, slot, "Name").is_ok()).is_true()
	assert_int(_rig.delete_slot(slot)).is_equal(OK)
	assert_int(_source.calls).is_equal(1)


# --- D4: the picture fails, the save succeeds -----------------------------------------------


func test_d4_a_picture_that_cannot_be_written_leaves_the_save_ok_and_no_old_picture() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_listed(_rig, slot, _source.colour)
	_rig.rename("Changed")
	_rig.block_write(Pictures.png_name(slot))
	assert_bool(_rig.save().is_ok()).is_true()
	assert_str(_rig.stored_name(slot)).is_equal("Changed")
	assert_bool(_rig.unsaved()).is_false()
	assert_bool(_rig.exists(Pictures.png_name(slot))).is_false()
	Pictures.expect_placeholder(_saves, slot)


func test_d4_an_old_picture_that_cannot_be_removed_is_not_shown() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_listed(_rig, slot, _source.colour)
	_rig.rename("Changed")
	_rig.block_write(Pictures.png_name(slot))
	_rig.refuse_remove = true
	assert_bool(_rig.save().is_ok()).is_true()
	assert_bool(_rig.exists(Pictures.png_name(slot))).is_true()
	Pictures.expect_placeholder(_saves, slot)
	assert_object(Pictures.listed(_rig, slot)).is_null()
	assert_bool(_rig.load_slot(slot).is_ok()).is_true()


func test_d4_without_a_picture_source_the_save_is_ok_and_shows_the_placeholder() -> void:
	_rig.picture_source = Callable()
	var slot: String = _saved()
	if slot.is_empty():
		return
	assert_array(_rig.files()).is_equal([slot])
	Pictures.expect_placeholder(_saves, slot)


func test_d4_no_picture_from_the_source_removes_the_old_one() -> void:
	await _expect_old_picture_removed(Pictures.Source.Gives.NOTHING)


func test_d4_an_empty_picture_from_the_source_removes_the_old_one() -> void:
	await _expect_old_picture_removed(Pictures.Source.Gives.EMPTY)


func _expect_old_picture_removed(gives: Pictures.Source.Gives) -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	Pictures.expect_file(_saves, slot, _source.colour)
	_source.gives = gives
	_rig.rename("Changed")
	var seen: Dictionary = await EngineOutput.capture_all(
		func() -> void: assert_bool(_rig.save().is_ok()).is_true()
	)
	assert_dict(seen).is_equal(Pictures.NO_ENGINE_OUTPUT)
	assert_int(_source.calls).is_equal(2)
	assert_array(_rig.files()).is_equal([slot])
	Pictures.expect_placeholder(_saves, slot)


func test_d4_a_replace_that_fails_keeps_the_picture_of_the_target() -> void:
	Slots.write_slot(_saves, OTHER, "Other")
	Pictures.write_picture(_saves, OTHER, Color.WHITE)
	if _saved().is_empty():
		return
	_rig.block_write(OTHER)
	assert_bool(_rig.save_to(OTHER).is_ok()).is_false()
	Pictures.expect_listed(_rig, OTHER, Color.WHITE)


# --- D5: overwrite and delete ---------------------------------------------------------------


func test_d5_overwriting_leaves_one_picture_and_no_orphan_file() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	_rig.rename("Changed")
	assert_bool(_rig.save().is_ok()).is_true()
	assert_bool(_rig.save_to(slot).is_ok()).is_true()
	assert_array(_rig.files()).is_equal([slot, Pictures.png_name(slot)].duplicate())
	Pictures.expect_file(_saves, slot, _source.colour)


func test_d5_deleting_a_save_removes_its_picture_and_the_pictures_tmp() -> void:
	var first: String = _saved()
	if first.is_empty():
		return
	var first_colour: Color = _source.colour
	assert_bool(_rig.save_new().is_ok()).is_true()
	var second: String = _rig.own()
	Pictures.expect_file(_saves, second, _source.colour)
	SaveFixtures.write_text(_rig.path(Pictures.png_name(second) + ".tmp"), "half")
	assert_int(_rig.delete_slot(second)).is_equal(OK)
	assert_array(_rig.files()).is_equal([first, Pictures.png_name(first)].duplicate())
	Pictures.expect_listed(_rig, first, first_colour)


func test_d5_delete_removes_the_pictures_before_the_label_and_the_save_last() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	var png: String = Pictures.png_name(slot)
	var label: String = Labels.label_file(slot)
	Labels.write(_saves, slot, "Name")
	for extra: String in [slot + ".tmp", png + ".tmp", label + ".tmp"]:
		SaveFixtures.write_text(_rig.path(extra), "half")
	_rig.removed.clear()
	assert_int(_rig.delete_slot(slot)).is_equal(OK)
	var order: Array[String] = _rig.removed
	assert_array(order).contains_exactly_in_any_order(
		[slot + ".tmp", png + ".tmp", png, label + ".tmp", label, slot]
	)
	if order.size() != 6:
		return
	assert_str(order.front()).is_equal(slot + ".tmp")
	assert_str(order.back()).is_equal(slot)
	for picture: String in [png, png + ".tmp"]:
		assert_int(order.find(picture)).is_less(order.find(label))
		assert_int(order.find(picture)).is_less(order.find(label + ".tmp"))


func test_d5_a_picture_that_cannot_be_removed_stops_the_delete_and_the_save_stays() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	_rig.refuse_remove = true
	assert_int(_rig.delete_slot(slot)).is_not_equal(OK)
	assert_array(_rig.files()).is_equal([slot, Pictures.png_name(slot)].duplicate())
	Pictures.expect_listed(_rig, slot, _source.colour)


# --- interplay with the label (#242) --------------------------------------------------------


func test_d1_renaming_a_save_keeps_its_picture() -> void:
	var slot: String = _saved()
	if slot.is_empty():
		return
	var bytes: PackedByteArray = _rig.bytes(Pictures.png_name(slot))
	assert_bool(Labels.rename_slot(_rig, slot, "New name").is_ok()).is_true()
	assert_bool(_rig.bytes(Pictures.png_name(slot)) == bytes).is_true()
	Pictures.expect_listed(_rig, slot, _source.colour)
	assert_bool(Labels.rename_slot(_rig, slot, "").is_ok()).is_true()
	Pictures.expect_listed(_rig, slot, _source.colour)
