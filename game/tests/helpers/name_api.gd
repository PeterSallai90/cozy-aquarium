extends RefCounted
## The contract of #69 (rename fish and aquarium) in one place: the scripts of the technical plan,
## reached by path so that a missing one fails the test that needs it and not the whole run, the
## code points of R1 and R3, and key input. Test helper only.
##
## Fixed here where the plan is silent:
## - NameField has the property `clipboard_reader: Callable` (func() -> String), the injectable
##   clipboard reader. No test reads or writes the real clipboard.
## - Below each panel the name controls are found by name: Button "RenameButton", LineEdit
##   "NameField" (class NameField), Button "DoneButton" and Button "CancelButton".

const RULES := "res://model/name_rules.gd"
const FISH_COMMAND := "res://model/rename_fish_command.gd"
const AQUARIUM_COMMAND := "res://model/rename_aquarium_command.gd"
const FIELD := "res://ui/naming/name_field.gd"
const MISSING := "<missing>"

## R1 step 1: each of these becomes one space (CR LF together one).
const BREAKS: Array[int] = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x85, 0x2028, 0x2029]
## R1 step 3: trimmed at the ends.
const SPACES: Array[int] = [
	0x20,
	0xA0,
	0x1680,
	0x2000,
	0x2001,
	0x2002,
	0x2003,
	0x2004,
	0x2005,
	0x2006,
	0x2007,
	0x2008,
	0x2009,
	0x200A,
	0x202F,
	0x205F,
	0x3000,
]
## R3: [first, last] ranges of the invisible characters.
const INVISIBLE_RANGES: Array = [
	[0x00AD, 0x00AD],
	[0x034F, 0x034F],
	[0x061C, 0x061C],
	[0x115F, 0x1160],
	[0x17B4, 0x17B5],
	[0x180E, 0x180E],
	[0x200B, 0x200F],
	[0x202A, 0x202E],
	[0x2060, 0x2064],
	[0x2066, 0x2069],
	[0x3164, 0x3164],
	[0xFE00, 0xFE0F],
	[0xFEFF, 0xFEFF],
	[0xFFA0, 0xFFA0],
]

## R2a.
const R2A_PASTE := "   Nemo the brave little tetra\r\nwho lives by the big round stone"
const R2A_NAME := "Nemo the brave little tetra who lives by"


static func chr_of(code: int) -> String:
	return String.chr(code)


static func invisibles() -> Array[int]:
	var result: Array[int] = []
	for bounds: Array in INVISIBLE_RANGES:
		for code: int in range(int(bounds[0]), int(bounds[1]) + 1):
			result.append(code)
	return result


static func flag() -> String:
	return chr_of(0x1F1ED) + chr_of(0x1F1FA)


## Man, woman, girl, boy joined: 7 code points, one visible character.
static func family() -> String:
	var joiner: String = chr_of(0x200D)
	return joiner.join(
		PackedStringArray([chr_of(0x1F468), chr_of(0x1F469), chr_of(0x1F467), chr_of(0x1F466)])
	)


## A thumbs up with a skin tone: 2 code points.
static func toned_thumb() -> String:
	return chr_of(0x1F44D) + chr_of(0x1F3FD)


## A letter with a separate acute accent: 2 code points.
static func accented() -> String:
	return "e" + chr_of(0x0301)


static func script_of(path: String) -> GDScript:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as GDScript


static func fail(message: String) -> void:
	GdUnitTestSuite.assert_bool(false).override_failure_message(message).is_true()


## Calls a static function of NameRules; MISSING (with a failed assert) while the class is absent.
static func rules(method: StringName, arguments: Array) -> Variant:
	var script: GDScript = script_of(RULES)
	if script == null:
		fail("%s is missing" % RULES)
		return MISSING
	return script.callv(method, arguments)


static func clean(text: String) -> String:
	return str(rules(&"clean", [text]))


## The new command; null (with a failed assert) while the script is missing.
static func command(path: String, arguments: Array) -> Command:
	var script: GDScript = script_of(path)
	if script == null:
		fail("%s is missing" % path)
		return null
	return script.callv(&"new", arguments) as Command


# --- keys -----------------------------------------------------------------------------------


## Presses and releases one key through the viewport.
static func key(
	viewport: Viewport, keycode: Key, unicode: int = 0, ctrl: bool = false, shift: bool = false
) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.unicode = unicode if down else 0
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.pressed = down
		viewport.push_input(event)


## Types the text one code point at a time, all in the same process frame.
static func type(viewport: Viewport, text: String) -> void:
	for index: int in text.length():
		key(viewport, KEY_NONE, text.unicode_at(index))


static func paste(viewport: Viewport) -> void:
	key(viewport, KEY_V, 0, true)


## Gives the field an injected clipboard holding `text`; false (failed assert) without the
## property, so that a paste never reads the real clipboard.
static func set_clipboard(field: LineEdit, text: String) -> bool:
	if field == null or not "clipboard_reader" in field:
		fail("NameField has no injectable clipboard_reader")
		return false
	var reader: Callable = func() -> String: return text
	field.set("clipboard_reader", reader)
	return true
