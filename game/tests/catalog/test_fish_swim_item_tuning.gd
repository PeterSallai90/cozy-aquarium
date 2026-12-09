extends GdUnitTestSuite
## #168 new FishSwimTuning values (owner: developer; BA decisions Q8 and on #170, plan section 3,
## ADR 0015 rule 4): every avoidance number is a FishSwimTuning property written into
## fish_swim_tuning.tres, never a literal in the steering code: the horizontal avoidance radius
## ratio 0.25 (angelfish 0.18 per species), the vertical ratio 0.3 with the tall-bodied angelfish at
## 0.5 as a per-species entry, the reach, the repulsion, go-around weights, the tight-tier
## margin, the recovery search distance and the number of target tries. The values in FIXED are
## pinned (BA decisions, ADR 0016 Amendment 1 and the open-gap numbers of Amendment 3); the others
## are starting values of the plan. The climb and crossing properties are absent.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Catalog := preload("res://tests/helpers/fish_item_catalog.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")

## The values fixed by the BA decisions of #168, by ADR 0016 Amendment 1 and the open-gap numbers
## of Amendment 3, the over margin (review m2) and the four route values of Amendment 4;
## the others are starting values of the plan.
const FIXED: PackedStringArray = [
	"item_radius_ratio",
	"item_vertical_radius_ratio",
	"recovery_search_m",
	"item_gate_ratio",
	"item_creep_fraction",
	"item_creep_zone_factor",
	"item_push_cap",
	"item_face_push_reach",
	"item_touch_m",
	"item_escape_refresh_ratio",
	"item_escape_depth_ratio",
	"item_gap_axis_cos",
	"item_gap_centre_ratio",
	"item_route_margin_ratio",
	"item_route_reach_bl",
	"item_route_max_ratio",
	"item_route_max_nodes",
	"idle_pitch_flat_floor",
]


func _tuning() -> Resource:
	var found: Resource = Api.tuning()
	assert_object(found).override_failure_message("the tuning resource is missing").is_not_null()
	return found


func test_168_every_new_tuning_value_is_a_property_with_the_default_of_the_plan() -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	for field: String in ItemApi.TUNING_DEFAULTS:
		var value: float = ItemApi.tuning_number(tuning, field)
		assert_float(value).override_failure_message("no property %s" % field).is_not_equal(
			ItemApi.MISSING_NUMBER
		)
		if field in FIXED:
			assert_float(value).override_failure_message(field).is_equal_approx(
				ItemApi.TUNING_DEFAULTS[field], 1e-9
			)
		else:
			assert_float(value).override_failure_message(field).is_greater(0.0)


func test_168_the_angelfish_has_the_tall_body_vertical_ratio_of_0_5_and_the_others_use_0_3(
) -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var by_species: Variant = tuning.get("item_vertical_radius_ratio_by_species")
	(
		assert_bool(by_species is Dictionary)
		. override_failure_message("item_vertical_radius_ratio_by_species is missing")
		. is_true()
	)
	if not by_species is Dictionary:
		return
	assert_float(ItemApi.vertical_ratio(tuning, FishApi.ANGEL)).is_equal_approx(0.5, 1e-9)
	assert_float(ItemApi.vertical_ratio(tuning, FishApi.NEON)).is_equal_approx(0.3, 1e-9)
	assert_float(ItemApi.vertical_ratio(tuning, FishApi.CORY)).is_equal_approx(0.3, 1e-9)


func test_168_the_radii_are_the_ratios_times_the_adult_length_without_a_new_species_field() -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var species_fields: PackedStringArray = PackedStringArray()
	for entry: Dictionary in FishApi.species(FishApi.NEON).get_property_list():
		species_fields.append(String(entry["name"]))
	for field: String in species_fields:
		(
			assert_bool(field.contains("avoid") or field.contains("item_radius"))
			. override_failure_message("FishSpecies must not get a new avoidance field: %s" % field)
			. is_false()
		)
	(
		assert_float(ItemApi.tuning_number(tuning, "item_radius_ratio"))
		. override_failure_message("item_radius_ratio is missing")
		. is_greater(0.0)
	)
	(
		assert_float(ItemApi.vertical_ratio(tuning, FishApi.ANGEL))
		. override_failure_message("the vertical ratio is missing")
		. is_greater(0.0)
	)
	var probe: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, 0.0, 0.0)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var member: Rig.Member = probe.members[0]
	assert_float(ItemRig.radius_h(member)).is_equal_approx(
		ItemApi.ANGEL_HORIZONTAL_RATIO * member.length_m, 1e-9
	)
	assert_float(ItemRig.radius_v(member)).is_equal_approx(0.5 * member.length_m, 1e-9)


func test_168_the_steering_params_carry_the_two_radii_of_the_species() -> void:
	var problem: String = Catalog.enumeration_problem()
	assert_str(problem).override_failure_message(problem).is_empty()
	for id: StringName in Catalog.species_ids():
		var member: Rig.Member = Rig.member_of(id, Rig.uids(1)[0])
		if member == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var horizontal: Variant = member.params.get("item_radius_m")
		var vertical: Variant = member.params.get("item_radius_v_m")
		(
			assert_bool(horizontal != null and vertical != null)
			. override_failure_message("FishSwimParams has no item_radius_m or item_radius_v_m")
			. is_true()
		)
		if horizontal == null or vertical == null:
			return
		(
			assert_float(float(horizontal))
			. override_failure_message("%s horizontal" % id)
			. is_equal_approx(ItemRig.radius_h(member), 1e-9)
		)
		assert_float(float(vertical)).override_failure_message("%s vertical" % id).is_equal_approx(
			ItemRig.radius_v(member), 1e-9
		)


