# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #181 AC 1, 2, 3, 22 and 28 (owner: developer): the catalog holds exactly fifteen species, the
## twelve new ones with their Mode 1 values and the domain BA Mode 2 data of the issue tables (the
## otocinclus Latin name is the one placeholder constant Table.OTO_LATIN of the species table), and
## the goldfish is the coldwater species of AC 28 (16 to 22 C, 150 L, bioload 4.5, incompatible
## with the neon tetra, guppy and otocinclus). The earlier species keep every value of develop
## except the four appends of #181: that is test_fish_earlier_species_pinned.gd (the develop pins
## of the earlier fields that lived here moved into its snapshot).
## #179 and #180 AC 1, 3, 4 and 23 (owner: developer): the catalog holds exactly the species of the
## table with their Mode 1 values and the domain BA Mode 2 data of the issue tables. The value
## tables below are keyed by id; the
## guard test fails when their key set differs from the one species table (AC 24). The symmetry
## rule of AC 30 is in test_fish_incompatible_symmetry.gd.
## #34 AC 1, 2, 33 and the catalog API (owner: developer): the FishSpecies schema and the
## FishCatalog loader with the shipped species, their Mode 2 data and the variant order.
## FishSpecies and FishCatalog are reached by path (FishApi), so the suite runs and fails with a
## readable message while the classes are missing.
## Test decisions where the plan is silent: the Mode 2 values of the issue table are pinned as
## the domain BA data; a duplicate id in from_definitions is skipped and reported in get_skipped
## (as ItemCatalog does); the variant colours themselves are a look judgment (preview, AC 33) and
## are guarded by the snapshot test, so only count, alpha and uniqueness are checked here.

