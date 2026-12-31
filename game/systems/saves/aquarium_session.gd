class_name AquariumSession
extends RefCounted
## Which save slot the open aquarium belongs to, whether it is unsaved (ADR 0018) and what the
## autosave file holds (ADR 0019). Saving, loading and deleting do not edit the aquarium, so none
## of them is a Command; a load replaces the model through SaveStore.load_into.
##
## The only door to the save folder: while an autosave runs on its worker thread it alone uses the
## codec, the store, the slots and the folder, so every method that needs one of them waits for it
## first (ADR 0019 rule 5).

## One autosave tick ended and its outcome was applied; always on the main thread.
signal autosave_finished(outcome: AutosaveJob.Outcome)

## What a load has to ask first: nothing, whether the unsaved changes may be given up, or what
## happens to the autosave left from an earlier run.
enum Question { NONE, LOAD, RECOVER }

## After this many polls without an answer the picture of a tick is taken at once.
const _PICTURE_WAIT_POLLS: int = 30

var _model: AquariumModel = null
var _history: CommandHistory = null
var _slots: SaveSlots = null
var _store: SaveStore = null
var _codec: SaveCodec = SaveCodec.new()
## func() -> Image, the picture of a save (ADR 0018 rule 20); not valid without one.
var _picture_source: Callable = Callable()
## func(done: Callable) -> bool, the picture of an autosave without waiting (ADR 0019 rule 9).
var _picture_request: Callable = Callable()
## The job of the running tick is not started yet: it waits for its picture.
var _waiting: bool = false
var _wait_polls: int = 0
## The stored answer of the request; only read while waiting.
var _answered: bool = false
var _answer: Image = null
## Numbers the ticks, so that the answer of an earlier one is ignored.
var _tick: int = 0
var _own_slot: String = ""
## SHA-256 of the own file at the last save or load; empty when it did not load then.
var _own_fingerprint: String = ""
## Hash of the content at the last start, save or load; empty when there is none to go by.
var _baseline: String = ""
var _holds: AutosaveJob.Holds = AutosaveJob.Holds.NONE
## The running autosave, or null.
var _job: AutosaveJob = null
var _loading: bool = false


func _init(
	model: AquariumModel,
	history: CommandHistory,
	slots: SaveSlots,
	store: SaveStore,
	picture_source: Callable = Callable(),
	picture_request: Callable = Callable()
) -> void:
	_picture_source = picture_source
	_picture_request = picture_request
	_model = model
	_history = history
	_slots = slots
	_store = store
	_baseline = _codec.content_hash(_model)
	_find_unknown_autosave()


## The file name of the slot the aquarium came from or was saved to; empty without one.
func get_own_slot() -> String:
	return _own_slot


## Judged by content and by the own slot file, so a change that was undone again is not unsaved.
## Costs one encode: ask at a decision, not every frame.
func is_unsaved() -> bool:
	finish_autosave()
	return AutosaveJob.is_unsaved(_model, _codec, _slots, _own_slot, _own_fingerprint, _baseline)


## An unanswered leftover comes first, for every slot but the autosave itself.
func question_for_load(file_name: String) -> Question:
	finish_autosave()
	_find_unknown_autosave()
	if has_leftover() and file_name != SaveSlots.AUTOSAVE_FILE:
		return Question.RECOVER
	return Question.LOAD if is_unsaved() else Question.NONE


## True when giving up the open aquarium for `file_name` (empty: for no slot) loses it as a whole,
## because it has no own slot file that loads. False for the own slot itself and for the autosave
## that holds the open aquarium, whose question keeps the usual text (#215 B13, #214 A17).
func loses_aquarium(file_name: String = "") -> bool:
	finish_autosave()
	if file_name == SaveSlots.AUTOSAVE_FILE and _holds == AutosaveJob.Holds.HOLDS_OPEN:
		return false
	if _own_slot.is_empty():
		return true
	return file_name != _own_slot and not _slots.loads(_own_slot, _own_fingerprint)


