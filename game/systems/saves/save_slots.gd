class_name SaveSlots
extends RefCounted
## The save slots as files of one folder (ADR 0018). The only code that knows the folder and the
## file names: every *.json file is a slot, readable or not. Nothing is written or created until a
## slot is saved; listing only renames a lone .json.tmp that loads fully (left by a crash).

const SLOT_PREFIX: String = "slot_"
const SLOT_SUFFIX: String = ".json"
const TEMP_SUFFIX: String = ".tmp"
## The one autosave (ADR 0019): an ordinary slot file, never an own slot.
const AUTOSAVE_FILE: String = "autosave.json"
## The sidecar that remembers the manual slot of the autosave across restarts.
const LINK_FILE: String = "autosave.link"

const _LINK_SECTION: String = "autosave"

## Passed to the reader as the load time: a file without a `modified` key comes back with exactly
## this stamp and is treated as undated instead of brand new.
const _NO_DATE: String = "0001-01-01T00:00:00Z"

var _folder: String = ""
var _store: SaveStore = null
var _remover: Callable = Callable()
var _uids: UidGenerator = null
var _labels: SaveLabels = null
var _pictures: SavePictures = null
## File name to {"size", "time", "info"}: a file is decoded again only when it changed.
var _cache: Dictionary[String, Dictionary] = {}


## `remover` is func(path: String) -> Error and removes one file; `uids` is the random source of
## new slot names. Both are only passed by tests.
func _init(
	folder: String, store: SaveStore, remover: Callable = Callable(), uids: UidGenerator = null
) -> void:
	_folder = folder
	_store = store
	_remover = remover
	_uids = uids if uids != null else UidGenerator.new()
	_labels = SaveLabels.new(folder, remover)
	_pictures = SavePictures.new(folder, remover)


func get_labels() -> SaveLabels:
	return _labels


func get_pictures() -> SavePictures:
	return _pictures


## The slots, newest first; equal dates by file name, and files without a date last, by file name.
func list() -> Array[SaveSlotInfo]:
	var result: Array[SaveSlotInfo] = []
	var dir: DirAccess = DirAccess.open(_folder)
	if dir == null:
		return result
	_recover(dir.get_files())
	var found: Dictionary[String, Dictionary] = {}
	for file_name: String in DirAccess.get_files_at(_folder):
		if not file_name.ends_with(SLOT_SUFFIX):
			continue
		var entry: Dictionary = _entry(file_name)
		found[file_name] = entry
		var info: SaveSlotInfo = entry["info"]
		# Read at every listing: a rename leaves the save file, and so its entry, unchanged.
		info.label = _labels.read(file_name) if info.kind == SaveResult.Kind.OK else ""
		info.picture = _pictures.read(file_name) if info.kind == SaveResult.Kind.OK else null
		result.append(info)
	_cache = found
	result.sort_custom(_comes_first)
	return result


## A file name for a new slot that no entry of the folder uses in any way, so a save never writes
## over a slot, a leftover or a later sidecar file.
func new_file_name() -> String:
	var used: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(_folder)
	if dir != null:
		dir.include_hidden = true
		used.append_array(dir.get_files())
		used.append_array(dir.get_directories())
	var base: String = ""
	while base.is_empty() or _is_used(base, used):
		base = SLOT_PREFIX + _uids.generate(null)
	return base + SLOT_SUFFIX


func path_of(file_name: String) -> String:
	return _folder.path_join(file_name)


## What the file holds now, read again and not taken from the cache.
func kind_of(file_name: String) -> SaveResult.Kind:
	return _store.read(path_of(file_name), _NO_DATE).kind


## Whether a file or a folder is at the name, readable or not.
func has_entry(file_name: String) -> bool:
	var path: String = path_of(file_name)
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


## Something is there but cannot be read, for example while another program holds the file. That
## proves nothing about its content, so it never counts as gone (ADR 0019 rule 3).
func is_unreadable(file_name: String) -> bool:
	return has_entry(file_name) and kind_of(file_name) == SaveResult.Kind.NOT_FOUND


## SHA-256 of the file's bytes; empty for a missing file.
func fingerprint(file_name: String) -> String:
	var path: String = path_of(file_name)
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


## Whether the file loads. The bytes of `known_fingerprint` loaded before, so only other bytes
## are decoded (ADR 0018 rule 9).
func loads(file_name: String, known_fingerprint: String) -> bool:
	var found: String = fingerprint(file_name)
	if found.is_empty():
		return false
	return found == known_fingerprint or kind_of(file_name) == SaveResult.Kind.OK


## Makes the autosave as it is now belong to the manual slot `slot_file`; an empty name removes
## the link.
func write_link(slot_file: String) -> Error:
	var path: String = path_of(LINK_FILE)
	if not SaveStore.is_save_path_allowed(path):
		return ERR_UNAUTHORIZED
	if slot_file.is_empty():
		return _remove(path) if FileAccess.file_exists(path) else OK
	var config: ConfigFile = ConfigFile.new()
	config.set_value(_LINK_SECTION, "slot", slot_file)
	config.set_value(_LINK_SECTION, "sha256", fingerprint(AUTOSAVE_FILE))
	return config.save(path)


## The manual slot of the autosave; empty when there is no link, when it belongs to other bytes
## than the autosave has now, or when it does not name a plain slot file.
func read_link() -> String:
	var path: String = path_of(LINK_FILE)
	var config: ConfigFile = ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return ""
	var slot: Variant = config.get_value(_LINK_SECTION, "slot", "")
	var hash_text: Variant = config.get_value(_LINK_SECTION, "sha256", "")
	if typeof(slot) != TYPE_STRING or typeof(hash_text) != TYPE_STRING:
		return ""
	if String(hash_text).is_empty() or String(hash_text) != fingerprint(AUTOSAVE_FILE):
		return ""
	return slot if _is_manual_slot_name(slot) else ""