func test_168_the_angelfish_has_the_horizontal_ratio_of_0_18_and_the_others_use_0_25() -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var by_species: Variant = tuning.get("item_horizontal_radius_ratio_by_species")
	(
		assert_bool(by_species is Dictionary)
		. override_failure_message("item_horizontal_radius_ratio_by_species is missing")
		. is_true()
	)
	if not by_species is Dictionary:
		return
	assert_float(ItemApi.horizontal_ratio(tuning, FishApi.ANGEL)).is_equal_approx(0.18, 1e-9)
	assert_float(ItemApi.horizontal_ratio(tuning, FishApi.NEON)).is_equal_approx(0.25, 1e-9)
	assert_float(ItemApi.horizontal_ratio(tuning, FishApi.CORY)).is_equal_approx(0.25, 1e-9)


func test_168_the_climb_and_crossing_tuning_properties_are_absent() -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	for field: String in ItemApi.REMOVED_TUNING:
		(
			assert_float(ItemApi.tuning_number(tuning, field))
			. override_failure_message("%s must be gone (ADR 0016 Amendments 2 and 3)" % field)
			. is_equal(ItemApi.MISSING_NUMBER)
		)


## The two maps of the tuning resource by name; an empty dictionary when one is missing (a failure
## is asserted).
func _map(tuning: Resource, field: String) -> Dictionary:
	var value: Variant = tuning.get(field)
	(
		assert_bool(value is Dictionary)
		. override_failure_message("%s is missing or not a dictionary" % field)
		. is_true()
	)
	return value as Dictionary if value is Dictionary else {}


## Catalog-wide (owner decision 2026-12-09): every catalog species has an explicit entry in both
## ratio maps, read with has() and not through horizontal_ratio(), which falls back to the default
## ratio. A missing entry fails with the species id and the map.
func _every_species_has_an_entry(field: String) -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var problem: String = Catalog.enumeration_problem()
	assert_str(problem).override_failure_message(problem).is_empty()
	var map: Dictionary = _map(tuning, field)
	for id: StringName in Catalog.species_ids():
		(
			assert_bool(map.has(id))
			. override_failure_message("%s has no explicit entry in %s" % [id, field])
			. is_true()
		)


func test_168_every_catalog_species_has_an_explicit_horizontal_ratio_entry() -> void:
	_every_species_has_an_entry("item_horizontal_radius_ratio_by_species")


func test_168_every_catalog_species_has_an_explicit_vertical_ratio_entry() -> void:
	_every_species_has_an_entry("item_vertical_radius_ratio_by_species")


## The ratios are read from the resource, never repeated here: each is above 0 and at most 1.0.
func _every_ratio_is_in_range(field: String) -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var map: Dictionary = _map(tuning, field)
	for id: StringName in Catalog.species_ids():
		if not map.has(id):
			continue
		var ratio: float = float(map[id])
		(
			assert_float(ratio)
			. override_failure_message("%s in %s is %s, not above 0" % [id, field, ratio])
			. is_greater(0.0)
		)
		(
			assert_float(ratio)
			. override_failure_message("%s in %s is %s, above 1.0" % [id, field, ratio])
			. is_less_equal(1.0)
		)


func test_168_every_horizontal_ratio_is_above_0_and_at_most_1() -> void:
	_every_ratio_is_in_range("item_horizontal_radius_ratio_by_species")


func test_168_every_vertical_ratio_is_above_0_and_at_most_1() -> void:
	_every_ratio_is_in_range("item_vertical_radius_ratio_by_species")


## No stale entries: every key of both maps is a catalog species, so an entry lands in the same
## pull request as its species file.
func _no_stale_entry(field: String) -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var problem: String = Catalog.enumeration_problem()
	assert_str(problem).override_failure_message(problem).is_empty()
	var ids: Array[StringName] = Catalog.species_ids()
	var map: Dictionary = _map(tuning, field)
	for key: Variant in map:
		(
			assert_bool(StringName(str(key)) in ids)
			. override_failure_message(
				"%s has an entry for %s, which is not a catalog species" % [field, key]
			)
			. is_true()
		)


func test_168_the_horizontal_ratio_map_has_no_entry_for_an_id_outside_the_catalog() -> void:
	_no_stale_entry("item_horizontal_radius_ratio_by_species")


func test_168_the_vertical_ratio_map_has_no_entry_for_an_id_outside_the_catalog() -> void:
	_no_stale_entry("item_vertical_radius_ratio_by_species")


func test_168_the_three_reference_species_keep_their_values_as_explicit_entries() -> void:
	var tuning: Resource = _tuning()
	if tuning == null:
		return
	var horizontal: Dictionary = _map(tuning, "item_horizontal_radius_ratio_by_species")
	var vertical: Dictionary = _map(tuning, "item_vertical_radius_ratio_by_species")
	var expected_horizontal: Dictionary[StringName, float] = {
		FishApi.NEON: 0.25,
		FishApi.CORY: 0.25,
		FishApi.ANGEL: 0.18,
	}
	var expected_vertical: Dictionary[StringName, float] = {
		FishApi.NEON: 0.3,
		FishApi.CORY: 0.3,
		FishApi.ANGEL: 0.5,
	}
	for id: StringName in expected_horizontal:
		(
			assert_bool(horizontal.has(id) and vertical.has(id))
			. override_failure_message(
				"%s: the reference values must be explicit entries in both maps" % id
			)
			. is_true()
		)
		if horizontal.has(id):
			(
				assert_float(float(horizontal[id]))
				. override_failure_message("%s horizontal" % id)
				. is_equal_approx(expected_horizontal[id], 1e-9)
			)
		if vertical.has(id):
			(
				assert_float(float(vertical[id]))
				. override_failure_message("%s vertical" % id)
				. is_equal_approx(expected_vertical[id], 1e-9)
			)
