extends GdUnitTestSuite
## #179 AC 26 (owner: developer, no code change expected): a save written before #179, which names
## only the three original species, loads with the shipped catalog (whatever the species table
## lists) and shows the same fish with the same species, variants and nicknames; a save entry with
## an unknown species_id still shows no fish node and stays in the model (#34 AC 19). The existing
## fixture tests in test_fish_view.gd stay as they are; this suite binds the shipped catalog to
## them.

const Api := preload("res://tests/helpers/fish_api.gd")
const EngineOutput := preload("res://tests/helpers/engine_output.gd")
const FishRig := preload("res://tests/helpers/fish_view_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const GOOD_FIXTURE := "res://tests/fixtures/saves/fish_three_species_v1.json"
const BAD_FIXTURE := "res://tests/fixtures/saves/fish_bad_entries_v1.json"
## uid to [species, variant, nickname] of the fixture (the three original species only).
const EXPECTED: Dictionary[String, Array] = {
	"f1000001": ["neon_tetra", 0, ""],
	"f1000002": ["neon_tetra", 1, "Gold"],
	"f1000003": ["angelfish", 0, ""],
	"f1000004": ["angelfish", 1, ""],
	"f1000005": ["angelfish", 2, ""],
	"f1000006": ["bronze_corydoras", 0, ""],
	"f1000007": ["bronze_corydoras", 1, ""],
}


func _decoded(path: String) -> AquariumModel:
	var text: String = FileAccess.get_file_as_string(path)
	var result: SaveResult = SaveCodec.new().decode(text, FishRig.STAMP)
	assert_bool(result.is_ok()).override_failure_message("%s: %s" % [path, result.detail]).is_true()
	return SaveFixtures.model_of(result)


func _shipped_catalog_matches_the_species_table() -> bool:
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog).override_failure_message("FishCatalog is missing").is_not_null()
	if catalog == null:
		return false
	var ids: Array = catalog.call("get_ids") as Array
	assert_array(ids).contains_exactly_in_any_order(Api.IDS)
	(
		assert_int(ids.size())
		. override_failure_message("the catalog has no species beyond the earlier ones")
		. is_greater(Api.EARLIER_IDS.size())
	)
	var all_present: bool = ids.size() == Api.IDS.size()
	for id: StringName in Api.IDS:
		all_present = all_present and ids.has(id)
	return all_present


func test_ac26_an_old_save_shows_the_same_fish_with_the_same_variants_and_names() -> void:
	if not _shipped_catalog_matches_the_species_table():
		return
	var rig: FishRig.Rig = FishRig.open(self, _decoded(GOOD_FIXTURE))
	assert_object(rig.view).override_failure_message("FishView is missing").is_not_null()
	if rig.view == null:
		return
	assert_int(rig.model.get_fish_count()).is_equal(EXPECTED.size())
	assert_int(rig.view.get_child_count()).is_equal(EXPECTED.size())
	for entry: FishInstance in rig.model.get_fish_list():
		var wanted: Array = EXPECTED.get(entry.uid, [])
		(
			assert_bool(wanted.is_empty())
			. override_failure_message("unexpected fish " + entry.uid)
			. is_false()
		)
		if wanted.is_empty():
			continue
		assert_str(String(entry.species_id)).is_equal(wanted[0])
		assert_int(entry.variant).is_equal(wanted[1])
		assert_str(entry.nickname).is_equal(wanted[2])
		(
			assert_object(FishRig.node_of(rig, entry.uid))
			. override_failure_message(entry.uid)
			. is_not_null()
		)


func test_ac26_an_old_save_round_trips_without_a_new_species_appearing() -> void:
	if not _shipped_catalog_matches_the_species_table():
		return
	var model: AquariumModel = _decoded(GOOD_FIXTURE)
	var result: SaveResult = SaveCodec.new().encode(model, FishRig.STAMP)
	assert_bool(result.is_ok()).is_true()
	var parsed: Dictionary = JSON.parse_string(result.text)
	var species: Dictionary = {}
	for entry: Dictionary in parsed["fish"]:
		species[str(entry["species_id"])] = true
	assert_array(species.keys()).contains_exactly_in_any_order(
		["neon_tetra", "angelfish", "bronze_corydoras"]
	)


func test_ac26_an_unknown_species_id_shows_no_fish_and_stays_in_the_model() -> void:
	if not _shipped_catalog_matches_the_species_table():
		return
	var source: AquariumModel = _decoded(BAD_FIXTURE)
	var holder: Array = []
	var seen: Dictionary = await EngineOutput.capture(
		func() -> void: holder.append(FishRig.open(self, source))
	)
	var rig: FishRig.Rig = holder[0]
	assert_object(rig.view).override_failure_message("FishView is missing").is_not_null()
	if rig.view == null:
		return
	var by_uid: Dictionary = {}
	for text: String in seen["warnings"]:
		if text.begins_with("FishView:"):
			for uid: String in ["b1000002", "b1000003"]:
				if text.contains(uid):
					by_uid[uid] = int(by_uid.get(uid, 0)) + int(seen["warnings"][text])
	(
		assert_dict(by_uid)
		. override_failure_message(
			"expected one warning per bad entry, got %s" % [seen["warnings"]]
		)
		. is_equal({"b1000002": 1, "b1000003": 1})
	)
	assert_int(seen["warnings"].size()).is_equal(2)
	assert_int(rig.model.get_fish_count()).is_equal(3)
	assert_object(FishRig.node_of(rig, "b1000002")).is_null()
	assert_object(FishRig.node_of(rig, "b1000001")).is_not_null()
	var found: bool = false
	for entry: FishInstance in rig.model.get_fish_list():
		if entry.uid == "b1000002":
			found = true
			assert_str(String(entry.species_id)).is_equal("no_such_fish")
			assert_str(entry.nickname).is_equal("Ghost")
	assert_bool(found).override_failure_message("the unknown entry left the model").is_true()


func test_ac26_edge_a_species_id_of_the_new_batch_is_known_but_a_typo_is_not() -> void:
	if not _shipped_catalog_matches_the_species_table():
		return
	var catalog: RefCounted = Api.shipped()
	for id: StringName in Api.Table.NEW:
		(
			assert_object(catalog.call("get_definition", id))
			. override_failure_message(str(id))
			. is_not_null()
		)
	assert_object(catalog.call("get_definition", &"kuhli_loach ")).is_null()