## Writes over the own slot. Without one, or when it now holds a file of a newer game version,
## a new slot is made.
func save() -> SaveResult:
	finish_autosave()
	if _own_slot.is_empty() or _slots.kind_of(_own_slot) == SaveResult.Kind.NEWER_VERSION:
		return save_new()
	_slots.get_labels().settle(_own_slot)
	return _save_to(_own_slot)


## Writes a new slot, which becomes the own slot. Its label is written first: without it no save is
## made, and a save that fails takes it away again (ADR 0018 rule 15).
func save_new(label: String = "") -> SaveResult:
	finish_autosave()
	var file_name: String = _slots.new_file_name()
	var labels: SaveLabels = _slots.get_labels()
	if not label.is_empty() and labels.write(file_name, label) != OK:
		return SaveResult.failure(SaveResult.Kind.WRITE_FAILED, "the label could not be written")
	var result: SaveResult = _save_to(file_name)
	if not result.is_ok() and not label.is_empty():
		labels.remove(file_name)
	return result


## Saves over an existing slot, which becomes the own slot (ADR 0018 Amendment 2). The file is read
## again first: a newer, unreadable or deleted one is not written, except that a removed own file
## is made again. `shown_damaged` says that the player agreed to replace a damaged save: another
## slot that loads again by now is not written (LOADS_AGAIN). The autosave is never a target.
func save_to(file_name: String, shown_damaged: bool = false) -> SaveResult:
	finish_autosave()
	if file_name == SaveSlots.AUTOSAVE_FILE:
		return SaveResult.failure(SaveResult.Kind.INTERNAL, "the autosave is no slot to save to")
	var refusal: SaveResult.Kind = _refusal(file_name, shown_damaged)
	if refusal != SaveResult.Kind.OK:
		# The list goes by size and time: it could go on showing what the file held before.
		_slots.forget(file_name)
		return SaveResult.failure(refusal, "the slot is not written over")
	var labels: SaveLabels = _slots.get_labels()
	if file_name == _own_slot:
		labels.settle(file_name)
		return _save_to(file_name)
	# Both before the write, so that no crash leaves the replaced content's label or link to the new
	# content (ADR 0018 rule 14, ADR 0019 rule 8).
	if labels.bind(file_name) != OK:
		return SaveResult.failure(SaveResult.Kind.WRITE_FAILED, "the label cannot be marked")
	if _slots.unlink(file_name) != OK:
		labels.settle(file_name)
		return SaveResult.failure(SaveResult.Kind.WRITE_FAILED, "the autosave link stays")
	var result: SaveResult = _save_to(file_name)
	if result.is_ok():
		labels.remove(file_name)
	else:
		labels.settle(file_name)
	return result


## Gives a manual save that loads a new label; an empty one removes it (ADR 0018 rule 16). The label
## is stored as given. Only the label file is written: no Command, and the open aquarium, its own
## slot and the autosave stay as they are.
func rename_slot(file_name: String, label: String) -> SaveResult:
	finish_autosave()
	if file_name == SaveSlots.AUTOSAVE_FILE:
		return SaveResult.failure(SaveResult.Kind.INTERNAL, "the autosave has no label")
	var found: SaveResult.Kind = _slots.kind_of(file_name)
	if found != SaveResult.Kind.OK:
		_slots.forget(file_name)
		return SaveResult.failure(found, "the slot does not load")
	match _slots.get_labels().write(file_name, label):
		OK:
			return SaveResult.success()
		ERR_UNAUTHORIZED:
			return SaveResult.failure(SaveResult.Kind.PATH_REFUSED, "the folder is not allowed")
	return SaveResult.failure(SaveResult.Kind.WRITE_FAILED, "the label could not be written")


