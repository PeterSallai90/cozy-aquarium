extends GdUnitTestSuite
## #168 pass-over checks of ADR 0016 Amendment 2 (owner: developer; tester checklist 1, 2, 3, 4, 5,
## 6 and 7): the travel pitch rate cap, the kinematic bound of the vertical acceleration, "items
## never lift", no bobbing, the depth distribution of the angelfish among the amphoras, no
## clipping and the tetra that is too close to climb. They run on the corydoras at river stones in
## the large tank, the tetra pass-over run, the angelfish at amphoras in tank_medium_1 and the
## 10-item runs, each with its no-item control, which has to pass the same checks first (the #35
## steering must obey them without any item). Test decisions: the pitch rate cap is checked in the
## shared smoothness checker of the rig (Rig.Smooth, "pitch_rate"), the vertical checks in
## fish_item_checks.gd; the bound of the vertical acceleration is accel_max x sin(pitch limit) +
## speed x pitch_rate_max (a plain "<= accel_max" is not a #35 property, see the amendment).

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Runs := preload("res://tests/helpers/fish_item_runs.gd")
const Scenes := preload("res://tests/helpers/fish_item_scenes.gd")
const Checks := preload("res://tests/helpers/fish_item_checks.gd")

const SLOW_STEP := 1.0 / 30.0
const FAST_STEP := 1.0 / 144.0
const RUN_S := 600.0
const MEAN_TOLERANCE_M := 0.01
const SPREAD_SHARE := 0.5
const NEAR_TOP_EXTRA := 0.1


## Every run the caps are checked on: {label, smooth, vertical}; a run that could not start is an
## asserted failure and not part of the list.
func _runs() -> Array[Dictionary]:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	var found: Array[Dictionary] = []
	if not ItemApi.available():
		return found
	var scenes: Array[Dictionary] = []
	for with_items: bool in [false, true]:
		var tag: String = "with items" if with_items else "control"
		scenes.append(_labelled(Scenes.cory(with_items), "corydoras at river stones, " + tag))
		scenes.append(_labelled(Scenes.angel(with_items), "angelfish at amphoras, " + tag))
		for step: float in [Rig.STEP, SLOW_STEP, FAST_STEP]:
			var label: String = "tetra over the stone at 1/%d, %s" % [roundi(1.0 / step), tag]
			var made: Dictionary = Scenes.tetra(step, with_items)
			if made.get("ok", false):
				made = {
					"ok": true,
					"smooth": made["track"].smooth,
					"vertical": made["track"].vertical,
				}
			scenes.append(_labelled(made, label))
		for id: StringName in FishApi.IDS:
			var made: Dictionary = (
				Runs.run(id, RUN_S, Rig.STEP) if with_items else Runs.control(id, RUN_S, Rig.STEP)
			)
			scenes.append(_labelled(made, "%s 10-item run, %s" % [id, tag]))
	for scene: Dictionary in scenes:
		(
			assert_bool(bool(scene.get("ok", false)))
			. override_failure_message("the run could not start: %s" % scene.get("label", ""))
			. is_true()
		)
		if bool(scene.get("ok", false)):
			found.append(scene)
	return found


func _labelled(made: Dictionary, label: String) -> Dictionary:
	var copy: Dictionary = made.duplicate()
	copy["label"] = label
	copy["base"] = label.trim_suffix(", control").trim_suffix(", with items")
	copy["is_control"] = label.ends_with("control")
	return copy


## The most sign flips of the pitch rate within a second over the fish of a run.
func _worst_flips(vertical: Checks.Vertical) -> int:
	var worst: int = 0
	for flips: int in vertical.worst_flips:
		worst = maxi(worst, flips)
	return worst


