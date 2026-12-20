class_name GameVersion
extends RefCounted
## Reads the game version from res://version.cfg (ADR 0017). Static only: no node, no autoload.
## The file is raised by tools/scripts/game_version.py; this reader only returns the number.

const PATH: String = "res://version.cfg"
const SECTION: String = "version"
const KEY: String = "number"

static var _pattern: RegEx = null


## The version text MAJOR.MINOR.PATCH, or "" when the file, the key or a valid value is missing.
static func read(path: String = PATH) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var config: ConfigFile = ConfigFile.new()
	if config.load(path) != OK:
		return ""
	var value: Variant = config.get_value(SECTION, KEY, "")
	if not value is String:
		return ""
	var text: String = value
	return text if is_valid(text) else ""


## True for MAJOR.MINOR.PATCH without leading zeros, for example 0.0.1 or 1.12.3.
static func is_valid(text: String) -> bool:
	if _pattern == null:
		_pattern = RegEx.create_from_string("^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$")
	return _pattern.search(text) != null