## Replaces the aquarium by the slot; on any failure nothing changes. After a success the order
## is model_reset, history_changed(false, false), EventBus.aquarium_opened, and only then an
## autosave that was given up is deleted.
func load_slot(file_name: String) -> SaveResult:
	finish_autosave()
	var from_autosave: bool = file_name == SaveSlots.AUTOSAVE_FILE
	var was_loading: bool = _loading
	_loading = true
	var result: SaveResult = _store.load_into(_slots.path_of(file_name), _model, _history)
	if result.is_ok():
		if from_autosave:
			_open_recovered()
		else:
			_own_slot = file_name
			_own_fingerprint = _slots.fingerprint(file_name)
			_baseline = _codec.content_hash(_model)
		EventBus.aquarium_opened.emit()
		if not from_autosave and _holds != AutosaveJob.Holds.NONE:
			_drop_autosave()
	elif from_autosave and _holds == AutosaveJob.Holds.LEFTOVER:
		# A file that turned out not to load leaves nothing to ask about; an unreadable one is
		# still there and may load later.
		var broken: Array[SaveResult.Kind] = [
			SaveResult.Kind.DAMAGED, SaveResult.Kind.NEWER_VERSION
		]
		if broken.has(result.kind) or not _slots.has_entry(file_name):
			_holds = AutosaveJob.Holds.NONE
	_loading = was_loading
	return result


## The slots for the list, the autosave among them.
func list_slots() -> Array[SaveSlotInfo]:
	finish_autosave()
	return _slots.list()


## Deleting the own slot leaves the aquarium open, without a slot and unsaved.
func delete_slot(file_name: String) -> Error:
	finish_autosave()
	var error: Error = _slots.delete(file_name)
	if error != OK:
		return error
	if file_name == SaveSlots.AUTOSAVE_FILE:
		_holds = AutosaveJob.Holds.NONE
	if file_name == _own_slot:
		_own_slot = ""
		_own_fingerprint = ""
		_baseline = ""
	return error


## An autosave of an earlier run that loads and that the player has not answered about yet.
func has_leftover() -> bool:
	return _holds == AutosaveJob.Holds.LEFTOVER


## A file the game gave up could not be deleted yet; it is tried again.
func has_failed_delete() -> bool:
	return _holds == AutosaveJob.Holds.GIVEN_UP


## "Go on without it". The leftover is given up even when the delete fails; it is tried again.
func discard_leftover() -> Error:
	finish_autosave()
	return _drop_autosave() if has_leftover() else OK


## The aquarium is being left (window close; Main menu and Quit with #223). Writes nothing; an
## autosave with nothing left to protect is deleted. `give_up` is the player's "Don't save".
func leave(give_up: bool = false) -> void:
	finish_autosave()
	match _holds:
		AutosaveJob.Holds.GIVEN_UP:
			_drop_autosave()
		AutosaveJob.Holds.HOLDS_OPEN:
			if give_up or not is_unsaved():
				_drop_autosave()


## Starts one autosave tick. False, and nothing happens, while a command or a load runs or while
## a tick is already running. With a leftover the tick runs and writes nothing. The job starts at
## once, or when the requested picture is there.
func start_autosave() -> bool:
	if _job != null or _loading or _history.is_busy():
		return false
	var copy: AquariumModel = AquariumModel.new()
	copy.reset_from(_model)
	_job = AutosaveJob.new(
		copy, _slots, _store, _codec, _own_slot, _own_fingerprint, _baseline, _holds
	)
	# With a leftover nothing is written, so no picture is needed.
	if has_leftover():
		_job.start()
		return true
	_tick += 1
	_waiting = true
	_wait_polls = 0
	_answered = false
	_answer = null
	# Asked for in the frame of the copy, so that both show one moment.
	if not (_picture_request.is_valid() and _picture_request.call(_store_answer.bind(_tick))):
		_start_job_with_picture()
	return true


## Starts a waiting job once its picture is there, and applies the outcome of a tick that has ended;
## never blocks on the job.
func poll_autosave() -> void:
	if _job == null:
		return
	if _waiting:
		_wait_polls += 1
		if _answered or _wait_polls >= _PICTURE_WAIT_POLLS:
			_start_job_with_picture()
	elif _job.poll():
		_apply_job()