const Api := preload("res://tests/helpers/fish_api.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const MODE_2_FIELDS: PackedStringArray = [
	"temp_min_c",
	"temp_max_c",
	"ph_min",
	"ph_max",
	"min_group_size",
	"min_tank_litres",
	"bioload",
	"temperament",
	"diet",
	"light_preference",
	"needs_hiding_places",
	"incompatible_with",
]
const MODE_1_FIELDS: PackedStringArray = [
	"id",
	"name_key",
	"description_key",
	"scientific_name",
	"scene",
	"colour_variants",
	"adult_length_cm",
	"preferred_zone",
	"schooling",
	"swim_speed",
]
const ZONE_TOP := 1
const ZONE_MIDDLE := 2
const ZONE_BOTTOM := 3
const PEACEFUL := 1
const SEMI_AGGRESSIVE := 2
const LIGHT_LOW := 1
const LIGHT_MODERATE := 2
## Species id to [zone, schooling, swim_speed].
const MODE_1: Dictionary[StringName, Array] = {
	&"neon_tetra": [ZONE_MIDDLE, true, 1.3],
	&"angelfish": [ZONE_MIDDLE, false, 0.5],
	&"bronze_corydoras": [ZONE_BOTTOM, true, 0.8],
	&"guppy": [ZONE_TOP, false, 1.0],
	&"betta": [ZONE_MIDDLE, false, 0.7],
	&"discus": [ZONE_MIDDLE, false, 0.5],
	&"kuhli_loach": [ZONE_BOTTOM, true, 0.7],
	&"zebra_danio": [ZONE_TOP, false, 1.4],
	&"harlequin_rasbora": [ZONE_MIDDLE, true, 1.0],
	&"rummy_nose_tetra": [ZONE_MIDDLE, true, 1.2],
	&"cherry_barb": [ZONE_MIDDLE, false, 0.9],
	&"platy": [ZONE_MIDDLE, false, 0.9],
	&"honey_gourami": [ZONE_TOP, false, 0.7],
	&"otocinclus": [ZONE_BOTTOM, true, 1.05],
	&"goldfish": [ZONE_MIDDLE, false, 0.65],
}
## Species id to [temp_min, temp_max, ph_min, ph_max, group, litres, bioload, temperament, light,
## hiding places, incompatible_with].
const MODE_2: Dictionary[StringName, Array] = {
	&"neon_tetra":
	[20.0, 26.0, 5.5, 7.5, 6, 40, 0.2, PEACEFUL, LIGHT_LOW, false, [&"angelfish", &"goldfish"]],
	&"angelfish":
	[
		24.0,
		30.0,
		6.0,
		7.5,
		1,
		150,
		2.5,
		SEMI_AGGRESSIVE,
		LIGHT_MODERATE,
		true,
		[&"neon_tetra", &"guppy", &"zebra_danio", &"otocinclus"]
	],
	&"bronze_corydoras": [22.0, 26.0, 6.0, 8.0, 6, 72, 1.0, PEACEFUL, LIGHT_MODERATE, true, []],
	&"guppy":
	[
		22.0,
		28.0,
		7.0,
		8.0,
		3,
		40,
		0.3,
		PEACEFUL,
		LIGHT_MODERATE,
		false,
		[&"angelfish", &"betta", &"goldfish"]
	],
	&"betta":
	[
		24.0,
		30.0,
		6.0,
		8.0,
		1,
		41,
		0.7,
		SEMI_AGGRESSIVE,
		LIGHT_LOW,
		true,
		[&"guppy", &"zebra_danio"]
	],
	&"discus": [26.0, 30.0, 5.0, 7.0, 5, 250, 4.0, PEACEFUL, LIGHT_LOW, true, []],
	&"kuhli_loach": [24.0, 28.0, 5.5, 7.0, 5, 60, 0.5, PEACEFUL, LIGHT_LOW, true, []],
	&"zebra_danio":
	[
		18.0,
		25.0,
		6.0,
		8.0,
		6,
		54,
		0.4,
		PEACEFUL,
		LIGHT_MODERATE,
		false,
		[&"angelfish", &"betta", &"honey_gourami"]
	],
	&"harlequin_rasbora": [22.0, 27.0, 5.5, 7.0, 8, 54, 0.5, PEACEFUL, LIGHT_LOW, false, []],
	&"rummy_nose_tetra": [24.0, 28.0, 5.5, 7.0, 8, 60, 0.4, PEACEFUL, LIGHT_LOW, false, []],
	&"cherry_barb": [23.0, 27.0, 6.0, 7.5, 6, 54, 0.3, PEACEFUL, LIGHT_LOW, true, []],
	&"platy": [20.0, 26.0, 7.0, 8.0, 3, 54, 0.5, PEACEFUL, LIGHT_MODERATE, false, []],
	&"honey_gourami":
	[22.0, 28.0, 6.0, 7.5, 2, 54, 0.6, PEACEFUL, LIGHT_LOW, true, [&"zebra_danio"]],
	&"otocinclus":
	[21.0, 26.0, 6.0, 7.5, 6, 54, 0.2, PEACEFUL, LIGHT_MODERATE, true, [&"angelfish", &"goldfish"]],
	&"goldfish":
	[
		16.0,
		22.0,
		6.5,
		7.5,
		2,
		150,
		4.5,
		PEACEFUL,
		LIGHT_MODERATE,
		false,
		[&"neon_tetra", &"guppy", &"otocinclus"]
	],
}
const DIETS: Dictionary[StringName, Array] = {
	&"neon_tetra": [&"flakes", &"pellets", &"live"],
	&"angelfish": [&"flakes", &"pellets", &"live", &"frozen"],
	&"bronze_corydoras": [&"sinking_pellets", &"live", &"frozen"],
	&"guppy": [&"flakes", &"pellets", &"live", &"frozen", &"vegetable"],
	&"betta": [&"pellets", &"live", &"frozen", &"flakes"],
	&"discus": [&"pellets", &"frozen", &"live", &"flakes"],
	&"kuhli_loach": [&"sinking_pellets", &"live", &"frozen"],
	&"zebra_danio": [&"flakes", &"pellets", &"live", &"frozen"],
	&"harlequin_rasbora": [&"flakes", &"pellets", &"live", &"frozen"],
	&"rummy_nose_tetra": [&"flakes", &"pellets", &"live", &"frozen"],
	&"cherry_barb": [&"flakes", &"pellets", &"live", &"frozen", &"vegetable"],
	&"platy": [&"flakes", &"pellets", &"live", &"frozen", &"vegetable"],
	&"honey_gourami": [&"flakes", &"live", &"frozen"],
	&"otocinclus": [&"algae", &"vegetable", &"sinking_pellets"],
	&"goldfish": [&"flakes", &"pellets", &"sinking_pellets", &"frozen", &"vegetable"],
}
## AC 33 and #179 AC 1: the variant count per species (the order is the saved index).
const VARIANT_COUNTS: Dictionary[StringName, int] = {
	&"neon_tetra": 2,
	&"angelfish": 3,
	&"bronze_corydoras": 2,
	&"guppy": 3,
	&"betta": 3,
	&"discus": 3,
	&"kuhli_loach": 3,
	&"zebra_danio": 3,
	&"harlequin_rasbora": 3,
	&"rummy_nose_tetra": 3,
	&"cherry_barb": 3,
	&"platy": 3,
	&"honey_gourami": 3,
	&"otocinclus": 3,
	&"goldfish": 3,
}

