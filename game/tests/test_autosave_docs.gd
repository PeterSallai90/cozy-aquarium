extends GdUnitTestSuite
## #215 B15: docs/architecture.md says when the game autosaves. Pattern of test_history_docs.gd.

const ARCHITECTURE := "docs/architecture.md"
const SENTENCE := "autosaves every five minutes by default while there are unsaved changes"


func test_b15_the_architecture_says_the_game_autosaves_only_unsaved_changes() -> void:
	var root: String = ProjectSettings.globalize_path("res://").path_join("..")
	var text: String = FileAccess.get_file_as_string(root.path_join(ARCHITECTURE))
	assert_str(text).is_not_empty()
	# The sentence may be wrapped over two lines.
	var flat: String = " ".join(text.split("\n", false))
	assert_str(flat.replace("  ", " ")).contains(SENTENCE)
