class_name SavePictures
extends RefCounted
## The picture files of the slots (ADR 0018 Amendment 4): the picture of <name>.json is <name>.png
## beside it. After the PNG data come 64 bytes of seal, the SHA-256 (lowercase hex) of the PNG data
## followed by the SHA-256 text of the save file, so a picture counts only for the bytes it was
## taken for. Belongs to SaveSlots, which hands it the folder and the remover. Also used on the
## autosave worker thread (ADR 0019 rule 9).

const SUFFIX: String = ".png"
const SIZE: Vector2i = Vector2i(320, 180)
const MAX_FILE_BYTES: int = 1024 * 1024

const _SEAL_BYTES: int = 64

var _folder: String = ""
var _remover: Callable = Callable()


func _init(folder: String, remover: Callable = Callable()) -> void:
	_folder = folder
	_remover = remover


static func file_of(slot_file: String) -> String:
	return slot_file.trim_suffix(".json") + SUFFIX


## Writes the picture of the save file as it is now, scaled to SIZE; `picture` itself is not
## changed. Without a picture, or on any failure, the old one is removed.
func write(slot_file: String, picture: Image) -> Error:
	var error: Error = _store(slot_file, picture)
	if error != OK:
		remove(slot_file)
	return error


## The picture; null without one that belongs to the save file. The seal is checked before the
## data is decoded: the decoder prints engine errors for damaged data.
func read(slot_file: String) -> Image:
	var path: String = _path_of(slot_file)
	if not FileAccess.file_exists(path):
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var length: int = file.get_length()
	if length <= _SEAL_BYTES or length > MAX_FILE_BYTES:
		return null
	var bytes: PackedByteArray = file.get_buffer(length)
	if file.get_error() != OK or bytes.size() != length:
		return null
	var save_hash: String = _save_hash(slot_file)
	var png: PackedByteArray = bytes.slice(0, length - _SEAL_BYTES)
	if save_hash.is_empty() or bytes.slice(png.size()) != _seal(png, save_hash):
		return null
	var image: Image = Image.new()
	return image if image.load_png_from_buffer(png) == OK else null


## OK when there is no picture file.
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


func _store(slot_file: String, picture: Image) -> Error:
	if picture == null or picture.is_empty():
		return ERR_INVALID_DATA
	var path: String = _path_of(slot_file)
	if not SaveStore.is_save_path_allowed(path):
		return ERR_UNAUTHORIZED
	var save_hash: String = _save_hash(slot_file)
	if save_hash.is_empty():
		return ERR_FILE_CANT_READ
	var scaled: Image = picture.duplicate() as Image
	scaled.convert(Image.FORMAT_RGB8)
	scaled.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	var bytes: PackedByteArray = scaled.save_png_to_buffer()
	if bytes.is_empty():
		return ERR_CANT_CREATE
	bytes.append_array(_seal(bytes, save_hash))
	return SaveStore.write_atomic(path, bytes)


static func _seal(png: PackedByteArray, save_hash: String) -> PackedByteArray:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(png)
	context.update(save_hash.to_utf8_buffer())
	return context.finish().hex_encode().to_utf8_buffer()
