extends GdUnitTestSuite
## #181 (BA decision Q5): the pinned values after #181: angelfish [neon_tetra, guppy, zebra_danio,
## otocinclus], neon_tetra [angelfish, goldfish], guppy [angelfish, betta, goldfish], zebra_danio
## [angelfish, betta, honey_gourami], honey_gourami [zebra_danio], otocinclus [angelfish,
## goldfish], goldfish [neon_tetra, guppy, otocinclus]; the platy names nobody. The four appends
## are made at the end of the lists of the earlier files.
## #179 AC 30 (owner: developer): every id named in the incompatible_with of any species is an
## existing species, no species names itself, and every pair is mutual (if A names B then B names
## A); the failure message names both species. The pinned values after #180 (BA decision Q3 of
## #180): zebra_danio [angelfish, betta], betta [guppy, zebra_danio], angelfish [neon_tetra, guppy,
## zebra_danio], guppy [angelfish, betta], neon_tetra [angelfish]; the rest name nobody. The
## synthetic edges are definitions copied from the shipped species and put through
## FishCatalog.from_definitions: the angelfish naming the guppy without the reverse, the betta
## without the guppy, the guppy without the betta, a self-entry and an unknown id all fail.

const Api := preload("res://tests/helpers/fish_api.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const PINNED: Dictionary[StringName, Array] = {
	&"neon_tetra": [&"angelfish", &"goldfish"],
	&"angelfish": [&"neon_tetra", &"guppy", &"zebra_danio", &"otocinclus"],
	&"bronze_corydoras": [],
	&"guppy": [&"angelfish", &"betta", &"goldfish"],
	&"betta": [&"guppy", &"zebra_danio"],
	&"discus": [],
	&"kuhli_loach": [],
	&"zebra_danio": [&"angelfish", &"betta", &"honey_gourami"],
	&"harlequin_rasbora": [],
	&"rummy_nose_tetra": [],
	&"cherry_barb": [],
	&"platy": [],
	&"honey_gourami": [&"zebra_danio"],
	&"otocinclus": [&"angelfish", &"goldfish"],
	&"goldfish": [&"neon_tetra", &"guppy", &"otocinclus"],
}


## The failures of the symmetry rule over the definitions of a catalog (empty when it holds).
func _symmetry_failures(catalog: RefCounted) -> PackedStringArray:
	var failures: PackedStringArray = PackedStringArray()
	var definitions: Dictionary = {}
	for id: Variant in catalog.call("get_ids"):
		definitions[StringName(id)] = catalog.call("get_definition", StringName(id))
	for id: StringName in definitions:
		var names: Array = (definitions[id] as Resource).get("incompatible_with")
		for other: Variant in names:
			var other_id: StringName = StringName(other)
			if other_id == id:
				failures.append("%s names itself" % id)
			elif not definitions.has(other_id):
				failures.append("%s names %s, which is not a species" % [id, other_id])
			elif not (definitions[other_id] as Resource).get("incompatible_with").has(id):
				failures.append(
					"%s names %s but %s does not name %s" % [id, other_id, other_id, id]
				)
	return failures


func _with(changes: Dictionary[StringName, Array]) -> RefCounted:
	var list: Array = []
	for id: StringName in Api.IDS:
		var source: Resource = Api.species(id)
		if source == null:
			return null
		var copy: Resource = source.duplicate() as Resource
		if changes.has(id):
			var typed: Array[StringName] = []
			for entry: Variant in changes[id]:
				typed.append(StringName(entry))
			copy.set("incompatible_with", typed)
		list.append(copy)
	return Api.catalog_from(list)


func _shipped_or_fail() -> RefCounted:
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog).override_failure_message("FishCatalog is missing").is_not_null()
	return catalog


func test_ac30_the_shipped_catalog_is_symmetric() -> void:
	var catalog: RefCounted = _shipped_or_fail()
	if catalog == null:
		return
	assert_int((catalog.call("get_ids") as Array).size()).is_equal(Api.IDS.size())
	var failures: PackedStringArray = _symmetry_failures(catalog)
	assert_str("\n".join(failures)).override_failure_message("\n".join(failures)).is_empty()


func test_ac30_the_pinned_incompatible_values_after_the_issue() -> void:
	assert_str(Table.guard_failures(PINNED.keys())).is_empty()
	if _shipped_or_fail() == null:
		return
	for id: StringName in PINNED:
		(
			assert_array(Array(Api.field(id, "incompatible_with", [&"missing"])))
			. override_failure_message("%s: incompatible_with is not the pinned value" % id)
			. is_equal(PINNED[id])
		)


