extends GdUnitTestSuite
## #179 and #180 AC 12 (owner: technical-artist): the named "must stay recognisable" checks of the
## eight new species, measured on the unscaled model with the definitions of the issue and the plan
## (tail, anal fin, body depth and width, barbels, total height: see fish_feature_checks.gd). The 19
## checks of the domain BA flat list and the plan constraint discus.total_height_cap come from the
## one species table; each failure names the check, the measured value and the bounds
## ("<species>.<check>: measured <v>, bounds <lo>..<hi>"). The mask checks (AC 10) are in
## test_fish_mask_features.gd. Each check has a synthetic edge case that fails: the measurement code
## is fed a hand-made Geo (plain points), so these edges pass or fail before any model exists.

const Api := preload("res://tests/helpers/fish_api.gd")
const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Feat := preload("res://tests/helpers/fish_feature_checks.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

## Synthetic parameters of a model that passes the geometry checks of each species.
const GOOD: Dictionary[StringName, Dictionary] = {
	&"guppy": {"depth": 0.25, "width": 0.12, "tail_len": 0.7, "tail_span": 0.6},
	&"betta":
	{
		"depth": 0.26,
		"width": 0.10,
		"tail_len": 0.8,
		"tail_span": 0.8,
		"anal_depth": 0.4,
		"top_extra": 0.5,
	},
	&"discus":
	{
		"depth": 0.95,
		"width": 0.24,
		"tail_len": 0.2,
		"tail_span": 0.2,
		"anal_depth": 0.15,
		"top_extra": 0.15,
	},
	&"kuhli_loach":
	{
		"depth": 0.10,
		"width": 0.08,
		"tail_len": 0.06,
		"tail_span": 0.08,
		"pairs": 2,
		"barbel_len": 0.05,
	},
	&"zebra_danio": {"depth": 0.23, "width": 0.09},
	&"harlequin_rasbora": {"depth": 0.36, "width": 0.12},
	&"rummy_nose_tetra": {"depth": 0.27, "width": 0.10},
	&"cherry_barb": {"depth": 0.285, "width": 0.11},
}
## Check name to the synthetic changes that push exactly that measurement outside its bounds.
const BREAKS: Dictionary[String, Array] = {
	"guppy.tail_length": [{"tail_len": 0.3}, {"tail_len": 0.95}],
	"guppy.tail_span": [{"tail_span": 0.3}, {"tail_span": 0.9}],
	"guppy.tail_span_vs_body": [{"depth": 0.29, "tail_span": 0.5}],
	"guppy.body_depth": [{"depth": 0.35}, {"depth": 0.15}],
	"betta.total_length": [{"tail_len": 0.4}, {"tail_len": 1.1}],
	"betta.tail_length": [{"tail_len": 0.4}, {"tail_len": 1.1}],
	"betta.tail_span": [{"tail_span": 0.5}],
	"betta.anal_fin_depth": [{"anal_depth": 0.2}, {"anal_depth": 0.6}],
	"betta.body_depth": [{"depth": 0.35}, {"depth": 0.15}],
	"betta.height_vs_body": [{"top_extra": 0.1, "anal_depth": 0.1}],
	"discus.body_depth": [{"depth": 0.7}, {"depth": 1.2}],
	"discus.body_width": [{"width": 0.1}, {"width": 0.4}],
	"discus.tail_length": [{"tail_len": 0.4}],
	"discus.total_height_cap": [{"top_extra": 0.6}],
	"kuhli_loach.body_depth": [{"depth": 0.2}, {"depth": 0.05}],
	"kuhli_loach.barbel_pairs": [{"pairs": 1}, {"pairs": 4}, {"pairs": 0}],
	"kuhli_loach.barbel_length": [{"barbel_len": 0.01}, {"barbel_len": 0.12}],
	"zebra_danio.body_depth": [{"depth": 0.19}, {"depth": 0.28}],
	"harlequin_rasbora.body_depth": [{"depth": 0.31}, {"depth": 0.41}],
	"rummy_nose_tetra.body_depth": [{"depth": 0.23}, {"depth": 0.31}],
	"cherry_barb.body_depth": [{"depth": 0.24}, {"depth": 0.33}],
}


## A hand-made Geo: a box-like body of 21 slices (constant depth and width), a caudal component, a
## mid-plane dorsal fin, an anal fin, barbel pairs and optional extras. `extra` keys: "tilt" (the
## body centre line rises 0.4 per unit z), "eye" (flagged body vertices far to the side),
## "pelvic" (an off-plane fin reaching far down), "dorsal_tip_behind" (the dorsal tip lies behind
## z -0.5), "left_only" (barbels on the left side only).
func _geo(params: Dictionary, extra: Dictionary = {}) -> Feat.Geo:
	var depth: float = float(params.get("depth", 0.25))
	var width: float = float(params.get("width", 0.1))
	var geo: Feat.Geo = Feat.Geo.new()
	for step: int in range(-10, 11):
		var z: float = step * 0.05
		var lift: float = 0.4 * z if extra.get("tilt", false) else 0.0
		for sx: float in [-0.5, 0.5]:
			for sy: float in [-0.5, 0.5]:
				geo.body.append(Vector3(sx * width, sy * depth + lift, z))
				geo.eye.append(0)
	if extra.get("eye", false):
		geo.body.append(Vector3(0.3, 0.0, 0.3))
		geo.eye.append(1)
		geo.body.append(Vector3(-0.3, 0.0, 0.3))
		geo.eye.append(1)
	var tail_len: float = float(params.get("tail_len", 0.3))
	var tail_span: float = float(params.get("tail_span", 0.3))
	var caudal: PackedVector3Array = PackedVector3Array(
		[
			Vector3(0.0, 0.05, -0.5),
			Vector3(0.0, -0.05, -0.5),
			Vector3(0.0, tail_span * 0.5, -0.5 - tail_len),
			Vector3(0.0, -tail_span * 0.5, -0.5 - tail_len),
		]
	)
	geo.fins.append(caudal)
	var top: float = depth * 0.5 + float(params.get("top_extra", 0.1))
	var dorsal: PackedVector3Array = PackedVector3Array(
		[
			Vector3(0.0, depth * 0.5, 0.1),
			Vector3(0.0, depth * 0.5, -0.1),
			Vector3(0.0, top, -0.1),
		]
	)
	if extra.get("dorsal_tip_behind", false):
		dorsal.append(Vector3(0.0, top, -0.55))
	geo.fins.append(dorsal)
	var anal_depth: float = float(params.get("anal_depth", 0.1))
	(
		geo
		. fins
		. append(
			PackedVector3Array(
				[
					Vector3(0.0, -depth * 0.5, 0.0),
					Vector3(0.0, -depth * 0.5, -0.2),
					Vector3(0.0, -depth * 0.5 - anal_depth, -0.05),
				]
			)
		)
	)
	if extra.get("pelvic", false):
		(
			geo
			. fins
			. append(
				PackedVector3Array(
					[
						Vector3(0.04, -depth * 0.5, 0.1),
						Vector3(0.04, -depth * 0.5 - 0.9, 0.12),
						Vector3(0.03, -depth * 0.5 - 0.9, 0.1),
					]
				)
			)
		)
	var barbel_len: float = float(params.get("barbel_len", 0.05))
	for _pair: int in int(params.get("pairs", 0)):
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and extra.get("left_only", false):
				continue
			(
				geo
				. fins
				. append(
					PackedVector3Array(
						[
							Vector3(side * 0.02, -0.02, 0.5),
							Vector3(side * 0.02, -0.03, 0.5 + barbel_len),
							Vector3(side * 0.025, -0.02, 0.5 + barbel_len * 0.5),
						]
					)
				)
			)
	return geo


func _merged(id: StringName, changes: Dictionary) -> Dictionary:
	var params: Dictionary = GOOD[id].duplicate()
	params.merge(changes, true)
	return params


func _geometry_failures(id: StringName, geo: Feat.Geo) -> PackedStringArray:
	return Feat.species_failures(id, geo, null, Table.GEOMETRY)


# --- the committed models ---


func test_ac12_every_named_geometry_check_passes_on_the_committed_models() -> void:
	var seen: int = 0
	for id: StringName in Api.IDS:
		var checks: Array = Table.checks(id, Table.GEOMETRY)
		if checks.is_empty():
			continue
		seen += checks.size()
		var model: Checks.FishModel = Checks.open(id)
		(
			assert_str(model.problem)
			. override_failure_message("%s: %s" % [id, model.problem])
			. is_empty()
		)
		if model.problem.is_empty():
			var geo: Feat.Geo = Feat.from_model(model, Checks.load_mask(id))
			var failures: PackedStringArray = _geometry_failures(id, geo)
			assert_str("\n".join(failures)).override_failure_message("\n".join(failures)).is_empty()
		model.release()
	assert_int(seen).override_failure_message("the table lists 21 geometry checks").is_equal(21)


func test_ac12_the_table_holds_the_31_named_checks_and_the_height_cap_once_each() -> void:
	var names: PackedStringArray = Table.check_names()
	assert_int(names.size()).is_equal(32)
	var seen: Dictionary = {}
	for check_name: String in names:
		(
			assert_bool(seen.has(check_name))
			. override_failure_message("twice: " + check_name)
			. is_false()
		)
		seen[check_name] = true
	for check_name: String in BREAKS:
		(
			assert_bool(seen.has(check_name))
			. override_failure_message("not in the table: " + check_name)
			. is_true()
		)
	assert_bool(seen.has("discus.total_height_cap")).is_true()
	# Every geometry check has at least one synthetic break; the mask checks are in their own suite.
	for id: StringName in Table.NEW:
		for entry: Dictionary in Table.checks(id, Table.GEOMETRY):
			var check_name: String = str(entry["name"])
			(
				assert_bool(BREAKS.has(check_name))
				. override_failure_message("%s has no synthetic edge case" % check_name)
				. is_true()
			)


# --- synthetic edge cases: each check fails on its own break and names itself ---


func test_ac12_edge_the_synthetic_good_models_pass_every_check() -> void:
	for id: StringName in Table.NEW:
		var failures: PackedStringArray = _geometry_failures(id, _geo(GOOD[id]))
		(
			assert_str("\n".join(failures))
			. override_failure_message("%s: %s" % [id, failures])
			. is_empty()
		)


func test_ac12_edge_every_check_fails_on_its_break_with_name_value_and_bounds() -> void:
	for check_name: String in BREAKS:
		var id: StringName = StringName(check_name.get_slice(".", 0))
		for changes: Dictionary in BREAKS[check_name]:
			var geo: Feat.Geo = _geo(_merged(id, changes))
			var failures: PackedStringArray = _geometry_failures(id, geo)
			var named: String = ""
			for message: String in failures:
				if message.begins_with(check_name + ":"):
					named = message
			(
				assert_str(named)
				. override_failure_message(
					"%s did not fail for %s: %s" % [check_name, changes, failures]
				)
				. is_not_empty()
			)
			assert_str(named).contains("measured").contains("bounds")


func test_ac12_edge_a_message_has_the_documented_format() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.GUPPY, {"tail_len": 0.3}))
	var failures: PackedStringArray = _geometry_failures(Api.GUPPY, geo)
	assert_array(Array(failures)).is_not_empty()
	var found: String = ""
	for message: String in failures:
		if message.begins_with("guppy.tail_length"):
			found = message
	assert_str(found).is_equal("guppy.tail_length: measured 0.3000, bounds 0.5..0.9")


