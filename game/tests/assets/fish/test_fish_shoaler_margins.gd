extends GdUnitTestSuite
## #180 AC 24 (owner: technical-artist for the art, developer runs last): the five shoalers (neon
## tetra, zebra danio, harlequin rasbora, rummy-nose tetra, cherry barb) can be told apart. Two
## species pass when the pair passes M2 or M3 (plan section 3, R12), measured on the committed
## files, not on the targets of the issue: - M1 (printed, never asserted): the size difference in cm
## (every pair is at least 0.2 cm). - M2: the measured body depth differs by at least 0.04 SL (the
## largest y extent of the body   over z-slices, eye vertices excluded: fish_feature_checks.gd
## body_depth on the committed model). - M3, any one of: the number of R runs on the stripe count
## line (PNG row 174, columns 0 to 127)   differs by at least 3; one species has a G region (at
## least 3 percent of the body texels) and   the other none (under 0.5 percent); the centroid of the
## G region (both have one) or of the R   region (both have one) differs by at least 0.15 of the
## body length. A failure names the pair and every margin value. Edge: two species with identical
## numbers fail.

const Api := preload("res://tests/helpers/fish_api.gd")
const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Feat := preload("res://tests/helpers/fish_feature_checks.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const DEPTH_MARGIN := 0.04
const RUNS_MARGIN := 3
const PRESENT := 0.03
const ABSENT := 0.005
const CENTROID_MARGIN := 0.15
const SIZE_MARGIN_CM := 0.2
const BASE: Dictionary = {
	"size_cm": 4.0,
	"depth": 0.25,
	"runs": 1,
	"g_coverage": 0.0,
	"r_coverage": 0.05,
	"g_centroid": -1.0,
	"r_centroid": 0.5,
}


## The numbers of one species that the margins compare.
static func _numbers(
	size_cm: float,
	depth: float,
	runs: int,
	g_coverage: float,
	r_coverage: float,
	g_centroid: float,
	r_centroid: float
) -> Dictionary:
	return {
		"size_cm": size_cm,
		"depth": depth,
		"runs": runs,
		"g_coverage": g_coverage,
		"r_coverage": r_coverage,
		"g_centroid": g_centroid,
		"r_centroid": r_centroid,
	}


## The measured numbers of a committed species; {} when its model or mask is missing.
func _measure(id: StringName) -> Dictionary:
	var model: Checks.FishModel = Checks.open(id)
	var mask: Image = Checks.load_mask(id)
	if not model.problem.is_empty() or mask == null:
		var cause: String = model.problem if not model.problem.is_empty() else "mask is missing"
		model.release()
		assert_bool(false).override_failure_message("%s: %s" % [id, cause]).is_true()
		return {}
	var geo: Feat.Geo = Feat.from_model(model, mask)
	var depth: float = Feat.body_depth(geo)
	model.release()
	return _numbers(
		Table.adult_cm(id),
		depth,
		Feat.row_run_count(mask),
		Feat.body_coverage(mask, Feat.CHANNEL_G),
		Feat.body_coverage(mask, Feat.CHANNEL_R),
		Feat.centroid(mask, Feat.CHANNEL_G),
		Feat.centroid(mask, Feat.CHANNEL_R)
	)


## The margins of a pair as a dictionary of values and pass flags.
static func margins(first: Dictionary, second: Dictionary) -> Dictionary:
	var size_gap: float = absf(float(first["size_cm"]) - float(second["size_cm"]))
	var depth_gap: float = absf(float(first["depth"]) - float(second["depth"]))
	var runs_gap: int = absi(int(first["runs"]) - int(second["runs"]))
	var g_a: float = float(first["g_coverage"])
	var g_b: float = float(second["g_coverage"])
	var g_presence: bool = (g_a >= PRESENT and g_b < ABSENT) or (g_b >= PRESENT and g_a < ABSENT)
	var g_gap: float = -1.0
	if g_a >= ABSENT and g_b >= ABSENT:
		g_gap = absf(float(first["g_centroid"]) - float(second["g_centroid"]))
	var r_gap: float = -1.0
	if float(first["r_coverage"]) >= ABSENT and float(second["r_coverage"]) >= ABSENT:
		r_gap = absf(float(first["r_centroid"]) - float(second["r_centroid"]))
	var m2: bool = depth_gap >= DEPTH_MARGIN - 1e-9
	var m3: bool = (
		runs_gap >= RUNS_MARGIN
		or g_presence
		or g_gap >= CENTROID_MARGIN - 1e-9
		or r_gap >= CENTROID_MARGIN - 1e-9
	)
	return {
		"m1_cm": size_gap,
		"m2_depth_gap": depth_gap,
		"m3_runs_gap": runs_gap,
		"m3_g_presence": g_presence,
		"m3_g_centroid_gap": g_gap,
		"m3_r_centroid_gap": r_gap,
		"m2": m2,
		"m3": m3,
		"told_apart": m2 or m3,
	}


static func describe(first_name: String, second_name: String, found: Dictionary) -> String:
	return (
		(
			"%s / %s: M1 %.2f cm (reported), M2 depth gap %.4f (need %.2f) %s, M3 runs gap %d (need %d),"
			+ " G presence %s, G centroid gap %.3f, R centroid gap %.3f (need %.2f) %s"
		)
		% [
			first_name,
			second_name,
			found["m1_cm"],
			found["m2_depth_gap"],
			DEPTH_MARGIN,
			"pass" if found["m2"] else "fail",
			found["m3_runs_gap"],
			RUNS_MARGIN,
			found["m3_g_presence"],
			found["m3_g_centroid_gap"],
			found["m3_r_centroid_gap"],
			CENTROID_MARGIN,
			"pass" if found["m3"] else "fail",
		]
	)


## "" when the pair is told apart, else the message that names the pair and every margin.
static func pair_failure(
	first_name: String, first: Dictionary, second_name: String, second: Dictionary
) -> String:
	var found: Dictionary = margins(first, second)
	if bool(found["told_apart"]):
		return ""
	return "not told apart: " + describe(first_name, second_name, found)


# --- the committed shoalers ---


func test_ac24_the_five_shoalers_are_in_the_table_in_the_order_of_the_issue() -> void:
	assert_array(Table.SHOALERS).is_equal([Api.NEON, Api.ZEBRA, Api.RASBORA, Api.RUMMY, Api.CHERRY])
	for id: StringName in Table.SHOALERS:
		assert_bool(Api.IDS.has(id)).override_failure_message("%s is not a species" % id).is_true()


func test_ac24_every_one_of_the_ten_pairs_is_told_apart_by_m2_or_m3() -> void:
	var measured: Dictionary = {}
	for id: StringName in Table.SHOALERS:
		measured[id] = _measure(id)
	var pairs: int = 0
	for first_index: int in Table.SHOALERS.size():
		for second_index: int in range(first_index + 1, Table.SHOALERS.size()):
			var first: StringName = Table.SHOALERS[first_index]
			var second: StringName = Table.SHOALERS[second_index]
			pairs += 1
			if (
				(measured[first] as Dictionary).is_empty()
				or (measured[second] as Dictionary).is_empty()
			):
				continue
			var found: Dictionary = margins(measured[first], measured[second])
			print("AC 24 ", describe(str(first), str(second), found))
			var message: String = pair_failure(
				str(first), measured[first], str(second), measured[second]
			)
			assert_str(message).override_failure_message(message).is_empty()
	assert_int(pairs).is_equal(10)


func test_ac24_m1_every_pair_differs_in_size_by_at_least_0_2_cm() -> void:
	# Reported, and the catalog sizes of the issue make it true for all ten pairs (the table is the
	# source of the sizes, the order test of AC 11 guards the models).
	for first_index: int in Table.SHOALERS.size():
		for second_index: int in range(first_index + 1, Table.SHOALERS.size()):
			var gap: float = absf(
				(
					Table.adult_cm(Table.SHOALERS[first_index])
					- Table.adult_cm(Table.SHOALERS[second_index])
				)
			)
			assert_float(gap).is_greater_equal(SIZE_MARGIN_CM - 1e-9)


func test_ac24_the_harlequin_rasbora_is_deeper_than_every_other_shoaler_by_the_m2_margin() -> void:
	var rasbora: Dictionary = _measure(Api.RASBORA)
	if rasbora.is_empty():
		return
	for id: StringName in [Api.NEON, Api.ZEBRA, Api.RUMMY, Api.CHERRY]:
		var other: Dictionary = _measure(id)
		if other.is_empty():
			continue
		(
			assert_float(float(rasbora["depth"]) - float(other["depth"]))
			. override_failure_message("rasbora against %s: the depth gap is under 0.04" % id)
			. is_greater_equal(DEPTH_MARGIN - 1e-9)
		)


func test_ac24_the_pattern_signatures_of_the_new_species_are_the_issue_ones() -> void:
	var zebra: Dictionary = _measure(Api.ZEBRA)
	var cherry: Dictionary = _measure(Api.CHERRY)
	var rummy: Dictionary = _measure(Api.RUMMY)
	var neon: Dictionary = _measure(Api.NEON)
	if zebra.is_empty() or cherry.is_empty() or rummy.is_empty() or neon.is_empty():
		return
	assert_int(int(zebra["runs"])).is_between(4, 6)
	assert_int(int(cherry["runs"])).is_equal(1)
	assert_float(float(rummy["g_coverage"])).is_greater_equal(PRESENT)
	assert_float(float(zebra["g_coverage"])).is_less(ABSENT)
	assert_float(float(cherry["g_coverage"])).is_less(ABSENT)
	# The neon red lower half sits on the rear half; the rummy-nose red head is on the front.
	assert_float(float(neon["g_coverage"])).is_greater_equal(PRESENT)
	(
		assert_float(float(neon["g_centroid"]) - float(rummy["g_centroid"]))
		. override_failure_message("neon / rummy-nose: the G centroids are less than 0.15 apart")
		. is_greater_equal(CENTROID_MARGIN)
	)


# --- synthetic pairs: the rule itself ---


func _with(changes: Dictionary) -> Dictionary:
	var copy: Dictionary = BASE.duplicate()
	copy.merge(changes, true)
	return copy


func test_ac24_edge_two_species_with_identical_numbers_fail_and_the_message_names_the_pair(
) -> void:
	var message: String = pair_failure("alpha_fish", BASE, "beta_fish", BASE.duplicate())
	assert_str(message).is_not_empty()
	assert_str(message).contains("alpha_fish").contains("beta_fish").contains("M2").contains("M3")
	assert_str(message).contains("0.0000").contains("runs gap 0")


func test_ac24_edge_a_size_gap_alone_does_not_tell_two_species_apart() -> void:
	var message: String = pair_failure("a", BASE, "b", _with({"size_cm": 6.0}))
	assert_str(message).is_not_empty()
	assert_str(message).contains("M1 2.00 cm")


func test_ac24_edge_m2_passes_at_a_depth_gap_of_0_04_and_fails_below_it() -> void:
	assert_str(pair_failure("a", BASE, "b", _with({"depth": 0.29}))).is_empty()
	assert_str(pair_failure("a", BASE, "b", _with({"depth": 0.28}))).is_not_empty()
	assert_str(pair_failure("a", BASE, "b", _with({"depth": 0.21}))).is_empty()


func test_ac24_edge_m3_runs_need_a_difference_of_at_least_3() -> void:
	assert_str(pair_failure("a", BASE, "b", _with({"runs": 4}))).is_empty()
	assert_str(pair_failure("a", BASE, "b", _with({"runs": 3}))).is_not_empty()
	assert_str(pair_failure("a", _with({"runs": 6}), "b", BASE)).is_empty()


func test_ac24_edge_m3_g_presence_needs_3_percent_against_under_half_a_percent() -> void:
	var with_g: Dictionary = _with({"g_coverage": 0.03, "g_centroid": 0.2})
	assert_str(pair_failure("a", with_g, "b", BASE)).is_empty()
	var weak_g: Dictionary = _with({"g_coverage": 0.029, "g_centroid": 0.2})
	assert_str(pair_failure("a", weak_g, "b", BASE)).is_not_empty()
	var trace_g: Dictionary = _with({"g_coverage": 0.01, "g_centroid": 0.2})
	assert_str(pair_failure("a", with_g, "b", trace_g)).is_not_empty()


func test_ac24_edge_m3_centroids_need_0_15_of_the_body_length_when_both_have_the_region() -> void:
	var front: Dictionary = _with({"g_coverage": 0.06, "g_centroid": 0.2})
	var rear: Dictionary = _with({"g_coverage": 0.06, "g_centroid": 0.6})
	assert_str(pair_failure("a", front, "b", rear)).is_empty()
	var near: Dictionary = _with({"g_coverage": 0.06, "g_centroid": 0.3})
	assert_str(pair_failure("a", front, "b", near)).is_not_empty()
	var low_r: Dictionary = _with({"r_centroid": 0.4})
	var high_r: Dictionary = _with({"r_centroid": 0.6})
	assert_str(pair_failure("a", low_r, "b", high_r)).is_empty()
	(
		assert_str(pair_failure("a", _with({"r_centroid": 0.5}), "b", _with({"r_centroid": 0.6})))
		. is_not_empty()
	)
	# A species without the region has no centroid to compare: the centroid margin does not count.
	var none: Dictionary = _with({"r_coverage": 0.0, "r_centroid": -1.0})
	assert_str(pair_failure("a", low_r, "b", none)).is_not_empty()