func test_ac30_the_discus_is_named_by_nobody_and_names_nobody() -> void:
	if _shipped_or_fail() == null:
		return
	for id: StringName in Api.IDS:
		var names: Array = Api.field(id, "incompatible_with", [])
		(
			assert_bool(names.has(&"discus"))
			. override_failure_message("%s names the discus" % id)
			. is_false()
		)
	assert_array(Array(Api.field(&"discus", "incompatible_with", [&"missing"]))).is_empty()


func test_ac30_edge_the_angelfish_naming_the_guppy_without_the_reverse_fails() -> void:
	var catalog: RefCounted = _with({&"guppy": [&"betta"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("angelfish").contains("guppy")


func test_ac30_edge_the_guppy_naming_the_angelfish_without_the_reverse_fails() -> void:
	var catalog: RefCounted = _with({&"angelfish": [&"neon_tetra"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("guppy").contains("angelfish")


func test_ac30_edge_a_betta_without_the_guppy_fails() -> void:
	var catalog: RefCounted = _with({&"betta": []})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("guppy").contains("betta")


func test_ac30_edge_a_guppy_without_the_betta_fails() -> void:
	var catalog: RefCounted = _with({&"guppy": [&"angelfish"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("betta").contains("guppy")


func test_ac30_edge_a_self_entry_and_an_unknown_id_fail() -> void:
	var itself: RefCounted = _with({&"discus": [&"discus"]})
	if itself == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	assert_str("\n".join(_symmetry_failures(itself))).contains("discus names itself")
	var unknown: RefCounted = _with({&"kuhli_loach": [&"no_such_fish"]})
	assert_str("\n".join(_symmetry_failures(unknown))).contains("no_such_fish")


func test_180_ac04_edge_a_zebra_danio_naming_the_betta_without_the_reverse_fails() -> void:
	var catalog: RefCounted = _with({&"betta": [&"guppy"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("zebra_danio names betta but betta does not name zebra_danio")


func test_180_ac04_edge_an_angelfish_without_the_zebra_danio_fails() -> void:
	var catalog: RefCounted = _with({&"angelfish": [&"neon_tetra", &"guppy"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("zebra_danio names angelfish")


func test_180_ac04_edge_an_append_that_is_not_mutual_fails() -> void:
	var catalog: RefCounted = _with({&"cherry_barb": [&"angelfish"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("cherry_barb names angelfish but angelfish does not name cherry_barb")


func test_181_ac04_edge_each_of_the_four_appends_is_needed_for_the_symmetry() -> void:
	# Without the append the new species names an earlier one that does not name it back.
	var cases: Array[Array] = [
		[&"angelfish", [&"neon_tetra", &"guppy", &"zebra_danio"], "otocinclus names angelfish"],
		[&"neon_tetra", [&"angelfish"], "goldfish names neon_tetra"],
		[&"guppy", [&"angelfish", &"betta"], "goldfish names guppy"],
		[&"zebra_danio", [&"angelfish", &"betta"], "honey_gourami names zebra_danio"],
	]
	for entry: Array in cases:
		var changes: Dictionary[StringName, Array] = {}
		changes[entry[0]] = entry[1]
		var catalog: RefCounted = _with(changes)
		if catalog == null:
			assert_bool(false).override_failure_message("catalog or species missing").is_true()
			return
		var text: String = "\n".join(_symmetry_failures(catalog))
		assert_str(text).contains(str(entry[2]))


func test_181_ac04_edge_a_goldfish_without_the_otocinclus_fails() -> void:
	var catalog: RefCounted = _with({&"goldfish": [&"neon_tetra", &"guppy"]})
	if catalog == null:
		assert_bool(false).override_failure_message("catalog or species missing").is_true()
		return
	var text: String = "\n".join(_symmetry_failures(catalog))
	assert_str(text).contains("otocinclus names goldfish but goldfish does not name otocinclus")


func test_181_ac04_the_platy_names_nobody_and_is_named_by_nobody() -> void:
	if _shipped_or_fail() == null:
		return
	for id: StringName in Api.IDS:
		var names: Array = Api.field(id, "incompatible_with", [])
		(
			assert_bool(names.has(&"platy"))
			. override_failure_message("%s names the platy" % id)
			. is_false()
		)
	assert_array(Array(Api.field(&"platy", "incompatible_with", [&"missing"]))).is_empty()