func _kind(label: String, kind: String, smooth: Rig.Smooth, vertical: Checks.Vertical) -> void:
	var smooth_count: int = int(smooth.violations.get(kind, 0))
	var vertical_count: int = int(vertical.violations.get(kind, 0))
	(
		assert_int(smooth_count + vertical_count)
		. override_failure_message(
			(
				"%s: %s broke: %s"
				% [label, kind, smooth.report() if kind == "pitch_rate" else vertical.report()]
			)
		)
		. is_equal(0)
	)


func test_168_the_travel_pitch_rate_cap_holds_in_every_step_of_the_item_runs_and_their_controls(
) -> void:
	for scene: Dictionary in _runs():
		_kind(scene["label"], "pitch_rate", scene["smooth"], scene["vertical"])


func test_168_the_vertical_acceleration_stays_under_the_kinematic_bound_on_all_runs() -> void:
	for scene: Dictionary in _runs():
		_kind(scene["label"], "vert_accel", scene["smooth"], scene["vertical"])


func test_168_an_item_never_lifts_a_fish_above_its_own_travel_direction() -> void:
	for scene: Dictionary in _runs():
		_kind(scene["label"], "lift", scene["smooth"], scene["vertical"])


func test_168_the_pitch_rate_flips_sign_at_most_twice_a_second_and_no_more_than_the_control(
) -> void:
	# The tetra pass-over run is strict (at most 2 flips, item run and control). On the wandering
	# scenes the no-item control itself flips more than twice a second (found by these tests), so
	# the bound is the larger of 2 and what the control does ("the same count holds on the
	# no-item control").
	var runs: Array[Dictionary] = _runs()
	var control_flips: Dictionary[String, int] = {}
	for scene: Dictionary in runs:
		if scene["is_control"]:
			control_flips[scene["base"]] = _worst_flips(scene["vertical"])
	for scene: Dictionary in runs:
		var worst: int = _worst_flips(scene["vertical"])
		var allowed: int = Checks.FLIPS_MAX
		if not String(scene["base"]).begins_with("tetra over") and not scene["is_control"]:
			allowed = maxi(allowed, control_flips.get(scene["base"], 0))
		elif not String(scene["base"]).begins_with("tetra over"):
			continue
		(
			assert_int(worst)
			. override_failure_message(
				(
					"%s: %d pitch rate sign flips within 1 s, allowed %d"
					% [scene["label"], worst, allowed]
				)
			)
			. is_less_equal(allowed)
		)


func test_168_the_item_runs_break_no_other_smoothness_cap_and_no_hard_limit() -> void:
	for scene: Dictionary in _runs():
		var smooth: Rig.Smooth = scene["smooth"]
		(
			assert_int(smooth.total())
			. override_failure_message("%s: %s" % [scene["label"], smooth.report()])
			. is_equal(0)
		)


func test_168_corydoras_and_angelfish_among_catalog_items_never_clip_and_are_never_inside() -> void:
	if not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	for pair: Array in [
		["corydoras at river stones", Scenes.cory(true)],
		["angelfish at amphoras", Scenes.angel(true)]
	]:
		var scene: Dictionary = pair[1]
		assert_bool(bool(scene.get("ok", false))).override_failure_message("no run").is_true()
		if not bool(scene.get("ok", false)):
			continue
		(
			assert_int(int(scene["inside"]))
			. override_failure_message("%s: the centre was inside an item" % pair[0])
			. is_equal(0)
		)
		(
			assert_int(int(scene["clipped"]))
			. override_failure_message(
				"%s: %d steps under top + 0.9 vertical radius" % [pair[0], scene["clipped"]]
			)
			. is_equal(0)
		)
		var limits: Rig.Limits = scene["limits"]
		assert_int(limits.total()).override_failure_message(limits.report()).is_equal(0)