func test_ac12_edge_the_bounds_are_inclusive() -> void:
	var low: Array[float] = [0.5]
	var high: Array[float] = [0.9]
	assert_str(Feat.failure("guppy.tail_length", low, 0.5, 0.9)).is_empty()
	assert_str(Feat.failure("guppy.tail_length", high, 0.5, 0.9)).is_empty()
	var below: Array[float] = [0.4999]
	assert_str(Feat.failure("guppy.tail_length", below, 0.5, 0.9)).is_not_empty()
	var open_end: Array[float] = [1e6]
	assert_str(Feat.failure("betta.tail_span", open_end, 0.6, INF)).is_empty()


func test_ac12_edge_a_missing_part_fails_with_the_name_of_the_check() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.KUHLI, {"pairs": 0}))
	var failures: PackedStringArray = _geometry_failures(Api.KUHLI, geo)
	var text: String = "\n".join(failures)
	assert_str(text).contains("kuhli_loach.barbel_pairs")
	assert_str(text).contains("kuhli_loach.barbel_length")


# --- the measurement definitions ---


func test_ac12_the_tail_is_the_caudal_component_behind_z_minus_half() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.GUPPY, {}), {"dorsal_tip_behind": true})
	assert_float(Feat.tail_length(geo)).is_equal_approx(0.7, 1e-6)
	assert_float(Feat.tail_span(geo)).is_equal_approx(0.6, 1e-6)