## The develop (67c1115) incompatible_with of the two earlier species that #180 appends to.
const DEVELOP_BETTA: Array = [&"guppy"]
const DEVELOP_ANGEL: Array = [&"neon_tetra", &"guppy"]
## AC 23: shoaler id to [group_style, minimum min_group_size]. FishSpecies.GroupStyle: TIGHT_SCHOOL
## 2 and LOOSE_GROUP 3 (the issue table).
const SHOALERS: Dictionary[StringName, Array] = {
	&"zebra_danio": [3, 6],
	&"harlequin_rasbora": [2, 8],
	&"rummy_nose_tetra": [2, 8],
	&"cherry_barb": [3, 6],
}


func _have_catalog() -> bool:
	var is_ready: bool = (
		Api.script_of(Api.CATALOG_PATH) != null and Api.script_of(Api.SPECIES_PATH) != null
	)
	(
		assert_bool(is_ready)
		. override_failure_message("FishSpecies and FishCatalog scripts are missing")
		. is_true()
	)
	return is_ready and Api.shipped() != null


func _species_or_fail(id: StringName) -> Resource:
	var species: Resource = Api.species(id)
	assert_object(species).override_failure_message("no species %s" % id).is_not_null()
	return species


## Failures of the Mode 2 rules of AC 2 for one definition (empty when it passes).
func _mode2_failures(definition: Resource) -> PackedStringArray:
	var failures: PackedStringArray = PackedStringArray()
	if int(definition.get("temperament")) == 0:
		failures.append("temperament is UNSET")
	if int(definition.get("light_preference")) == 0:
		failures.append("light_preference is UNSET")
	if float(definition.get("temp_min_c")) >= float(definition.get("temp_max_c")):
		failures.append("temp_min_c is not below temp_max_c")
	if float(definition.get("ph_min")) >= float(definition.get("ph_max")):
		failures.append("ph_min is not below ph_max")
	if int(definition.get("min_group_size")) < 1:
		failures.append("min_group_size is below 1")
	if int(definition.get("min_tank_litres")) <= 0:
		failures.append("min_tank_litres is not above 0")
	if float(definition.get("bioload")) <= 0.0:
		failures.append("bioload is not above 0")
	if (definition.get("diet") as Array).is_empty():
		failures.append("diet is empty")
	return failures


# --- AC 1 ---


func test_ac01_the_value_tables_have_exactly_the_rows_of_the_species_table() -> void:
	for keys: Array in [MODE_1.keys(), MODE_2.keys(), DIETS.keys(), VARIANT_COUNTS.keys()]:
		assert_str(Table.guard_failures(keys)).is_empty()


func test_ac01_catalog_has_exactly_the_fifteen_species() -> void:
	if not _have_catalog():
		return
	var ids: Array = Api.shipped().call("get_ids")
	var names: Array[String] = []
	for id: Variant in ids:
		names.append(String(id))
	names.sort()
	(
		assert_array(names)
		. is_equal(
			[
				"angelfish",
				"betta",
				"bronze_corydoras",
				"cherry_barb",
				"discus",
				"goldfish",
				"guppy",
				"harlequin_rasbora",
				"honey_gourami",
				"kuhli_loach",
				"neon_tetra",
				"otocinclus",
				"platy",
				"rummy_nose_tetra",
				"zebra_danio",
			]
		)
	)
	var skipped: Array = Api.shipped().call("get_skipped")
	assert_int(skipped.size()).is_equal(0)


func test_ac01_every_species_has_its_keys_name_scene_and_positive_numbers() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var species: Resource = _species_or_fail(id)
		if species == null:
			continue
		assert_str(str(species.get("id"))).is_equal(str(id))
		assert_str(species.get("name_key")).is_equal("fish.%s.name" % id)
		assert_str(species.get("description_key")).is_equal("fish.%s.description" % id)
		assert_str(species.get("scientific_name")).is_not_empty()
		assert_object(species.get("scene")).is_not_null()
		assert_float(species.get("adult_length_cm")).is_greater(0.0)
		assert_float(species.get("swim_speed")).is_greater(0.0)


