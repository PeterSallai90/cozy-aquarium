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
	"item_over_margin_ratio",
	"item_route_margin_ratio",
	"item_route_reach_bl",
	"item_route_max_ratio",
	"item_route_max_nodes",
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
	for id: StringName in FishApi.IDS:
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
