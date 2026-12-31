# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #227, the picture file itself (ADR 0018 rules 17 and 18): SavePictures, damaged pictures (D3),
## and a picture that does not belong to the save after a crash (D4). Owner of the file group:
## developer.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Pictures := preload("res://tests/helpers/save_picture_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const EngineOutput := preload("res://tests/helpers/engine_output.gd")

const SLOT := "one.json"
const PNG := "one.png"
const COLOUR := Color(0.2, 0.6, 0.2)

var _dir: String = ""


func before_test() -> void:
	_dir = SaveFixtures.make_dir("save_picture_files")


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func _path(file_name: String) -> String:
	return _dir.path_join(file_name)


## A good slot and the SavePictures; null while the feature is missing.
func _start() -> RefCounted:
	Slots.write_slot(_dir, SLOT, "Tank")
	return Pictures.pictures(Slots.slots(_dir))


## A slot with a picture the list shows; false while the feature is missing.
func _with_picture() -> bool:
	var pictures: RefCounted = _start()
	if pictures == null:
		return false
	assert_int(pictures.call("write", SLOT, Pictures.colour_image(COLOUR))).is_equal(OK)
	var image: Image = Pictures.picture_of(Slots.info_of(Slots.slots(_dir), SLOT))
	return Pictures.expect_image(image, COLOUR, "before the damage")


## The slot shows the placeholder and still loads, and neither step prints anything.
func _assert_placeholder_and_loads() -> void:
	var rig: Rig = Rig.new()
	if not rig.start(_dir):
		return
	var seen: Dictionary = await EngineOutput.capture_all(
		func() -> void:
			Pictures.expect_placeholder(_dir, SLOT)
			assert_object(Pictures.listed(rig, SLOT)).is_null()
			assert_bool(rig.load_slot(SLOT).is_ok()).is_true()
	)
	assert_dict(seen).is_equal(Pictures.NO_ENGINE_OUTPUT)


func _png_bytes() -> PackedByteArray:
	return SaveFixtures.read_bytes(_path(PNG))


# --- the file -------------------------------------------------------------------------------


func test_d2_the_picture_of_a_slot_is_the_png_beside_it() -> void:
	var pictures: RefCounted = _start()
	if pictures == null:
		return
	var script: GDScript = pictures.get_script()
	assert_str(script.call("file_of", "slot_0badf00d.json")).is_equal("slot_0badf00d.png")
	assert_str(script.call("file_of", "autosave.json")).is_equal("autosave.png")
	var constants: Dictionary = script.get_script_constant_map()
	assert_str(str(constants.get("SUFFIX"))).is_equal(".png")
	assert_bool(constants.get("SIZE") == Pictures.SIZE).is_true()
	assert_int(constants.get("MAX_FILE_BYTES", 0)).is_equal(Pictures.MAX_FILE_BYTES)


func test_d1_a_written_picture_is_scaled_to_320x180_and_the_given_image_is_not_changed() -> void:
	var pictures: RefCounted = _start()
	if pictures == null:
		return
	var given: Image = Pictures.colour_image(COLOUR)
	assert_int(pictures.call("write", SLOT, given)).is_equal(OK)
	assert_vector(given.get_size()).is_equal(Pictures.SOURCE_SIZE)
	Pictures.expect_file(_dir, SLOT, COLOUR)
	Pictures.expect_image(pictures.call("read", SLOT), COLOUR, "read")
	assert_array(Array(SaveFixtures.listing(_dir))).is_equal([SLOT, PNG].duplicate())


func test_d4_the_file_ends_with_the_hash_of_the_picture_and_the_save() -> void:
	var pictures: RefCounted = _start()
	if pictures == null:
		return
	assert_int(pictures.call("write", SLOT, Pictures.colour_image(COLOUR))).is_equal(OK)
	var bytes: PackedByteArray = _png_bytes()
	var png: PackedByteArray = bytes.slice(0, bytes.size() - Pictures.SEAL_BYTES)
	var found: String = bytes.slice(png.size()).get_string_from_ascii()
	assert_str(found).is_equal(Pictures.seal(png, _path(SLOT)).get_string_from_ascii())


func test_d4_writing_no_picture_removes_the_old_one() -> void:
	if not _with_picture():
		return
	var pictures: RefCounted = Pictures.pictures(Slots.slots(_dir))
	pictures.call("write", SLOT, null)
	assert_array(Array(SaveFixtures.listing(_dir))).is_equal([SLOT])


func test_d2_a_folder_that_is_no_save_path_gets_no_picture() -> void:
	var outside: String = _dir.path_join("saves") + "/../outside"
	Slots.write_slot(_dir.path_join("outside"), SLOT, "Tank")
	var pictures: RefCounted = Pictures.pictures(Slots.slots(outside))
	if pictures == null:
		return
	assert_int(pictures.call("write", SLOT, Pictures.colour_image(COLOUR))).is_not_equal(OK)
	assert_array(Array(SaveFixtures.listing(_dir.path_join("outside")))).is_equal([SLOT])