func test_ac01_adult_lengths_zones_and_swim_speeds_are_the_issue_values() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var species: Resource = _species_or_fail(id)
		if species == null:
			continue
		var expected: Array = MODE_1[id]
		assert_int(species.get("preferred_zone")).is_equal(expected[0])
		assert_bool(species.get("schooling")).is_equal(expected[1])
		assert_float(species.get("swim_speed")).is_equal_approx(expected[2], 1e-6)
	for id: StringName in Api.IDS:
		var top_m_s: float = (
			float(Api.field(id, "swim_speed", 0.0))
			* 3.0
			* float(Api.field(id, "adult_length_cm", 0.0))
			/ 100.0
		)
		(
			assert_float(top_m_s)
			. override_failure_message(
				(
					"%s: swim_speed x 3 x SL is %.4f m/s, below the 0.098 m/s recovery rule"
					% [id, top_m_s]
				)
			)
			. is_greater_equal(0.098)
		)
		(
			assert_float(Api.field(id, "adult_length_cm", -1.0))
			. override_failure_message("%s: adult_length_cm is not the table value" % id)
			. is_equal_approx(Table.adult_cm(id), 1e-6)
		)


func test_ac01_scientific_names_are_the_latin_binomials() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		(
			assert_str(Api.field(id, "scientific_name", ""))
			. override_failure_message("%s: scientific_name is not %s" % [id, Table.latin(id)])
			. is_equal(Table.latin(id))
		)


func test_ac01_variants_are_opaque_and_distinct_within_a_species() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var variants: Array = Api.field(id, "colour_variants", [])
		assert_int(variants.size()).is_greater_equal(1)
		var seen: Dictionary = {}
		for index: int in variants.size():
			var colour: Color = variants[index]
			(
				assert_float(colour.a)
				. override_failure_message("%s variant %d: alpha is not 1.0" % [id, index])
				. is_equal(1.0)
			)
			var key: int = colour.to_rgba32()
			(
				assert_bool(seen.has(key))
				. override_failure_message("%s variant %d repeats an earlier colour" % [id, index])
				. is_false()
			)
			seen[key] = true


func test_ac01_every_species_uses_its_wrapper_scene_and_has_an_adult_length_above_zero() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var species: Resource = _species_or_fail(id)
		if species == null:
			continue
		var scene: PackedScene = species.get("scene") as PackedScene
		assert_object(scene).override_failure_message("%s has no scene" % id).is_not_null()
		if scene != null:
			assert_str(scene.resource_path).is_equal("res://assets/fish/scenes/%s.tscn" % id)


## The AC 1 rules for one definition: every failure starts with the id of the species.
func _ac01_failures(definition: Resource) -> PackedStringArray:
	var id: String = str(definition.get("id"))
	var failures: PackedStringArray = PackedStringArray()
	if str(definition.get("scientific_name")).is_empty():
		failures.append("%s: scientific_name is empty" % id)
	if definition.get("scene") == null:
		failures.append("%s: scene is null" % id)
	if str(definition.get("name_key")) != "fish.%s.name" % id:
		failures.append("%s: name_key is not fish.%s.name" % [id, id])
	if str(definition.get("description_key")) != "fish.%s.description" % id:
		failures.append("%s: description_key is not fish.%s.description" % [id, id])
	if float(definition.get("adult_length_cm")) <= 0.0:
		failures.append("%s: adult_length_cm is not above 0" % id)
	if float(definition.get("swim_speed")) <= 0.0:
		failures.append("%s: swim_speed is not above 0" % id)
	if int(definition.get("preferred_zone")) == 0:
		failures.append("%s: preferred_zone is UNSET" % id)
	if str(id) != str(id).to_lower() or str(id).contains(" ") or str(id).contains("-"):
		failures.append("%s: the id is not lower-case snake case" % id)
	return failures


func test_ac01_every_species_passes_the_ac01_rules() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var species: Resource = _species_or_fail(id)
		if species != null:
			assert_str("\n".join(_ac01_failures(species))).is_empty()


