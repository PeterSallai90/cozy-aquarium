extends RefCounted
## Builds the #214 save-slot classes and slot files for tests. The classes are loaded by path, so
## a missing script fails the test that needs it and not the whole run.
##
## Contract (file and method names from the technical plan; the signatures the plan leaves open are
## fixed here and in one place):
## - SaveSlots.new(folder: String, store: SaveStore, remover: Callable = Callable(),
##   uids: UidGenerator = null). `remover` is func(path: String) -> Error and removes one file;
##   `uids` is the random source of new slot names.
## - SaveSlots: list() -> Array of SaveSlotInfo, new_file_name() -> String (file name only),
##   path_of(file_name) -> String, kind_of(file_name) -> SaveResult.Kind, delete(file_name).
## - SaveSlotInfo: file_name, aquarium_name, modified ("" when unknown), kind.
## - AquariumSession.new(model, history, slots: SaveSlots, store: SaveStore): save(), save_copy(),
##   load_slot(file_name) (all three -> SaveResult), delete_slot(file_name), is_unsaved(),
##   get_own_slot() ("" without one), question_for_load(file_name) -> AquariumSession.Question
##   with the values NONE and LOAD: LOAD for any slot, the own one included, while unsaved.
##   The menu picks the body of the question by get_own_slot() (empty: save.load.body_no_slot).
##   #223 adds its leave question as a further value; no test here fixes the number of values.
## - delete() and delete_slot() may return a bool, an Error or a SaveResult.

const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const SLOTS_SCRIPT := "res://systems/saves/save_slots.gd"
const INFO_SCRIPT := "res://systems/saves/save_slot_info.gd"
const SESSION_SCRIPT := "res://systems/saves/aquarium_session.gd"

const STAMP := "2026-11-01T12:00:00Z"
const OLDER := "2026-10-01T09:00:00Z"
const NEWER := "2026-12-01T18:45:00Z"
const SAND: StringName = &"sand_fine"


static func store(stamp: String = STAMP) -> SaveStore:
	var clock: Callable = func() -> String: return stamp
	return SaveStore.new(clock, null, SubstrateCatalog.load_dir())


## A SaveSlots on the folder; null while the script is missing.
static func slots(
	folder: String,
	save_store: SaveStore = null,
	remover: Callable = Callable(),
	uids: UidGenerator = null
) -> RefCounted:
	if not ResourceLoader.exists(SLOTS_SCRIPT):
		return null
	var script: GDScript = load(SLOTS_SCRIPT) as GDScript
	var used: SaveStore = save_store if save_store != null else store()
	return script.new(folder, used, remover, uids)


## An aquarium that loads without any fallback warning: the default tank and substrate.
static func model(aquarium_name: String = "") -> AquariumModel:
	var result: AquariumModel = AquariumModel.new(OLDER)
	SubstrateSetup.apply_default(result, SubstrateCatalog.load_dir())
	result.apply_set_name(aquarium_name)
	return result


## Writes a good slot file and returns its path.
static func write_slot(
	folder: String, file_name: String, aquarium_name: String, modified: String = STAMP
) -> String:
	var path: String = folder.path_join(file_name)
	var result: SaveResult = store(modified).save(model(aquarium_name), path)
	assert(result.is_ok(), "the test could not write %s" % path)
	return path


static func write_newer(folder: String, file_name: String) -> String:
	var path: String = folder.path_join(file_name)
	SaveFixtures.write_text(path, '{"format_version": 99, "name": "From the future"}\n')
	return path


static func write_damaged(folder: String, file_name: String) -> String:
	var path: String = folder.path_join(file_name)
	SaveFixtures.write_text(path, '{"format_version": 1, "name": "cut off')
	return path


## A good version 1 file without any key but the version, so without a date.
static func write_undated(folder: String, file_name: String) -> String:
	var path: String = folder.path_join(file_name)
	SaveFixtures.write_text(path, '{"format_version": 1}\n')
	return path


## File name to bytes of every file directly in the folder.
static func snapshot(folder: String) -> Dictionary:
	var result: Dictionary = {}
	for entry: String in SaveFixtures.listing(folder):
		if not entry.ends_with("/"):
			result[entry] = SaveFixtures.read_bytes(folder.path_join(entry))
	return result


static func list(save_slots: RefCounted) -> Array:
	return save_slots.call("list")


static func file_names(save_slots: RefCounted) -> Array[String]:
	var result: Array[String] = []
	for info: Object in list(save_slots):
		result.append(str(info.get("file_name")))
	return result


## The SaveSlotInfo of the file; null when it is not listed.
static func info_of(save_slots: RefCounted, file_name: String) -> Object:
	for info: Object in list(save_slots):
		if str(info.get("file_name")) == file_name:
			return info
	return null


static func succeeded(result: Variant) -> bool:
	if result is SaveResult:
		return (result as SaveResult).is_ok()
	if typeof(result) == TYPE_BOOL:
		return result
	return typeof(result) == TYPE_INT and result == OK
