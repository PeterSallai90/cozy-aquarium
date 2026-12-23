extends GdUnitTestSuite
## #214: the one test that names the player's save folder. It only reads the default of the
## property from a scene that never enters the tree; no file or folder is touched.

const MAIN_SCENE := "res://scenes/main.tscn"


func test_214_the_default_save_folder_is_user_saves() -> void:
	var main: Node = (load(MAIN_SCENE) as PackedScene).instantiate()
	var folder: String = str(main.get("save_folder"))
	main.free()
	assert_str(folder.trim_suffix("/")).is_equal("user://saves")