func test_ac01_edge_an_empty_latin_name_or_a_null_scene_fails_and_names_the_species() -> void:
	if not _have_catalog():
		return
	var empty_name: Resource = Api.variant_of(&"guppy", {"scientific_name": ""})
	var no_scene: Resource = Api.variant_of(&"betta", {"scene": null})
	if empty_name == null or no_scene == null:
		assert_bool(false).override_failure_message("no guppy or betta to copy").is_true()
		return
	assert_str("\n".join(_ac01_failures(empty_name))).contains("guppy")
	assert_str("\n".join(_ac01_failures(no_scene))).contains("betta")


func test_ac01_edge_a_duplicate_id_is_skipped_and_reported_by_name() -> void:
	if not _have_catalog():
		return
	var twin: Resource = Api.variant_of(&"discus", {})
	var catalog: RefCounted = Api.catalog_from([Api.species(&"discus"), twin])
	assert_object(catalog).is_not_null()
	if catalog != null:
		var skipped: Array = catalog.call("get_skipped")
		assert_int(skipped.size()).is_equal(1)
		assert_str(str(skipped[0])).contains("discus")


# --- AC 33 ---


func test_ac33_variant_counts_follow_the_issue_order_neon_2_angelfish_3_corydoras_2() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var variants: Array = Api.field(id, "colour_variants", [])
		(
			assert_int(variants.size())
			. override_failure_message(
				"%s has %d variants, expected %d" % [id, variants.size(), VARIANT_COUNTS[id]]
			)
			. is_equal(VARIANT_COUNTS[id])
		)


# --- AC 2 ---


func test_ac02_every_mode_2_field_is_filled_and_in_range() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var species: Resource = _species_or_fail(id)
		if species == null:
			continue
		(
			assert_str("\n".join(_mode2_failures(species)))
			. override_failure_message("%s breaks a Mode 2 rule" % id)
			. is_empty()
		)


func test_ac02_mode_2_values_are_the_domain_ba_data() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		var species: Resource = _species_or_fail(id)
		if species == null:
			continue
		var values: Array = MODE_2[id]
		assert_float(species.get("temp_min_c")).is_equal_approx(values[0], 1e-6)
		assert_float(species.get("temp_max_c")).is_equal_approx(values[1], 1e-6)
		assert_float(species.get("ph_min")).is_equal_approx(values[2], 1e-6)
		assert_float(species.get("ph_max")).is_equal_approx(values[3], 1e-6)
		assert_int(species.get("min_group_size")).is_equal(values[4])
		assert_int(species.get("min_tank_litres")).is_equal(values[5])
		assert_float(species.get("bioload")).is_equal_approx(values[6], 1e-6)
		assert_int(species.get("temperament")).is_equal(values[7])
		assert_int(species.get("light_preference")).is_equal(values[8])
		assert_bool(species.get("needs_hiding_places")).is_equal(values[9])
		assert_array(Array(species.get("incompatible_with"))).is_equal(values[10])
		assert_array(Array(species.get("diet"))).is_equal(DIETS[id])


func test_ac02_bioload_keeps_the_order_neon_below_corydoras_below_angelfish() -> void:
	if not _have_catalog():
		return
	var neon: float = Api.field(&"neon_tetra", "bioload", -1.0)
	var cory: float = Api.field(&"bronze_corydoras", "bioload", -1.0)
	var angel: float = Api.field(&"angelfish", "bioload", -1.0)
	assert_bool(neon > 0.0 and neon < cory and cory < angel).is_true()


func test_ac02_no_field_is_dropped_or_renamed() -> void:
	var species: Resource = Api.new_species()
	assert_object(species).override_failure_message("FishSpecies is missing").is_not_null()
	if species == null:
		return
	var names: PackedStringArray = PackedStringArray()
	for entry: Dictionary in species.get_property_list():
		names.append(str(entry["name"]))
	for field: String in MODE_2_FIELDS + MODE_1_FIELDS:
		(
			assert_bool(names.has(field))
			. override_failure_message("FishSpecies has no field %s" % field)
			. is_true()
		)


