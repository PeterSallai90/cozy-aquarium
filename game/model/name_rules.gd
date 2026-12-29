class_name NameRules
extends RefCounted
## The one place for the rules of every name a player types (#69 R1 to R3): the fish nickname, the
## aquarium name and later the new-aquarium name. Pure and static. The rules apply when a player
## confirms a name; the model, the codec and a load never clean or cut one. Lengths are code
## points; a cut never splits a visible character (in an exported build this needs
## internationalization/locale/include_text_server_data).

const MAX_LENGTH: int = 40

const _BREAKS: PackedInt32Array = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x85, 0x2028, 0x2029]
## [first, last] pairs: the spaces trimmed at the ends of a name.
const _SPACES: Array[Vector2i] = [
	Vector2i(0x20, 0x20),
	Vector2i(0xA0, 0xA0),
	Vector2i(0x1680, 0x1680),
	Vector2i(0x2000, 0x200A),
	Vector2i(0x202F, 0x202F),
	Vector2i(0x205F, 0x205F),
	Vector2i(0x3000, 0x3000),
]
## [first, last] pairs: a name of only these and spaces shows as nothing.
const _INVISIBLE: Array[Vector2i] = [
	Vector2i(0x00AD, 0x00AD),
	Vector2i(0x034F, 0x034F),
	Vector2i(0x061C, 0x061C),
	Vector2i(0x115F, 0x1160),
	Vector2i(0x17B4, 0x17B5),
	Vector2i(0x180E, 0x180E),
	Vector2i(0x200B, 0x200F),
	Vector2i(0x202A, 0x202E),
	Vector2i(0x2060, 0x2064),
	Vector2i(0x2066, 0x2069),
	Vector2i(0x3164, 0x3164),
	Vector2i(0xFE00, 0xFE0F),
	Vector2i(0xFEFF, 0xFEFF),
	Vector2i(0xFFA0, 0xFFA0),
]


## Every line break and tab becomes one space (CR LF together one). Nothing is cut or trimmed: for
## showing a stored name and for opening the field.
static func single_line(text: String) -> String:
	var result: String = text.replace("\r\n", " ")
	for code: int in _BREAKS:
		result = result.replace(String.chr(code), " ")
	return result


## True when the text holds nothing but spaces and invisible characters.
static func is_blank(text: String) -> bool:
	for index: int in text.length():
		var code: int = text.unicode_at(index)
		if not _in_ranges(code, _SPACES) and not _in_ranges(code, _INVISIBLE):
			return false
	return true


## Without the spaces at both ends.
static func trim(text: String) -> String:
	return _trim_end(_trim_start(text))


## The name to store for a confirmed text, by R1; empty when nothing visible is left.
static func clean(text: String) -> String:
	var result: String = trim(_without_controls(single_line(text)))
	if result.length() > MAX_LENGTH:
		result = _trim_end(result.left(_boundary(result, MAX_LENGTH)))
	return "" if is_blank(result) else result


## A pasted text before it is inserted after `before`: breaks become spaces, control characters go,
## and at the start of a name the leading spaces go too.
static func clean_insert(inserted: String, before: String) -> String:
	var result: String = _without_controls(single_line(inserted))
	return _trim_start(result) if trim(before).is_empty() else result


## The new text before the caret when `inserted` goes between `before` and `after`. `after` is
## never touched. The whole text stays within MAX_LENGTH; an already longer one does not grow.
static func fit(before: String, inserted: String, after: String) -> String:
	var limit: int = maxi(MAX_LENGTH, before.length() + after.length())
	var room: int = limit - after.length()
	var joined: String = before + inserted
	if joined.length() <= room:
		return joined
	return joined.left(_boundary(joined, room))


## The last end of a visible character that is at most `room` code points from the start.
static func _boundary(text: String, room: int) -> int:
	var result: int = 0
	var server: TextServer = TextServerManager.get_primary_interface()
	for end: int in server.string_get_character_breaks(text):
		if end > room:
			break
		result = end
	return result


static func _without_controls(text: String) -> String:
	var result: String = ""
	for index: int in text.length():
		var code: int = text.unicode_at(index)
		if code > 0x1F and (code < 0x7F or code > 0x9F):
			result += text[index]
	return result


static func _trim_start(text: String) -> String:
	var start: int = 0
	while start < text.length() and _in_ranges(text.unicode_at(start), _SPACES):
		start += 1
	return text.substr(start)


static func _trim_end(text: String) -> String:
	var end: int = text.length()
	while end > 0 and _in_ranges(text.unicode_at(end - 1), _SPACES):
		end -= 1
	return text.left(end)


static func _in_ranges(code: int, ranges: Array[Vector2i]) -> bool:
	for bounds: Vector2i in ranges:
		if code >= bounds.x and code <= bounds.y:
			return true
	return false
