class_name AutosaveJob
extends RefCounted
## One autosave tick on a worker thread (ADR 0019 rule 4): judges whether the aquarium is unsaved,
## then writes or deletes the autosave and leaves one outcome.
##
## The worker gets a copy of the model and uses only that copy, SaveCodec, SaveStore, SaveSlots and
## file access, never a Node, a signal hub, a translation or a resource; the one exception is the
## picture, which nobody else holds (rule 9). While the job runs it is the only user of the codec,
## the store, the slots and the save folder (rule 5). The main thread polls with poll(), which never
## blocks; it waits only in finish(). get_outcome() and get_holds() are read only after one of the
## two has said that the job is done.
##
## Created, started, polled and released on the main thread only.

enum Outcome { NOTHING, WRITTEN, DELETED, FAILED, BLOCKED }
## What the autosave file holds (ADR 0019 rule 3): nothing to protect or delete, work of the open
## aquarium, an unanswered file of an earlier run, or one whose delete failed.
enum Holds { NONE, HOLDS_OPEN, LEFTOVER, GIVEN_UP }

var _model: AquariumModel = null
var _slots: SaveSlots = null
var _store: SaveStore = null
var _codec: SaveCodec = null
var _own_slot: String = ""
var _own_fingerprint: String = ""
var _baseline: String = ""
var _holds: Holds = Holds.NONE
var _outcome: Outcome = Outcome.NOTHING
var _task_id: int = -1
## The picture that goes with the copy of the model; null without one.
var _picture: Image = null


## `model` is a copy that belongs to the job from here on.
func _init(
	model: AquariumModel,
	slots: SaveSlots,
	store: SaveStore,
	codec: SaveCodec,
	own_slot: String,
	own_fingerprint: String,
	baseline: String,
	holds: Holds
) -> void:
	_model = model
	_slots = slots
	_store = store
	_codec = codec
	_own_slot = own_slot
	_own_fingerprint = own_fingerprint
	_baseline = baseline
	_holds = holds


## A job released while its task still runs (no owner waited) waits, so the worker never runs on a
## freed object.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)


## `picture` is written after the autosave; it may only be held by the job from here on.
func start(picture: Image = null) -> void:
	_picture = picture
	_task_id = WorkerThreadPool.add_task(_work, false, "AutosaveJob")


## True once the task has ended; never blocks.
func poll() -> bool:
	if _task_id >= 0 and not WorkerThreadPool.is_task_completed(_task_id):
		return false
	finish()
	return true


## Waits for the task, only as long as it still needs.
func finish() -> void:
	if _task_id < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_task_id = -1


func get_outcome() -> Outcome:
	return _outcome


func get_holds() -> Holds:
	return _holds


## The one rule of "unsaved" (ADR 0018 rule 9): no baseline, an own slot file that is gone or no
## longer loads, or other content than at the last start, save or load.
static func is_unsaved(
	model: AquariumModel,
	codec: SaveCodec,
	slots: SaveSlots,
	own_slot: String,
	own_fingerprint: String,
	baseline: String
) -> bool:
	if baseline.is_empty():
		return true
	if not own_slot.is_empty() and not slots.loads(own_slot, own_fingerprint):
		return true
	return codec.content_hash(model) != baseline


## Worker thread.
func _work() -> void:
	if not is_unsaved(_model, _codec, _slots, _own_slot, _own_fingerprint, _baseline):
		# A leftover is not the open aquarium's: it stays until the player answers.
		if _holds == Holds.HOLDS_OPEN or _holds == Holds.GIVEN_UP:
			_drop_autosave()
		return
	# An autosave that loads is written over only when this session wrote or opened it, or gave it
	# up (ADR 0019 rule 3).
	var unknown: bool = _holds == Holds.NONE or _holds == Holds.LEFTOVER
	if unknown:
		_slots.recover_autosave()
	var kind: SaveResult.Kind = _slots.kind_of(SaveSlots.AUTOSAVE_FILE)
	if kind == SaveResult.Kind.NOT_FOUND and _slots.has_entry(SaveSlots.AUTOSAVE_FILE):
		_outcome = Outcome.FAILED
		return
	if kind == SaveResult.Kind.NEWER_VERSION:
		_outcome = Outcome.BLOCKED
		_holds = Holds.NONE
		return
	if kind == SaveResult.Kind.OK and unknown:
		_outcome = Outcome.FAILED
		_holds = Holds.LEFTOVER
		return
	_write()


func _write() -> void:
	var result: SaveResult = _store.save(_model, _slots.path_of(SaveSlots.AUTOSAVE_FILE))
	if not result.is_ok():
		_outcome = Outcome.FAILED
		return
	_slots.forget(SaveSlots.AUTOSAVE_FILE)
	# A link that could not be written is not reported: the autosave itself is good.
	_slots.write_link(_own_slot)
	# Nor is a picture: the outcome does not depend on it.
	_slots.get_pictures().write(SaveSlots.AUTOSAVE_FILE, _picture)
	_outcome = Outcome.WRITTEN
	_holds = Holds.HOLDS_OPEN


## The aquarium is saved again, so the file has nothing left to protect.
func _drop_autosave() -> void:
	var newer: bool = _slots.kind_of(SaveSlots.AUTOSAVE_FILE) == SaveResult.Kind.NEWER_VERSION
	if _slots.remove_autosave() != OK:
		_holds = Holds.GIVEN_UP
		return
	_holds = Holds.NONE
	if not newer:
		_outcome = Outcome.DELETED