func test_ac02_enums_start_with_unset_zero_and_fields_default_to_empty() -> void:
	var script: GDScript = Api.script_of(Api.SPECIES_PATH)
	assert_object(script).override_failure_message("FishSpecies is missing").is_not_null()
	if script == null:
		return
	var constants: Dictionary = script.get_script_constant_map()
	for enum_name: String in ["Zone", "Temperament", "Light"]:
		var present: bool = constants.has(enum_name)
		assert_bool(present).override_failure_message("enum %s is missing" % enum_name).is_true()
		if present:
			assert_int((constants[enum_name] as Dictionary).get("UNSET", -1)).is_equal(0)
	if constants.has("Zone"):
		assert_dict(constants["Zone"]).is_equal({"UNSET": 0, "TOP": 1, "MIDDLE": 2, "BOTTOM": 3})
	var empty: Resource = Api.new_species()
	assert_int(empty.get("preferred_zone")).is_equal(0)
	assert_int(empty.get("temperament")).is_equal(0)
	assert_int(empty.get("light_preference")).is_equal(0)
	assert_float(empty.get("adult_length_cm")).is_equal(0.0)
	assert_str(empty.get("scientific_name")).is_empty()


func test_ac02_edge_a_species_with_an_unset_enum_or_inverted_temperature_fails() -> void:
	var species: Resource = Api.new_species()
	assert_object(species).override_failure_message("FishSpecies is missing").is_not_null()
	if species == null:
		return
	species.set("temp_min_c", 20.0)
	species.set("temp_max_c", 26.0)
	species.set("ph_min", 6.0)
	species.set("ph_max", 7.0)
	species.set("min_group_size", 1)
	species.set("min_tank_litres", 10)
	species.set("bioload", 1.0)
	var diet: Array[StringName] = [&"flakes"]
	species.set("diet", diet)
	species.set("temperament", PEACEFUL)
	species.set("light_preference", LIGHT_LOW)
	assert_int(_mode2_failures(species).size()).is_equal(0)
	species.set("temperament", 0)
	assert_int(_mode2_failures(species).size()).is_equal(1)
	species.set("temperament", PEACEFUL)
	species.set("temp_min_c", 30.0)
	assert_int(_mode2_failures(species).size()).is_equal(1)


# --- catalog API ---


func test_catalog_api_get_definition_and_get_ids_work_on_a_copy_of_the_ids() -> void:
	if not _have_catalog():
		return
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog.call("get_definition", &"no_such_fish")).is_null()
	var ids: Array = catalog.call("get_ids")
	ids.clear()
	assert_int((catalog.call("get_ids") as Array).size()).is_equal(Api.IDS.size())


func test_catalog_api_from_definitions_skips_a_duplicate_id_and_reports_it() -> void:
	if not _have_catalog():
		return
	var neon: Resource = Api.species(&"neon_tetra")
	var angel: Resource = Api.species(&"angelfish")
	var copy: Resource = Api.variant_of(&"neon_tetra", {})
	var catalog: RefCounted = Api.catalog_from([neon, angel, copy])
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	assert_int((catalog.call("get_ids") as Array).size()).is_equal(2)
	assert_int((catalog.call("get_skipped") as Array).size()).is_equal(1)


# --- #180 AC 4 and AC 23 ---


## "" when `appended` is `develop` plus ids at the end only (AC 4); else a message naming the file
## and the field.
func _append_failure(id: StringName, develop: Array, appended: Array) -> String:
	var where: String = "game/catalog/fish/%s.tres incompatible_with" % id
	if appended.size() < develop.size():
		return "%s: an entry was removed" % where
	for index: int in develop.size():
		if appended[index] != develop[index]:
			return "%s: entry %d was changed or reordered" % [where, index]
	for index: int in range(develop.size(), appended.size()):
		if appended[index] == id:
			return "%s: the species names itself" % where
	return ""


func test_180_ac04_edge_a_bad_list_fails_and_names_the_file() -> void:
	var removed: String = _append_failure(&"betta", DEVELOP_BETTA, [])
	assert_str(removed).contains("betta.tres").contains("incompatible_with")
	var reordered: String = _append_failure(&"angelfish", DEVELOP_ANGEL, [&"guppy", &"neon_tetra"])
	assert_str(reordered).contains("angelfish.tres").contains("reordered")
	var changed: String = _append_failure(&"betta", DEVELOP_BETTA, [&"neon_tetra", &"zebra_danio"])
	assert_str(changed).is_not_empty()
	var self_name: String = _append_failure(&"betta", DEVELOP_BETTA, [&"guppy", &"betta"])
	assert_str(self_name).contains("names itself")
	assert_str(_append_failure(&"betta", DEVELOP_BETTA, [&"guppy", &"zebra_danio"])).is_empty()