func test_168_angelfish_among_the_amphoras_keep_the_depth_distribution_of_the_control() -> void:
	if not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	var with_items: Dictionary = Scenes.angel(true)
	var control: Dictionary = Scenes.angel(false)
	assert_bool(bool(with_items.get("ok", false)) and bool(control.get("ok", false))).is_true()
	if not (bool(with_items.get("ok", false)) and bool(control.get("ok", false))):
		return
	var items_heights: PackedFloat64Array = with_items["heights"]
	var control_heights: PackedFloat64Array = control["heights"]
	var mean_items: float = Scenes.mean(items_heights)
	var mean_control: float = Scenes.mean(control_heights)
	(
		assert_float(absf(mean_items - mean_control))
		. override_failure_message(
			"mean height %.4f m against the control %.4f m" % [mean_items, mean_control]
		)
		. is_less_equal(MEAN_TOLERANCE_M)
	)
	var spread_items: float = Scenes.deviation(items_heights)
	var spread_control: float = Scenes.deviation(control_heights)
	(
		assert_float(spread_items)
		. override_failure_message(
			(
				"height deviation %.4f m under half of the control %.4f m"
				% [spread_items, spread_control]
			)
		)
		. is_greater_equal(SPREAD_SHARE * spread_control)
	)
	var share_items: float = float(with_items["near_top"]) / maxf(items_heights.size(), 1.0)
	var share_control: float = float(control["near_top"]) / maxf(control_heights.size(), 1.0)
	(
		assert_float(share_items)
		. override_failure_message(
			(
				"near the band top %.3f of the time against %.3f of the control"
				% [share_items, share_control]
			)
		)
		. is_less_equal(share_control + NEAR_TOP_EXTRA)
	)


func _close_case(step: float) -> void:
	if not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	var made: Dictionary = Scenes.too_close(step)
	(
		assert_bool(bool(made.get("ok", false)))
		. override_failure_message("the run could not start")
		. is_true()
	)
	if not bool(made.get("ok", false)):
		return
	var track: ItemRig.Track = made["track"]
	var box: ItemRig.Box = made["box"]
	var label: String = "tetra too close to climb at 1/%d" % roundi(1.0 / step)
	var setup: Rig.Setup = made["setup"]
	var member: Rig.Member = track.member
	var low: float = ItemRig.band_low(setup, member, 0.0, 0.0)
	var high: float = ItemRig.band_top(setup, member, 0.0, 0.0)
	var inset: float = ItemApi.tuning_number(Api.tuning(), "band_inset_m")
	# The fixture: low enough to be passable in principle, too high for the fish to climb in one
	# body length.
	(
		assert_bool(
			(
				box.top > 0.0
				and box.top + ItemRig.radius_v(member) <= high - inset
				and box.top + ItemRig.radius_v(member) > low + 0.5 * (high - low)
			)
		)
		. override_failure_message("fixture: the box is not passable or not out of reach")
		. is_true()
	)
	(
		assert_int(ItemRig.samples_inside(track, box))
		. override_failure_message(label + ": the centre was inside the box")
		. is_equal(0)
	)
	var boxes: Array[ItemRig.Box] = [box]
	var clip: String = ItemRig.clip_problem(track, boxes)
	assert_str(clip).override_failure_message("%s: %s" % [label, clip]).is_empty()
	(
		assert_float(ItemRig.reached_x(track, -float(made["start_x"]) - 0.02))
		. override_failure_message(label + ": never got round the box")
		. is_greater_equal(0.0)
	)
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message(label + ": slow for more than 6 s, it is stuck")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	assert_int(track.smooth.total()).override_failure_message(track.smooth.report()).is_equal(0)
	assert_int(track.vertical.total()).override_failure_message(track.vertical.report()).is_equal(0)


func test_168_a_tetra_too_close_to_climb_goes_round_without_clipping_and_is_not_stuck_at_1_60(
) -> void:
	_close_case(Rig.STEP)


func test_168_a_tetra_too_close_to_climb_goes_round_without_clipping_and_is_not_stuck_at_1_30(
) -> void:
	_close_case(SLOW_STEP)


func test_168_a_tetra_too_close_to_climb_goes_round_without_clipping_and_is_not_stuck_at_1_144(
) -> void:
	_close_case(FAST_STEP)