## Removes the link when it names `slot_file`, whatever hash it holds: an autosave that cannot be
## read now would count it again later (ADR 0019 rule 8). OK when there is nothing to remove; an
## error when the link cannot be read or removed, so that the slot must not be written.
func unlink(slot_file: String) -> Error:
	var path: String = path_of(LINK_FILE)
	if not FileAccess.file_exists(path):
		return OK
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var text: String = file.get_as_text()
	var read_error: Error = file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return read_error
	if not _link_names(text, slot_file):
		return OK
	if not SaveStore.is_save_path_allowed(path):
		return ERR_UNAUTHORIZED
	return _remove(path)


## A lone autosave.json.tmp that loads (left by a crash) becomes the autosave.
func recover_autosave() -> void:
	var temp: String = AUTOSAVE_FILE + TEMP_SUFFIX
	if FileAccess.file_exists(path_of(temp)):
		_recover(PackedStringArray([temp]))


## The game's own delete of the autosave: a file of a newer version stays, and that is no error.
## An unreadable one stays too, with its link, and that is an error: it is tried again later.
func remove_autosave() -> Error:
	if is_unreadable(AUTOSAVE_FILE):
		return ERR_FILE_CANT_READ
	if kind_of(AUTOSAVE_FILE) == SaveResult.Kind.NEWER_VERSION:
		return OK
	return delete(AUTOSAVE_FILE)


## Drops what is known about a file that was just written.
func forget(file_name: String) -> void:
	_cache.erase(file_name)


## Removes every file of the slot, the .json last, and stops at the first failure: an interrupted
## delete leaves a loadable slot, never a .tmp that comes back.
func delete(file_name: String) -> Error:
	for path: String in _files_of(file_name):
		if not SaveStore.is_save_path_allowed(path):
			return ERR_UNAUTHORIZED
		if not FileAccess.file_exists(path):
			continue
		var error: Error = _remove(path)
		if error != OK:
			return error
	forget(file_name)
	return OK


# --- Internals ------------------------------------------------------------------------------


## Every file that belongs to the slot, in the order of removal.
func _files_of(file_name: String) -> PackedStringArray:
	var path: String = path_of(file_name)
	var picture_path: String = path_of(SavePictures.file_of(file_name))
	var files: PackedStringArray = PackedStringArray(
		[path + TEMP_SUFFIX, picture_path + TEMP_SUFFIX, picture_path]
	)
	if file_name == AUTOSAVE_FILE:
		files.append(path_of(LINK_FILE))
	else:
		var label_path: String = path_of(SaveLabels.file_of(file_name))
		files.append(label_path + TEMP_SUFFIX)
		files.append(label_path)
	files.append(path)
	return files


func _remove(path: String) -> Error:
	if _remover.is_valid():
		var error: Error = _remover.call(path)
		return error
	return DirAccess.remove_absolute(path)


func _recover(files: PackedStringArray) -> void:
	for file_name: String in files:
		if not file_name.ends_with(SLOT_SUFFIX + TEMP_SUFFIX):
			continue
		var temp: String = path_of(file_name)
		var target: String = temp.trim_suffix(TEMP_SUFFIX)
		if FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
			continue
		if SaveStore.is_save_path_allowed(target) and _store.read(temp, _NO_DATE).is_ok():
			DirAccess.rename_absolute(temp, target)


func _entry(file_name: String) -> Dictionary:
	var path: String = path_of(file_name)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	var size: int = -1
	if file != null:
		size = file.get_length()
		file.close()
	var time: int = FileAccess.get_modified_time(path)
	var known: Dictionary = _cache.get(file_name, {})
	if not known.is_empty() and known["size"] == size and known["time"] == time:
		return known
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.file_name = file_name
	info.is_autosave = file_name == AUTOSAVE_FILE
	var result: SaveResult = _store.read(path, _NO_DATE)
	info.kind = result.kind
	if result.is_ok():
		info.aquarium_name = result.model.get_aquarium_name()
		if result.model.get_modified() != _NO_DATE:
			info.modified = result.model.get_modified()
	return {"size": size, "time": time, "info": info}


## Whether the text of a link file names `slot_file`. One that does not parse names no slot. A text
## without the name and without an escape cannot name it and is not parsed, so that a broken link
## about nothing raises no engine error.
static func _link_names(text: String, slot_file: String) -> bool:
	if not text.contains(slot_file) and not text.contains("\\"):
		return false
	var config: ConfigFile = ConfigFile.new()
	if config.parse(text) != OK:
		return false
	var slot: Variant = config.get_value(_LINK_SECTION, "slot", "")
	return typeof(slot) == TYPE_STRING and String(slot) == slot_file


static func _is_manual_slot_name(file_name: String) -> bool:
	if file_name == AUTOSAVE_FILE or not file_name.ends_with(SLOT_SUFFIX):
		return false
	for separator: String in ["/", "\\", ":"]:
		if file_name.contains(separator):
			return false
	return true


static func _is_used(base: String, entries: PackedStringArray) -> bool:
	var prefix: String = base.to_lower() + "."
	for entry: String in entries:
		if entry.to_lower().begins_with(prefix):
			return true
	return false


## Stamps of one fixed layout sort as text; an empty one is after every date.
static func _comes_first(a: SaveSlotInfo, b: SaveSlotInfo) -> bool:
	if a.modified != b.modified:
		return a.modified > b.modified
	return a.file_name < b.file_name