func test_ac12_the_anal_fin_excludes_the_pelvic_fins_and_the_caudal() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.BETTA, {}), {"pelvic": true})
	assert_float(Feat.anal_fin_depth(geo)).is_equal_approx(0.4, 1e-6)


func test_ac12_the_body_depth_is_the_largest_extent_of_one_slice_not_the_whole_body() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.GUPPY, {}), {"tilt": true})
	# One slice can hold at most two neighbouring rings that sit on a slice boundary.
	assert_float(Feat.body_depth(geo)).is_between(0.25 - 1e-6, 0.25 + 0.4 * Feat.SLICE + 1e-6)
	assert_float(Checks.span(geo.body, 1)).is_greater(0.4)


func test_ac12_the_eye_vertices_are_not_part_of_the_body_width() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.DISCUS, {}), {"eye": true})
	assert_float(Feat.body_width(geo)).is_equal_approx(0.24, 1e-6)


func test_ac12_unequal_left_and_right_barbel_groups_are_not_pairs() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.KUHLI, {}), {"left_only": true})
	assert_int(Feat.barbel_pairs(geo)).is_equal(-1)
	assert_str("\n".join(_geometry_failures(Api.KUHLI, geo))).contains("kuhli_loach.barbel_pairs")


func test_ac12_the_barbels_count_in_neither_the_total_length_nor_the_body_length() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.KUHLI, {"barbel_len": 0.3}))
	assert_float(Feat.total_length(geo)).is_equal_approx(1.0 + 0.06, 1e-6)
	assert_float(Feat.body_length(geo)).is_equal_approx(1.0, 1e-6)
	assert_float(Checks.span(Feat.all_points(geo), 2)).is_greater(1.3)


