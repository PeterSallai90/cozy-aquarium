# gdlint: disable=max-public-methods
extends RefCounted
## One run of the game without a scene (#215): a fresh aquarium, its history, the slots and the
## AquariumSession on a test folder. The new classes are loaded by path and their members reached
## by name, so a missing one fails the test that needs it and not the whole run.
##
## Contract: the public names of section 3 of the technical plan. Fixed here on top of it:
## - finish_autosave() applies the outcome and sends autosave_finished before it returns.
## - discard_leftover() deletes the files at once.
## - SaveSlots.fingerprint() of a missing file is "".
## - The link file is the ConfigFile of ADR 0019: section [autosave], keys slot and sha256.
## Every connection of this rig is a method, never a lambda: a lambda that captures the rig would
## keep the rig and the session alive for ever.

const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const RenameCommand := preload("res://tests/helpers/commands/rename_command.gd")

const AUTOSAVER_SCRIPT := "res://systems/saves/autosaver.gd"
const JOB_SCRIPT := "res://systems/saves/autosave_job.gd"
const AUTOSAVE := "autosave.json"
const LINK := "autosave.link"
const SESSION_METHODS: Array[String] = [
	"start_autosave",
	"poll_autosave",
	"finish_autosave",
	"is_autosaving",
	"list_slots",
	"has_leftover",
	"discard_leftover",
	"loses_aquarium",
	"leave",
]

var folder: String = ""
## #227: the func() -> Image handed to the session; without one the rig builds it as before.
var picture_source: Callable = Callable()
## #227: the func(done: Callable) -> bool of the autosave picture; handed over only when set.
var picture_request: Callable = Callable()
var stamp: String = Slots.STAMP
## While true every removal of a file fails.
var refuse_remove: bool = false
## The file names of every removal, in order.
var removed: Array[String] = []
## The autosave's aquarium name at each removal of the link file.
var held_at_link_removal: Array[String] = []
## The names of the outcomes the session has reported.
var outcomes: Array[String] = []
## What probe() saw, one entry per call: [start_autosave() accepted, the autosave file exists].
var probed: Array = []

var model: AquariumModel = null
var history: CommandHistory = null
var slots: RefCounted = null
var session: RefCounted = null
var autosaver: Node = null
## How often the Autosaver sent failed and blocked.
var failed_count: int = 0
var blocked_count: int = 0


static func _fail(message: String) -> void:
	GdUnitTestSuite.assert_bool(false).override_failure_message(message).is_true()


## Starts the game on the folder; false (with a failed assert) while the feature is missing.
func start(save_folder: String) -> bool:
	folder = save_folder
	model = AquariumModel.new()
	SubstrateSetup.apply_default(model, SubstrateCatalog.load_dir())
	history = CommandHistory.new()
	var store: SaveStore = SaveStore.new(_now, null, SubstrateCatalog.load_dir())
	slots = Slots.slots(folder, store, _remove)
	if slots == null or not ResourceLoader.exists(Slots.SESSION_SCRIPT):
		_fail("SaveSlots or AquariumSession is missing")
		return false
	var script: GDScript = load(Slots.SESSION_SCRIPT) as GDScript
	if picture_request.is_valid():
		if _init_arguments(script) < 6:
			_fail("AquariumSession.new() takes no picture request")
			return false
		session = script.new(model, history, slots, store, picture_source, picture_request)
	elif not picture_source.is_valid():
		session = script.new(model, history, slots, store)
	elif _init_arguments(script) >= 5:
		session = script.new(model, history, slots, store, picture_source)
	else:
		_fail("AquariumSession.new() takes no picture source")
		return false
	for method: String in SESSION_METHODS:
		if not session.has_method(method):
			_fail("AquariumSession.%s() is missing" % method)
			return false
	if not session.has_signal("autosave_finished"):
		_fail("AquariumSession.autosave_finished is missing")
		return false
	session.connect("autosave_finished", _on_finished)
	return true


static func _init_arguments(script: GDScript) -> int:
	for method: Dictionary in script.get_script_method_list():
		if method["name"] == "_init":
			return (method["args"] as Array).size()
	return 0


## Adds an Autosaver for the session to the suite. Real time never reaches it: the test steps it.
func add_autosaver(suite: GdUnitTestSuite) -> bool:
	if not ResourceLoader.exists(AUTOSAVER_SCRIPT):
		_fail("autosaver.gd is missing")
		return false
	var script: GDScript = load(AUTOSAVER_SCRIPT) as GDScript
	autosaver = script.new() as Node
	autosaver.call("setup", session)
	suite.add_child(autosaver)
	suite.auto_free(autosaver)
	autosaver.set_process(false)
	autosaver.connect("failed", _on_failed)
	autosaver.connect("blocked", _on_blocked)
	return true


static func interval() -> float:
	var script: GDScript = load(AUTOSAVER_SCRIPT) as GDScript
	return float(script.get_script_constant_map().get("INTERVAL_S", -1.0))


## Steps the timer and ends whatever it started. True when the step started a tick.
func advance(seconds: float) -> bool:
	autosaver.call("step", seconds)
	var started: bool = is_autosaving()
	finish()
	return started


# --- the session ----------------------------------------------------------------------------


func start_autosave() -> bool:
	return session.call("start_autosave")


