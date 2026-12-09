extends GdUnitTestSuite
## #181 AC 6: the snapshot also holds the 12 colours of the platy, honey gourami, otocinclus and
## goldfish (the issue table), appended; the colours of the 11 earlier species are unchanged.
## #180 AC 6: the snapshot also holds the 12 colours of the zebra danio, harlequin rasbora, rummy-
## nose tetra and cherry barb; none equals a colour of another species and none repeats in a
## species.
## #179 AC 6 (owner: developer for the .tres, tester for the snapshot): the snapshot holds the three
## earlier species unchanged and the four new species with the 12 colours of the issue table (drafts
## until the owner has reviewed them at the pull request; if the owner changes a colour, the .tres,
## the atlas row and this snapshot with the pins below are updated together and the snapshot
## freezes at the merge commit). A later pull request may only append.
## #34 AC 4 (owner: developer, the snapshot is written last from the final colours): the
## colour_variants of every species are append-only because a saved fish stores `variant` as an
## index. The shipped catalog must keep every snapshot colour at its index
## (game/tests/data/colour_variants_frozen.json: species id to hex strings). Appending a colour
## passes without editing the snapshot. The synthetic cases show that removing a species,
## removing a colour, reordering two colours and changing a colour each fail with a message that
## names the species and the index. The synthetic cases use the comparison helper alone and pass
## before the implementation; the shipped test fails until the snapshot and the catalog exist.

const Api := preload("res://tests/helpers/fish_api.gd")
const Snapshot := preload("res://tests/helpers/fish_variant_snapshot.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const FROZEN: Dictionary = {
	"neon_tetra": ["#112233", "#445566"],
	"angelfish": ["#aabbcc", "#ddeeff", "#010203"],
}


func _failures(current: Dictionary) -> PackedStringArray:
	return Snapshot.failures(FROZEN, current)


func _copy() -> Dictionary:
	return FROZEN.duplicate(true)


# --- the shipped catalog against the committed snapshot ---


func test_ac04_the_snapshot_file_exists_and_covers_every_species_of_the_table() -> void:
	var snapshot: Dictionary = Snapshot.load_snapshot()
	(
		assert_bool(snapshot.is_empty())
		. override_failure_message("%s is missing or not a JSON object" % Snapshot.SNAPSHOT_PATH)
		. is_false()
	)
	for id: StringName in Api.IDS:
		(
			assert_bool(snapshot.has(str(id)))
			. override_failure_message("the snapshot has no species %s" % id)
			. is_true()
		)


func test_ac04_the_snapshot_counts_match_the_issue_variants() -> void:
	var snapshot: Dictionary = Snapshot.load_snapshot()
	var expected: Dictionary = {
		"neon_tetra": 2,
		"angelfish": 3,
		"bronze_corydoras": 2,
		"guppy": 3,
		"betta": 3,
		"discus": 3,
		"kuhli_loach": 3,
		"zebra_danio": 3,
		"harlequin_rasbora": 3,
		"rummy_nose_tetra": 3,
		"cherry_barb": 3,
		"platy": 3,
		"honey_gourami": 3,
		"otocinclus": 3,
		"goldfish": 3,
	}
	assert_str(Table.guard_failures(expected.keys())).is_empty()
	for id: String in expected:
		var list: Array = snapshot.get(id, [])
		(
			assert_int(list.size())
			. override_failure_message("snapshot of %s has %d colours" % [id, list.size()])
			. is_equal(expected[id])
		)


func test_ac04_every_snapshot_colour_is_still_at_its_index_in_the_shipped_catalog() -> void:
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog).override_failure_message("FishCatalog is missing").is_not_null()
	if catalog == null:
		return
	var snapshot: Dictionary = Snapshot.load_snapshot()
	assert_bool(snapshot.is_empty()).override_failure_message("no snapshot").is_false()
	var definitions: Array = []
	for id: StringName in catalog.call("get_ids"):
		definitions.append(catalog.call("get_definition", id))
	var problems: PackedStringArray = Snapshot.failures(snapshot, Snapshot.hex_lists(definitions))
	assert_str("\n".join(problems)).is_empty()


func test_ac06_the_snapshot_holds_the_earlier_colours_and_the_twelve_colours_of_the_issue() -> void:
	var snapshot: Dictionary = Snapshot.load_snapshot()
	var wanted: Dictionary = {
		"neon_tetra": ["#2fa8c8", "#ecc97e"],
		"angelfish": ["#d0d6d4", "#26262b", "#e6b85c"],
		"bronze_corydoras": ["#9a7a4b", "#f5d9c6"],
		"guppy": ["#b5bcb0", "#e8873a", "#4a86c5"],
		"betta": ["#b3262e", "#2b4fa3", "#2ba39b"],
		"discus": ["#b07a45", "#3aa6a0", "#c2452f"],
		"kuhli_loach": ["#d9916f", "#5a3f2e", "#e3c27a"],
		"zebra_danio": ["#d6c58a", "#e8b93a", "#a9bcd0"],
		"harlequin_rasbora": ["#d4824a", "#e59a98", "#e0a83c"],
		"rummy_nose_tetra": ["#b9b98a", "#aec3d6", "#8e9498"],
		"cherry_barb": ["#d9444a", "#d9a55a", "#962232"],
		"platy": ["#e2693a", "#f0d050", "#5f7fa8"],
		"honey_gourami": ["#cfa05a", "#d9542e", "#f0ce6a"],
		"otocinclus": ["#b7a47a", "#c9a55c", "#8c8360"],
		"goldfish": ["#f28a1f", "#d2382a", "#f3d36b"],
	}
	for id: String in wanted:
		var found: Array = snapshot.get(id, [])
		assert_int(found.size()).override_failure_message("snapshot of %s" % id).is_equal(
			(wanted[id] as Array).size()
		)
		for index: int in (wanted[id] as Array).size():
			var same: bool = (
				index < found.size()
				and (
					Color.html(str(found[index])).to_rgba32()
					== Color.html(str(wanted[id][index])).to_rgba32()
				)
			)
			(
				assert_bool(same)
				. override_failure_message(
					"snapshot %s variant %d is not %s" % [id, index, wanted[id][index]]
				)
				. is_true()
			)
	assert_str(str(Table.row(&"guppy")["variant0"]).to_lower()).is_equal("#b5bcb0")
	assert_str(str(Table.row(&"betta")["variant0"]).to_lower()).is_equal("#b3262e")
	assert_str(str(Table.row(&"discus")["variant0"]).to_lower()).is_equal("#b07a45")
	assert_str(str(Table.row(&"kuhli_loach")["variant0"]).to_lower()).is_equal("#d9916f")
	for id: StringName in Table.BATCH2 + Table.BATCH3:
		assert_str(str(Table.row(id)["variant0"]).to_lower()).is_equal(wanted[str(id)][0])