func test_180_ac04_every_species_incompatible_with_is_the_pinned_list() -> void:
	if not _have_catalog():
		return
	for id: StringName in Api.IDS:
		(
			assert_array(Array(Api.field(id, "incompatible_with", [])))
			. override_failure_message("%s: incompatible_with is not the pinned list" % id)
			. is_equal(MODE_2[id][10])
		)


func test_180_ac23_every_shoaler_has_its_group_style_and_a_large_enough_group_minimum() -> void:
	if not _have_catalog():
		return
	for id: StringName in SHOALERS:
		var wanted: Array = SHOALERS[id]
		(
			assert_int(Api.field(id, "group_style", 0))
			. override_failure_message("%s: group_style is not %d" % [id, wanted[0]])
			. is_equal(wanted[0])
		)
		(
			assert_int(Api.field(id, "min_group_size", 0))
			. override_failure_message("%s: min_group_size is below %d" % [id, wanted[1]])
			. is_greater_equal(wanted[1])
		)
		var tight: bool = wanted[0] == 2
		(
			assert_bool(Api.field(id, "schooling", not tight))
			. override_failure_message("%s: schooling is not exactly TIGHT_SCHOOL" % id)
			. is_equal(tight)
		)


func test_180_ac23_edge_a_shoaler_with_min_group_size_1_fails() -> void:
	var minimum: int = int(SHOALERS[&"cherry_barb"][1])
	for size: int in [1, 3, 5]:
		assert_bool(size >= minimum).is_false()
	assert_bool(6 >= minimum).is_true()


# --- #181 AC 22: exactly 15 species ---


## "" when the catalog holds exactly the 15 species of the issue, else a message.
func _fifteen_failure(catalog: RefCounted) -> String:
	var found: Array[String] = []
	for id: Variant in catalog.call("get_ids"):
		found.append(String(id))
	found.sort()
	var wanted: Array[String] = []
	for id: StringName in Api.IDS:
		wanted.append(String(id))
	wanted.sort()
	if found.size() != 15:
		return "the catalog holds %d species, not 15" % found.size()
	if found != wanted:
		return "the catalog ids differ from the 15 of the issue: %s" % [found]
	return ""


func test_181_ac22_the_catalog_holds_the_15_ids_of_the_issue_once_each() -> void:
	if not _have_catalog():
		return
	assert_int(Api.IDS.size()).is_equal(15)
	assert_str(_fifteen_failure(Api.shipped())).is_empty()
	var expected: Array[StringName] = [
		&"neon_tetra",
		&"angelfish",
		&"bronze_corydoras",
		&"guppy",
		&"betta",
		&"discus",
		&"kuhli_loach",
		&"zebra_danio",
		&"harlequin_rasbora",
		&"rummy_nose_tetra",
		&"cherry_barb",
		&"platy",
		&"honey_gourami",
		&"otocinclus",
		&"goldfish",
	]
	assert_array(Api.IDS).is_equal(expected)


func test_181_ac22_edge_a_catalog_of_14_or_16_species_fails() -> void:
	if not _have_catalog():
		return
	var all: Array = []
	for id: StringName in Api.IDS:
		all.append(Api.species(id))
	var fourteen: Array = all.duplicate()
	fourteen.pop_back()
	var short_catalog: RefCounted = Api.catalog_from(fourteen)
	assert_object(short_catalog).is_not_null()
	if short_catalog != null:
		assert_str(_fifteen_failure(short_catalog)).contains("14")
	var sixteen: Array = all.duplicate()
	sixteen.append(Api.variant_of(&"goldfish", {"id": &"extra_fish"}))
	var long_catalog: RefCounted = Api.catalog_from(sixteen)
	assert_object(long_catalog).is_not_null()
	if long_catalog != null:
		assert_str(_fifteen_failure(long_catalog)).contains("16")


func test_181_ac01_the_four_new_species_have_their_issue_keys_and_scenes() -> void:
	if not _have_catalog():
		return
	for id: StringName in Table.BATCH3:
		var species: Resource = _species_or_fail(id)
		if species == null:
			continue
		assert_str(species.get("name_key")).is_equal("fish.%s.name" % id)
		assert_str(species.get("description_key")).is_equal("fish.%s.description" % id)
		assert_int(species.get("preferred_zone")).is_not_equal(0)
		assert_int(species.get("group_style")).is_not_equal(0)
		(
			assert_bool(species.get("scene") != null)
			. override_failure_message("%s: scene is null" % id)
			. is_true()
		)


