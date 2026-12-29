extends RefCounted
## The only way a test makes the main scene (#215 technical plan, "Protect the owner's saves"):
## the save folder is set before the scene can enter the tree, so no test reads or writes the
## player's saves, and an autosave of the player never asks its question inside a test.

const SCENE := "res://scenes/main.tscn"
## The folder of the suites that are not about saves. It is emptied for every new main scene.
const FOLDER := "user://test_saves/main_scene"

const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")


## Main, not yet in the tree, on a test folder. A suite that is about saves passes its own folder
## and keeps what it put there.
static func instantiate(folder: String = "") -> Node:
	var used: String = folder
	if used.is_empty():
		SaveFixtures.remove_dir(FOLDER)
		used = FOLDER
	var main: Node = (load(SCENE) as PackedScene).instantiate()
	main.set("save_folder", used)
	assert(str(main.get("save_folder")) == used, "Main has no save_folder")
	return main
