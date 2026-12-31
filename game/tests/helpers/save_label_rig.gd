extends RefCounted
## The save labels of #242 for tests. SaveLabels, rename_slot() and SaveSlotInfo.label are reached
## by name, so that a missing one fails the test that needs it and not the whole run.
##
## Contract (section 3 of the technical plan and ADR 0018 rules 13 to 16): the label of
## `<name>.json` is in `<name>.label`, SaveJson text {"label": ..} with the optional second key
## "only_for" (SHA-256 of the save file).

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const NO_FILE := "<no file>"
const NO_PROPERTY := "<SaveSlotInfo has no label>"


static func _fail(message: String) -> void:
	GdUnitTestSuite.assert_bool(false).override_failure_message(message).is_true()


static func label_file(slot_file: String) -> String:
	return slot_file.trim_suffix(".json") + ".label"


static func text_of(label: String, only_for: String = "") -> String:
	var content: Dictionary = {"label": label}
	if not only_for.is_empty():
		content["only_for"] = only_for
	return SaveJson.stringify(content) + "\n"


## A label file made by hand.
static func write(folder: String, slot_file: String, label: String, only_for: String = "") -> void:
	SaveFixtures.write_text(folder.path_join(label_file(slot_file)), text_of(label, only_for))


## The "label" of the label file of the slot; NO_FILE without one.
static func stored(folder: String, slot_file: String) -> String:
	var path: String = folder.path_join(label_file(slot_file))
	if not FileAccess.file_exists(path):
		return NO_FILE
	return str(SaveFixtures.read_json(path).get("label", "<no label key>"))


static func is_bound(folder: String, slot_file: String) -> bool:
	return SaveFixtures.read_json(folder.path_join(label_file(slot_file))).has("only_for")


static func label_of(info: Object) -> String:
	if info == null:
		return "<not listed>"
	var value: Variant = info.get("label")
	return NO_PROPERTY if value == null else str(value)


## False (with a failed assert) while the session has no labels.
static func supported(rig: Rig) -> bool:
	if rig.session.has_method("rename_slot"):
		return true
	_fail("AquariumSession.rename_slot() is missing")
	return false


static func save_new(rig: Rig, label: String) -> SaveResult:
	return rig.session.call("save_new", label)


static func rename_slot(rig: Rig, slot_file: String, label: String) -> SaveResult:
	return rig.session.call("rename_slot", slot_file, label)


## The label the session lists for the slot.
static func listed(rig: Rig, slot_file: String) -> String:
	for info: SaveSlotInfo in rig.session.call("list_slots"):
		if info.file_name == slot_file:
			return label_of(info)
	return "<not listed>"


## The SaveLabels of the slots; null (with a failed assert) while missing.
static func labels(save_slots: RefCounted) -> RefCounted:
	if save_slots == null or not save_slots.has_method("get_labels"):
		_fail("SaveSlots.get_labels() is missing")
		return null
	return save_slots.call("get_labels")
