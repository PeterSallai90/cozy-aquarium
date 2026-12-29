extends GdUnitTestSuite
## #214 technical plan, "Keeping the owner's saves safe": no test names the player's save folder,
## except the one that reads the default. The needle is built so that this file does not match.
## #215: no test adds main.tscn to the tree on the default folder. Only the shared helper
## makes the main scene, and it sets save_folder first.

const SourceScan := preload("res://tests/helpers/source_scan.gd")

## The default-folder test, and a truth table that only checks path strings and opens nothing.
const ALLOWED: Array[String] = [
	"res://tests/scenes/test_main_save_folder.gd",
	"res://tests/systems/test_save_store_write.gd",
]
## Main is made here and nowhere else.
const MAIN_HELPER := "res://tests/helpers/main_scene.gd"
## Name the path without ever adding the scene to the tree: a text scan, a SceneState and the
## read of the default folder.
const NAMES_MAIN_ONLY: Array[String] = [
	"res://tests/scenes/test_main_save_folder.gd",
	"res://tests/ui/test_font_override_scan.gd",
	"res://tests/ui/test_version_label.gd",
]

## Use the helper's path constant, only in lines that do not make the scene.
const NAMES_SCENE_CONSTANT: Array[String] = [
	"res://tests/systems/camera/test_build_camera_routing.gd",
	"res://tests/systems/camera/test_build_camera_routing_zoom_pan.gd",
	"res://tests/test_project_antialiasing.gd",
]


## The path and the names that stand for it: a constant called SCENE of any preload, and
## MAIN_SCENE.
func _main_needle() -> Array[RegEx]:
	return SourceScan.compile(
		PackedStringArray(["scenes/main\\." + "tscn", "\\." + "SCENE\\b", "\\bMAIN_" + "SCENE\\b"])
	)


## The lines an allowed file may name the constant in: an existence check, a failure message and
## a load that is only asserted.
func _harmless_use() -> Array[RegEx]:
	return (
		SourceScan
		. compile(
			PackedStringArray(
				[
					"ResourceLoader\\.exists\\(",
					"% MainScene",
					"as PackedScene\\)\\.is_not_null\\(\\)",
				]
			)
		)
	)


## Whether this code could put main into the tree without the helper.
func _offends(path: String, code: String) -> bool:
	if path == MAIN_HELPER:
		return false
	if NAMES_MAIN_ONLY.has(path):
		return not SourceScan.find_matches(code, _adds_main()).is_empty()
	for line: String in code.split("\n"):
		if SourceScan.find_matches(line, _main_needle()).is_empty():
			continue
		if not NAMES_SCENE_CONSTANT.has(path):
			return true
		if SourceScan.find_matches(line, _harmless_use()).is_empty():
			return true
	return false


func _adds_main() -> Array[RegEx]:
	return SourceScan.compile(PackedStringArray(["add_child\\(\\s*_?main\\b"]))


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


func test_215_only_the_shared_helper_makes_the_main_scene() -> void:
	var offences: PackedStringArray = PackedStringArray()
	for path: String in SourceScan.list_scripts("res://tests/", PackedStringArray()):
		if _offends(path, SourceScan.strip_comments(SourceScan.read(path))):
			offences.append(path)
	assert_array(offences).is_empty()


## The planted case of code review round 1: the scene is loaded by the helper's constant,
## instantiated and added, so it would use the player's saves.
func test_215_the_scan_flags_main_made_by_the_helpers_constant() -> void:
	var planted: Array[String] = [
		"var game: Node = load(MainScene." + "SCENE).instantiate()\nadd_child(game)\n",
		"var scene: PackedScene = load(MainScene." + "SCENE) as PackedScene\n",
		"add_child((load(Alias." + "SCENE) as PackedScene).instantiate())\n",
		"add_child(load(Edit.MAIN_" + "SCENE).instantiate())\n",
		'add_child(load("res://scenes/main.' + 'tscn").instantiate())\n',
	]
	var paths: Array[String] = ["res://tests/test_planted.gd"]
	paths.append_array(NAMES_SCENE_CONSTANT)
	for code: String in planted:
		for path: String in paths:
			assert_bool(_offends(path, code)).override_failure_message(path + ": " + code).is_true()


func test_215_the_shared_helper_sets_the_save_folder_before_the_tree() -> void:
	var code: String = SourceScan.strip_comments(SourceScan.read(MAIN_HELPER))
	assert_str(code).contains('main.set("save_folder"')
	assert_str(code).not_contains("add_child")


func test_215_the_scan_flags_the_main_scene_and_an_add_of_it() -> void:
	var path: String = "res://scenes/main." + "tscn"
	assert_array(SourceScan.find_matches(path, _main_needle())).is_not_empty()
	assert_array(SourceScan.find_matches("res://scenes/main.gd", _main_needle())).is_empty()
	assert_array(SourceScan.find_matches("add_child(_main)", _adds_main())).is_not_empty()
	assert_array(SourceScan.find_matches("add_child(label)", _adds_main())).is_empty()
