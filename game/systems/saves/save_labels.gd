class_name SaveLabels
extends RefCounted
## The label files of the manual slots (ADR 0018 Amendment 3): the label of <name>.json is in
## <name>.label beside it, SaveJson text {"label": ..}. A second key, only_for, holds the SHA-256 of
## the save file while it is being replaced: the label then counts only while the file has that
## hash. Belongs to SaveSlots, which hands it the folder and the remover.

const SUFFIX: String = ".label"
const MAX_FILE_BYTES: int = 64 * 1024

const _LABEL_KEY: String = "label"
const _ONLY_FOR_KEY: String = "only_for"

var _folder: String = ""
var _remover: Callable = Callable()


func _init(folder: String, remover: Callable = Callable()) -> void:
	_folder = folder
	_remover = remover


static func file_of(slot_file: String) -> String:
	return slot_file.trim_suffix(".json") + SUFFIX


## The stored text, uncleaned; empty when no label counts, and always for the autosave.
func read(slot_file: String) -> String:
	if slot_file == SaveSlots.AUTOSAVE_FILE:
		return ""
	var content: Dictionary = {}
	if _load(slot_file, content) != OK or content.is_empty():
		return ""
	if content.has(_ONLY_FOR_KEY) and content[_ONLY_FOR_KEY] != _save_hash(slot_file):
		return ""
	return content[_LABEL_KEY]


## Replaces the label file, without only_for; an empty label removes it.
func write(slot_file: String, label: String) -> Error:
	if label.is_empty():
		return remove(slot_file)
	return _store(slot_file, {_LABEL_KEY: label})


## Ties the label to the bytes the save file has now, before they are replaced. OK when there is no
## label to tie; an error when the label file cannot be read or written, or the save cannot be
## hashed. The label file is then unchanged.
func bind(slot_file: String) -> Error:
	var content: Dictionary = {}
	var error: Error = _load(slot_file, content)
	# A mark that is there already is of other content: tying it again would revive its label.
	if error != OK or content.is_empty() or content.has(_ONLY_FOR_KEY):
		return error
	var save_hash: String = _save_hash(slot_file)
	if save_hash.is_empty():
		return ERR_FILE_CANT_READ
	content[_ONLY_FOR_KEY] = save_hash
	return _store(slot_file, content)


## Takes a fitting only_for out; a label file whose mark does not fit is removed. A failure is left,
## and so is a mark while the save is there but cannot be hashed: a mark that stays is judged by its
## hash.
func settle(slot_file: String) -> void:
	var content: Dictionary = {}
	if _load(slot_file, content) != OK or not content.has(_ONLY_FOR_KEY):
		return
	var save_hash: String = _save_hash(slot_file)
	var path: String = _folder.path_join(slot_file)
	# A locked save has no hash: that does not make it other content.
	var is_there: bool = FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)
	if save_hash.is_empty() and is_there:
		return
	if content[_ONLY_FOR_KEY] == save_hash:
		write(slot_file, content[_LABEL_KEY])
	else:
		remove(slot_file)


## OK when there is no label file.
func remove(slot_file: String) -> Error:
	var path: String = _path_of(slot_file)
	if not SaveStore.is_save_path_allowed(path):
		return ERR_UNAUTHORIZED
	if DirAccess.dir_exists_absolute(path):
		return ERR_FILE_CANT_WRITE
	if not FileAccess.file_exists(path):
		return OK
	if _remover.is_valid():
		var error: Error = _remover.call(path)
		return error
	return DirAccess.remove_absolute(path)


# --- Internals ------------------------------------------------------------------------------


func _path_of(slot_file: String) -> String:
	return _folder.path_join(file_of(slot_file))


func _save_hash(slot_file: String) -> String:
	var path: String = _folder.path_join(slot_file)
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


func _store(slot_file: String, content: Dictionary) -> Error:
	var path: String = _path_of(slot_file)
	if not SaveStore.is_save_path_allowed(path):
		return ERR_UNAUTHORIZED
	var text: String = SaveJson.stringify(content) + "\n"
	return SaveStore.write_atomic(path, text.to_utf8_buffer())


## Fills `into` with the content of the label file; it stays empty without a file and for one that
## is not in the right form. An error when something is there but cannot be read, a folder included.
func _load(slot_file: String, into: Dictionary) -> Error:
	var path: String = _path_of(slot_file)
	if DirAccess.dir_exists_absolute(path):
		return ERR_FILE_CANT_READ
	if not FileAccess.file_exists(path):
		return OK
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var length: int = file.get_length()
	if length > MAX_FILE_BYTES:
		return OK
	var bytes: PackedByteArray = file.get_buffer(length)
	if file.get_error() != OK or bytes.size() != length:
		return ERR_FILE_CANT_READ
	_parse(bytes, into)
	return OK


static func _parse(bytes: PackedByteArray, into: Dictionary) -> void:
	var text: String = bytes.get_string_from_utf8()
	var json: SaveJson = SaveJson.new()
	if text.to_utf8_buffer() != bytes or json.parse(text) != OK:
		return
	if json.data is Dictionary and _is_label_content(json.data):
		into.merge(json.data)


static func _is_label_content(content: Dictionary) -> bool:
	return (
		typeof(content.get(_LABEL_KEY)) == TYPE_STRING
		and typeof(content.get(_ONLY_FOR_KEY, "")) == TYPE_STRING
	)