func test_181_ac01_the_ids_of_all_earlier_species_are_unchanged() -> void:
	if not _have_catalog():
		return
	for id: StringName in Table.EARLIER + Table.BATCH1 + Table.BATCH2:
		assert_object(Api.species(id)).override_failure_message("%s is gone" % id).is_not_null()


func test_181_ac01_the_otocinclus_latin_name_is_the_one_constant_of_the_table() -> void:
	if not _have_catalog():
		return
	assert_str(Table.latin(Api.OTO)).is_equal(Table.OTO_LATIN)
	assert_str(Api.field(Api.OTO, "scientific_name", "")).is_equal(Table.OTO_LATIN)


# --- #181 AC 28: the goldfish is the coldwater species, Mode 2 data only ---


func test_181_ac28_the_goldfish_mode_2_values_are_the_decided_ones() -> void:
	if not _have_catalog():
		return
	assert_float(Api.field(Api.GOLDFISH, "temp_min_c", -1.0)).is_equal(16.0)
	assert_float(Api.field(Api.GOLDFISH, "temp_max_c", -1.0)).is_equal(22.0)
	assert_int(Api.field(Api.GOLDFISH, "min_tank_litres", -1)).is_equal(150)
	assert_float(Api.field(Api.GOLDFISH, "bioload", -1.0)).is_equal(4.5)
	assert_array(Array(Api.field(Api.GOLDFISH, "incompatible_with", []))).is_equal(
		[&"neon_tetra", &"guppy", &"otocinclus"]
	)


func test_181_ac28_the_goldfish_has_the_lowest_temp_min_and_a_max_below_the_warm_species() -> void:
	if not _have_catalog():
		return
	var minimum: float = Api.field(Api.GOLDFISH, "temp_min_c", 99.0)
	for id: StringName in Api.IDS:
		if id == Api.GOLDFISH:
			continue
		(
			assert_float(Api.field(id, "temp_min_c", -99.0))
			. override_failure_message("%s: temp_min_c is not above the goldfish" % id)
			. is_greater(minimum)
		)
	var maximum: float = Api.field(Api.GOLDFISH, "temp_max_c", 99.0)
	for id: StringName in [Api.DISCUS, Api.BETTA, Api.ANGEL]:
		(
			assert_float(maximum)
			. override_failure_message("goldfish temp_max_c is not below the temp_min_c of %s" % id)
			. is_less(float(Api.field(id, "temp_min_c", -99.0)))
		)


func test_181_ac28_the_goldfish_has_the_highest_bioload_of_the_catalog() -> void:
	if not _have_catalog():
		return
	var goldfish: float = Api.field(Api.GOLDFISH, "bioload", -1.0)
	for id: StringName in Api.IDS:
		if id != Api.GOLDFISH:
			assert_float(Api.field(id, "bioload", 99.0)).is_less(goldfish)


## "" when a goldfish definition is the coldwater one of AC 28, else a message that names it.
func _coldwater_failure(definition: Resource) -> String:
	var id: String = str(definition.get("id"))
	if id != "goldfish":
		return ""
	var minimum: float = float(definition.get("temp_min_c"))
	if minimum > 20.0:
		return "%s: temp_min_c %s is a tropical value, not 16" % [id, minimum]
	if (
		not is_equal_approx(minimum, 16.0)
		or not is_equal_approx(float(definition.get("temp_max_c")), 22.0)
	):
		return "%s: the temperature range is not 16 to 22" % id
	return ""


func test_181_ac28_edge_a_goldfish_with_a_tropical_temp_min_fails_and_names_the_species() -> void:
	if not _have_catalog():
		return
	var tropical: Resource = Api.variant_of(Api.GOLDFISH, {"temp_min_c": 24.0, "temp_max_c": 28.0})
	assert_object(tropical).is_not_null()
	if tropical == null:
		return
	var catalog: RefCounted = Api.catalog_from([tropical])
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	var definition: Resource = catalog.call("get_definition", Api.GOLDFISH)
	assert_str(_coldwater_failure(definition)).contains("goldfish")
	assert_str(_coldwater_failure(Api.species(Api.GOLDFISH))).is_empty()