# --- D3: missing or damaged pictures --------------------------------------------------------


func test_d3_a_save_from_before_the_pictures_shows_the_placeholder_and_loads() -> void:
	Slots.write_slot(_dir, SLOT, "Tank")
	await _assert_placeholder_and_loads()


func test_d3_a_removed_picture_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	DirAccess.remove_absolute(_path(PNG))
	await _assert_placeholder_and_loads()


func test_d3_an_empty_picture_file_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	SaveFixtures.write_bytes(_path(PNG), PackedByteArray())
	await _assert_placeholder_and_loads()


func test_d3_a_picture_shorter_than_a_seal_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	SaveFixtures.write_bytes(_path(PNG), _png_bytes().slice(0, 20))
	await _assert_placeholder_and_loads()


func test_d3_a_cut_off_picture_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	var bytes: PackedByteArray = _png_bytes()
	@warning_ignore("integer_division")
	SaveFixtures.write_bytes(_path(PNG), bytes.slice(0, bytes.size() / 2))
	await _assert_placeholder_and_loads()


func test_d3_one_changed_byte_in_the_picture_data_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	var bytes: PackedByteArray = _png_bytes()
	bytes[40] = bytes[40] ^ 0x01
	SaveFixtures.write_bytes(_path(PNG), bytes)
	await _assert_placeholder_and_loads()


func test_d3_one_changed_byte_in_the_seal_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	var bytes: PackedByteArray = _png_bytes()
	bytes[bytes.size() - 1] = bytes[bytes.size() - 1] ^ 0x01
	SaveFixtures.write_bytes(_path(PNG), bytes)
	await _assert_placeholder_and_loads()


func test_d3_a_foreign_png_without_a_seal_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	var foreign: PackedByteArray = Pictures.colour_image(COLOUR, Pictures.SIZE).save_png_to_buffer()
	SaveFixtures.write_bytes(_path(PNG), foreign)
	await _assert_placeholder_and_loads()


## The seal fits, so only the size limit refuses it.
func test_d3_a_picture_larger_than_the_limit_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	var png: PackedByteArray = Pictures.colour_image(COLOUR, Pictures.SIZE).save_png_to_buffer()
	png.resize(Pictures.MAX_FILE_BYTES)
	png.append_array(Pictures.seal(png, _path(SLOT)))
	SaveFixtures.write_bytes(_path(PNG), png)
	await _assert_placeholder_and_loads()


func test_d3_a_folder_in_the_place_of_the_picture_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	DirAccess.remove_absolute(_path(PNG))
	SaveFixtures.write_text(_path(PNG).path_join("keep.txt"), "x")
	await _assert_placeholder_and_loads()


func test_d3_a_damaged_and_a_newer_save_show_the_placeholder_despite_a_fitting_picture() -> void:
	Slots.write_damaged(_dir, "damaged.json")
	Slots.write_newer(_dir, "newer.json")
	Pictures.write_picture(_dir, "damaged.json", COLOUR)
	Pictures.write_picture(_dir, "newer.json", COLOUR)
	Pictures.expect_placeholder(_dir, "damaged.json")
	Pictures.expect_placeholder(_dir, "newer.json")


## Control for the checks above: a broken PNG that reaches the decoder is seen as engine output.
func test_d3_control_a_broken_png_in_the_decoder_prints_engine_errors() -> void:
	var broken: PackedByteArray = Pictures.colour_image(COLOUR).save_png_to_buffer().slice(0, 40)
	var seen: Dictionary = await EngineOutput.capture_all(
		func() -> void: assert_int(Image.new().load_png_from_buffer(broken)).is_not_equal(OK)
	)
	assert_dict(seen["errors"]).is_not_empty()


# --- D4: a crash between the two writes -----------------------------------------------------


func test_d4_a_save_replaced_without_its_picture_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	var old: PackedByteArray = _png_bytes()
	Slots.write_slot(_dir, SLOT, "Newer work")
	assert_bool(_png_bytes() == old).is_true()
	await _assert_placeholder_and_loads()


func test_d4_a_save_recovered_from_tmp_beside_an_old_picture_shows_the_placeholder() -> void:
	if not _with_picture():
		return
	Slots.write_slot(_dir, "newer.json", "Newer work")
	DirAccess.remove_absolute(_path(SLOT))
	DirAccess.rename_absolute(_path("newer.json"), _path(SLOT + ".tmp"))
	var info: Object = Slots.info_of(Slots.slots(_dir), SLOT)
	assert_object(info).is_not_null()
	assert_str(str(info.get("aquarium_name"))).is_equal("Newer work")
	await _assert_placeholder_and_loads()


func test_d4_the_same_save_recovered_from_tmp_keeps_its_picture() -> void:
	if not _with_picture():
		return
	DirAccess.rename_absolute(_path(SLOT), _path(SLOT + ".tmp"))
	var image: Image = Pictures.picture_of(Slots.info_of(Slots.slots(_dir), SLOT))
	Pictures.expect_image(image, COLOUR, "recovered")