func finish() -> void:
	session.call("finish_autosave")


func is_autosaving() -> bool:
	return session.call("is_autosaving")


## One whole tick. The outcome's name; "NOT_STARTED" when the session refused.
func tick() -> String:
	outcomes.clear()
	if not start_autosave():
		return "NOT_STARTED"
	finish()
	return "NO_OUTCOME" if outcomes.is_empty() else outcomes.back()


func rename(new_name: String) -> void:
	history.execute(RenameCommand.new(model, new_name))


func save() -> SaveResult:
	return session.call("save")


func save_new() -> SaveResult:
	if not session.has_method("save_new"):
		_fail("AquariumSession.save_new() is missing")
		return SaveResult.failure(SaveResult.Kind.INTERNAL, "no save_new")
	return session.call("save_new")


## #241: saves over an existing slot.
func save_to(file_name: String, shown_damaged: bool = false) -> SaveResult:
	if not session.has_method("save_to"):
		_fail("AquariumSession.save_to() is missing")
		return SaveResult.failure(SaveResult.Kind.INTERNAL, "no save_to")
	return session.call("save_to", file_name, shown_damaged)


func load_slot(file_name: String) -> SaveResult:
	return session.call("load_slot", file_name)


func delete_slot(file_name: String) -> Error:
	return session.call("delete_slot", file_name)


func unsaved() -> bool:
	return session.call("is_unsaved")


func own() -> String:
	return session.call("get_own_slot")


func asks(file_name: String) -> String:
	var script: GDScript = session.get_script()
	var questions: Dictionary = script.get_script_constant_map().get("Question", {})
	return str(questions.find_key(session.call("question_for_load", file_name)))


func loses(file_name: String = "") -> bool:
	return session.call("loses_aquarium", file_name)


func leftover() -> bool:
	return session.call("has_leftover")


func discard_leftover() -> Error:
	return session.call("discard_leftover")


func leave(give_up: bool = false) -> void:
	session.call("leave", give_up)


## For a signal of the history, the model or the EventBus: tries to start a tick from inside.
func probe() -> void:
	probed.append([start_autosave(), exists(AUTOSAVE)])


# --- files ----------------------------------------------------------------------------------


func path(file_name: String) -> String:
	return folder.path_join(file_name)


func exists(file_name: String) -> bool:
	return FileAccess.file_exists(path(file_name))


func bytes(file_name: String) -> PackedByteArray:
	return SaveFixtures.read_bytes(path(file_name))


func files() -> Array[String]:
	var result: Array[String] = []
	result.assign(Array(SaveFixtures.listing(folder)))
	return result


func stored_name(file_name: String) -> String:
	return str(SaveFixtures.read_json(path(file_name)).get("name", "<no file>"))


## A folder with a file in it where the temporary file would go: the next write of it fails.
func block_write(file_name: String) -> void:
	SaveFixtures.write_text(path(file_name + ".tmp").path_join("keep.txt"), "x")


func unblock_write(file_name: String) -> void:
	SaveFixtures.remove_dir(path(file_name + ".tmp"))


## Makes a file unreadable as the plan addition after review round 1 says: the file is moved
## away and a folder takes its name, so reading gives NOT_FOUND and writing over it fails.
static func lock(save_folder: String, file_name: String) -> void:
	var file_path: String = save_folder.path_join(file_name)
	DirAccess.rename_absolute(file_path, file_path + ".held")
	DirAccess.make_dir_absolute(file_path)


static func unlock(save_folder: String, file_name: String) -> void:
	var file_path: String = save_folder.path_join(file_name)
	DirAccess.remove_absolute(file_path)
	DirAccess.rename_absolute(file_path + ".held", file_path)


## The link file as ADR 0019 writes it, made by hand: it names `slot` and carries the hash of the
## autosave as it is now, or `hash_text`.
static func write_link(save_folder: String, slot: String, hash_text: String = "") -> void:
	var config: ConfigFile = ConfigFile.new()
	var used: String = hash_text
	if used.is_empty():
		used = FileAccess.get_sha256(save_folder.path_join(AUTOSAVE))
	config.set_value("autosave", "slot", slot)
	config.set_value("autosave", "sha256", used)
	config.save(save_folder.path_join(LINK))


## {"slot", "sha256"} of the link file; empty without one.
func link() -> Dictionary:
	var config: ConfigFile = ConfigFile.new()
	if not exists(LINK) or config.load(path(LINK)) != OK:
		return {}
	return {
		"slot": str(config.get_value("autosave", "slot", "")),
		"sha256": str(config.get_value("autosave", "sha256", "")),
	}


func _now() -> String:
	return stamp


func _remove(file_path: String) -> Error:
	removed.append(file_path.get_file())
	if file_path.get_file() == LINK:
		held_at_link_removal.append(stored_name(AUTOSAVE) if exists(AUTOSAVE) else "<no file>")
	return ERR_CANT_CREATE if refuse_remove else DirAccess.remove_absolute(file_path)


func _on_finished(outcome: int) -> void:
	var script: GDScript = load(JOB_SCRIPT) as GDScript
	var names: Dictionary = script.get_script_constant_map().get("Outcome", {})
	outcomes.append(str(names.find_key(outcome)))


func _on_failed() -> void:
	failed_count += 1


func _on_blocked() -> void:
	blocked_count += 1