func test_ac12_the_betta_height_includes_every_fin_in_front_of_the_tail_root() -> void:
	var geo: Feat.Geo = _geo(_merged(Api.BETTA, {}), {"pelvic": true})
	# The pelvic filament reaches 0.9 below the belly: it counts (R6), the anal fin does not rule.
	assert_float(Feat.height_without_tail(geo)).is_greater(1.2)


# --- #180: the four body depths, the bounds are inclusive at both ends ---


func test_180_ac12_the_body_depth_bounds_of_the_four_new_species_are_the_issue_bounds() -> void:
	var wanted: Dictionary[StringName, PackedFloat64Array] = {
		Api.ZEBRA: PackedFloat64Array([0.20, 0.27]),
		Api.RASBORA: PackedFloat64Array([0.32, 0.40]),
		Api.RUMMY: PackedFloat64Array([0.24, 0.30]),
		Api.CHERRY: PackedFloat64Array([0.25, 0.32]),
	}
	for id: StringName in wanted:
		var entry: Dictionary = Table.checks(id, Table.GEOMETRY)[0]
		assert_str(str(entry["name"])).is_equal("%s.body_depth" % id)
		assert_float(float(entry["lo"])).is_equal_approx(wanted[id][0], 1e-9)
		assert_float(float(entry["hi"])).is_equal_approx(wanted[id][1], 1e-9)


func test_180_ac12_edge_a_zebra_danio_as_deep_as_the_rasbora_fails_and_names_the_feature() -> void:
	var failures: PackedStringArray = _geometry_failures(Api.ZEBRA, _geo({"depth": 0.36}))
	assert_str("\n".join(failures)).contains("zebra_danio.body_depth").contains("measured 0.36")


func test_180_ac12_edge_a_rasbora_as_slim_as_a_neon_tetra_fails() -> void:
	var failures: PackedStringArray = _geometry_failures(Api.RASBORA, _geo({"depth": 0.24}))
	assert_str("\n".join(failures)).contains("harlequin_rasbora.body_depth")