## Ends a running tick: takes a picture that is still missing, waits and applies the outcome.
func finish_autosave() -> void:
	if _job == null:
		return
	if _waiting:
		_start_job_with_picture()
	_job.finish()
	_apply_job()


func is_autosaving() -> bool:
	return _job != null


## For the end of the game: waits for a running tick and tells nobody. It never draws: a waiting
## tick is written with the stored picture, or without one.
func shutdown() -> void:
	if _job == null:
		return
	if _waiting:
		_waiting = false
		_job.start(_answer)
		_answer = null
	_job.finish()
	_holds = _job.get_holds()
	_job = null


## The `done` of the picture request. It only stores: the next poll starts the job.
func _store_answer(picture: Image, tick: int) -> void:
	if _waiting and tick == _tick:
		_answered = true
		_answer = picture


## With the stored picture, or one taken at once.
func _start_job_with_picture() -> void:
	# Before the source is called: an answer that arrives inside it is ignored.
	_waiting = false
	var picture: Image = _answer
	_answer = null
	_job.start(picture if picture != null else _take_picture())


func _apply_job() -> void:
	var done: AutosaveJob = _job
	_job = null
	_holds = done.get_holds()
	autosave_finished.emit(done.get_outcome())


## The aquarium came from the autosave: it is unsaved until the player saves it, and its own slot
## is the linked one, if that still exists and is not from a newer version.
func _open_recovered() -> void:
	_own_slot = ""
	_own_fingerprint = ""
	_baseline = ""
	_holds = AutosaveJob.Holds.HOLDS_OPEN
	var linked: String = _slots.read_link()
	if linked.is_empty() or _slots.fingerprint(linked).is_empty():
		return
	var kind: SaveResult.Kind = _slots.kind_of(linked)
	if kind == SaveResult.Kind.NEWER_VERSION:
		return
	_own_slot = linked
	if kind == SaveResult.Kind.OK:
		_own_fingerprint = _slots.fingerprint(linked)


## An autosave that loads and that this session neither wrote nor opened is a leftover: one from
## an earlier run, or one that was unreadable or missing until now.
func _find_unknown_autosave() -> void:
	if _holds != AutosaveJob.Holds.NONE:
		return
	_slots.recover_autosave()
	if _slots.kind_of(SaveSlots.AUTOSAVE_FILE) == SaveResult.Kind.OK:
		_holds = AutosaveJob.Holds.LEFTOVER


func _drop_autosave() -> Error:
	var error: Error = _slots.remove_autosave()
	_holds = AutosaveJob.Holds.NONE if error == OK else AutosaveJob.Holds.GIVEN_UP
	return error


## OK when save_to() may write over what the file holds now.
func _refusal(file_name: String, shown_damaged: bool) -> SaveResult.Kind:
	var own: bool = file_name == _own_slot
	var found: SaveResult.Kind = _slots.kind_of(file_name)
	match found:
		SaveResult.Kind.OK:
			return SaveResult.Kind.LOADS_AGAIN if shown_damaged and not own else found
		SaveResult.Kind.DAMAGED:
			return SaveResult.Kind.OK
		SaveResult.Kind.NOT_FOUND:
			return SaveResult.Kind.OK if own and not _slots.has_entry(file_name) else found
	return found


func _save_to(file_name: String) -> SaveResult:
	var result: SaveResult = _store.save(_model, _slots.path_of(file_name))
	if result.is_ok():
		_slots.forget(file_name)
		# A picture that fails is not reported: the save itself is good.
		_slots.get_pictures().write(file_name, _take_picture())
		_own_slot = file_name
		_own_fingerprint = _slots.fingerprint(file_name)
		_baseline = _codec.content_hash(_model)
		# A leftover is not the open aquarium's: it stays until the player answers.
		if _holds != AutosaveJob.Holds.NONE and not has_leftover():
			_drop_autosave()
	return result


func _take_picture() -> Image:
	if not _picture_source.is_valid():
		return null
	var picture: Image = _picture_source.call()
	return picture
