extends RefCounted
## The save pictures of #227 for tests. New classes are loaded by path and new members reached by
## name, so that a missing one fails the test that needs it and not the whole run.
##
## Contract (section 2 of the technical plan, ADR 0018 rules 17 to 20): the picture of
## `<name>.json` is `<name>.png`, a 320x180 PNG followed by 64 bytes of seal; the session asks a
## func() -> Image for it; SaveSlotInfo.picture holds it; SaveSlots.get_pictures() gives the
## SavePictures; the row holds a SavePicture as its first element, with a TextureRect.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const SIZE := Vector2i(320, 180)
const SOURCE_SIZE := Vector2i(640, 360)
const SEAL_BYTES := 64
const MAX_FILE_BYTES := 1024 * 1024
const PICTURES_SCRIPT := "res://systems/saves/save_pictures.gd"
const PICTURE_SCRIPT := "res://ui/saves/save_picture.gd"
const PICTURE_SCENE := "res://ui/saves/save_picture.tscn"
const NO_ENGINE_OUTPUT := {"errors": {}, "warnings": {}, "script_errors": {}}


## Stands for the PictureTaker: every call gives a one-colour picture of the next colour. Keep it in
## a variable of the test: a Callable does not keep it alive.
class Source:
	extends RefCounted
	enum Gives { PICTURE, NOTHING, EMPTY }
	const COLOURS: Array[Color] = [
		Color(0.8, 0.2, 0.2),
		Color(0.2, 0.6, 0.2),
		Color(0.2, 0.2, 0.8),
		Color(0.8, 0.6, 0.2),
		Color(0.6, 0.2, 0.6),
		Color(0.2, 0.6, 0.6),
	]
	var gives: Gives = Gives.PICTURE
	var calls: int = 0
	## The colour of the last picture given.
	var colour: Color = Color.BLACK
	var last: Image = null
	var threads: Array[int] = []

	func take() -> Image:
		threads.append(OS.get_thread_caller_id())
		colour = COLOURS[calls % COLOURS.size()]
		calls += 1
		if gives == Gives.NOTHING:
			return null
		if gives == Gives.EMPTY:
			return Image.new()
		last = Image.create(SOURCE_SIZE.x, SOURCE_SIZE.y, false, Image.FORMAT_RGB8)
		last.fill(colour)
		return last


static func _fail(message: String) -> void:
	GdUnitTestSuite.assert_bool(false).override_failure_message(message).is_true()


static func check(condition: bool, message: String) -> bool:
	GdUnitTestSuite.assert_bool(condition).override_failure_message(message).is_true()
	return condition


static func png_name(slot_file: String) -> String:
	return slot_file.trim_suffix(".json") + ".png"


static func colour_image(colour: Color, size: Vector2i = SOURCE_SIZE) -> Image:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	image.fill(colour)
	return image


static func _centre(image: Image) -> Vector2i:
	return Vector2i(image.get_width() >> 1, image.get_height() >> 1)


static func same_colour(image: Image, colour: Color) -> bool:
	for point: Vector2i in [_centre(image), Vector2i.ZERO, image.get_size() - Vector2i.ONE]:
		var found: Color = image.get_pixelv(point)
		if (
			absf(found.r - colour.r) > 0.02
			or absf(found.g - colour.g) > 0.02
			or absf(found.b - colour.b) > 0.02
		):
			return false
	return true


## The picture must be 320x180 and of the colour.
static func expect_image(image: Image, colour: Color, what: String) -> bool:
	if not check(image != null, "%s: there is no picture" % what):
		return false
	if not check(image.get_size() == SIZE, "%s: the size is %s" % [what, image.get_size()]):
		return false
	var found: Color = image.get_pixelv(_centre(image))
	return check(same_colour(image, colour), "%s: colour %s, not %s" % [what, found, colour])


## The picture file of the slot must be a PNG of the colour.
static func expect_file(folder: String, slot_file: String, colour: Color) -> bool:
	var path: String = folder.path_join(png_name(slot_file))
	if not check(FileAccess.file_exists(path), "%s is not written" % path.get_file()):
		return false
	var bytes: PackedByteArray = SaveFixtures.read_bytes(path)
	var image: Image = Image.new()
	if not check(image.load_png_from_buffer(bytes) == OK, "%s is no PNG" % path.get_file()):
		return false
	return expect_image(image, colour, path.get_file())


## SaveSlotInfo.picture; null without one, and null with a failed assert while it has no such
## property.
static func picture_of(info: Object) -> Image:
	if info == null:
		_fail("the slot is not listed")
		return null
	if not "picture" in info:
		_fail("SaveSlotInfo has no picture")
		return null
	return info.get("picture") as Image


## The listed picture of the slot, as a fresh list of the session gives it.
static func listed(rig: Rig, slot_file: String) -> Image:
	for info: SaveSlotInfo in rig.session.call("list_slots"):
		if info.file_name == slot_file:
			return picture_of(info)
	_fail("%s is not listed" % slot_file)
	return null


static func expect_listed(rig: Rig, slot_file: String, colour: Color) -> bool:
	return expect_image(listed(rig, slot_file), colour, "listed %s" % slot_file)


## The slot is listed and shows no picture. A fresh SaveSlots, so that nothing comes from a cache.
static func expect_placeholder(folder: String, slot_file: String) -> void:
	var info: Object = Slots.info_of(Slots.slots(folder), slot_file)
	var image: Image = picture_of(info)
	check(image == null, "%s shows a picture, not the placeholder" % slot_file)


## The 64 bytes that tie these PNG bytes to the save file.
static func seal(png: PackedByteArray, save_path: String) -> PackedByteArray:
	var data: PackedByteArray = png.duplicate()
	data.append_array(FileAccess.get_sha256(save_path).to_utf8_buffer())
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish().hex_encode().to_utf8_buffer()


## Writes a sealed picture of the colour by hand.
static func write_picture(folder: String, slot_file: String, colour: Color) -> void:
	var png: PackedByteArray = colour_image(colour, SIZE).save_png_to_buffer()
	png.append_array(seal(png, folder.path_join(slot_file)))
	SaveFixtures.write_bytes(folder.path_join(png_name(slot_file)), png)


## The SavePictures of the slots; null (with a failed assert) while missing.
static func pictures(save_slots: RefCounted) -> RefCounted:
	if save_slots == null or not save_slots.has_method("get_pictures"):
		_fail("SaveSlots.get_pictures() is missing")
		return null
	return save_slots.call("get_pictures")


# --- the row --------------------------------------------------------------------------------


static func is_picture_node(node: Node) -> bool:
	var script: Script = node.get_script()
	return script != null and script.resource_path == PICTURE_SCRIPT


## The SavePicture of a row, which is the first element of its layout; null (failed test) without.
static func picture_node(row: Node) -> Control:
	var layout: Node = row.get_node_or_null("Layout")
	if layout == null or layout.get_child_count() == 0 or not is_picture_node(layout.get_child(0)):
		_fail("the first element of the row is no SavePicture")
		return null
	return layout.get_child(0) as Control


## The image the SavePicture shows; null while it shows its placeholder.
static func shown_image(picture: Control) -> Image:
	for node: Node in picture.find_children("*", "TextureRect", true, false):
		var rect: TextureRect = node as TextureRect
		if rect.is_visible_in_tree() and rect.texture != null:
			return rect.texture.get_image()
	return null