func test_ac06_edge_a_snapshot_that_differs_from_the_tres_colours_names_species_and_variant(
) -> void:
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog).override_failure_message("FishCatalog is missing").is_not_null()
	if catalog == null:
		return
	var definitions: Array = []
	for id: StringName in catalog.call("get_ids"):
		definitions.append(catalog.call("get_definition", id))
	var snapshot: Dictionary = Snapshot.load_snapshot().duplicate(true)
	assert_bool(snapshot.has("betta")).is_true()
	(snapshot["betta"] as Array)[1] = "#2b4fa4"
	var problems: PackedStringArray = Snapshot.failures(snapshot, Snapshot.hex_lists(definitions))
	assert_int(problems.size()).is_equal(1)
	assert_str(problems[0]).contains("betta").contains("1")


# --- synthetic data: the failure cases name the species and the index ---


func test_ac04_edge_an_unchanged_list_passes() -> void:
	assert_int(_failures(_copy()).size()).is_equal(0)


func test_ac04_edge_appending_a_colour_passes() -> void:
	var current: Dictionary = _copy()
	(current["neon_tetra"] as Array).append("#777777")
	current["new_species"] = ["#000000"]
	assert_int(_failures(current).size()).is_equal(0)


func test_ac04_edge_a_removed_species_fails_and_names_it() -> void:
	var current: Dictionary = _copy()
	current.erase("angelfish")
	var found: PackedStringArray = _failures(current)
	assert_int(found.size()).is_equal(1)
	assert_str(found[0]).contains("angelfish")


func test_ac04_edge_a_removed_colour_fails_and_names_species_and_index() -> void:
	var current: Dictionary = _copy()
	(current["angelfish"] as Array).remove_at(2)
	var found: PackedStringArray = _failures(current)
	assert_int(found.size()).is_equal(1)
	assert_str(found[0]).contains("angelfish")
	assert_str(found[0]).contains("2")


func test_ac04_edge_two_reordered_colours_fail_and_name_species_and_index() -> void:
	var current: Dictionary = _copy()
	var list: Array = current["neon_tetra"]
	var first: Variant = list[0]
	list[0] = list[1]
	list[1] = first
	var found: PackedStringArray = _failures(current)
	assert_int(found.size()).is_greater_equal(1)
	assert_str(found[0]).contains("neon_tetra")
	assert_str(found[0]).contains("0")


func test_ac04_edge_a_changed_colour_fails_and_names_species_and_index() -> void:
	var current: Dictionary = _copy()
	(current["angelfish"] as Array)[1] = "#ddeef0"
	var found: PackedStringArray = _failures(current)
	assert_int(found.size()).is_equal(1)
	assert_str(found[0]).contains("angelfish")
	assert_str(found[0]).contains("1")


func test_ac04_edge_hex_case_does_not_matter() -> void:
	var current: Dictionary = _copy()
	current["neon_tetra"] = ["#112233", "#445566".to_upper()]
	assert_int(_failures(current).size()).is_equal(0)


func test_180_ac06_no_new_colour_equals_a_colour_of_another_species_or_repeats() -> void:
	var snapshot: Dictionary = Snapshot.load_snapshot()
	var owner_of: Dictionary = {}
	for id: String in snapshot:
		for hex: String in snapshot[id]:
			var key: int = Color.html(hex).to_rgba32()
			(
				assert_bool(owner_of.has(key))
				. override_failure_message(
					"%s repeats %s of %s" % [id, hex, str(owner_of.get(key, ""))]
				)
				. is_false()
			)
			owner_of[key] = id


func test_180_ac06_the_shipped_new_colours_are_opaque_and_equal_to_the_snapshot() -> void:
	var snapshot: Dictionary = Snapshot.load_snapshot()
	for id: StringName in Table.BATCH2 + Table.BATCH3:
		var variants: Array = Api.field(id, "colour_variants", [])
		var frozen: Array = snapshot.get(str(id), [])
		assert_int(variants.size()).override_failure_message("%s: variants" % id).is_equal(3)
		for index: int in mini(variants.size(), frozen.size()):
			var colour: Color = variants[index]
			assert_float(colour.a).is_equal(1.0)
			(
				assert_int(colour.to_rgba32())
				. override_failure_message("%s variant %d is not %s" % [id, index, frozen[index]])
				. is_equal(Color.html(str(frozen[index])).to_rgba32())
			)
