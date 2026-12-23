extends GdUnitTestSuite
## #214 technical plan, "Keeping the owner's saves safe": no test names the player's save folder,
## except the one that reads the default. The needle is built so that this file does not match.

const SourceScan := preload("res://tests/helpers/source_scan.gd")

## The default-folder test, and a truth table that only checks path strings and opens nothing.
const ALLOWED: Array[String] = [
	"res://tests/scenes/test_main_save_folder.gd",
	"res://tests/systems/test_save_store_write.gd",
]


func _needle() -> Array[RegEx]:
	return SourceScan.compile(PackedStringArray(["user:/" + "/saves"]))


func test_214_no_test_names_the_players_save_folder() -> void:
	var offences: PackedStringArray = PackedStringArray()
	for path: String in SourceScan.list_scripts("res://tests/", PackedStringArray()):
		var code: String = SourceScan.strip_comments(SourceScan.read(path))
		if not ALLOWED.has(path) and not SourceScan.find_matches(code, _needle()).is_empty():
			offences.append(path)
	assert_array(offences).is_empty()


func test_214_the_scan_flags_the_folder_and_not_the_test_folder() -> void:
	assert_array(SourceScan.find_matches("user:/" + "/saves/a.json", _needle())).is_not_empty()
	assert_array(SourceScan.find_matches("user://test_saves/a.json", _needle())).is_empty()
